local helper = require("spec.helper")

local function readFile(path)
    local fh = assert(io.open(path, "rb"))
    local data = fh:read("*a")
    fh:close()
    return data
end

local function fileExists(path)
    local fh = io.open(path, "rb")
    if fh then
        fh:close()
        return true
    end
    return false
end

describe("CBETA", function()
    local Cbeta
    local Http

    before_each(function()
        helper.reset()
        Cbeta = require("kaijuan.api.cbeta")
        Http = require("kaijuan.util.http")
        Cbeta.clearCache()
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("loads cbeta_index.json offline with featured sutras placed first and multi-juan folders", function()
        assert.is_true(Cbeta.CAN_BROWSE)
        assert.is_false(Cbeta:needsOnline(nil))
        assert.is_false(Cbeta:needsOnline("cbeta:cat:featured"))

        local root, rerr = Cbeta:browse()
        assert.is_nil(rerr)
        assert(#root.folders >= 8)
        assert.equals("cbeta:cat:featured", root.folders[1].url)
        assert.matches("精選常用經典（11）", root.folders[1].title)

        local feat, ferr = Cbeta:browse("cbeta:cat:featured")
        assert.is_nil(ferr)
        assert.equals(11, #feat.books)
        assert.equals("T0235", feat.books[1].work)
        assert.is_true(feat.books[1].is_local_html)

        -- 超過 10 卷的大部頭經典應顯示為分卷資料夾
        local avat, aerr = Cbeta:browse("cbeta:cat:華嚴／寶積／涅槃部")
        assert.is_nil(aerr)
        assert(#avat.folders >= 3)
        local hy_folder = avat.folders[1]
        assert.equals("cbeta:work:T0278", hy_folder.url)
        local hy_juans, jerr = Cbeta:browse("cbeta:work:T0278")
        assert.is_nil(jerr)
        assert.equals(60, #hy_juans.books)
        assert.equals(1, hy_juans.books[1].juan)
        assert.equals(60, hy_juans.books[60].juan)
    end)

    it("supports bidirectional Traditional/Simplified offline search by title, alias, and work id", function()
        local calls = 0
        Http.setHandler(function(url)
            calls = calls + 1
            return nil, "offline", nil, url
        end)

        local books, err = Cbeta:search("金刚经", 1)
        assert.is_nil(err)
        assert.equals(0, calls)
        assert.equals(1, #books)
        assert.equals("T0235", books[1].work)

        local by_id = assert(Cbeta:search("T0251", 1))
        assert.equals(1, #by_id)
        assert.equals("般若波羅蜜多心經", by_id[1].display_title)

        local __, __, __, folders = Cbeta:search("华严经", 1)
        assert(#folders >= 2)
    end)

    it("stream-cleans CBETA TXT into h1/h2 TOC, readable paragraphs, pure CSS cover, and removes temp files", function()
        local sample_txt = table.concat({
            "T08n0235_p0748c16║卷第一",
            "T08n0235_p0748c17║",
            "T08n0235_p0748c18║第一品 法會因由分",
            "T08n0235_p0748c19║如是我聞：一時，佛在舍衛國祇樹給孤獨園。",
            "",
            "T08n0235_p0749a01║觀世音菩薩普門品",
            "T08n0235_p0749a02║一切有為法，如夢幻泡影，",
            "T08n0235_p0749a03║如露亦如電，應作如是觀。 <註>",
            "",
            "",
        }, "\n")

        local raw_path = helper.TMP_ROOT .. "/cbeta_sample.txt"
        helper.writeFile(raw_path, sample_txt)

        local body_html, perr = Cbeta.parseTxtFile(raw_path, { work = "T0235" })
        assert.is_nil(perr)
        assert.is_nil(body_html:find("T08n0235_p", 1, true))
        assert.matches("<h1>卷第一</h1>", body_html)
        assert.matches("<h2>第一品 法會因由分</h2>", body_html)
        assert.matches("<h2>觀世音菩薩普門品</h2>", body_html)
        assert.matches("&lt;註&gt;", body_html)

        local full_html = assert(Cbeta.renderSutraHtml({
            work = "T0235",
            title = "金剛般若波羅蜜經",
            display_title = "金剛般若波羅蜜經",
            authors = "姚秦 鳩摩羅什譯",
            juans = 1,
            juan = 0,
        }, body_html))
        assert.is_nil(full_html:find("<svg", 1, true))
        assert.matches('<div class="cover%-page">', full_html)
        assert.matches("CBETA 中華電子佛典", full_html)
        assert.matches("經號：T0235", full_html)
        assert.matches("非商業免費流通授權", full_html)
        assert.is_nil(full_html:find("OGDL%-TW%-1%.0"))

        local _, cover_end = full_html:find('<div class="cover%-page">.-</div>%s*</div>')
        assert.is_not_nil(cover_end)
        assert(full_html:find("<h1>", 1, true) > cover_end)

        -- 驗證 saveBook 清理暫存檔與覆蓋更新
        local dest = helper.TMP_ROOT .. "/cbeta_t0235.html"
        Http.setDownloadHandler(function(__, part_path)
            helper.writeFile(part_path, sample_txt)
            return true, nil, 200
        end)
        local book = {
            work = "T0235",
            juan = 0,
            juans = 1,
            title = "金剛經",
            display_title = "金剛經",
            authors = "姚秦 鳩摩羅什譯",
        }
        local saved, serr = Cbeta:saveBook(book, dest, dest .. ".part")
        assert.is_nil(serr)
        assert.equals(dest, saved)
        assert.matches("如是我聞", readFile(dest))
        assert.is_false(fileExists(dest .. ".raw.tmp"))
        assert.is_false(fileExists(dest .. ".raw.tmp.part"))

        -- 模擬更新失敗：保留舊檔且暫存檔已清除
        Http.setDownloadHandler(function()
            return false, "offline", 500
        end)
        local pf, errf = Cbeta:saveBook(book, dest, dest .. ".part", { overwrite = true })
        Http.setDownloadHandler(nil)
        assert.is_nil(pf)
        assert.is_not_nil(errf)
        assert.matches("如是我聞", readFile(dest))
        assert.is_false(fileExists(dest .. ".raw.tmp"))
    end)

    it("resolves local cbeta_index.json even when kaijuan_loader is not in package.loaded", function()
        local saved_loader = package.loaded["kaijuan_loader"]
        package.loaded["kaijuan_loader"] = nil
        local orig_path = package.path
        package.path = ""
        Cbeta.clearCache()
        local calls = 0
        Http.setHandler(function(url)
            calls = calls + 1
            return nil, "offline", nil, url
        end)

        local items, err = Cbeta.loadIndex()
        package.path = orig_path
        package.loaded["kaijuan_loader"] = saved_loader

        assert.is_nil(err)
        assert.equals(0, calls)
        assert.equals(28, #items)
    end)
end)
