local helper = require("spec.helper")

describe("OpenMuseum", function()
    local OpenMuseum
    local IndexStore

    before_each(function()
        helper.reset()
        IndexStore = require("kaijuan.util.index_store")
        OpenMuseum = require("kaijuan.api.openmuseum")
        OpenMuseum.clearCache()
    end)

    after_each(function()
        OpenMuseum.clearCache()
        helper.cleanup()
    end)

    it("classifies allowed open licenses and rejects ND / restricted / empty", function()
        local cases = {
            { "公眾領域標章（Public Domain Mark）", "PDM", true },
            { "CC0 1.0", "CC0", true },
            { "政府資料開放授權條款－第1版 OGDL-TW-1.0", "OGDL-TW-1.0", true },
            { "創用CC 姓名標示", "CC BY", true },
            { "創用CC 姓名標示-相同方式分享", "CC BY-SA", true },
            { "創用CC 姓名標示-非商業性", "CC BY-NC", true },
            { "創用CC 姓名標示-非商業性-相同方式分享", "CC BY-NC-SA", true },
            { "創用CC 姓名標示-非商業性-禁止改作", nil, false },
            { "CC BY-ND 4.0", nil, false },
            { "著作權利所有-可用於本站提供的服務", nil, false },
            { "著作權利所有-僅能瀏覽", nil, false },
            { "COPYRIGHT NOT EVALUATED", nil, false },
            { "UNDETERMINED", nil, false },
            { "", nil, false },
        }
        for __, c in ipairs(cases) do
            local code, allowed = OpenMuseum.classifyExhibitLicense(c[1])
            assert.equals(c[2], code, "license code mismatch for: " .. c[1])
            assert.equals(c[3], allowed, "license allowed mismatch for: " .. c[1])
        end
    end)

    it("sanitizes FAT32-unsafe characters in file titles", function()
        local safe = OpenMuseum.safeFileTitle('大庄村/故事: <2026>?*"水與土"|')
        assert.is_nil(safe:match('[/\\:*?"<>|]'))
        assert.is_true(#safe > 0)
    end)

    it("degrades interactive embed_html by stripping script/iframe and preserving text list", function()
        local raw = '<div>時間軸節點一<script>alert(1)</script><br/>時間軸節點二<iframe src="https://x"></iframe></div>'
        local degraded = OpenMuseum.degradeInteractiveHtml(raw)
        assert.is_nil(degraded:find("<script", 1, true))
        assert.is_nil(degraded:find("<iframe", 1, true))
        assert.is_not_nil(degraded:find("<ul>", 1, true))
        assert.is_not_nil(degraded:find("<li>時間軸節點一</li>", 1, true))
        assert.is_not_nil(degraded:find("<li>時間軸節點二</li>", 1, true))
    end)

    it("builds offline clean HTML with pure-CSS cover, restricted notice, and NC attribution footer", function()
        local eid = "7dfedcd694a6dd8684340e15b75dd835"
        local data = {
            front = {
                id = "front",
                type = "front",
                weight = 0,
                title = "伴水與土：大庄村的故事",
                desc = "濁水溪畔的土地記憶。",
            },
            ch1 = {
                id = "ch1",
                type = "basic",
                weight = 1,
                title = "發財樹生命史",
                desc = "大庄村的農作與水文變遷。",
                primaryObj = {
                    title = "開放授權展品",
                    desc = "這件展品可完整收錄圖說。",
                    fileLicence = "創用CC 姓名標示-非商業性",
                },
            },
            ch2 = {
                id = "ch2",
                type = "basic",
                weight = 2,
                title = "受限展品",
                desc = "章節正文仍保留。",
                primaryObj = {
                    title = "ND 展品",
                    desc = "這段受限圖說不可出現。",
                    fileLicence = "創用CC 姓名標示-非商業性-禁止改作",
                },
            },
            ch3 = {
                id = "ch3",
                type = "embed_html",
                weight = 3,
                title = "互動時間軸",
                embed_html = "<p>1990 紀錄</p><script>evil()</script>",
            },
            thanks = {
                id = "thanks",
                type = "thanks",
                weight = 99,
                desc = "策展人｜陳小明",
            },
        }

        local html, err = OpenMuseum.buildOfflineHtml("om_" .. eid, data, {
            title = "伴水與土：大庄村的故事",
            authors = "大庄社區團隊",
            license = "CC BY-NC",
            updated = "2026-12-30",
        })
        assert.is_nil(err)
        assert.is_not_nil(html:find('class="cover-page"', 1, true))
        assert.is_not_nil(html:find('<section id="intro">', 1, true))
        assert.is_not_nil(html:find("開放授權展品", 1, true))
        assert.is_nil(html:find("這段受限圖說不可出現", 1, true))
        assert.is_not_nil(html:find("部分展品受授權限制未收錄", 1, true))
        assert.is_nil(html:find("<script", 1, true))
        assert.is_not_nil(html:find("<li>1990 紀錄</li>", 1, true))
        assert.is_not_nil(html:find('<footer id="license">', 1, true))
        assert.is_not_nil(html:find("策展人｜陳小明", 1, true))
        assert.is_not_nil(html:find("https://openmuseum.tw/muse/exhibition/" .. eid, 1, true))
        assert.is_not_nil(html:find("僅供個人非商業閱讀", 1, true))

        -- 驗證僅輸出單一 <footer>，且不混入 data.gov.tw / OGDL-TW-1.0 預設頁尾
        local footer_count = 0
        for __ in html:gmatch("<footer[%s>]") do
            footer_count = footer_count + 1
        end
        assert.equals(1, footer_count)
        assert.is_nil(html:find("data.gov.tw", 1, true))
        assert.is_nil(html:find("OGDL-TW-1.0", 1, true))
    end)

    it("handles unmatched braces in exhibition JSON and decodes non-ASCII HTML entities", function()
        local HtmlBook = require("kaijuan.util.htmlbook")
        assert.equals("—", HtmlBook.decodeHtmlEntities("&#8212;"))
        assert.equals("中", HtmlBook.decodeHtmlEntities("&#x4E2D;"))
        assert.equals("—", HtmlBook.decodeHtmlEntities("&mdash;"))

        local tricky_html = '<div class="field field-name-field-exhibition-josn">'
            .. '<div class="field-item even">'
            .. '{"front":{"id":"front","type":"front","title":"含 { 括號的展名"}}'
            .. "</div></div>"
        local parsed, perr = OpenMuseum.extractExhibitionJson(tricky_html)
        assert.is_nil(perr)
        assert.equals("含 { 括號的展名", parsed.front.title)
    end)

    it("saves offline HTML atomically via Http.saveContent without overwriting existing file", function()
        local Http = require("kaijuan.util.http")
        local eid = "33333333333333333333333333333333"
        local mock_page = '<div class="field-name-field-exhibition-josn"><div class="field-item even">'
            .. '{"front":{"id":"front","type":"front","weight":0,"title":"原子寫入測試展","desc":"前言"},'
            .. '"ch1":{"id":"ch1","type":"text","weight":1,"title":"章節一","desc":"內文測試"},'
            .. '"thanks":{"id":"thanks","type":"thanks","weight":99,"desc":"測試團隊"}}'
            .. "</div></div>"
        Http.setHandler(function(url)
            return mock_page, nil, 200, url
        end)

        local book = {
            id = "om_" .. eid,
            title = "原子寫入測試展",
            authors = "測試館",
            license = "CC BY",
            download_url = OpenMuseum.exhibitionUrl(eid),
        }
        local dest = helper.TMP_ROOT .. "/om_atomic.html"
        local p1, err1 = OpenMuseum:saveBook(book, dest, dest .. ".part", { overwrite = false })
        assert.is_nil(err1)
        assert.equals(dest, p1)

        local p2, err2 = OpenMuseum:saveBook(book, dest, dest .. ".part", { overwrite = false })
        assert.is_nil(err2)
        assert.equals(helper.TMP_ROOT .. "/om_atomic (2).html", p2)
    end)

    it("browses by category chips and searches across cached index and MultiSearch", function()
        local MultiSearch = require("kaijuan.api.multisearch")
        local sample = '{"schema_version":1,"generated_at":"2099-01-01T00:00:00Z","total":2,"items":['
            .. '{"id":"om_11111111111111111111111111111111","t":"臺灣古蹟巡禮","a":"中研院","c":"history","l":"CC BY","u":"","s":"歷史簡介"},'
            .. '{"id":"om_22222222222222222222222222222222","t":"蘭嶼海洋生態","a":"科博館","c":"nature","l":"CC0","u":"","s":"自然簡介"}'
            .. "]}"
        assert.is_true((IndexStore.writeCachedText("openmuseum_index.json", sample)))

        local all_view = assert(OpenMuseum:browse("openmuseum:cat:all"))
        assert.equals(2, #all_view.books)
        assert.equals(5, #all_view.filter_chips)
        assert.equals(2, all_view.filter_chips[1].count)
        assert.equals(1, all_view.filter_chips[2].count)

        local nat_view = assert(OpenMuseum:browse("openmuseum:cat:nature"))
        assert.equals(1, #nat_view.books)
        assert.equals("蘭嶼海洋生態", nat_view.books[1].title)

        local books, serr = OpenMuseum:search("臺灣古蹟", 1)
        assert.is_nil(serr)
        assert.equals(1, #books)
        assert.equals("臺灣古蹟巡禮", books[1].title)

        local page2 = OpenMuseum:search("臺灣古蹟", 2)
        assert.equals(0, #page2)

        -- 驗證透過 MultiSearch 串接且支援繁簡雙向查詢
        local ms_hant = MultiSearch.search("臺灣古蹟", { sources = { "openmuseum" } })
        assert.equals(1, #ms_hant.books)
        assert.equals("臺灣古蹟巡禮", ms_hant.books[1].title)

        local ms_hans = MultiSearch.search("台湾古迹", { sources = { "openmuseum" } })
        assert.equals(1, #ms_hans.books)
        assert.equals("臺灣古蹟巡禮", ms_hans.books[1].title)
    end)
end)
