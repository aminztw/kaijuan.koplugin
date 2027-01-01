-- 宗教經典書庫（整合佛教 CBETA、道教正統道藏精選、基督教和合本聖經 66 卷與伊斯蘭教古蘭經 114 章）單元測試
local helper = require("spec.helper")
local Scriptures
local Cbeta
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
        Cbeta = require("kaijuan.api.cbeta")
        Sources = require("kaijuan.api.sources")
        MultiSearch = require("kaijuan.api.multisearch")
        Http = require("kaijuan.util.http")
        Scriptures.clearCache()
        Cbeta.clearCache()
        orig_getBody = Http.getBody
        orig_download = Http.download
        orig_saveContent = Http.saveContent
    end)

    after_each(function()
        Http.getBody = orig_getBody
        Http.download = orig_download
        Http.saveContent = orig_saveContent
        Scriptures.clearCache()
        Cbeta.clearCache()
        helper.cleanup()
    end)

    it("registers scriptures in Sources (10 top-level), keeps cbeta lookup compat, and loads 211 items", function()
        assert.equals(Scriptures, Sources.get("scriptures"))
        assert.equals(Cbeta, Sources.get("cbeta"))
        assert.equals(10, #Sources.allIds())
        assert.is_false(Scriptures:needsOnline(""))

        local items, err = Scriptures.loadIndex()
        assert.is_nil(err)
        assert.equals(211, #items)

        local counts = { bible = 0, daozang = 0, quran = 0 }
        local bible_featured = 0
        for __, it in ipairs(items) do
            counts[it.tradition] = (counts[it.tradition] or 0) + 1
            if it.tradition == "bible" and it.featured == true then
                bible_featured = bible_featured + 1
            end
        end
        assert.equals(66, counts.bible)
        assert.equals(28, counts.daozang)
        assert.equals(117, counts.quran)
        assert.equals(7, bible_featured)
    end)

    it("browses 4 traditions including delegated CBETA, Bible featured, Daoist classics, and Quran books_first", function()
        local root, root_err = Scriptures:browse("")
        assert.is_nil(root_err)
        assert.equals("宗教經典書庫", root.title)
        assert.equals(4, #root.folders)
        assert.equals("scriptures:trad:buddhism", root.folders[1].url)
        assert.equals("scriptures:trad:daozang", root.folders[2].url)
        assert.equals("scriptures:trad:bible", root.folders[3].url)
        assert.equals("scriptures:trad:quran", root.folders[4].url)

        -- Delegated Buddhism -> CBETA categories and multi-juan folders
        local bud = assert(Scriptures:browse("scriptures:trad:buddhism"))
        assert.is_truthy(#bud.folders >= 8)
        local feat_bud = assert(Scriptures:browse("cbeta:cat:featured"))
        assert.is_truthy(#feat_bud.books >= 5)
        assert.equals("cbeta", feat_bud.books[1].source)

        -- Bible: featured group first + 5 canonical groups
        local bible_groups = assert(Scriptures:browse("scriptures:trad:bible"))
        assert.equals(6, #bible_groups.folders)
        assert.equals("scriptures:group:bible_featured", bible_groups.folders[1].url)
        local bible_feat = assert(Scriptures:browse("scriptures:group:bible_featured"))
        assert.equals(7, #bible_feat.books)
        assert.equals("scriptures", bible_feat.books[1].source)
        assert.is_true(bible_feat.books[1].is_local_html)

        -- Daoism: includes 道德經 & 莊子
        local dao_groups = assert(Scriptures:browse("scriptures:trad:daozang"))
        assert.equals(3, #dao_groups.folders)
        local dao_classics = assert(Scriptures:browse("scriptures:group:dao_classics"))
        assert.equals(7, #dao_classics.books)
        assert.equals("道德經", dao_classics.books[1].title)
        assert.equals("莊子", dao_classics.books[2].title)
        assert.is_false(dao_classics.books[1].is_local_html)

        -- Quran: 3 direct-download editions surfaced on top with books_first + 4 chapter range folders
        local quran = assert(Scriptures:browse("scriptures:trad:quran"))
        assert.is_true(quran.books_first)
        assert.equals(3, #quran.books)
        assert.equals(4, #quran.folders)
        assert.equals("epub", quran.books[1].file_type)
        assert.is_false(quran.books[1].is_local_html)

        local bad, bad_err = Scriptures:browse("scriptures:invalid:path")
        assert.is_nil(bad)
        assert.is_string(bad_err)
    end)

    it("supports unified offline search across CBETA, Daozang, Bible, and Quran", function()
        local bud_res = assert(Scriptures:search("金剛經", 1))
        assert.is_truthy(#bud_res >= 1)
        assert.equals("cbeta", bud_res[1].source)

        local bible_res = assert(Scriptures:search("创世记", 1))
        assert.is_truthy(#bible_res >= 1)
        assert.equals("創世記", bible_res[1].title)
        assert.equals("scriptures", bible_res[1].source)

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
        assert.is_true(books[1].is_local_html)
        assert.equals("scriptures", books[1].source)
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

    it("resolves ws_epub / direct_epub via resolveDownload and enforces HTTPS allowlist", function()
        local bao = assert(Scriptures:search("抱朴子", 1))[1]
        local bao_url, bao_err, bao_opts = Scriptures:resolveDownload(bao)
        assert.is_nil(bao_err)
        assert.matches("ws%-export%.wmcloud%.org", bao_url)
        assert.equals("epub", bao_opts.file_type)

        local quran_full = assert(Scriptures:search("蘇萊曼審訂版", 1))[1]
        local q_url, q_err = Scriptures:resolveDownload(quran_full)
        assert.is_nil(q_err)
        assert.equals("https://quranenc.com/downloads/epub/chinese_suliman.epub", q_url)

        local bad_url, bad_err = Scriptures:resolveDownload({
            scripture_mode = "direct_epub",
            download_url = "https://evil.example/fake.epub",
        })
        assert.is_nil(bad_url)
        assert.is_string(bad_err)
    end)

    it("preserves QuranEnc translation verbatim with mandatory version attribution", function()
        local sura1 = assert(Scriptures:search("開端章", 1))[1]
        assert.is_true(sura1.is_local_html)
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
        assert.is_not_nil(saved_html:find("一切赞颂，全归安拉——全世界的主", 1, true))
        assert.is_not_nil(saved_html:find("註：測試註腳", 1, true))
        assert.is_not_nil(saved_html:find("QuranEnc.com", 1, true))
        assert.is_not_nil(saved_html:find("v1.0.8", 1, true))
    end)
end)
