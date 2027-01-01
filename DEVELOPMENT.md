# 開發與進階說明

本文件整理 `kaijuan.koplugin` 的技術架構、模組隔離設計、下載安全防護、新增書源規範與打包發佈流程。  
一般使用者與安裝教學請回到 [`README.md`](README.md)（英文版見 [`README.en.md`](README.en.md)），版本沿革見 [`CHANGELOG.md`](CHANGELOG.md)。

---

## 1. 取得原始碼與本機檢查

### 取得原始碼

```bash
git clone https://github.com/aminztw/kaijuan.koplugin.git
```

> 若從 GitHub 頁面的 `<> Code → Download ZIP` 下載原始碼壓縮檔，解壓後須手動將 `kaijuan.koplugin-main` 改名為 `kaijuan.koplugin`；一般使用者建議直接下載 [Releases](https://github.com/aminztw/kaijuan.koplugin/releases/latest) 中的 `kaijuan.koplugin.zip`。

### 本機語法檢查與測試

修改程式碼後，建議依序執行以下檢查：

```bash
# LuaJIT 位元碼語法檢查（所有執行期 Lua 檔案）
for f in _meta.lua main.lua kaijuan.lua kaijuan_loader.lua api/*.lua ui/*.lua settings/*.lua util/*.lua; do
  luajit -bl "$f" /dev/null && echo "OK: $f"
done

# 執行零相依離線單元測試
luajit test.lua

# 若環境有安裝 busted 亦可直接執行
busted
```

程式碼格式與靜態檢查設定：
- 格式設定位於 [`stylua.toml`](stylua.toml)（4 空白縮排、雙引號）。
- Lint 設定位於 [`.luacheckrc`](.luacheckrc)：行寬上限 **120 字元**、未使用迴圈變數使用 `__`、相容 **LuaJIT 5.1** 語法（例如使用 `unpack` 而非 `table.unpack`）。

---

## 2. 專案目錄結構與模組職責

採 KOReader 標準單層外掛結構，安裝後外掛根目錄直接包含 `_meta.lua`、`main.lua` 與子目錄：

```text
kaijuan.koplugin/
├── _meta.lua                # 外掛中繼資訊（顯示名稱：「開卷文獻庫」、version）
├── version.txt              # 純文字版本號（發佈時須與 _meta.lua 及 Git tag 一致）
├── main.lua                 # KOReader 外掛進入點（註冊載入器並交由 kaijuan.lua 初始化）
├── kaijuan.lua              # 外掛生命週期、搜尋選單置頂、動作註冊、開書自動關閉文獻庫
├── kaijuan_loader.lua       # kaijuan.* 專屬命名空間載入器
├── api/                     # 書源與搜尋核心
│   ├── source.lua           # 書源基底介面（extend / search / needsOnline / browse / resolveDownload）
│   ├── sources.lua          # 書源註冊表（內建 7 書源，臺灣政府書庫置頂＋動態 OPDS 書庫）
│   ├── book.lua             # 書籍資料、檔案大小解析、安全路徑與已下載偵測
│   ├── datagov.lua          # 臺灣政府書庫（data.gov.tw、文資拆檔、純 CSS 書封 HTML 產生與探索索引搜尋）
│   ├── taipei_pub.lua       # 臺北市出版品書庫（data.taipei 遠端按需分檔、u 值快取與多冊明細）
│   ├── moj_law.lua          # 全國法規資料庫（現行法規六法體系分類、io.lines 串流解析防 OOM）
│   ├── moex.lua             # 考選部歷屆試題（分檔 JSON、u 值快取比對、共同科目置頂與多附件 PDF）
│   ├── cbeta.lua            # CBETA 中華電子佛典（DILA-edu/CBETA-txt、免 API Key、逐行串流排版）
│   ├── epubtw.lua           # 寶島書庫（epub.tw OPDS、搜尋快取、外部取得頁標記）
│   ├── wikisource.lua       # 維基文庫（MediaWiki 搜尋、分類書架快取、WS-Export 匯出）
│   ├── gutenberg.lua        # 古騰堡中文書庫（OPDS、排除有聲書）
│   ├── archive.lua          # 公開數位圖書館（強制排除受限借閱項目、分類瀏覽）
│   ├── opds.lua             # 通用 OPDS 1.2 客戶端（/opds 自動探測、OpenSearch 範本）
│   ├── libraries.lua        # 自訂私人書庫動態註冊與同步管理
│   └── multisearch.lua      # 繁簡雙向展開、多書源彙整去重與錯誤隔離
├── data/                    # 開放資料索引與文資／法規精簡拆檔
│   ├── datagov_index.json   # 輕量官方出版品探索索引（每週自動更新，隨 zip 打包）
│   ├── taipei_pub/          # 臺北市資料大平臺出版品分檔（manifest.json <1 KB 隨 zip 打包；分類與多冊明細按需快取）
│   ├── cbeta_index.json     # 輕量 CBETA 精選經目索引（隨 zip 打包）
│   ├── moj_law/             # 全國法規資料庫分層索引（laws_core.json + manifest.json 隨 zip 打包；orders_*.json 不打包）
│   ├── moex/                # 考選部歷屆試題分檔索引（index.json 隨 zip 打包；{y}_{c}.json 不打包按需快取）
│   └── boch/                # 文資局輕量分區／縣市 JSON（每週自動更新，GitHub Raw 託管，不打包進 zip）
├── scripts/                 # 僅供本機與 GitHub Actions 使用的索引建置腳本（不打包進 zip）
│   ├── build_datagov_index.py # data.gov.tw 總表篩選、分類、HTTP+Content-Type 存活檢查與索引產生
│   ├── fetch_taipei_pub.py  # data.taipei 出版品抓取、同名期刊期數補齊與存活檢查
│   ├── build_boch_splits.py   # data.boch.gov.tw 精簡、縣市／區域拆檔與類型保留
│   ├── build_moj_law_index.py # law.moj.gov.tw 剔除已廢止法規與憲法／法律／命令分層拆檔
│   ├── fetch_moex.py        # moex.gov.tw WebForms 增量爬蟲與分檔 JSON 產生器
│   └── build_cbeta_index.py   # DILA-edu/CBETA-txt 經目存活檢查與輕量索引產生
├── ui/                      # 高對比 E-Ink 卡片式介面（延遲載入 KOReader 元件）
│   ├── format.lua           # 純 Lua 格式化與分頁計算（零 KOReader 相依）
│   ├── uikit.lua            # 共用卡片元件、圖示標頭、錨定選單、視窗堆疊與非同步包裝
│   ├── progress.lua         # 下載進度輪詢與可點擊取消 Toast
│   ├── homeview.lua         # 三分頁主畫面（找書／逛書架／我的書庫）與最近下載清單
│   ├── guideview.lua        # 4 頁免捲動新手使用指南
│   ├── searchdialog.lua     # 搜尋對話框與多書源搜尋執行器
│   ├── browserview.lua      # 搜尋結果與多層分類書架瀏覽器
│   ├── bookdialog.lua       # 書籍詳情頁、空間檢查與下載流程
│   ├── librarydialog.lua    # 新增與管理私人 OPDS 書庫（兩段式移除確認）
│   ├── settingsdialog.lua   # 卡片式設定頁與共用書源勾選器
│   └── mainmenu.lua         # 選單項目建置
├── settings/
│   └── settings.lua         # LuaSettings 持久化（繁簡偏好、格式、書源、搜尋紀錄與最近下載）
├── util/
│   ├── cache.lua            # 具 TTL 與筆數上限的記憶體快取
│   ├── filecheck.lua        # 檔頭／截斷驗證與 df -Pk 磁碟剩餘空間檢查
│   ├── http.lua             # curl（暫存 config 檔＋PID 清理）與 KOReader HTTP 退回
│   ├── index_store.lua      # 本地索引熱更新與通用 u 值分檔快取（loadBest / loadVersionedJson）
│   ├── opdsfeed.lua         # OPDS Atom XML 與 OpenSearch 範本解析
│   ├── stringutil.lua       # UTF-8 處理、URL 編碼與 HTML 標籤清理
│   ├── updater.lua          # GitHub Releases plugin-manifest.json 版本檢查
│   └── zhutil.lua           # 離線繁簡轉換、雙向查詢展開與 UTF-8 檔名截斷
├── spec/                    # 離線單元測試（相容 busted 與 luajit test.lua，不打包進 zip）
├── docs/screenshots/        # README 用 Kindle 實機截圖（不打包進 zip）
├── .github/workflows/       # CI、Release 與每週索引／文資拆檔排程（不打包進 zip）
├── test.lua                 # 零相依 LuaJIT 測試執行器
├── CHANGELOG.md             # 版本更新紀錄（隨 zip 打包）
├── DEVELOPMENT.md           # 本開發與進階說明（不打包進 zip）
├── README.md                # 繁體中文使用說明（隨 zip 打包）
├── README.en.md             # 英文使用說明（不打包進 zip）
└── LICENSE                  # GNU AGPLv3 授權條款（隨 zip 打包）
```

---

## 3. 模組隔離與 UI 延遲載入設計

### `kaijuan.*` 命名空間隔離（[`kaijuan_loader.lua`](kaijuan_loader.lua)）
- 啟動時透過 `Loader.install(plugin_dir)` 在 `package.searchers`（Lua 5.2+）或 `package.loaders`（LuaJIT 5.1）第 2 位插入專屬搜尋器，將 `require("kaijuan.<path>")` 對應至 `<plugin_dir>/<path>.lua`。
- 外掛內部**一律**使用 `require("kaijuan.api.*")`、`require("kaijuan.ui.*")`、`require("kaijuan.settings.*")`、`require("kaijuan.util.*")`，避免與 `KindleFetch.koplugin` 等其他外掛在 `package.loaded` 裡撞名互相覆寫。

### UI 延遲載入、視窗堆疊與錨定選單
- `ui/*.lua` 不可在模組頂層直接 `require` KOReader 元件，一律透過 `UIKit.loadDeps()` 延遲載入（測試時可使用 `UIKit._setDepsForTest(mock_deps)` 注入 mock）。
- 全螢幕視窗透過 `UIKit.registerScreen`／`unregisterScreen`／`closeAllScreens()` 集中追蹤，明確區分左上「返回上一層」與右上「關閉」（一鍵關閉全部文獻庫視窗）；開書與重開首頁時自動清場避免重複堆疊。
- 首頁右上角使用 `IconWidget` 單一選單圖示與 `UIKit.showAnchoredMenu()` 右上角錨定下拉選單。
- 與元件無關的純文字、書源說明、錯誤轉譯與動態分頁計算集中於 [`ui/format.lua`](ui/format.lua)，方便直接於 `luajit` 離線環境測試。

---

## 4. 下載安全、空間預檢與檔案校驗流程

1. **剩餘空間預檢**（[`util/filecheck.lua`](util/filecheck.lua)）：
   - `FileCheck.getFreeSpaceBytes(dir)` 沿父目錄向上尋找最深存在目錄並執行 `df -Pk`，解析可用空間位元組數。
   - `FileCheck.checkDownloadSpace(dir, total_bytes)` 在已知檔案大小時要求 `total_bytes + 2 MB`、未知大小時要求 `5 MB`；若環境無法取得 `df` 輸出則回傳 `true, nil`（優雅降級，不誤擋下載）。
   - 單元測試可透過 `FileCheck.setFreeSpaceCommand(fn)` 注入假輸出。
2. **網路檢查與可取消非同步執行**（[`ui/uikit.lua`](ui/uikit.lua)、[`ui/progress.lua`](ui/progress.lua)）：
   - 下載前透過 `NetworkMgr:runWhenOnline` 確認連線，並以 `Trapper:dismissableRunInSubprocess` 執行下載任務。
   - `Progress.start` 每秒輪詢 `.part` 暫存檔大小更新 Toast；使用者點擊螢幕或按任意鍵取消時，會呼叫 `Http.killPidFile(pid_file)` 終止背景 `curl` 並刪除 `.part` 檔。
3. **安全 HTTP、Kobo 退回與離線 HTML 儲存**（[`util/http.lua`](util/http.lua)）：
   - 優先使用系統 `curl`，並以暫存 `-K` 設定檔傳遞網址、User-Agent、Header 與選填的 OPDS 帳號密碼，避免憑證暴露於命令列參數或日誌；執行完畢立即刪除暫存設定檔與 PID 檔。
   - 若環境缺少 `curl`（如原廠 Kobo）或回傳 `status == nil / 0`，自動退回 KOReader 內建 LuaSec／HTTP：停用 `redirect = true` 並手動追蹤最多 5 跳轉向、僅對同源主機附帶 Basic Auth、針對 `wantread` 自動以新請求表重試，並採 16 KB 串流寫入 `.part` 暫存檔。
   - 支援 `Http.normalizeUrl()` 非 ASCII 編碼正規化、`Content-Type`／檔頭副檔名偵測，以及 `Http.saveContent()` 供臺灣政府書庫離線原子寫入潔淨 HTML 閱讀檔。
4. **內容完整性校驗**（[`util/filecheck.lua`](util/filecheck.lua)）：
   - 先寫入 `.part` 暫存檔，通過 `FileCheck.problem`（阻擋 HTML／JSON 錯誤頁與錯誤格式 magic bytes）及 `FileCheck.isCutOff`（檢查 ZIP EOCD 與 PDF `%%EOF`／`startxref`）後，才原子移動為正式書檔；檔名衝突時自動附加 `(2)` 避免覆蓋。
5. **快取策略**（[`util/cache.lua`](util/cache.lua)）：
   - 提供具 TTL 與筆數上限的記憶體快取：維基文庫分類頁快取 5 分鐘、寶島書庫目錄快取 10 分鐘，減少重複請求並避免觸發 HTTP 429。
   - 搜尋在 Trapper 子程序（`fork`）執行，子程序內寫入的記憶體快取隨程序結束而消失，無法跨次搜尋保留。因此：
     - **搜尋結果快取**（[`ui/searchdialog.lua`](ui/searchdialog.lua)）放在主程序：相同關鍵字、啟用書源、繁簡擴展與繁簡偏好的搜尋 10 分鐘內直接顯示（最多 8 筆），命中時不必連網；有書源失敗的結果不快取。
     - **寶島書庫目錄存檔**（[`api/epubtw.lua`](api/epubtw.lua)）：完整爬取的目錄以原子寫入存成 `kaijuan_indexes/epubtw/catalog.json`，6 小時內各次搜尋直接沿用；殘缺爬取不存檔，損毀或時鐘倒退的存檔視為失效。
     - **MediaWiki 結構判斷**（[`api/wikisource.lua`](api/wikisource.lua)）：分析 `wikitext` 的 `edition=yes`、`Collection/album header`、`versions`、主命名空間清單密度與子頁連結；高信心目錄與版本頁交給 `BrowserView` 顯示逐篇／版本選單，其餘退回整頁下載。結構結果會原子存成 `kaijuan_indexes/wikisource_structure/`，TTL 為 24 小時。
     - 首頁「更新本地索引」會清除搜尋結果與寶島書庫目錄快取，作為手動重抓入口；MediaWiki 結構不依賴本地索引，以 24 小時 TTL 自然刷新。

---

## 5. 新增書源規範

1. **建立書源模組** `api/<id>.lua`，繼承 [`api/source.lua`](api/source.lua) 並實作必要欄位與方法：
   - `ID`：唯一英文識別碼（`lowercase`）。
   - `NAME`：書源顯示名稱。
   - `CAN_BROWSE`：是否支援分類逛書架（`true` / `false`）。
   - `needsOnline(url)`：瀏覽指定 URL 前是否需連網（預設 `true`；若為純本機預設清單可回傳 `false`）。
   - `search(query, page)`：回傳 `books, err, next_page, folders`。
   - `browse(url)`：若 `CAN_BROWSE = true`，回傳 `{ title, folders = {}, books = {}, next_url }, err`。
   - `resolveDownload(book)`：回傳 `download_url, err, opts`（如 `file_type`、`timeout`、`auth`、`headers`）。
2. **註冊書源**：在 [`api/sources.lua`](api/sources.lua) 以 `require("kaijuan.api.<id>")` 載入並加入 `BUILTIN_ORDER` 與 `Sources.builtin`。
3. **補齊 UI 資訊**：在 [`ui/format.lua`](ui/format.lua) 的 `Format.SOURCE_INFO` 新增顯示名稱、簡稱、徽章、簡介與下載提示。
4. **預設啟用清單**：若需預設開啟搜尋，同步更新 [`settings/settings.lua`](settings/settings.lua) 的 `DEFAULT_SOURCES`。
5. **補齊離線測試**：新增 `spec/<id>_spec.lua` 並加入 [`test.lua`](test.lua) 的 `spec_files` 清單。

---

## 6. CI、排程更新與 Release 發佈流程

- **持續整合**（[`.github/workflows/ci.yml`](.github/workflows/ci.yml)）：推送 `main` 或開啟 PR 時自動安裝 `luajit zip unzip`，執行語法檢查、`luajit test.lua`，並驗證打包後的 `kaijuan.koplugin.zip` 內容與 SHA-256（皆已升級至 `actions/checkout@v6`／Node.js 24）。
- **每週開放資料索引與文資／法規拆檔排程**（[`.github/workflows/update-datagov-index.yml`](.github/workflows/update-datagov-index.yml)）：每週自動執行 `scripts/build_datagov_index.py --check-links`（`HEAD` 失敗自動回退 `GET Range: bytes=0-0` 驗證連結、TLS 憑證與 `Content-Type`）、`scripts/fetch_taipei_pub.py --check-links`、`scripts/build_boch_splits.py` 與 `scripts/build_moj_law_index.py`，有變更時自動以繁體中文訊息 commit 推送 `data/datagov_index.json`、`data/taipei_pub/`、`data/boch/` 與 `data/moj_law/`。
- **正式版發佈**（[`.github/workflows/release.yml`](.github/workflows/release.yml)）：
  1. 同步更新 [`_meta.lua`](_meta.lua) 的 `version = "X.Y.Z"` 與 [`version.txt`](version.txt)。
  2. 在 [`CHANGELOG.md`](CHANGELOG.md) 補上該版本變更內容並 commit 至 `main`。
  3. 建立並推送對應標籤：
     ```bash
     git tag -a vX.Y.Z -m "發佈：開卷文獻庫 vX.Y.Z"
     git push origin vX.Y.Z
     ```
  4. GitHub Actions 會驗證 `_meta.lua`、`version.txt` 與 tag 三者一致，跑完檢查與測試後自動產出並上傳：
     - `kaijuan.koplugin.zip`（含執行期程式、`data/datagov_index.json`、`data/taipei_pub/manifest.json`、`data/cbeta_index.json`、`data/scriptures_index.json`、`data/moj_law/laws_core.json`、`data/moj_law/manifest.json`、`data/moex/index.json`、`LICENSE`、`CHANGELOG.md`、`README.md`，排除 `data/boch/`、`data/moj_law/orders_*.json`、`data/moex/[0-9]*`、`data/taipei_pub/` 分類與分冊檔、`scripts/`、`DEVELOPMENT.md`、`README.en.md`、`spec/`、`docs/`、`test.lua`、`.git/`、`.github/` 與 `._*`）
     - `kaijuan.koplugin.zip.sha256`
     - `plugin-manifest.json`
