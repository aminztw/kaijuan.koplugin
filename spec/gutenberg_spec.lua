local helper = require("spec.helper")

describe("Gutenberg", function()
    local Gutenberg
    local Http

    before_each(function()
        helper.reset()
        Gutenberg = require("kaijuan.api.gutenberg")
        Http = require("kaijuan.util.http")
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("always includes l.zh filter in search URL", function()
        local url = Gutenberg.buildSearchUrl("紅樓夢", 1)
        assert.matches("l%.zh", url)
        local page2 = Gutenberg.buildSearchUrl("", 2)
        assert.matches("start_index=26", page2)
    end)

    it("parses OPDS Chinese results, strips (Chinese) suffix, and skips audiobooks", function()
        local xml = [[
<feed xmlns="http://www.w3.org/2005/Atom">
  <link rel="next" href="/ebooks/search.opds/?query=l.zh&amp;start_index=26"/>
  <entry>
    <id>https://www.gutenberg.org/ebooks/23950.opds</id>
    <title>三國演義 (Chinese)</title>
    <content>羅貫中</content>
  </entry>
  <entry>
    <id>https://www.gutenberg.org/ebooks/99999.opds</id>
    <title>有聲書 (Chinese)</title>
    <link href="data:image/png;base64,eNq1lUtsXFcZx3/n3HMfc+dhz9gZ221tx00ndjMp"/>
  </entry>
</feed>]]
        local books, err, next_url = Gutenberg.parseResults(xml, { "epub" })
        assert.is_nil(err)
        assert.equals(1, #books)
        assert.equals("三國演義", books[1].display_title)
        assert.equals("羅貫中", books[1].authors)
        assert.equals(23950, books[1].gutenberg_id)
        assert.matches("start_index=26", next_url)
    end)

    it("resolves best EPUB3 acquisition link and supports TXT fallback", function()
        local entry_xml = [[
<feed>
  <link rel="http://opds-spec.org/acquisition" href="https://www.gutenberg.org/ebooks/23950.epub.noimages" length="1000"/>
  <link rel="http://opds-spec.org/acquisition" href="https://www.gutenberg.org/ebooks/23950.epub3.images" length="2000"/>
</feed>]]
        Http.setHandler(function()
            return entry_xml, nil, 200
        end)
        local url, err, opts = Gutenberg:resolveDownload({ gutenberg_id = 23950, file_type = "epub" })
        assert.is_nil(err)
        assert.equals("https://www.gutenberg.org/ebooks/23950.epub3.images", url)
        assert.equals(2000, opts.bytes)

        local txt_url = Gutenberg.findFile(entry_xml, "txt", 23950)
        assert.equals("https://www.gutenberg.org/ebooks/23950.txt.utf-8", txt_url)
    end)

    it("supports browse() for Chinese catalog", function()
        Http.setHandler(function(url)
            assert.matches("query=l%.zh", url)
            return [[<feed><entry><id>https://www.gutenberg.org/ebooks/24264.opds</id><title>紅樓夢 (Chinese)</title><content>曹雪芹</content></entry></feed>]],
                nil,
                200
        end)
        local data, err = Gutenberg:browse()
        assert.is_nil(err)
        assert.equals(1, #data.books)
        assert.equals("紅樓夢", data.books[1].display_title)
    end)
end)
