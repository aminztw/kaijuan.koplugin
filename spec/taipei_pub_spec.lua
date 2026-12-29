local helper = require("spec.helper")

local SAMPLE_MANIFEST_V1 = [[
{
  "schema_version": 1,
  "generated_at": "2099-01-01T00:00:00Z",
  "source": "data.taipei",
  "license": "OGDL-TW-1.0",
  "pdf_base": "https://data.taipei/api/dataset/",
  "total": 4,
  "categories": [
    {"id":"taipei_wenxian","name":"臺北文獻","desc":"《臺北文獻》直字與季刊歷期全文","f":"wenxian.json","n":1,"u":"wxhash01"},
    {"id":"taipei_culture","name":"文史藝術","desc":"文獻館、文化局、美術館、客委會與市圖專書","f":"culture.json","n":2,"u":"cuhash01"},
    {"id":"taipei_science","name":"科普自然","desc":"動物園雜誌、臺北星空、防災與健康手冊","f":"science.json","n":1,"u":"schash01"},
    {"id":"taipei_city","name":"城市生活","desc":"《臺北畫刊》、河堤城市故事與生活指南","f":"city.json","n":0,"u":"cihash01"}
  ]
}
]]

local SAMPLE_MANIFEST_V2 = [[
{
  "schema_version": 1,
  "generated_at": "2099-01-02T00:00:00Z",
  "source": "data.taipei",
  "license": "OGDL-TW-1.0",
  "pdf_base": "https://data.taipei/api/dataset/",
  "total": 4,
  "categories": [
    {"id":"taipei_wenxian","name":"臺北文獻","desc":"《臺北文獻》直字與季刊歷期全文","f":"wenxian.json","n":1,"u":"wxhash02"},
    {"id":"taipei_culture","name":"文史藝術","desc":"文獻館、文化局、美術館、客委會與市圖專書","f":"culture.json","n":2,"u":"cuhash01"},
    {"id":"taipei_science","name":"科普自然","desc":"動物園雜誌、臺北星空、防災與健康手冊","f":"science.json","n":1,"u":"schash01"},
    {"id":"taipei_city","name":"城市生活","desc":"《臺北畫刊》、河堤城市故事與生活指南","f":"city.json","n":0,"u":"cihash01"}
  ]
}
]]

local SAMPLE_WENXIAN_V1 = [[
{
  "schema_version": 1,
  "id": "taipei_wenxian",
  "u": "wxhash01",
  "license": "OGDL-TW-1.0",
  "pdf_base": "https://data.taipei/api/dataset/",
  "items": [
    {
      "id": "tp_wx237",
      "t": "臺北文獻直字第237期",
      "a": "臺北市立文獻館",
      "u": "2026-12-21",
      "s": "收錄臺北歷史研究論文",
      "p": "abcd-1234/efgh-5678"
    }
  ]
}
]]

local SAMPLE_WENXIAN_V2 = [[
{
  "schema_version": 1,
  "id": "taipei_wenxian",
  "u": "wxhash02",
  "license": "OGDL-TW-1.0",
  "pdf_base": "https://data.taipei/api/dataset/",
  "items": [
    {
      "id": "tp_wx238",
      "t": "臺北文獻直字第238期",
      "a": "臺北市立文獻館",
      "u": "2026-12-30",
      "s": "最新一期臺北文獻",
      "p": "newp-1234/newr-5678"
    }
  ]
}
]]

local SAMPLE_CULTURE = [[
{
  "schema_version": 1,
  "id": "taipei_culture",
  "u": "cuhash01",
  "license": "OGDL-TW-1.0",
  "pdf_base": "https://data.taipei/api/dataset/",
  "items": [
    {
      "id": "tp_multi2",
      "t": "二二八人物志：試題/史料*合輯?",
      "a": "臺北二二八紀念館",
      "u": "2025-02-28",
      "s": "",
      "l": "CC BY-NC 3.0",
      "pdfs": [
        { "l": "上冊", "p": "m228-1111/vol1-aaaa" },
        { "l": "下冊", "p": "m228-1111/vol2-bbbb" }
      ]
    },
    {
      "id": "tp_big6",
      "t": "臺北市志",
      "a": "臺北市立文獻館",
      "u": "2024-01-10",
      "s": "多冊地方志",
      "n": 5,
      "f": "items/tp_big6.json",
      "vu": "bighash1"
    },
    {
      "id": "tp_unsafe",
      "t": "不安全網址項目",
      "a": "測試機關",
      "u": "2024-01-01",
      "s": "",
      "p": "http://insecure.example/a.pdf"
    }
  ]
}
]]

