local helper = require("spec.helper")

describe("Tcmb", function()
    local Tcmb
    local Http

    before_each(function()
        helper.reset()
        Http = require("kaijuan.util.http")
        Tcmb = require("kaijuan.api.tcmb")
        Tcmb.clearCache()
    end)

    after_each(function()
        Tcmb.clearCache()
        helper.cleanup()
    end)

    it("classifies allowed open licenses and rejects ND / restricted / empty", function()
        local cases = {
            { "OGDL", "OGDL-TW-1.0", true },
            { "政府資料開放授權條款－第1版", "OGDL-TW-1.0", true },
            { "CC0", "CC0", true },
            { "CC0 1.0", "CC0", true },
            { "PDM", "PDM", true },
            { "Public Domain Mark", "PDM", true },
            { "公眾領域標章", "PDM", true },
            { "CC BY", "CC BY", true },
            { "CC BY-SA", "CC BY-SA", true },
            { "CC BY-NC", "CC BY-NC", true },
            { "CC BY-NC-SA", "CC BY-NC-SA", true },
            { "創用CC 姓名標示-非商業性", "CC BY-NC", true },
            { "CC BY-ND", nil, false },
            { "CC BY-NC-ND 3.0", nil, false },
            { "創用CC 姓名標示-禁止改作", nil, false },
            { "All Rights Reserved", nil, false },
            { "著作權利所有", nil, false },
            { "僅限本站瀏覽", nil, false },
            { "UNDETERMINED", nil, false },
            { "", nil, false },
            { nil, nil, false },
        }
        for __, c in ipairs(cases) do
            local code, allowed = Tcmb.classifyLicense(c[1])
            assert.equals(c[2], code, "license code mismatch for: " .. tostring(c[1]))
            assert.equals(c[3], allowed, "license allowed mismatch for: " .. tostring(c[1]))
        end
    end)

    it("returns 9 official themes offline at root and marks subject pages as online", function()
        assert.is_false(Tcmb:needsOnline(nil))
        assert.is_false(Tcmb:needsOnline(""))
        assert.is_false(Tcmb:needsOnline("tcmb:root"))
        assert.is_true(Tcmb:needsOnline("tcmb:subject:ART_AND_HUMANITY:0"))

        local root, err = Tcmb:browse(nil)
        assert.is_nil(err)
        assert.equals(9, #root.folders)
        assert.equals("tcmb:subject:ART_AND_HUMANITY:0", root.folders[1].url)
        assert.equals("tcmb:subject:OTHER:0", root.folders[9].url)
        assert.equals(0, #root.books)
        assert.is_nil(root.next_url)

        local bad, bad_err = Tcmb:browse("tcmb:subject:INVALID:0")
        assert.is_nil(bad)
        assert.is_not_nil(bad_err)
    end)

    it("fetches subject pages, filters non-open rows, prepends anthology, paginates, and caches", function()
        local sample = [[
        {
          "total": 45,
          "rows": [
            {
              "id": 101,
              "title": "1970年代津沙村內的孩童活動",
              "description": "<p>馬祖聚落裡的童玩與音樂記憶。</p><script>alert(1)</script><p>第二段說明。</p>",
              "createDept": "連江縣政府文化處",
              "contentLicense": "OGDL",
              "lastUpdateDate": "2020-08-27T15:35:49.7",
              "keywords": ["南竿鄉", "津沙村"],
              "tcmbUrl": "https://tcmb.culture.tw/zh-tw/detail?indexCode=Culture_Event&id=155663"
            },
            {
              "id": 102,
              "title": "受限授權條目",
              "description": "<p>不應出現的內容。</p>",
              "createDept": "測試館",
              "contentLicense": "CC BY-ND",
              "tcmbUrl": "https://tcmb.culture.tw/zh-tw/detail?id=102"
            },
            {
              "id": 103,
              "title": "老街磚雕工藝",
              "description": "<p>紅磚建築上的傳統裝飾故事。</p>",
              "createDept": "彰化縣文化局",
              "contentLicense": "CC BY-NC",
              "lastUpdateDate": "2023-05-12T10:00:00",
              "tcmbUrl": "https://tcmb.culture.tw/zh-tw/detail?id=103"
            }
          ]
        }
        ]]
        local calls = 0
        Http.setHandler(function(url)
            calls = calls + 1
            if url:find("subject=ART_AND_HUMANITY&page=0&size=20", 1, true) then
                return sample, nil, 200, url
            elseif url:find("subject=ART_AND_HUMANITY&page=2&size=20", 1, true) then
                return sample, nil, 200, url
            end
            return nil, "unexpected url: " .. tostring(url), 404, url
        end)

        local p0, err0 = Tcmb:browse("tcmb:subject:ART_AND_HUMANITY:0")
        assert.is_nil(err0)
        assert.equals(1, calls)
        -- 2 篇開放授權 + 1 本置頂合輯 = 3
        assert.equals(3, #p0.books)
        assert.is_not_nil(p0.books[1].title:find("精選合輯（2 篇）", 1, true))
        assert.equals("1970年代津沙村內的孩童活動", p0.books[2].title)
        assert.equals("OGDL-TW-1.0", p0.books[2].license)
        assert.equals("2020", p0.books[2].year)
        assert.equals("老街磚雕工藝", p0.books[3].title)
        assert.matches("非商業", p0.books[3].description)
        assert.equals("tcmb:subject:ART_AND_HUMANITY:1", p0.next_url)

        -- 第二次讀取同頁應命中快取
        local p0_cached = assert(Tcmb:browse("tcmb:subject:ART_AND_HUMANITY:0"))
        assert.equals(1, calls)
        assert.equals(3, #p0_cached.books)

        -- 第 3 頁（index=2）：(2+1)*20 = 60 >= 45，next_url 為 nil
        local p2, err2 = Tcmb:browse("tcmb:subject:ART_AND_HUMANITY:2")
        assert.is_nil(err2)
        assert.is_nil(p2.next_url)

        -- saveBook 輸出潔淨離線 HTML（合輯含目錄與來源、單篇含機關／授權／原始網址且不含 <script>）
        local function readAll(path)
            local f = assert(io.open(path, "rb"))
            local content = f:read("*a")
            f:close()
            return content
        end

        local anth_dest = helper.TMP_ROOT .. "/tcmb_anth.html"
        local saved_anth, a_err = Tcmb:saveBook(p0.books[1], anth_dest, anth_dest .. ".part", { overwrite = true })
        assert.is_nil(a_err)
        local anth_html = readAll(saved_anth)
        assert.is_not_nil(anth_html:find('class="toc"', 1, true))
        assert.is_not_nil(anth_html:find("連江縣政府文化處", 1, true))
        assert.is_not_nil(anth_html:find("彰化縣文化局", 1, true))
        assert.is_nil(anth_html:find("受限授權條目", 1, true))
        assert.is_nil(anth_html:find("<script", 1, true))
        assert.is_not_nil(anth_html:find("tcmb.culture.tw", 1, true))

        local single_dest = helper.TMP_ROOT .. "/tcmb_single.html"
        local saved_single, s_err = Tcmb:saveBook(p0.books[2], single_dest, single_dest .. ".part", { overwrite = true })
        assert.is_nil(s_err)
        local single_html = readAll(saved_single)
        assert.is_not_nil(single_html:find("1970年代津沙村內的孩童活動", 1, true))
        assert.is_not_nil(single_html:find("連江縣政府文化處", 1, true))
        assert.is_not_nil(single_html:find("OGDL-TW-1.0", 1, true))
        assert.is_not_nil(single_html:find("Culture_Event", 1, true))
        assert.is_nil(single_html:find("<script", 1, true))
    end)

    it("searches themes offline in both Traditional and Simplified Chinese", function()
        local calls = 0
        Http.setHandler(function(url)
            calls = calls + 1
            return nil, "offline", nil, url
        end)

        local books, err, next_page, folders = Tcmb:search("藝術", 1)
        assert.is_nil(err)
        assert.is_nil(next_page)
        assert.equals(0, calls)
        assert.equals(0, #books)
        assert.equals(1, #folders)
        assert.equals("tcmb:subject:ART_AND_HUMANITY:0", folders[1].url)

        local MultiSearch = require("kaijuan.api.multisearch")
        local ms_rel = MultiSearch.search("民俗與宗教", { sources = { "tcmb" } })
        assert.equals(0, calls)
        assert.equals(1, #ms_rel.folders)
        assert.equals("tcmb:subject:CULTURE_AND_RELIGION:0", ms_rel.folders[1].url)

        -- 繁簡轉換：簡體「艺术」也能命中「藝術與人文」
        local ms_s = MultiSearch.search("艺术", { sources = { "tcmb" } })
        assert.equals(0, calls)
        assert.equals(1, #ms_s.folders)
        assert.equals("tcmb:subject:ART_AND_HUMANITY:0", ms_s.folders[1].url)

        local _, __, ___, f2 = Tcmb:search("藝術", 2)
        assert.is_nil(f2)
    end)
end)
