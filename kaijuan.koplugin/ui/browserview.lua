-- 統一瀏覽視圖：同時支援 OPDS 多層資料夾瀏覽（含返回堆疊）與搜尋結果列表、載入更多
local UIManager = require("ui/uimanager")
local Menu = require("ui/widget/menu")
local InfoMessage = require("ui/widget/infomessage")
local StringUtil = require("util.stringutil")
local Sources = require("api.sources")
local BookDialog = require("ui.bookdialog")

local BrowserView = {}

local function formatBookLine(book)
    local source = Sources.get(book.source)
    local source_name = source and source.NAME or book.source
    local meta = StringUtil.joinDetails(
        book.authors,
        source_name,
        book.file_type and book.file_type:upper() or nil,
        book.file_size
    )
    return book.display_title .. "  [" .. meta .. "]"
end

-- 顯示多書源搜尋結果
function BrowserView.showSearchResults(title, result, on_open_book, on_browse_folder, on_load_more)
    local items = {}

    if result.errors and #result.errors > 0 then
        for __, e in ipairs(result.errors) do
            table.insert(items, {
                text = string.format("⚠ %s：%s", e.name, e.error),
                callback = function()
                    UIManager:show(InfoMessage:new { text = e.error })
                end,
            })
        end
    end

    for __, folder in ipairs(result.folders or {}) do
        table.insert(items, {
            text = "[目錄] " .. folder.title,
            callback = function()
                if on_browse_folder then
                    on_browse_folder(folder)
                end
            end,
        })
    end

    for __, book in ipairs(result.books or {}) do
        table.insert(items, {
            text = formatBookLine(book),
            callback = function()
                BookDialog.show(book, on_open_book)
            end,
        })
    end

    if #items == 0 then
        table.insert(items, {
            text = "找不到符合的書籍",
            callback = function() end,
        })
    end

    if result.next_pages and next(result.next_pages) ~= nil and on_load_more then
        table.insert(items, {
            text = "載入更多…",
            callback = function()
                on_load_more(result.next_pages)
            end,
        })
    end

    local menu = Menu:new {
        title = title,
        item_table = items,
    }
    UIManager:show(menu)
    return menu
end

-- 瀏覽單一支援 browse() 的書源（OPDS 多層資料夾堆疊）
function BrowserView.browseSource(source, initial_url, on_open_book)
    local stack = {}
    local menu = nil

    local function loadPage(url, push_current, current_state)
        local data, err = source:browse(url)
        if not data then
            UIManager:show(InfoMessage:new {
                text = "載入目錄失敗：" .. tostring(err),
            })
            return
        end
        if push_current and current_state then
            table.insert(stack, current_state)
        end

        local state = { url = url, title = data.title, data = data }
        local items = {}

        if #stack > 0 then
            table.insert(items, {
                text = "↩ 返回上一層",
                keep_menu_open = true,
                callback = function()
                    local prev = table.remove(stack)
                    if prev then
                        loadPage(prev.url, false, nil)
                    end
                end,
            })
        end

        for __, folder in ipairs(data.folders or {}) do
            table.insert(items, {
                text = "[目錄] " .. folder.title,
                keep_menu_open = true,
                callback = function()
                    loadPage(folder.url, true, state)
                end,
            })
        end

        for __, book in ipairs(data.books or {}) do
            table.insert(items, {
                text = formatBookLine(book),
                keep_menu_open = true,
                callback = function()
                    BookDialog.show(book, on_open_book)
                end,
            })
        end

        if #items == 0 then
            table.insert(items, {
                text = "此目錄目前沒有內容",
                callback = function() end,
            })
        end

        if data.next_url then
            table.insert(items, {
                text = "載入更多…",
                keep_menu_open = true,
                callback = function()
                    loadPage(data.next_url, true, state)
                end,
            })
        end

        local title = data.title or source.NAME
        if not menu then
            menu = Menu:new {
                title = title,
                item_table = items,
            }
            UIManager:show(menu)
        else
            menu:switchItemTable(title, items)
        end
    end

    loadPage(initial_url, false, nil)
end

return BrowserView
