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
├── _meta.lua                # 外掛中繼資訊（顯示名稱：「中文書城」、version）
├── version.txt              # 純文字版本號（發佈時須與 _meta.lua 及 Git tag 一致）
├── main.lua                 # KOReader 外掛進入點（註冊載入器並交由 kaijuan.lua 初始化）
├── kaijuan.lua              # 外掛生命週期、搜尋選單置頂、動作註冊
├── kaijuan_loader.lua       # kaijuan.* 專屬命名空間載入器
├── api/                     # 書源與搜尋核心
│   ├── source.lua           # 書源基底介面（extend / search / needsOnline / browse / resolveDownload）
│   ├── sources.lua          # 書源註冊表（內建 4 書源＋動態 OPDS 書庫）
│   ├── book.lua             # 書籍資料、檔案大小解析、安全路徑與已下載偵測
│   ├── epubtw.lua           # 寶島書庫（epub.tw OPDS、搜尋快取、外部取得頁標記）
│   ├── wikisource.lua       # 維基文庫（MediaWiki 搜尋、分類書架快取、WS-Export 匯出）
│   ├── gutenberg.lua        # 古騰堡中文書庫（OPDS、排除有聲書）
│   ├── archive.lua          # 公開數位圖書館（強制排除受限借閱項目、分類瀏覽）
│   ├── opds.lua             # 通用 OPDS 1.2 客戶端（/opds 自動探測、OpenSearch 範本）
│   ├── libraries.lua        # 自訂私人書庫動態註冊與同步管理
│   └── multisearch.lua      # 繁簡雙向展開、多書源彙整去重與錯誤隔離
├── ui/                      # 高對比 E-Ink 卡片式介面（延遲載入 KOReader 元件）
│   ├── format.lua           # 純 Lua 格式化與分頁計算（零 KOReader 相依）
│   ├── uikit.lua            # 共用卡片元件、標頭/底列、非同步任務包裝與延遲 require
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
│   ├── opdsfeed.lua         # OPDS Atom XML 與 OpenSearch 範本解析
│   ├── stringutil.lua       # UTF-8 處理、URL 編碼與 HTML 標籤清理
│   └── zhutil.lua           # 離線繁簡轉換、雙向查詢展開與 UTF-8 檔名截斷
├── spec/                    # 離線單元測試（相容 busted 與 luajit test.lua，不打包進 zip）
├── docs/screenshots/        # README 用 Kindle Scribe 實機截圖（不打包進 zip）
├── .github/workflows/       # CI 測試與 Release 自動打包流程（不打包進 zip）
├── test.lua                 # 零相依 LuaJIT 測試執行器
├── CHANGELOG.md             # 版本更新紀錄（隨 zip 打包）
├── DEVELOPMENT.md           # 本開發與進階說明（不打包進 zip）
├── README.md                # 繁體中文使用說明（隨 zip 打包）
├── README.en.md             # 英文使用說明（不打包進 zip）
└── LICENSE                  # MIT 授權條款（隨 zip 打包）
```

---

## 3. 模組隔離與 UI 延遲載入設計

### `kaijuan.*` 命名空間隔離（[`kaijuan_loader.lua`](kaijuan_loader.lua)）
- 啟動時透過 `Loader.install(plugin_dir)` 在 `package.searchers`（Lua 5.2+）或 `package.loaders`（LuaJIT 5.1）第 2 位插入專屬搜尋器，將 `require("kaijuan.<path>")` 對應至 `<plugin_dir>/<path>.lua`。
- 外掛內部**一律**使用 `require("kaijuan.api.*")`、`require("kaijuan.ui.*")`、`require("kaijuan.settings.*")`、`require("kaijuan.util.*")`，避免與 `KindleFetch.koplugin` 等其他外掛在 `package.loaded` 裡撞名互相覆寫。

### UI 延遲載入與純 Lua 分離
- `ui/*.lua` 不可在模組頂層直接 `require` KOReader 元件，一律透過 `UIKit.loadDeps()` 延遲載入（測試時可使用 `UIKit._setDepsForTest(mock_deps)` 注入 mock）。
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
3. **安全 HTTP 與認證傳遞**（[`util/http.lua`](util/http.lua)）：
   - 優先使用系統 `curl`，並以暫存 `-K` 設定檔傳遞網址、User-Agent、Header 與選填的 OPDS 帳號密碼，避免憑證暴露於命令列參數或日誌。
   - 執行完畢立即刪除暫存設定檔與 PID 檔。
4. **內容完整性校驗**（[`util/filecheck.lua`](util/filecheck.lua)）：
   - 先寫入 `.part` 暫存檔，通過 `FileCheck.problem`（阻擋 HTML／JSON 錯誤頁與錯誤格式 magic bytes）及 `FileCheck.isCutOff`（檢查 ZIP EOCD 與 PDF `%%EOF`／`startxref`）後，才原子移動為正式書檔；檔名衝突時自動附加 `(2)` 避免覆蓋。
5. **快取策略**（[`util/cache.lua`](util/cache.lua)）：
   - 提供具 TTL 與筆數上限的記憶體快取：維基文庫分類頁快取 5 分鐘、寶島書庫搜尋結果快取 10 分鐘，減少重複請求並避免觸發 HTTP 429。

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

## 6. CI 與 Release 發佈流程

- **持續整合**（[`.github/workflows/ci.yml`](.github/workflows/ci.yml)）：推送 `main` 或開啟 PR 時自動安裝 `luajit zip unzip`，執行語法檢查、`luajit test.lua`，並驗證打包後的 `kaijuan.koplugin.zip` 內容與 SHA-256。
- **正式版發佈**（[`.github/workflows/release.yml`](.github/workflows/release.yml)）：
  1. 同步更新 [`_meta.lua`](_meta.lua) 的 `version = "X.Y.Z"` 與 [`version.txt`](version.txt)。
  2. 在 [`CHANGELOG.md`](CHANGELOG.md) 補上該版本變更內容並 commit 至 `main`。
  3. 建立並推送對應標籤：
     ```bash
     git tag -a vX.Y.Z -m "發佈：中文書城 vX.Y.Z"
     git push origin vX.Y.Z
     ```
  4. GitHub Actions 會驗證 `_meta.lua`、`version.txt` 與 tag 三者一致，跑完檢查與測試後自動產出並上傳：
     - `kaijuan.koplugin.zip`（含執行期程式、`LICENSE`、`CHANGELOG.md`、`README.md`，排除 `DEVELOPMENT.md`、`README.en.md`、`spec/`、`docs/`、`test.lua`、`.git/`、`.github/` 與 `._*`）
     - `kaijuan.koplugin.zip.sha256`
     - `plugin-manifest.json`
