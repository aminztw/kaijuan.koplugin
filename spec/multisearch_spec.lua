local helper = require("spec.helper")

describe("MultiSearch", function()
    local MultiSearch
    local Sources

    before_each(function()
        helper.reset()
        MultiSearch = require("kaijuan.api.multisearch")
        Sources = require("kaijuan.api.sources")
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("expands Traditional/Simplified queries, deduplicates results, and isolates source errors", function()
        local calls = {}
        Sources.registerDynamic("mock_ok", {
            ID = "mock_ok",
            NAME = "Mock OK",
            search = function(__, q)
                table.insert(calls, q)
                if q == "三國演義" then
                    return {
                        { id = "1", source = "mock_ok", title = "三國演義", display_title = "三國演義" },
                    }, nil, 2
                end
                return {
                    { id = "1", source = "mock_ok", title = "三國演義", display_title = "三國演義" },
                    { id = "2", source = "mock_ok", title = "三国演义校注", display_title = "三国演义校注" },
                }, nil, nil
            end,
        })
        Sources.registerDynamic("mock_fail", {
            ID = "mock_fail",
            NAME = "Mock Fail",
            search = function()
                return nil, "連線逾時"
            end,
        })

        local res = MultiSearch.search("三國演義", {
            sources = { "mock_ok", "mock_fail" },
            expand_zh = true,
        })

        assert.same({ "三國演義", "三国演义" }, calls)
        assert.equals(2, #res.books)
        assert.equals(1, #res.errors)
        assert.equals("mock_fail", res.errors[1].source_id)
        assert.equals("連線逾時", res.errors[1].error)
        assert.equals(2, res.next_pages.mock_ok.page)
    end)

    it("tags folders with source_id and supports deterministic loadMore pagination", function()
        local calls = {}
        Sources.registerDynamic("mock_opds", {
            ID = "mock_opds",
            NAME = "Mock OPDS",
            search = function(__, q, page)
                table.insert(calls, q .. ":" .. tostring(page))
                if page == 1 then
                    return {
                        { id = "b1", source = "mock_opds", title = "紅樓夢", display_title = "紅樓夢" },
                    },
                        nil,
                        2,
                        {
                            { id = "f1", title = "古典文學", url = "http://example.test/opds/classics" },
                        }
                end
                return {
                    { id = "b1", source = "mock_opds", title = "紅樓夢", display_title = "紅樓夢" },
                    { id = "b2", source = "mock_opds", title = "紅樓夢續", display_title = "紅樓夢續" },
                },
                    nil,
                    nil,
                    {}
            end,
        })

        local first = MultiSearch.search("紅樓夢", {
            sources = { "mock_opds" },
            expand_zh = false,
        })
        assert.equals(1, #first.folders)
        assert.equals("mock_opds", first.folders[1].source_id)
        assert.equals(2, first.next_pages.mock_opds.page)

        local more = MultiSearch.loadMore(first.next_pages)
        assert.same({ "紅樓夢:1", "紅樓夢:2" }, calls)
        assert.equals(2, #more.books)
        assert.is_nil(more.next_pages.mock_opds)
    end)

    it("calls SELF_EXPANDS_ZH sources only once even when expand_zh is enabled", function()
        local calls = {}
        Sources.registerDynamic("mock_self_zh", {
            ID = "mock_self_zh",
            NAME = "Mock Self ZH",
            SELF_EXPANDS_ZH = true,
            search = function(__, q, page)
                table.insert(calls, q .. ":" .. tostring(page))
                return {
                    { id = "s1", source = "mock_self_zh", title = "臺灣歷史", display_title = "臺灣歷史" },
                },
                    nil,
                    nil
            end,
        })

        local res = MultiSearch.search("臺灣", {
            sources = { "mock_self_zh" },
            expand_zh = true,
        })
        assert.same({ "臺灣:1" }, calls)
        assert.equals(1, #res.books)
    end)
end)
