local helper = require("spec.helper")

describe("OpdsSource and Libraries", function()
    local OpdsSource
    local Libraries
    local Sources
    local Http

    before_each(function()
        helper.reset()
        OpdsSource = require("kaijuan.api.opds")
        Libraries = require("kaijuan.api.libraries")
        Sources = require("kaijuan.api.sources")
        Http = require("kaijuan.util.http")
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("discovers /opds fallback and OpenSearch template automatically", function()
        Http.setHandler(function(url)
            if url == "http://nas.local:8080" then
                return "<html><body>not a feed</body></html>", nil, 200
            elseif url == "http://nas.local:8080/opds" then
                return [[<feed><author><uri>https://calibre-ebook.com</uri></author><title>我的中文書庫</title><link rel="search" type="application/atom+xml" href="/opds/search/{searchTerms}"/></feed>]],
                    nil,
                    200
            end
            return nil, "unexpected url", 404
        end)
        local found, err = OpdsSource.discover("nas.local:8080")
        assert.is_nil(err)
        assert.equals("我的中文書庫", found.name)
        assert.equals("http://nas.local:8080/opds", found.url)
        assert.equals("calibre", found.kind)
        assert.equals("http://nas.local:8080/opds/search/{searchTerms}", found.search_url)
    end)

    it("browses mixed folders and books for Kavita/Komga/static OPDS", function()
        local xml = [[
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>開源技術書架</title>
  <entry>
    <id>f:systems</id>
    <title>系統架構</title>
    <link rel="subsection" type="application/atom+xml;profile=opds-catalog" href="/opds/systems"/>
  </entry>
  <entry>
    <id>b:go</id>
    <title>Go 語言進階</title>
    <author><name>開源社群</name></author>
    <link rel="http://opds-spec.org/acquisition" type="application/epub+zip" href="/dl/go.epub" length="204800"/>
  </entry>
</feed>]]
        Http.setHandler(function()
            return xml, nil, 200
        end)
        local src = OpdsSource.new("lib_test", { name = "開源書架", url = "https://books.example/opds", kind = "opds" })
        local data, err = src:browse()
        assert.is_nil(err)
        assert.equals(1, #data.folders)
        assert.equals("系統架構", data.folders[1].title)
        assert.equals("https://books.example/opds/systems", data.folders[1].url)
        assert.equals(1, #data.books)
        assert.equals("Go 語言進階", data.books[1].display_title)
        assert.equals("https://books.example/dl/go.epub", data.books[1].download_url)
    end)

    it("treats Calibre 404 search response as empty results", function()
        Http.setHandler(function()
            return "Not found", nil, 404
        end)
        local src = OpdsSource.new("lib_calibre", {
            name = "Calibre",
            url = "http://nas:8080/opds",
            kind = "calibre",
            search_url = "http://nas:8080/opds/search/{searchTerms}",
        })
        local books, err = src:search("不存在的書", 1)
        assert.is_nil(err)
        assert.same({}, books)
    end)

    it("adds, registers, and removes custom libraries dynamically", function()
        local added, err = Libraries.add({
            name = "家中書庫",
            url = "http://192.168.1.5:8083/opds",
            kind = "calibre-web",
            search_url = "http://192.168.1.5:8083/opds/search?query={searchTerms}",
        }, { username = "reader", password = "secret" })
        assert.is_nil(err)
        local sid = Libraries.sourceId(added)
        assert.is_not_nil(Sources.get(sid))

        local ok = Libraries.remove(added.id)
        assert.is_true(ok)
        assert.is_nil(Sources.get(sid))
    end)
end)
