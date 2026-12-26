local helper = require("spec.helper")

describe("KaiJuan Module Isolation", function()
    before_each(function()
        helper.reset()
    end)

    after_each(function()
        package.loaded["settings.settings"] = nil
        package.loaded["util.stringutil"] = nil
        package.loaded["api.book"] = nil
        package.preload["ui/widget/container/widgetcontainer"] = nil
        package.preload["dispatcher"] = nil
        package.preload["apps/reader/readerui"] = nil
        helper.cleanup()
    end)

    it("isolates kaijuan.* modules from colliding bare module names in package.loaded", function()
        -- 模擬同一 KOReader 程序已載入其他外掛（例如 KindleFetch）的同名模組
        local foreign_settings = { foreign = true }
        local foreign_stringutil = { foreign = true }
        local foreign_book = { foreign = true }
        package.loaded["settings.settings"] = foreign_settings
        package.loaded["util.stringutil"] = foreign_stringutil
        package.loaded["api.book"] = foreign_book

        local Settings = require("kaijuan.settings.settings")
        local StringUtil = require("kaijuan.util.stringutil")
        local Book = require("kaijuan.api.book")

        assert.is_nil(Settings.foreign)
        assert.is_nil(StringUtil.foreign)
        assert.is_nil(Book.foreign)
        assert.equals("zh-hant", Settings:getScript())
        assert.equals("測試", StringUtil.trim("  測試  "))
        assert.equals("紅樓夢.epub", Book.fileName { title = "紅樓夢", file_type = "epub" })

        -- 外部同名模組未被覆寫或污染
        assert.equals(foreign_settings, package.loaded["settings.settings"])
        assert.equals(foreign_stringutil, package.loaded["util.stringutil"])
        assert.equals(foreign_book, package.loaded["api.book"])
    end)

    it("bootstraps main.lua cleanly with mocked KOReader runtime modules", function()
        package.preload["ui/widget/container/widgetcontainer"] = function()
            return {
                new = function(self, o)
                    o = o or {}
                    setmetatable(o, self)
                    self.__index = self
                    return o
                end,
            }
        end
        package.preload["dispatcher"] = function()
            return { registerAction = function() end }
        end
        package.preload["apps/reader/readerui"] = function()
            return { showReader = function() end }
        end

        local plugin = dofile("main.lua")
        assert.is_table(plugin)
        assert.equals("kaijuan", plugin.name)
        assert.is_table(package.loaded["kaijuan.kaijuan"])
    end)
end)
