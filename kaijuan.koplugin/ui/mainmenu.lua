-- 開卷主選單：搜尋、瀏覽書架、管理 OPDS 書庫、設定
local UIManager = require("ui/uimanager")
local Menu = require("ui/widget/menu")
local SearchDialog = require("ui/searchdialog")
local BrowserView = require("ui/browserview")
local LibraryDialog = require("ui/librarydialog")
local SettingsDialog = require("ui/settingsdialog")
local Sources = require("api.sources")

local MainMenu = {}

function MainMenu.showBrowseShelf(on_open_book)
    local items = {}
    for __, sid in ipairs(Sources.allIds()) do
        local src = Sources.get(sid)
        if src and src.CAN_BROWSE then
            table.insert(items, {
                text = src.NAME,
                callback = function()
                    BrowserView.browseSource(src, nil, on_open_book)
                end,
            })
        end
    end
    local menu = Menu:new {
        title = "瀏覽中文書架",
        item_table = items,
    }
    UIManager:show(menu)
end

function MainMenu.subMenuItems(on_open_book)
    return {
        {
            text = "搜尋中文書",
            callback = function()
                SearchDialog.show(on_open_book)
            end,
        },
        {
            text = "瀏覽中文書架",
            callback = function()
                MainMenu.showBrowseShelf(on_open_book)
            end,
        },
        {
            text = "管理 OPDS 書庫",
            callback = function()
                LibraryDialog.show(function(src, url)
                    BrowserView.browseSource(src, url, on_open_book)
                end)
            end,
        },
        {
            text = "設定",
            callback = function()
                SettingsDialog.show()
            end,
        },
    }
end

return MainMenu
