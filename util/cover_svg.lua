-- 電子紙高對比內嵌 SVG 動態書封產生器（零外部依賴，相容 CREngine / Kindle / Kobo / Android）
-- 支援兩套風格：
--   modern  : 現代法典／白皮書風（左側幾何書背、橫排自動分行）
--   classic : 傳統線裝古籍風（宣紙底框、右側線裝針腳、左上方題簽直排逐字定位、幾何印章）
local StringUtil = require("kaijuan.util.stringutil")

local CoverSvg = {}

local UTF8_CHAR = "[%z\1-\127\194-\244][\128-\191]*"

local CLASSIC_KEYWORDS = {
    "boch",
    "古蹟",
    "歷史",
    "博物館",
    "典籍",
    "方志",
    "民俗",
    "工藝",
    "古籍",
    "佛典",
    "文史",
    "經典",
}

function CoverSvg.escapeXml(text)
    if text == nil then
        return ""
    end
    return (
        tostring(text)
            :gsub("&", "&amp;")
            :gsub("<", "&lt;")
            :gsub(">", "&gt;")
            :gsub('"', "&quot;")
            :gsub("'", "&apos;")
    )
end

function CoverSvg.utf8Chars(text)
    local chars = {}
    if type(text) ~= "string" or text == "" then
        return chars
    end
    for ch in text:gmatch(UTF8_CHAR) do
        table.insert(chars, ch)
    end
    return chars
end

-- 白名單＋安全預設分派：僅明確命中「文史／古籍／文資」時套用 classic，其餘一律安全退回 modern
function CoverSvg.resolveStyle(opts)
    if type(opts) ~= "table" then
        return "modern"
    end
    local req = opts.cover_style
    if req == "classic" or req == "modern" then
        return req
    end
    local hay_parts = {}
    local candidates = {
        opts.source_key or "",
        opts.source_id or "",
        opts.category or "",
        opts.brand or "",
        opts.dataset_title or "",
        opts.title or "",
    }
    for __, field in ipairs(candidates) do
        if type(field) == "string" and field ~= "" then
            table.insert(hay_parts, field:lower())
        end
    end
    local hay = table.concat(hay_parts, " ")
    if hay ~= "" then
        for __, kw in ipairs(CLASSIC_KEYWORDS) do
            if hay:find(kw, 1, true) then
                return "classic"
            end
        end
    end
    return "modern"
end

-- 橫排自動分行：依 UTF-8 字元數切行並回傳 lines, font_size, line_height
local function layoutHorizontalTitle(title)
    local chars = CoverSvg.utf8Chars(title)
    local n = #chars
    if n == 0 then
        return { "未命名文獻" }, 46, 62
    end
    local max_per_line = 9
    local font_size = 46
    local line_height = 64
    if n > 28 then
        max_per_line = 12
        font_size = 30
        line_height = 44
    elseif n > 18 then
        max_per_line = 10
        font_size = 36
        line_height = 52
    elseif n > 12 then
        max_per_line = 9
        font_size = 42
        line_height = 58
    end

    local lines = {}
    local idx = 1
    local max_lines = 4
    while idx <= n and #lines < max_lines do
        local stop = math.min(n, idx + max_per_line - 1)
        local slice = table.concat(chars, "", idx, stop)
        if #lines == max_lines - 1 and stop < n then
            -- 最後一行若仍有剩餘字元，保留空間加上省略號
            local trim_stop = math.max(idx, stop - 1)
            slice = table.concat(chars, "", idx, trim_stop) .. "…"
            table.insert(lines, slice)
            break
        end
        table.insert(lines, slice)
        idx = stop + 1
    end
    return lines, font_size, line_height
end

-- 直排逐字定位：由右至左、由上至下計算每一字元 (x, y) 座標，不依賴 writing-mode
local function layoutVerticalTitle(title)
    local chars = CoverSvg.utf8Chars(title)
    if #chars == 0 then
        chars = CoverSvg.utf8Chars("無題")
    end
    local n = #chars
    local max_per_col = 10
    local font_size = 32
    local step_y = 38
    local step_x = 46
    if n > 24 then
        max_per_col = 12
        font_size = 22
        step_y = 28
        step_x = 32
    elseif n > 16 then
        max_per_col = 11
        font_size = 26
        step_y = 32
        step_x = 38
    elseif n > 10 then
        max_per_col = 10
        font_size = 28
        step_y = 35
        step_x = 42
    end

    local max_cols = 4
    local max_chars = max_per_col * max_cols
    local truncated = false
    if #chars > max_chars then
        local trimmed = {}
        for i = 1, max_chars - 1 do
            trimmed[i] = chars[i]
        end
        trimmed[max_chars] = "…"
        chars = trimmed
        truncated = true
    end

    local cols = {}
    local col = {}
    for __, ch in ipairs(chars) do
        table.insert(col, ch)
        if #col >= max_per_col then
            table.insert(cols, col)
            col = {}
        end
    end
    if #col > 0 then
        table.insert(cols, col)
    end
    return cols, font_size, step_x, step_y, truncated
