local helper = require("spec.helper")

local function readFile(path)
    local fh = assert(io.open(path, "rb"))
    local data = fh:read("*a")
    fh:close()
    return data
end

local function fileExists(path)
    local fh = io.open(path, "rb")
    if fh then
        fh:close()
        return true
    end
    return false
end

describe("IndexStore & Book Source Folders", function()
    local IndexStore
    local Http
    local Book
    local Format
    local Settings

    before_each(function()
        helper.reset()
        IndexStore = require("kaijuan.util.index_store")
        Http = require("kaijuan.util.http")
        Book = require("kaijuan.api.book")
        Format = require("kaijuan.ui.format")
        Settings = require("kaijuan.settings.settings")
        IndexStore._setCacheDirForTest(helper.TMP_ROOT .. "/idx_cache")
    end)

    after_each(function()
        IndexStore._setCacheDirForTest(nil)
        helper.cleanup()
    end)

    it("falls back to builtin on schema mismatch, older cache, and corrupted JSON; adopts newer valid cache", function()
        local builtin_path = helper.TMP_ROOT .. "/builtin.json"
        local cache_path = helper.TMP_ROOT .. "/cache.json"
        local builtin_json = '{"schema_version":1,"generated_at":"2026-12-20T00:00:00Z","items":[{"id":1}]}'
        helper.writeFile(builtin_path, builtin_json)

        -- 1. schema_version 不符 -> 退回內建檔
        helper.writeFile(cache_path, '{"schema_version":2,"generated_at":"2026-12-28T00:00:00Z","items":[{"id":2}]}')
        local b1, s1 = IndexStore.loadBest({ builtin_path = builtin_path, cache_path = cache_path })
        assert.equals("builtin", s1)
        assert.equals(builtin_json, b1)

        -- 2. 快取時間較舊 -> 退回內建檔
        helper.writeFile(cache_path, '{"schema_version":1,"generated_at":"2026-12-10T00:00:00Z","items":[{"id":2}]}')
        local b2, s2 = IndexStore.loadBest({ builtin_path = builtin_path, cache_path = cache_path })
        assert.equals("builtin", s2)
        assert.equals(builtin_json, b2)

        -- 3. 快取 JSON 損毀 -> 靜默退回內建檔
        helper.writeFile(cache_path, "{broken json")
        local b3, s3 = IndexStore.loadBest({ builtin_path = builtin_path, cache_path = cache_path })
        assert.equals("builtin", s3)
        assert.equals(builtin_json, b3)

        -- 4. schema_version 相符且 generated_at 嚴格較新 -> 採用快取檔
        local newer_json = '{"schema_version":1,"generated_at":"2026-12-28T00:00:00Z","items":[{"id":99}]}'
        helper.writeFile(cache_path, newer_json)
        local b4, s4, m4, d4 = IndexStore.loadBest({ builtin_path = builtin_path, cache_path = cache_path })
        assert.equals("cache", s4)
        assert.equals(newer_json, b4)
        assert.equals(1, m4.count)
        assert.is_table(d4)
        assert.equals(99, d4.items[1].id)
    end)

    it("writes remote index atomically, rejects invalid/empty JSON, preserves old cache, and cleans .part", function()
        local valid_old = '{"schema_version":1,"generated_at":"2026-12-20T00:00:00Z","items":[{"id":1}]}'
        local cache_path = IndexStore.cachePath("test_index.json")
        os.execute('mkdir -p "' .. IndexStore.getCacheDir() .. '"')
        helper.writeFile(cache_path, valid_old)

        -- 1. 無效 JSON：不覆蓋舊檔且刪除 .part
        Http.setHandler(function(url)
            return "{not valid json", nil, 200, url
        end)
        local ok1, __, err1 = IndexStore.updateRemoteIndex("test_index.json", "https://example.org/idx.json")
        assert.is_false(ok1)
        assert.is_not_nil(err1)
        assert.equals(valid_old, readFile(cache_path))
        assert.is_false(fileExists(cache_path .. ".part"))

        -- 2. 空 items 陣列：不覆蓋舊檔且刪除 .part
        Http.setHandler(function(url)
            return '{"schema_version":1,"generated_at":"2026-12-28T00:00:00Z","items":[]}', nil, 200, url
        end)
        local ok2, __, err2 = IndexStore.updateRemoteIndex("test_index.json", "https://example.org/idx.json")
        assert.is_false(ok2)
        assert.is_not_nil(err2)
        assert.equals(valid_old, readFile(cache_path))
        assert.is_false(fileExists(cache_path .. ".part"))

        -- 3. 合法新索引：原子覆蓋成功
        local valid_new = '{"schema_version":1,"generated_at":"2026-12-28T00:00:00Z","items":[{"id":1},{"id":2}]}'
        Http.setHandler(function(url)
            return valid_new, nil, 200, url
        end)
        local ok3, meta3, err3 = IndexStore.updateRemoteIndex("test_index.json", "https://example.org/idx.json")
        assert.is_true(ok3)
        assert.is_nil(err3)
        assert.equals(2, meta3.count)
        assert.equals(valid_new, readFile(cache_path))
        assert.is_false(fileExists(cache_path .. ".part"))
    end)

    it("supports source subfolders with backward compatibility for legacy root files", function()
        assert.is_true(Settings:getGroupBySource())
        local base = helper.TMP_ROOT .. "/dl_root"
        local book = Book.new("wikisource", { title = "道德經", file_type = "epub" })

        local grouped_path = Book.path(book, base, true)
        assert.equals(base .. "/維基文庫/道德經.epub", grouped_path)
        assert.equals(base .. "/道德經.epub", Book.path(book, base, false))

        -- 舊版根目錄檔案仍應被 existingPath 偵測到
        Book.ensureDir(base .. "/維基文庫")
        helper.writeFile(base .. "/道德經.epub", "legacy")
        assert.equals(base .. "/道德經.epub", Book.existingPath(book, base, true))

        -- 子資料夾檔案優先回傳
        helper.writeFile(grouped_path, "grouped")
        assert.equals(grouped_path, Book.existingPath(book, base, true))

        -- HTTP 404 友好提示包含更新本地索引建議
        assert.matches("更新本地索引", Format.friendlyError("HTTP 404"))

        -- custom_subdir 防護路徑穿越（移除 .. 與 . 片段與反斜線）
        assert.equals(
            base .. "/etc/passwd",
            Book.targetDir({ source = "moex", custom_subdir = "../../etc\\passwd" }, base, true)
        )
        assert.equals(
            base .. "/維基文庫",
            Book.targetDir({ source = "wikisource", custom_subdir = ".././" }, base, true)
        )
    end)

    it("loads versioned split JSON with u-hash validation, caching, and invalidation", function()
        local Cache = require("kaijuan.util.cache")
        local mem = Cache.new(60, 4)
        local fetches = 0
        Http.setHandler(function(url)
            fetches = fetches + 1
            if fetches == 1 then
                return '{"u":"hash0001","items":[1,2]}', nil, 200, url
            end
            return '{"u":"hash0002","items":[1,2,3]}', nil, 200, url
        end)

        local opts1 = {
            mem_cache = mem,
            mem_key = "split_a",
            cache_rel = "splits/a.json",
            url = "https://example.org/splits/a.json",
            expected_u = "hash0001",
        }
        -- 1. 首次未快取 -> 遠端下載並寫入本機快取
        assert.is_nil(IndexStore.readVersionedLocal(opts1))
        local doc1, err1 = IndexStore.loadVersionedJson(opts1)
        assert.is_nil(err1)
        assert.equals(1, fetches)
        assert.equals(2, #doc1.items)

        -- 2. 清除記憶體快取後仍可由磁碟快取離線讀取（u 相符）
        mem:clear()
        local doc1_disk, err1_disk = IndexStore.loadVersionedJson(opts1)
        assert.is_nil(err1_disk)
        assert.equals(1, fetches)
        assert.equals("hash0001", doc1_disk.u)

        -- 3. expected_u 變更 -> 視為過期並重新抓取更新
        local opts2 = {
            mem_cache = mem,
            mem_key = "split_a",
            cache_rel = "splits/a.json",
            url = "https://example.org/splits/a.json",
            expected_u = "hash0002",
        }
        assert.is_nil(IndexStore.readVersionedLocal(opts2))
        local doc2, err2 = IndexStore.loadVersionedJson(opts2)
        assert.is_nil(err2)
        assert.equals(2, fetches)
        assert.equals(3, #doc2.items)
    end)
end)
