-- 安全載入入口：使用 xpcall 保護，避免外掛載入錯誤影響 KOReader 啟動
local logger = require("logger")

local loaded, KaiJuan = xpcall(require, debug.traceback, "kaijuan")
if not loaded or type(KaiJuan) ~= "table" then
    logger.err("KaiJuan:", "無法載入開卷外掛：", tostring(KaiJuan))
    return nil
end

local orig_init = KaiJuan.init
function KaiJuan:init()
    local ok, err = xpcall(orig_init, debug.traceback, self)
    if not ok then
        logger.err("KaiJuan:", "開卷外掛啟動失敗：", tostring(err))
    end
end

return KaiJuan
