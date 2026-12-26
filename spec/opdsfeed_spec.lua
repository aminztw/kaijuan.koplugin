local helper = require("spec.helper")

describe("OpdsFeed", function()
    local OpdsFeed

    before_each(function()
        helper.reset()
        OpdsFeed = require("kaijuan.util.opdsfeed")
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("parses both navigation folders and book acquisition entries", function()
        local xml = [[
<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>中文開放書架</title>
  <link rel="search" type="application/opensearchdescription+xml" href="/search.xml"/>
  <link rel="next" type="application/atom+xml" href="/opds?page=2"/>
  <entry>
    <id>cat:classics</id>
    <title>古典文學</title>
    <link rel="subsection" type="application/atom+xml;profile=opds-catalog" href="/opds/classics"/>
  </entry>
  <entry>
    <id>book:1</id>
    <title>道德經</title>
    <author><name>老子</name></author>
    <link rel="http://opds-spec.org/acquisition/open-access" type="application/epub+zip" href="/books/1.epub" length="102400"/>
    <link rel="http://opds-spec.org/image/thumbnail" type="image/jpeg" href="/covers/1.jpg"/>
  </entry>
</feed>]]
        local feed = OpdsFeed.parse(xml, "https://example.org/opds")
        assert.is_not_nil(feed)
        assert.equals("中文開放書架", feed.title)
        assert.equals("https://example.org/opds?page=2", feed.next_url)
        assert.equals("https://example.org/search.xml", feed.search_url)
        assert.equals(1, #feed.folders)
        assert.equals("古典文學", feed.folders[1].title)
        assert.equals("https://example.org/opds/classics", feed.folders[1].folder_url)
        assert.equals(1, #feed.books)
        assert.equals("道德經", feed.books[1].title)
        assert.equals("老子", feed.books[1].authors[1])
        assert.equals("https://example.org/books/1.epub", feed.books[1].acquisitions[1].url)
        assert.equals("https://example.org/covers/1.jpg", feed.books[1].thumbnail)
    end)

    it("extracts OpenSearch Atom URL template", function()
        local desc = [[
<?xml version="1.0" encoding="UTF-8"?>
<OpenSearchDescription xmlns="http://a9.com/-/spec/opensearch/1.1/">
  <Url type="application/atom+xml;profile=opds-catalog" template="/opds/search?q={searchTerms}"/>
</OpenSearchDescription>]]
        assert.equals("/opds/search?q={searchTerms}", OpdsFeed.searchTemplate(desc))
    end)

    it("handles namespaces and CDATA cleanly", function()
        local xml = [=[
<atom:feed xmlns:atom="http://www.w3.org/2005/Atom" xmlns:dc="http://purl.org/dc/terms/">
  <atom:title><![CDATA[古籍 & 經典]]></atom:title>
  <atom:entry>
    <atom:id>urn:1</atom:id>
    <atom:title>論語</atom:title>
    <dc:language>zh</dc:language>
    <atom:link rel="http://opds-spec.org/acquisition" type="application/epub+zip" href="https://example.org/lunyu.epub"/>
  </atom:entry>
</atom:feed>]=]
        local feed = OpdsFeed.parse(xml, "https://example.org/")
        assert.equals("古籍 & 經典", feed.title)
        assert.equals(1, #feed.books)
        assert.equals("zh", feed.books[1].languages[1])
    end)
end)