local SAMPLE_BIG6_DETAIL = [[
{
  "u": "bighash1",
  "pdf_base": "https://data.taipei/api/dataset/",
  "pdfs": [
    { "l": "第1冊", "p": "big6-0001/v1-0001" },
    { "l": "第2冊", "p": "big6-0001/v2-0002" },
    { "l": "第3冊", "p": "big6-0001/v3-0003" },
    { "l": "第4冊", "p": "big6-0001/v4-0004" },
    { "l": "第5冊", "p": "big6-0001/v5-0005" }
  ]
}
]]

describe("Taipei Open Data split publications (data.taipei)", function()
    local DataGov
    local Http
    local ZhUtil
    local Book
    local UIKit
    local BookDialog
    local IndexStore
    local Settings

    before_each(function()
        helper.reset()
        DataGov = require("kaijuan.api.datagov")
        Http = require("kaijuan.util.http")
        ZhUtil = require("kaijuan.util.zhutil")
        Book = require("kaijuan.api.book")
        UIKit = require("kaijuan.ui.uikit")
        BookDialog = require("kaijuan.ui.bookdialog")
        IndexStore = require("kaijuan.util.index_store")
        Settings = require("kaijuan.settings.settings")
        Settings:reset()
        DataGov.clearCache()
        Http.setHandler(nil)
    end)

    after_each(function()
        UIKit._setDepsForTest(nil)
        Http.setHandler(nil)
        DataGov.clearCache()
        helper.cleanup()
    end)

    it("expands compressed PDF identifiers and rejects insecure HTTP URLs", function()
        assert.equals(
            "https://data.taipei/api/dataset/abcd-1234/resource/efgh-5678/download",
            DataGov.expandTaipeiPdfUrl("abcd-1234/efgh-5678")
        )
        assert.equals(
            "https://data.taipei/other/doc.pdf",
            DataGov.expandTaipeiPdfUrl("https://data.taipei/other/doc.pdf")
        )
        assert.is_nil(DataGov.expandTaipeiPdfUrl("http://insecure.example/a.pdf"))
        assert.is_nil(DataGov.expandTaipeiPdfUrl("javascript:alert(1)"))
    end)

    it("parses manifest and category split JSON (1-PDF, 2-4 PDF, 5+ PDF external ref)", function()
        local manifest, m_err = DataGov.parseTaipeiPubManifest(SAMPLE_MANIFEST_V1)
        assert.is_nil(m_err)
        assert.equals(4, #manifest.categories)
        assert.equals("wxhash01", manifest.categories[1].u)

        local doc, c_err = DataGov.parseTaipeiPubCategoryJson(SAMPLE_CULTURE, manifest.pdf_base)
        assert.is_nil(c_err)
        -- unsafe http entry dropped; 2 valid entries remain
        assert.equals(2, #doc.items)
        assert.equals("tp_multi2", doc.items[1].id)
        assert.equals(2, #doc.items[1].pdfs)
        assert.equals(
            "https://data.taipei/api/dataset/m228-1111/resource/vol1-aaaa/download",
            doc.items[1].pdfs[1].url
        )
        assert.equals("tp_big6", doc.items[2].id)
        assert.equals("items/tp_big6.json", doc.items[2].f)
        assert.equals("bighash1", doc.items[2].vu)
        assert.equals(5, doc.items[2].n)
    end)

    it("expands simplified/traditional queries with 獻/献 and 畫/画 pairs", function()
        local expanded = ZhUtil.expandQuery("台北文献")
        local found = {}
        for __, v in ipairs(expanded) do
            found[v] = true
        end
        assert.is_true(found["台北文献"])
        assert.is_true(found["臺北文獻"])

        local expanded2 = ZhUtil.expandQuery("台北画刊")
        local found2 = {}
        for __, v in ipairs(expanded2) do
            found2[v] = true
        end
        assert.is_true(found2["臺北畫刊"])
    end)

    it("loads manifest offline, fetches split & multi-volume detail on demand, and honors u-hash invalidation", function()
        IndexStore.writeCachedText("taipei_pub/manifest.json", SAMPLE_MANIFEST_V1)
        DataGov.clearCache()

        -- Manifest browse is always offline
        assert.is_false(DataGov:needsOnline("datagov:taipei_pub"))
        local root, err = DataGov:browse("datagov:taipei_pub")
        assert.is_nil(err)
        assert.equals(4, #root.folders)
        assert.equals("datagov:taipei_pub:taipei_wenxian", root.folders[1].url)

        -- First category load hits network and writes cache
        local calls = {}
        Http.setHandler(function(url)
            table.insert(calls, url)
            if url:match("wenxian%.json$") then
                return (#calls == 1) and SAMPLE_WENXIAN_V1 or SAMPLE_WENXIAN_V2, nil, 200, url
            elseif url:match("culture%.json$") then
                return SAMPLE_CULTURE, nil, 200, url
            elseif url:match("items/tp_big6%.json$") then
                return SAMPLE_BIG6_DETAIL, nil, 200, url
            end
            return nil, "HTTP 404", 404, url
        end)

        assert.is_true(DataGov:needsOnline("datagov:taipei_pub:taipei_wenxian"))
        local wx1, wx1_err = DataGov:browse("datagov:taipei_pub:taipei_wenxian")
        assert.is_nil(wx1_err)
        assert.equals(1, #calls)
        assert.equals("tp_wx237", wx1.books[1].id)
        assert.matches("臺北市資料大平臺", wx1.books[1].description)
        assert.matches("自動裁邊", wx1.books[1].description)
        assert.matches("Reflow", wx1.books[1].description)

        local dl_url, dl_err, dl_opts = DataGov:resolveDownload(wx1.books[1])
        assert.is_nil(dl_err)
        assert.equals("https://data.taipei/api/dataset/abcd-1234/resource/efgh-5678/download", dl_url)
        assert.equals("pdf", dl_opts.file_type)

        -- Second browse uses cache (offline, zero new HTTP calls)
        DataGov.clearCache()
        assert.is_false(DataGov:needsOnline("datagov:taipei_pub:taipei_wenxian"))
        local wx_cached = assert(DataGov:browse("datagov:taipei_pub:taipei_wenxian"))
        assert.equals(1, #calls)
        assert.equals("tp_wx237", wx_cached.books[1].id)

        -- When manifest u hash changes, category is re-fetched automatically
        IndexStore.writeCachedText("taipei_pub/manifest.json", SAMPLE_MANIFEST_V2)
        DataGov.clearCache()
        assert.is_true(DataGov:needsOnline("datagov:taipei_pub:taipei_wenxian"))
        local wx2 = assert(DataGov:browse("datagov:taipei_pub:taipei_wenxian"))
        assert.equals(2, #calls)
        assert.equals("tp_wx238", wx2.books[1].id)

        -- Multi-volume 5+ PDF item detail is fetched on demand and cached
        local cu = assert(DataGov:browse("datagov:taipei_pub:taipei_culture"))
        assert.equals(1, #cu.books)
        assert.equals(1, #cu.folders)
        assert.equals("datagov:taipei_pub:item:taipei_culture:tp_big6", cu.folders[1].url)
        assert.is_true(DataGov:needsOnline(cu.folders[1].url))

        local detail = assert(DataGov:browse(cu.folders[1].url))
        assert.equals(5, #detail.books)
        assert.is_false(DataGov:needsOnline(cu.folders[1].url))
        local calls_before = #calls
        assert(DataGov:browse(cu.folders[1].url))
        assert.equals(calls_before, #calls)
    end)

    it("searches manifest folders and cached splits with 臺/台 and simplified/traditional without network", function()
        IndexStore.writeCachedText("taipei_pub/manifest.json", SAMPLE_MANIFEST_V1)
        IndexStore.writeCachedText("taipei_pub/wenxian.json", SAMPLE_WENXIAN_V1)
        IndexStore.writeCachedText("taipei_pub/culture.json", SAMPLE_CULTURE)
        DataGov.clearCache()

        local net_calls = 0
        Http.setHandler(function()
            net_calls = net_calls + 1
            return nil, "should not call network", 500
        end)

        local books_simp, err1, __, folders_simp = DataGov:search("台北文献", 1)
        assert.is_nil(err1)
        assert.equals(0, net_calls)
        assert.is_true(#books_simp >= 1)
        assert.equals("tp_wx237", books_simp[1].id)
        assert.is_table(folders_simp)
        -- 已快取分類卡片不應附帶「尚未快取」提示
        local wx_folder = nil
        for __, fld in ipairs(folders_simp) do
            if fld.url == "datagov:taipei_pub:taipei_wenxian" then
                wx_folder = fld
                break
            end
        end
        assert.is_not_nil(wx_folder)
        assert.is_nil(wx_folder.summary:find("尚未快取", 1, true))

        -- 尚未快取之分類（科普自然）搜尋命中 manifest 卡片時，摘要應顯示「尚未快取」提示
        local __, err_sci, __, folders_sci = DataGov:search("科普自然", 1)
        assert.is_nil(err_sci)
        assert.equals(0, net_calls)
        local sci_folder = nil
        for __, fld in ipairs(folders_sci or {}) do
            if fld.url == "datagov:taipei_pub:taipei_science" then
                sci_folder = fld
                break
            end
        end
        assert.is_not_nil(sci_folder)
        assert.matches("尚未快取", sci_folder.summary)

        local books_228, err2 = DataGov:search("二二八人物志", 1)
        assert.is_nil(err2)
        assert.equals(0, net_calls)
        local target = nil
        for __, b in ipairs(books_228) do
            if b.id == "tp_multi2" then
                target = b
                break
            end
        end
        assert.is_not_nil(target)
        assert.equals(2, #target.multi_attachments)
        assert.matches("CC BY%-NC 3%.0", target.description)
        assert.matches("非商業", target.description)
        assert.is_nil(target.title:match('[/\\:*?"<>|]'))
        assert.is_true(#target.title <= 120)

        local __, __, __, folders_zhi = DataGov:search("臺北市志", 1)
        assert.is_table(folders_zhi)
        local found_big = false
        for __, fld in ipairs(folders_zhi) do
            if fld.url == "datagov:taipei_pub:item:taipei_culture:tp_big6" then
                found_big = true
                break
            end
        end
        assert.is_true(found_big)
    end)

    it("renders BookDialog buttons for generalized multi_attachments", function()
        local captured_buttons = {}
        local function mockWidget(kind)
            return {
                new = function(__, o)
                    o = o or {}
                    o._kind = kind
                    if kind == "Button" and o.text then
                        table.insert(captured_buttons, o.text)
                    end
                    o.getSize = function()
                        return { w = o.width or 200, h = o.height or 40 }
                    end
                    return o
                end,
            }
        end
        local stub_deps = {
            sc = function(n)
                return n
            end,
            getFace = function()
                return {}
            end,
            Device = {
                screen = {
                    getWidth = function()
                        return 1072
                    end,
                    getHeight = function()
                        return 1448
                    end,
                },
            },
            Geom = {
                new = function(__, o)
                    return o
                end,
            },
            Blitbuffer = { COLOR_BLACK = 0, COLOR_WHITE = 1, COLOR_DARK_GRAY = 2, COLOR_LIGHT_GRAY = 3 },
            TextWidget = mockWidget("TextWidget"),
            TextBoxWidget = mockWidget("TextBoxWidget"),
            VerticalGroup = mockWidget("VerticalGroup"),
            HorizontalGroup = mockWidget("HorizontalGroup"),
            VerticalSpan = mockWidget("VerticalSpan"),
            HorizontalSpan = mockWidget("HorizontalSpan"),
            LineWidget = mockWidget("LineWidget"),
            LeftContainer = mockWidget("LeftContainer"),
            RightContainer = mockWidget("RightContainer"),
            CenterContainer = mockWidget("CenterContainer"),
            BottomContainer = mockWidget("BottomContainer"),
            OverlapGroup = mockWidget("OverlapGroup"),
            FrameContainer = mockWidget("FrameContainer"),
            Button = mockWidget("Button"),
            FocusManager = {
                extend = function(self, o)
                    o = o or {}
                    setmetatable(o, { __index = self })
                    return o
                end,
                new = function(self, o)
                    o = o or {}
                    setmetatable(o, { __index = self })
                    return o
                end,
            },
            WidgetContainer = {
                extend = function(self, o)
                    o = o or {}
                    setmetatable(o, { __index = self })
                    return o
                end,
            },
            UIManager = { show = function() end, close = function() end, setDirty = function() end },
        }
        stub_deps.WidgetContainer.new = function(self, o)
            o = o or {}
            setmetatable(o, { __index = self })
            return o
        end
        UIKit._setDepsForTest(stub_deps)

        local View = BookDialog._buildBookDetailViewClass(stub_deps)
        local v = View:new {
            book = {
                source = "datagov",
                display_title = "二二八人物志",
                authors = "臺北二二八紀念館",
                file_type = "pdf",
                description = "測試",
                multi_attachments = {
                    {
                        key = "v1",
                        label = "上冊",
                        action_label = "下載 上冊",
                        read_label = "閱讀 上冊",
                        book = Book.new("datagov", { title = "二二八人物志 - 上冊", file_type = "pdf" }),
                    },
                    {
                        key = "v2",
                        label = "下冊",
                        action_label = "下載 下冊",
                        read_label = "閱讀 下冊",
                        book = Book.new("datagov", { title = "二二八人物志 - 下冊", file_type = "pdf" }),
                    },
                },
            },
        }
        v:buildLayout()

        local joined = table.concat(captured_buttons, "\n")
        assert.matches("下載 上冊", joined)
        assert.matches("下載 下冊", joined)
    end)

    it("supports remote updateTaipeiPubIndex()", function()
        Http.setHandler(function(url)
            assert.equals(DataGov.TAIPEI_PUB_MANIFEST_URL, url)
            return SAMPLE_MANIFEST_V1, nil, 200, url
        end)
        local ok, meta, err = DataGov.updateTaipeiPubIndex()
        assert.is_nil(err)
        assert.is_true(ok)
        assert.equals(4, meta.count)
    end)

    it("folds large real Taipei categories into series subgroups and provides era quick-filter chips", function()
        local manifest = assert(DataGov.loadLocalTaipeiPubManifest())
        local counts_by_id = {}
        for __, c in ipairs(manifest.categories) do
            counts_by_id[c.id] = c.n
        end

        for __, cat_id in ipairs({ "taipei_city", "taipei_science", "taipei_culture" }) do
            local view, err = DataGov:browse("datagov:taipei_pub:" .. cat_id)
            assert.is_nil(err)
            assert.equals(0, #view.books)
            assert.is_true(#view.folders >= 4 and #view.folders <= 9)

            local sum = 0
            local has_all = false
            for __, fld in ipairs(view.folders) do
                if fld.url == "datagov:taipei_pub:sub:" .. cat_id .. ":all" then
                    has_all = true
                else
                    local sub_view, sub_err = DataGov:browse(fld.url)
                    assert.is_nil(sub_err)
                    sum = sum + #sub_view.books + #sub_view.folders
                end
            end
            assert.is_true(has_all)
            assert.equals(counts_by_id[cat_id], sum)
        end

        local function collectTitles(view)
            local titles = {}
            for __, b in ipairs(view.books or {}) do
                table.insert(titles, b.display_title or b.title or "")
            end
            for __, f in ipairs(view.folders or {}) do
                table.insert(titles, f.title or "")
            end
            return titles
        end
        local function hasTitleMatch(titles, needle)
            for __, t in ipairs(titles) do
                if t:find(needle, 1, true) then
                    return true
                end
            end
            return false
        end

        -- 客家文化出版品須包含《後生文學獎》（客委會 34 筆完整聚在一起）
        local hakka = assert(DataGov:browse("datagov:taipei_pub:sub:taipei_culture:hakka"))
        local hakka_titles = collectTitles(hakka)
        assert.is_true(#hakka_titles >= 30)
        assert.is_true(hasTitleMatch(hakka_titles, "後生文學獎"))

        -- 文獻館與地方史須包含《續修臺北市志》、《植物園遺址》與《大安區志》
        local wx_guan = assert(DataGov:browse("datagov:taipei_pub:sub:taipei_culture:wenxian_guan"))
        local wx_guan_titles = collectTitles(wx_guan)
        assert.is_true(hasTitleMatch(wx_guan_titles, "續修臺北市志"))
        assert.is_true(hasTitleMatch(wx_guan_titles, "植物園遺址"))
        assert.is_true(hasTitleMatch(wx_guan_titles, "大安區志"))

        -- 文學／藝術／音樂三大子群皆非空
        for __, sub_id in ipairs({ "tfam", "tco_music", "lit_culture" }) do
            local sub_view = assert(DataGov:browse("datagov:taipei_pub:sub:taipei_culture:" .. sub_id))
            assert.is_true((#sub_view.books + #sub_view.folders) > 0)
        end

        -- 城市生活：體育與產經勞動非空，且兜底桶大幅瘦身
        local sports = assert(DataGov:browse("datagov:taipei_pub:sub:taipei_city:sports"))
        assert.is_true(hasTitleMatch(collectTitles(sports), "臺北體育"))
        local econ_labor = assert(DataGov:browse("datagov:taipei_pub:sub:taipei_city:econ_labor"))
        assert.is_true((#econ_labor.books + #econ_labor.folders) > 0)
        local city_books = assert(DataGov:browse("datagov:taipei_pub:sub:taipei_city:city_books"))
        assert.is_true((#city_books.books + #city_books.folders) < 80)

        -- 已排除的統計表、行政公文與外文年報不應出現在各分類清單中
        for __, cat_id in ipairs({ "taipei_wenxian", "taipei_culture", "taipei_science", "taipei_city" }) do
            local all_url = (cat_id == "taipei_wenxian") and ("datagov:taipei_pub:" .. cat_id)
                or ("datagov:taipei_pub:sub:" .. cat_id .. ":all")
            local all_view = assert(DataGov:browse(all_url))
            local all_titles = collectTitles(all_view)
            assert.is_false(hasTitleMatch(all_titles, "犯罪統計"))
            assert.is_false(hasTitleMatch(all_titles, "申請案件處理時限表"))
            assert.is_false(hasTitleMatch(all_titles, "Annual Report"))
        end

        -- 城市生活 -> 《臺北畫刊》歷期 + 年代快篩
        local huakan, h_err = DataGov:browse("datagov:taipei_pub:sub:taipei_city:huakan")
        assert.is_nil(h_err)
        assert.is_true((#huakan.books + #huakan.folders) >= 100)
        assert.is_table(huakan.filter_chips)
        assert.equals("全部", huakan.filter_chips[1].label)
        assert.is_false(DataGov:needsOnline("datagov:taipei_pub:sub:taipei_city:huakan"))
        assert.is_false(DataGov:needsOnline(huakan.filter_chips[2].url))
        local huakan_era = assert(DataGov:browse(huakan.filter_chips[2].url))
        assert.equals(huakan.filter_chips[2].count, #huakan_era.books + #huakan_era.folders)

        -- 《臺北文獻》維持直接顯示最新期數 + 年代快篩
        local wx, wx_err = DataGov:browse("datagov:taipei_pub:taipei_wenxian")
        assert.is_nil(wx_err)
        assert.is_true(#wx.books >= 80)
        assert.is_table(wx.filter_chips)
        assert.equals("全部", wx.filter_chips[1].label)
        assert.is_false(DataGov:needsOnline("datagov:taipei_pub:era:taipei_wenxian:y2024p"))
        local wx_recent = assert(DataGov:browse("datagov:taipei_pub:era:taipei_wenxian:y2024p"))
        assert.is_true((#wx_recent.books + #wx_recent.folders) > 0)
        assert.is_true((#wx_recent.books + #wx_recent.folders) < (#wx.books + #wx.folders))
    end)
end)
