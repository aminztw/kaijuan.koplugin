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
        assert.same({ "epubtw", "wikisource", "gutenberg", "archive" }, Settings:getEnabledSources())
        assert.same({}, Settings:getLibraries())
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
end)
