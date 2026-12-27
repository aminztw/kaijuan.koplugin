# 更新紀錄（Changelog）

本專案的版本變更紀錄會整理於此檔案。

## [1.3.1] - 2026-12-28

### 修正
- **修正實機 KOReader 開啟 CBETA 顯示「載入目錄失敗」**：`kaijuan_loader.lua` 於 `Loader.install()` 時同步寫入 `package.loaded["kaijuan_loader"]`，並在 `api/cbeta.lua`、`api/moj_law.lua`、`api/datagov.lua` 補上 `debug.getinfo` 外掛根目錄反推與 CBETA GitHub Raw 線上備援，確保離線本機索引穩定秒開。

### 優化
- **調整逛書架順序**：將「CBETA 中華電子佛典」移至內建書源最後一位。
- **精簡七大書源白話說明文案**：移除「免 API Key」、「串流轉製離線 HTML」等技術詞彙，改為一般讀者一目了然的短句說明。

## [1.3.0] - 2026-12-28

### 新增
- **第 7 書源「CBETA 中華電子佛典（`cbeta`）」**：
  - 新增 `scripts/build_cbeta_index.py` 與 `data/cbeta_index.json`（28 部經 HEAD 存活驗證之經典，僅 5.4 KB），直連官方 GitHub `DILA-edu/CBETA-txt`（`T-wPunction`），免 API Key、免解析複雜 XML P5。
  - 新增 `api/cbeta.lua`：「精選常用經典（11 部）」置頂，支援免連線依部類瀏覽、繁簡雙向搜尋（支援經名、通稱、經號與作譯者）與 `✓ 已下載` 標記；> 10 卷大部頭經典自動提供分卷選單按卷下載。
  - 採用 `io.lines()` 逐行串流清理 CBETA 行首資訊與長段文字切分（卷轉 `<h1>`、品轉 `<h2>`、保留偈頌換行），套用直橫排通用純 CSS 動態書封與「CBETA 非商業免費流通授權」頁尾，並支援「重新下載（更新）」覆蓋與暫存檔即時清理。
- **第 6 書源「全國法規資料庫（現行法規）」**：
  - 新增 `scripts/build_moj_law_index.py` 並整合至每週自動更新排程，從法務部官方 `Ch/Law/JSON` 與 `Ch/Order/JSON` 剔除已廢止法規，產出輕量分層索引 `data/moj_law/`：內建 `laws_core.json`（**1,029 部現行憲法與法律**，僅 84 KB，隨 zip 打包免連線瀏覽與搜尋）與 28 個主管機關 `orders_*.json` 拆檔（**7,254 筆現行法規命令**，單檔 ≤ 85 KB，按需載入）。
  - 新增 `api/moj_law.lua`：採用台灣法律人習慣的六法體系分類（置頂常用核心六法、保留憲政／司法核心組織法、抽離一般機關組織與設置法、大分類附免打字 `filter_chips` 快篩）；下載時採用 `io.lines()` **逐行串流 HTML 解析**（防 OOM）並立即清理暫存檔，編轉 `<h1>`、章／節轉 `<h2>`，頁尾自動標註「資料來源：法務部全國法規資料庫」與《著作權法》第 9 條。

### 優化
- **離線潔淨 HTML 書封回歸「直橫排通用」純 CSS 設計**：
  - 移除內嵌 SVG 書封（`util/cover_svg.lua` 與 `spec/cover_svg_spec.lua`），統一改為精簡、零相依且相容橫排／直排（`writing-mode: vertical-rl`）切換的純 CSS `.cover-page`（`border: 3px double #222`、`padding: 2em 1.5em; margin: 1em;`、不使用 `vh`/`vw` 鎖死寬高、保留 `page-break-after: always; break-after: page;`），並維持 `.cover-title` 使用 `<div>` 避免污染目錄（TOC）。
- **臺灣政府書庫探索分類均衡化**：將 `DataGov.EXPLORE_CATEGORIES` 收斂為 7 大均衡主題（每類 17～95 筆，含最近更新與全部出版品共 9 行，無 1 筆孤兒分類），並保留 `EXPANDABLE_EXPLORE_CATEGORIES` 自動升格彈性。

