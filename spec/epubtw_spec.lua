local helper = require("spec.helper")

local ROOT_FEED = [[<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>寶島書庫</title>
  <entry>
    <id>https://epub.tw/categories/society.xml</id>
    <title>社會</title>
    <content type="text">社會類書籍</content>
    <link rel="subsection" href="https://www.epub.tw/categories/society.xml"
      type="application/atom+xml;profile=opds-catalog;kind=acquisition"/>
  </entry>
  <entry>
    <id>https://epub.tw/categories/history.xml</id>
    <title>歷史</title>
    <content type="text">歷史類書籍</content>
    <link rel="subsection" href="https://www.epub.tw/categories/history.xml"
      type="application/atom+xml;profile=opds-catalog;kind=acquisition"/>
  </entry>
</feed>]]

local SOCIETY_FEED = [[<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:opds="http://opds-spec.org/2010/catalog">
  <title>社會 — 寶島書庫</title>
  <entry>
    <id>https://epub.tw/books/zhuyin-handbook/</id>
    <title>國語注音符號手冊</title>
    <author><name>教育部</name></author>
    <summary type="text">教育部編訂的注音符號參考手冊。</summary>
    <link rel="http://opds-spec.org/acquisition"
      href="https://language.moe.gov.tw/zh.epub"
      type="application/epub+zip" title="下載中文版 EPUB"/>
  </entry>
  <entry>
    <id>https://epub.tw/books/pandemic-year/</id>
    <title>走過疫年</title>
    <author><name>延金芝</name></author>
    <summary type="text">八位作者的疫情生活記錄。</summary>
    <link rel="http://opds-spec.org/acquisition"
      href="https://www.kobo.com/tw/zh/ebook/example"
      type="text/html" title="前往 Kobo 取得 EPUB">
      <opds:indirectAcquisition type="application/epub+zip"/>
    </link>
  </entry>
</feed>]]

local HISTORY_FEED = [[<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>歷史 — 寶島書庫</title>
  <entry>
    <id>https://epub.tw/books/usa-birth/</id>
    <title>美國的誕生</title>
    <author><name>藍弋丰</name></author>
    <summary type="text">美國是如何誕生與成長的故事。</summary>
    <link rel="http://opds-spec.org/acquisition"
      href="https://github.com/kidwm/usa-birth-epub/releases/download/2.0.1/usa-birth.epub"
      type="application/epub+zip" title="下載 EPUB"/>
  </entry>
</feed>]]

