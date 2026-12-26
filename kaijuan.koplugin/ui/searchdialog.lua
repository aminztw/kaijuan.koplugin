-- 搜尋對話框
local UIManager = require("ui/uimanager")
local InputDialog = require("ui/widget/inputdialog")
local InfoMessage = require("ui/widget/infomessage")
local StringUtil = require("util.stringutil")
local MultiSearch = require("api.multisearch")
local Settings = require("settings.settings")
local BrowserView = require("ui/browserview")

local SearchDialog = {}

function SearchDialog.show(on_open_book, on_browse_folder)
    local dialog
    dialog = InputDialog:new {
        title = "搜尋合法中文書（開卷）",
        input_hint = "輸入書名或作者（自動繁簡雙向查詢）",
        buttons = {
            {
                {
                    text = "取消",
                    callback = function()
                        UIManager:close(dialog)
                    end,
                },
                {
                    text = "搜尋",
                    is_enter_default = true,
                    callback = function()
                        local query = StringUtil.trim(dialog:getInputText() or "")
                        if query == "" then
                            UIManager:show(InfoMessage:new { text = "請輸入書名或作者關鍵字。" })
                            return
                        end
                        if #Settings:getEnabledSources() == 0 then
                            UIManager:show(InfoMessage:new { text = "請先在設定中啟用至少一個書源。" })
                            return
                        end
                        UIManager:close(dialog)
                        local waiting = InfoMessage:new { text = "正在搜尋：" .. query }
                        UIManager:show(waiting)
                        local result = MultiSearch.search(query)
                        UIManager:close(waiting)
                        BrowserView.showSearchResults(
                            "搜尋結果：" .. query,
                            result,
                            on_open_book,
                            on_browse_folder
                        )
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

return SearchDialog