## [1.2.0] - 2026-12-27

### 新增
- **擴充「維基文庫」三大免連線精選古籍分類**：新增「儒道經典」（論語、孟子、大學、中庸、道德經、莊子、周易、列子）、「中醫典籍」（黃帝內經素問／靈樞、傷寒論、金匱要略、神農本草經、本草綱目、難經）與「臺灣方志」（臺灣通史、臺灣府志、淡水廳志、彰化縣志、澎湖廳志、噶瑪蘭廳志），沿用既有 WS-Export EPUB 3 匯出、繁簡雙向過濾與 `✓ 已下載` 標記。
- **擴大「臺灣政府書庫」跨領域主題與嚴格存活檢查**：
  - `scripts/build_datagov_index.py` 新增支援 `CC`／`創作共用` 授權（保留精簡 `"l"` 授權欄位）、排除法規條文類資料集（避免與未來全國法規資料庫重疊），並於 `--check-links` 加入 `Content-Type` 檢核（阻擋偽裝為 PDF 的 HTML 錯誤頁）。
  - `DataGov.EXPLORE_CATEGORIES` 擴充新增「醫學與健康照護」、「司法與國會報告」、「學術與科普期刊」、「公領域古籍文獻」四大主題（僅顯示有有效筆數的主題）；重建後 `data/datagov_index.json` 收錄 **341 筆** 存活且 `Content-Type` 驗證通過之公開書刊（約 111 KB）。
- **離線潔淨 HTML 動態電子紙書封**：`api/datagov.lua` 轉製的所有離線 HTML（文資導覽、博物館特展故事與未來法規／典籍共用模板）於 `<body>` 開頭新增純 CSS `.cover-page`（白底黑字高對比、雙線外框、`page-break-after: always`），以 `<div>` 呈現書封標題避免重複佔用目錄（TOC）第一項，並標示來源機關、資料集、編號／日期與 `OGDL-TW-1.0` 授權資訊。
- **已下載文獻「重新下載（更新）」覆蓋機制**：書籍詳情頁保留「立即閱讀」為主按鈕，新增次要按鈕「**重新下載（更新）**」；`Http.download`、`Http.saveContent` 與 `DataGov:saveBook` 支援 `overwrite = true` 暫存驗證後原子覆蓋，失敗時完整保留舊檔不被破壞。

### 優化
- **外掛中文顯示名稱更新為「開卷文獻庫」**：同步更新 `_meta.lua`、選單、標題列、設定頁、說明文案、`README.md`、`README.en.md`、`DEVELOPMENT.md` 與發佈工作流程（底層目錄 `kaijuan.koplugin` 與 `kaijuan.*` 命名空間維持不變）。

## [1.1.0] - 2026-12-27

### 新增
- **臺灣政府書庫細分長書單子分類與免打字快篩**：
  - 為 5 組長書單新增免連線記憶體子分類（傳統工藝、表演藝術、故宮特展、科工館特展、漁業問答）。
  - 為古蹟與歷史建築書架加入電子紙免打字類型快篩列（`filter_chips`）。
  - 將「探索全臺官方書刊」索引（408 筆）細分為 **7 大主題**（另含最近更新與全部出版品）。

### 優化
- **搜尋結果與書架動態分頁排版**：
  - 新增 `Format.paginateByHeight` 純函式，依目錄卡與書籍卡實測高度動態分頁，避免混排頁底部大塊留白。
  - 微調卡片上下內距、字級與間距（`pad_v = sc(6)`、`btn_height = sc(40)`、`card_gap = sc(6)`），移除重複計算的 `+ sc(2)` 邊距並將底部保留空間調為 `sc(6)`，使 6 吋 300dpi Kindle 搜尋混排第 1 頁由 4 筆提升至 **6 筆**。
  - 移除目錄卡片說明過短的 `shorten(42)` 限制，改由 `TextWidget` `max_width` 依實際寬度精準截斷。
  - 列表卡片副標省略「未知作者」，僅顯示書源短名稱（書籍詳情頁維持不變），並更新 `docs/screenshots/search.png` 實機截圖。