describe("EpubTw", function()
    local EpubTw
    local Http
    local requests
    local fail_urls
    local real_time = os.time

    before_each(function()
        helper.reset()
        EpubTw = require("kaijuan.api.epubtw")
        Http = require("kaijuan.util.http")
        EpubTw.clearCache()
        requests = {}
        fail_urls = {}
        Http.setHandler(function(url)
            table.insert(requests, url)
            if fail_urls[url] then
                return nil, "offline", 503, url
            elseif url == "https://www.epub.tw/opds.xml" then
                return ROOT_FEED, nil, 200, url
            elseif url == "https://www.epub.tw/categories/society.xml" then
                return SOCIETY_FEED, nil, 200, url
            elseif url == "https://www.epub.tw/categories/history.xml" then
                return HISTORY_FEED, nil, 200, url
            end
            return nil, "not found", 404, url
        end)
    end)

    after_each(function()
        os.time = real_time
        Http.setHandler(nil)
        EpubTw.clearCache()
        helper.cleanup()
    end)

    -- 模擬搜尋子程序結束後重新啟動：模組內的記憶體快取消失，只剩磁碟存檔
    local function freshProcess()
        package.loaded["kaijuan.api.epubtw"] = nil
        EpubTw = require("kaijuan.api.epubtw")
        return EpubTw
    end

    it("browses root navigation and category acquisition feeds preserving descriptions and indirect links", function()
        local root, err = EpubTw:browse()
        assert.is_nil(err)
        assert.equals("寶島書庫", root.title)
        assert.equals(2, #root.folders)

        local society, serr = EpubTw:browse(root.folders[1].url)
        assert.is_nil(serr)
        assert.equals(2, #society.books)

        local direct = society.books[1]
        assert.equals("國語注音符號手冊", direct.display_title)
        assert.equals("教育部編訂的注音符號參考手冊。", direct.description)
        assert.is_nil(direct.is_indirect)
        assert.equals("https://language.moe.gov.tw/zh.epub", direct.download_url)

        local indirect = society.books[2]
        assert.equals("走過疫年", indirect.display_title)
        assert.is_true(indirect.is_indirect)
        assert.equals("https://www.kobo.com/tw/zh/ebook/example", indirect.indirect_url)
        assert.equals("前往 Kobo 取得 EPUB", indirect.indirect_title)
        assert.is_nil(indirect.download_url)
    end)

    it("searches across categories with in-memory caching and resolves direct vs indirect downloads", function()
        local res, err, next_page = EpubTw:search("注音", 1)
        assert.is_nil(err)
        assert.is_nil(next_page)
        assert.equals(1, #res)
        assert.equals("國語注音符號手冊", res[1].display_title)
        assert.equals(3, #requests)

        -- 第二次搜尋命中快取，不會重抓 XML
        local res2 = EpubTw:search("藍弋丰", 1)
        assert.equals(1, #res2)
        assert.equals("美國的誕生", res2[1].display_title)
        assert.equals(3, #requests)

        local page2 = EpubTw:search("注音", 2)
        assert.same({}, page2)

        local dl_url, dl_err = EpubTw:resolveDownload(res[1])
        assert.is_nil(dl_err)
        assert.equals("https://language.moe.gov.tw/zh.epub", dl_url)

        local indirect_books = EpubTw:search("疫情", 1)
        assert.equals(1, #indirect_books)
        local ind_url, ind_err = EpubTw:resolveDownload(indirect_books[1])
        assert.is_nil(ind_url)
        assert.matches("前往外部網頁取得", ind_err)
    end)

    it("persists the crawled catalog across processes until the 6-hour disk TTL expires", function()
        local now = real_time()
        os.time = function()
            return now
        end

        EpubTw:search("注音", 1)
        assert.equals(3, #requests)

        local res = freshProcess():search("藍弋丰", 1)
        assert.equals(1, #res)
        assert.equals("美國的誕生", res[1].display_title)
        assert.equals(3, #requests)

        now = now + 6 * 3600 - 1
        freshProcess():search("藍弋丰", 1)
        assert.equals(3, #requests)

        now = now + 1
        freshProcess():search("藍弋丰", 1)
        assert.equals(6, #requests)
    end)

    it("does not persist a partial crawl so the next process retries the failed category", function()
        fail_urls["https://www.epub.tw/categories/history.xml"] = true
        local partial = EpubTw:search("注音", 1)
        assert.equals(1, #partial)
        assert.equals(3, #requests)

        fail_urls = {}
        local full = freshProcess():search("藍弋丰", 1)
        assert.equals(1, #full)
        assert.equals(6, #requests)
    end)

    it("ignores an unreadable catalog file and removes the stored catalog on clearCache", function()
        local IndexStore = require("kaijuan.util.index_store")
        IndexStore.writeCachedText("epubtw/catalog.json", "{not json")

        local res = freshProcess():search("注音", 1)
        assert.equals(1, #res)
        assert.equals(3, #requests)

        -- 損毀的存檔已被完整爬取的新存檔取代
        freshProcess():search("注音", 1)
        assert.equals(3, #requests)

        EpubTw.clearCache()
        assert.is_nil(IndexStore.readCachedText("epubtw/catalog.json"))
        freshProcess():search("注音", 1)
        assert.equals(6, #requests)
    end)
end)
