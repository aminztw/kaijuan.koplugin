local helper = require("spec.helper")

describe("Archive", function()
    local Archive
    local Http

    before_each(function()
        helper.reset()
        Archive = require("kaijuan.api.archive")
        Http = require("kaijuan.util.http")
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("enforces non-restricted and Chinese language filters in query", function()
        local q = Archive.buildQuery("論語", { "epub", "pdf" })
        assert.matches("NOT access%-restricted%-item:true", q)
        assert.matches('language:%("chi" OR "zho" OR "Chinese"%)', q)
        assert.matches("mediatype:texts", q)
        assert.matches('"Text PDF"', q)
    end)

    it("parses JSON search response and calculates pagination", function()
        local json = [[{"response":{"numFound":45,"docs":[{"identifier":"lunyu_1920","title":"\u8ad6\u8a9e","creator":["\u5b54\u5b50"],"year":"1920","format":["Text PDF","EPUB"]}]}}]]
        local books, err, next_page = Archive.parseResults(json, 1, { "epub", "pdf" })
        assert.is_nil(err)
        assert.equals(1, #books)
        assert.equals("ia_lunyu_1920", books[1].id)
        assert.equals("論語", books[1].display_title)
        assert.equals("孔子", books[1].authors)
        assert.equals("1920", books[1].year)
        assert.equals("epub", books[1].file_type)
        assert.equals(2, next_page)
    end)

    it("skips private files when resolving download URL", function()
        local meta = [[{"result":[{"name":"secret.pdf","format":"Text PDF","private":true},{"name":"public_scan.pdf","format":"Text PDF","size":"12345","md5":"abc123"}]}]]
        Http.setHandler(function(url)
            assert.matches("/metadata/lunyu_1920/files$", url)
            return meta, nil, 200
        end)
        local url, err, opts = Archive:resolveDownload({
            identifier = "lunyu_1920",
            file_type = "pdf",
        })
        assert.is_nil(err)
        assert.equals("https://archive.org/download/lunyu_1920/public_scan.pdf", url)
        assert.equals("abc123", opts.md5)
        assert.equals(12345, opts.bytes)
    end)

    it("enables categorized browsing while enforcing non-restricted Chinese filters", function()
        assert.is_true(Archive.CAN_BROWSE)

        local root, rerr = Archive:browse()
        assert.is_nil(rerr)
        assert.is_false(Archive:needsOnline(nil))
        assert.is_true(Archive:needsOnline("archive:cat:taiwan:1"))
        assert.equals(5, #root.folders)
        assert.equals("archive:cat:popular:1", root.folders[1].url)

        local q = Archive.buildCategoryQuery("taiwan", { "epub", "pdf" })
        assert.matches("NOT access%-restricted%-item:true", q)
        assert.matches('language:%("chi" OR "zho" OR "Chinese"%)', q)
        assert.matches("Taiwan", q)

        local cat_json = '{"response":{"numFound":45,"docs":[{"identifier":"tw_doc","title":"臺灣史料",'
            .. '"creator":["作者乙"],"year":"1930","format":["EPUB"]}]}}'
        Http.setHandler(function(url)
            assert.matches("advancedsearch%.php", url)
            assert.matches("downloads%%20desc", url)
            return cat_json, nil, 200
        end)
        local data, berr = Archive:browse("archive:cat:taiwan:1")
        assert.is_nil(berr)
        assert.equals(1, #data.books)
        assert.equals("臺灣史料", data.books[1].display_title)
        assert.equals("archive:cat:taiwan:2", data.next_url)

        local bad, bad_err = Archive:browse("archive:bad")
        assert.is_nil(bad)
        assert.is_not_nil(bad_err)
    end)
end)