## [1.0.0] - 2026-12-27

### 新增
- **第 5 書源「臺灣政府書庫（`data.gov.tw`／`data.boch.gov.tw`）」並置頂於逛書架第 1 位**：
  - 依 **政府資料開放授權條款－第1版（OGDL-TW-1.0）** 嚴格顯名授權，提供 5 大精選分類共 **34 組** 入口（`臺灣古蹟與文化資產` 9、`博物館與藝文特展` 6、`自然生態與專欄` 6、`原民與地方書刊` 7、`白皮書與政府年報` 6），涵蓋 PDF 與離線潔淨排版 HTML（部分專輯附合訂本）。
  - 導入文化部文化資產局 **3,347 篇** 輕量拆檔（`data/boch/`，全部 51 檔單檔 ≤ 525 KB，不打包進 zip）：**全臺國定古蹟（112）＋21 縣市古蹟（1,066）**、**22 縣市歷史建築（1,793）**、**重要民俗（24）＋5 大區域民俗（272）**與**傳統工藝（216）**，保留 `assetsTypes` 建築類型並於選單即時顯示各區／各縣市筆數。
  - 新增 GitHub Actions 每週自動建置之 **「探索全臺官方書刊」** 輕量索引（`data/datagov_index.json`，經 `--check-links` 存活與憑證檢查後收錄 **408 筆**，依大眾好讀順序分為 5 大主題＋最近更新＋全部出版品），並整合進首頁離線搜尋、一鍵收藏（`★ 收藏`）與進階自訂資料集管理。
- **書架本地過濾與閱讀提示**：逛書架與搜尋結果支援繁簡雙向本地關鍵字「過濾」（可秒搜古蹟建築類型如「寺廟」「書院」「城郭」）；新手指南補上 A4 政府 PDF 搭配 KOReader 自動裁邊／頁面重排提醒。
- **內建「檢查外掛更新」**：首頁右上角選單新增檢查更新功能，讀取 GitHub Releases 最新 `plugin-manifest.json` 並比對目前版本號。

### 優化
- **外掛更名為「開卷書房」**：同步更新 `_meta.lua`、選單、標題列、設定頁、安裝指引與發佈工作流程。
- **首頁右上角整合為單一圖示選單**：由原本 3 顆文字按鈕（說明／設定／關閉）改為 `appbar.menu` 圖示與右上角錨定下拉選單（含使用說明、書房設定、最近下載、檢查外掛更新、關閉開卷書房）。
- **逛書架 5 書源單頁緊湊排版**：精簡 5 大書源簡介並微調卡片間距，讓 5 個內建書源於 6 吋 300dpi Kindle 上單頁完整顯示。
- **全螢幕視窗堆疊管理與一鍵關閉**：區分左上「返回上一層」與右上「關閉」（一鍵關閉全部書房視窗）；點「立即閱讀」開書或從選單重開首頁時自動清場避免視窗堆疊。
- **GitHub Actions 升級**：將 `actions/checkout` 與 `actions/upload-artifact` 升級至 `v6`（原生 Node.js 24），新增每週自動更新索引與文資拆檔排程（`.github/workflows/update-datagov-index.yml`），CI／Release 打包僅收入 `data/datagov_index.json` 並排除 `data/boch/` 與 `scripts/`。

### 修正
- **Kobo 無 `curl` 環境連線與下載修正**：當設備缺少 `curl` 或呼叫失敗時，自動退回 KOReader LuaSec／HTTP，改以 `redirect = false` 手動追蹤最多 5 跳轉向、同源 Basic Auth 保護、`wantread` 重試與 16 KB 串流寫入下載，並補齊 URL 非 ASCII 編碼正規化與 `Content-Type`／檔頭副檔名偵測。
- **修正 Kindle 字型缺字 emoji**：將資料夾前綴 `📁` 改為 `◆ `、警告符號 `⚠` 改為「注意：」，避免電子紙裝置顯示缺字方框。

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
