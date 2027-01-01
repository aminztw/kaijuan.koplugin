local helper = require("spec.helper")

describe("Updater", function()
    local Updater
    local Http

    before_each(function()
        helper.reset()
        Updater = require("kaijuan.util.updater")
        Http = require("kaijuan.util.http")
    end)

    after_each(function()
        helper.cleanup()
    end)

    it("compares semantic version strings accurately", function()
        assert.equals(-1, Updater.compareVersions("1.0.0", "1.0.1"))
        assert.equals(0, Updater.compareVersions("v1.0.0", "1.0.0"))
        assert.equals(-1, Updater.compareVersions("1.2.0", "1.10.0"))
        assert.equals(1, Updater.compareVersions("2.0.0", "1.9.9"))
        assert.equals(0, Updater.compareVersions("1.0.0-beta", "1.0.0"))
    end)

    it("parses plugin-manifest.json with BOM and handles invalid JSON", function()
        local sample = "\239\187\191"
            .. [[
            {
              "schema_version": 1,
              "version": "1.2.0",
              "tag": "v1.2.0",
              "zip_url": "https://example.test/kaijuan.koplugin.zip",
              "zip_size_bytes": 154624,
              "release_notes_i18n": {
                "zh_TW": "開卷文獻庫 v1.2.0 更新",
                "en": "KaiJuan v1.2.0"
              }
            }
            ]]
        local info, err = Updater.parseManifest(sample)
        assert.is_nil(err)
        assert.equals("1.2.0", info.version)
        assert.equals("v1.2.0", info.tag)
        assert.equals("開卷文獻庫 v1.2.0 更新", info.notes)
        assert.equals(154624, info.zip_size_bytes)

        local bad, bad_err = Updater.parseManifest("not-json")
        assert.is_nil(bad)
        assert.is_not_nil(bad_err)

        local missing_ver, mv_err = Updater.parseManifest('{"tag":"v1.0.0"}')
        assert.is_nil(missing_ver)
        assert.is_not_nil(mv_err)
    end)

    it("checks latest version via Http and detects up-to-date, update available, and offline error", function()
        Http.setHandler(function(url)
            assert.equals(Updater.MANIFEST_URL, url)
            return '{"version":"1.0.0","tag":"v1.0.0"}', nil, 200, url
        end)
        local cur_info, cur_err = Updater.check("1.0.0")
        assert.is_nil(cur_err)
        assert.is_false(cur_info.has_update)

        Http.setHandler(function(url)
            return '{"version":"1.1.0","tag":"v1.1.0","release_notes_i18n":{"zh_TW":"新版發布"}}', nil, 200, url
        end)
        local new_info, new_err = Updater.check("1.0.0")
        assert.is_nil(new_err)
        assert.is_true(new_info.has_update)
        assert.equals("1.1.0", new_info.version)
        assert.equals("新版發布", new_info.notes)

        Http.setHandler(function(url)
            return nil, "無法連線至伺服器", nil, url
        end)
        local fail_info, fail_err = Updater.check("1.0.0")
        assert.is_nil(fail_info)
        assert.is_not_nil(fail_err)
    end)

    it("validates SHA-256 and HTTPS flag in parseManifest", function()
        local good_sha = string.rep("a", 64)
        local info, err = Updater.parseManifest(string.format(
            '{"version":"2.0.0","tag":"v2.0.0","zip_url":"https://example.test/kj.zip","zip_sha256":"%s","zip_size_bytes":1024}',
            good_sha:upper()
        ))
        assert.is_nil(err)
        assert.equals(good_sha, info.zip_sha256)
        assert.is_true(info.zip_url_safe)

        local insecure = Updater.parseManifest(string.format(
            '{"version":"2.0.0","zip_url":"http://example.test/kj.zip","zip_sha256":"%s"}',
            good_sha
        ))
        assert.is_false(insecure.zip_url_safe)

        local bad_sha = Updater.parseManifest(
            '{"version":"2.0.0","zip_url":"https://example.test/kj.zip","zip_sha256":"short"}'
        )
        assert.is_nil(bad_sha.zip_sha256)
    end)

    it("installs OTA update atomically, rejects bad checksum/syntax, and rolls back on swap failure", function()
        local ok_lfs, lfs = pcall(require, "lfs")
        if not ok_lfs then
            return
        end

        local tmp_root = helper.tmpdir("kaijuan_ota_")
        local plugin_dir = tmp_root .. "/kaijuan.koplugin"
        local zip_src_dir = tmp_root .. "/src/kaijuan.koplugin"
        os.execute(string.format("mkdir -p %q %q %q %q", plugin_dir, zip_src_dir .. "/ui", zip_src_dir .. "/util", tmp_root .. "/src"))

        local function writeFile(path, content)
            local f = assert(io.open(path, "wb"))
            f:write(content)
            f:close()
        end

        local function buildZip(target_zip, bad_lua)
            writeFile(zip_src_dir .. "/_meta.lua", 'return { version = "2.0.0" }\n')
            writeFile(zip_src_dir .. "/main.lua", 'return {}\n')
            writeFile(zip_src_dir .. "/kaijuan.lua", 'return {}\n')
            writeFile(zip_src_dir .. "/kaijuan_loader.lua", 'return {}\n')
            writeFile(zip_src_dir .. "/version.txt", '2.0.0\n')
            writeFile(zip_src_dir .. "/ui/homeview.lua", bad_lua and 'local x = (\n' or 'return {}\n')
            writeFile(zip_src_dir .. "/util/http.lua", 'return {}\n')
            writeFile(zip_src_dir .. "/util/updater.lua", 'return {}\n')
            os.remove(target_zip)
            local ok = os.execute(string.format("cd %q && zip -q -r %q kaijuan.koplugin", tmp_root .. "/src", target_zip))
            assert.is_true(ok == 0 or ok == true)
        end

        writeFile(plugin_dir .. "/version.txt", "1.7.0\n")
        local good_zip = tmp_root .. "/good.zip"
        buildZip(good_zip, false)
        local good_sha = assert(Updater.sha256File(good_zip))

        local function copyFile(src, dst)
            local sf = assert(io.open(src, "rb"))
            local data = sf:read("*a")
            sf:close()
            writeFile(dst, data)
            return dst
        end

        -- 1. Rejects checksum mismatch without touching live plugin_dir
        local ok_bad_sha, err_bad_sha = Updater.installUpdate({
            version = "2.0.0",
            tag = "v2.0.0",
            zip_url = "https://example.test/kaijuan.koplugin.zip",
            zip_sha256 = string.rep("0", 64),
        }, {
            plugin_dir = plugin_dir,
            lfs = lfs,
            download_fn = function(_, dst) return copyFile(good_zip, dst) end,
        })
        assert.is_false(ok_bad_sha)
        assert.equals("checksum_mismatch", err_bad_sha)
        local ver_after_fail = io.open(plugin_dir .. "/version.txt", "rb"):read("*a")
        assert.equals("1.7.0\n", ver_after_fail)

        -- 2. Rejects Lua syntax error in staged archive
        local bad_lua_zip = tmp_root .. "/bad_lua.zip"
        buildZip(bad_lua_zip, true)
        local bad_lua_sha = assert(Updater.sha256File(bad_lua_zip))
        local ok_bad_lua, err_bad_lua = Updater.installUpdate({
            version = "2.0.0",
            tag = "v2.0.0",
            zip_url = "https://example.test/kaijuan.koplugin.zip",
            zip_sha256 = bad_lua_sha,
        }, {
            plugin_dir = plugin_dir,
            lfs = lfs,
            download_fn = function(_, dst) return copyFile(bad_lua_zip, dst) end,
        })
        assert.is_false(ok_bad_lua)
        assert.is_truthy(tostring(err_bad_lua):find("lua_syntax_error", 1, true))

        -- 3. Rolls back cleanly if swap rename fails
        local rename_calls = 0
        local ok_rb, err_rb = Updater.installUpdate({
            version = "2.0.0",
            tag = "v2.0.0",
            zip_url = "https://example.test/kaijuan.koplugin.zip",
            zip_sha256 = good_sha,
        }, {
            plugin_dir = plugin_dir,
            lfs = lfs,
            download_fn = function(_, dst) return copyFile(good_zip, dst) end,
            rename_fn = function(src, dst)
                rename_calls = rename_calls + 1
                if rename_calls == 2 then
                    return nil, "mock_swap_error"
                end
                return os.rename(src, dst)
            end,
        })
        assert.is_false(ok_rb)
        assert.is_truthy(tostring(err_rb):find("swap_failed", 1, true))
        local ver_after_rb = io.open(plugin_dir .. "/version.txt", "rb"):read("*a")
        assert.equals("1.7.0\n", ver_after_rb)

        -- 4. Succeeds atomically and replaces version.txt with 2.0.0
        local ok_inst, res_inst = Updater.installUpdate({
            version = "2.0.0",
            tag = "v2.0.0",
            zip_url = "https://example.test/kaijuan.koplugin.zip",
            zip_sha256 = good_sha,
        }, {
            plugin_dir = plugin_dir,
            lfs = lfs,
            download_fn = function(_, dst) return copyFile(good_zip, dst) end,
        })
        assert.is_true(ok_inst)
        assert.equals("2.0.0", res_inst.version)
        local ver_after_ok = io.open(plugin_dir .. "/version.txt", "rb"):read("*a")
        assert.equals("2.0.0\n", ver_after_ok)

        -- 5. Blocks read-only system partition paths
        local can_sys, sys_err = Updater.canSelfUpdate({ plugin_dir = "/system/koreader/plugins/kaijuan.koplugin" })
        assert.is_false(can_sys)
        assert.equals("read_only_system_dir", sys_err)

        os.execute(string.format("rm -rf %q", tmp_root))
    end)
end)
