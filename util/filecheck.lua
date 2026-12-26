-- 驗證下載檔案是否為預期的電子書格式，阻擋 HTML/JSON 錯誤頁與下載截斷的壞檔
local FileCheck = {}

local HEAD_SIZE = 1024
local TAIL_SIZE = 22 + 65535
local ZIP = "PK\3\4"

local STARTS = {
    epub = { ZIP },
    cbz = { ZIP },
    docx = { ZIP },
    odt = { ZIP },
    htmlz = { ZIP },
    fb2 = { "<?xml", "<FictionBook", ZIP },
    djvu = { "AT&TFORM" },
    cbr = { "Rar!", ZIP, "7z\188\175\39\28" },
    rtf = { "{\\rtf" },
    chm = { "ITSF" },
    jpg = { "\255\216\255" },
    tif = { "II*\0", "MM\0*" },
}

local PALM_TYPES = { mobi = true, azw = true, azw3 = true, prc = true }
local WEB_PAGE_STARTS = { "<!doctype html", "<html", "<head", "<body", "<script", "<meta", "<title" }

function FileCheck.head(path)
    local f = io.open(path, "rb")
    if not f then
        return nil
    end
    local head = f:read(HEAD_SIZE)
    f:close()
    return head or ""
end

local function textStart(head)
    return (head:gsub("^\239\187\191", ""):gsub("^%s+", ""))
end

local function startsWith(s, prefix)
    return s:sub(1, #prefix) == prefix
end

function FileCheck.isWebPage(head)
    if type(head) ~= "string" then
        return false
    end
    local start = textStart(head)
    local lower = start:lower()
    for __, prefix in ipairs(WEB_PAGE_STARTS) do
        if startsWith(lower, prefix) then
            return true
        end
    end
    if startsWith(lower, "<?xml") and (lower:find("<!doctype html", 1, true) or lower:find("<html", 1, true)) then
        return true
    end
    return start:find('^{%s*["}]') ~= nil or start:find('^%[%s*[{"%]]') ~= nil
end

function FileCheck.isFileType(head, file_type)
    if type(head) ~= "string" or type(file_type) ~= "string" then
        return nil
    end
    file_type = file_type:lower()
    if file_type == "pdf" then
        return head:find("%PDF-", 1, true) ~= nil
    end
    if PALM_TYPES[file_type] then
        local palm_type = head:sub(61, 68)
        return palm_type == "BOOKMOBI" or palm_type == "TEXtREAd"
    end
    local starts = STARTS[file_type]
    if not starts then
        return nil
    end
    local start = textStart(head)
    for __, file_start in ipairs(starts) do
        if startsWith(head, file_start) or startsWith(start, file_start) then
            return true
        end
    end
    return false
end

function FileCheck.isImage(head)
    if type(head) ~= "string" then
        return false
    end
    return startsWith(head, "\255\216\255")
        or startsWith(head, "\137PNG\r\n\26\n")
        or startsWith(head, "GIF8")
        or (startsWith(head, "RIFF") and head:sub(9, 12) == "WEBP")
end

function FileCheck.pageTitle(head)
    if type(head) ~= "string" then
        return nil
    end
    local title = head:match("<[Tt][Ii][Tt][Ll][Ee][^>]*>([^<]*)")
    title = title and title:gsub("%s+", " "):match("^ ?(.-) ?$")
    return (title and title ~= "") and title or nil
end

function FileCheck.problem(path, file_type)
    local head = FileCheck.head(path)
    if not head then
        return nil
    end
    local function shown()
        return FileCheck.pageTitle(head) or head:sub(1, 80):gsub("[^%w%p ]", "?")
    end
    if file_type ~= "htm" and file_type ~= "html" and FileCheck.isWebPage(head) then
        return "web page", shown()
    end
    if FileCheck.isFileType(head, file_type) == false then
        return "file type", shown()
    end
    return nil
end

function FileCheck.isCutOff(path)
    local f = io.open(path, "rb")
    if not f then
        return false
    end
    local head = f:read(HEAD_SIZE) or ""
    local size = f:seek("end") or 0
    f:seek("set", math.max(0, size - TAIL_SIZE))
    local tail = f:read("*a") or ""
    f:close()
    if startsWith(head, ZIP) then
        return not tail:find("PK\5\6", 1, true)
    elseif FileCheck.isFileType(head, "pdf") then
        return not (tail:find("%%EOF", 1, true) or tail:find("startxref", 1, true))
    end
    return false
end

return FileCheck
