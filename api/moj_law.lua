-- 法務部全國法規資料庫（現行法規）：輕量分層索引瀏覽 ＋ 低記憶體逐行串流 HTML 解析
local JSON = require("json")
local Source = require("kaijuan.api.source")
local Book = require("kaijuan.api.book")
local DataGov = require("kaijuan.api.datagov")
local Http = require("kaijuan.util.http")
local StringUtil = require("kaijuan.util.stringutil")
local ZhUtil = require("kaijuan.util.zhutil")
local Cache = require("kaijuan.util.cache")

local MojLaw = Source:extend {
    ID = "moj_law",
    NAME = "全國法規資料庫",
    CAN_BROWSE = true,
}

MojLaw.LAW_ALL_BASE = "https://law.moj.gov.tw/LawClass/LawAll.aspx?pcode="
MojLaw.RAW_BASE = "https://raw.githubusercontent.com/aminztw/kaijuan.koplugin/main/data/moj_law/"
MojLaw.LOCAL_DIR_RELPATH = "data/moj_law"
MojLaw.SOURCE_FOOTER = "資料來源：法務部全國法規資料庫（law.moj.gov.tw）"
MojLaw.COPYRIGHT_NOTE = "依《著作權法》第 9 條，憲法、法律、命令或公文不得為著作權之標的。"

local FETCH_TIMEOUT = 30
local DATA_CACHE_TTL = 600
local core_cache = nil
local manifest_cache = nil
local order_cache = Cache.new(DATA_CACHE_TTL, 16)

local function stripBom(body)
    if type(body) ~= "string" then
        return ""
    end
    return (body:gsub("^\239\187\191", ""))
end

local function escapeHtml(text)
    if text == nil then
        return ""
    end
    return (
        tostring(text)
            :gsub("&", "&amp;")
            :gsub("<", "&lt;")
            :gsub(">", "&gt;")
            :gsub('"', "&quot;")
    )
end

local function decodeEntities(text)
    if type(text) ~= "string" or text == "" then
        return ""
    end
    local s = text
    s = s:gsub("&#12288;", " ")
    s = s:gsub("&#160;", " ")
    s = s:gsub("&nbsp;", " ")
    s = s:gsub("&lt;", "<")
    s = s:gsub("&gt;", ">")
    s = s:gsub("&quot;", '"')
    s = s:gsub("&#39;", "'")
    s = s:gsub("&amp;", "&")
    return s
end

local function cleanInlineText(html_snippet)
    if type(html_snippet) ~= "string" then
        return ""
    end
    local plain = html_snippet:gsub("<[^>]+>", " ")
    plain = decodeEntities(plain)
    plain = plain:gsub("\r", ""):gsub("\n", " "):gsub("%s+", " ")
    return StringUtil.trim(plain)
end

local function localBaseDir()
    local root = "."
    local ok, Loader = pcall(require, "kaijuan_loader")
    if ok and type(Loader) == "table" and type(Loader.getRoot) == "function" then
        local r = Loader.getRoot()
        if type(r) == "string" and r ~= "" then
            root = r
        end
    end
    return root .. "/" .. MojLaw.LOCAL_DIR_RELPATH
end

local function readLocalFile(filename)
    local fh = io.open(localBaseDir() .. "/" .. filename, "rb")
    if not fh then
        return nil
    end
    local body = fh:read("*a")
    fh:close()
    return body
end

function MojLaw.clearCache()
    core_cache = nil
    manifest_cache = nil
    order_cache:clear()
end

function MojLaw.buildLawUrl(pcode)
    if not StringUtil.assertValidString(pcode) then
        return nil
    end
    local clean = StringUtil.trim(pcode):upper()
    if not clean:match("^[A-Z0-9]+$") then
        return nil
    end
    return MojLaw.LAW_ALL_BASE .. clean
end

local function normalizeRecord(raw)
    if type(raw) ~= "table" then
        return nil
    end
    local pcode = StringUtil.assertValidString(raw.p) and StringUtil.trim(raw.p):upper() or nil
    local title = StringUtil.assertValidString(raw.t) and StringUtil.trim(raw.t) or nil
    if not pcode or not title then
        return nil
    end
    return {
        pcode = pcode,
        title = title,
        category = StringUtil.assertValidString(raw.c) and raw.c or "其他",
        modified_date = StringUtil.assertValidString(raw.m) and raw.m or "",
    }
end

