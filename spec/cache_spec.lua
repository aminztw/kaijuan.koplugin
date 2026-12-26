local helper = require("spec.helper")

describe("Cache", function()
    local Cache
    local orig_time
    local fake_now

    before_each(function()
        helper.reset()
        Cache = require("kaijuan.util.cache")
        orig_time = os.time
        fake_now = 1000
        os.time = function()
            return fake_now
        end
    end)

    after_each(function()
        os.time = orig_time
        helper.cleanup()
    end)

    it("expires entries after TTL and removes expired keys from order list", function()
        local c = Cache.new(60, 2)
        c:set("a", 1)
        fake_now = 1030
        assert.equals(1, c:get("a"))

        fake_now = 1060
        assert.is_nil(c:get("a"))
        assert.equals(0, #c.order)

        c:set("a", 2)
        c:set("b", 3)
        assert.same({ "a", "b" }, c.order)
        assert.equals(2, c:get("a"))
        assert.equals(3, c:get("b"))
    end)

    it("evicts oldest entry when exceeding max_entries and deduplicates overwritten keys", function()
        local c = Cache.new(300, 2)
        c:set("a", 1)
        c:set("b", 2)
        -- 覆寫 "a" 會更新順序，不產生重複鍵
        c:set("a", 10)
        assert.same({ "b", "a" }, c.order)

        -- 加入 "c" 會淘汰最舊的 "b"，保留 "a" 與 "c"
        c:set("c", 3)
        assert.is_nil(c:get("b"))
        assert.equals(10, c:get("a"))
        assert.equals(3, c:get("c"))

        c:clear()
        assert.is_nil(c:get("a"))
        assert.equals(0, #c.order)
    end)
end)
