local helper = require("spec.helper")

describe("CoverSvg", function()
    local CoverSvg

    before_each(function()
        helper.reset()
        CoverSvg = require("kaijuan.util.cover_svg")
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("renders modern and classic inline SVGs with 3:4 viewBox and page-break wrapper", function()
        local modern_html, m_style = CoverSvg.render({
            cover_style = "modern",
            title = "道路交通管理處罰條例",
            brand = "中華民國現行法規",
            meta_lines = { "法規代碼：K0040012", "修正日期：2025-05-01", "OGDL-TW-1.0" },
        })
        assert.equals("modern", m_style)
        assert.matches('^<div class="cover%-page">', modern_html)
        assert.matches('viewBox="0 0 600 800"', modern_html)
        assert.matches('fill="#1A1A1A"', modern_html)
        assert.matches("中華民國現行法規", modern_html)
        assert.is_nil(modern_html:find("<h1", 1, true))

        local classic_html, c_style = CoverSvg.render({
            cover_style = "classic",
            title = "臺灣通史",
            brand = "臺灣政府書庫｜文化部文化資產局",
            meta_lines = { "編號：BOCH-001", "OGDL-TW-1.0" },
        })
        assert.equals("classic", c_style)
        assert.matches('^<div class="cover%-page">', classic_html)
        assert.matches('viewBox="0 0 600 800"', classic_html)
        assert.matches("開", classic_html)
        assert.matches("卷", classic_html)
        assert.is_nil(classic_html:find("writing%-mode"))
        assert.is_nil(classic_html:find("<h1", 1, true))
    end)

    it("dispatches auto style using whitelist and safe default modern", function()
        assert.equals("classic", CoverSvg.resolveStyle({ source_key = "boch_monuments_taipei" }))
        assert.equals("classic", CoverSvg.resolveStyle({ category = "國定古蹟導覽" }))
        assert.equals("classic", CoverSvg.resolveStyle({ brand = "國立自然科學博物館" }))
        assert.equals("classic", CoverSvg.resolveStyle({ title = "臺灣歷史方志選粹" }))
        assert.equals("classic", CoverSvg.resolveStyle({ category = "傳統工藝" }))
        assert.equals("classic", CoverSvg.resolveStyle({ category = "重要民俗" }))

        -- 安全預設：未列舉分類、未知來源、nil、自訂資料集一律退回 modern
        assert.equals("modern", CoverSvg.resolveStyle(nil))
        assert.equals("modern", CoverSvg.resolveStyle({}))
        assert.equals("modern", CoverSvg.resolveStyle({ cover_style = "auto", category = "自然生態" }))
        assert.equals("modern", CoverSvg.resolveStyle({ cover_style = "auto", source_id = "custom_dataset" }))
        assert.equals("modern", CoverSvg.resolveStyle({ cover_style = "unknown", title = "2026 AI 白皮書" }))
    end)

    it("wraps long Chinese titles and escapes XML special characters safely", function()
        local long_title = "中華民國政府機關資通安全管理法施行細則及相關配套研究報告 <第1版> & \"附錄\" 'A'"

        local modern = CoverSvg.renderModern({
            title = long_title,
            brand = "機關 & 單位 <測試>",
            meta_lines = { "日期：2026-12-27" },
        })
        assert.matches("&lt;第1版&gt;", modern)
        assert.matches("&amp;", modern)
        assert.matches("機關 &amp; 單位 &lt;測試&gt;", modern)
        -- 確認橫排標題被切成多行 <text>
        local _, text_count = modern:gsub('font%-weight="bold"', "")
        assert(text_count >= 2, "expected multi-line horizontal title")

        local classic = CoverSvg.renderClassic({
            title = long_title,
            brand = "文史 & 典籍",
            meta_lines = { "編號：X&<1>" },
        })
        assert.matches("&amp;", classic)
        assert.matches("&lt;", classic)
        assert.matches("&gt;", classic)
        -- 確認直排標題包含多個不同 x 座標（往左換欄）
        local xs = {}
        for x in classic:gmatch('<text x="(%d+)" y="%d+" text%-anchor="middle"[^>]*font%-weight="bold"') do
            xs[x] = true
        end
        local col_count = 0
        for __ in pairs(xs) do
            col_count = col_count + 1
        end
        assert(col_count >= 3, "expected multiple vertical columns")

        -- nil / 空字串安全處理
        local empty_m = CoverSvg.render({ title = "", brand = nil, meta_lines = nil })
        assert.matches("<svg", empty_m)
        local empty_c = CoverSvg.render({ cover_style = "classic", title = "" })
        assert.matches("<svg", empty_c)
    end)
end)