local function parseRecordList(body)
    local raw = stripBom(body)
    local ok, decoded = pcall(JSON.decode, raw)
    raw = nil
    if not ok or type(decoded) ~= "table" then
        return nil, "無法解析法規索引 JSON"
    end
    local out = {}
    for __, item in ipairs(decoded) do
        local rec = normalizeRecord(item)
        if rec then
            table.insert(out, rec)
        end
    end
    decoded = nil
    collectgarbage("step")
    return out, nil
end

function MojLaw.loadCoreLaws()
    if core_cache then
        return core_cache, nil
    end
    local body = readLocalFile("laws_core.json")
    if not body then
        local remote, err, status = Http.getBody(MojLaw.RAW_BASE .. "laws_core.json", { timeout = FETCH_TIMEOUT })
        if not remote or (status and status >= 400) then
            return nil, err or "找不到本機憲法與法律索引檔"
        end
        body = remote
    end
    local list, perr = parseRecordList(body)
    if not list then
        return nil, perr
    end
    core_cache = list
    return list, nil
end

function MojLaw.loadManifest()
    if manifest_cache then
        return manifest_cache, nil
    end
    local body = readLocalFile("manifest.json")
    if not body then
        local remote, err, status = Http.getBody(MojLaw.RAW_BASE .. "manifest.json", { timeout = FETCH_TIMEOUT })
        if not remote or (status and status >= 400) then
            return nil, err or "無法載入法規命令總目"
        end
        body = remote
    end
    local ok, decoded = pcall(JSON.decode, stripBom(body))
    if not ok or type(decoded) ~= "table" then
        return nil, "無法解析法規命令總目 JSON"
    end
    manifest_cache = decoded
    return decoded, nil
end

function MojLaw.loadOrderGroup(filename)
    if not StringUtil.assertValidString(filename) or not filename:match("^orders_[%w_]+%.json$") then
        return nil, "無效的法規命令索引檔名"
    end
    local cached = order_cache:get(filename)
    if cached then
        return cached, nil
    end
    local body = readLocalFile(filename)
    local http_err = nil
    if not body then
        local remote, err, status = Http.getBody(MojLaw.RAW_BASE .. filename, { timeout = FETCH_TIMEOUT })
        if remote and (not status or status < 400) then
            body = remote
        else
            http_err = err or string.format("法規命令索引回應錯誤（HTTP %s）", tostring(status))
        end
    end
    if not body then
        return nil, http_err or "無法載入法規命令分類索引"
    end
    local list, perr = parseRecordList(body)
    if not list then
        return nil, perr
    end
    order_cache:set(filename, list)
    return list, nil
end

local function recordToBook(rec, is_order)
    local mod_str = (rec.modified_date ~= "") and ("修正日期：" .. rec.modified_date) or "現行法規"
    local level_label = is_order and "法規命令" or "憲法與法律"
    local desc = string.format("類別：%s · %s\n法規代碼：%s · %s", level_label, rec.category, rec.pcode, mod_str)
    local id = "moj_" .. rec.pcode
    return Book.new(MojLaw.ID, {
        id = id,
        pcode = rec.pcode,
        title = rec.title,
        display_title = rec.title,
        authors = "法務部全國法規資料庫",
        language = "中文",
        file_type = "html",
        is_local_html = true,
        law_category = rec.category,
        law_level = level_label,
        modified_date = rec.modified_date,
        description = desc,
        url = MojLaw.buildLawUrl(rec.pcode),
    }, id)
end

local function recordsToBooks(records, is_order)
    local books = {}
    for __, rec in ipairs(records or {}) do
        table.insert(books, recordToBook(rec, is_order))
    end
    return books
end

local CORE_SUBCATEGORIES = {
    { id = "all", title = "全部憲法與法律" },
    { id = "憲法", title = "憲法" },
    { id = "司法", title = "司法" },
    { id = "行政", title = "行政" },
    { id = "考試", title = "考試" },
    { id = "監察", title = "監察" },
    { id = "立法", title = "立法" },
    { id = "總統", title = "總統" },
}

function MojLaw:needsOnline(url)
    if not url or url == "" then
        return false
    end
    if url:match("^moj:core") then
        return false
    end
    if url == "moj:orders" then
        return manifest_cache == nil and readLocalFile("manifest.json") == nil
    end
    local fname = url:match("^moj:order:(orders_[%w_]+%.json)$")
    if fname and (order_cache:get(fname) or readLocalFile(fname) ~= nil) then
        return false
    end
    return true
