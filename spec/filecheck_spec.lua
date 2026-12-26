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
end)
