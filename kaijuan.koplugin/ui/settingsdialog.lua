-- 開卷設定頁面：繁簡偏好、繁簡雙向搜尋、檔案格式順序、啟用書源、下載資料夾
local UIManager = require("ui/uimanager")
local Menu = require("ui/widget/menu")
local InputDialog = require("ui/widget/inputdialog")
local InfoMessage = require("ui/widget/infomessage")
local Settings = require("settings.settings")
local Sources = require("api.sources")

local SettingsDialog = {}

local SCRIPT_LABELS = {
    ["zh-hant"] = "繁體中文",
    ["zh-hans"] = "簡體中文",
    any = "不限",
}

local ALL_FORMATS = { "epub", "mobi", "pdf", "txt", "azw", "cbz", "cbr" }

local function contains(list, val)
    for __, item in ipairs(list or {}) do
        if item == val then
            return true
        end
    end
    return false
end

local function toggleInList(list, val)
    local out = {}
    local found = false
    for __, item in ipairs(list or {}) do
        if item == val then
            found = true
        else
            table.insert(out, item)
        end
    end
    if not found then
        table.insert(out, val)
    end
    return out
end

local function chooseScript(on_change)
    local menu
    local items = {}
    local current = Settings:getScript()
    for __, key in ipairs({ "zh-hant", "zh-hans", "any" }) do
        local label = SCRIPT_LABELS[key]
        table.insert(items, {
            text = (key == current and "✓ " or "　 ") .. label,
            callback = function()
                Settings:setScript(key)
                UIManager:close(menu)
                on_change()
            end,
        })
    end
    menu = Menu:new {
        title = "偏好字體（繁／簡）",
        item_table = items,
    }
    UIManager:show(menu)
end

local function chooseFileTypes(on_change)
    local menu
    local function build()
        local chosen = Settings:getPreferredFileTypes()
        local items = {}
        for __, ft in ipairs(ALL_FORMATS) do
            table.insert(items, {
                text = (contains(chosen, ft) and "✓ " or "　 ") .. ft:upper(),
                keep_menu_open = true,
                callback = function()
                    local next_list = toggleInList(Settings:getPreferredFileTypes(), ft)
                    if #next_list == 0 then
                        UIManager:show(InfoMessage:new { text = "至少需保留一種電子書格式。" })
                        return
                    end
                    Settings:setPreferredFileTypes(next_list)
                    menu:switchItemTable(nil, build())
                    on_change()
                end,
            })
        end
        return items
    end
    menu = Menu:new {
        title = "偏好檔案格式",
        item_table = build(),
    }
    UIManager:show(menu)
end

local function chooseSources(on_change)
    local menu
    local function build()
        local enabled = Settings:getEnabledSources()
        local items = {}
        for __, sid in ipairs(Sources.allIds()) do
            local src = Sources.get(sid)
            if src then
                table.insert(items, {
                    text = (contains(enabled, sid) and "✓ " or "　 ") .. src.NAME,
                    keep_menu_open = true,
                    callback = function()
                        local next_list = toggleInList(Settings:getEnabledSources(), sid)
                        Settings:setEnabledSources(next_list)
                        menu:switchItemTable(nil, build())
                        on_change()
                    end,
                })
            end
        end
        return items
    end
    menu = Menu:new {
        title = "搜尋書源",
        item_table = build(),
    }
    UIManager:show(menu)
end

local function editDownloadDir(on_change)
    local dialog
    dialog = InputDialog:new {
        title = "下載資料夾路徑",
        input = Settings:getDownloadDir(),
        buttons = {
            {
                {
                    text = "取消",
                    callback = function()
                        UIManager:close(dialog)
                    end,
                },
                {
                    text = "儲存",
                    is_enter_default = true,
                    callback = function()
                        local dir = dialog:getInputText()
                        local ok, err = Settings:setDownloadDir(dir)
                        if not ok then
                            UIManager:show(InfoMessage:new { text = err })
                            return
                        end
                        UIManager:close(dialog)
                        on_change()
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function SettingsDialog.show()
    local menu
    local function buildItems()
        local script = Settings:getScript()
        local expand = Settings:getExpandZhSearch()
        local formats = Settings:getPreferredFileTypes()
        local enabled = Settings:getEnabledSources()
        local names = {}
        for __, sid in ipairs(enabled) do
            local src = Sources.get(sid)
            if src then
                table.insert(names, src.NAME)
            end
        end
        return {
            {
                text = "偏好字體：" .. (SCRIPT_LABELS[script] or script),
                keep_menu_open = true,
                callback = function()
                    chooseScript(function()
                        menu:switchItemTable(nil, buildItems())
                    end)
                end,
            },
            {
                text = "繁簡雙向搜尋：" .. (expand and "開啟" or "關閉"),
                keep_menu_open = true,
                callback = function()
                    Settings:setExpandZhSearch(not Settings:getExpandZhSearch())
                    menu:switchItemTable(nil, buildItems())
                end,
            },
            {
                text = "檔案格式：" .. table.concat(formats, ", "):upper(),
                keep_menu_open = true,
                callback = function()
                    chooseFileTypes(function()
                        menu:switchItemTable(nil, buildItems())
                    end)
                end,
            },
            {
                text = "啟用書源：" .. (#names > 0 and table.concat(names, "、") or "無"),
                keep_menu_open = true,
                callback = function()
                    chooseSources(function()
                        menu:switchItemTable(nil, buildItems())
                    end)
                end,
            },
            {
                text = "下載資料夾：" .. Settings:getDownloadDir(),
                keep_menu_open = true,
                callback = function()
                    editDownloadDir(function()
                        menu:switchItemTable(nil, buildItems())
                    end)
                end,
            },
        }
    end
    menu = Menu:new {
        title = "開卷設定",
        item_table = buildItems(),
    }
    UIManager:show(menu)
end

return SettingsDialog
