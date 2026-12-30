local helper = require("spec.helper")

describe("Moex (考選部歷屆試題)", function()
    local Moex
    local Book
    local Http
    local IndexStore
    local tmp_cache_dir

    local function removeDir(dir)
        if type(dir) == "string" and dir ~= "" then
            os.execute('rm -rf "' .. dir .. '"')
        end
    end

    before_each(function()
        helper.reset()
        Moex = require("kaijuan.api.moex")
        Book = require("kaijuan.api.book")
        Http = require("kaijuan.util.http")
        IndexStore = require("kaijuan.util.index_store")
        tmp_cache_dir = os.tmpname()
        os.remove(tmp_cache_dir)
        os.execute('mkdir -p "' .. tmp_cache_dir .. '"')
        IndexStore._setCacheDirForTest(tmp_cache_dir)
        Moex.clearCache()
    end)

    after_each(function()
        IndexStore._setCacheDirForTest(nil)
        removeDir(tmp_cache_dir)
        helper.cleanup()
    end)

    it("assembles PDF URLs cleanly and sanitizes FAT32 filenames and subdirs", function()
        assert.equals(
            "https://wwwq.moex.gov.tw/exam/wHandExamQandA_File.ashx?code=115090&t=Q&c=101&s=0101&q=1",
            Moex.buildPdfUrl("115090", "t=Q&c=101&s=0101&q=1")
        )
        assert.equals(
            "https://wwwq.moex.gov.tw/exam/wHandExamQandA_File.ashx?t=Q&code=115090&c=101&s=0101&q=1",
            Moex.buildPdfUrl("115090", "t=Q&code=115090&c=101&s=0101&q=1")
        )

        local subdir = Moex.examSubdir(115, '115年公務人員/特種:考試?*<>"|測試')
        assert.matches("^開卷文獻庫/考選部歷屆試題/115_", subdir)
        local leaf = subdir:match("([^/]+)$")
        assert.is_nil(leaf:find('[\\:*?"<>|]'))

        local q_title = Moex.attachmentFileTitle("q", '行政法/憲法:總論?*<>"|超長科目名稱測試超長科目名稱測試超長科目名稱測試')
        local a_title = Moex.attachmentFileTitle("a", "行政法")
        local m_title = Moex.attachmentFileTitle("m", "行政法")
        assert.matches("^%[試題%] ", q_title)
        assert.matches("^%[答案%] ", a_title)
        assert.matches("^%[更正答案%] ", m_title)
        assert.is_nil(q_title:find('[/\\:*?"<>|]'))
        assert.is_true(#q_title <= 100)

        local book = Book.new("moex", {
            title = a_title,
            file_type = "pdf",
            custom_subdir = subdir,
        })
        assert.equals("/tmp/dl/" .. subdir, Book.targetDir(book, "/tmp/dl", true))
    end)

    it("supports 4-level browsing with year filter chips, common subjects, and u-based cache sync", function()
        local sample_index = '{"schema_version":1,"generated_at":"2099-01-01T00:00:00Z",'
            .. '"pdf_base":"https://wwwq.moex.gov.tw/exam/wHandExamQandA_File.ashx?",'
            .. '"exams":['
            .. '{"y":115,"c":"115080","g":1,"n":"115年公務人員高等考試三級暨普通考試","f":"115_115080.json","u":"hash_v1"},'
            .. '{"y":113,"c":"113080","g":1,"n":"113年公務人員高等考試三級暨普通考試","f":"113_113080.json","u":"hash_113"},'
            .. '{"y":112,"c":"112080","g":1,"n":"112年公務人員高等考試三級暨普通考試","f":"112_112080.json","u":"hash_112"},'
            .. '{"y":111,"c":"111080","g":1,"n":"111年公務人員高等考試三級暨普通考試","f":"111_111080.json","u":"hash_111"}'
            .. "]}"
        assert.is_true((IndexStore.writeCachedText("moex/index.json", sample_index)))

        -- First level: 3 categories (offline)
        assert.is_false(Moex:needsOnline(nil))
        local lv1 = assert(Moex:browse(nil))
        assert.equals(3, #lv1.folders)
        assert.equals("高普初考與地特", lv1.folders[1].title)

        -- Second level: year filter chips
        assert.is_false(Moex:needsOnline("moex:group:1"))
        local lv2 = assert(Moex:browse("moex:group:1"))
        assert.equals(4, #lv2.folders)
        assert.is_table(lv2.filter_chips)
        assert.equals("全部", lv2.filter_chips[1].label)
        assert.equals("近3年", lv2.filter_chips[2].label)

        local lv2_recent = assert(Moex:browse("moex:group:1|yr:recent3"))
        assert.equals(2, #lv2_recent.folders)

        local lv2_115 = assert(Moex:browse("moex:group:1|yr:115"))
        assert.equals(1, #lv2_115.folders)

        -- Third level: miss cache -> fetch v1 detail
        local detail_v1 = '{"u":"hash_v1","y":115,"c":"115080","n":"115年公務人員高等考試三級暨普通考試",'
            .. '"common":[{"n":"國文（作文與測驗）","q":"t=Q&c=101&s=0101&q=1","a":"t=S&c=101&s=0101&q=1"}],'
            .. '"groups":[{"g":"一般行政","s":[{"n":"行政法","q":"t=Q&c=201&s=0102&q=1",'
            .. '"a":"t=S&c=201&s=0102&q=1","m":"t=M&c=201&s=0102&q=1"}]}]}'
        local detail_v2 = '{"u":"hash_v2","y":115,"c":"115080","n":"115年公務人員高等考試三級暨普通考試",'
            .. '"common":[{"n":"國文（作文與測驗）","q":"t=Q&c=101&s=0101&q=1","a":"t=S&c=101&s=0101&q=1"}],'
            .. '"groups":[{"g":"一般行政","s":[{"n":"行政法","q":"t=Q&c=201&s=0102&q=1",'
            .. '"a":"t=S&c=201&s=0102&q=1","m":"t=M&c=201&s=0102&q=2"}]}]}'

        local hits = 0
        local current_remote = detail_v1
        Http.setHandler(function()
            hits = hits + 1
            return current_remote, nil, 200
        end)

        assert.is_true(Moex:needsOnline("moex:exam:115_115080.json"))
        local lv3 = assert(Moex:browse("moex:exam:115_115080.json"))
        assert.equals(1, hits)
        assert.equals("★ 共同科目", lv3.folders[1].title)
        assert.equals("一般行政", lv3.folders[2].title)

        -- Matching u -> reads offline with 0 extra HTTP requests
        assert.is_false(Moex:needsOnline("moex:exam:115_115080.json"))
        local common_view = assert(Moex:browse("moex:exam:115_115080.json|common"))
        assert.equals(1, hits)
        assert.equals(1, #common_view.books)
        assert.equals(2, #common_view.books[1].moex_attachments)

        local grp_view = assert(Moex:browse("moex:exam:115_115080.json|grp:1"))
        assert.equals(1, hits)
        assert.equals(3, #grp_view.books[1].moex_attachments)
        assert.equals("m", grp_view.books[1].moex_attachments[3].key)
        assert.is_true(grp_view.books[1].moex_attachments[3].highlight)
        assert.matches("著作權法", grp_view.books[1].description)
        assert.matches("Reflow", grp_view.books[1].description)

        -- Cross-source search matches both exam names and cached subjects (Traditional & Simplified)
        local found_books, s_err, __, found_folders = Moex:search("行政法", 1)
        assert.is_nil(s_err)
        assert.equals(1, #found_books)
        local __, f_err, __, exam_folders = Moex:search("高等考试", 1)
        assert.is_nil(f_err)
        assert.equals(4, #exam_folders)

        -- Bump u in index.json -> cache mismatch triggers re-fetch and atomic overwrite
        local updated_index = sample_index:gsub("hash_v1", "hash_v2")
        assert.is_true((IndexStore.writeCachedText("moex/index.json", updated_index)))
        Moex.clearCache()
        current_remote = detail_v2
        assert.is_true(Moex:needsOnline("moex:exam:115_115080.json"))
        local refreshed = assert(Moex:browse("moex:exam:115_115080.json|grp:1"))
        assert.equals(2, hits)
        assert.matches("q=2$", refreshed.books[1].moex_attachments[3].url)
    end)

    it("renders dynamic MOEX attachment buttons (試題 / 標準答案 / 更正答案) in BookDialog", function()
        local BookDialog = require("kaijuan.ui.bookdialog")
        local UIKit = require("kaijuan.ui.uikit")
        local captured_buttons = {}
        local function mockWidget(name)
            return {
                new = function(__, o)
                    o = o or {}
                    o._widget = name
                    if o.text then
                        table.insert(captured_buttons, o.text)
                    end
                    function o:getSize()
                        return { w = 100, h = 40 }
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
            Device = { screen = { getWidth = function() return 1072 end, getHeight = function() return 1448 end } },
            Geom = { new = function(__, o) return o end },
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
            WidgetContainer = { extend = function(self, o) o = o or {}; setmetatable(o, { __index = self }); return o end },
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
                source = "moex",
                display_title = "行政法",
                authors = "考選部",
                file_type = "pdf",
                description = "測試",
                moex_attachments = {
                    {
                        key = "q",
                        label = "試題",
                        action_label = "下載試題（PDF）",
                        read_label = "閱讀試題（✓ 已下載）",
                        book = Book.new("moex", { title = "[試題] 行政法", file_type = "pdf" }),
                    },
                    {
                        key = "a",
                        label = "標準答案",
                        action_label = "下載標準答案（PDF）",
                        read_label = "閱讀標準答案（✓ 已下載）",
                        book = Book.new("moex", { title = "[答案] 行政法", file_type = "pdf" }),
                    },
                    {
                        key = "m",
                        label = "更正答案",
                        action_label = "★ 下載更正答案（PDF）",
                        read_label = "★ 閱讀更正答案（✓ 已下載）",
                        highlight = true,
                        book = Book.new("moex", { title = "[更正答案] 行政法", file_type = "pdf" }),
                    },
                },
            },
        }
        v:buildLayout()

        local joined = table.concat(captured_buttons, "\n")
        assert.matches("下載試題（PDF）", joined)
        assert.matches("下載標準答案（PDF）", joined)
        assert.matches("★ 下載更正答案（PDF）", joined)
    end)

    it("formats long MOEX exam titles crisply while preserving full search_text for filtering", function()
        local BrowserView = require("kaijuan.ui.browserview")

        local t1, s1 = Moex.formatExamDisplay("115年公務人員初等考試", 115, "115010")
        assert.equals("115年 初等考試", t1)
        assert.equals("民國 115 年 · 代碼 115010", s1)

        local t2, s2 = Moex.formatExamDisplay("115年公務人員高等考試三級考試暨普通考試", 115, "115080")
        assert.equals("115年 高普考（三級暨普考）", t2)
        assert.equals("民國 115 年 · 代碼 115080", s2)

        local police_full = "115年公務人員特種考試警察人員考試、"
            .. "115年公務人員特種考試一般警察人員考試、"
            .. "115年公務人員特種考試國家安全局國家安全情報人員考試、"
            .. "115年公務人員特種考試移民行政人員考試"
        local t3, s3 = Moex.formatExamDisplay(police_full, 115, "115060")
        assert.equals("115年 警察／一般警察／國安情報／移民行政", t3)
        assert.equals("民國 115 年 · 代碼 115060", s3)

        local med_full = "115年第二次專門職業及技術人員高等考試醫師中醫師考試分階段考試（第一階段考試）、"
            .. "牙醫師藥師考試分階段考試、醫事檢驗師、醫事放射師、物理治療師考試、"
            .. "115年專門職業及技術人員高等考試職能治療師、呼吸治療師、獸醫師、助產師考試"
        local t4, s4 = Moex.formatExamDisplay(med_full, 115, "115090")
        assert.equals("115年 第二次醫師中醫（一階）／牙醫藥師", t4)
        assert.matches("^含：", s4)
        assert.matches("職能", s4)
        assert.matches("助產師", s4)
        assert.matches("115090$", s4)

        local eng_full = "115年專門職業及技術人員高等考試大地工程技師考試分階段考試(第一階段考試)、驗船師、"
            .. "第一次食品技師考試、高等暨普通考試消防設備人員考試、普通考試地政士、專責報關人員、"
            .. "保險代理人保險經紀人及保險公證人考試"
        local t5, s5 = Moex.formatExamDisplay(eng_full, 115, "115050")
        assert.equals("115年 大地工程技師（一階）／驗船師", t5)
        assert.matches("^含：", s5)
        assert.matches("消防設備", s5)
        assert.matches("保險代經公", s5)
        assert.is_nil(s5:find("高等／消防設備", 1, true))

        local idx_json = '{"schema_version":1,"generated_at":"2099-01-01T00:00:00Z",'
            .. '"pdf_base":"https://wwwq.moex.gov.tw/exam/wHandExamQandA_File.ashx?",'
            .. '"exams":['
            .. '{"y":115,"c":"115060","g":2,"n":"' .. police_full .. '","f":"115_115060.json","u":"u1"},'
            .. '{"y":115,"c":"115050","g":3,"n":"' .. eng_full .. '","f":"115_115050.json","u":"u2"}'
            .. "]}"
        assert.is_true((IndexStore.writeCachedText("moex/index.json", idx_json)))

        local g2 = assert(Moex:browse("moex:group:2"))
        assert.equals(1, #g2.folders)
        assert.equals("115年 警察／一般警察／國安情報／移民行政", g2.folders[1].title)
        assert.equals(police_full, g2.folders[1].search_text)

        local filtered_g2 = BrowserView.filterShelfItems(g2, "國家安全局")
        assert.equals(1, #filtered_g2.folders)

        local g3 = assert(Moex:browse("moex:group:3"))
        local filtered_g3 = BrowserView.filterShelfItems(g3, "保險經紀人")
        assert.equals(1, #filtered_g3.folders)

        local __, serr, __, search_folders = Moex:search("保險經紀人", 1)
        assert.is_nil(serr)
        assert.equals(1, #search_folders)
        assert.equals(eng_full, search_folders[1].search_text)
        assert.matches("考選部", search_folders[1].summary)
    end)
end)
