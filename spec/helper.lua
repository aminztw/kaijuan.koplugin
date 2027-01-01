-- KOReader 模組 stub 與純 Lua JSON 解碼器（含 \uXXXX UTF-8 轉義與代理對）
dofile("kaijuan_loader.lua").install(".")
local helper = {}

local TMP_ROOT = "spec/.tmp"
helper.TMP_ROOT = TMP_ROOT

local function codepointToUtf8(cp)
    if cp < 0x80 then
        return string.char(cp)
    elseif cp < 0x800 then
        return string.char(0xC0 + math.floor(cp / 0x40), 0x80 + (cp % 0x40))
    elseif cp < 0x10000 then
        return string.char(
            0xE0 + math.floor(cp / 0x1000),
            0x80 + (math.floor(cp / 0x40) % 0x40),
            0x80 + (cp % 0x40)
        )
    end
    return string.char(
        0xF0 + math.floor(cp / 0x40000),
        0x80 + (math.floor(cp / 0x1000) % 0x40),
        0x80 + (math.floor(cp / 0x40) % 0x40),
        0x80 + (cp % 0x40)
    )
end

-- 完整輕量純 Lua JSON 解碼器
local function jsonDecode(str)
    if type(str) ~= "string" then
        error("expected string")
    end
    local pos = 1
    local len = #str

    local function skipWs()
        while pos <= len do
            local b = str:byte(pos)
            if b == 32 or b == 9 or b == 10 or b == 13 then
                pos = pos + 1
            else
                break
            end
        end
    end

    local parseValue

    local function parseString()
        pos = pos + 1 -- skip opening "
        local out = {}
        while pos <= len do
            local c = str:sub(pos, pos)
            if c == '"' then
                pos = pos + 1
                return table.concat(out)
            elseif c == "\\" then
                pos = pos + 1
                local esc = str:sub(pos, pos)
                if esc == '"' or esc == "\\" or esc == "/" then
                    table.insert(out, esc)
                elseif esc == "b" then
                    table.insert(out, "\b")
                elseif esc == "f" then
                    table.insert(out, "\f")
                elseif esc == "n" then
                    table.insert(out, "\n")
                elseif esc == "r" then
                    table.insert(out, "\r")
                elseif esc == "t" then
                    table.insert(out, "\t")
                elseif esc == "u" then
                    local hex = str:sub(pos + 1, pos + 4)
                    local cp = tonumber(hex, 16)
                    if not cp then
                        error("invalid unicode escape at " .. pos)
                    end
                    pos = pos + 4
                    -- 處理 UTF-16 代理對（surrogate pair）
                    if cp >= 0xD800 and cp <= 0xDBFF and str:sub(pos + 1, pos + 2) == "\\u" then
                        local low_hex = str:sub(pos + 3, pos + 6)
                        local low = tonumber(low_hex, 16)
                        if low and low >= 0xDC00 and low <= 0xDFFF then
                            cp = 0x10000 + (cp - 0xD800) * 0x400 + (low - 0xDC00)
                            pos = pos + 6
                        end
                    end
                    table.insert(out, codepointToUtf8(cp))
                else
                    error("invalid escape: \\" .. esc)
                end
            else
                table.insert(out, c)
            end
            pos = pos + 1
        end
        error("unterminated string")
    end

    local function parseNumber()
        local start = pos
        local match_end = select(2, str:find("^-?%d+%.?%d*[eE]?[+-]?%d*", pos))
        if not match_end then
            error("invalid number at " .. pos)
        end
        pos = match_end + 1
        local num = tonumber(str:sub(start, match_end))
        if not num then
            error("invalid number literal")
        end
        return num
    end

    local function parseArray()
        pos = pos + 1
        local arr = {}
        skipWs()
        if str:sub(pos, pos) == "]" then
            pos = pos + 1
            return arr
        end
        while true do
            skipWs()
            table.insert(arr, parseValue())
            skipWs()
            local c = str:sub(pos, pos)
            if c == "]" then
                pos = pos + 1
                return arr
            elseif c == "," then
                pos = pos + 1
            else
                error("expected , or ] at " .. pos)
            end
        end
    end

    local function parseObject()
        pos = pos + 1
        local obj = {}
        skipWs()
        if str:sub(pos, pos) == "}" then
            pos = pos + 1
            return obj
        end
        while true do
            skipWs()
            if str:sub(pos, pos) ~= '"' then
                error("expected string key at " .. pos)
            end
            local key = parseString()
            skipWs()
            if str:sub(pos, pos) ~= ":" then
                error("expected : at " .. pos)
            end
            pos = pos + 1
            skipWs()
            obj[key] = parseValue()
            skipWs()
            local c = str:sub(pos, pos)
            if c == "}" then
                pos = pos + 1
                return obj
            elseif c == "," then
                pos = pos + 1
            else
                error("expected , or } at " .. pos)
            end
        end
    end

    parseValue = function()
        skipWs()
        local c = str:sub(pos, pos)
        if c == '"' then
            return parseString()
        elseif c == "{" then
            return parseObject()
        elseif c == "[" then
            return parseArray()
        elseif str:sub(pos, pos + 3) == "true" then
            pos = pos + 4
            return true
        elseif str:sub(pos, pos + 4) == "false" then
            pos = pos + 5
            return false
        elseif str:sub(pos, pos + 3) == "null" then
            pos = pos + 4
            return nil
        else
            return parseNumber()
        end
    end

    local res = parseValue()
    skipWs()
    if pos <= len then
        error("trailing content at " .. pos)
    end
    return res
