local helper = require("spec.helper")

describe("Settings", function()
    local Settings

    before_each(function()
        helper.reset()
        Settings = require("kaijuan.settings.settings")
        Settings:reset()
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("provides sensible defaults for Chinese legal ebook plugin", function()
        assert.equals("zh-hant", Settings:getScript())
        assert.is_true(Settings:getExpandZhSearch())
        assert.same({ "epub", "mobi", "pdf", "txt" }, Settings:getPreferredFileTypes())
        assert.same(
            {
                "epubtw",
                "wikisource",
                "gutenberg",
                "archive",
                "datagov",
                "moj_law",
                "moex",
                "openmuseum",
                "tcmb",
                "scriptures",
            },
            Settings:getEnabledSources()
        )
        assert.same({}, Settings:getLibraries())
        assert.same({}, Settings:getDataGovDatasets())
    end)

    it("validates and persists updated settings", function()
        Settings:setScript("zh-hans")
        assert.equals("zh-hans", Settings:getScript())

        Settings:setExpandZhSearch(false)
        assert.is_false(Settings:getExpandZhSearch())

        local ok, err = Settings:setPreferredFileTypes({})
        assert.is_false(ok)
        assert.is_not_nil(err)

        assert.is_true(Settings:setPreferredFileTypes({ "epub", "pdf" }))
        assert.same({ "epub", "pdf" }, Settings:getPreferredFileTypes())

        assert.is_true(Settings:setDownloadDir("/tmp/books"))
        assert.equals("/tmp/books", Settings:getDownloadDir())

        Settings:resetDownloadDir()
        assert.equals(Settings:getDefaultDownloadDir(), Settings:getDownloadDir())
    end)

    it("persists welcome_seen and manages search history with deduplication and cap of 8", function()
        assert.is_false(Settings:isWelcomeSeen())
        Settings:setWelcomeSeen(true)
        assert.is_true(Settings:isWelcomeSeen())
        Settings:setWelcomeSeen(false)
        assert.is_false(Settings:isWelcomeSeen())

        assert.same({}, Settings:getSearchHistory())
        Settings:addSearchHistory("   ")
        assert.same({}, Settings:getSearchHistory())

        for i = 1, 10 do
            Settings:addSearchHistory("書名" .. i)
        end
        local hist = Settings:getSearchHistory()
        assert.equals(8, #hist)
        assert.equals("書名10", hist[1])
        assert.equals("書名3", hist[8])

        -- 重複搜尋會移至最前且不增加總數
        Settings:addSearchHistory("書名5")
        hist = Settings:getSearchHistory()
        assert.equals(8, #hist)
        assert.equals("書名5", hist[1])
        assert.equals("書名10", hist[2])

        Settings:clearSearchHistory()
        assert.same({}, Settings:getSearchHistory())
    end)

    it("manages recent downloads with deduplication, removal, and cap of 10", function()
        assert.same({}, Settings:getRecentDownloads())
        Settings:addRecentDownload({ title = "缺路徑" })
        Settings:addRecentDownload({ path = "   ", title = "空白路徑" })
        assert.same({}, Settings:getRecentDownloads())

        for i = 1, 12 do
            Settings:addRecentDownload({
                title = "書籍" .. i,
                authors = "作者" .. i,
                path = "/books/book" .. i .. ".epub",
                source = "epubtw",
                downloaded_at = 1000 + i,
            })
        end
        local recent = Settings:getRecentDownloads()
        assert.equals(10, #recent)
        assert.equals("書籍12", recent[1].title)
        assert.equals("/books/book12.epub", recent[1].path)
        assert.equals(1012, recent[1].downloaded_at)
        assert.equals("書籍3", recent[10].title)

        -- 重複路徑會移至最前並更新標題，總數維持 10
        Settings:addRecentDownload({
            title = "書籍5（更新）",
            authors = "新作者",
            path = "/books/book5.epub",
            source = "wikisource",
            downloaded_at = 2000,
        })
        recent = Settings:getRecentDownloads()
        assert.equals(10, #recent)
        assert.equals("/books/book5.epub", recent[1].path)
        assert.equals("書籍5（更新）", recent[1].title)
        assert.equals("wikisource", recent[1].source)
        assert.equals("/books/book12.epub", recent[2].path)

        Settings:removeRecentDownload("/books/book5.epub")
        recent = Settings:getRecentDownloads()
        assert.equals(9, #recent)
        assert.equals("/books/book12.epub", recent[1].path)

        Settings:clearRecentDownloads()
        assert.same({}, Settings:getRecentDownloads())
    end)

    it("manages custom data.gov.tw datasets with deduplication and removal", function()
        assert.same({}, Settings:getDataGovDatasets())
        local bad, bad_err = Settings:addDataGovDataset({ title = "缺少 id" })
        assert.is_nil(bad)
        assert.is_not_nil(bad_err)

        local added = assert(Settings:addDataGovDataset({
            id = "ds_175492",
            title = "中央銀行年報",
            agency = "中央銀行",
            kind = "dataset_v2",
            dataset_id = 175492,
            url = "https://data.gov.tw/api/v2/rest/dataset/175492",
            summary = "年報 PDF",
        }))
        assert.equals("ds_175492", added.id)
        assert.equals("175492", added.dataset_id)

        -- 重複 id 會覆寫並移至最前
        assert(Settings:addDataGovDataset({
            id = "ds_175492",
            title = "中央銀行年報（更新）",
            kind = "dataset_v2",
            dataset_id = 175492,
            url = "https://data.gov.tw/api/v2/rest/dataset/175492",
        }))
        local list = Settings:getDataGovDatasets()
        assert.equals(1, #list)
        assert.equals("中央銀行年報（更新）", list[1].title)

        Settings:removeDataGovDataset("ds_175492")
        assert.same({}, Settings:getDataGovDatasets())

        local art = assert(Settings:addDataGovDataset({
            id = "art_1",
            title = "自訂文章集",
            kind = "article_json",
            url = "https://example.test/articles.json",
        }))
        assert.equals("article_json", art.kind)
        assert.equals("article_json", Settings:getDataGovDatasets()[1].kind)
    end)

    it("manages pinned shelves with in-place dedup, order preservation, and cap of 8", function()
        assert.same({}, Settings:getPinnedShelves())
        assert.is_false(Settings:isShelfPinned("datagov", "datagov:taipei_pub"))

        local nil_entry, bad_err = Settings:addPinnedShelf({ title = "缺少書源" })
        assert.is_nil(nil_entry)
        assert.is_not_nil(bad_err)

        for i = 1, 8 do
            local added, err = Settings:addPinnedShelf({
                source_id = "src_" .. i,
                url = "url:" .. i,
                title = "分類 " .. i,
                source_name = "書源 " .. i,
            })
            assert.is_nil(err)
            assert.equals("src_" .. i, added.source_id)
        end
        assert.equals(8, #Settings:getPinnedShelves())
        assert.is_true(Settings:isShelfPinned("src_3", "url:3"))

        -- 重複 (source_id, url) 會原地更新，不改變順序且不受上限阻擋
        local updated, upd_err = Settings:addPinnedShelf({
            source_id = "src_3",
            url = "url:3",
            title = "分類 3（新版）",
            source_name = "書源 3",
        })
        assert.is_nil(upd_err)
        assert.equals("分類 3（新版）", updated.title)
        local after_upd = Settings:getPinnedShelves()
        assert.equals(8, #after_upd)
        assert.equals("src_3", after_upd[3].source_id)
        assert.equals("分類 3（新版）", after_upd[3].title)

        -- 第 9 筆應被上限拒絕
        local over, over_err = Settings:addPinnedShelf({
            source_id = "src_9",
            url = "url:9",
            title = "分類 9",
        })
        assert.is_nil(over)
        assert.is_not_nil(over_err)

        Settings:removePinnedShelf("src_3", "url:3")
        assert.is_false(Settings:isShelfPinned("src_3", "url:3"))
        assert.equals(7, #Settings:getPinnedShelves())

        Settings:clearPinnedShelves()
        assert.same({}, Settings:getPinnedShelves())
    end)

    it("stores, retrieves, and clears last visited shelf", function()
        assert.is_nil(Settings:getLastShelf())
        assert.is_nil(Settings:setLastShelf({ url = "no_source" }))

        local saved = assert(Settings:setLastShelf({
            source_id = "openmuseum",
            url = "openmuseum:cat:history",
            title = "開放博物館 · 歷史考古",
            source_name = "開放博物館",
            visited_at = 123456,
        }))
        assert.equals("openmuseum", saved.source_id)
        assert.equals("openmuseum:cat:history", saved.url)
        assert.equals(123456, saved.visited_at)

        local loaded = assert(Settings:getLastShelf())
        assert.equals("開放博物館 · 歷史考古", loaded.title)

        Settings:clearLastShelf()
        assert.is_nil(Settings:getLastShelf())
    end)

    it("tracks last index update timestamp, bundled baseline, and 3-day snooze", function()
        local IndexStore = require("kaijuan.util.index_store")
        assert.equals(1798629999, IndexStore.parseIsoUtc("2026-12-30T11:26:39Z"))
        assert.equals(1798630019, IndexStore.parseIsoUtc("2026-12-30T11:26:59Z"))
        assert.is_nil(IndexStore.parseIsoUtc("invalid-date"))
        assert.is_nil(IndexStore.parseIsoUtc("2026-13-01T00:00:00Z"))

        assert.equals(0, Settings:getLastIndexUpdate())
        assert.is_true(Settings:shouldSuggestIndexUpdate(1000000))

        -- 全新安裝若隨附索引仍未超過 7 天，不應立刻提醒更新
        assert.is_false(Settings:shouldSuggestIndexUpdate(1000000, nil, 1000000 - 2 * 86400))
        assert.is_true(Settings:shouldSuggestIndexUpdate(1000000, nil, 1000000 - 7 * 86400))

        Settings:setLastIndexUpdate(1000000)
        assert.equals(1000000, Settings:getLastIndexUpdate())
        assert.is_false(Settings:shouldSuggestIndexUpdate(1000000 + 6 * 86400))
        assert.is_true(Settings:shouldSuggestIndexUpdate(1000000 + 7 * 86400))

        -- 點擊關閉後暫緩 3 天，3 天後恢復提醒
        local snooze_at = 1000000 + 8 * 86400
        Settings:snoozeIndexUpdate(snooze_at)
        assert.is_false(Settings:shouldSuggestIndexUpdate(snooze_at + 2 * 86400))
        assert.is_true(Settings:shouldSuggestIndexUpdate(snooze_at + 3 * 86400))

        -- 實際更新成功後會清除暫緩時間
        Settings:setLastIndexUpdate(snooze_at)
        assert.equals(0, Settings:getIndexUpdateSnoozeUntil())
    end)

    it("auto-enables newly added builtin sources on upgrade without overriding user unchecks", function()
        -- 模擬 v1.6.0 之前已儲存 enabled_sources（無 known_builtin_sources 且無 openmuseum）
        local DataStorage = require("datastorage")
        local LuaSettings = require("luasettings")
        local store = LuaSettings:open(DataStorage:getSettingsDir() .. "/kaijuan_settings.lua")
        store:saveSetting("enabled_sources", { "epubtw", "datagov" })
        store:flush()
        Settings:reset()

        local upgraded = Settings:getEnabledSources()
        local has_om = false
        local has_tcmb = false
        local has_sc = false
        for __, sid in ipairs(upgraded) do
            if sid == "openmuseum" then
                has_om = true
            elseif sid == "tcmb" then
                has_tcmb = true
            elseif sid == "scriptures" then
                has_sc = true
            end
        end
        assert.is_true(has_om)
        assert.is_true(has_tcmb)
        assert.is_true(has_sc)

        -- 若使用者之後明確取消勾選 openmuseum / tcmb，不應再自動加回
        Settings:setEnabledSources({ "epubtw" })
        Settings:reset()
        local after_manual = Settings:getEnabledSources()
        assert.same({ "epubtw" }, after_manual)
    end)
end)
