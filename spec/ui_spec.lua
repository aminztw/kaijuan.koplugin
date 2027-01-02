local helper = require("spec.helper")

-- 建立輕量 mock KOReader 元件環境，供 UI 視圖離線煙霧測試使用
local function createMockDeps(opts)
    opts = opts or {}
    local scale = opts.scale or 1
    local function sc(v)
        return math.floor(v * scale)
    end
    local state = {
        shown = {},
        closed = {},
        dirty = 0,
        repaints = 0,
        buttons = {},
    }

    local BaseWidget = {}
    BaseWidget.__index = BaseWidget
    function BaseWidget:extend(o)
        o = o or {}
        o.__index = o
        return setmetatable(o, self)
    end
    function BaseWidget:new(o)
        o = o or {}
        setmetatable(o, self)
        if type(o.init) == "function" then
            o:init()
        end
        return o
    end
    function BaseWidget:getSize()
        if self.dimen then
            return { w = self.dimen.w or 0, h = self.dimen.h or 0 }
        end
        return { w = self.width or 100, h = self.height or 40 }
    end

    local Button = BaseWidget:extend()
    function Button:init()
        table.insert(state.buttons, self)
    end

    local Geom = BaseWidget:extend()
    function Geom:new(o)
        o = o or {}
        o.w = o.w or 0
        o.h = o.h or 0
        return BaseWidget.new(self, o)
    end

    local TextWidget = BaseWidget:extend()
    function TextWidget:getSize()
        local txt = tostring(self.text or "")
        local sz = (self.face and self.face.size) or 16
        local h = opts.real_text_height and math.ceil(sc(sz) * 1.35) or 24
        return { w = #txt * 8, h = h }
    end

    local VerticalSpan = BaseWidget:extend()
    function VerticalSpan:getSize()
        return { w = 0, h = self.width or 0 }
    end

    local HorizontalSpan = BaseWidget:extend()
    function HorizontalSpan:getSize()
        return { w = self.width or 0, h = 0 }
    end

    local InputContainer = BaseWidget:extend()
    function InputContainer:getSize()
        if self[1] and self[1].getSize then
            return self[1]:getSize()
        end
        if self.dimen then
            return { w = self.dimen.w or 0, h = self.dimen.h or 0 }
        end
        return { w = 0, h = 0 }
    end

    local TextBoxWidget = BaseWidget:extend()
    function TextBoxWidget:getSize()
        return { w = self.width or 300, h = 48 }
    end

    local VerticalGroup = BaseWidget:extend()
    function VerticalGroup:getSize()
        local h = 0
        local max_w = 0
        for __, child in ipairs(self) do
            if type(child) == "table" and child.getSize then
                local sz = child:getSize()
                h = h + (sz.h or 0)
                if (sz.w or 0) > max_w then
                    max_w = sz.w
                end
            end
        end
        return { w = max_w, h = h }
    end

    local HorizontalGroup = BaseWidget:extend()
    function HorizontalGroup:getSize()
        local w = 0
        local max_h = 0
        for __, child in ipairs(self) do
            if type(child) == "table" and child.getSize then
                local sz = child:getSize()
                w = w + (sz.w or 0)
                if (sz.h or 0) > max_h then
                    max_h = sz.h
                end
            end
        end
        return { w = w, h = max_h }
    end

    local FrameContainer = BaseWidget:extend()
    function FrameContainer:getSize()
        local child = self[1]
        local csz = (child and child.getSize) and child:getSize() or { w = 0, h = 0 }
        local h = self.height
            or (csz.h + (self.padding_top or self.padding or 0) + (self.padding_bottom or self.padding or 0))
        local w = self.width
            or (csz.w + (self.padding_left or self.padding or 0) + (self.padding_right or self.padding or 0))
        return { w = w, h = h }
    end

    local LineWidget = BaseWidget:extend()
    function LineWidget:getSize()
        return { w = self.dimen and self.dimen.w or 100, h = self.dimen and self.dimen.h or 1 }
    end

    local deps = {
        Blitbuffer = {
            COLOR_WHITE = "white",
            COLOR_BLACK = "black",
            COLOR_DARK_GRAY = "dark_gray",
            COLOR_LIGHT_GRAY = "light_gray",
        },
        BottomContainer = BaseWidget:extend(),
        Button = Button,
        ButtonDialog = BaseWidget:extend(),
        CenterContainer = BaseWidget:extend(),
        ConfirmBox = BaseWidget:extend(),
        Device = {
            screen = {
                getWidth = function()
                    return 1072
                end,
                getHeight = function()
                    return 1448
                end,
                scaleBySize = function(__, v)
                    return sc(v)
                end,
            },
        },
        FocusManager = BaseWidget:extend(),
        Font = {
            getFace = function(__, name, size)
                return { name = name, size = size }
            end,
        },
        FrameContainer = FrameContainer,
        Geom = Geom,
        GestureRange = BaseWidget:extend(),
        HorizontalGroup = HorizontalGroup,
        HorizontalSpan = HorizontalSpan,
        InfoMessage = BaseWidget:extend(),
        InputContainer = InputContainer,
        InputDialog = BaseWidget:extend(),
        LeftContainer = BaseWidget:extend(),
        LineWidget = LineWidget,
        MultiInputDialog = BaseWidget:extend(),
        OverlapGroup = BaseWidget:extend(),
        PathChooser = BaseWidget:extend(),
        RightContainer = BaseWidget:extend(),
        ScrollTextWidget = BaseWidget:extend(),
        TextBoxWidget = TextBoxWidget,
        TextWidget = TextWidget,
        UIManager = {
            show = function(__, w)
                table.insert(state.shown, w)
            end,
            close = function(__, w)
                table.insert(state.closed, w)
            end,
            setDirty = function()
                state.dirty = state.dirty + 1
            end,
            forceRePaint = function()
                state.repaints = state.repaints + 1
            end,
        },
        VerticalGroup = VerticalGroup,
        VerticalSpan = VerticalSpan,
        sc = sc,
        getFace = function(size, bold)
            return { size = size, bold = bold }
        end,
    }

    local function findButton(label)
        for i = #state.buttons, 1, -1 do
            local btn = state.buttons[i]
            if btn.text == label then
                return btn
            end
        end
        return nil
    end

    local function clearButtons()
        state.buttons = {}
    end

    return deps, state, findButton, clearButtons
end

describe("UI Redesign", function()
    local UIKit
    local GuideView
    local BrowserView
    local BookDialog
    local LibraryDialog
    local SettingsDialog
    local HomeView
    local Settings
    local Sources
    local Libraries

    before_each(function()
        helper.reset()
        UIKit = require("kaijuan.ui.uikit")
        GuideView = require("kaijuan.ui.guideview")
        BrowserView = require("kaijuan.ui.browserview")
        BookDialog = require("kaijuan.ui.bookdialog")
        LibraryDialog = require("kaijuan.ui.librarydialog")
        SettingsDialog = require("kaijuan.ui.settingsdialog")
        HomeView = require("kaijuan.ui.homeview")
        Settings = require("kaijuan.settings.settings")
        Sources = require("kaijuan.api.sources")
        Libraries = require("kaijuan.api.libraries")
        Settings:reset()
    end)

    after_each(function()
        UIKit._setDepsForTest(nil)
        require("kaijuan.util.index_store")._setBundledTimestampForTest(nil)
        helper.cleanup()
    end)

    it("provides pure UIKit helpers for pagination, truncation, paths, and book metadata", function()
        local p = UIKit.paginate({ 1, 2, 3, 4, 5 }, 2, 2)
        assert.same({ 3, 4 }, p.items)
        assert.equals(2, p.page)
        assert.equals(3, p.total_pages)

        local empty_p = UIKit.paginate({}, 5, 3)
        assert.same({}, empty_p.items)
        assert.equals(1, empty_p.page)
        assert.equals(1, empty_p.total_pages)

        assert.equals("紅樓夢…", UIKit.utf8Truncate("紅樓夢石頭記", 3))
        assert.equals("短標題", UIKit.utf8Truncate("短標題", 10))

        local short_path = UIKit.shortenPath("/mnt/us/documents/chinese/books/classics", 22)
        assert.matches("^…/", short_path)

        local ws_info = UIKit.getSourceInfo("wikisource", Sources.get("wikisource"))
        assert.equals("維基文庫", ws_info.short_name)

        local epubtw_info = UIKit.getSourceInfo("epubtw", Sources.get("epubtw"))
        assert.equals("寶島書庫", epubtw_info.display_name)
        assert.equals("寶島書庫", epubtw_info.short_name)
        assert.matches("創用 CC", epubtw_info.badge)

        local gut_info = UIKit.getSourceInfo("gutenberg", Sources.get("gutenberg"))
        assert.equals("古騰堡中文書庫", gut_info.display_name)

        local ia_info = UIKit.getSourceInfo("archive", Sources.get("archive"))
        assert.equals("公開數位圖書館", ia_info.display_name)
        assert.equals("數位圖書館", ia_info.short_name)

        local dg_info = UIKit.getSourceInfo("datagov", Sources.get("datagov"))
        assert.equals("臺灣政府書庫", dg_info.display_name)
        assert.equals("政府書庫", dg_info.short_name)
        assert.matches("OGDL", dg_info.badge)

        local custom_info = UIKit.getSourceInfo("library_abc", {
            NAME = "我的家裡書庫伺服器",
            library = { kind = "calibre-web", url = "http://192.168.1.10:8083/opds" },
        })
        assert.equals("我的家裡書…", custom_info.short_name)
        assert.matches("Calibre%-Web", custom_info.badge)

        assert.equals(
            "曹雪芹 · 維基文庫",
            UIKit.formatBookSubtitle({ authors = "曹雪芹", source = "wikisource" }, ws_info)
        )
        assert.equals(
            "維基文庫",
            UIKit.formatBookSubtitle({ authors = "未知作者", source = "wikisource" }, ws_info)
        )
        assert.equals(
            "維基文庫",
            UIKit.formatBookSubtitle({ authors = "", source = "wikisource" }, ws_info)
        )
        assert.equals("EPUB · 免費下載", UIKit.formatBookMeta({ file_type = "epub" }))
        assert.equals("EPUB · 外部頁面取得", UIKit.formatBookMeta({ file_type = "epub", is_indirect = true }))
        assert.equals(
            "PDF · 2.4 MB · 1920",
            UIKit.formatBookMeta({ file_type = "pdf", file_size = "2.4 MB", year = "1920" })
        )
    end)

    it("computes per-page card counts cleanly without clipping", function()
        -- 5 * 100 + 4 * 8 = 532；剛好放得下 5 筆
        assert.equals(5, UIKit.computePerPage(532, 100, 8))
        -- 少 1px 就退回 4 筆，避免切到第 5 筆
        assert.equals(4, UIKit.computePerPage(531, 100, 8))
        -- 空間極小時至少保留 1 筆
        assert.equals(1, UIKit.computePerPage(40, 100, 8))
        assert.equals(1, UIKit.computePerPage(0, 100, 8))
    end)

    it("paginates mixed-height items dynamically without dropping or looping", function()
        local items = {
            { kind = "folder", id = "f1" },
            { kind = "folder", id = "f2" },
            { kind = "book", id = "b1" },
            { kind = "book", id = "b2" },
            { kind = "book", id = "b3" },
            { kind = "book", id = "b4" },
            { kind = "book", id = "b5" },
            { kind = "book", id = "b6" },
        }
        local function h_of(item)
            return (item.kind == "folder") and 100 or 180
        end
        -- 第 1 頁：100+6+100+6+180+6+180 = 578 <= 620（共 4 筆）
        local p1 = UIKit.paginateByHeight(items, 1, 620, 6, h_of)
        assert.equals(1, p1.page)
        assert.equals(3, p1.total_pages)
        assert.equals(4, #p1.items)
        assert.equals("f1", p1.items[1].id)
        assert.equals("b2", p1.items[4].id)

        -- 第 2 頁：180+6+180+6+180 = 552 <= 620（共 3 筆）
        local p2 = UIKit.paginateByHeight(items, 2, 620, 6, h_of)
        assert.equals(2, p2.page)
        assert.equals(3, #p2.items)
        assert.equals("b3", p2.items[1].id)
        assert.equals("b5", p2.items[3].id)

        -- 第 3 頁：剩下 1 筆
        local p3 = UIKit.paginateByHeight(items, 3, 620, 6, h_of)
        assert.equals(3, p3.page)
        assert.equals(1, #p3.items)
        assert.equals("b6", p3.items[1].id)

        -- 頁碼越界夾擠
        assert.equals(1, UIKit.paginateByHeight(items, 0, 620, 6, h_of).page)
        assert.equals(3, UIKit.paginateByHeight(items, 99, 620, 6, h_of).page)

        -- 空清單
        local empty_p = UIKit.paginateByHeight({}, 2, 620, 6, h_of)
        assert.same({}, empty_p.items)
        assert.equals(1, empty_p.page)
        assert.equals(1, empty_p.total_pages)

        -- 單張高度超過 body_h 時仍每頁放 1 筆
        local tall_p = UIKit.paginateByHeight({ "a", "b" }, 1, 50, 6, 200)
        assert.equals(2, tall_p.total_pages)
        assert.same({ "a" }, tall_p.items)

        -- 實機像素尺寸驗證（body_h=1043, gap=12, folder=133, book=178）：2 目錄 + 4 書籍共 1038 <= 1043
        local device_items = {
            { kind = "folder" },
            { kind = "folder" },
            { kind = "book" },
            { kind = "book" },
            { kind = "book" },
            { kind = "book" },
            { kind = "book" },
        }
        local device_p1 = UIKit.paginateByHeight(device_items, 1, 1043, 12, function(item)
            return (item.kind == "folder") and 133 or 178
        end)
        assert.equals(6, #device_p1.items)
        assert.equals(2, device_p1.total_pages)
    end)

    it("packs more items on mixed folder-and-book search pages without overlap", function()
        local deps = createMockDeps { scale = 1.8, real_text_height = true }
        UIKit._setDepsForTest(deps)

        local long_summary = "文化部文化資產局 · 含全臺國定古蹟專區與 5 大分區 21 縣市詳細資料"
        local folders = {
            { id = "f1", title = "臺灣古蹟導覽", summary = long_summary, url = "datagov:f1", source_id = "datagov" },
            { id = "f2", title = "臺灣歷史建築導覽", summary = "文化部文化資產局", url = "datagov:f2", source_id = "datagov" },
        }
        local books = {}
        for i = 1, 10 do
            table.insert(books, {
                id = "b" .. i,
                source = "wikisource",
                title = "測試古蹟文獻 " .. i,
                display_title = "測試古蹟文獻 " .. i,
                authors = "作者甲",
                file_type = "epub",
                file_size = "4 kB",
            })
        end

        local view = BrowserView.showSearchResults("搜尋：古蹟", {
            folders = folders,
            books = books,
            errors = {},
            next_pages = {},
        }, function() end)

        local p1_count = view.per_page
        assert(p1_count >= 6, "expected mixed page >= 6 items, got " .. tostring(p1_count))
        local main_col = view[1][1][1]
        local footer_widget = view[1][2][1][1]
        local main_h = main_col:getSize().h
        local footer_h = footer_widget:getSize().h
        assert(
            main_h + footer_h <= 1448,
            string.format("expected main (%d) + footer (%d) <= 1448", main_h, footer_h)
        )

        -- 目錄卡片說明文字不應被提早截斷為 42 字元，交由 TextWidget max_width 處理
        local cards_col = main_col[5]
        local first_desc = cards_col[1][1][1][1][1][3]
        assert.equals(long_summary, first_desc.text)

        -- 翻到第 2 頁，確認頁碼與剩餘筆數正確銜接，無漏筆或重複
        view:onNextPage()
        assert.equals(2, view.page)
        assert.equals(12 - p1_count, view.per_page)
        assert.equals(2, view.total_pages)
    end)

    it("fits at least 5 complete book cards per page on 6-inch 300dpi Kindle without overlap", function()
        local deps = createMockDeps { scale = 1.8, real_text_height = true }
        UIKit._setDepsForTest(deps)

        local books = {}
        for i = 1, 10 do
            table.insert(books, {
                id = "b" .. i,
                source = "wikisource",
                title = "測試經典書籍 " .. i,
                display_title = "測試經典書籍 " .. i,
                authors = "作者甲",
                file_type = "epub",
                file_size = "1.2 MB",
            })
        end

        local view = BrowserView.showSearchResults("搜尋：經典", {
            folders = {},
            books = books,
            errors = {},
            next_pages = {},
        }, function() end)

        assert(view.per_page >= 5, "expected per_page >= 5, got " .. tostring(view.per_page))
        local main_col = view[1][1][1]
        local footer_widget = view[1][2][1][1]
        local main_h = main_col:getSize().h
        local footer_h = footer_widget:getSize().h
        assert(
            main_h + footer_h <= 1448,
            string.format("expected main (%d) + footer (%d) <= 1448", main_h, footer_h)
        )
    end)

    it("provides 4 structured beginner guide pages with 3 cards each", function()
        local pages = GuideView.getPages()
        assert.equals(4, #pages)
        for __, page in ipairs(pages) do
            assert.is_string(page.tab)
            assert.is_string(page.subtitle)
            assert.equals(3, #page.cards)
        end
        local src_page = pages[2]
        assert.equals("sources", src_page.key)
        assert.equals("內建多個免費合法中文書源", src_page.subtitle)
        local joined = ""
        for __, c in ipairs(src_page.cards) do
            joined = joined .. (c.title or "") .. (c.body or "")
        end
        assert.is_not_nil(joined:find("開放博物館", 1, true))
        assert.is_not_nil(joined:find("考選部", 1, true))
    end)

    it("filters and merges search results cleanly without duplicates", function()
        local result = {
            folders = {
                { id = "f1", title = "小說", url = "http://a/f1", source_id = "lib1" },
            },
            books = {
                { id = "b1", source = "wikisource", title = "紅樓夢", display_title = "紅樓夢" },
                { id = "b2", source = "gutenberg", title = "三國演義", display_title = "三國演義" },
            },
            errors = {},
            next_pages = { wikisource = { query = "紅樓夢", page = 2 } },
        }

        local all_items, tabs = BrowserView.filterResultItems(result, "all")
        assert.equals(3, #all_items)
        assert.equals("folder", all_items[1].kind)
        assert.equals(4, #tabs)

        local ws_items = BrowserView.filterResultItems(result, "wikisource")
        assert.equals(1, #ws_items)
        assert.equals("b1", ws_items[1].data.id)

        local merged, added = BrowserView.mergeMoreResults(result, {
            books = {
                { id = "b1", source = "wikisource", title = "紅樓夢", display_title = "紅樓夢" },
                { id = "b3", source = "wikisource", title = "西遊記", display_title = "西遊記" },
            },
            next_pages = {},
        })
        assert.equals(1, added)
        assert.equals(3, #merged.books)
        assert.same({}, merged.next_pages)
    end)

    it("renders HomeView, switches tabs, and persists welcome dismissal", function()
        local deps, state, findButton, clearButtons = createMockDeps()
        UIKit._setDepsForTest(deps)

        local view = HomeView.show(function() end)
        assert.is_not_nil(view)
        assert.equals(1, #state.shown)
        assert.is_false(Settings:isWelcomeSeen())

        local ok_btn = findButton("知道了")
        assert.is_not_nil(ok_btn)
        ok_btn.callback()
        assert.is_true(Settings:isWelcomeSeen())

        clearButtons()
        view:switchTab("browse")
        assert.equals("browse", view.tab)
        assert.is_not_nil(findButton("進入 ›"))
        assert.is_nil(findButton("去新增"))
        assert.equals(1, view.total_pages)

        clearButtons()
        view:switchTab("libraries")
        assert.equals("libraries", view.tab)
        assert.is_not_nil(findButton("＋ 新增第一個私人書庫"))
    end)

    it("fits built-in sources cleanly on browse tab on 6-inch 300dpi Kindle without tip card", function()
        local deps, __, findButton = createMockDeps { scale = 1.8, real_text_height = true }
        UIKit._setDepsForTest(deps)
        Settings:setWelcomeSeen(true)

        local view = HomeView.show(function() end, { initial_tab = "browse" })
        assert.is_nil(findButton("去新增"))
        assert.equals("datagov", Sources.allIds()[1])
        assert(view.per_page >= 5, "expected per_page >= 5, got " .. tostring(view.per_page))
        assert.equals(math.ceil(#Sources.allIds() / view.per_page), view.total_pages)
    end)

    it("navigates GuideView pages and closes cleanly", function()
        local deps, state = createMockDeps()
        UIKit._setDepsForTest(deps)

        local view = GuideView.show()
        assert.equals(1, view.page)
        assert.equals(4, view.total_pages)

        view:onNextPage()
        assert.equals(2, view.page)
        view:onSwipeNav(nil, { direction = "west" })
        assert.equals(3, view.page)
        view:onSwipeNav(nil, { direction = "east" })
        assert.equals(2, view.page)

        view:onClose()
        assert.equals(view, state.closed[#state.closed])
    end)

    it("supports BrowserView source filter, loadMore, and ShelfView back stack", function()
        local deps, state = createMockDeps()
        UIKit._setDepsForTest(deps)

        local result_view = BrowserView.showSearchResults("搜尋：紅樓夢", {
            folders = {},
            books = {
                { id = "b1", source = "wikisource", title = "紅樓夢", display_title = "紅樓夢" },
                { id = "b2", source = "gutenberg", title = "紅樓夢續", display_title = "紅樓夢續" },
            },
            errors = {},
            next_pages = { wikisource = { query = "紅樓夢", page = 2 } },
        }, function() end, nil, function()
            return {
                books = {
                    { id = "b3", source = "wikisource", title = "石頭記", display_title = "石頭記" },
                },
                next_pages = {},
            }
        end)

        assert.equals(2, #result_view.result.books)
        result_view:loadMore()
        assert.equals(3, #result_view.result.books)
        assert.is_false(result_view:hasMore())

        local mock_source = {
            NAME = "測試書庫",
            browse = function(__, url)
                if not url then
                    return {
                        title = "首層目錄",
                        folders = { { title = "古典文學", url = "http://test/sub" } },
                        books = {},
                    },
                        nil
                end
                return {
                    title = "古典文學",
                    folders = {},
                    books = { { id = "s1", source = "test", title = "論語", display_title = "論語" } },
                },
                    nil
            end,
        }
        local shelf_view = BrowserView.browseSource(mock_source, nil, function() end)
        assert.equals("首層目錄", shelf_view.current.title)
        shelf_view:openFolder({ title = "古典文學", url = "http://test/sub" })
        assert.equals("古典文學", shelf_view.current.title)
        assert.equals(1, #shelf_view.stack)

        -- 返回鍵先退回上一層，再按一次才關閉
        shelf_view:goBackOrClose()
        assert.equals("首層目錄", shelf_view.current.title)
        assert.equals(0, #shelf_view.stack)
        local closed_before = #state.closed
        shelf_view:goBackOrClose()
        assert.equals(closed_before + 1, #state.closed)
    end)

    it("renders BookDialog detail view and updates state after download", function()
        local deps, state, findButton = createMockDeps()
        UIKit._setDepsForTest(deps)

        local Http = require("kaijuan.util.http")
        Http.setDownloadHandler(function(__, part_path)
            local fake_epub = "PK\x03\x04test-epub-content"
                .. string.rep("\0", 30)
                .. "PK\x05\x06"
                .. string.rep("\0", 18)
            helper.writeFile(part_path, fake_epub)
            return true, nil, 200
        end)
        Sources.registerDynamic("mock_dl", {
            ID = "mock_dl",
            NAME = "測試書源",
            resolveDownload = function()
                return "https://example.test/book.epub", nil, { file_type = "epub" }
            end,
        })

        local opened_path = nil
        local book = {
            id = "bk1",
            source = "mock_dl",
            title = "測試好書",
            display_title = "測試好書",
            authors = "作者甲",
            file_type = "epub",
            description = "這是一本測試書籍。",
        }
        local detail = BookDialog.show(book, function(p)
            opened_path = p
        end)
        assert.is_not_nil(findButton("立即下載（EPUB）"))
        detail:startDownload()
        assert.is_not_nil(detail.saved_path)
        assert.is_not_nil(findButton("立即閱讀"))

        local confirm = state.shown[#state.shown]
        assert.equals("立即閱讀", confirm.ok_text)
        assert.equals("繼續找書", confirm.cancel_text)
        confirm.ok_callback()
        assert.equals(detail.saved_path, opened_path)
    end)

    it("shows external acquisition instructions without direct download for indirect books", function()
        local deps, __, findButton = createMockDeps()
        UIKit._setDepsForTest(deps)

        BookDialog.show({
            id = "epubtw_ind",
            source = "epubtw",
            title = "走過疫年",
            display_title = "走過疫年",
            authors = "延金芝",
            file_type = "epub",
            is_indirect = true,
            indirect_url = "https://www.kobo.com/tw/zh/ebook/example",
            indirect_title = "前往 Kobo 取得 EPUB",
        }, function() end)

        assert.is_nil(findButton("立即下載（EPUB）"))
        local back_btn = findButton("返回列表")
        assert.is_not_nil(back_btn)
        assert.is_false(back_btn.preselect)
        assert.equals(deps.Blitbuffer.COLOR_LIGHT_GRAY, back_btn.background)
    end)

    it("renders SettingsDialog and toggles bidirectional Chinese search and source folders", function()
        local deps, __, findButton, clearButtons = createMockDeps()
        UIKit._setDepsForTest(deps)

        local changed_called = false
        Settings:setGroupBySource(false)
        clearButtons()
        SettingsDialog.show(function()
            changed_called = true
        end)
        assert.is_true(Settings:getExpandZhSearch())
        local toggle_btn = findButton("已開啟")
        assert.is_not_nil(toggle_btn)
        toggle_btn.callback()
        assert.is_false(Settings:getExpandZhSearch())
        assert.is_true(changed_called)

        -- 驗證「依書源自動分類子資料夾」開關可正常切換
        clearButtons()
        SettingsDialog.show(function() end)
        local folder_btn = findButton("已關閉")
        assert.is_not_nil(folder_btn)
        folder_btn.callback()
        assert.is_true(Settings:getGroupBySource())
    end)

    it("protects against accidental library deletion in LibraryDialog.showManageLibrary", function()
        local deps, state = createMockDeps()
        UIKit._setDepsForTest(deps)

        local lib = assert(Libraries.add({
            name = "家裡 Calibre",
            url = "http://192.168.1.2:8080/opds",
            kind = "calibre",
        }))
        assert.equals(1, #Settings:getLibraries())

        local changed = false
        local manage_dialog = LibraryDialog.showManageLibrary(lib, function() end, function()
            changed = true
        end)
        -- 關閉按鈕不會刪除書庫
        manage_dialog.buttons[3][1].callback()
        assert.equals(1, #Settings:getLibraries())

        -- 點移除此書庫會先跳確認視窗，確認後才刪除
        manage_dialog = LibraryDialog.showManageLibrary(lib, function() end, function()
            changed = true
        end)
        manage_dialog.buttons[2][1].callback()
        local confirm = state.shown[#state.shown]
        assert.equals("確認移除", confirm.ok_text)
        assert.equals("取消", confirm.cancel_text)
        assert.equals(1, #Settings:getLibraries())

        confirm.ok_callback()
        assert.equals(0, #Settings:getLibraries())
        assert.is_true(changed)
    end)

    it("formats download progress text and maps technical errors to friendly Traditional Chinese", function()
        local Progress = require("kaijuan.ui.progress")
        assert.equals("450 KB", Progress.formatBytes(450 * 1024))
        assert.equals("1.5 MB", Progress.formatBytes(1.5 * 1024 * 1024))
        assert.equals(
            "正在下載《紅樓夢》…\n0.5 MB / 1.0 MB (50%)\n（點擊螢幕可取消）",
            Progress.formatProgressText("正在下載《紅樓夢》…\n（點擊螢幕可取消）", 512 * 1024, 1024 * 1024)
        )
        assert.equals(
            "正在下載《論語》…\n已下載 320 KB",
            Progress.formatProgressText("正在下載《論語》…", 320 * 1024, nil)
        )

        assert.matches("請求過於頻繁", UIKit.friendlyError("HTTP 429"))
        assert.matches("伺服器暫時忙碌", UIKit.friendlyError("維基文庫回應錯誤（HTTP 502）"))
        assert.matches("帳號與密碼", UIKit.friendlyError("HTTP 401"))
        assert.matches("找不到此書籍", UIKit.friendlyError("HTTP 404"))
        assert.matches("Wi%-Fi", UIKit.friendlyError("無法連線至伺服器"))
        assert.matches("Wi%-Fi", UIKit.friendlyError("wantread"))
        assert.matches("Wi%-Fi", UIKit.friendlyError("sink timeout"))
        assert.matches("SSL/TLS", UIKit.friendlyError("certificate verify failed"))
        assert.equals("自訂中文錯誤訊息", UIKit.friendlyError("自訂中文錯誤訊息"))
    end)

    it("detects already-downloaded books and switches card/detail buttons to reading mode", function()
        local Book = require("kaijuan.api.book")
        local deps, __, findButton, clearButtons = createMockDeps()
        UIKit._setDepsForTest(deps)

        local book = {
            id = "dl_exist",
            source = "wikisource",
            title = "紅樓夢",
            display_title = "紅樓夢",
            authors = "曹雪芹",
            file_type = "epub",
        }
        assert.is_nil(Book.existingPath(book, Settings:getDownloadDir()))

        local target_path = Book.path(book, Settings:getDownloadDir())
        helper.writeFile(target_path, "dummy-epub-data")
        assert.equals(target_path, Book.existingPath(book, Settings:getDownloadDir()))

        local opened = nil
        BrowserView.showSearchResults("搜尋：紅樓夢", {
            folders = {},
            books = { book },
            errors = {},
            next_pages = {},
        }, function(p)
            opened = p
        end)
        local read_btn = findButton("閱讀")
        assert.is_not_nil(read_btn)
        assert.is_false(read_btn.preselect)
        read_btn.callback()
        assert.equals(target_path, opened)

        clearButtons()
        BookDialog.show(book, function(p)
            opened = p
        end)
        local read_now_btn = findButton("立即閱讀")
        assert.is_not_nil(read_now_btn)
        assert.is_false(read_now_btn.preselect)
        assert.equals(deps.Blitbuffer.COLOR_LIGHT_GRAY, read_now_btn.background)
    end)

    it("runs async tasks with NetworkMgr/Trapper and triggers cleanup on cancel", function()
        local deps = createMockDeps()
        local online_calls = 0
        local cancel_cleaned = false
        local done_args = nil

        deps.NetworkMgr = {
            runWhenOnline = function(__, fn)
                online_calls = online_calls + 1
                fn()
            end,
        }

        -- 模擬正常完成
        deps.Trapper = {
            wrap = function(__, fn)
                fn()
            end,
            dismissableRunInSubprocess = function(__, work_fn)
                return true, work_fn()
            end,
        }
        UIKit.runAsyncTask(deps, {
            message = "測試任務",
            work = function()
                return "ok_path", nil
            end,
            on_done = function(completed, path, err)
                done_args = { completed = completed, path = path, err = err }
            end,
        })
        assert.equals(1, online_calls)
        assert.is_true(done_args.completed)
        assert.equals("ok_path", done_args.path)

        -- 模擬使用者點擊取消
        deps.Trapper.dismissableRunInSubprocess = function()
            return false
        end
        UIKit.runAsyncTask(deps, {
            message = "測試取消",
            work = function()
                return "never"
            end,
            on_cancel_cleanup = function()
                cancel_cleaned = true
            end,
            on_done = function(completed)
                done_args = { completed = completed }
            end,
        })
        assert.equals(2, online_calls)
        assert.is_true(cancel_cleaned)
        assert.is_false(done_args.completed)
    end)

    it("blocks download when disk space is insufficient and records recent downloads on success", function()
        local FileCheck = require("kaijuan.util.filecheck")
        local Http = require("kaijuan.util.http")
        local deps, state = createMockDeps()
        UIKit._setDepsForTest(deps)

        Sources.registerDynamic("mock_space_dl", {
            ID = "mock_space_dl",
            NAME = "空間測試書源",
            resolveDownload = function()
                return "https://example.test/lunyu.epub", nil, { file_type = "epub" }
            end,
        })

        local book = {
            id = "space_test",
            source = "mock_space_dl",
            title = "論語",
            display_title = "論語",
            authors = "孔子",
            file_type = "epub",
            bytes = 2 * 1024 * 1024,
        }

        local download_called = false
        Http.setDownloadHandler(function(__, part_path)
            download_called = true
            helper.writeFile(part_path, "PK\3\4valid-epub-dataPK\5\6\0\0\0\0")
            return true, nil, 200
        end)

        -- 模擬剩餘 1 MB，小於 2 MB + 2 MB 緩衝
        FileCheck.setFreeSpaceCommand(function()
            return "Filesystem 1024-blocks Used Available Capacity Mounted on\n"
                .. "/dev/disk1 10000 8976 1024 90% /\n"
        end)
        local ok_res, err = BookDialog.downloadBook(book, nil, nil)
        FileCheck.setFreeSpaceCommand(nil)

        assert.is_nil(ok_res)
        assert.equals("剩餘空間不足", err)
        assert.is_false(download_called)
        assert.matches("剩餘空間不足", state.shown[#state.shown].text)

        -- 模擬空間充足並成功下載
        FileCheck.setFreeSpaceCommand(function()
            return "Filesystem 1024-blocks Used Available Capacity Mounted on\n"
                .. "/dev/disk1 100000 10000 90000 10% /\n"
        end)
        local downloaded_cb_path = nil
        local saved_path, dl_err = BookDialog.downloadBook(book, nil, function(p)
            downloaded_cb_path = p
        end)
        FileCheck.setFreeSpaceCommand(nil)
        Http.setDownloadHandler(nil)

        assert.is_nil(dl_err)
        assert.is_not_nil(saved_path)
        assert.equals(saved_path, downloaded_cb_path)

        local recent = Settings:getRecentDownloads()
        assert.equals(1, #recent)
        assert.equals("論語", recent[1].title)
        assert.equals("孔子", recent[1].authors)
        assert.equals("mock_space_dl", recent[1].source)
        assert.equals(saved_path, recent[1].path)
    end)

    it("shows recent downloads button on HomeView and handles existing vs missing files", function()
        local deps, state, findButton = createMockDeps()
        UIKit._setDepsForTest(deps)

        local existing_path = helper.writeFile(helper.TMP_ROOT .. "/recent_ok.epub", "epub-content")
        local missing_path = helper.TMP_ROOT .. "/recent_gone.epub"
        Settings:addRecentDownload({
            title = "紅樓夢",
            authors = "曹雪芹",
            path = missing_path,
            source = "wikisource",
            downloaded_at = 100,
        })
        Settings:addRecentDownload({
            title = "西遊記",
            authors = "吳承恩",
            path = existing_path,
            source = "gutenberg",
            downloaded_at = 200,
        })

        HomeView.show(function() end)
        local recent_btn = findButton("最近下載 (2 本)")
        assert.is_not_nil(recent_btn)

        local opened = nil
        local changed_count = 0
        local dialog = HomeView.showRecentDownloads(function(p)
            opened = p
        end, function()
            changed_count = changed_count + 1
        end)
        assert.is_not_nil(dialog)
        assert.equals(3, #dialog.buttons)
        assert.matches("西遊記", dialog.buttons[1][1].text)
        assert.matches("%[已移除%]", dialog.buttons[2][1].text)

        -- 點擊存在的書籍會直接呼叫 on_open_book
        dialog.buttons[1][1].callback()
        assert.equals(existing_path, opened)

        -- 點擊已移除的書籍會自動清除該筆紀錄並提示
        dialog.buttons[2][1].callback()
        assert.equals(1, changed_count)
        assert.equals(1, #Settings:getRecentDownloads())
        assert.matches("找不到此書檔", state.shown[#state.shown].text)

        -- 點擊清除紀錄
        dialog = HomeView.showRecentDownloads(function() end, function()
            changed_count = changed_count + 1
        end)
        dialog.buttons[2][1].callback()
        assert.equals(2, changed_count)
        assert.equals(0, #Settings:getRecentDownloads())
    end)

    it("filters shelf items locally with Traditional/Simplified matching and clears filter", function()
        local sample_data = {
            folders = {
                { title = "政策白皮書", summary = "海洋與氣象白皮書" },
                { title = "政府公報", summary = "金門縣府公報" },
            },
            books = {
                {
                    id = "b1",
                    source = "datagov",
                    title = "中央銀行年報",
                    display_title = "中央銀行年報",
                    authors = "中央銀行",
                    description = "金融統計與貨幣政策",
                    year = "2026",
                },
                {
                    id = "b2",
                    source = "datagov",
                    title = "臺中客家文化期刊",
                    display_title = "臺中客家文化期刊",
                    authors = "臺中市政府",
                    description = "地方文化研究",
                    year = "2025",
                },
            },
        }

        local unfiltered = BrowserView.filterShelfItems(sample_data, "")
        assert.equals(2, #unfiltered.folders)
        assert.equals(2, #unfiltered.books)

        -- 繁簡雙向關鍵字匹配：「银行」可命中「中央銀行年報」
        local zh_filtered = BrowserView.filterShelfItems(sample_data, "银行")
        assert.equals(0, #zh_filtered.folders)
        assert.equals(1, #zh_filtered.books)
        assert.equals("b1", zh_filtered.books[1].id)

        local deps, __, findButton = createMockDeps()
        UIKit._setDepsForTest(deps)
        local mock_source = {
            NAME = "政府開放資料",
            needsOnline = function()
                return false
            end,
            browse = function()
                return sample_data, nil
            end,
        }
        local shelf = BrowserView.browseSource(mock_source, nil, function() end)
        assert.is_nil(findButton("關閉"))
        assert.is_not_nil(findButton("☰"))
        local overflow = shelf:openOverflowMenu()
        assert.equals("過濾目前清單", overflow.buttons[1][1].text)

        -- 開啟過濾對話框並套用關鍵字
        local dlg = shelf:openFilterDialog()
        dlg.getInputText = function()
            return "客家"
        end
        dlg.buttons[1][3].callback()
        assert.equals("客家", shelf.filter_query)
        assert.is_not_nil(findButton("過濾：「客家」（符合 1 筆 · 點此清除）"))

        -- 點擊橫幅清除過濾
        findButton("過濾：「客家」（符合 1 筆 · 點此清除）").callback()
        assert.equals("", shelf.filter_query)
    end)

    it("saves local HTML books offline via source:saveBook without calling Http.download", function()
        local Http = require("kaijuan.util.http")
        local deps = createMockDeps()
        local online_checked = 0
        deps.NetworkMgr = {
            runWhenOnline = function(__, fn)
                online_checked = online_checked + 1
                fn()
            end,
        }
        UIKit._setDepsForTest(deps)

        local http_called = false
        Http.setDownloadHandler(function()
            http_called = true
            return true, nil, 200
        end)

        local save_called = false
        Sources.registerDynamic("mock_local_html", {
            ID = "mock_local_html",
            NAME = "本地 HTML 測試書源",
            saveBook = function(__, __, dest_path)
                save_called = true
                helper.writeFile(dest_path, "<!DOCTYPE html><html><body>ok</body></html>")
                return dest_path, nil
            end,
        })

        local saved, err = BookDialog.downloadBook({
            id = "lh1",
            source = "mock_local_html",
            title = "雲豹",
            display_title = "雲豹",
            authors = "國立自然科學博物館",
            file_type = "html",
            is_local_html = true,
        }, nil, nil)
        Http.setDownloadHandler(nil)

        assert.is_nil(err)
        assert.is_not_nil(saved)
        assert.is_true(save_called)
        assert.is_false(http_called)
        assert.equals(0, online_checked)
    end)

    it("uses a clean top-right custom menu with plain-language help and dataset removal", function()
        local deps, state, findButton = createMockDeps()
        UIKit._setDepsForTest(deps)

        assert(Settings:addDataGovDataset {
            id = "ds_175492",
            title = "中央銀行年報",
            kind = "dataset_v2",
            dataset_id = 175492,
            url = "https://data.gov.tw/api/v2/rest/dataset/175492",
        })

        local mock_source = {
            NAME = "政府開放資料",
            needsOnline = function()
                return false
            end,
            discover = function()
                return nil, "mock"
            end,
            browse = function()
                return {
                    title = "政府開放資料書架",
                    folders = { { title = "文史典藏與藝文導讀", url = "datagov:cat:culture_reading" } },
                    books = {},
                },
                    nil
            end,
        }

        local shelf = BrowserView.browseSource(mock_source, nil, function() end)
        -- 頂部不再顯示滿版技術按鈕，改收進右上角「☰」選單
        assert.is_nil(findButton("＋ 加入政府開放資料集（data.gov.tw ID／JSON 網址）"))
        assert.is_not_nil(findButton("☰"))
        local overflow = shelf:openOverflowMenu()
        local has_custom_entry = false
        for __, row in ipairs(overflow.buttons) do
            if row[1].text == "自訂政府資料集" then
                has_custom_entry = true
            end
        end
        assert.is_true(has_custom_entry)

        local menu = shelf:openDataGovCustomMenu()
        assert.matches("一般閱讀直接逛下方精選分類即可", menu.title)
        assert.equals(5, #menu.buttons)
        assert.matches("探索全臺官方書刊", menu.buttons[1][1].text)

        -- 點擊 3 步驟教學
        menu.buttons[3][1].callback()
        assert.matches("175492", state.shown[#state.shown].text)

        -- 管理並移除自訂資料集
        local manage = shelf:openManageDataGovDatasets()
        assert.equals(2, #manage.buttons)
        manage.buttons[1][1].callback()
        local confirm = state.shown[#state.shown]
        assert.equals("確認移除", confirm.ok_text)
        confirm.ok_callback()
        assert.equals(0, #Settings:getDataGovDatasets())
    end)

    it("toggles one-tap bookmarking for explored data.gov.tw datasets in ShelfView", function()
        local deps, __, findButton = createMockDeps()
        UIKit._setDepsForTest(deps)

        local mock_source = {
            NAME = "政府開放資料",
            needsOnline = function()
                return false
            end,
            browse = function()
                return {
                    title = "金融穩定報告",
                    folders = {},
                    books = {},
                    bookmark_entry = {
                        id = "ds_175401",
                        title = "金融穩定報告",
                        agency = "中央銀行",
                        kind = "dataset_v2",
                        dataset_id = "175401",
                        url = "https://data.gov.tw/api/v2/rest/dataset/175401",
                    },
                },
                    nil
            end,
        }

        local shelf = BrowserView.browseSource(mock_source, "datagov:index:175401", function() end)
        local function findMenuItem(menu, label)
            for __, row in ipairs(menu.buttons) do
                if row[1].text == label then
                    return row[1]
                end
            end
            return nil
        end

        local fav_item = findMenuItem(shelf:openOverflowMenu(), "收藏此資料集")
        assert.is_not_nil(fav_item)
        fav_item.callback()
        assert.equals(1, #Settings:getDataGovDatasets())
        assert.equals("ds_175401", Settings:getDataGovDatasets()[1].id)

        local saved_item = findMenuItem(shelf:openOverflowMenu(), "取消收藏此資料集")
        assert.is_not_nil(saved_item)
        saved_item.callback()
        assert.equals(0, #Settings:getDataGovDatasets())
        assert.is_not_nil(findMenuItem(shelf:openOverflowMenu(), "收藏此資料集"))
    end)

    it("closes all stacked screens in one tap while keeping back navigation single-level", function()
        local deps, state, findButton, clearButtons = createMockDeps()
        UIKit._setDepsForTest(deps)

        assert.equals(0, UIKit.closeAllScreens())

        local mock_source = {
            NAME = "測試書架",
            needsOnline = function()
                return false
            end,
            browse = function()
                return { title = "首層", folders = {}, books = {} }, nil
            end,
        }
        local book = {
            id = "b_close",
            source = "wikisource",
            title = "測試書",
            display_title = "測試書",
            file_type = "epub",
        }

        -- 1. 疊三層：HomeView -> ShelfView -> BookDialog
        local home = HomeView.show(function() end)
        local shelf = BrowserView.browseSource(mock_source, nil, function() end)
        clearButtons()
        local detail = BookDialog.show(book, function() end)

        -- 左上「← 返回」只關閉 BookDialog 單層
        local closed_before_back = #state.closed
        local back_btn = findButton("← 返回")
        assert.is_not_nil(back_btn)
        back_btn.callback()
        assert.equals(closed_before_back + 1, #state.closed)
        assert.equals(detail, state.closed[closed_before_back + 1])

        -- 再開 BookDialog，點右上「關閉」應由上而下一次關閉全部 3 層
        clearButtons()
        local detail2 = BookDialog.show(book, function() end)
        local closed_before_all = #state.closed
        local close_btn = findButton("關閉")
        assert.is_not_nil(close_btn)
        close_btn.callback()
        assert.equals(closed_before_all + 3, #state.closed)
        assert.equals(detail2, state.closed[closed_before_all + 1])
        assert.equals(shelf, state.closed[closed_before_all + 2])
        assert.equals(home, state.closed[closed_before_all + 3])

        -- 2. 搜尋結果頁（含 on_new_search）同時提供「重搜」與「關閉」，且關閉會連同 HomeView 關閉
        local home2 = HomeView.show(function() end)
        clearButtons()
        local results = BrowserView.showSearchResults(
            "搜尋：測試",
            { folders = {}, books = {}, errors = {} },
            function() end,
            nil,
            nil,
            { on_new_search = function() end }
        )
        assert.is_not_nil(findButton("重搜"))
        local res_close = findButton("關閉")
        assert.is_not_nil(res_close)
        local before_res_close = #state.closed
        res_close.callback()
        assert.equals(before_res_close + 2, #state.closed)
        assert.equals(results, state.closed[before_res_close + 1])
        assert.equals(home2, state.closed[before_res_close + 2])

        -- 3. 重複呼叫 HomeView.show() 會先關閉舊首頁
        local home3 = HomeView.show(function() end)
        local before_reopen = #state.closed
        local home4 = HomeView.show(function() end)
        assert.equals(before_reopen + 1, #state.closed)
        assert.equals(home3, state.closed[before_reopen + 1])

        -- 4. UIKit.closeAllScreens() 可一次清掉剩餘開啟中的視窗
        assert.equals(1, UIKit.closeAllScreens())
        assert.equals(home4, state.closed[#state.closed])
        assert.equals(0, UIKit.closeAllScreens())
    end)

    it("uses a single top-right overflow menu button on HomeView with anchored options", function()
        local deps, state, findButton, clearButtons = createMockDeps()
        UIKit._setDepsForTest(deps)
        Settings:addRecentDownload({
            title = "測試紀錄書",
            authors = "作者",
            path = helper.TMP_ROOT .. "/dummy.epub",
            source = "wikisource",
            downloaded_at = os.time(),
        })

        clearButtons()
        local home = HomeView.show(function() end)
        assert.is_nil(findButton("說明"))
        assert.is_nil(findButton("設定"))
        assert.is_nil(findButton("關閉"))

        local menu_btn = findButton("☰")
        assert.is_not_nil(menu_btn)
        assert.equals("appbar.menu", menu_btn.icon)

        menu_btn.callback()
        local menu = state.shown[#state.shown]
        assert.equals("function", type(menu.anchor))
        local anchor_geom, is_rt = menu.anchor()
        assert.is_true(is_rt)
        assert(anchor_geom.x > 0)

        -- 依序為：使用說明、文獻庫設定、最近下載、更新本地索引、檢查外掛更新、關閉開卷文獻庫
        assert.equals(6, #menu.buttons)
        assert.equals("使用說明", menu.buttons[1][1].text)
        assert.equals("文獻庫設定", menu.buttons[2][1].text)
        assert.matches("最近下載", menu.buttons[3][1].text)
        assert.equals("更新本地索引", menu.buttons[4][1].text)
        assert.equals("檢查外掛更新", menu.buttons[5][1].text)
        assert.equals("關閉開卷文獻庫", menu.buttons[6][1].text)

        -- 點「檢查外掛更新」透過 Http mock 回報目前已是最新
        local Http = require("kaijuan.util.http")
        local Updater = require("kaijuan.util.updater")
        local cur_ver = Updater.getCurrentVersion()
        Http.setHandler(function(url)
            return string.format('{"version":"%s","tag":"v%s"}', cur_ver, cur_ver), nil, 200, url
        end)
        home:checkForUpdate()
        assert.matches("最新版本", state.shown[#state.shown].text)

        -- 點「關閉開卷文獻庫」會關閉選單與 HomeView
        local before_exit = #state.closed
        menu.buttons[6][1].callback()
        assert.equals(before_exit + 2, #state.closed)
        assert.equals(menu, state.closed[before_exit + 1])
        assert.equals(home, state.closed[before_exit + 2])
    end)

    it("shows tap-to-filter quick chips bar in ShelfView and filters without keyboard", function()
        local deps, state, findButton, clearButtons = createMockDeps()
        UIKit._setDepsForTest(deps)

        local mock_source = {
            NAME = "臺灣政府書庫",
            needsOnline = function()
                return false
            end,
            browse = function()
                return {
                    title = "臺北市古蹟（211）",
                    folders = {},
                    books = {
                        { id = "m1", source = "datagov", title = "龍山寺", description = "類別：國定古蹟 · 寺廟" },
                        { id = "m2", source = "datagov", title = "林安泰古厝", description = "類別：古蹟 · 宅第" },
                    },
                    filter_chips = {
                        { label = "寺廟", count = 1 },
                        { label = "宅第", count = 1 },
                    },
                },
                    nil
            end,
        }

        clearButtons()
        local shelf = BrowserView.browseSource(mock_source, "datagov:preset:boch_monuments_taipei", function() end)
        local temple_btn = findButton("寺廟")
        assert.is_not_nil(temple_btn)
        assert.is_not_nil(findButton("宅第"))

        temple_btn.callback()
        assert.equals("寺廟", shelf.filter_query)
        assert.is_not_nil(findButton("過濾：「寺廟」（符合 1 筆 · 點此清除）"))

        -- 超過 4 個快篩標籤時，前 3 格直接呈現＋第 4 格「更多 ▾」開啟完整快篩視窗
        local many_source = {
            ID = "datagov",
            NAME = "臺灣政府書庫",
            needsOnline = function()
                return false
            end,
            browse = function()
                return {
                    title = "多標籤測試",
                    folders = {},
                    books = {
                        { id = "m1", source = "datagov", title = "項目一", description = "類別：戊類" },
                    },
                    filter_chips = {
                        { label = "甲類", count = 1 },
                        { label = "乙類", count = 2 },
                        { label = "丙類", count = 3 },
                        { label = "丁類", count = 4 },
                        { label = "戊類", count = 1 },
                    },
                },
                    nil
            end,
        }
        clearButtons()
        local many_shelf = BrowserView.browseSource(many_source, "datagov:many", function() end)
        local more_btn = findButton("更多 ▾")
        assert.is_not_nil(more_btn)
        more_btn.callback()
        local dlg = state.shown[#state.shown]
        assert.equals("戊類（1）", dlg.buttons[3][1].text)
        dlg.buttons[3][1].callback()
        assert.equals("戊類", many_shelf.filter_query)
    end)

    it("shows secondary update button for downloaded books and overwrites safely", function()
        local Http = require("kaijuan.util.http")
        local deps, state, findButton, clearButtons = createMockDeps()
        UIKit._setDepsForTest(deps)

        local book = {
            id = "upd1",
            source = "mock_upd",
            title = "更新測試書",
            display_title = "更新測試書",
            authors = "測試機關",
            file_type = "pdf",
            download_url = "https://example.org/upd1.pdf",
        }
        local dl_dir = Settings:getDownloadDir()
        local Book = require("kaijuan.api.book")
        local existing_path = Book.path(book, dl_dir)
        local old_pdf = "%PDF-1.4\nold\nstartxref\n10\n%%EOF\n"
        local new_pdf = "%PDF-1.4\nnew\nstartxref\n10\n%%EOF\n"
        helper.writeFile(existing_path, old_pdf)

        Sources.registerDynamic("mock_upd", {
            ID = "mock_upd",
            NAME = "測試更新書源",
            resolveDownload = function(__, b)
                return b.download_url, nil, { file_type = "pdf" }
            end,
        })

        clearButtons()
        BookDialog.show(book, function() end, nil)
        assert.is_not_nil(findButton("立即閱讀"))
        local update_btn = findButton("重新下載（更新）")
        assert.is_not_nil(update_btn)

        -- 模擬更新失敗：保留舊檔並提示
        Http.setDownloadHandler(function()
            return false, "network down", 500
        end)
        update_btn.callback()
        local f1 = assert(io.open(existing_path, "rb"))
        assert.equals(old_pdf, f1:read("*a"))
        f1:close()
        assert.matches("已保留原本的檔案", state.shown[#state.shown].text)

        -- 模擬更新成功：原子覆蓋舊檔並提示更新完成
        Http.setDownloadHandler(function(__, part_path)
            helper.writeFile(part_path, new_pdf)
            return true, nil, 200
        end)
        update_btn.callback()
        Http.setDownloadHandler(nil)
        local f2 = assert(io.open(existing_path, "rb"))
        assert.equals(new_pdf, f2:read("*a"))
        f2:close()
        assert.matches("更新完成", state.shown[#state.shown].text)
    end)

    it("preserves nil,err and catches exceptions in UIKit.runAsyncTask Trapper path", function()
        local deps = createMockDeps()
        deps.Trapper = {
            wrap = function(__, fn)
                fn()
            end,
            dismissableRunInSubprocess = function(__, work)
                return true, work()
            end,
        }

        local got_completed, got_val, got_err
        UIKit.runAsyncTask(deps, {
            message = "測試下載",
            require_online = false,
            work = function()
                return nil, "具體失敗原因"
            end,
            on_done = function(completed, val, err)
                got_completed, got_val, got_err = completed, val, err
            end,
        })
        assert.is_true(got_completed)
        assert.is_nil(got_val)
        assert.equals("具體失敗原因", got_err)

        local ex_completed, ex_val, ex_err
        UIKit.runAsyncTask(deps, {
            message = "測試例外",
            require_online = false,
            work = function()
                error("boom tmpname")
            end,
            on_done = function(completed, val, err)
                ex_completed, ex_val, ex_err = completed, val, err
            end,
        })
        assert.is_true(ex_completed)
        assert.is_nil(ex_val)
        assert.matches("boom tmpname", ex_err)
    end)

    it("shows Android permission guidance when download dir is not writable", function()
        local deps, state = createMockDeps()
        UIKit._setDepsForTest(deps)
        local blocker = helper.TMP_ROOT .. "/not_a_dir"
        helper.writeFile(blocker, "file blocking mkdir")
        Settings:setDownloadDir(blocker)
        Settings:setGroupBySource(true)

        local ok_res, err = BookDialog.downloadBook({
            id = "perm1",
            source = "gutenberg",
            title = "紅樓夢",
            file_type = "epub",
        }, nil, nil)
        assert.is_nil(ok_res)
        assert.matches("無法寫入下載資料夾", err)
        assert.matches("所有檔案存取權限", state.shown[#state.shown].text)

        assert.matches("所有檔案存取權限", UIKit.friendlyError("Permission denied"))
        assert.matches("所有檔案存取權限", UIKit.friendlyError("EACCES"))
    end)

    it("fills rounded B&W primary buttons directly and preserves the Kaleido-3 palette", function()
        local ok_ffi, ffi = pcall(require, "ffi")
        local cdata_colors = {}
        if ok_ffi then
            pcall(ffi.cdef, "typedef struct { uint32_t v; } kj_test_rgb32;")
            pcall(ffi.metatype, "kj_test_rgb32", {
                __eq = function(a, b)
                    -- Mirror KOReader Blitbuffer ColorRGB32_mt.__eq crash on nil
                    local bv = b.v
                    return a.v == bv
                end,
            })
        end
        local function makeColor(hex)
            if ok_ffi then
                if not cdata_colors[hex] then
                    local num = tonumber((hex:gsub("^#", "")), 16) or 0
                    cdata_colors[hex] = ffi.new("kj_test_rgb32", num)
                end
                return cdata_colors[hex]
            end
            return "COLOR:" .. tostring(hex)
        end

        local function makeThemeDeps(is_color)
            local d = createMockDeps()
            d.Blitbuffer.colorFromString = function(hex)
                return makeColor(hex)
            end
            d.Device.screen.isColorEnabled = function()
                return is_color
            end
            local orig_btn_new = d.Button.new
            d.Button.new = function(self_cls, o)
                local b = orig_btn_new(self_cls, o)
                b.frame = { color = o.background or o.border_color }
                return b
            end
            return d
        end

        Settings:setColorUI("auto")
        local bw_deps = makeThemeDeps(false)
        local bw_theme = UIKit.getTheme(bw_deps)
        assert.is_false(bw_theme.is_color)
        assert.is_nil(UIKit.getSourceColor(bw_deps, "datagov"))
        local bw_btn = UIKit.createButton(bw_deps, { text = "下載", primary = true, width = 120, height = 40 })
        assert.is_false(bw_btn.preselect)
        assert.equals(bw_deps.Blitbuffer.COLOR_LIGHT_GRAY, bw_btn.background)
        assert.equals(bw_deps.Blitbuffer.COLOR_BLACK, bw_btn.frame.color)
        assert.equals(2, bw_btn.bordersize)

        -- 彩色閱讀器：文字維持純黑、取消反白改用淺底色塊＋彩色邊框（且不觸發 ColorRGB32 ~= nil 當機）
        local c_deps = makeThemeDeps(true)
        local c_theme = UIKit.getTheme(c_deps)
        assert.is_true(c_theme.is_color)
        assert.equals(c_deps.Blitbuffer.COLOR_BLACK, c_theme.text)
        assert.equals(makeColor("#1A5FA8"), c_theme.brand)
        assert.equals(makeColor("#1A5FA8"), UIKit.getSourceColor(c_deps, "datagov"))
        assert.equals(makeColor("#4A6572"), UIKit.getSourceColor(c_deps, "unknown_src"))

        local c_primary = UIKit.createButton(c_deps, { text = "下載", primary = true, width = 120, height = 40 })
        assert.is_false(c_primary.preselect)
        assert.equals(c_theme.primary_bg, c_primary.background)
        assert.equals(c_theme.primary, c_primary.frame.color)

        local c_accent = UIKit.createButton(c_deps, { text = "更正答案", tone = "accent", width = 120, height = 40 })
        assert.equals(c_theme.accent_bg, c_accent.background)
        assert.equals(c_theme.accent, c_accent.frame.color)

        local c_success = UIKit.createButton(c_deps, { text = "立即閱讀", tone = "success", width = 120, height = 40 })
        assert.equals(c_theme.success_bg, c_success.background)
        assert.equals(c_theme.success, c_success.frame.color)

        local badge_c = UIKit.createStatusBadge(c_deps, "✓ 已下載", "success")
        assert.equals(0, badge_c.bordersize)
        assert.equals(c_theme.success_bg, badge_c.background)
        local badge_bw = UIKit.createStatusBadge(bw_deps, "✓ 已下載", "success")
        assert.equals(1, badge_bw.bordersize)
        assert.equals(bw_deps.Blitbuffer.COLOR_WHITE, badge_bw.background)

        local seg_c = UIKit.createSegmentedBar(c_deps, {
            items = {
                { key = "a", label = "找書" },
                { key = "b", label = "逛書架" },
            },
            active_key = "a",
            content_w = 400,
        })
        assert.equals(c_theme.primary_bg, seg_c[1][1].background)
        assert.equals("✓ 找書", seg_c[1][1].text)
        local seg_bw = UIKit.createSegmentedBar(bw_deps, {
            items = {
                { key = "a", label = "找書" },
                { key = "b", label = "逛書架" },
            },
            active_key = "b",
            content_w = 400,
        })
        assert.equals(bw_deps.Blitbuffer.COLOR_LIGHT_GRAY, seg_bw[1][3].background)
        assert.equals("✓ 逛書架", seg_bw[1][3].text)

        -- 使用者可手動強制純黑白
        Settings:setColorUI("bw")
        assert.is_false(UIKit.getTheme(c_deps).is_color)
        assert.is_nil(UIKit.getSourceColor(c_deps, "datagov"))
        Settings:setColorUI("auto")
    end)

    it("tracks last shelf, toggles pinned shelves in ShelfView, and shows shortcuts on Browse tab", function()
        local deps, state = createMockDeps { scale = 1.8, real_text_height = true }
        UIKit._setDepsForTest(deps)
        Settings:clearPinnedShelves()
        Settings:clearLastShelf()

        local function collectTexts(widget, out)
            out = out or {}
            if type(widget) ~= "table" then
                return out
            end
            if type(widget.text) == "string" then
                table.insert(out, widget.text)
            end
            for i = 1, #widget do
                collectTexts(widget[i], out)
            end
            if type(widget.frame) == "table" then
                collectTexts(widget.frame, out)
            end
            if type(widget.callback) == "function" and type(widget.text) == "string" then
                out._buttons = out._buttons or {}
                out._buttons[widget.text] = widget.callback
            end
            return out
        end

        -- 未收藏且無紀錄時，逛書架頂端不顯示任何捷徑列
        local empty_home = HomeView.show(function() end, { initial_tab = "browse" })
        local empty_texts = collectTexts(empty_home[1])
        local found_shortcut = false
        for __, txt in ipairs(empty_texts) do
            if txt:find("常逛分類", 1, true) or txt:find("上次", 1, true) then
                found_shortcut = true
            end
        end
        assert.is_false(found_shortcut)

        -- 模擬支援 ID、分類資料夾與 filter_chips 的書源
        local mock_src = {
            ID = "mock_pinned_src",
            NAME = "模擬書庫",
            CAN_BROWSE = true,
            needsOnline = function()
                return false
            end,
            browse = function(__, url)
                if not url then
                    return {
                        title = "模擬書庫首頁",
                        folders = { { title = "精選專區", url = "mock:featured" } },
                        books = {},
                    },
                        nil
                elseif url == "mock:featured" then
                    return {
                        title = "精選專區",
                        folders = {},
                        books = { { id = "m1", source = "mock_pinned_src", title = "書 A", display_title = "書 A" } },
                        filter_chips = {
                            { label = "歷史", url = "mock:chip:history" },
                        },
                    },
                        nil
                elseif url == "mock:chip:history" then
                    return {
                        title = "精選專區 · 歷史",
                        folders = {},
                        books = { { id = "m1", source = "mock_pinned_src", title = "書 A", display_title = "書 A" } },
                        filter_chips = {
                            { label = "歷史", url = "mock:chip:history" },
                        },
                    },
                        nil
                end
                return nil, "not found"
            end,
        }

        local shelf = BrowserView.browseSource(mock_src, nil, function() end)
        local last = Settings:getLastShelf()
        assert.is_not_nil(last)
        assert.equals("mock_pinned_src", last.source_id)
        assert.equals("", last.url)

        -- 進入子資料夾後會更新 last_shelf，並於「☰」選單內提供「加入常逛分類」
        shelf:openFolder({ title = "精選專區", url = "mock:featured" })
        last = Settings:getLastShelf()
        assert.equals("mock:featured", last.url)
        assert.equals("精選專區", last.title)

        local function findMenuItem(menu, label)
            for __, row in ipairs(menu.buttons) do
                if row[1].text == label then
                    return row[1]
                end
            end
            return nil
        end
        local pin_item = findMenuItem(shelf:openOverflowMenu(), "加入常逛分類")
        assert.is_not_nil(pin_item)
        pin_item.callback()
        assert.is_true(Settings:isShelfPinned("mock_pinned_src", "mock:featured"))

        assert.is_not_nil(findMenuItem(shelf:openOverflowMenu(), "取消常逛收藏"))

        -- 點擊無 count 的快篩 chip 仍能正常切換並更新 last_shelf
        local chip_dialog = shelf:openQuickFilterDialog(shelf.current.data.filter_chips)
        assert.equals("歷史", chip_dialog.buttons[1][1].text)
        chip_dialog.buttons[1][1].callback()
        last = Settings:getLastShelf()
        assert.equals("mock:chip:history", last.url)

        -- 回到逛書架頂端，應同時顯示「★ 常逛分類 (1)」與「↺ 上次：...」，且高度不溢出
        local home = HomeView.show(function() end, { initial_tab = "browse" })
        local home_texts = collectTexts(home[1])
        assert.is_not_nil(home_texts._buttons["★ 常逛分類 (1)"])
        local has_last_btn = false
        for __, txt in ipairs(home_texts) do
            if txt:find("↺ 上次：", 1, true) then
                has_last_btn = true
            end
        end
        assert.is_true(has_last_btn)
        local main_col = home[1][1][1]
        local footer_node = home[1][2]
        local main_h = main_col:getSize().h
        local footer_h = (footer_node and footer_node[1] and footer_node[1][1] and footer_node[1][1]:getSize().h) or 0
        assert(main_h + footer_h <= 1448, string.format("browse overflow: %d + %d > 1448", main_h, footer_h))

        -- 失效／已移除書源捷徑會透過 ConfirmBox 提示並允許移除
        state.shown = {}
        HomeView.openSavedShelf(deps, {
            source_id = "deleted_source_xyz",
            url = "deleted:url",
            title = "已移除書庫",
            source_name = "舊書庫",
        }, function() end, function() end, "pinned")
        assert.is_not_nil(state.shown[#state.shown])
        assert.equals("移除捷徑", state.shown[#state.shown].ok_text)
        assert.equals("function", type(state.shown[#state.shown].ok_callback))

        Settings:addPinnedShelf({
            source_id = "deleted_source_xyz",
            url = "deleted:url",
            title = "已移除書庫",
            source_name = "舊書庫",
        })
        assert.is_true(Settings:isShelfPinned("deleted_source_xyz", "deleted:url"))
        state.shown[#state.shown].ok_callback()
        assert.is_false(Settings:isShelfPinned("deleted_source_xyz", "deleted:url"))
    end)

    it("shows stale index update banner only when online and older than 7 days", function()
        local IndexStore = require("kaijuan.util.index_store")
        local deps = createMockDeps()
        UIKit._setDepsForTest(deps)
        Settings:setWelcomeSeen(true)

        local online = false
        deps.NetworkMgr = {
            isOnline = function()
                return online
            end,
        }

        local function collectTexts(widget, out)
            out = out or {}
            if type(widget) ~= "table" then
                return out
            end
            if type(widget.text) == "string" then
                table.insert(out, widget.text)
            end
            for i = 1, #widget do
                collectTexts(widget[i], out)
            end
            if type(widget.frame) == "table" then
                collectTexts(widget.frame, out)
            end
            if type(widget.callback) == "function" and type(widget.text) == "string" then
                out._buttons = out._buttons or {}
                out._buttons[widget.text] = widget.callback
            end
            return out
        end

        local function hasBanner(home)
            for __, txt in ipairs(collectTexts(home[1])) do
                if txt:find("超過 7 天未更新", 1, true) then
                    return true
                end
            end
            return false
        end

        -- 全新安裝且內建索引仍新鮮（即使連網與 last_index_update == 0）絕不誤報
        online = true
        IndexStore._setBundledTimestampForTest(os.time())
        local bundled_fresh_home = HomeView.show(function() end, { initial_tab = "search" })
        assert.is_false(hasBanner(bundled_fresh_home))

        -- 離線時即使索引過舊也絕不顯示提示
        online = false
        IndexStore._setBundledTimestampForTest(1)
        Settings:setLastIndexUpdate(1)
        local offline_home = HomeView.show(function() end, { initial_tab = "search" })
        assert.is_false(hasBanner(offline_home))

        -- 連網且剛更新過也不顯示提示
        online = true
        Settings:setLastIndexUpdate(os.time())
        local fresh_home = HomeView.show(function() end, { initial_tab = "search" })
        assert.is_false(hasBanner(fresh_home))

        -- 連網且超過 7 天顯示提示；點擊 × 後寫入暫緩並跨新實例維持隱藏
        Settings:setLastIndexUpdate(1)
        local stale_home = HomeView.show(function() end, { initial_tab = "search" })
        assert.is_true(hasBanner(stale_home))
        local btns = collectTexts(stale_home[1])._buttons
        assert.is_not_nil(btns["×"])
        btns["×"]()
        assert.is_false(hasBanner(stale_home))
        assert.is_true(Settings:getIndexUpdateSnoozeUntil() > os.time())

        local reopened_home = HomeView.show(function() end, { initial_tab = "search" })
        assert.is_false(hasBanner(reopened_home))
    end)

    it("supports tappable page jump dialog on pagination with more than 2 pages", function()
        local deps, state, findButton, clearButtons = createMockDeps()
        UIKit._setDepsForTest(deps)

        local jumped = nil
        clearButtons()
        UIKit.createFooterPagination(deps, {
            content_w = 1000,
            page = 1,
            total_pages = 5,
            on_prev = function() end,
            on_next = function() end,
            on_jump_page = function(target)
                jumped = target
            end,
        })
        local jump_btn = findButton("第 1 / 5 頁 ▾")
        assert.is_not_nil(jump_btn)
        jump_btn.callback()
        local dlg = state.shown[#state.shown]
        assert.is_not_nil(dlg)
        assert.equals("第 5 頁（末頁）", dlg.buttons[1][1].text)
        dlg.buttons[1][1].callback()
        assert.equals(5, jumped)
    end)

    it("supports selecting a 5th source via 更多 ▾ in ResultsView filter bar", function()
        local deps, state, findButton, clearButtons = createMockDeps()
        UIKit._setDepsForTest(deps)

        local books = {}
        for i, sid in ipairs({ "datagov", "openmuseum", "wikisource", "gutenberg", "cbeta" }) do
            table.insert(books, {
                id = "b" .. i,
                source = sid,
                title = "書 " .. i,
                display_title = "書 " .. i,
                authors = "作者",
                file_type = "epub",
            })
        end
        clearButtons()
        local view = BrowserView.showSearchResults(
            "測試",
            { books = books, folders = {}, errors = {}, next_pages = {} },
            function() end
        )
        local more_btn = findButton("更多 ▾")
        assert.is_not_nil(more_btn)
        more_btn.callback()
        local dlg = state.shown[#state.shown]
        assert.is_not_nil(dlg)
        local picked = false
        for __, row in ipairs(dlg.buttons) do
            for __, cell in ipairs(row) do
                if cell.text:find("CBETA", 1, true) then
                    cell.callback()
                    picked = true
                    break
                end
            end
        end
        assert.is_true(picked)
        assert.equals("cbeta", view.source_filter)
    end)

    it("shows status badges on BookDialog and drops redundant 返回列表 for downloadable books", function()
        local deps, __, findButton, clearButtons = createMockDeps()
        UIKit._setDepsForTest(deps)
        local Book = require("kaijuan.api.book")

        local book = {
            id = "badge_test_1",
            source = "datagov",
            title = "測試報告",
            display_title = "測試報告",
            authors = "測試機關",
            file_type = "pdf",
            download_url = "https://example.org/badge.pdf",
        }

        clearButtons()
        local v_new = BookDialog.show(book, function() end)
        assert.is_not_nil(findButton("立即下載（PDF）"))
        assert.is_nil(findButton("返回列表"))
        assert.is_not_nil(v_new)

        local path = Book.path(book, Settings:getDownloadDir())
        helper.writeFile(path, "%PDF-1.4\nbody\nstartxref\n10\n%%EOF\n")
        local v_dl = BookDialog.show(book, function() end)
        local function collectTexts(widget, out)
            out = out or {}
            if type(widget) ~= "table" then
                return out
            end
            if type(widget.text) == "string" then
                table.insert(out, widget.text)
            end
            for i = 1, #widget do
                collectTexts(widget[i], out)
            end
            if type(widget.frame) == "table" then
                collectTexts(widget.frame, out)
            end
            return out
        end
        local joined = table.concat(collectTexts(v_dl[1]), "\n")
        assert.matches("✓ 已下載", joined)
        assert.matches("PDF", joined)
    end)

    it("provides decluttered icon header, 1-tap source root, and 1-tap returnToHome in ShelfView", function()
        local deps, state, findButton, clearButtons = createMockDeps()
        UIKit._setDepsForTest(deps)

        local home = HomeView.show(function() end, { initial_tab = "browse" })
        local deep_source = {
            ID = "datagov",
            NAME = "臺灣政府書庫",
            needsOnline = function()
                return false
            end,
            browse = function(__, url)
                if not url then
                    return { title = "臺灣政府書庫", folders = { { title = "分類A", url = "l2" } }, books = {} }, nil
                elseif url == "l2" then
                    return { title = "分類A", folders = { { title = "子分類B", url = "l3" } }, books = {} }, nil
                end
                return { title = "子分類B", folders = {}, books = {} }, nil
            end,
        }

        clearButtons()
        local shelf = BrowserView.browseSource(deep_source, nil, function() end)
        -- 第 1 層只留單一「☰」按鈕，無需額外「首頁」圖示
        assert.is_not_nil(findButton("☰"))
        assert.is_nil(findButton("首頁"))

        -- 鑽到第 3 層（depth == 2）後出現「首頁」圖示鈕與「回到頂層」選單項
        clearButtons()
        shelf:openFolder({ title = "分類A", url = "l2" })
        clearButtons()
        shelf:openFolder({ title = "子分類B", url = "l3" })
        assert.equals(2, #shelf.stack)
        local home_btn = findButton("首頁")
        assert.is_not_nil(home_btn)
        assert.is_not_nil(findButton("☰"))

        local menu = shelf:openOverflowMenu()
        local root_item, home_item = nil, nil
        for __, row in ipairs(menu.buttons) do
            if row[1].text == "回到「政府書庫」頂層" then
                root_item = row[1]
            elseif row[1].text == "回到開卷首頁" then
                home_item = row[1]
            end
        end
        assert.is_not_nil(root_item)
        assert.is_not_nil(home_item)

        -- 點「回到頂層」清空堆疊並回到書源根目錄
        root_item.callback()
        assert.equals(0, #shelf.stack)
        assert.equals("臺灣政府書庫", shelf.current.title)

        -- 再次鑽深並點右上「首頁」鈕，一鍵關閉 ShelfView 但保留 HomeView
        clearButtons()
        shelf:openFolder({ title = "分類A", url = "l2" })
        state.closed = {}
        findButton("首頁").callback()
        assert.equals(1, #state.closed)
        assert.equals(shelf, state.closed[1])
        assert.is_not_nil(home)
    end)

    it("paginates SettingsDialog cards automatically when screen height is constrained", function()
        -- Tall screen: all cards fit on 1 page without pager
        local tall_deps, __, tall_find = createMockDeps()
        tall_deps.Device.screen.getHeight = function()
            return 2200
        end
        UIKit._setDepsForTest(tall_deps)
        local tall_view = SettingsDialog.show(function() end)
        assert.equals(1, tall_view.total_pages)
        assert.is_nil(tall_find("下一頁"))

        -- Constrained color screen: paginates cleanly and page 2 reveals bottom cards
        local short_deps, __, short_find, short_clear = createMockDeps {
            real_text_height = true,
        }
        short_deps.Device.screen.getHeight = function()
            return 620
        end
        short_deps.Device.screen.isColorEnabled = function()
            return true
        end
        UIKit._setDepsForTest(short_deps)
        local function collectTexts(widget, out)
            out = out or {}
            if type(widget) ~= "table" then
                return out
            end
            if type(widget.text) == "string" then
                table.insert(out, widget.text)
            end
            for i = 1, #widget do
                collectTexts(widget[i], out)
            end
            if type(widget.frame) == "table" then
                collectTexts(widget.frame, out)
            end
            return out
        end

        short_clear()
        local short_view = SettingsDialog.show(function() end)
        assert.is_true(short_view.total_pages > 1)
        assert.is_not_nil(short_find("下一頁"))

        short_clear()
        short_view.page = short_view.total_pages
        short_view:refresh()
        local last_page_text = table.concat(collectTexts(short_view[1]), "\n")
        assert.matches("最近搜尋紀錄", last_page_text)
    end)

    it("offers generic MediaWiki collection choices before downloading and falls back for normal pages", function()
        local deps, state = createMockDeps()
        deps.NetworkMgr = {
            runWhenOnline = function(__, fn)
                fn()
            end,
        }
        deps.Trapper = {
            wrap = function(__, fn)
                fn()
            end,
            dismissableRunInSubprocess = function(__, work_fn)
                return true, work_fn()
            end,
        }
        UIKit._setDepsForTest(deps)

        local source = {
            fetchPageStructure = function()
                return {
                    kind = "collection",
                    entries = {
                        { id = "p1", page_title = "詩選/甲", display_title = "甲", is_chapter = true },
                        { id = "p2", page_title = "詩選/乙", display_title = "乙", is_chapter = true },
                    },
                }
            end,
        }
        local book = {
            id = "collection",
            source = "wikisource",
            wiki_site = "wikisource",
            page_title = "詩選",
            display_title = "詩選",
        }
        local shown_result
        local original_show_results = BrowserView.showSearchResults
        BrowserView.showSearchResults = function(title, result)
            shown_result = { title = title, result = result }
        end

        BrowserView.openBookWithMediaWikiChoices(deps, book, source, function() end, function() end, false)
        assert.equals(2, #state.shown)
        local choice = state.shown[#state.shown]
        assert.equals("此頁是分篇目錄", choice.title)
        assert.equals("逐篇瀏覽（2）", choice.buttons[1][1].text)
        assert.equals("仍查看整頁", choice.buttons[2][1].text)
        choice.buttons[1][1].callback()
        assert.equals("詩選 · 逐篇瀏覽", shown_result.title)
        assert.equals(2, #shown_result.result.books)

        BrowserView.showSearchResults = original_show_results
        source.fetchPageStructure = function()
            return { kind = "book", entries = {} }
        end
        local fallback_book
        local original_show_book = BookDialog.show
        BookDialog.show = function(value)
            fallback_book = value
        end
        BrowserView.openBookWithMediaWikiChoices(deps, book, source, function() end, function() end, false)
        assert.equals(book, fallback_book)
        BookDialog.show = original_show_book
    end)

    it("serves repeated searches from the result cache and never caches results with source errors", function()
        local deps = createMockDeps()
        local online_calls = 0
        deps.NetworkMgr = {
            runWhenOnline = function(__, fn)
                online_calls = online_calls + 1
                fn()
            end,
        }
        deps.Trapper = {
            wrap = function(__, fn)
                fn()
            end,
            dismissableRunInSubprocess = function(__, work_fn)
                return true, work_fn()
            end,
        }
        UIKit._setDepsForTest(deps)

        local SearchDialog = require("kaijuan.ui.searchdialog")
        local MultiSearch = require("kaijuan.api.multisearch")
        local searches = 0
        local shown = {}
        local source_errors = {}
        MultiSearch.search = function(query)
            searches = searches + 1
            return { books = { { id = query, title = query } }, folders = {}, errors = source_errors, next_pages = {} }
        end
        BrowserView.showSearchResults = function(title, result)
            table.insert(shown, { title = title, result = result })
        end

        SearchDialog.executeSearch("紅樓夢", nil, nil, {})
        SearchDialog.executeSearch("紅樓夢", nil, nil, {})
        assert.equals(1, searches)
        assert.equals(1, online_calls)
        assert.equals(2, #shown)
        assert.equals("搜尋：紅樓夢", shown[2].title)
        assert.equals(shown[1].result, shown[2].result)

        -- 關鍵字或任何影響結果的設定不同，就不能共用快取
        SearchDialog.executeSearch("三國演義", nil, nil, {})
        assert.equals(2, searches)
        Settings:setExpandZhSearch(false)
        SearchDialog.executeSearch("紅樓夢", nil, nil, {})
        assert.equals(3, searches)
        Settings:setExpandZhSearch(true)
        Settings:setScript("zh-hans")
        SearchDialog.executeSearch("紅樓夢", nil, nil, {})
        assert.equals(4, searches)
        Settings:setScript("zh-hant")

        -- 有書源失敗的結果不快取
        source_errors = { { source_id = "archive", name = "Internet Archive", error = "timeout" } }
        SearchDialog.executeSearch("水滸傳", nil, nil, {})
        SearchDialog.executeSearch("水滸傳", nil, nil, {})
        assert.equals(6, searches)

        SearchDialog.executeSearch("紅樓夢", nil, nil, {})
        assert.equals(6, searches)
        SearchDialog.clearCache()
        SearchDialog.executeSearch("紅樓夢", nil, nil, {})
        assert.equals(7, searches)
    end)
end)
