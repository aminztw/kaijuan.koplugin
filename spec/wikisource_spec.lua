local helper = require("spec.helper")

describe("Wikisource", function()
    local Wikisource
    local Http
    local Settings

    before_each(function()
        helper.reset()
        Wikisource = require("kaijuan.api.wikisource")
        Http = require("kaijuan.util.http")
        Settings = require("kaijuan.settings.settings")
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("builds search URL with variant parameter and pagination offset", function()
        local url = Wikisource.buildSearchUrl("三國演義", 2, "zh-hant")
        assert.matches("zh%.wikisource%.org/w/api%.php", url)
        assert.matches("sroffset=20", url)
        assert.matches("variant=zh%-hant", url)
    end)

    it("parses MediaWiki JSON with unicode escapes and filters disambiguation pages", function()
        local json = [[{"batchcomplete":"","continue":{"sroffset":20},"query":{"search":[{"ns":0,"title":"\u4e09\u570b\u6f14\u7fa9","pageid":7223,"size":12369,"snippet":"\u4e09\u570b\u6f14\u7fa9 \u4f5c\u8005\uff1a\u7f85\u8cab\u4e2d\u3000\u660e\u671d"},{"ns":0,"title":"\u4e09\u570b\u6f14\u7fa9 (\u6d88\u6b67\u7fa9)","pageid":1093044,"size":1234,"snippet":"disambig"}]}}]]
        local books, err, next_page = Wikisource.parseSearchResults(json, "epub")
        assert.is_nil(err)
        assert.equals(1, #books)
        assert.equals("三國演義", books[1].display_title)
        assert.equals("羅貫中", books[1].authors)
        assert.equals("ws_7223", books[1].id)
        assert.equals("epub", books[1].file_type)
        assert.equals(2, next_page)
    end)

    it("resolves WS-Export EPUB download URL with 90s timeout", function()
        local url, err, opts = Wikisource:resolveDownload({
            page_title = "道德經",
            display_title = "道德經",
            file_type = "epub",
        })
        assert.is_nil(err)
        assert.matches("^https://ws%-export%.wmcloud%.org/%?format=epub%-3&lang=zh&page=", url)
        assert.equals(90, opts.timeout)
        assert.equals("epub", opts.file_type)
    end)

    it("runs search() via Http stub", function()
        Settings:setScript("zh-hant")
        Http.setHandler(function(url)
            assert.matches("variant=zh%-hant", url)
            return [[{"query":{"search":[{"title":"\u9053\u5fb7\u7d93","pageid":1,"size":5000,"snippet":"\u4f5c\u8005\uff1a\u8001\u5b50"}]}}]],
                nil,
                200
        end)
        local books, err = Wikisource:search("道德經", 1)
        assert.is_nil(err)
        assert.equals(1, #books)
        assert.equals("道德經", books[1].display_title)
        assert.equals("老子", books[1].authors)
    end)

    it("enables categorized browsing with classics and live category pagination", function()
        assert.is_true(Wikisource.CAN_BROWSE)

        local root, rerr = Wikisource:browse()
        assert.is_nil(rerr)
        assert.equals(14, #root.folders)
        assert.equals("wikisource:classics", root.folders[1].url)
        assert.equals("必讀古典名著", root.folders[1].title)
        assert.equals("古典小說", root.folders[2].title)
        assert.equals("諸子百家", root.folders[6].title)
        assert.equals("儒道經典", root.folders[7].title)
        assert.equals("中醫典籍", root.folders[8].title)
        assert.equals("臺灣方志", root.folders[9].title)
        assert.equals("兵法謀略", root.folders[10].title)
        assert.equals("筆記隨筆", root.folders[11].title)
        assert.equals("科技與遊記", root.folders[12].title)
        assert.equals("古典戲曲", root.folders[13].title)
        assert.equals("公版白話文學", root.folders[14].title)

        local classics, cerr = Wikisource:browse("wikisource:classics")
        assert.is_nil(cerr)
        assert.is_false(Wikisource:needsOnline(nil))
        assert.is_false(Wikisource:needsOnline("wikisource:classics"))
        assert.is_true(Wikisource:needsOnline("wikisource:cat:Category:章回小說"))
        assert.equals("維基文庫 · 必讀古典名著", classics.title)
        assert.equals(20, #classics.books)
        assert.is_string(classics.books[1].page_title)
        assert.is_string(classics.books[1].authors)

        local cat_json = '{"continue":{"cmcontinue":"page|123"},"query":{"categorymembers":['
            .. '{"pageid":10,"title":"三國演義"},'
            .. '{"pageid":11,"title":"全唐詩/卷517"},'
            .. '{"pageid":12,"title":"某書 (消歧義)"}'
            .. "]}}"
        local parsed, perr, next_cont = Wikisource.parseCategoryResults(cat_json, "epub")
        assert.is_nil(perr)
        assert.equals(1, #parsed)
        assert.equals("三國演義", parsed[1].display_title)
        assert.equals("page|123", next_cont)

        Settings:setScript("zh-hant")
        Wikisource.clearCache()
        local cat_hits = 0
        Http.setHandler(function(url)
            cat_hits = cat_hits + 1
            assert.matches("list=categorymembers", url)
            assert.matches("variant=zh%-hant", url)
            return cat_json, nil, 200
        end)
        local page_data, berr = Wikisource:browse("wikisource:cat:Category:章回小說")
        assert.is_nil(berr)
        assert.equals(1, #page_data.books)
        assert.equals("wikisource:cat:Category:章回小說|cont:page|123", page_data.next_url)
        assert.equals(1, cat_hits)

        -- 5 分鐘內重複瀏覽相同分類會命中快取，不再打 API
        local cached_data = Wikisource:browse("wikisource:cat:Category:章回小說")
        assert.equals(1, #cached_data.books)
        assert.equals(1, cat_hits)

        Wikisource.clearCache()
        Wikisource:browse("wikisource:cat:Category:章回小說")
        assert.equals(2, cat_hits)

        local bad, bad_err = Wikisource:browse("wikisource:invalid")
        assert.is_nil(bad)
        assert.is_not_nil(bad_err)
    end)

    it("provides offline curated Confucian/Daoist, TCM, and Taiwan gazetteer shelves", function()
        local cases = {
            { key = "confucian_daoist", title = "維基文庫 · 儒道經典", must_have = "周易" },
            { key = "tcm_classics", title = "維基文庫 · 中醫典籍", must_have = "傷寒論" },
            { key = "taiwan_gazetteers", title = "維基文庫 · 臺灣方志", must_have = "臺灣通史" },
        }
        for __, c in ipairs(cases) do
            local url = "wikisource:" .. c.key
            assert.is_false(Wikisource:needsOnline(url))
            local shelf, err = Wikisource:browse(url)
            assert.is_nil(err)
            assert.equals(c.title, shelf.title)
            assert(#shelf.books >= 6)
            local found = false
            for __, b in ipairs(shelf.books) do
                if b.page_title == c.must_have then
                    found = true
                    break
                end
            end
            assert.is_true(found, "missing expected title: " .. c.must_have)
        end

        -- 確認黃帝內經（素問）的 page_title 對應真實維基文庫條目名稱
        local tcm = assert(Wikisource:browse("wikisource:tcm_classics"))
        assert.equals("黃帝內經素問", tcm.books[1].page_title)
        assert.equals("黃帝內經（素問）", tcm.books[1].display_title)

        -- 確認 WS-Export 可正確解析新分類書目下載網址
        local dl_url, dl_err, dl_opts = Wikisource:resolveDownload(tcm.books[1])
        assert.is_nil(dl_err)
        assert.matches("^https://ws%-export%.wmcloud%.org/%?format=epub%-3&lang=zh&page=", dl_url)
        assert.equals(90, dl_opts.timeout)

        -- 確認繁簡雙向本地過濾函式能正確匹配新分類書目
        local BrowserView = require("kaijuan.ui.browserview")
        local gaz = assert(Wikisource:browse("wikisource:taiwan_gazetteers"))
        local filtered = BrowserView.filterShelfItems(gaz, "台湾通史")
        assert.equals(1, #filtered.books)
        assert.equals("臺灣通史", filtered.books[1].page_title)
    end)

    it("provides offline curated military, essays, science/travel, opera, and vernacular shelves", function()
        local cases = {
            { key = "military_strategy", title = "維基文庫 · 兵法謀略", must_have = "孫子兵法", min = 7 },
            { key = "notes_essays", title = "維基文庫 · 筆記隨筆", must_have = "夢溪筆談", min = 8 },
            { key = "science_travel", title = "維基文庫 · 科技與遊記", must_have = "天工開物", min = 7 },
            { key = "classical_opera", title = "維基文庫 · 古典戲曲", must_have = "牡丹亭", min = 6 },
            { key = "vernacular_lit", title = "維基文庫 · 公版白話文學", must_have = "背影", min = 10 },
        }
        for __, c in ipairs(cases) do
            local url = "wikisource:" .. c.key
            assert.is_false(Wikisource:needsOnline(url))
            local shelf, err = Wikisource:browse(url)
            assert.is_nil(err)
            assert.equals(c.title, shelf.title)
            assert(#shelf.books >= c.min)
            local found = false
            for __, b in ipairs(shelf.books) do
                if b.page_title == c.must_have then
                    found = true
                    break
                end
            end
            assert.is_true(found, "missing expected title: " .. c.must_have)
        end

        -- 驗證繁簡雙向本地過濾
        local BrowserView = require("kaijuan.ui.browserview")
        local mil = assert(Wikisource:browse("wikisource:military_strategy"))
        local hit = BrowserView.filterShelfItems(mil, "孙子兵法")
        assert.equals(1, #hit.books)
        assert.equals("孫子兵法", hit.books[1].page_title)
    end)
end)
