local helper = require("spec.helper")

describe("FileCheck", function()
    local FileCheck
    local Http

    before_each(function()
        helper.reset()
        FileCheck = require("kaijuan.util.filecheck")
        Http = require("kaijuan.util.http")
    end)

    after_each(function()
        FileCheck.setFreeSpaceCommand(nil)
        helper.cleanup()
    end)

    it("detects valid EPUB zip headers and complete tails", function()
        local p = helper.writeFile(helper.TMP_ROOT .. "/ok.epub", "PK\3\4dummy contentPK\5\6\0\0\0\0")
        assert.is_nil(FileCheck.problem(p, "epub"))
        assert.is_false(FileCheck.isCutOff(p))
    end)

    it("detects truncated EPUB zip files", function()
        local p = helper.writeFile(helper.TMP_ROOT .. "/cut.epub", "PK\3\4truncated without eocd")
        assert.is_nil(FileCheck.problem(p, "epub"))
        assert.is_true(FileCheck.isCutOff(p))
    end)

    it("detects HTML error pages disguised as ebooks", function()
        local p = helper.writeFile(helper.TMP_ROOT .. "/err.epub", "<!DOCTYPE html><html><title>502 Bad Gateway</title></html>")
        local kind, detail = FileCheck.problem(p, "epub")
        assert.equals("web page", kind)
        assert.equals("502 Bad Gateway", detail)
    end)

    it("detects valid and truncated PDFs", function()
        local ok_pdf = helper.writeFile(helper.TMP_ROOT .. "/ok.pdf", "%PDF-1.7\ncontent\n%%EOF\n")
        assert.is_nil(FileCheck.problem(ok_pdf, "pdf"))
        assert.is_false(FileCheck.isCutOff(ok_pdf))

        local cut_pdf = helper.writeFile(helper.TMP_ROOT .. "/cut.pdf", "%PDF-1.7\nincomplete")
        assert.is_true(FileCheck.isCutOff(cut_pdf))
    end)

    it("rejects HTML error page during Http.download and removes .part file", function()
        Http.setDownloadHandler(function(url, part_path)
            helper.writeFile(part_path, "<html><title>Error</title></html>")
            return true, nil, 200
        end)
        local dest = helper.TMP_ROOT .. "/book.epub"
        local saved, err = Http.download("https://example.org/book.epub", dest, { file_type = "epub" })
        assert.is_nil(saved)
        assert.matches("網頁", err)
        assert.is_nil(io.open(dest .. ".part", "rb"))
        assert.is_nil(io.open(dest, "rb"))
    end)

    it("saves valid EPUB and appends (2) when target already exists", function()
        Http.setDownloadHandler(function(url, part_path)
            helper.writeFile(part_path, "PK\3\4valid-epub-dataPK\5\6\0\0\0\0")
            return true, nil, 200
        end)
        local dest = helper.TMP_ROOT .. "/道德經.epub"
        helper.writeFile(dest, "existing")
        local saved, err = Http.download("https://example.org/book.epub", dest, { file_type = "epub" })
        assert.is_nil(err)
        assert.equals(helper.TMP_ROOT .. "/道德經 (2).epub", saved)
    end)

    it("parses POSIX df -Pk output and checks free disk space gracefully", function()
        local sample_df = "Filesystem 1024-blocks Used Available Capacity Mounted on\n"
            .. "/dev/mmcblk0p1 31457280 20971520 10485760 67% /mnt/us\n"
        assert.equals(10485760 * 1024, FileCheck.parseDfFreeBytes(sample_df))

        local multi_line_df = "Filesystem 1024-blocks Used Available Capacity Mounted on\n"
            .. "/dev/very/long/device/name\n"
            .. "    31457280 20971520 8192 99% /mnt/us\n"
        -- 第二行只有裝置名稱，第三行第 4 欄為 8192，但此行欄位只有 5 欄（前段換行），確認標準 POSIX -P 單行格式
        assert.is_nil(FileCheck.parseDfFreeBytes("Filesystem 1024-blocks Used Available Capacity Mounted on\n"))
        assert.is_nil(FileCheck.parseDfFreeBytes(""))
        assert.is_nil(FileCheck.parseDfFreeBytes(nil))
        assert.is_nil(FileCheck.parseDfFreeBytes(multi_line_df))

        local valid_df_3mb = "Filesystem 1024-blocks Used Available Capacity Mounted on\n"
            .. "/dev/disk1 100000 96928 3072 97% /\n"
        FileCheck.setFreeSpaceCommand(function()
            return valid_df_3mb
        end)
        local ok_known, info_known = FileCheck.checkDownloadSpace(helper.TMP_ROOT, 2 * 1024 * 1024)
        assert.is_false(ok_known)
        assert.equals(3 * 1024 * 1024, info_known.free_bytes)
        assert.equals(4 * 1024 * 1024, info_known.required_bytes)

        local ok_small, info_small = FileCheck.checkDownloadSpace(helper.TMP_ROOT, 512 * 1024)
        assert.is_true(ok_small)
        assert.equals(512 * 1024 + FileCheck.MIN_FREE_BYTES, info_small.required_bytes)

        local ok_unknown, info_unknown = FileCheck.checkDownloadSpace(helper.TMP_ROOT, nil)
        assert.is_false(ok_unknown)
        assert.equals(FileCheck.UNKNOWN_SIZE_MIN_FREE_BYTES, info_unknown.required_bytes)

        -- df 無法取得時優雅降級，不阻擋下載
        FileCheck.setFreeSpaceCommand(function()
            return nil
        end)
        local ok_fallback, info_fallback = FileCheck.checkDownloadSpace(helper.TMP_ROOT, 10 * 1024 * 1024)
        assert.is_true(ok_fallback)
        assert.is_nil(info_fallback)
    end)
end)
