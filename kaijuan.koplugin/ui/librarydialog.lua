-- 自訂 OPDS 書庫管理 UI（新增、瀏覽、刪除）
local UIManager = require("ui/uimanager")
local Menu = require("ui/widget/menu")
local MultiInputDialog = require("ui/widget/multiinputdialog")
local ConfirmBox = require("ui/widget/confirmbox")
local InfoMessage = require("ui/widget/infomessage")
local Settings = require("settings.settings")
local Libraries = require("api.libraries")
local OpdsSource = require("api.opds")
local Sources = require("api.sources")

local LibraryDialog = {}

function LibraryDialog.showAdd(on_done)
    local dialog
    dialog = MultiInputDialog:new {
        title = "新增 OPDS 書庫",
        fields = {
            {
                hint = "OPDS 網址（例如 http://192.168.1.10:8080/opds）",
                input_type = "string",
            },
            {
                hint = "自訂名稱（可留空，自動讀取）",
                input_type = "string",
            },
            {
                hint = "帳號（選填）",
                input_type = "string",
            },
            {
                hint = "密碼（選填）",
                input_type = "string",
                text_type = "password",
            },
        },
        buttons = {
            {
                {
                    text = "取消",
                    callback = function()
                        UIManager:close(dialog)
                    end,
                },
                {
                    text = "探測並加入",
                    is_enter_default = true,
                    callback = function()
                        local fields = dialog:getFields()
                        local url = fields[1] or ""
                        local custom_name = fields[2] or ""
                        local username = fields[3] or ""
                        local password = fields[4] or ""
                        local login = username ~= "" and { username = username, password = password } or nil

                        local found, err = OpdsSource.discover(url, login)
                        if not found then
                            UIManager:show(InfoMessage:new {
                                text = "無法加入書庫：" .. tostring(err),
                            })
                            return
                        end
                        local added, add_err = Libraries.add(found, login, custom_name)
                        if not added then
                            UIManager:show(InfoMessage:new {
                                text = "儲存失敗：" .. tostring(add_err),
                            })
                            return
                        end
                        UIManager:close(dialog)
                        UIManager:show(InfoMessage:new {
                            text = string.format("已新增書庫：%s（%s）", added.name, added.kind),
                            timeout = 3,
                        })
                        if on_done then
                            on_done()
                        end
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function LibraryDialog.show(on_browse)
    local menu
    local function buildItems()
        local items = {
            {
                text = "＋ 新增 OPDS 書庫…",
                keep_menu_open = true,
                callback = function()
                    LibraryDialog.showAdd(function()
                        menu:switchItemTable(nil, buildItems())
                    end)
                end,
            },
        }
        for __, lib in ipairs(Settings:getLibraries()) do
            table.insert(items, {
                text = string.format("%s（%s）", lib.name, lib.url),
                keep_menu_open = true,
                callback = function()
                    UIManager:show(ConfirmBox:new {
                        text = string.format("書庫：%s\n網址：%s", lib.name, lib.url),
                        ok_text = "瀏覽書庫",
                        cancel_text = "移除書庫",
                        ok_callback = function()
                            local src = Sources.get(Libraries.sourceId(lib))
                            if src and on_browse then
                                UIManager:close(menu)
                                on_browse(src, lib.url)
                            end
                        end,
                        cancel_callback = function()
                            Libraries.remove(lib.id)
                            menu:switchItemTable(nil, buildItems())
                        end,
                    })
                end,
            })
        end
        return items
    end
    menu = Menu:new {
        title = "管理 OPDS 書庫",
        item_table = buildItems(),
    }
    UIManager:show(menu)
end

return LibraryDialog
