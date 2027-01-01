local helper = require("spec.helper")

local SAMPLE_V2_JSON = [[
{
  "success": true,
  "result": {
    "datasetId": 175492,
    "title": "中央銀行年報",
    "description": "<p>歷年中央銀行年報全文。</p>",
    "cost": "free",
    "license": "1",
    "modifiedDate": "2026-03-02 10:12:03",
    "distribution": [
      {
        "resourceDescription": "2025年中央銀行年報.pdf",
        "resourceFormat": "PDF",
        "resourceQualityCheckTime": "2026-03-02 10:12:03",
        "resourceDownloadUrl": "https://www.cbc.gov.tw/dl-2025.pdf"
      },
      {
        "resourceDescription": "年報摘要網頁",
        "resourceFormat": "HTML",
        "resourceDownloadUrl": "https://www.cbc.gov.tw/summary.html"
      },
      {
        "resourceDescription": "統計表 CSV",
        "resourceFormat": "CSV",
        "resourceDownloadUrl": "https://www.cbc.gov.tw/stats.csv"
      }
    ]
  }
}
]]

local SAMPLE_DATASTORE_JSON = [=[
[
  {
    "success": true,
    "result": {
      "records": [
        {
          "Seq": 1,
          "DateListed": "20260929",
          "年度": "2023",
          "書名": "族語新聞：文化小辭典",
          "涵蓋族別": "阿美族篇",
          "篇章索引與起始頁": "歲時祭儀與生活智慧",
          "檔案格式": "PDF",
          "網址": "https://data.cip.gov.tw//Shared/DownloadFile.aspx?filno=abc123"
        },
        {
          "Seq": 2,
          "書名": "無效連結項目",
          "檔案格式": "PDF",
          "網址": "javascript:alert(1)"
        }
      ]
    }
  }
]
]=]

