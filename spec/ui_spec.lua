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
        assert.is_not_nil(findButton("前往逛逛"))
        assert.is_nil(findButton("去新增"))
        assert.equals(1, view.total_pages)

        clearButtons()
        view:switchTab("libraries")
        assert.equals("libraries", view.tab)
        assert.is_not_nil(findButton("＋ 新增第一個私人書庫"))
    end)

    it("fits all 4 built-in sources on 1 browse page on 6-inch 300dpi Kindle without tip card", function()
        local deps, __, findButton = createMockDeps { scale = 1.8, real_text_height = true }
        UIKit._setDepsForTest(deps)
        Settings:setWelcomeSeen(true)

        local view = HomeView.show(function() end, { initial_tab = "browse" })
        assert.is_nil(findButton("去新增"))
        assert.equals(4, view.per_page)
        assert.equals(1, view.total_pages)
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
        assert.is_true(back_btn.preselect)
    end)

    it("renders SettingsDialog and toggles bidirectional Chinese search", function()
        local deps, __, findButton = createMockDeps()
        UIKit._setDepsForTest(deps)

        local changed_called = false
        SettingsDialog.show(function()
            changed_called = true
        end)
        assert.is_true(Settings:getExpandZhSearch())
        local toggle_btn = findButton("已開啟")
        assert.is_not_nil(toggle_btn)
        toggle_btn.callback()
        assert.is_false(Settings:getExpandZhSearch())
        assert.is_true(changed_called)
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
        assert.is_true(read_now_btn.preselect)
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
        local recent_btn = findButton("最近下載（2 本）· 點此快速閱讀")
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
end)
