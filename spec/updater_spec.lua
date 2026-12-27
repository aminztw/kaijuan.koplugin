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
end)