end

local function normalizeMetaLines(meta_lines)
    local out = {}
    if type(meta_lines) ~= "table" then
        return out
    end
    for __, line in ipairs(meta_lines) do
        if StringUtil.assertValidString(line) then
            local chars = CoverSvg.utf8Chars(line)
            if #chars > 32 then
                line = table.concat(chars, "", 1, 31) .. "…"
            end
            table.insert(out, line)
            if #out >= 4 then
                break
            end
        end
    end
    return out
end

-- 風格 A：現代法典／白皮書風
function CoverSvg.renderModern(opts)
    opts = opts or {}
    local title = StringUtil.assertValidString(opts.title) and opts.title or "未命名文獻"
    local brand = StringUtil.assertValidString(opts.brand) and opts.brand or "開卷文獻庫"
    local meta_lines = normalizeMetaLines(opts.meta_lines)

    local title_lines, font_size, line_height = layoutHorizontalTitle(title)
    local start_y = 310 - math.floor(((#title_lines - 1) * line_height) / 2)

    local parts = {
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 800" width="100%" height="100%" '
            .. 'preserveAspectRatio="xMidYMid meet" role="img" aria-label="'
            .. CoverSvg.escapeXml(title)
            .. '">',
        '<rect x="0" y="0" width="600" height="800" fill="#FFFFFF"/>',
        '<rect x="0" y="0" width="36" height="800" fill="#1A1A1A"/>',
        '<line x1="48" y1="0" x2="48" y2="800" stroke="#222222" stroke-width="2"/>',
        '<rect x="48" y="0" width="552" height="800" fill="none" stroke="#DDDDDD" stroke-width="2"/>',
        -- 上方品牌／分類標籤
        '<text x="556" y="72" text-anchor="end" font-family="serif" font-size="18" fill="#555555">'
            .. CoverSvg.escapeXml(brand)
            .. "</text>",
        '<line x1="88" y1="96" x2="556" y2="96" stroke="#222222" stroke-width="1.5"/>',
    }

    -- 中央偏上粗體橫排書名
    for i, line in ipairs(title_lines) do
        local y = start_y + ((i - 1) * line_height)
        table.insert(
            parts,
            string.format(
                '<text x="322" y="%d" text-anchor="middle" font-family="serif" font-size="%d" '
                    .. 'font-weight="bold" fill="#000000">%s</text>',
                y,
                font_size,
                CoverSvg.escapeXml(line)
            )
        )
    end

    -- 分隔線
    local rule_y = math.max(460, start_y + (#title_lines * line_height) + 28)
    table.insert(parts, string.format('<line x1="160" y1="%d" x2="484" y2="%d" stroke="#222222" stroke-width="2"/>', rule_y, rule_y))

    -- 底部 Metadata
    local meta_base_y = 636
    table.insert(parts, '<rect x="84" y="600" width="472" height="148" fill="#F5F5F5" stroke="#DDDDDD" stroke-width="1.5"/>')
    for i, mline in ipairs(meta_lines) do
        local y = meta_base_y + ((i - 1) * 30)
        table.insert(
            parts,
            string.format(
                '<text x="104" y="%d" text-anchor="start" font-family="serif" font-size="17" fill="#222222">%s</text>',
                y,
                CoverSvg.escapeXml(mline)
            )
        )
    end

    table.insert(parts, "</svg>")
    return table.concat(parts, "\n")
end

-- 風格 B：傳統線裝古籍風
function CoverSvg.renderClassic(opts)
    opts = opts or {}
    local title = StringUtil.assertValidString(opts.title) and opts.title or "無題"
    local brand = StringUtil.assertValidString(opts.brand) and opts.brand or "開卷文獻庫"
    local meta_lines = normalizeMetaLines(opts.meta_lines)

    local cols, font_size, step_x, step_y = layoutVerticalTitle(title)
    local num_cols = #cols
    local slip_w = math.max(92, (num_cols * step_x) + 40)
    local max_col_len = 0
    for __, c in ipairs(cols) do
        if #c > max_col_len then
            max_col_len = #c
        end
    end
    local slip_h = math.max(260, (max_col_len * step_y) + 56)
    local slip_x = 76
    local slip_y = 68

    local parts = {
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 800" width="100%" height="100%" '
            .. 'preserveAspectRatio="xMidYMid meet" role="img" aria-label="'
            .. CoverSvg.escapeXml(title)
            .. '">',
        -- 宣紙感底色與雙線外框
        '<rect x="0" y="0" width="600" height="800" fill="#F5F5F5"/>',
        '<rect x="24" y="24" width="552" height="752" fill="#FFFFFF" stroke="#222222" stroke-width="3"/>',
        '<rect x="34" y="34" width="532" height="732" fill="none" stroke="#555555" stroke-width="1"/>',
        -- 右側傳統線裝書裝訂線與 4 處雙線針腳
        '<line x1="532" y1="34" x2="532" y2="766" stroke="#222222" stroke-width="1.5"/>',
        '<line x1="532" y1="140" x2="566" y2="140" stroke="#222222" stroke-width="2"/>',
        '<line x1="532" y1="148" x2="566" y2="148" stroke="#222222" stroke-width="1"/>',
        '<line x1="532" y1="310" x2="566" y2="310" stroke="#222222" stroke-width="2"/>',
        '<line x1="532" y1="318" x2="566" y2="318" stroke="#222222" stroke-width="1"/>',
        '<line x1="532" y1="480" x2="566" y2="480" stroke="#222222" stroke-width="2"/>',
        '<line x1="532" y1="488" x2="566" y2="488" stroke="#222222" stroke-width="1"/>',
        '<line x1="532" y1="650" x2="566" y2="650" stroke="#222222" stroke-width="2"/>',
        '<line x1="532" y1="658" x2="566" y2="658" stroke="#222222" stroke-width="1"/>',
        -- 左上方「書籤題簽」雙線矩形框
        string.format(
            '<rect x="%d" y="%d" width="%d" height="%d" fill="#F5F5F5" stroke="#222222" stroke-width="2.5"/>',
            slip_x,
            slip_y,
            slip_w,
            slip_h
        ),
        string.format(
            '<rect x="%d" y="%d" width="%d" height="%d" fill="none" stroke="#555555" stroke-width="1"/>',
            slip_x + 6,
            slip_y + 6,
            slip_w - 12,
            slip_h - 12
        ),
    }

    -- 由右至左、由上至下逐字定位書名（不使用 writing-mode）
    local right_col_x = slip_x + slip_w - 20 - math.floor(step_x / 2)
    local top_char_y = slip_y + 28 + math.floor(font_size * 0.85)
    for col_idx, col in ipairs(cols) do
        local cx = right_col_x - ((col_idx - 1) * step_x)
        for row_idx, ch in ipairs(col) do
            local cy = top_char_y + ((row_idx - 1) * step_y)
            table.insert(
                parts,
                string.format(
                    '<text x="%d" y="%d" text-anchor="middle" font-family="serif" font-size="%d" '
                        .. 'font-weight="bold" fill="#000000">%s</text>',
                    cx,
                    cy,
                    font_size,
                    CoverSvg.escapeXml(ch)
                )
            )
        end
    end

    -- 右側欄外題署（品牌／來源）
    table.insert(
        parts,
        '<text x="504" y="88" text-anchor="end" font-family="serif" font-size="16" fill="#555555">'
            .. CoverSvg.escapeXml(brand)
            .. "</text>"
    )

    -- 左下方落款與極簡幾何印章（「開卷」二字）
    local seal_x = 76
    local seal_y = 678
    table.insert(
        parts,
        string.format(
            '<rect x="%d" y="%d" width="44" height="58" fill="#FFFFFF" stroke="#222222" stroke-width="2.5"/>',
            seal_x,
            seal_y
        )
    )
    table.insert(
        parts,
        string.format(
            '<text x="%d" y="%d" text-anchor="middle" font-family="serif" font-size="18" '
                .. 'font-weight="bold" fill="#222222">開</text>',
            seal_x + 22,
            seal_y + 23
        )
    )
    table.insert(
        parts,
        string.format(
            '<text x="%d" y="%d" text-anchor="middle" font-family="serif" font-size="18" '
                .. 'font-weight="bold" fill="#222222">卷</text>',
            seal_x + 22,
            seal_y + 47
        )
    )

    local meta_y = 682
    for i, mline in ipairs(meta_lines) do
        local y = meta_y + ((i - 1) * 24)
        table.insert(
            parts,
            string.format(
                '<text x="136" y="%d" text-anchor="start" font-family="serif" font-size="15" fill="#222222">%s</text>',
                y,
                CoverSvg.escapeXml(mline)
            )
        )
    end

    table.insert(parts, "</svg>")
    return table.concat(parts, "\n")
end

-- 統一入口：依 cover_style（modern / classic / auto）產生含分頁樣式的 .cover-page 容器
function CoverSvg.render(opts)
    opts = opts or {}
    local style = CoverSvg.resolveStyle(opts)
    local svg = (style == "classic") and CoverSvg.renderClassic(opts) or CoverSvg.renderModern(opts)
    return '<div class="cover-page">\n' .. svg .. "\n</div>", style
end

return CoverSvg