end

function MojLaw:browse(url)
    -- 第 1 層：置頂「憲法與法律」（免連線），其次為「法規命令」（按需載入）
    if not url or url == "" then
        local core_items = MojLaw.loadCoreLaws()
        local core_count = core_items and #core_items or 0
        local folders = {
            {
                id = "moj_core",
                title = string.format("憲法與法律（%d）", core_count),
                summary = "免連線瀏覽現行憲法、民法、刑法、勞動基準法等核心法律",
                url = "moj:core",
                is_folder = true,
            },
            {
                id = "moj_orders",
                title = "法規命令（依主管機關）",
                summary = "依內政部、衛福部、經濟部、勞動部等機關分檔按需載入",
                url = "moj:orders",
                is_folder = true,
            },
        }
        return {
            title = "全國法規資料庫（現行法規）",
            folders = folders,
            books = {},
            next_url = nil,
        },
            nil
    end

    if url == "moj:core" then
        local items, err = MojLaw.loadCoreLaws()
        if not items then
            return nil, err
        end
        local counts = {}
        for __, rec in ipairs(items) do
            counts[rec.category] = (counts[rec.category] or 0) + 1
        end
        local folders = {}
        for __, sub in ipairs(CORE_SUBCATEGORIES) do
            local cnt = (sub.id == "all") and #items or (counts[sub.id] or 0)
            if cnt > 0 then
                table.insert(folders, {
                    id = "moj_core_" .. sub.id,
                    title = string.format("%s（%d）", sub.title, cnt),
                    summary = (sub.id == "all") and "瀏覽全部現行憲法與法律，可點右上「過濾」秒搜"
                        or ("瀏覽「" .. sub.title .. "」類現行法律"),
                    url = "moj:core:" .. sub.id,
                    is_folder = true,
                })
            end
        end
        return {
            title = "憲法與法律",
            folders = folders,
            books = {},
            next_url = nil,
        },
            nil
    end

    local core_cat = url:match("^moj:core:(.+)$")
    if core_cat then
        local items, err = MojLaw.loadCoreLaws()
        if not items then
            return nil, err
        end
        local filtered = {}
        for __, rec in ipairs(items) do
            if core_cat == "all" or rec.category == core_cat then
                table.insert(filtered, rec)
            end
        end
        return {
            title = "憲法與法律 · " .. ((core_cat == "all") and "全部" or core_cat),
            folders = {},
            books = recordsToBooks(filtered, false),
            next_url = nil,
        },
            nil
    end

    if url == "moj:orders" then
        local manifest, err = MojLaw.loadManifest()
        if not manifest then
            return nil, err
        end
        local folders = {}
        for __, grp in ipairs(manifest.order_groups or {}) do
            table.insert(folders, {
                id = "moj_ord_" .. tostring(grp.id),
                title = string.format("%s（%d）", grp.name or grp.id, tonumber(grp.count) or 0),
                summary = string.format("現行法規命令 · 單檔約 %d KB", math.ceil((tonumber(grp.bytes) or 0) / 1024)),
                url = "moj:order:" .. tostring(grp.file),
                is_folder = true,
            })
        end
        return {
            title = "法規命令（依主管機關）",
            folders = folders,
            books = {},
            next_url = nil,
        },
            nil
    end

    local order_file = url:match("^moj:order:(orders_[%w_]+%.json)$")
    if order_file then
        local items, err = MojLaw.loadOrderGroup(order_file)
        if not items then
            return nil, err
        end
        local label = order_file
        if manifest_cache and type(manifest_cache.order_groups) == "table" then
            for __, grp in ipairs(manifest_cache.order_groups) do
                if grp.file == order_file and StringUtil.assertValidString(grp.name) then
                    label = grp.name
                    break
                end
            end
        end
        return {
            title = "法規命令 · " .. label,
            folders = {},
            books = recordsToBooks(items, true),
            next_url = nil,
        },
            nil
    end

    return nil, "無效的全國法規資料庫路徑"
end

