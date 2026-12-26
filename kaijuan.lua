-- 開卷（KaiJuan）KOReader 外掛主控模組
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Dispatcher = require("dispatcher")
local ReaderUI = require("apps/reader/readerui")
local Libraries = require("kaijuan.api.libraries")
local MainMenu = require("kaijuan.ui.mainmenu")
local SearchDialog = require("kaijuan.ui.searchdialog")
local _ = require("gettext")

local KaiJuan = WidgetContainer:new {
    name = "kaijuan",
    is_doc_only = false,
}

function KaiJuan:init()
    Libraries.register()
    self.ui.menu:registerToMainMenu(self)
end

function KaiJuan:openBook(path)
    ReaderUI:showReader(path)
end

function KaiJuan:onDispatcherRegisterActions()
    Dispatcher:registerAction("kaijuan_open_action", {
        category = "none",
        event = "KaiJuanOpen",
        title = _("中文書城：開啟書城"),
        general = true,
    })
    Dispatcher:registerAction("kaijuan_search_action", {
        category = "none",
        event = "KaiJuanSearch",
        title = _("中文書城：搜尋合法中文書"),
        general = true,
    })
end

function KaiJuan:onKaiJuanOpen()
    MainMenu.openHome(function(path)
        self:openBook(path)
    end)
    return true
end

function KaiJuan:onKaiJuanSearch()
    SearchDialog.show(function(path)
        self:openBook(path)
    end)
    return true
end

function KaiJuan:addToMainMenu(menu_items)
    menu_items.kaijuan = {
        text = _("中文書城"),
        sorting_hint = "search",
        callback = function()
            MainMenu.openHome(function(path)
                self:openBook(path)
            end)
        end,
    }
end

return KaiJuan
