-- 宗教經典書庫（聖經和合本 66 卷、正統道藏 26 部與古蘭經 114 章＋早期譯本）單元測試
local helper = require("spec.helper")
local Scriptures
local Sources
local MultiSearch
local Http

describe("Scriptures source", function()
    local orig_getBody
    local orig_download
    local orig_saveContent

    before_each(function()
        helper.reset()
        Scriptures = require("kaijuan.api.scriptures")
        Sources = require("kaijuan.api.sources")
        MultiSearch = require("kaijuan.api.multisearch")
        Http = require("kaijuan.util.http")
        Scriptures.clearCache()
        orig_getBody = Http.getBody
        orig_download = Http.download
        orig_saveContent = Http.saveContent
    end)

    after_each(function()
        Http.getBody = orig_getBody
        Http.download = orig_download
        Http.saveContent = orig_saveContent
        Scriptures.clearCache()
        helper.cleanup()
    end)

    it("registers scriptures in Sources and loads all 209 index items", function()
        assert.equals(Scriptures, Sources.get("scriptures"))
        local items, err = Scriptures.loadIndex()
        assert.is_nil(err)
        assert.equals(209, #items)

        local counts = { bible = 0, daozang = 0, quran = 0 }
        for __, it in ipairs(items) do
            counts[it.tradition] = (counts[it.tradition] or 0) + 1
        end
        assert.equals(66, counts.bible)
        assert.equals(26, counts.daozang)
        assert.equals(117, counts.quran)
    end)

    it("browses traditions, sub-groups, and books cleanly", function()
        local root, root_err = Scriptures:browse("")
        assert.is_nil(root_err)
        assert.equals("宗教經典書庫", root.title)
        assert.equals(3, #root.folders)
        assert.equals("scriptures:trad:bible", root.folders[1].url)
        assert.equals("scriptures:trad:daozang", root.folders[2].url)
        assert.equals("scriptures:trad:quran", root.folders[3].url)

        local bible_groups = assert(Scriptures:browse("scriptures:trad:bible"))
        assert.equals(5, #bible_groups.folders)

        local dao_groups = assert(Scriptures:browse("scriptures:trad:daozang"))
        assert.equals(3, #dao_groups.folders)

        local quran_groups = assert(Scriptures:browse("scriptures:trad:quran"))
        assert.equals(5, #quran_groups.folders)

        local gospels = assert(Scriptures:browse("scriptures:group:nt_gospels"))
        assert.equals(5, #gospels.books)
        assert.equals("馬太福音", gospels.books[1].title)

        local editions = assert(Scriptures:browse("scriptures:group:quran_editions"))
        assert.equals(3, #editions.books)
        assert.equals("epub", editions.books[1].file_type)

        local bad, bad_err = Scriptures:browse("scriptures:invalid:path")
        assert.is_nil(bad)
        assert.is_string(bad_err)
    end)

    it("supports offline bidirectional Traditional/Simplified search and MultiSearch", function()
        local bible_res = assert(Scriptures:search("创世记", 1))
        assert.is_truthy(#bible_res >= 1)
        assert.equals("創世記", bible_res[1].title)

        local dao_res = assert(Scriptures:search("清静经", 1))
        assert.is_truthy(#dao_res >= 1)
        assert.equals("太上老君說常清靜經", dao_res[1].title)

        local quran_res = assert(Scriptures:search("開端章", 1))
        assert.is_truthy(#quran_res >= 1)
        assert.equals("quran_sura_001", quran_res[1].id)

        local ms = MultiSearch.search("古兰经", { sources = { "scriptures" } })
        assert.is_truthy(#ms.books >= 1)
        assert.equals(0, #ms.errors)
    end)

    it("fetches and renders wiki_html scriptures with clean HTML and attribution", function()
        local books = assert(Scriptures:search("約翰三書", 1))
        local saved_html = nil
        local requested_url = nil
        Http.getBody = function(url)
            requested_url = url
            return '{"parse":{"title":"聖經 (和合本)/約翰三書","displaytitle":"約翰三書","text":{"*":"<div class=\\"mw-parser-output\\"><script>bad()</script><p>長老寫信給親愛的該猶。</p></div>"}}}'
                , nil, 200
        end
        Http.saveContent = function(content, dest)
            saved_html = content
            return dest, nil
        end

        local path, err = Scriptures:saveBook(books[1], "/tmp/3jn.html", "/tmp/3jn.part", {})
        assert.is_nil(err)
        assert.equals("/tmp/3jn.html", path)
        assert.matches("action=parse", requested_url)
        assert.matches("variant=zh%-tw", requested_url)
        assert.is_not_nil(saved_html:find("長老寫信給親愛的該猶。", 1, true))
        assert.is_nil(saved_html:find("<script>", 1, true))
        assert.is_not_nil(saved_html:find("CC BY-SA 4.0", 1, true))
        assert.is_not_nil(saved_html:find("1919 官話和合本", 1, true))
    end)

    it("routes ws_epub and enforces HTTPS allowlist on direct_epub", function()
        local dl_calls = {}
        Http.download = function(url, dest, opts)
            table.insert(dl_calls, { url = url, dest = dest, file_type = opts and opts.file_type })
            return dest, nil
        end

        local bao = assert(Scriptures:search("抱朴子", 1))[1]
        assert.equals("/tmp/bao.epub", assert(Scriptures:saveBook(bao, "/tmp/bao.epub", "/tmp/bao.part", {})))
        assert.matches("ws%-export%.wmcloud%.org", dl_calls[1].url)
        assert.equals("epub", dl_calls[1].file_type)

        local quran_full = assert(Scriptures:search("蘇萊曼審訂版", 1))[1]
        assert.equals("/tmp/q.epub", assert(Scriptures:saveBook(quran_full, "/tmp/q.epub", "/tmp/q.part", {})))
        assert.equals("https://quranenc.com/downloads/epub/chinese_suliman.epub", dl_calls[2].url)

        local bad_res, bad_err = Scriptures:saveBook({
            scripture_mode = "direct_epub",
            download_url = "https://evil.example/fake.epub",
        }, "/tmp/bad.epub", "/tmp/bad.part", {})
        assert.is_nil(bad_res)
        assert.is_string(bad_err)
    end)

    it("preserves QuranEnc translation verbatim with mandatory version attribution", function()
        local sura1 = assert(Scriptures:search("開端章", 1))[1]
        local saved_html = nil
        local requested_url = nil
        Http.getBody = function(url)
            requested_url = url
            return '{"result":[{"sura":"1","aya":"1","translation":"奉至仁至慈的安拉之名","footnotes":"測試註腳"},{"sura":"1","aya":"2","translation":"一切赞颂，全归安拉——全世界的主","footnotes":""}]}'
                , nil, 200
        end
        Http.saveContent = function(content, dest)
            saved_html = content
            return dest, nil
        end

        local path, err = Scriptures:saveBook(sura1, "/tmp/sura1.html", "/tmp/sura1.part", {})
        assert.is_nil(err)
        assert.equals("/tmp/sura1.html", path)
        assert.equals("https://quranenc.com/api/v1/translation/sura/chinese_suliman/1", requested_url)
        -- Must keep verbatim simplified/original text untouched per QuranEnc terms
        assert.is_not_nil(saved_html:find("一切赞颂，全归安拉——全世界的主", 1, true))
        assert.is_not_nil(saved_html:find("註：測試註腳", 1, true))
        assert.is_not_nil(saved_html:find("QuranEnc.com", 1, true))
        assert.is_not_nil(saved_html:find("v1.0.8", 1, true))
    end)
end)
