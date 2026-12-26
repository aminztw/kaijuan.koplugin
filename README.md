# 中文書城（KaiJuan）

專為**合法中文電子書**設計的 KOReader 外掛。支援繁簡雙向搜尋、UTF-8 中文安全檔名、以及 OPDS 多層分類瀏覽。

## 支援書源

1. **寶島書庫（epub.tw）**
   - 內建 `https://www.epub.tw/opds.xml` 靜態 OPDS 1.2 目錄，精選台灣創用 CC 與公領域繁體中文 EPUB。
   - 支援依分類「逛書架」、快取關鍵字搜尋；對於標記為外部網頁取得的書目（如 Kobo / Gumroad），會清楚顯示取得網址而非誤下載 HTML。
2. **維基文庫（Chinese Wikisource）**
   - 透過 MediaWiki API 搜尋公領域古籍、近代文學與史料，並提供「逛書架」分類瀏覽（必讀古典名著、古典小說、古典詩集、宋詞與詞集、古代歷史、諸子百家）。
   - 透過官方 **WS-Export** 匯出為乾淨的 EPUB 3 或 TXT（即時打包，逾時設為 90 秒）。
3. **古騰堡中文書庫（Project Gutenberg 中文館藏）**
   - 透過 OPDS 固定篩選中文（`l.zh`），支援直接瀏覽與關鍵字搜尋。
   - 自動排除有聲書，支援 EPUB、MOBI、TXT。
4. **公開數位圖書館（Internet Archive 中文免借閱公開文本）**
   - 透過 `advancedsearch.php` 強制排除借閱限制項目（`NOT access-restricted-item:true`），鎖定中文（`chi` / `zho` / `Chinese`）。
   - 支援「逛書架」分類瀏覽（熱門公開中文書、古典文學與小說、中國歷史與古籍、哲學與思想、臺灣文獻）。
   - 下載前透過 `/metadata/<identifier>/files` 過濾私有檔案並挑選最佳格式，提供 MD5 與檔案大小資訊。
5. **自訂 OPDS 書庫（Calibre / Calibre-Web / Kavita / Komga / 靜態 OPDS）**
   - 支援自動探索 OPDS Feed 與 OpenSearch 搜尋範本（自動補 `/opds` 重試）。
   - 支援 **Navigation Feed 多層分類瀏覽**（資料夾推入堆疊與返回上層）以及書籍 Acquisition 下載。
   - 支援 HTTP 基本驗證（透過暫存 curl config 傳遞，不暴露在命令列參數或日誌中）。

## 中文專屬優化

- **繁簡雙向搜尋**：內建常用繁簡字對照表，輸入繁體或簡體時自動擴展查詢並去重。
- **UTF-8 安全檔名截斷**：依 UTF-8 字元邊界截斷檔名，避免多位元組中文字被切斷造成亂碼或 FAT32 寫入失敗。
- **下載安全檢查**：先寫入 `.part` 暫存檔，驗證檔案魔術位元組與完整性（阻擋 HTML/JSON 錯誤頁及截斷的 EPUB/PDF），通過後才改名寫入。

## 使用介面與新手友善設計

- **全螢幕高對比卡片介面**：白底黑字圓角卡片與大按鈕設計，專為電子紙閱讀器最佳化，點開「中文書城」即進入主畫面。
- **三分頁直覺操作**：整合「找書」（含最近搜尋與新手試搜推薦）、「逛書架」與「我的書庫」。
- **內建 4 頁新手指南**：點右上角「說明」即可快速了解 3 步驟找書、免費書源、私人 OPDS 書庫與實用小技巧。
- **安全下載與管理**：下載後一鍵「立即閱讀」；移除私人書庫採兩段式確認，避免誤按刪除。

## 安裝方式

將整個 `KaiJuan.koplugin` 資料夾（與 `tcfontman.koplugin`、`pocketdictionary.koplugin` 相同為單層結構）複製到 KOReader 的 `plugins/` 目錄下（例如 Kindle 的 `/mnt/us/koreader/plugins/KaiJuan.koplugin`），重新啟動 KOReader 後即可在「搜尋」選單中找到 **中文書城**。

## 版權與來源說明

本外掛僅作為 KOReader 的中立客戶端工具，**不託管、不重製、不散布任何電子書檔案**；各書源內容與授權狀態均由原站台與上傳者負責，請依所在地著作權法合理使用：

- **寶島書庫（epub.tw）**：站內書目皆標註創用 CC 或 CC0 授權；需透過外部平台（如 Kobo、Gumroad）取得的書籍僅顯示說明與網址，不代為抓取。
- **維基文庫（Chinese Wikisource）**：以公領域及創用 CC 授權文本為主。
- **古騰堡中文書庫（Project Gutenberg）**：公領域館藏。
- **公開數位圖書館（Internet Archive）**：查詢時已強制排除受限借閱項目（`NOT access-restricted-item:true`），惟該平台開放一般使用者上傳，下載前仍請留意個別項目授權標示。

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
