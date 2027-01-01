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

    it("classifies linked anthology pages without hard-coded titles", function()
        local JSON = require("json")
        local function body(wikitext)
            return JSON.encode({
                parse = {
                    title = "collection",
                    wikitext = { ["*"] = wikitext },
                },
            })
        end

        local anthology = table.concat({
            "{{album header|title=詩選}}",
            "==五言古詩==",
            "# 作者一 [[甲詩]]",
            "# 作者二 [[乙詩]]",
            "# 作者三 [[丙詩]]",
            "# 作者四 [[丁詩]]",
            "# 作者五 [[戊詩]]",
            "# 作者六 [[己詩]]",
            "# 作者七 [[庚詩]]",
            "# 作者八 [[辛詩]]",
            "# 作者九 [[壬詩]]",
            "# 作者十 [[癸詩]]",
        }, "\n")
        local collection, err = Wikisource.parsePageStructure(body(anthology), "唐詩三百首", "wikisource")
        assert.is_nil(err)
        assert.equals("collection", collection.kind)
        assert.equals(10, #collection.entries)
        assert.equals("甲詩", collection.entries[1].page_title)
        assert.equals("甲詩", collection.entries[1].display_title)
        assert.is_true(collection.entries[1].is_chapter)
        assert.equals("五言古詩 · 唐詩三百首", collection.entries[1].description)

        local edition_book = anthology .. "\n{{header|title=全集|edition=yes}}"
        local book_kind = Wikisource.parsePageStructure(body(edition_book), "大型小說", "wikisource")
        assert.equals("book", book_kind.kind)
        assert.equals(0, #book_kind.entries)

        local versions = table.concat({
            "{{versions|title=史書}}",
            "==版本==",
            "*[[史書 (白文版)|白文版]]",
            "*[[史書 (注釋本)|注釋本]]",
        }, "\n")
        local version_group = Wikisource.parsePageStructure(body(versions), "史書", "wikisource")
        assert.equals("versions", version_group.kind)
        assert.equals(2, #version_group.entries)
        assert.equals("史書 (白文版)", version_group.entries[1].page_title)

        local mixed = table.concat({
            "{{header|title=短文}}",
            "這是一篇真正的正文，有大量文字。",
            "*[[無關參考一]]",
            "*[[無關參考二]]",
            "*[[無關參考三]]",
        }, "\n")
        local mixed_kind = Wikisource.parsePageStructure(body(mixed), "短文", "wikisource")
        assert.equals("book", mixed_kind.kind)
    end)

    it("groups linked sections and persists 24-hour structure analysis across subprocesses", function()
        local JSON = require("json")
        local body = JSON.encode({
            parse = {
                wikitext = {
                    ["*"] = table.concat({
                        "{{Collection header|title=古文}}",
                        "==卷一==",
                        "# 左傳 [[古文/卷1#甲篇|甲篇]]",
                        "# 左傳 [[古文/卷1#乙篇|乙篇]]",
                        "# 左傳 [[古文/卷1#丙篇|丙篇]]",
                        "# 左傳 [[古文/卷1#丁篇|丁篇]]",
                        "# 左傳 [[古文/卷1#戊篇|戊篇]]",
                        "# 左傳 [[古文/卷1#己篇|己篇]]",
                        "# 左傳 [[古文/卷1#庚篇|庚篇]]",
                        "# 左傳 [[古文/卷1#辛篇|辛篇]]",
                    }, "\n"),
                },
            },
        })
        local hits = 0
        Http.setHandler(function(url)
            hits = hits + 1
            assert.matches("action=parse", url)
            assert.matches("prop=wikitext|sections", url)
            return body, nil, 200
        end)

        local first, first_err = Wikisource.fetchPageStructure("wikisource", "古文")
        local second, second_err = Wikisource.fetchPageStructure("wikisource", "古文")
        assert.is_nil(first_err)
        assert.is_nil(second_err)
        assert.equals("collection", first.kind)
        assert.equals(8, #first.entries)
        assert.equals(first, second)
        assert.equals(1, hits)
        assert.equals("古文/卷1#甲篇", first.entries[1].page_title)
        assert.equals("甲篇", first.entries[1].display_title)
        assert.equals("卷一 · 古文", first.entries[1].description)

        package.loaded["kaijuan.api.wikisource"] = nil
        local fresh_wikisource = require("kaijuan.api.wikisource")
        local third, third_err = fresh_wikisource.fetchPageStructure("wikisource", "古文")
        assert.is_nil(third_err)
        assert.equals("collection", third.kind)
        assert.equals(8, #third.entries)
        assert.equals(1, hits)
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
        assert.equals("維基開放書庫", root.title)
        assert.equals(4, #root.folders)
        assert.equals("wikisource:site:wikisource", root.folders[1].url)
        assert.equals("維基文庫", root.folders[1].title)
        assert.equals("wikisource:site:wikivoyage", root.folders[2].url)
        assert.equals("維基導遊", root.folders[2].title)
        assert.equals("wikisource:site:wikibooks", root.folders[3].url)
        assert.equals("維基教科書", root.folders[3].title)
        assert.equals("wikisource:site:wikipedia", root.folders[4].url)
        assert.equals("維基百科", root.folders[4].title)

        local ws_root, ws_err = Wikisource:browse("wikisource:site:wikisource")
        assert.is_nil(ws_err)
        assert.equals(14, #ws_root.folders)
        assert.equals("wikisource:classics", ws_root.folders[1].url)
        assert.equals("必讀古典名著", ws_root.folders[1].title)
        assert.equals("古典小說", ws_root.folders[2].title)
        assert.equals("諸子百家", ws_root.folders[6].title)
        assert.equals("儒道經典", ws_root.folders[7].title)
        assert.equals("中醫典籍", ws_root.folders[8].title)
        assert.equals("臺灣方志", ws_root.folders[9].title)
        assert.equals("兵法謀略", ws_root.folders[10].title)
        assert.equals("筆記隨筆", ws_root.folders[11].title)
        assert.equals("科技與遊記", ws_root.folders[12].title)
        assert.equals("古典戲曲", ws_root.folders[13].title)
        assert.equals("公版白話文學", ws_root.folders[14].title)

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

    it("defines table-driven Wikimedia sites and builds API URLs with UA and guardrails", function()
        assert.equals(4, #Wikisource.WIKIMEDIA_SITES)
        assert.equals("wsexport", Wikisource.getSite("wikisource").export_mode)
        assert.equals("clean_html", Wikisource.getSite("wikivoyage").export_mode)
        assert.equals("clean_html", Wikisource.getSite("wikibooks").export_mode)
        assert.equals("clean_html", Wikisource.getSite("wikipedia").export_mode)

        local ua = Wikisource.getUserAgent()
        assert.matches("^kaijuan%.koplugin/%d+%.%d+", ua)
        assert.matches("github%.com/aminztw/kaijuan%.koplugin", ua)

        local parse_url = Wikisource.buildParseUrl("京都", "wikivoyage")
        assert.matches("zh%.wikivoyage%.org/w/api%.php", parse_url)
        assert.matches("action=parse", parse_url)
        assert.matches("redirects=1", parse_url)
        assert.matches("disableeditsection=1", parse_url)
        assert.matches("variant=zh%-tw", parse_url)
        assert.matches("utf8=1", parse_url)

        local ps_url = Wikisource.buildPrefixSearchUrl("Python", "wikibooks")
        assert.matches("zh%.wikibooks%.org/w/api%.php", ps_url)
        assert.matches("list=prefixsearch", ps_url)
        assert.matches("pslimit=50", ps_url)

        -- 非 wikisource 站點嚴禁呼叫 WS Export
        local bad_url, bad_err = Wikisource:resolveDownload({
            wiki_site = "wikipedia",
            page_title = "京都",
        })
        assert.is_nil(bad_url)
        assert.is_not_nil(bad_err)
    end)

    it("deduplicates by (site_id, pageid), prevents filename collisions, and degrades on errors", function()
        local Book = require("kaijuan.api.book")
        Http.setHandler(function(url, opts)
            assert.matches("^kaijuan%.koplugin/", opts.user_agent or "")
            assert.equals(8, opts.timeout)
            if url:find("zh.wikivoyage.org", 1, true) then
                return '{"query":{"search":[{"pageid":100,"title":"京都"},{"pageid":100,"title":"京都"}]}}', nil, 200
            elseif url:find("zh.wikipedia.org", 1, true) then
                return '{"query":{"search":[{"pageid":100,"title":"京都"}]}}', nil, 200
            elseif url:find("zh.wikibooks.org", 1, true) then
                return nil, "timeout", nil
            end
            return '{"query":{"search":[{"pageid":200,"title":"洛陽伽藍記"}]}}', nil, 200
        end)

        local res = Wikisource.searchAllSites("京都", 5)
        assert.equals(3, #res.books)
        assert.equals(1, #res.errors)
        assert.equals("wikibooks", res.errors[1].source_id)

        local voyage_book, wiki_book
        for __, b in ipairs(res.books) do
            if b.wiki_site == "wikivoyage" then
                voyage_book = b
            elseif b.wiki_site == "wikipedia" then
                wiki_book = b
            end
        end
        assert.is_not_nil(voyage_book)
        assert.is_not_nil(wiki_book)
        assert.equals("[導遊] 京都", voyage_book.display_title)
        assert.equals("[百科] 京都", wiki_book.display_title)
        assert.equals("[導遊] 京都.html", Book.fileName(voyage_book))
        assert.equals("[百科] 京都.html", Book.fileName(wiki_book))
        assert.is_true(voyage_book.is_local_html)
        assert.is_true(wiki_book.is_local_html)
    end)

    it("cleans Wikimedia HTML safely without breaking nested divs and adds CC BY-SA 4.0 footer", function()
        local raw = table.concat({
            "<!-- secret comment -->",
            "<script>alert(1)</script>",
            "<style>.x{color:red}</style>",
            "<noscript>enable js</noscript>",
            '<div class="outer" onclick="evil()"><div class="inner" onmouseover=\'bad()\'><p>京都位於<a href="/wiki/日本">日本</a>關西。</p></div></div>',
            '<img src="foo.jpg" alt="photo"/>',
            '<iframe src="https://evil.test"></iframe>',
            '<audio src="a.mp3"></audio>',
            '<video src="v.mp4"></video>',
            '<object data="x"></object><embed src="y"/><svg onload="x()"></svg>',
        }, "\n")

        local cleaned = Wikisource.cleanWikiHtml(raw)
        assert.is_nil(cleaned:find("secret comment", 1, true))
        assert.is_nil(cleaned:find("<script", 1, true))
        assert.is_nil(cleaned:find("<style", 1, true))
        assert.is_nil(cleaned:find("<noscript", 1, true))
        assert.is_nil(cleaned:find("<img", 1, true))
        assert.is_nil(cleaned:find("<iframe", 1, true))
        assert.is_nil(cleaned:find("<audio", 1, true))
        assert.is_nil(cleaned:find("<video", 1, true))
        assert.is_nil(cleaned:find("<object", 1, true))
        assert.is_nil(cleaned:find("<embed", 1, true))
        assert.is_nil(cleaned:find("<svg", 1, true))
        assert.is_nil(cleaned:find("onclick", 1, true))
        assert.is_nil(cleaned:find("onmouseover", 1, true))
        assert.is_nil(cleaned:find("<a ", 1, true))
        assert.is_not_nil(cleaned:find("京都位於日本關西。", 1, true))
        assert.is_not_nil(cleaned:find('<div class="outer">', 1, true))
        assert.is_not_nil(cleaned:find('<div class="inner">', 1, true))

        local html, err = Wikisource.renderCleanHtml("wikivoyage", "京都", raw, {
            download_date = "2026-12-29",
        })
        assert.is_nil(err)
        assert.is_not_nil(html:find(".navbox", 1, true))
        assert.is_not_nil(html:find("display: none;", 1, true))
        assert.is_not_nil(html:find("CC BY-SA 4.0", 1, true))
        assert.is_not_nil(html:find("維基導遊", 1, true))
        assert.is_not_nil(html:find("zh.wikivoyage.org", 1, true))
        assert.is_not_nil(html:find("2026-12-29", 1, true))
    end)

    it("parses wikibooks prefixsearch subpages and saves clean HTML atomically via saveBook", function()
        local ps_json = '{"query":{"prefixsearch":['
            .. '{"pageid":1,"title":"Python"},'
            .. '{"pageid":2,"title":"Python/第一章"},'
            .. '{"pageid":3,"title":"Python/第二章"}'
            .. "]}}"
        local chapters, perr = Wikisource.parsePrefixSearchResults(ps_json, "Python", "wikibooks")
        assert.is_nil(perr)
        assert.equals(2, #chapters)
        assert.equals("Python/第一章", chapters[1].page_title)
        assert.equals("[教科書] 第一章", chapters[1].display_title)
        assert.is_true(chapters[1].is_chapter)

        local tmp_dest = os.tmpname() .. ".html"
        Http.setHandler(function(url)
            assert.matches("action=parse", url)
            assert.matches("redirects=1", url)
            assert.matches("variant=zh%-tw", url)
            return '{"parse":{"title":"京都","displaytitle":"京都","text":{"*":"<p>古都散策</p><a href=\\"x\\">清水寺</a>"}}}',
                nil,
                200
        end)

        local saved, serr = Wikisource:saveBook({
            wiki_site = "wikivoyage",
            page_title = "京都",
        }, tmp_dest, tmp_dest .. ".part", { overwrite = true })
        assert.is_nil(serr)
        assert.equals(tmp_dest, saved)
        local fh = assert(io.open(saved, "rb"))
        local content = fh:read("*a")
        fh:close()
        os.remove(saved)
        assert.is_not_nil(content:find("古都散策", 1, true))
        assert.is_not_nil(content:find("清水寺", 1, true))
        assert.is_nil(content:find("<a ", 1, true))
        assert.is_not_nil(content:find("CC BY-SA 4.0", 1, true))
    end)

    it("provides hybrid offline curated categories and live categorymembers for wikivoyage, wikibooks, and wikipedia", function()
        local wv, wv_err = Wikisource:browse("wikisource:site:wikivoyage")
        assert.is_nil(wv_err)
        assert.equals(6, #wv.folders)
        assert.is_false(Wikisource:needsOnline("wikisource:site:wikivoyage:tw"))
        assert.is_true(Wikisource:needsOnline("wikisource:site:wikivoyage:cat:Category:台灣城市"))

        local wv_tw = assert(Wikisource:browse("wikisource:site:wikivoyage:tw"))
        assert.equals(12, #wv_tw.books)
        assert.equals("[導遊] 臺北", wv_tw.books[1].display_title)

        local wb, wb_err = Wikisource:browse("wikisource:site:wikibooks")
        assert.is_nil(wb_err)
        assert.equals(4, #wb.folders)
        assert.is_false(Wikisource:needsOnline("wikisource:site:wikibooks:cs"))
        local wb_cs = assert(Wikisource:browse("wikisource:site:wikibooks:cs"))
        assert.equals(10, #wb_cs.books)
        assert.equals("[教科書] Python", wb_cs.books[1].display_title)

        local wp, wp_err = Wikisource:browse("wikisource:site:wikipedia")
        assert.is_nil(wp_err)
        assert.equals(6, #wp.folders)
        assert.is_false(Wikisource:needsOnline("wikisource:site:wikipedia:tw"))
        assert.is_true(Wikisource:needsOnline("wikisource:site:wikipedia:cat:Category:典範條目"))

        local wp_tw = assert(Wikisource:browse("wikisource:site:wikipedia:tw"))
        assert.equals(12, #wp_tw.books)
        assert.equals("[百科] 臺灣歷史", wp_tw.books[1].display_title)

        -- 驗證線上分類複用 categorymembers 與快取
        Wikisource.clearCache()
        local hits = 0
        Http.setHandler(function(url)
            hits = hits + 1
            assert.matches("zh%.wikipedia%.org/w/api%.php", url)
            assert.matches("list=categorymembers", url)
            return '{"continue":{"cmcontinue":"page|99"},"query":{"categorymembers":['
                .. '{"pageid":42,"title":"臺灣鐵路"}]} }',
                nil,
                200
        end)
        local fa, fa_err = Wikisource:browse("wikisource:site:wikipedia:cat:Category:典範條目")
        assert.is_nil(fa_err)
        assert.equals(1, #fa.books)
        assert.equals("[百科] 臺灣鐵路", fa.books[1].display_title)
        assert.equals("html", fa.books[1].file_type)
        assert.equals("wikisource:site:wikipedia:cat:Category:典範條目|cont:page|99", fa.next_url)
        assert.equals(1, hits)

        Wikisource:browse("wikisource:site:wikipedia:cat:Category:典範條目")
        assert.equals(1, hits)
    end)
end)
