local helper = require("spec.helper")

local function readFile(path)
    local fh = assert(io.open(path, "rb"))
    local data = fh:read("*a")
    fh:close()
    return data
end

local function fileExists(path)
    local fh = io.open(path, "rb")
    if fh then
        fh:close()
        return true
    end
    return false
end

describe("MojLaw (law.moj.gov.tw)", function()
    local MojLaw
    local Http

    before_each(function()
        helper.reset()
        MojLaw = require("kaijuan.api.moj_law")
        Http = require("kaijuan.util.http")
        MojLaw.clearCache()
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("browses core laws offline with Constitution & Laws placed first", function()
        assert.is_true(MojLaw.CAN_BROWSE)
        assert.is_false(MojLaw:needsOnline(nil))
        assert.is_false(MojLaw:needsOnline("moj:core"))
        assert.is_false(MojLaw:needsOnline("moj:core:憲法"))

        local root, rerr = MojLaw:browse()
        assert.is_nil(rerr)
        assert.equals(2, #root.folders)
        assert.equals("moj:core", root.folders[1].url)
        assert.matches("憲法與法律（", root.folders[1].title)

        local core_cat, cerr = MojLaw:browse("moj:core")
        assert.is_nil(cerr)
        assert.equals(10, #core_cat.folders)
        assert.equals("moj:core:six_laws", core_cat.folders[1].url)
        assert.matches("常用核心六法（16）", core_cat.folders[1].title)
        assert.equals("moj:core:public", core_cat.folders[2].url)
        assert.equals("moj:core:civil", core_cat.folders[3].url)
        assert.equals("moj:core:criminal", core_cat.folders[4].url)
        assert.equals("moj:core:org_laws", core_cat.folders[9].url)
        assert.equals("moj:core:all", core_cat.folders[10].url)

        -- 驗證核心法院組織法仍保留在「憲法與公法」，且大分類提供 filter_chips
        local pub = assert(MojLaw:browse("moj:core:public"))
        local has_court_org = false
        for __, b in ipairs(pub.books) do
            if b.title == "法院組織法" then
                has_court_org = true
                break
            end
        end
        assert.is_true(has_court_org, "expected 法院組織法 to stay inside 憲法與公法")

        local admin_other = assert(MojLaw:browse("moj:core:admin_other"))
        assert.is_table(admin_other.filter_chips)
        assert(#admin_other.filter_chips >= 5)

        local org_laws = assert(MojLaw:browse("moj:core:org_laws"))
        assert(#org_laws.books >= 200)

        local six_laws, serr = MojLaw:browse("moj:core:six_laws")
        assert.is_nil(serr)
        assert.equals(16, #six_laws.books)
        assert.equals("A0000001", six_laws.books[1].pcode)
        assert.equals("中華民國憲法", six_laws.books[1].display_title)
        assert.equals("B0000001", six_laws.books[3].pcode)
        assert.equals("C0000001", six_laws.books[5].pcode)

        local civil, civ_err = MojLaw:browse("moj:core:civil")
        assert.is_nil(civ_err)
        assert(#civil.books >= 20)
        local has_civil_code = false
        for __, b in ipairs(civil.books) do
            if b.pcode == "B0000001" then
                has_civil_code = true
                break
            end
        end
        assert.is_true(has_civil_code, "expected 民法 inside 民事法（實體＋程序）")

        local all_laws, aerr = MojLaw:browse("moj:core:all")
        assert.is_nil(aerr)
        assert(#all_laws.books > 500)
        assert.equals("A0000001", all_laws.books[1].pcode)
        assert.equals("中華民國憲法", all_laws.books[1].display_title)
        assert.is_true(all_laws.books[1].is_local_html)

        local orders_root, oerr = MojLaw:browse("moj:orders")
        assert.is_nil(oerr)
        assert(#orders_root.folders >= 10)
    end)

    it("supports bidirectional Traditional/Simplified offline search", function()
        local calls = 0
        Http.setHandler(function(url)
            calls = calls + 1
            return nil, "offline", nil, url
        end)

        local books, err = MojLaw:search("劳动", 1)
        assert.is_nil(err)
        assert.equals(0, calls)
        assert(#books >= 1)
        local found_lsa = false
        for __, b in ipairs(books) do
            if b.title == "勞動基準法" then
                found_lsa = true
                break
            end
        end
        assert.is_true(found_lsa, "expected 勞動基準法 to match simplified query 劳动")

        local by_pcode = assert(MojLaw:search("A0000001", 1))
        assert.equals(1, #by_pcode)
        assert.equals("中華民國憲法", by_pcode[1].title)
    end)

    it("stream-parses LawAll.aspx HTML into h1/h2 headings and articles with cover & footer", function()
        local sample_html = table.concat({
            "<!DOCTYPE html>",
            '<html><head><title>民法</title></head><body>',
            "<table>",
            "<tr><th>修正日期：</th><td>民國 110 年 01 月 20 日</td></tr>",
            "<tr><th>法規類別：</th><td>司法＞民事</td></tr>",
            "</table>",
            '<div class="well law-reg">',
            '<div class="law-reg-content">',
            '<div class="h3 char-1">   第 一 編 總則</div>',
            '<div class="h3 char-2">   第 一 章 法例</div>',
            '<div class="row"><div class="col-no"><a href="LawSingle.aspx?pcode=B0000001&flno=1">第 1 條</a></div>'
                .. '<div class="col-data"><div class="law-article">',
            '<div class="line-0000">民事，法律所未規定者，依習慣；無習慣者，依法理。</div></div>',
            "</div></div>",
            '<div class="row"><div class="col-no"><a href="LawSingle.aspx?pcode=B0000001&flno=2">第 2 條</a></div>'
                .. '<div class="col-data"><div class="law-article">',
            '<div class="line-0000">民事所適用之習慣，以不背於公共秩序或善良風俗者為限 &lt;測試&gt;。</div></div>',
            "</div></div>",
            "</div></div>",
            "</body></html>",
        }, "\n")

        local raw_path = helper.TMP_ROOT .. "/moj_sample.html"
        helper.writeFile(raw_path, sample_html)

        local body_html, extracted, perr = MojLaw.parseLawHtmlFile(raw_path, { pcode = "B0000001" })
        assert.is_nil(perr)
        assert.equals(2, extracted.article_count)
        assert.matches("民國 110 年 01 月 20 日", extracted.modified_date)
        assert.matches("<h1>第 一 編 總則</h1>", body_html)
        assert.matches("<h2>第 一 章 法例</h2>", body_html)
        assert.matches("<strong>第 1 條</strong>", body_html)
        assert.matches("民事，法律所未規定者，依習慣；無習慣者，依法理。", body_html)
        assert.matches("&lt;測試&gt;", body_html)

        local full_html, rerr = MojLaw.renderLawHtml({
            pcode = "B0000001",
            title = "民法",
            display_title = "民法",
            law_category = "司法",
        }, body_html, extracted)
        assert.is_nil(rerr)
        assert.matches('<div class="cover%-page">', full_html)
        assert.matches("page%-break%-after:always", full_html)
        assert.matches("中華民國現行法規", full_html)
        assert.matches("法規代碼：B0000001", full_html)
        assert.matches("資料來源：法務部全國法規資料庫", full_html)
        assert.matches("著作權法", full_html)

        -- 確認書封區內沒有 <h1>，正文 <h1> 位於 .cover-page 之後
        local _, cover_end = full_html:find('<div class="cover%-page">.-</div>%s*</div>')
        assert.is_not_nil(cover_end)
        local h1_pos = full_html:find("<h1>", 1, true)
        assert.is_not_nil(h1_pos)
        assert(h1_pos > cover_end)
    end)

    it("cleans up temporary HTML file and supports atomic overwrite updates", function()
        local sample_html = table.concat({
            "<!DOCTYPE html><html><body>",
            '<div class="law-reg-content">',
            '<div class="h3 char-2">第 一 章 總則</div>',
            '<div class="row"><div class="col-no">第 1 條</div><div class="col-data"><div class="law-article">',
            '<div class="line-0000">初版條文。</div></div></div></div>',
            "</div></body></html>",
        }, "\n")
        local updated_html = sample_html:gsub("初版條文", "新版條文")
        local dest = helper.TMP_ROOT .. "/moj_test.html"

        Http.setDownloadHandler(function(__, part_path)
            helper.writeFile(part_path, sample_html)
            return true, nil, 200
        end)
        local book = { pcode = "A0000001", title = "測試法", display_title = "測試法", law_category = "憲法" }
        local p1, err1 = MojLaw:saveBook(book, dest, dest .. ".part")
        assert.is_nil(err1)
        assert.equals(dest, p1)
        assert.matches("初版條文", readFile(dest))
        assert.is_false(fileExists(dest .. ".raw.tmp"))
        assert.is_false(fileExists(dest .. ".raw.tmp.part"))

        -- 模擬更新失敗：保留舊檔且暫存檔已清除
        Http.setDownloadHandler(function()
            return false, "offline", 500
        end)
        local pf, errf = MojLaw:saveBook(book, dest, dest .. ".part", { overwrite = true })
        assert.is_nil(pf)
        assert.is_not_nil(errf)
        assert.matches("初版條文", readFile(dest))
        assert.is_false(fileExists(dest .. ".raw.tmp"))
        assert.is_false(fileExists(dest .. ".raw.tmp.part"))

        -- 模擬更新成功：原子覆蓋舊檔
        Http.setDownloadHandler(function(__, part_path)
            helper.writeFile(part_path, updated_html)
            return true, nil, 200
        end)
        local p2, err2 = MojLaw:saveBook(book, dest, dest .. ".part", { overwrite = true })
        Http.setDownloadHandler(nil)
        assert.is_nil(err2)
        assert.equals(dest, p2)
        assert.matches("新版條文", readFile(dest))
        assert.is_false(fileExists(dest .. ".raw.tmp"))
    end)

    it("checks local availability in needsOnline without throwing on missing helpers", function()
        assert.is_false(MojLaw:needsOnline(nil))
        assert.is_false(MojLaw:needsOnline("moj:core"))
        assert.is_false(MojLaw:needsOnline("moj:orders"))
        assert.is_true(MojLaw:needsOnline("moj:order:orders_missing_xyz.json"))
    end)
end)
