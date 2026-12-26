-- 維基文庫（Chinese Wikisource）：透過 MediaWiki API 搜尋，透過 WS-Export 匯出乾淨 EPUB 3 / TXT
local JSON = require("json")
local Source = require("api.source")
local Book = require("api.book")
local Http = require("util.http")
local StringUtil = require("util.stringutil")
local Settings = require("settings.settings")

local Wikisource = Source:extend {
    ID = "wikisource",
    NAME = "維基文庫",
    CAN_BROWSE = false,
}

local API_BASE = "https://zh.wikisource.org/w/api.php"
local WS_EXPORT_BASE = "https://ws-export.wmcloud.org/"
local RESULTS_PER_PAGE = 20
local EXPORT_TIMEOUT = 90

local function preferredFormat()
    for __, ft in ipairs(Settings:getPreferredFileTypes()) do
        if ft == "epub" or ft == "txt" then
            return ft
        end
    end
    return "epub"
end

function Wikisource.buildSearchUrl(query, page, script)
    page = page or 1
    local offset = (page - 1) * RESULTS_PER_PAGE
    local params = {
        "action=query",
        "list=search",
        "srsearch=" .. StringUtil.urlEncode(query),
        "srnamespace=0",
        "srlimit=" .. tostring(RESULTS_PER_PAGE),
        "format=json",
    }
    if offset > 0 then
        table.insert(params, "sroffset=" .. tostring(offset))
    end
    if script == "zh-hant" or script == "zh-hans" then
        table.insert(params, "variant=" .. script)
    end
    return API_BASE .. "?" .. table.concat(params, "&")
end

function Wikisource.buildExportUrl(page_title, file_type)
    local fmt = (file_type == "txt") and "txt" or "epub-3"
    return string.format(
        "%s?format=%s&lang=zh&page=%s",
        WS_EXPORT_BASE,
        fmt,
        StringUtil.urlEncode(page_title)
    )
end

local function extractAuthor(snippet)
    if not StringUtil.assertValidString(snippet) then
        return nil
    end
    local plain = StringUtil.stripTags(snippet)
    local after = plain:match("作者：%s*(.+)") or plain:match("作者:%s*(.+)")
    if not after then
        return nil
    end
    local author = after
    local ws_idx = author:find("%s")
    if ws_idx then
        author = author:sub(1, ws_idx - 1)
    end
    for __, sep in ipairs({ "　", "，", ",", "。", "；", ";", "（", "(" }) do
        local idx = author:find(sep, 1, true)
        if idx then
            author = author:sub(1, idx - 1)
        end
    end
    author = StringUtil.trim(author)
    return StringUtil.assertValidString(author) and author or nil
end

function Wikisource.parseSearchResults(body, file_type)
    local ok, data = pcall(JSON.decode, body)
    if not ok or type(data) ~= "table" or type(data.query) ~= "table" or type(data.query.search) ~= "table" then
        return nil, "無法解析維基文庫回應"
    end

    file_type = file_type or preferredFormat()
    local books = {}
    for __, item in ipairs(data.query.search) do
        if type(item) == "table" and StringUtil.assertValidString(item.title) then
            local title = item.title
            local is_disambig = title:find("消歧義", 1, true) or title:find("消歧义", 1, true)
            if not is_disambig then
                local pageid = tonumber(item.pageid) or title
                local author = extractAuthor(item.snippet)
                local size_bytes = tonumber(item.size)
                local id = "ws_" .. tostring(pageid)
                table.insert(
                    books,
                    Book.new(Wikisource.ID, {
                        id = id,
                        page_title = title,
                        title = title,
                        authors = author,
                        language = "中文",
                        file_type = file_type,
                        file_size = Book.formatSize(size_bytes),
                        description = item.snippet and StringUtil.stripTags(item.snippet) or nil,
                    }, id)
                )
            end
        end
    end

    local next_page = nil
    if type(data["continue"]) == "table" and tonumber(data["continue"].sroffset) then
        local sroffset = tonumber(data["continue"].sroffset)
        next_page = math.floor(sroffset / RESULTS_PER_PAGE) + 1
    end
    return books, nil, next_page
end

function Wikisource:search(query, page)
    page = page or 1
    query = StringUtil.trim(query)
    if query == "" then
        return {}, nil, nil
    end
    local url = Wikisource.buildSearchUrl(query, page, Settings:getScript())
    local body, err, status = Http.getBody(url)
    if not body or (status and status >= 400) then
        return nil, err or string.format("維基文庫回應錯誤（HTTP %s）", tostring(status))
    end
    return Wikisource.parseSearchResults(body, preferredFormat())
end

function Wikisource:resolveDownload(book)
    local page_title = book.page_title or book.display_title or book.title
    if not StringUtil.assertValidString(page_title) then
        return nil, "缺少維基文庫條目標題"
    end
    local file_type = (book.file_type == "txt") and "txt" or "epub"
    local url = Wikisource.buildExportUrl(page_title, file_type)
    return url, nil, {
        timeout = EXPORT_TIMEOUT,
        file_type = file_type,
    }
end

return Wikisource
