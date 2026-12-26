# 開卷（KaiJuan）

專為**合法中文電子書**設計的 KOReader 外掛。支援繁簡雙向搜尋、UTF-8 中文安全檔名、以及 OPDS 多層分類瀏覽。

## 支援書源

1. **維基文庫（Chinese Wikisource）**
   - 透過 MediaWiki API 搜尋公領域古籍、近代文學與史料。
   - 透過官方 **WS-Export** 匯出為乾淨的 EPUB 3 或 TXT（即時打包，逾時設為 90 秒）。
2. **Project Gutenberg（古騰堡計畫中文館藏）**
   - 透過 OPDS 固定篩選中文（`l.zh`），支援直接瀏覽與關鍵字搜尋。
   - 自動排除有聲書，支援 EPUB、MOBI、TXT。
3. **Internet Archive（中文免借閱公開文本）**
   - 透過 `advancedsearch.php` 強制排除借閱限制項目（`NOT access-restricted-item:true`），鎖定中文（`chi` / `zho` / `Chinese`）。
   - 下載前透過 `/metadata/<identifier>/files` 過濾私有檔案並挑選最佳格式，提供 MD5 與檔案大小資訊。
4. **自訂 OPDS 書庫（Calibre / Calibre-Web / Kavita / Komga / 靜態 OPDS）**
   - 支援自動探索 OPDS Feed 與 OpenSearch 搜尋範本（自動補 `/opds` 重試）。
   - 支援 **Navigation Feed 多層分類瀏覽**（資料夾推入堆疊與返回上層）以及書籍 Acquisition 下載。
   - 支援 HTTP 基本驗證（透過暫存 curl config 傳遞，不暴露在命令列參數或日誌中）。

## 中文專屬優化

- **繁簡雙向搜尋**：內建常用繁簡字對照表，輸入繁體或簡體時自動擴展查詢並去重。
- **UTF-8 安全檔名截斷**：依 UTF-8 字元邊界截斷檔名，避免多位元組中文字被切斷造成亂碼或 FAT32 寫入失敗。
- **下載安全檢查**：先寫入 `.part` 暫存檔，驗證檔案魔術位元組與完整性（阻擋 HTML/JSON 錯誤頁及截斷的 EPUB/PDF），通過後才改名寫入。

## 安裝方式

將 `kaijuan.koplugin` 資料夾複製到 KOReader 的 `plugins/` 目錄下（例如 Kindle 的 `/mnt/us/koreader/plugins/kaijuan.koplugin`），重新啟動 KOReader 後即可在「搜尋」選單中找到 **開卷 (KaiJuan)**。

## 開發與測試

專案內建零相依 LuaJIT 測試執行器，同時相容 `busted` 語法：

```bash
# 使用系統 luajit 執行全部離線單元測試
luajit test.lua

# 若環境有安裝 busted 亦可直接執行
busted
```

程式碼格式與 lint 設定位於 `stylua.toml` 與 `.luacheckrc`。

## 致謝與授權

本專案參考了 [KindleFetch.koplugin](https://github.com/william-spongberg/KindleFetch.koplugin)（MIT License）的架構設計思路，並重新設計為專注合法中文書源的精簡實作。

本專案採用 [MIT License](LICENSE) 授權。
