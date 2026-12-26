local helper = require("spec.helper")

describe("Wikisource", function()
    local Wikisource
    local Http
    local Settings

    before_each(function()
        helper.reset()
        Wikisource = require("api.wikisource")
        Http = require("util.http")
        Settings = require("settings.settings")
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("builds search URL with variant parameter and pagination offset", function()
        local url = Wikisource.buildSearchUrl("三國演義", 2, "zh-hant")
        assert.matches("zh%.wikisource%.org/w/api%.php", url)
        assert.matches("sroffset=20", url)
        assert.matches("variant=zh%-hant", url)
    end)

    it("parses MediaWiki JSON with unicode escapes and filters disambiguation pages", function()
        local json = [[{"batchcomplete":"","continue":{"sroffset":20},"query":{"search":[{"ns":0,"title":"\u4e09\u570b\u6f14\u7fa9","pageid":7223,"size":12369,"snippet":"\u4e09\u570b\u6f14\u7fa9 \u4f5c\u8005\uff1a\u7f85\u8cab\u4e2d\u3000\u660e\u671d"},{"ns":0,"title":"\u4e09\u570b\u6f14\u7fa9 (\u6d88\u6b67\u7fa9)","pageid":1093044,"size":1234,"snippet":"disambig"}]}}]]
        local books, err, next_page = Wikisource.parseSearchResults(json, "epub")
        assert.is_nil(err)
        assert.equals(1, #books)
        assert.equals("三國演義", books[1].display_title)
        assert.equals("羅貫中", books[1].authors)
        assert.equals("ws_7223", books[1].id)
        assert.equals("epub", books[1].file_type)
        assert.equals(2, next_page)
    end)

    it("resolves WS-Export EPUB download URL with 90s timeout", function()
        local url, err, opts = Wikisource:resolveDownload({
            page_title = "道德經",
            display_title = "道德經",
            file_type = "epub",
        })
        assert.is_nil(err)
        assert.matches("^https://ws%-export%.wmcloud%.org/%?format=epub%-3&lang=zh&page=", url)
        assert.equals(90, opts.timeout)
        assert.equals("epub", opts.file_type)
    end)

    it("runs search() via Http stub", function()
        Settings:setScript("zh-hant")
        Http.setHandler(function(url)
            assert.matches("variant=zh%-hant", url)
            return [[{"query":{"search":[{"title":"\u9053\u5fb7\u7d93","pageid":1,"size":5000,"snippet":"\u4f5c\u8005\uff1a\u8001\u5b50"}]}}]],
                nil,
                200
        end)
        local books, err = Wikisource:search("道德經", 1)
        assert.is_nil(err)
        assert.equals(1, #books)
        assert.equals("道德經", books[1].display_title)
        assert.equals("老子", books[1].authors)
    end)
end)
