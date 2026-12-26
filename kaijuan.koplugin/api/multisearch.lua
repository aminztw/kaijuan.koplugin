-- 多書源整合搜尋：支援繁簡雙向關鍵字擴展、結果去重與單一來源失敗容錯
local Sources = require("api.sources")
local ZhUtil = require("util.zhutil")
local StringUtil = require("util.stringutil")
local Settings = require("settings.settings")

local MultiSearch = {}

-- 搜尋多個書源
-- 回傳：{ books = {...}, folders = {...}, errors = { { source_id, name, error }, ... }, queries = {...}, next_pages = {...} }
function MultiSearch.search(query, opts)
    opts = opts or {}
    local trimmed = StringUtil.trim(query or "")
    if trimmed == "" then
        return { books = {}, folders = {}, errors = {}, queries = {}, next_pages = {} }
    end

    local expand = opts.expand_zh
    if expand == nil then
        expand = Settings:getExpandZhSearch()
    end
    local queries = expand and ZhUtil.expandQuery(trimmed) or { trimmed }

    local source_ids = opts.sources or Settings:getEnabledSources()
    local books = {}
    local folders = {}
    local errors = {}
    local next_pages = {}
    local seen_books = {}
    local seen_folders = {}

    for __, source_id in ipairs(source_ids) do
        local source = Sources.get(source_id)
        if source then
            local source_had_error = nil
            local source_got_results = false
            for __, q in ipairs(queries) do
                local found_books, err, next_page, found_folders = source:search(q, opts.page or 1)
                if found_books then
                    source_got_results = true
                    for __, book in ipairs(found_books) do
                        local key = source_id .. ":" .. tostring(book.id or book.title)
                        if not seen_books[key] then
                            seen_books[key] = true
                            table.insert(books, book)
                        end
                    end
                    if type(found_folders) == "table" then
                        for __, folder in ipairs(found_folders) do
                            local fkey = source_id .. ":" .. tostring(folder.url or folder.id)
                            if not seen_folders[fkey] then
                                seen_folders[fkey] = true
                                table.insert(folders, folder)
                            end
                        end
                    end
                    if next_page and not next_pages[source_id] then
                        next_pages[source_id] = { query = q, page = next_page }
                    end
                elseif err and not source_had_error then
                    source_had_error = err
                end
            end
            if not source_got_results and source_had_error then
                table.insert(errors, {
                    source_id = source_id,
                    name = source.NAME,
                    error = source_had_error,
                })
            end
        end
    end

    return {
        books = books,
        folders = folders,
        errors = errors,
        queries = queries,
        next_pages = next_pages,
    }
end

return MultiSearch