end

local JSON_ESCAPES = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

-- 輕量純 Lua JSON 編碼器（僅涵蓋測試所需：序列、物件、字串、數字、布林）
local function jsonEncode(value)
    local kind = type(value)
    if kind == "string" then
        local escaped = value:gsub('[%c"\\]', function(c)
            return JSON_ESCAPES[c] or string.format("\\u%04x", c:byte())
        end)
        return '"' .. escaped .. '"'
    elseif kind == "number" then
        return string.format("%.14g", value)
    elseif kind == "boolean" then
        return tostring(value)
    elseif kind == "table" then
        local count = 0
        for _ in pairs(value) do
            count = count + 1
        end
        local parts = {}
        if count > 0 and count == #value then
            for i = 1, count do
                parts[i] = jsonEncode(value[i])
            end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        local keys = {}
        for k in pairs(value) do
            keys[#keys + 1] = tostring(k)
        end
        table.sort(keys)
        for i, k in ipairs(keys) do
            parts[i] = jsonEncode(k) .. ":" .. jsonEncode(value[k])
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return "null"
end

local settings_store = {}

local function installStubs()
    settings_store = {}
    package.preload["json"] = function()
        return {
            decode = jsonDecode,
            encode = jsonEncode,
        }
    end
    package.preload["gettext"] = function()
        return function(s)
            return s
        end
    end
    package.preload["logger"] = function()
        return {
            info = function() end,
            warn = function() end,
            err = function() end,
            dbg = function() end,
        }
    end
    package.preload["datastorage"] = function()
        return {
            getSettingsDir = function()
                return TMP_ROOT
            end,
            getDataDir = function()
                return TMP_ROOT
            end,
        }
    end
    package.preload["luasettings"] = function()
        return {
            open = function(__, path)
                settings_store[path] = settings_store[path] or {}
                local data = settings_store[path]
                return {
                    readSetting = function(__, key)
                        return data[key]
                    end,
                    saveSetting = function(__, key, val)
                        data[key] = val
                    end,
                    flush = function() end,
                }
            end,
        }
    end
    _G.G_reader_settings = {
        readSetting = function(__, key)
            if key == "home_dir" then
                return TMP_ROOT
            end
            return nil
        end,
    }
end

local baseline = { helper = true }
for k in pairs(package.loaded) do
    baseline[k] = true
end

function helper.reset()
    os.execute("rm -rf " .. TMP_ROOT .. " && mkdir -p " .. TMP_ROOT)
    for k in pairs(package.loaded) do
        if not baseline[k] then
            package.loaded[k] = nil
        end
    end
    installStubs()
end

function helper.cleanup()
    os.execute("rm -rf " .. TMP_ROOT)
end

function helper.writeFile(path, content)
    local f = assert(io.open(path, "wb"))
    f:write(content)
    f:close()
    return path
end

return helper