-- 在本機憲法與法律索引進行繁簡雙向離線搜尋
function MojLaw:search(query, page)
    if (tonumber(page) or 1) > 1 then
        return {}, nil, nil, {}
    end
    local trimmed = StringUtil.trim(query or "")
    if trimmed == "" then
        return {}, nil, nil, {}
    end
    local items, err = MojLaw.loadCoreLaws()
    if not items then
        return nil, err
    end
    local needles = {}
    for __, v in ipairs(ZhUtil.expandQuery(trimmed)) do
        table.insert(needles, v:lower())
    end
    local books = {}
    for __, rec in ipairs(items) do
        local hay = (rec.title .. " " .. rec.category .. " " .. rec.pcode):lower()
        local matched = false
        for __, n in ipairs(needles) do
            if hay:find(n, 1, true) then
                matched = true
                break
            end
        end
        if matched then
            table.insert(books, recordToBook(rec, false))
        end
    end
    return books, nil, nil, {}
end

local function isPartHeading(raw_cls, text)
    if raw_cls and raw_cls:find("char%-1") then
        return true
    end
    if text:find("^第%s*[一二三四五六七八九十百千零0-9]+%s*編") then
        return true
    end
    return false
end

local function flushArticle(body_parts, current_no, current_lines)
    if not current_no and #current_lines == 0 then
        return
    end
    if current_no and current_no ~= "" then
        table.insert(body_parts, '<div class="meta"><strong>' .. escapeHtml(current_no) .. "</strong></div>")
    end
    for __, ln in ipairs(current_lines) do
        table.insert(body_parts, "<p>" .. escapeHtml(ln) .. "</p>")
    end
end

-- 低記憶體逐行串流解析 LawAll.aspx HTML（使用 io.lines 避免整檔讀入單一字串導致 OOM）
-- 回傳 body_html, extracted_meta, err
function MojLaw.parseLawHtmlFile(html_path, meta)
    meta = meta or {}
    local fh_test, open_err = io.open(html_path, "rb")
    if not fh_test then
        return nil, nil, "無法讀取法規暫存檔：" .. tostring(open_err)
    end
    fh_test:close()

    local body_parts = {}
    local extracted = {
        modified_date = meta.modified_date or "",
        category = meta.law_category or "",
    }

    local in_content = false
    local content_depth = 0
    local current_no = nil
    local current_lines = {}
    local await_meta_key = nil
    local article_count = 0

    for line in io.lines(html_path) do
        if not in_content then
            -- 擷取上方 metadata 表的修正／公布日期與法規類別
            if await_meta_key then
                local td_val = line:match("<td[^>]*>(.-)</td>")
                if td_val then
                    local cleaned = cleanInlineText(td_val)
                    if cleaned ~= "" then
                        if await_meta_key == "date" and extracted.modified_date == "" then
                            extracted.modified_date = cleaned
                        elseif await_meta_key == "cat" and extracted.category == "" then
                            extracted.category = cleaned
                        end
                    end
                    await_meta_key = nil
                end
            elseif line:find("修正日期：", 1, true) or line:find("公布日期：", 1, true) then
                local inline_td = line:match("<td[^>]*>(.-)</td>")
                if inline_td and extracted.modified_date == "" then
                    extracted.modified_date = cleanInlineText(inline_td)
                else
                    await_meta_key = "date"
                end
            elseif line:find("法規類別：", 1, true) then
                local inline_td = line:match("<td[^>]*>(.-)</td>")
                if inline_td and extracted.category == "" then
                    extracted.category = cleanInlineText(inline_td)
                else
                    await_meta_key = "cat"
                end
            end

            if line:find('class="law%-reg%-content"') or line:find("class='law%-reg%-content'") then
                in_content = true
                content_depth = 1
                local opens = 0
                local closes = 0
                for __ in line:gmatch("<div[%s>]") do
                    opens = opens + 1
                end
                for __ in line:gmatch("</div>") do
                    closes = closes + 1
                end
                content_depth = math.max(1, opens - closes)
            end
        else
            -- 編／章／節／款／目標題
            local h_cls, h_inner = line:match('<div%s+class="h3%s*([^"]*)">(.-)</div>')
            if h_inner then
                flushArticle(body_parts, current_no, current_lines)
                current_no = nil
                current_lines = {}
                local heading_text = cleanInlineText(h_inner)
                if heading_text ~= "" then
                    local tag = isPartHeading(h_cls, heading_text) and "h1" or "h2"
                    table.insert(body_parts, string.format("<%s>%s</%s>", tag, escapeHtml(heading_text), tag))
                end
            end

            -- 條號（col-no）
            local col_no = line:match('<div%s+class="col%-no"[^>]*>(.-)</div>')
            if col_no then
                flushArticle(body_parts, current_no, current_lines)
                current_no = nil
                current_lines = {}
                local no_text = cleanInlineText(col_no)
                if no_text ~= "" then
                    current_no = no_text
                    article_count = article_count + 1
                else
                    current_no = ""
                end
            end

            -- 條文各段落（div class="line-..."）
            for ln_inner in line:gmatch('<div%s+class="line%-[^"]*">(.-)</div>') do
                local ln_text = cleanInlineText(ln_inner)
                if ln_text ~= "" then
                    table.insert(current_lines, ln_text)
                end
            end

            -- 處理前言等直接寫在 law-article 同一行且未包 line- 的文字
            if not line:find('class="line%-') then
                local direct_art = line:match('<div%s+class="law%-article"[^>]*>(.-)</div>')
                if direct_art then
                    local direct_text = cleanInlineText(direct_art)
                    if direct_text ~= "" then
                        table.insert(current_lines, direct_text)
                    end
                end
            end

            -- 追蹤 law-reg-content 的巢狀 div 深度，離開區塊時立即結束
            local opens = 0
            local closes = 0
            for __ in line:gmatch("<div[%s>]") do
                opens = opens + 1
            end
            for __ in line:gmatch("</div>") do
                closes = closes + 1
            end
            content_depth = content_depth + opens - closes
            if content_depth <= 0 then
                flushArticle(body_parts, current_no, current_lines)
                current_no = nil
                current_lines = {}
                break
            end
        end
    end

    if in_content then
        flushArticle(body_parts, current_no, current_lines)
    end

    if #body_parts == 0 then
        return nil, extracted, "無法於法規頁面擷取有效條文內容"
    end

    extracted.article_count = article_count
    return table.concat(body_parts, "\n"), extracted, nil
