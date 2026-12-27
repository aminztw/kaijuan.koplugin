# 更新紀錄（Changelog）

本專案的版本變更紀錄會整理於此檔案。

## [Unreleased]

### 新增
- **第 5 書源「臺灣政府書庫（`data.gov.tw`／`data.boch.gov.tw`）」並置頂於逛書架第 1 位**：
  - 依 **政府資料開放授權條款－第1版（OGDL-TW-1.0）** 嚴格顯名授權，提供 5 大精選分類共 **34 組** 入口（`臺灣古蹟與文化資產` 9、`博物館與藝文特展` 6、`自然生態與專欄` 6、`原民與地方書刊` 7、`白皮書與政府年報` 6），涵蓋 PDF 與離線潔淨排版 HTML（部分專輯附合訂本）。
  - 導入文化部文化資產局 **3,347 篇** 輕量拆檔（`data/boch/`，全部 51 檔單檔 ≤ 525 KB，不打包進 zip）：**全臺國定古蹟（112）＋21 縣市古蹟（1,066）**、**22 縣市歷史建築（1,793）**、**重要民俗（24）＋5 大區域民俗（272）**與**傳統工藝（216）**，保留 `assetsTypes` 建築類型並於選單即時顯示各區／各縣市筆數。
  - 新增 GitHub Actions 每週自動建置之 **「探索全臺官方書刊」** 輕量索引（`data/datagov_index.json`，經 `--check-links` 存活與憑證檢查後收錄 **408 筆**，依大眾好讀順序分為 5 大主題＋最近更新＋全部出版品），並整合進首頁離線搜尋、一鍵收藏（`★ 收藏`）與進階自訂資料集管理。
- **書架本地過濾與閱讀提示**：逛書架與搜尋結果支援繁簡雙向本地關鍵字「過濾」（可秒搜古蹟建築類型如「寺廟」「書院」「城郭」）；新手指南補上 A4 政府 PDF 搭配 KOReader 自動裁邊／頁面重排提醒。

### 優化
- **外掛更名為「開卷書房」**：同步更新 `_meta.lua`、選單、標題列、設定頁、安裝指引與發佈工作流程。
- **首頁右上角整合為單一圖示選單（借鏡 `pocketdictionary.koplugin`）**：由原本 3 顆文字按鈕（說明／設定／關閉）改為 `appbar.menu` 圖示與右上角錨定下拉選單（含使用說明、書房設定、最近下載、關閉開卷書房）。
- **全螢幕視窗堆疊管理與一鍵關閉**：區分左上「返回上一層」與右上「關閉」（一鍵關閉全部書房視窗）；點「立即閱讀」開書或從選單重開首頁時自動清場避免視窗堆疊。
- **GitHub Actions 升級**：將 `actions/checkout` 與 `actions/upload-artifact` 升級至 `v6`（原生 Node.js 24），新增每週自動更新索引與文資拆檔排程（`.github/workflows/update-datagov-index.yml`），CI／Release 打包僅收入 `data/datagov_index.json` 並排除 `data/boch/` 與 `scripts/`。

### 修正
- **Kobo 無 `curl` 環境連線與下載修正**：當設備缺少 `curl` 或呼叫失敗時，自動退回 KOReader LuaSec／HTTP，改以 `redirect = false` 手動追蹤最多 5 跳轉向、同源 Basic Auth 保護、`wantread` 重試與 16 KB 串流寫入下載，並補齊 URL 非 ASCII 編碼正規化與 `Content-Type`／檔頭副檔名偵測。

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
