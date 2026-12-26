local helper = require("spec.helper")

describe("ZhUtil", function()
    local ZhUtil

    before_each(function()
        helper.reset()
        ZhUtil = require("kaijuan.util.zhutil")
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("converts Traditional Chinese to Simplified Chinese", function()
        assert.equals("三国演义", ZhUtil.toSimplified("三國演義"))
        assert.equals("红楼梦", ZhUtil.toSimplified("紅樓夢"))
        assert.equals("开卷有益", ZhUtil.toSimplified("開卷有益"))
    end)

    it("converts Simplified Chinese to Traditional Chinese", function()
        assert.equals("三國演義", ZhUtil.toTraditional("三国演义"))
        assert.equals("紅樓夢", ZhUtil.toTraditional("红楼梦"))
        assert.equals("設計模式", ZhUtil.toTraditional("设计模式"))
    end)

    it("expands query bidirectionally and deduplicates identical strings", function()
        local expanded = ZhUtil.expandQuery("三國演義")
        assert.same({ "三國演義", "三国演义" }, expanded)

        local from_simp = ZhUtil.expandQuery("三国演义")
        assert.same({ "三国演义", "三國演義" }, from_simp)

        local ascii = ZhUtil.expandQuery("Lua")
        assert.same({ "Lua" }, ascii)
    end)

    it("truncates strictly on UTF-8 character boundaries", function()
        -- 每個中文字 3 bytes：「三國演義」共 12 bytes
        assert.equals("三", ZhUtil.truncateUtf8("三國演義", 4))
        assert.equals("三", ZhUtil.truncateUtf8("三國演義", 5))
        assert.equals("三國", ZhUtil.truncateUtf8("三國演義", 6))
        assert.equals("三國演義", ZhUtil.truncateUtf8("三國演義", 12))
    end)

    it("cleans forbidden symbols and truncates safely for FAT32 filenames", function()
        local name = ZhUtil.cleanFileName("《紅樓夢》：曹雪芹 / 校注版?. ")
        assert.equals("紅樓夢 - 曹雪芹 校注版", name)

        local long_title = string.rep("書", 60) -- 180 bytes
        local cleaned = ZhUtil.cleanFileName(long_title, 20)
        assert.equals(6 * 3, #cleaned) -- 最多 6 個完整中文字
        assert.equals(string.rep("書", 6), cleaned)
    end)
end)