end

function MojLaw.renderLawHtml(book, body_html, extracted)
    extracted = extracted or {}
    local pcode = StringUtil.assertValidString(book.pcode) and book.pcode:upper() or ""
    local mod_date = StringUtil.assertValidString(extracted.modified_date) and extracted.modified_date
        or (book.modified_date or "")
    local cat = StringUtil.assertValidString(extracted.category) and extracted.category
        or (book.law_category or "現行法規")
    local cover_meta = {}
    if pcode ~= "" then
        table.insert(cover_meta, "法規代碼：" .. pcode)
    end
    if cat ~= "" then
        table.insert(cover_meta, "類別：" .. cat)
    end
    if mod_date ~= "" then
        table.insert(cover_meta, "修正日期：" .. mod_date)
    end
    table.insert(cover_meta, "政府資料開放授權條款 OGDL-TW-1.0")

    local html, err = DataGov.renderArticleHtml({
        title = book.display_title or book.title or "中華民國現行法規",
        authors = "法務部全國法規資料庫",
        article_source_title = "中華民國現行法規",
        cover_brand = "中華民國現行法規",
        cover_meta_lines = cover_meta,
        source_line = MojLaw.SOURCE_FOOTER,
        footer_note = MojLaw.COPYRIGHT_NOTE,
        body_html = body_html,
    })
    return html, err
end

function MojLaw:saveBook(book, dest_path, part_path, opts)
    opts = opts or {}
    local law_url = MojLaw.buildLawUrl(book and book.pcode)
    if not law_url then
        return nil, "缺少有效的法規代碼（pcode）"
    end

    local raw_tmp = dest_path .. ".raw.tmp"
    local downloaded_path, dl_err = Http.download(law_url, raw_tmp, {
        file_type = "html",
        timeout = FETCH_TIMEOUT,
        overwrite = true,
        part_path = raw_tmp .. ".part",
    })
    if not downloaded_path then
        os.remove(raw_tmp)
        os.remove(raw_tmp .. ".part")
        return nil, dl_err or "下載法規頁面失敗"
    end

    local body_html, extracted, parse_err = MojLaw.parseLawHtmlFile(downloaded_path, book)
    os.remove(downloaded_path)
    os.remove(raw_tmp)
    os.remove(raw_tmp .. ".part")
    if not body_html then
        return nil, parse_err or "解析法規條文失敗"
    end

    local html, render_err = MojLaw.renderLawHtml(book, body_html, extracted)
    body_html = nil
    collectgarbage("step")
    if not html then
        return nil, render_err or "轉製法規 HTML 失敗"
    end

    return Http.saveContent(html, dest_path, {
        file_type = "html",
        part_path = part_path,
        overwrite = opts.overwrite == true,
    })
end

return MojLaw