describe("DataGov (data.gov.tw)", function()
    local DataGov
    local Http
    local Settings

    before_each(function()
        helper.reset()
        DataGov = require("kaijuan.api.datagov")
        Http = require("kaijuan.util.http")
        Settings = require("kaijuan.settings.settings")
        Settings:reset()
        DataGov.clearCache()
        Http.setHandler(nil)
    end)

    after_each(function()
        Http.setHandler(nil)
        DataGov.clearCache()
        helper.cleanup()
    end)

    it("parses dataset v2 JSON with BOM, filters PDF/HTML only, and adds OGDL attribution", function()
        local bom_json = "\239\187\191" .. SAMPLE_V2_JSON
        local books, err, meta = DataGov.parseDatasetV2(bom_json, {
            key = "cbc_report",
            agency = "中央銀行",
        })
        assert.is_nil(err)
        assert.equals(2, #books)
        assert.equals("1", meta.license)
        assert.equals("free", meta.cost)

        assert.equals("2025年中央銀行年報", books[1].display_title)
        assert.equals("中央銀行", books[1].authors)
        assert.equals("pdf", books[1].file_type)
        assert.equals("2026", books[1].year)
        assert.matches("政府資料開放平臺", books[1].description)
        assert.matches("中央銀行", books[1].description)
        assert.matches("政府資料開放授權條款－第1版", books[1].description)
        assert.matches("https://data.gov.tw/license", books[1].description)

        assert.equals("html", books[2].file_type)
        assert.equals("https://www.cbc.gov.tw/summary.html", books[2].download_url)

        local bad_books, bad_err = DataGov.parseDatasetV2("{broken json", {})
        assert.is_nil(bad_books)
        assert.matches("無法解析", bad_err)
    end)

    it("parses datastore JSON, normalizes double slashes, and skips unsafe URLs", function()
        local books, err = DataGov.parseDatastoreJson(SAMPLE_DATASTORE_JSON, {
            key = "cip_dict",
            title = "族語新聞：文化小辭典",
            agency = "原住民族委員會",
        })
        assert.is_nil(err)
        assert.equals(1, #books)
        assert.equals("族語新聞：文化小辭典 - 阿美族篇", books[1].display_title)
        assert.equals("原住民族委員會", books[1].authors)
        assert.equals("2023", books[1].year)
        assert.equals("pdf", books[1].file_type)
        assert.equals("https://data.cip.gov.tw/Shared/DownloadFile.aspx?filno=abc123", books[1].download_url)
        assert.matches("政府資料開放授權條款－第1版", books[1].description)
    end)

    it("supports offline category browse, cached preset browse, and resolveDownload options", function()
        assert.is_false(DataGov:needsOnline(nil))
        assert.is_false(DataGov:needsOnline("datagov:cat:whitepapers"))
        assert.is_true(DataGov:needsOnline("datagov:preset:cbc_report"))

        local root, root_err = DataGov:browse(nil)
        assert.is_nil(root_err)
        assert.equals(7, #root.folders)
        assert.equals("datagov:cat:heritage", root.folders[1].url)
        assert.equals("datagov:cat:museums", root.folders[2].url)
        assert.equals("datagov:cat:nature", root.folders[3].url)
        assert.equals("datagov:cat:indigenous_local", root.folders[4].url)
        assert.equals("datagov:cat:policy", root.folders[5].url)
        assert.equals("datagov:explore", root.folders[6].url)
        assert.equals("datagov:taipei_pub", root.folders[7].url)

        -- 舊版分類 ID 向下相容對照
        local heritage_legacy = assert(DataGov:browse("datagov:cat:culture"))
        assert.equals(9, #heritage_legacy.folders)
        local nature_legacy = assert(DataGov:browse("datagov:cat:science"))
        assert.equals(6, #nature_legacy.folders)

        local cat_data, cat_err = DataGov:browse("datagov:cat:policy")
        assert.is_nil(cat_err)
        assert.equals(6, #cat_data.folders)

        local calls = 0
        Http.setHandler(function(url)
            calls = calls + 1
            assert.equals("https://data.gov.tw/api/v2/rest/dataset/175492", url)
            return SAMPLE_V2_JSON, nil, 200, url
        end)

        local list1, err1 = DataGov:browse("datagov:preset:cbc_report")
        assert.is_nil(err1)
        assert.equals(2, #list1.books)
        assert.equals(1, calls)

        -- 第二次命中記憶體快取
        local list2, err2 = DataGov:browse("datagov:preset:cbc_report")
        assert.is_nil(err2)
        assert.equals(2, #list2.books)
        assert.equals(1, calls)

        local dl_url, dl_err, dl_opts = DataGov:resolveDownload(list1.books[1])
        assert.is_nil(dl_err)
        assert.equals("https://www.cbc.gov.tw/dl-2025.pdf", dl_url)
        assert.is_true(dl_opts.detect_extension)
        assert.is_true(dl_opts.allow_html)
        assert.equals("pdf", dl_opts.file_type)
    end)

    it("validates cost, license, and PDF/HTML resources in discover()", function()
        local responses = {
            ["https://data.gov.tw/api/v2/rest/dataset/175492"] = SAMPLE_V2_JSON,
            ["https://data.gov.tw/api/v2/rest/dataset/999001"] = [[
                {"success":true,"result":{"datasetId":999001,"title":"收費資料",
                "cost":"fee","license":"1","distribution":[]}}
            ]],
            ["https://data.gov.tw/api/v2/rest/dataset/999002"] = [[
                {"success":true,"result":{"datasetId":999002,"title":"非OGDL資料",
                "cost":"free","license":"2","distribution":[]}}
            ]],
            ["https://data.gov.tw/api/v2/rest/dataset/999003"] = [[
                {"success":true,"result":{"datasetId":999003,"title":"只有CSV","cost":"free","license":"1",
                "distribution":[{"resourceFormat":"CSV","resourceDownloadUrl":"https://example.test/a.csv"}]}}
            ]],
        }
        Http.setHandler(function(url)
            local body = responses[url]
            if body then
                return body, nil, 200, url
            end
            return nil, "HTTP 404", 404, url
        end)

        local found, err = DataGov.discover("https://data.gov.tw/dataset/175492")
        assert.is_nil(err)
        assert.equals("ds_175492", found.id)
        assert.equals("中央銀行年報", found.title)
        assert.equals("dataset_v2", found.kind)

        local paid, paid_err = DataGov.discover("999001")
        assert.is_nil(paid)
        assert.matches("免費", paid_err)

        local lic, lic_err = DataGov.discover("999002")
        assert.is_nil(lic)
        assert.matches("政府資料開放授權條款", lic_err)

        local nocsv, nocsv_err = DataGov.discover("999003")
        assert.is_nil(nocsv)
        assert.matches("PDF 或 HTML", nocsv_err)

        -- 加入自訂資料集後會出現在頂層「我的收藏與自訂」分類
        assert.is_not_nil(Settings:addDataGovDataset(found))
        local root = DataGov:browse(nil)
        assert.equals(8, #root.folders)
        assert.equals("datagov:cat:custom", root.folders[8].url)

        local custom_cat = DataGov:browse("datagov:cat:custom")
        assert.equals(1, #custom_cat.folders)
        assert.equals("datagov:custom:ds_175492", custom_cat.folders[1].url)
    end)

    it("searches matching curated datasets via search()", function()
        Http.setHandler(function(url)
            if url == "https://data.gov.tw/api/v2/rest/dataset/175492" then
                return SAMPLE_V2_JSON, nil, 200, url
            end
            return nil, "not expected", 404, url
        end)

        local results, err = DataGov:search("中央銀行", 1)
        assert.is_nil(err)
        assert.equals(2, #results)
        assert.equals("2025年中央銀行年報", results[1].display_title)

        local page2 = DataGov:search("中央銀行", 2)
        assert.same({}, page2)
    end)

    it("parses article JSON into HTML books with anthology, desription typo, and HTML escaping", function()
        local nmns_json = [[
        [
          {
            "藏品名稱": "雲豹",
            "館號": "MAM011285",
            "類別": "鳥獸",
            "藏品簡述": "來自阿里山的 <台灣> 雲豹標本",
            "學名": "Neofelis nebulosa",
            "藏品故事": "第一段故事。\n\n第二段故事 & 補充。",
            "照片URL": "https://digicoll.nmns.edu.tw/clouded-leopard"
          },
          {
            "藏品名稱": "黑熊",
            "館號": "MAM011286",
            "類別": "鳥獸",
            "藏品簡述": "台灣黑熊標本紀錄",
            "藏品故事": "珍貴的生態歷史。"
          }
        ]
        ]]
        local books, err = DataGov.parseArticleJson(nmns_json, {
            key = "nmns_zoology",
            title = "科博館 · 動物學標本館藏故事",
            agency = "國立自然科學博物館",
            anthology = true,
            fields = {
                title = { "藏品名稱" },
                meta = { "類別", "學名", "館號" },
                body = { "藏品簡述", "藏品故事" },
                ref_url = { "照片URL" },
            },
        })
        assert.is_nil(err)
        -- 1 本合訂本 + 2 篇單篇
        assert.equals(3, #books)
        assert.is_true(books[1].is_local_html)
        assert.equals("html", books[1].file_type)
        assert.matches("整輯合訂本", books[1].display_title)
        assert.equals(2, #books[1].anthology_entries)
        assert.equals("雲豹", books[2].display_title)

        -- 驗證合訂本 HTML 含目錄錨點、OGDL 顯名、跳脫字元且不寫死 px 字級
        local bundle_html = assert(DataGov.renderArticleHtml(books[1]))
        assert.matches('href="#ch%-1"', bundle_html)
        assert.matches('id="ch%-2"', bundle_html)
        assert.matches("&amp;", bundle_html)
        assert.matches("政府資料開放授權條款－第1版", bundle_html)
        assert.is_nil(bundle_html:find("font%-size:%s*%d+px"))

        -- 驗證 renderArticleHtml 對原始段落中的 < > & " 進行跳脫
        local escaped_html = assert(DataGov.renderArticleHtml {
            title = "跳脫測試 <A>",
            authors = "測試機關",
            article_paragraphs = { "含 <script>alert(1)</script> 與 & \"引號\"" },
        })
        assert.matches("&lt;A&gt;", escaped_html)
        assert.matches("&lt;script&gt;alert%(1%)&lt;/script&gt;", escaped_html)
        assert.matches("&amp; &quot;引號&quot;", escaped_html)

        -- 驗證 saveBook 落盤存檔
        local dest = helper.TMP_ROOT .. "/nmns_story.html"
        local saved_path, save_err = DataGov:saveBook(books[2], dest, dest .. ".part")
        assert.is_nil(save_err)
        assert.equals(dest, saved_path)
        local fh = assert(io.open(saved_path, "rb"))
        local content = fh:read("*a")
        fh:close()
        assert.matches("<h1>雲豹</h1>", content)
        assert.matches("國立自然科學博物館", content)

        -- 驗證客委會拼字錯誤欄位 desription
        local hakka_json = [[
        [
          {
            "name": "沙龍1",
            "title": "客家唱作中的現代自我對話",
            "Date": "2023-05-01",
            "place": "臺北",
            "desription": "深度評論內文。"
          }
        ]
        ]]
        local hakka_books = assert(DataGov.parseArticleJson(hakka_json, {
            key = "hakka_salon",
            title = "客家文藝沙龍",
            agency = "客家委員會",
            anthology = true,
            fields = {
                title = { "title", "name" },
                subtitle = { "name" },
                date = { "Date" },
                meta = { "place" },
                body = { "sub_title", "desription", "description" },
            },
        }))
        -- 僅 1 篇時不產生合訂本
        assert.equals(1, #hakka_books)
        assert.equals("深度評論內文。", hakka_books[1].article_paragraphs[1])
        assert.equals("2023", hakka_books[1].year)

        -- 驗證故宮展覽（anthology = false 不產生合訂本）
        local npm_json = [[
        [
          { "title": "展一", "time": "2026-04-21 ~ 2026-07-05", "description": "導覽一。" },
          { "title": "展二", "time": "2025-01-01 ~ 2025-03-01", "description": "導覽二。" }
        ]
        ]]
        local npm_books = assert(DataGov.parseArticleJson(npm_json, {
            key = "npm_exhibitions",
            title = "故宮北部院區展覽回顧",
            agency = "國立故宮博物院",
            anthology = false,
            fields = {
                title = { "title" },
                date = { "time" },
                body = { "description" },
            },
        }))
        assert.equals(2, #npm_books)
        assert.equals("展一", npm_books[1].display_title)
    end)

    it("parses WRA column h3/author labels, BOCH landscape fields, and discovers article JSON URLs", function()
        local wra_json = [[
        [
          {
            "author": "李三畏",
            "date": "2020-05-10",
            "title": "生態工法案例",
            "content": "<p>前言。</p><h3>一、基本理念</h3><p>尊重自然。</p>"
          }
        ]
        ]]
        local wra_books = assert(DataGov.parseArticleJson(wra_json, {
            key = "wra_river_column",
            title = "河川復育達人專欄",
            agency = "經濟部水利署",
            anthology = false,
            fields = {
                title = { "title" },
                date = { "date" },
                meta = { "author" },
                body = { "content" },
            },
        }))
        assert.equals(1, #wra_books)
        assert.same({ "前言。", "一、基本理念", "尊重自然。" }, wra_books[1].article_paragraphs)
        local wra_html = assert(DataGov.renderArticleHtml(wra_books[1]))
        assert.matches("作者：李三畏", wra_html)

        local boch_json = [[
        [
          {
            "caseName": "阿里山林業暨鐵道文化景觀",
            "assetsClassifyName": "重要文化景觀",
            "govInstitutionName": "文化部",
            "briefDescribe": "規劃始於 1904 年。",
            "feature": "影響嘉義林業發展脈絡。",
            "caseUrl": "http://nchdb.boch.gov.tw/assets/20110216000001"
          }
        ]
        ]]
        local boch_books = assert(DataGov.parseArticleJson(boch_json, {
            key = "boch_landscape",
            title = "臺灣文化景觀導覽",
            agency = "文化部文化資產局",
            fields = {
                title = { "caseName" },
                meta = { "assetsClassifyName", "govInstitutionName" },
                body = { "briefDescribe", "feature" },
                ref_url = { "caseUrl" },
            },
        }))
        assert.equals(1, #boch_books)
        assert.same({ "規劃始於 1904 年。", "影響嘉義林業發展脈絡。" }, boch_books[1].article_paragraphs)
        local boch_html = assert(DataGov.renderArticleHtml(boch_books[1]))
        assert.matches("類別：重要文化景觀", boch_html)
        assert.matches("主管機關：文化部", boch_html)

        -- discover() 支援直接加入純文字文章型 JSON 網址
        Http.setHandler(function(url)
            if url == "https://example.test/articles.json" then
                return wra_json, nil, 200, url
            end
            return nil, "404", 404, url
        end)
        local found, err = DataGov.discover("https://example.test/articles.json")
        assert.is_nil(err)
        assert.equals("article_json", found.kind)
    end)

    it("supports BOCH oral/archaeology fields and datastore default_format fallback", function()
        local oral_json = [[
        [
          {
            "caseName": "泰雅族口述傳統",
            "assetsClassifyName": "重要口述傳統",
            "govInstitutionName": "臺中市政府",
            "recorder": "廖英助",
            "historyDevelopment": "世代吟唱傳承。",
            "ceremonyFeature": "族語即興吟唱。"
          },
          {
            "caseName": "阿美族口述傳統",
            "assetsClassifyName": "重要口述傳統",
            "govInstitutionName": "花蓮縣政府",
            "historyDevelopment": "部落遷移史詩。"
          }
        ]
        ]]
        local oral_books = assert(DataGov.parseArticleJson(oral_json, {
            key = "boch_oral",
            title = "臺灣口述傳統",
            agency = "文化部文化資產局",
            anthology = true,
            fields = {
                title = { "caseName" },
                meta = { "assetsClassifyName", "govInstitutionName", "recorder" },
                body = { "historyDevelopment", "ceremonyFeature" },
            },
        }))
        -- 1 本合訂本 + 2 篇
        assert.equals(3, #oral_books)
        local oral_html = assert(DataGov.renderArticleHtml(oral_books[2]))
        assert.matches("保存者／記錄者：廖英助", oral_html)

        local arch_json = [[
        [
          {
            "caseName": "南關里東遺址",
            "assetsClassifyName": "考古遺址",
            "govInstitutionName": "臺南市政府",
            "cultralMean": "保存牛稠子文化完整地層。"
          }
        ]
        ]]
        local arch_books = assert(DataGov.parseArticleJson(arch_json, {
            key = "boch_archaeology",
            title = "臺灣考古遺址導覽",
            agency = "文化部文化資產局",
            fields = {
                title = { "caseName" },
                meta = { "assetsClassifyName", "govInstitutionName" },
                body = { "cultralMean", "pastHistory" },
            },
        }))
        assert.equals(1, #arch_books)
        assert.same({ "保存牛稠子文化完整地層。" }, arch_books[1].article_paragraphs)

        -- 驗證原民會專書缺少「檔案格式」欄位時使用 default_format = "pdf"
        local cip_json = [[
        [
          {
            "success": true,
            "result": {
              "records": [
                {
                  "名稱": "太平洋諸島百科事典",
                  "資料年度_西元年": "2024",
                  "描述": "南島民族與太平洋文化研究。",
                  "網址": "https://data.cip.gov.tw//Shared/DownloadFile.aspx?filno=pacific1"
                }
              ]
            }
          }
        ]
        ]]
        local cip_books = assert(DataGov.parseDatastoreJson(cip_json, {
            key = "cip_pacific",
            title = "太平洋諸島百科事典",
            agency = "原住民族委員會",
            default_format = "pdf",
            fields = {
                title = { "名稱" },
                date = { "資料年度_西元年" },
                summary = { "描述" },
                url = { "網址" },
            },
        }))
        assert.equals(1, #cip_books)
        assert.equals("pdf", cip_books[1].file_type)
        assert.equals("2024", cip_books[1].year)
        assert.equals("https://data.cip.gov.tw/Shared/DownloadFile.aspx?filno=pacific1", cip_books[1].download_url)
    end)

    it("loads remote index JSON with local fallback, groups explore categories, and attaches bookmark_entry", function()
        local sample_index = [[
        {
          "schema_version": 1,
          "generated_at": "2026-12-27T00:00:00Z",
          "license": "OGDL-TW-1.0",
          "total": 2,
          "items": [
            {
              "id": 175401,
              "t": "金融穩定報告",
              "a": "中央銀行",
              "c": "policy",
              "n": 20,
              "u": "2026-08-03",
              "s": "歷年金融穩定報告 PDF"
            },
            {
              "id": 176453,
              "t": "旅行舊時光金山萬里老故事漫遊",
              "a": "交通部觀光署",
              "c": "culture_travel",
              "n": 1,
              "u": "2026-05-01",
              "s": "北海岸旅遊導覽手冊"
            }
          ]
        }
        ]]
        Http.setHandler(function(url)
            if url == DataGov.INDEX_URL then
                return sample_index, nil, 200, url
            elseif url == "https://data.gov.tw/api/v2/rest/dataset/175492" then
                return SAMPLE_V2_JSON, nil, 200, url
            end
            return nil, "offline", nil, url
        end)

        assert.is_false(DataGov:needsOnline("datagov:explore"))
        assert.is_false(DataGov:needsOnline("datagov:explore:recent"))
        assert.is_false(DataGov:needsOnline("datagov:explore:policy_annual"))
        assert.is_false(DataGov:needsOnline("datagov:explore:all"))

        -- 第 1 個為最近更新，舊版 policy 應自動對應至 policy_annual，最末附全部資料集入口
        local explore, exp_err = DataGov:browse("datagov:explore")
        assert.is_nil(exp_err)
        assert.equals(4, #explore.folders)
        assert.equals("datagov:explore:recent", explore.folders[1].url)
        assert.equals("datagov:explore:culture_travel", explore.folders[2].url)
        assert.equals("datagov:explore:policy_annual", explore.folders[3].url)
        assert.equals("datagov:explore:all", explore.folders[4].url)

        -- 最近更新依 updated 由新到舊排序
        local recent_list, r_err = DataGov:browse("datagov:explore:recent")
        assert.is_nil(r_err)
        assert.equals(2, #recent_list.folders)
        assert.equals("datagov:index:175401", recent_list.folders[1].url)
        assert.equals("datagov:index:176453", recent_list.folders[2].url)

        local policy_list, p_err = DataGov:browse("datagov:explore:policy_annual")
        assert.is_nil(p_err)
        assert.equals(1, #policy_list.folders)
        assert.equals("金融穩定報告", policy_list.folders[1].title)
        assert.equals("datagov:index:175401", policy_list.folders[1].url)

        local all_list, all_err = DataGov:browse("datagov:explore:all")
        assert.is_nil(all_err)
        assert.equals(2, #all_list.folders)

        local bad_cat, bad_err = DataGov:browse("datagov:explore:unknown_cat")
        assert.is_nil(bad_cat)
        assert.is_not_nil(bad_err)

        -- 點入索引項目會附上 bookmark_entry 供一鍵收藏
        local ds, ds_err = DataGov:browse("datagov:index:175492")
        assert.is_nil(ds_err)
        assert.equals(2, #ds.books)
        assert.is_not_nil(ds.bookmark_entry)
        assert.equals("ds_175492", ds.bookmark_entry.id)

        -- 線上索引失敗時會優雅降級讀取 repo 內建的 data/datagov_index.json（最近更新 + 主題分類 + 全部）
        DataGov.clearCache()
        Http.setHandler(function(url)
            return nil, "無法連線至伺服器", nil, url
        end)
        local fallback, fb_err = DataGov.loadIndex()
        assert.is_nil(fb_err)
        assert(#fallback > 150, "expected local fallback data/datagov_index.json to have >150 entries")
        local local_explore, le_err = DataGov:browse("datagov:explore")
        assert.is_nil(le_err)
        assert.equals(9, #local_explore.folders)
        assert.equals("datagov:explore:recent", local_explore.folders[1].url)
        assert.equals("datagov:explore:all", local_explore.folders[9].url)
        local local_recent, lr_err = DataGov:browse("datagov:explore:recent")
        assert.is_nil(lr_err)
        assert(#local_recent.folders <= 30)
        assert(#local_recent.folders > 0)
    end)

    it("searches exploration index offline via DataGov:search and MultiSearch without extra HTTP calls", function()
        local calls = 0
        Http.setHandler(function(url)
            calls = calls + 1
            return nil, "offline", nil, url
        end)
        local books, err, next_page, folders = DataGov:search("白海豚", 1)
        assert.is_nil(err)
        assert.is_nil(next_page)
        assert.equals(0, calls)
        assert.is_table(books)
        assert.is_table(folders)
        assert(#folders > 0, "expected at least one exploration index match for 白海豚")
        assert.equals("datagov", folders[1].source_id)
        assert.matches("^datagov:index:%d+$", folders[1].url)

        local MultiSearch = require("kaijuan.api.multisearch")
        local res = MultiSearch.search("白海豚", { sources = { "datagov" }, expand_zh = false })
        assert.equals(0, calls)
        assert(#res.folders > 0)
        assert.equals("datagov", res.folders[1].source_id)
    end)

    it("browses BOCH national and nested city groups, parses asset types, and filters cleanly", function()
        assert.is_false(DataGov:needsOnline("datagov:group:boch_monuments"))
        assert.is_false(DataGov:needsOnline("datagov:group:boch_monuments_north"))

        local grp, grp_err = DataGov:browse("datagov:group:boch_monuments")
        assert.is_nil(grp_err)
        assert.equals(6, #grp.folders)
        assert.equals("datagov:preset:boch_monuments_national", grp.folders[1].url)
        assert.matches("112", grp.folders[1].title)
        assert.equals("datagov:group:boch_monuments_north", grp.folders[2].url)

        local north_grp, ng_err = DataGov:browse("datagov:group:boch_monuments_north")
        assert.is_nil(ng_err)
        assert.equals(6, #north_grp.folders)
        assert.equals("datagov:preset:boch_monuments_taipei", north_grp.folders[1].url)
        assert.matches("211", north_grp.folders[1].title)

        -- 民俗典藏改為重要民俗 + 5 大區域分檔（離線可用）
        assert.is_false(DataGov:needsOnline("datagov:group:boch_folklore"))
        local folk_grp, fg_err = DataGov:browse("datagov:group:boch_folklore")
        assert.is_nil(fg_err)
        assert.equals(6, #folk_grp.folders)
        assert.equals("datagov:preset:boch_folklore_important", folk_grp.folders[1].url)
        assert.matches("24", folk_grp.folders[1].title)

        local slim_json = [[
        [
          {
            "t": "臺北府城北門",
            "c": "國定古蹟 · 城郭",
            "g": "臺北市政府",
            "b": "清光緒年間建置，承恩門為僅存閩南式城門。\n\n保留原始磚石構造。",
            "u": "https://nchdb.boch.gov.tw/assets/overview/monument/19831228000001"
          }
        ]
        ]]
        Http.setHandler(function(url)
            if url == DataGov.BOCH_BASE_URL .. "monuments_taipei.json" then
                return slim_json, nil, 200, url
            end
            return nil, "offline", nil, url
        end)

        local taipei, t_err = DataGov:browse("datagov:preset:boch_monuments_taipei")
        assert.is_nil(t_err)
        assert.equals(1, #taipei.books)
        assert.matches("國定古蹟 · 城郭", taipei.books[1].description)

        local BrowserView = require("kaijuan.ui.browserview")
        local filtered = BrowserView.filterShelfItems({ books = taipei.books }, "城郭")
        assert.equals(1, #filtered.books)

        local html = assert(DataGov.renderArticleHtml(taipei.books[1]))
        assert.matches("類別：國定古蹟 · 城郭", html)
        assert.matches("主管機關：臺北市政府", html)
        assert.matches("政府資料開放授權條款－第1版", html)

        -- 搜尋「古蹟」會回傳區域分組資料夾而不報錯
        local books, s_err, __, folders = DataGov:search("古蹟", 1)
        assert.is_nil(s_err)
        assert.is_table(books)
        assert.is_table(folders)
        local found_group = false
        for __, f in ipairs(folders) do
            if f.url == "datagov:group:boch_monuments" then
                found_group = true
                break
            end
        end
        assert.is_true(found_group)
    end)

    it("supports subgroups for crafts/performing/museums/fishery and filter_chips for monuments", function()
        -- 1. 傳統工藝（16 筆以觸發子分類）：含重要傳統工藝與編織／木作
        local crafts = {}
        for i = 1, 16 do
            local cls = (i <= 2) and "重要傳統工藝 · 編織" or ((i <= 10) and "傳統工藝 · 編織" or "傳統工藝 · 木作")
            table.insert(
                crafts,
                string.format('{"t":"工藝%d","c":"%s","g":"文化部","b":"工藝歷史與技法介紹。"}', i, cls)
            )
        end
        -- 2. 傳統表演藝術：含 assetsTypes 陣列物件
        local perf = {}
        for i = 1, 16 do
            local cls = (i == 1) and "重要傳統表演藝術" or "傳統表演藝術"
            local tname = (i <= 8) and "戲曲" or "音樂"
            table.insert(
                perf,
                string.format(
                    '{"caseName":"表演%d","assetsClassifyName":"%s",'
                        .. '"assetsTypes":[{"code":"B1","name":"%s"}],'
                        .. '"govInstitutionName":"文化部","historyDevelopment":"源流發展說明。"}',
                    i,
                    cls,
                    tname
                )
            )
        end
        -- 3. 故宮、科工館、水產
        local npm = {}
        for i = 1, 16 do
            local t = (i <= 5) and "2026-01-01 ~ 2026-03-01" or "2018-01-01 ~ 2018-03-01"
            table.insert(npm, string.format('{"title":"故宮展%d","time":"%s","description":"展覽導覽。"}', i, t))
        end
        local nstm = {}
        for i = 1, 16 do
            local cat = (i <= 3) and "常設展" or "特展"
            table.insert(
                nstm,
                string.format(
                    '{"ExhibitionName":"科工展%d","Category":"%s",'
                        .. '"ExhibitionStartTime":"2023-05-01","Content":"展示說明。"}',
                    i,
                    cat
                )
            )
        end
        local moa = {}
        for i = 1, 16 do
            local ttl = (i <= 8) and ("蝦類養殖問題" .. i) or ("魚病防治" .. i)
            table.insert(moa, string.format('{"title":"%s","description":"問答內容。"}', ttl))
        end
        -- 4. 臺北市古蹟（>= 12 筆產生 filter_chips）
        local taipei = {}
        for i = 1, 14 do
            local cls = (i <= 5) and "直轄市定古蹟 · 寺廟" or "直轄市定古蹟 · 宅第"
            table.insert(
                taipei,
                string.format('{"t":"古蹟%d","c":"%s","g":"臺北市政府","b":"沿革。"}', i, cls)
            )
        end

        local function jsonArr(list)
            return "[" .. table.concat(list, ",") .. "]"
        end
        local urls = {
            [DataGov.BOCH_BASE_URL .. "crafts.json"] = jsonArr(crafts),
            ["https://data.boch.gov.tw/opendata/v2/assetsCase/4.1.json"] = jsonArr(perf),
            ["https://odapi.npm.gov.tw/data/open/api/v1/exhibition/past.json"] = jsonArr(npm),
            ["https://www.nstm.gov.tw/Handlers/OpenDataHandler.ashx"
                .. "?ID=8d2ebef5-cf0e-44b7-ae63-513ba3805865&Type=5"] = jsonArr(nstm),
            ["https://data.moa.gov.tw/Service/OpenData/Tfrin.aspx?key=1200&IsTransData=1&UnitId=373"] =
                jsonArr(moa),
            [DataGov.BOCH_BASE_URL .. "monuments_taipei.json"] = jsonArr(taipei),
        }
        Http.setHandler(function(url)
            if urls[url] then
                return urls[url], nil, 200, url
            end
            return nil, "offline", nil, url
        end)

        -- 工藝子分類與快取免連網
        local crafts_root = assert(DataGov:browse("datagov:preset:boch_crafts"))
        assert(#crafts_root.folders >= 3)
        assert.is_false(DataGov:needsOnline("datagov:preset:boch_crafts:important"))
        local imp_crafts = assert(DataGov:browse("datagov:preset:boch_crafts:important"))
        assert.equals(2, #imp_crafts.books)
        local all_crafts = assert(DataGov:browse("datagov:preset:boch_crafts:all"))
        assert.equals(16, #all_crafts.books)

        -- 表演藝術 assetsTypes 陣列解析
        local perf_imp = assert(DataGov:browse("datagov:preset:boch_performing:important"))
        assert.equals(1, #perf_imp.books)
        assert.matches("門類：戲曲", perf_imp.books[1].description)

        -- 故宮／科工館／水產自動分組
        local npm_y25 = assert(DataGov:browse("datagov:preset:npm_exhibitions:y2025"))
        assert.equals(5, #npm_y25.books)
        local nstm_perm = assert(DataGov:browse("datagov:preset:nstm_exhibitions:permanent"))
        assert.equals(3, #nstm_perm.books)
        local moa_shrimp = assert(DataGov:browse("datagov:preset:moa_fishery_qa:shellfish"))
        assert.equals(8, #moa_shrimp.books)

        -- 古蹟 filter_chips 動態計算
        local tp = assert(DataGov:browse("datagov:preset:boch_monuments_taipei"))
        assert.is_table(tp.filter_chips)
        assert.equals("宅第", tp.filter_chips[1].label)
        assert.equals(9, tp.filter_chips[1].count)
        assert.equals("寺廟", tp.filter_chips[2].label)
        assert.equals(5, tp.filter_chips[2].count)
    end)

    it("renders E-Ink pure CSS cover page safe for both horizontal and vertical modes", function()
        local html, err = DataGov.renderArticleHtml {
            id = "BOCH-<101>",
            title = "臺北府城 <北門> & 承恩門",
            authors = "文化部文化資產局",
            article_source_title = "臺灣古蹟導覽",
            article_meta = { "類別：國定古蹟", "發布日期：2026-01-15" },
            article_paragraphs = { "正文第一段。" },
        }
        assert.is_nil(err)
        assert.is_nil(html:find("<svg", 1, true))
        assert.matches("%.cover%-page{[^}]*border:3px double #222", html)
        assert.matches("%.cover%-page{[^}]*padding:2em 1%.5em", html)
        assert.matches("%.cover%-page{[^}]*page%-break%-after:always", html)
        assert.matches("%.cover%-page{[^}]*break%-after:page", html)
        assert.is_nil(html:find("height:%s*%d+vh"))
        assert.is_nil(html:find("width:%s*%d+vw"))
        assert.matches('<div class="cover%-page">', html)
        assert.matches('<div class="cover%-category">臺灣政府書庫｜文化部文化資產局</div>', html)
        assert.matches('<div class="cover%-title">臺北府城 &lt;北門&gt; &amp; 承恩門</div>', html)
        assert.matches('<div class="cover%-meta">', html)
        assert.matches("編號：BOCH%-&lt;101&gt;", html)
        assert.matches("發布日期：2026%-01%-15", html)
        assert.matches("OGDL%-TW%-1%.0", html)

        -- 確認書封區內沒有 <h1>，且正文 <h1> 位於 .cover-page 之後
        local cover_start, cover_end = html:find('<div class="cover%-page">.-</div>%s*</div>')
        assert.is_not_nil(cover_start)
        assert.is_nil(html:sub(cover_start, cover_end):find("<h1", 1, true))
        local h1_pos = html:find("<h1>", 1, true)
        assert.is_not_nil(h1_pos)
        assert(h1_pos > cover_end)
    end)

    it("loads expanded topic categories with CC license badges and supports zh search", function()
        local sample_index = [[
        {
          "schema_version": 1,
          "generated_at": "2026-12-27T00:00:00Z",
          "license": "OGDL-TW-1.0",
          "total": 4,
          "items": [
            {
              "id": 9001,
              "t": "中老年慢性病照護手冊",
              "a": "衛生福利部國民健康署",
              "c": "medical_health",
              "n": 2,
              "u": "2026-06-01",
              "s": "慢性病衛教與照護指南"
            },
            {
              "id": 9002,
              "t": "故事南檢專刊",
              "a": "臺灣臺南地方檢察署",
              "c": "judicial_legislative",
              "n": 1,
              "u": "2026-05-01",
              "s": "檢察文化專題",
              "l": "CC BY-SA 4.0"
            },
            {
              "id": 9003,
              "t": "全球金融危機專輯",
              "a": "中央銀行",
              "c": "academic_science",
              "n": 1,
              "u": "2026-04-01",
              "s": "金融知識專書"
            },
            {
              "id": 9004,
              "t": "臺灣華文古籍選粹",
              "a": "國家圖書館",
              "c": "public_domain_heritage",
              "n": 3,
              "u": "2026-03-01",
              "s": "公領域文獻"
            }
          ]
        }
        ]]
        DataGov.clearCache()
        Http.setHandler(function(url)
            if url == DataGov.INDEX_URL then
                return sample_index, nil, 200, url
            end
            return nil, "offline", nil, url
        end)

        local root = assert(DataGov:browse("datagov:explore"))
        -- 4 筆分散於各可擴充主題（皆未達獨立門檻），自動併入 3 大均衡主分類（最近更新 + 3 主分類 + 全部 = 5）
        assert.equals(5, #root.folders)
        assert.equals("datagov:explore:culture_travel", root.folders[2].url)
        assert.matches("文化旅遊與地方故事（2）", root.folders[2].title)
        assert.equals("datagov:explore:policy_annual", root.folders[3].url)
        assert.matches("政策年報與財經專刊（1）", root.folders[3].title)
        assert.equals("datagov:explore:digital_life", root.folders[4].url)
        assert.matches("數位、健康與生活手冊（1）", root.folders[4].title)

        local cult = assert(DataGov:browse("datagov:explore:culture_travel"))
        assert.equals(2, #cult.folders)
        assert.matches("臺灣臺南地方檢察署", cult.folders[1].summary)
        assert.matches("CC BY%-SA 4%.0", cult.folders[1].summary)

        local MultiSearch = require("kaijuan.api.multisearch")
        local med_res = MultiSearch.search("国民健康署", {
            sources = { "datagov" },
            expand_zh = true,
        })
        assert.equals(1, #med_res.folders)
        assert.equals("中老年慢性病照護手冊", med_res.folders[1].title)

        local ac_res = MultiSearch.search("中央银行", {
            sources = { "datagov" },
            expand_zh = true,
        })
        assert.equals(1, #ac_res.folders)
        assert.equals("全球金融危機專輯", ac_res.folders[1].title)
    end)

    it("labels CC BY-NC entries with non-commercial reading notice on folder and book detail", function()
        local nc_index = [[
        {
          "schema_version": 1,
          "generated_at": "2026-12-28T00:00:00Z",
          "license": "OGDL-TW-1.0",
          "total": 1,
          "items": [
            {
              "id": 9955,
              "t": "非商業公開特刊",
              "a": "國立測試館",
              "c": "culture_travel",
              "n": 1,
              "u": "2026-12-28",
              "s": "測試簡介",
              "l": "CC BY-NC-ND 3.0"
            }
          ]
        }
        ]]
        local ds_json = [[
        {
          "success": true,
          "result": {
            "id": 9955,
            "title": "非商業公開特刊",
            "organization": "國立測試館",
            "cost": "免費",
            "license": "創用 CC 姓名標示-非商業性-禁止改作 3.0 臺灣 (CC BY-NC-ND 3.0)",
            "distribution": [
              {
                "resourceDescription": "特刊全文",
                "resourceFormat": "PDF",
                "resourceDownloadUrl": "https://example.gov.tw/nc.pdf"
              }
            ]
          }
        }
        ]]
        DataGov.clearCache()
        Http.setHandler(function(url)
            if url == DataGov.INDEX_URL then
                return nc_index, nil, 200, url
            elseif url:find("9955", 1, true) then
                return ds_json, nil, 200, url
            end
            return nil, "offline", nil, url
        end)

        local cult = assert(DataGov:browse("datagov:explore:culture_travel"))
        assert.matches("CC BY%-NC%-ND 3%.0", cult.folders[1].summary)
        assert.matches("限非商業", cult.folders[1].summary)

        local ds = assert(DataGov:browse("datagov:index:9955"))
        assert.equals(1, #ds.books)
        assert.matches("授權代碼：CC BY%-NC%-ND 3%.0", ds.books[1].description)
        assert.matches("僅供個人非商業閱讀使用", ds.books[1].description)
    end)

    it("includes curated cultural and literary presets (mjac_long_road, cip_literature, cip_pale_scars)", function()
        local museums = assert(DataGov:browse("datagov:cat:museums"))
        local has_long_road = false
        for __, f in ipairs(museums.folders) do
            if f.url == "datagov:preset:mjac_long_road" then
                has_long_road = true
                break
            end
        end
        assert.is_true(has_long_road)

        local indigenous = assert(DataGov:browse("datagov:cat:indigenous_local"))
        local has_lit = false
        local has_scars = false
        for __, f in ipairs(indigenous.folders) do
            if f.url == "datagov:preset:cip_literature" then
                has_lit = true
            elseif f.url == "datagov:preset:cip_pale_scars" then
                has_scars = true
            end
        end
        assert.is_true(has_lit)
        assert.is_true(has_scars)

        local long_road_json = [[
        [
          {"類別":"長路-小說文藝創作合輯","次分類":"上冊","提供形式":"PDF","相關網址":"https://www.mjac.moj.gov.tw/media/28231/541610532119.pdf?mediaDL=true"},
          {"類別":"長路-小說文藝創作合輯","次分類":"下冊","提供形式":"PDF","相關網址":"https://www.mjac.moj.gov.tw/media/28232/541610532120.pdf?mediaDL=true"}
        ]
        ]]
        local lr_books, lr_err = DataGov.parseDatastoreJson(long_road_json, {
            key = "mjac_long_road",
            title = "小說文藝創作合輯〈長路〉",
            agency = "法務部矯正署",
            fields = {
                title = { "類別" },
                subtitle = { "次分類" },
                format = { "提供形式" },
                url = { "相關網址" },
            },
        })
        assert.is_nil(lr_err)
        assert.equals(2, #lr_books)
        assert.matches("上冊", lr_books[1].title)
        assert.matches("下冊", lr_books[2].title)
        assert.equals("pdf", lr_books[1].file_type)

        local cip_lit_json = [[
        [{"success":true,"result":{"records":[
          {"Seq":1,"DateListed":"20260911","西元年":"2020","月份":"12","名稱":"原住民族文獻第9輯","描述":"田野調查專題。","網址":"https://data.cip.gov.tw//Shared/DownloadFile.aspx?filno=62cfff9a-7b58-4f67-8a70-5621ab658869"}
        ]}}]
        ]]
        local lit_books, lit_err = DataGov.parseDatastoreJson(cip_lit_json, {
            key = "cip_literature",
            title = "原住民族文獻（第 9～14 輯）",
            agency = "原住民族委員會",
            default_format = "pdf",
            fields = {
                title = { "名稱" },
                date = { "西元年", "DateListed" },
                summary = { "描述" },
                url = { "網址" },
            },
        })
        assert.is_nil(lit_err)
        assert.equals(1, #lit_books)
        assert.equals("pdf", lit_books[1].file_type)
        assert.equals("2020", lit_books[1].year)
        assert.equals(
            "https://data.cip.gov.tw/Shared/DownloadFile.aspx?filno=62cfff9a-7b58-4f67-8a70-5621ab658869",
            lit_books[1].download_url
        )

        local cip_scars_json = [[
        [{"success":true,"result":{"records":[
          {"Seq":1,"DateListed":"20260914","名稱":"蒼白的傷痕 一一四年原住民族政治受難者口述歷史影像小說改編","資料年度_西元年":"2026","描述":"口述歷史轉譯。","網址":"https://data.cip.gov.tw//Shared/DownloadFile.aspx?filno=2bf9c8f2-d403-45e7-8a25-65516584addf"}
        ]}}]
        ]]
        local scar_books, scar_err = DataGov.parseDatastoreJson(cip_scars_json, {
            key = "cip_pale_scars",
            title = "蒼白的傷痕：原民政治受難者口述歷史小說",
            agency = "原住民族委員會",
            default_format = "pdf",
            fields = {
                title = { "名稱" },
                date = { "資料年度_西元年", "DateListed" },
                summary = { "描述" },
                url = { "網址" },
            },
        })
        assert.is_nil(scar_err)
        assert.equals(1, #scar_books)
        assert.equals("pdf", scar_books[1].file_type)
        assert.equals("2026", scar_books[1].year)
        assert.equals(
            "https://data.cip.gov.tw/Shared/DownloadFile.aspx?filno=2bf9c8f2-d403-45e7-8a25-65516584addf",
            scar_books[1].download_url
        )
    end)
end)
