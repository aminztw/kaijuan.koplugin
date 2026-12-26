local helper = require("spec.helper")

describe("Settings", function()
    local Settings

    before_each(function()
        helper.reset()
        Settings = require("settings.settings")
        Settings:reset()
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("provides sensible defaults for Chinese legal ebook plugin", function()
        assert.equals("zh-hant", Settings:getScript())
        assert.is_true(Settings:getExpandZhSearch())
        assert.same({ "epub", "mobi", "pdf", "txt" }, Settings:getPreferredFileTypes())
        assert.same({ "wikisource", "gutenberg", "archive" }, Settings:getEnabledSources())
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
    end)
end)
