# 更新紀錄（Changelog）

本專案的版本變更紀錄會整理於此檔案。

## [0.1.0] - 2026-12-26

### 新增
- **4 大免費合法中文書源（皆支援分類「逛書架」）**：
  - **寶島書庫（`epub.tw`）**：收錄台灣創用 CC 與公領域繁體中文電子書，支援分類瀏覽、10 分鐘搜尋快取，以及外部頁面取得項目的明確標示與指引。
  - **維基文庫（Chinese Wikisource）**：支援「必讀古典名著（20 部精選）」、古典小說、古典詩集、宋詞與詞集、古代歷史、諸子百家分類瀏覽（內建 5 分鐘快取），並透過官方 WS-Export 即時打包 EPUB 3。
  - **古騰堡中文書庫（Project Gutenberg）**：國際公領域中文館藏，自動排除有聲書並支援直接瀏覽翻頁。
  - **公開數位圖書館（Internet Archive）**：查詢時強制排除受限借閱項目（`NOT access-restricted-item:true`），支援多主題分類瀏覽。
- **自訂私人 OPDS 書庫**：支援 **Calibre、Calibre-Web、Kavita、Komga** 與靜態 OPDS 1.2 目錄，提供 `/opds` 自動探測、OpenSearch 搜尋範本解析、多層目錄瀏覽堆疊與兩段式移除確認；帳號密碼透過暫存 `curl` 設定檔安全傳遞。
- **全螢幕高對比 E-Ink 卡片介面**：
  - 採「**找書／逛書架／我的書庫**」三分頁設計，「中文書城」自動置於搜尋選單最上方（支援 `filemanager` 與 `reader`）。
  - 依螢幕與字型實測高度動態計算每頁卡片筆數（6 吋 300dpi Kindle 一頁完整顯示 5 筆以上不裁切），「逛書架」4 個內建書源於單頁完整呈現且不附加多餘提示卡。
  - 內建 4 頁免捲動新手使用指南（`3步驟 / 找書來源 / 私人書庫 / 小提醒`）、繁簡雙向自動查詢與合併去重，以及已下載書籍自動標記（`✓ 已下載`／按鈕切換為「閱讀」）。
- **下載安全防護與 UX 強化**：
  - **剩餘儲存空間預檢**：下載前以 `df -Pk` 檢查目標資料夾空間（已知檔案大小預留 2 MB 緩衝、未知大小最低保留 5 MB；無法取得空間時優雅降級）。
  - **即時進度與取消清理**：串接 `NetworkMgr:runWhenOnline` 與 `Trapper:dismissableRunInSubprocess`，每秒更新下載進度 Toast，點螢幕或按任意鍵取消時依 PID 檔終止 `curl` 並清除 `.part` 暫存檔。
  - **檔案完整性校驗與安全檔名**：先寫入 `.part` 暫存檔，阻擋 HTML／JSON 錯誤頁與截斷的 EPUB／PDF，並依 UTF-8 字元邊界截斷中文檔名。
  - **最近下載清單**：保留最近 10 筆下載紀錄（依路徑去重並自動清理無效項目），可從首頁「最近下載」按鈕一鍵開啟閱讀或清除紀錄。
- **單層目錄架構與模組隔離**：採用 KOReader 標準單層外掛結構，並透過 `kaijuan_loader.lua` 將內部所有模組隔離於 `kaijuan.*` 命名空間，避免與 `KindleFetch.koplugin` 等外掛在 `package.loaded` 發生撞名衝突。
- **自動化 CI／Release 與實機截圖**：新增 `.github/workflows/ci.yml` 與 `.github/workflows/release.yml`（推送 `v*` tag 自動驗證版本號、執行語法檢查與離線單元測試、打包 `kaijuan.koplugin.zip`、`.sha256` 與 `plugin-manifest.json` 並發佈 GitHub Release），並附上 Kindle Scribe 實機截圖。
