-- 開卷外掛偏好設定持久化模組
local LuaSettings = require("luasettings")
local DataStorage = require("datastorage")
local StringUtil = require("util.stringutil")

local Settings = {}

local DEFAULT_FILE_TYPES = { "epub", "mobi", "pdf", "txt" }
local DEFAULT_SOURCES = { "wikisource", "gutenberg", "archive" }

local instance = nil
local settings_path = nil

local function copyList(list)
    local out = {}
    if type(list) == "table" then
        for __, v in ipairs(list) do
            table.insert(out, v)
        end
    end
    return out
end

local function defaultDownloadDir()
    if G_reader_settings and G_reader_settings.readSetting then
        local home = G_reader_settings:readSetting("home_dir")
        if StringUtil.assertValidString(home) then
            return home
        end
    end
    if DataStorage and DataStorage.getDataDir then
        return DataStorage:getDataDir()
    end
    return "."
end

local function getStore()
    if not instance then
        settings_path = DataStorage:getSettingsDir() .. "/kaijuan_settings.lua"
        instance = LuaSettings:open(settings_path)
    end
    return instance
end

function Settings:reset()
    instance = nil
    settings_path = nil
end

function Settings:save()
    getStore():flush()
end

-- 繁簡顯示與 API 偏好："zh-hant" | "zh-hans" | "any"
function Settings:getScript()
    return getStore():readSetting("script") or "zh-hant"
end

function Settings:setScript(script)
    if script ~= "zh-hant" and script ~= "zh-hans" and script ~= "any" then
        script = "zh-hant"
    end
    getStore():saveSetting("script", script)
    self:save()
end

-- 是否啟用繁簡雙向關鍵字擴展搜尋
function Settings:getExpandZhSearch()
    local val = getStore():readSetting("expand_zh_search")
    if val == nil then
        return true
    end
    return val == true
end

function Settings:setExpandZhSearch(enabled)
    getStore():saveSetting("expand_zh_search", enabled == true)
    self:save()
end

-- 偏好的電子書格式順序
function Settings:getPreferredFileTypes()
    local saved = getStore():readSetting("file_types")
    if type(saved) == "table" and #saved > 0 then
        return copyList(saved)
    end
    return copyList(DEFAULT_FILE_TYPES)
end

function Settings:setPreferredFileTypes(file_types)
    if type(file_types) ~= "table" or #file_types == 0 then
        return false, "至少需保留一種電子書格式"
    end
    getStore():saveSetting("file_types", copyList(file_types))
    self:save()
    return true
end

-- 下載儲存資料夾
function Settings:getDownloadDir()
    local dir = getStore():readSetting("download_dir")
    if StringUtil.assertValidString(dir) then
        return dir
    end
    return defaultDownloadDir()
end

function Settings:setDownloadDir(dir)
    if not StringUtil.assertValidString(dir) then
        return false, "資料夾路徑無效"
    end
    getStore():saveSetting("download_dir", dir)
    self:save()
    return true
end

-- 啟用搜尋的書源 ID 列表
function Settings:getEnabledSources()
    local saved = getStore():readSetting("enabled_sources")
    if type(saved) == "table" then
        return copyList(saved)
    end
    return copyList(DEFAULT_SOURCES)
end

function Settings:setEnabledSources(sources)
    if type(sources) ~= "table" then
        return false, "書源列表無效"
    end
    getStore():saveSetting("enabled_sources", copyList(sources))
    self:save()
    return true
end

-- 自訂 OPDS 書庫列表：{ { id, name, url, kind, search_url, username, password }, ... }
function Settings:getLibraries()
    local saved = getStore():readSetting("libraries")
    if type(saved) ~= "table" then
        return {}
    end
    local copy = {}
    for __, lib in ipairs(saved) do
        if type(lib) == "table" and StringUtil.assertValidString(lib.id) and StringUtil.assertValidString(lib.url) then
            table.insert(copy, {
                id = lib.id,
                name = lib.name or lib.url,
                url = lib.url,
                kind = lib.kind or "opds",
                search_url = lib.search_url,
                username = lib.username or "",
                password = lib.password or "",
            })
        end
    end
    return copy
end

function Settings:setLibraries(libraries)
    if type(libraries) ~= "table" then
        return false, "書庫列表無效"
    end
    getStore():saveSetting("libraries", libraries)
    self:save()
    return true
end

return Settings
