-- 書籍詳情與下載對話框：驗證檔案後提供一鍵「立即閱讀」
local UIManager = require("ui/uimanager")
local ConfirmBox = require("ui/widget/confirmbox")
local InfoMessage = require("ui/widget/infomessage")
local Book = require("api.book")
local Sources = require("api.sources")
local Settings = require("settings.settings")
local Http = require("util.http")
local StringUtil = require("util.stringutil")

local BookDialog = {}

function BookDialog.show(book, on_open_book)
    local source = Sources.get(book.source)
    local source_name = source and source.NAME or book.source
    local details = StringUtil.joinDetails(
        book.authors,
        source_name,
        book.file_type and book.file_type:upper() or nil,
        book.file_size,
        book.year
    )
    local text = book.display_title .. "\n" .. details
    if StringUtil.assertValidString(book.description) then
        text = text .. "\n\n" .. StringUtil.shorten(book.description, 160)
    end

    UIManager:show(ConfirmBox:new {
        text = text,
        ok_text = "下載",
        cancel_text = "關閉",
        ok_callback = function()
            if not source then
                UIManager:show(InfoMessage:new { text = "找不到對應的書源：" .. tostring(book.source) })
                return
            end

            local waiting = InfoMessage:new { text = "正在取得下載連結…" }
            UIManager:show(waiting)

            local download_url, resolve_err, opts = source:resolveDownload(book)
            UIManager:close(waiting)
            if not download_url then
                UIManager:show(InfoMessage:new {
                    text = "無法取得下載連結：" .. tostring(resolve_err),
                })
                return
            end

            opts = opts or {}
            opts.file_type = opts.file_type or book.file_type

            local dl_msg = InfoMessage:new {
                text = string.format("正在下載《%s》…", book.display_title),
            }
            UIManager:show(dl_msg)

            local dest_path = Book.path(book, Settings:getDownloadDir())
            local saved_path, dl_err = Http.download(download_url, dest_path, opts)
            UIManager:close(dl_msg)

            if not saved_path then
                UIManager:show(InfoMessage:new {
                    text = "下載失敗：" .. tostring(dl_err),
                })
                return
            end

            UIManager:show(ConfirmBox:new {
                text = string.format("下載完成！\n%s", saved_path),
                ok_text = "立即閱讀",
                cancel_text = "留在書架",
                ok_callback = function()
                    if on_open_book then
                        on_open_book(saved_path)
                    end
                end,
            })
        end,
    })
end

return BookDialog
