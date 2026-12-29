local helper = require("spec.helper")

local MOCK_MODULES = {
    "ssl.https",
    "socket.http",
    "ltn12",
    "socketutil",
    "mime",
}

local function clearMockModules()
    for __, name in ipairs(MOCK_MODULES) do
        package.preload[name] = nil
        package.loaded[name] = nil
    end
end

local function installBasicLtn12()
    package.preload["ltn12"] = function()
        return {
            sink = {
                table = function(t)
                    return function(chunk)
                        if chunk then
                            table.insert(t, chunk)
                        end
                        return 1
                    end
                end,
            },
        }
    end
end

local function writeChunked(sink, data)
    if sink and data then
        local ok, err = sink(data)
        if not ok then
            return nil, err
        end
    end
    if sink then
        sink(nil)
    end
    return true
end

local function makeValidEpub()
    return "PK\3\4valid-epub-content" .. string.rep("x", 32) .. "PK\5\6" .. string.rep("\0", 18)
end

local function fileExists(path)
    local f = io.open(path, "rb")
    if f then
        f:close()
        return true
    end
    return false
end

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then
        return nil
    end
    local content = f:read("*a")
    f:close()
    return content
end

describe("Http KOReader fallback (Kobo)", function()
    local Http
    local saved_preload

    before_each(function()
        helper.reset()
        saved_preload = {}
        for __, name in ipairs(MOCK_MODULES) do
            saved_preload[name] = package.preload[name]
        end
        clearMockModules()
        installBasicLtn12()
        Http = require("kaijuan.util.http")
        Http.setHandler(nil)
        Http.setDownloadHandler(nil)
        Http.setCurlRunner(nil)
        Http.setCurlAvailable(false)
    end)

    after_each(function()
        if Http then
            Http.setHandler(nil)
            Http.setDownloadHandler(nil)
            Http.setCurlRunner(nil)
            Http.setCurlAvailable(nil)
        end
        clearMockModules()
        for __, name in ipairs(MOCK_MODULES) do
            package.preload[name] = saved_preload[name]
        end
        helper.cleanup()
    end)

    it("uses ssl.https with redirect=false and standard headers when curl is unavailable", function()
        local captured = nil
        package.preload["ssl.https"] = function()
            return {
                request = function(req)
                    -- 模擬 KOReader LuaSec 拒絕 redirect = true 與重複使用含 create 的 request table
                    if req.redirect then
                        return nil, "redirect not supported"
                    end
                    if req.create then
                        return nil, "create function not permitted"
                    end
                    req.create = function() end
                    captured = req
                    writeChunked(req.sink, "<feed><title>寶島書庫</title></feed>")
                    return 1, 200, {}, "HTTP/1.1 200 OK"
                end,
            }
        end

        local body, err, status, final_url = Http.getBody("https://www.epub.tw/opds.xml")
        assert.is_nil(err)
        assert.equals(200, status)
        assert.equals("https://www.epub.tw/opds.xml", final_url)
        assert.matches("寶島書庫", body)
        assert.is_not_nil(captured)
        assert.is_false(captured.redirect)
        assert.equals("GET", captured.method)
        assert.equals(Http.USER_AGENT, captured.headers["User-Agent"])
        assert.equals("identity", captured.headers["Accept-Encoding"])
    end)

    it("follows relative and cross-scheme redirects manually and rejects redirect loops", function()
        local seen_urls = {}
        local used_tables = {}

        local function makeHandler(responses)
            return function(req)
                if req.redirect then
                    return nil, "redirect not supported"
                end
                if req.create or used_tables[req] then
                    return nil, "create function not permitted"
                end
                used_tables[req] = true
                req.create = function() end
                table.insert(seen_urls, req.url)
                local resp = responses[req.url]
                if not resp then
                    return 1, 404, {}, "HTTP/1.1 404 Not Found"
                end
                if resp.headers and resp.headers.location then
                    if req.response_headers and req.response_headers(resp.code) then
                        return 1, resp.code, resp.headers, "HTTP/1.1 " .. tostring(resp.code)
                    end
                end
                writeChunked(req.sink, resp.body or "")
                return 1, resp.code, resp.headers or {}, "HTTP/1.1 " .. tostring(resp.code)
            end
        end

        package.preload["socket.http"] = function()
            return {
                request = makeHandler {
                    ["http://example.test/start"] = {
                        code = 301,
                        headers = { location = "https://example.test/step1" },
                    },
                },
            }
        end
        package.preload["ssl.https"] = function()
            return {
                request = makeHandler {
                    ["https://example.test/step1"] = {
                        code = 302,
                        headers = { location = "/final.xml" },
                    },
                    ["https://example.test/final.xml"] = {
                        code = 200,
                        body = "ok-final",
                    },
                    ["https://loop.test/a"] = {
                        code = 302,
                        headers = { Location = "/b" },
                    },
                    ["https://loop.test/b"] = {
                        code = 302,
                        headers = { Location = "/a" },
                    },
                    ["https://secure.test/start"] = {
                        code = 302,
                        headers = { location = "http://insecure.test/downgraded" },
                    },
                },
            }
        end

        local body, err, status, final_url = Http.getBody("http://example.test/start")
        assert.is_nil(err)
        assert.equals(200, status)
        assert.equals("ok-final", body)
        assert.equals("https://example.test/final.xml", final_url)
        assert.same({
            "http://example.test/start",
            "https://example.test/step1",
            "https://example.test/final.xml",
        }, seen_urls)

        local loop_body, loop_err, loop_status = Http.getBody("https://loop.test/a")
        assert.is_nil(loop_body)
        assert.equals(302, loop_status)
        assert.matches("重新導向次數過多", loop_err)

        local dg_body, dg_err, dg_status = Http.getBody("https://secure.test/start")
        assert.is_nil(dg_body)
        assert.equals(302, dg_status)
        assert.matches("HTTPS 降級", dg_err)
    end)

    it("sends Basic Authorization only to origin host and strips it on cross-origin redirect", function()
        local auth_headers = {}
        package.preload["ssl.https"] = function()
            return {
                request = function(req)
                    if req.redirect then
                        return nil, "redirect not supported"
                    end
                    auth_headers[req.url] = req.headers["Authorization"]
                    if req.url == "https://private.test/opds" then
                        return 1, 302, { location = "https://cdn.other.test/book.epub" }
                    end
                    writeChunked(req.sink, "cdn-ok")
                    return 1, 200, {}
                end,
            }
        end

        local body, err, status = Http.getBody("https://private.test/opds", {
            auth = { username = "user", password = "secret" },
        })
        assert.is_nil(err)
        assert.equals(200, status)
        assert.equals("cdn-ok", body)
        -- "user:secret" base64 = "dXNlcjpzZWNyZXQ="
        assert.equals("Basic dXNlcjpzZWNyZXQ=", auth_headers["https://private.test/opds"])
        assert.is_nil(auth_headers["https://cdn.other.test/book.epub"])
    end)

    it("retries once on wantread using a fresh request table", function()
        local calls = 0
        local seen_tables = {}
        package.preload["ssl.https"] = function()
            return {
                request = function(req)
                    if req.redirect then
                        return nil, "redirect not supported"
                    end
                    assert.is_nil(req.create)
                    assert.is_nil(seen_tables[req])
                    seen_tables[req] = true
                    req.create = function() end
                    calls = calls + 1
                    if calls == 1 then
                        return nil, "wantread"
                    end
                    writeChunked(req.sink, "retried-ok")
                    return 1, 200, {}
                end,
            }
        end

        local body, err, status = Http.getBody("https://www.gutenberg.org/ebooks/search.opds/?query=l.zh")
        assert.is_nil(err)
        assert.equals(200, status)
        assert.equals("retried-ok", body)
        assert.equals(2, calls)
    end)

    it("sets and resets socketutil timeouts on both success and failure", function()
        local events = {}
        package.preload["socketutil"] = function()
            return {
                set_timeout = function(__, block_t, total_t)
                    table.insert(events, { "set", block_t, total_t })
                end,
                reset_timeout = function()
                    table.insert(events, { "reset" })
                end,
            }
        end

        local should_fail = false
        package.preload["ssl.https"] = function()
            return {
                request = function(req)
                    if should_fail then
                        return nil, "closed"
                    end
                    writeChunked(req.sink, "ok")
                    return 1, 200, {}
                end,
            }
        end

        local body = Http.getBody("https://archive.org/advancedsearch.php?q=test", { timeout = 20 })
        assert.equals("ok", body)
        assert.equals("set", events[1][1])
        assert.equals(20, events[1][2])
        assert.equals("reset", events[2][1])

        events = {}
        should_fail = true
        local fail_body, fail_err = Http.getBody("https://archive.org/advancedsearch.php?q=test")
        assert.is_nil(fail_body)
        assert.equals("closed", fail_err)
        assert.equals("set", events[1][1])
        assert.equals("reset", events[2][1])
    end)

    it("streams downloads directly to .part across 302 redirect and cleans up temp file", function()
        local epub = makeValidEpub()
        package.preload["ssl.https"] = function()
            return {
                request = function(req)
                    if req.redirect then
                        return nil, "redirect not supported"
                    end
                    if req.url == "https://archive.org/download/demo/demo.epub" then
                        -- 即使伺服器同時附帶 HTML redirect body，不應殘留至最終檔案
                        writeChunked(req.sink, "<html>redirect</html>")
                        return 1, 302, { location = "https://ia8001.us.archive.org/demo/demo.epub" }
                    end
                    writeChunked(req.sink, epub)
                    return 1, 200, {}
                end,
            }
        end

        local dest = helper.TMP_ROOT .. "/demo.epub"
        local saved_path, err = Http.download("https://archive.org/download/demo/demo.epub", dest, {
            file_type = "epub",
        })
        assert.is_nil(err)
        assert.equals(dest, saved_path)
        assert.equals(epub, readFile(saved_path))
        assert.is_false(fileExists(dest .. ".part"))
    end)

    it("falls back to KOReader HTTP when curl fails with status nil or 0", function()
        Http.setCurlAvailable(true)
        local curl_calls = 0
        Http.setCurlRunner(function(__, __, output_path)
            curl_calls = curl_calls + 1
            if output_path then
                helper.writeFile(output_path, "garbage")
                return nil, "無法連線至伺服器", nil
            end
            return nil, "無法連線至伺服器", 0
        end)

        local epub = makeValidEpub()
        package.preload["ssl.https"] = function()
            return {
                request = function(req)
                    if req.url:find("%.epub$", 1) then
                        writeChunked(req.sink, epub)
                    else
                        writeChunked(req.sink, "fallback-body")
                    end
                    return 1, 200, {}
                end,
            }
        end

        local body, err, status = Http.getBody("https://www.epub.tw/opds.xml")
        assert.is_nil(err)
        assert.equals(200, status)
        assert.equals("fallback-body", body)
        assert.equals(1, curl_calls)

        local dest = helper.TMP_ROOT .. "/fallback.epub"
        local saved_path, dl_err = Http.download("https://www.epub.tw/book.epub", dest, {
            file_type = "epub",
        })
        assert.is_nil(dl_err)
        assert.equals(dest, saved_path)
        assert.equals(epub, readFile(saved_path))
        assert.equals(2, curl_calls)
        assert.is_false(fileExists(dest .. ".part"))
    end)

    it("normalizes non-ASCII and space URLs without double-encoding percent escapes", function()
        local raw = "https://cwaaidata.cwa.gov.tw/downloads/氣象 業務%20白皮書.pdf"
        local normalized = Http.normalizeUrl(raw)
        assert.is_not_nil(normalized)
        assert.matches("%%20", normalized)
        assert.is_nil(normalized:find("%%2520", 1, true))
        assert.is_nil(normalized:find(" ", 1, true))
        assert.is_nil(normalized:find("[\128-\255]"))
    end)

    it("detects .pdf and .html extensions from Content-Type or magic bytes when detect_extension=true", function()
        local fake_pdf = "%PDF-1.4\nhello world\n%%EOF\n"
        local fake_html = "<!DOCTYPE html><html><head><title>公報</title></head><body>內容</body></html>"

        package.preload["ssl.https"] = function()
            return {
                request = function(req)
                    if req.url:find("getpdf", 1, true) then
                        writeChunked(req.sink, fake_pdf)
                        return 1, 200, { ["Content-Type"] = "application/pdf; charset=binary" }
                    elseif req.url:find("gethtml", 1, true) then
                        writeChunked(req.sink, fake_html)
                        return 1, 200, { ["content-type"] = "text/html; charset=utf-8" }
                    else
                        writeChunked(req.sink, fake_pdf)
                        return 1, 200, { ["content-type"] = "application/octet-stream" }
                    end
                end,
            }
        end

        local dest1 = helper.TMP_ROOT .. "/report_noext"
        local saved1, err1 = Http.download("https://data.gov.tw/getpdf", dest1, {
            detect_extension = true,
            allow_html = true,
        })
        assert.is_nil(err1)
        assert.equals(dest1 .. ".pdf", saved1)
        assert.equals(fake_pdf, readFile(saved1))

        local dest2 = helper.TMP_ROOT .. "/page.pdf"
        local saved2, err2 = Http.download("https://data.gov.tw/gethtml", dest2, {
            file_type = "pdf",
            detect_extension = true,
            allow_html = true,
        })
        assert.is_nil(err2)
        assert.equals(helper.TMP_ROOT .. "/page.html", saved2)
        assert.equals(fake_html, readFile(saved2))

        -- Content-Type 為 octet-stream 時仍可由 %PDF- 檔頭推斷副檔名
        local dest3 = helper.TMP_ROOT .. "/magic_doc"
        local saved3, err3 = Http.download("https://data.gov.tw/magic", dest3, {
            detect_extension = true,
            allow_html = true,
        })
        assert.is_nil(err3)
        assert.equals(dest3 .. ".pdf", saved3)
    end)

    it("saves local HTML content atomically and avoids overwriting existing files", function()
        local html = "<!DOCTYPE html><html><head><title>測試</title></head><body>內容</body></html>"
        local dest = helper.TMP_ROOT .. "/article.html"

        local p1, err1 = Http.saveContent(html, dest, { file_type = "html" })
        assert.is_nil(err1)
        assert.equals(dest, p1)
        assert.equals(html, readFile(p1))
        assert.is_false(fileExists(dest .. ".part"))

        local p2, err2 = Http.saveContent(html, dest, { file_type = "html" })
        assert.is_nil(err2)
        assert.equals(helper.TMP_ROOT .. "/article (2).html", p2)

        local bad, bad_err = Http.saveContent("", dest)
        assert.is_nil(bad)
        assert.matches("沒有可儲存", bad_err)
    end)

    it("overwrites target on update success and preserves old file on failure", function()
        local old_html = "<!DOCTYPE html><html><body>舊版本內容</body></html>"
        local new_html = "<!DOCTYPE html><html><body>新版本內容</body></html>"
        local dest = helper.TMP_ROOT .. "/overwrite_article.html"

        local p1, err1 = Http.saveContent(old_html, dest, { file_type = "html" })
        assert.is_nil(err1)
        assert.equals(dest, p1)
        assert.equals(old_html, readFile(dest))

        -- 失敗（空內容）時必須保留舊檔
        local fail_p, fail_err = Http.saveContent("", dest, { file_type = "html", overwrite = true })
        assert.is_nil(fail_p)
        assert.is_not_nil(fail_err)
        assert.equals(old_html, readFile(dest))

        -- 成功且 overwrite=true 時覆蓋原檔且不產生 (2)
        local p2, err2 = Http.saveContent(new_html, dest, { file_type = "html", overwrite = true })
        assert.is_nil(err2)
        assert.equals(dest, p2)
        assert.equals(new_html, readFile(dest))
        assert.is_false(fileExists(helper.TMP_ROOT .. "/overwrite_article (2).html"))

        -- Http.download 失敗時（HTTP 500）保留舊檔，成功且 overwrite=true 時覆蓋原檔
        local dl_dest = helper.TMP_ROOT .. "/overwrite_book.pdf"
        local old_pdf = "%PDF-1.4\nold\nstartxref\n10\n%%EOF\n"
        local new_pdf = "%PDF-1.4\nnew\nstartxref\n10\n%%EOF\n"
        helper.writeFile(dl_dest, old_pdf)

        Http.setDownloadHandler(function()
            return false, "server error", 500
        end)
        local dl_fail, dl_fail_err = Http.download("https://example.org/book.pdf", dl_dest, {
            file_type = "pdf",
            overwrite = true,
        })
        assert.is_nil(dl_fail)
        assert.is_not_nil(dl_fail_err)
        assert.equals(old_pdf, readFile(dl_dest))
        assert.is_false(fileExists(dl_dest .. ".part"))

        Http.setDownloadHandler(function(__, part_path)
            helper.writeFile(part_path, new_pdf)
            return true, nil, 200
        end)
        local dl_ok, dl_ok_err = Http.download("https://example.org/book.pdf", dl_dest, {
            file_type = "pdf",
            overwrite = true,
        })
        Http.setDownloadHandler(nil)
        assert.is_nil(dl_ok_err)
        assert.equals(dl_dest, dl_ok)
        assert.equals(new_pdf, readFile(dl_dest))
    end)

    it("sets TLS options on HTTPS LuaSec requests and catches unexpected request exceptions", function()
        local seen_req = nil
        package.preload["ssl.https"] = function()
            return {
                request = function(req)
                    seen_req = req
                    req.sink("ok")
                    req.sink(nil)
                    return 1, 200, {}
                end,
            }
        end
        package.loaded["ssl.https"] = nil
        local body, err = Http.getBody("https://example.org/tls-check")
        assert.is_nil(err)
        assert.equals("ok", body)
        assert.equals("any", seen_req.protocol)
        assert.equals("all", seen_req.options)

        package.preload["ssl.https"] = function()
            return {
                request = function()
                    error("unexpected ssl crash")
                end,
            }
        end
        package.loaded["ssl.https"] = nil
        local bad_body, bad_err = Http.getBody("https://example.org/tls-crash")
        assert.is_nil(bad_body)
        assert.matches("unexpected ssl crash", bad_err)
    end)
end)
