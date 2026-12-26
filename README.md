<div align="center">

# kaijuan.koplugin — 中文書城

在 Kindle、Kobo 或 Android 閱讀器上連 Wi-Fi 直接搜尋、逛書架與下載合法中文電子書，支援四大免費書源與私人 OPDS 書庫，並內建繁簡雙向搜尋與已下載標記。

[![Release](https://img.shields.io/github/v/release/aminztw/kaijuan.koplugin?label=Release&style=flat-square&color=2f363d)](https://github.com/aminztw/kaijuan.koplugin/releases/latest)
[![Platforms](https://img.shields.io/badge/Platforms-Kindle%20%7C%20Kobo%20%7C%20Android-586069?style=flat-square)](#快速安裝)
[![License](https://img.shields.io/badge/License-MIT-586069?style=flat-square)](LICENSE)

[⬇️ 下載最新版](https://github.com/aminztw/kaijuan.koplugin/releases/latest/download/kaijuan.koplugin.zip) · [🚀 快速安裝](#快速安裝) · [⭐ 核心特色](#核心特色) · [📚 支援書源](#支援書源) · [❓ 常見問題](#常見問題) · [📝 更新紀錄](CHANGELOG.md) · [🛠️ 開發說明](DEVELOPMENT.md) · [🌐 English](README.en.md)

</div>

---

| <img src="docs/screenshots/home.png" width="240" alt="中文書城找書首頁實機截圖" /> | <img src="docs/screenshots/browse.png" width="240" alt="中文書城逛書架實機截圖" /> | <img src="docs/screenshots/guide.png" width="240" alt="中文書城新手使用指南實機截圖" /> |
| :---: | :---: | :---: |
| **找書首頁**<br />一鍵試搜與範圍切換 | **逛書架**<br />四大書源單頁完整顯示 | **新手指南**<br />內建 4 頁大字操作說明 |

<a id="核心特色"></a>
## ⭐ 核心特色

- **閱讀器上連 Wi-Fi 直接找書下載**：離線時會自動詢問開啟 Wi-Fi，下載前先檢查剩餘儲存空間，過程即時顯示進度、點一下螢幕就能取消，完成後一鍵「**立即閱讀**」。
- **最近下載一鍵續讀**：自動保留最近 10 本下載紀錄，若下載後選擇「繼續找書」，隨時都能從首頁「**最近下載**」按鈕一鍵打開閱讀。
- **四大合法中文書源＋私人書庫**：預設整合四個免費公開中文書源，全部都能直接依分類「逛書架」；也能加入家裡的 **Calibre／Calibre-Web／Kavita／Komga** 私人 OPDS 書庫一起搜尋與瀏覽。
- **繁簡雙向自動查詢**：輸入 `紅樓夢` 或 `红楼梦` 都會同時搜尋繁簡書名並自動合併去重，不必煩惱關鍵字用字。
- **專為電子紙排的大字卡片**：白底黑字高對比設計，依螢幕與字型實測高度動態計算每頁筆數（6 吋螢幕一頁完整顯示 5 筆以上、不裁切），支援左右滑動與實體翻頁鍵。
- **已下載自動標記**：已存入下載資料夾的書籍會在列表顯示 `✓ 已下載`，按鈕直接變成「**閱讀**」，避免不小心重複下載。
- **檔名安全與完整度檢查**：依 UTF-8 字元邊界截斷中文檔名，先寫入 `.part` 暫存檔並檢查格式完整性（阻擋 HTML 錯誤頁與截斷的 EPUB／PDF），通過才存檔。
- **獨立模組隔離不撞名**：內部模組全部隔離於 `kaijuan.*` 命名空間，就算同時安裝 `KindleFetch` 等其他外掛也不會互相覆蓋衝突。

<a id="快速安裝"></a>
## 🚀 快速安裝

> [!TIP]
> 若使用繁中直排版 **[KOReader TW](https://github.com/aminztw/koreader-tw)**，本外掛**已內建並置於「搜尋 → 中文書城」**，不需要另外下載安裝。

### 1. 下載外掛

直接下載最新版：**[kaijuan.koplugin.zip](https://github.com/aminztw/kaijuan.koplugin/releases/latest/download/kaijuan.koplugin.zip)**（也可至 [Releases 頁面](https://github.com/aminztw/kaijuan.koplugin/releases/latest) 下載或直接 `git clone`）。

解壓縮後會直接得到 `kaijuan.koplugin/` 資料夾（單層結構，直接看得到 `main.lua` 與 `_meta.lua`，不用改名也不要多包一層資料夾）。

### 2. 放進閱讀器

接上傳輸線，把整個 `kaijuan.koplugin/` 資料夾複製到對應位置：

- **Kindle**：`koreader/plugins/kaijuan.koplugin/`
- **Kobo**：`.adds/koreader/plugins/kaijuan.koplugin/`（看不到 `.adds` 的話，請先在電腦開啟「顯示隱藏檔案」）
- **Android（HyRead、文石 BOOX 等）**：`/sdcard/koreader/plugins/kaijuan.koplugin/`

### 3. 重開 KOReader 並開啟

重新啟動 KOReader，點上方選單 **搜尋 → 中文書城** 即可使用（也可以在手勢管理或 QuickMenu 綁定快速開啟／直接搜尋動作）。

<a id="支援書源"></a>
## 📚 支援書源

### 1. 內建 4 大免費中文書源（全部支援「逛書架」）

| 書源名稱 | 特色與內容 | 逛書架分類 | 支援格式 |
| --- | --- | --- | --- |
| **寶島書庫**（[`epub.tw`](https://www.epub.tw/)） | 台灣精選創用 CC 與公領域繁體中文電子書 | 依網站分類即時瀏覽（人物傳記、歷史、社會、科技等） | EPUB（部分書目為外部頁面取得） |
| **維基文庫**（[`Wikisource`](https://zh.wikisource.org/)） | 公領域古籍、詩詞、史書與經典文學，由官方 WS-Export 即時打包 | **必讀古典名著**（20 部精選）、古典小說、古典詩集、宋詞與詞集、古代歷史、諸子百家 | EPUB 3、TXT |
| **古騰堡中文書庫**（[`Project Gutenberg`](https://www.gutenberg.org/)） | 國際公領域中文館藏，已自動排除有聲書 | 直接翻頁瀏覽全部中文館藏 | EPUB、MOBI、TXT |
| **公開數位圖書館**（[`Internet Archive`](https://archive.org/)） | 海量免借閱公開中文書與古籍掃描本（已排除受限借閱項目） | 熱門公開中文書、古典文學與小說、中國歷史與古籍、哲學與思想、臺灣文獻 | EPUB、MOBI、PDF、DjVu、TXT、CBZ、CBR |

> [!TIP]
> 維基文庫分類頁內建 5 分鐘快取、寶島書庫搜尋內建 10 分鐘快取，來回逛書架更快，也降低對公開網站的重複請求。

### 2. 自訂私人 OPDS 書庫

支援 **Calibre、Calibre-Web、Kavita、Komga** 與各類靜態 OPDS 1.2 目錄：
- 輸入網址後會自動探測 OPDS 目錄（必要時自動補 `/opds` 重試）與 OpenSearch 搜尋範本。
- 支援多層分類資料夾瀏覽與「`← 上一層`」返回堆疊。
- 支援選填帳號密碼（透過暫存 curl 設定檔傳遞，不暴露於命令列參數或日誌）。

<a id="快速上手"></a>
## 🧭 快速上手

開啟後會直接進入三分頁全螢幕主畫面：

- **找書**：點擊搜尋列輸入書名或作者，或直接點「最近搜尋」與「新手試搜推薦」標籤一鍵查詢；點「搜尋範圍」可快速勾選要查哪些書源；有下載紀錄時下方也會出現「**最近下載**」按鈕，點一下即可快速開啟先前下載的書籍。
- **逛書架**：不用打字，直接挑選 **寶島書庫 / 維基文庫 / 古騰堡中文書庫 / 公開數位圖書館** 或已新增的私人書庫，依分類翻頁找書。
- **我的書庫**：新增與管理 OPDS 私人書庫；移除時採兩段式確認，不會誤按刪除。
- **右上角「說明」**：內建 4 頁大字新手指南（3 步驟、找書來源、私人書庫、小提醒）。
- **右上角「設定」**：可開關繁簡雙向搜尋、切換偏好字體（繁／簡／不限）、調整偏好電子書格式（推薦 EPUB）、啟用書源、變更下載資料夾（支援資料夾清單選擇／手動輸入／恢復預設）與清除最近搜尋紀錄。

<a id="常見問題"></a>
## ❓ 常見問題

<details>
<summary>裝好後找不到「中文書城」？</summary>

請確認資料夾結構為 `plugins/kaijuan.koplugin/_meta.lua` 與 `main.lua`（第一層直接看得到，沒有多包一層資料夾），然後重新啟動 KOReader。
</details>

<details>
<summary>維基文庫下載比較慢怎麼辦？可以中途取消嗎？</summary>

維基文庫會在你按下下載時由官方 WS-Export 即時打包成乾淨的 EPUB 3，篇幅大的古典名著可能需要 10～60 秒（逾時上限設為 90 秒）。畫面上會顯示已下載大小，想放棄時直接點一下螢幕或按任意鍵即可取消並自動清除暫存檔。
</details>

<details>
<summary>為什麼寶島書庫部分書籍只顯示「查看」不能直接下載？</summary>

寶島書庫中少數書籍是連到外部平台（如 Kobo、Gumroad）免費取得，並非直接 EPUB 下載連結。中文書城不會誤抓網頁檔，而是明確標示「外部頁面取得」，點進去即可查看完整書介與取得網址。
</details>

<details>
<summary>下載過的書會重複下載嗎？</summary>

不會。只要下載資料夾內已有相同書檔，書架與搜尋結果卡片會標示 `✓ 已下載` 並把按鈕改成「**閱讀**」；詳情頁也會優先顯示「**立即閱讀**」，想重抓時再點「重新下載」即可。
</details>

<details>
<summary>如何連接家裡的 Calibre／Calibre-Web／Kavita／Komga 書庫？</summary>

切到主畫面的 **我的書庫**，點 **＋ 新增私人書庫（OPDS）**，填入網址（例如 `http://192.168.1.10:8080/opds`）即可；若書庫沒有設密碼，帳號密碼欄留空就好。
</details>

<details>
<summary>同時裝了 KindleFetch 或其他外掛會衝突嗎？</summary>

不會。本外掛內部所有模組皆隔離於 `kaijuan.*` 命名空間下，不會覆寫或污染其他外掛在 `package.loaded` 裡的同名模組。
</details>

## 🧩 相關外掛與 KOReader TW

| 專案 | 做什麼用 |
| --- | --- |
| **[KOReader TW](https://github.com/aminztw/koreader-tw)** | 繁中直排版 KOReader（已內建下列全部四款外掛與台灣直排標點、安裝腳本） |
| [tcfontman.koplugin](https://github.com/aminztw/tcfontman.koplugin) | 連 Wi-Fi 下載並管理 15 款免費繁中、簡轉繁與注音字型 |
| [pocketdictionary.koplugin](https://github.com/aminztw/pocketdictionary.koplugin) | 離線下載並查詢教育部與多語辭典，支援繁簡互通與 Kobo／BOOX／HyRead 原生字典 |
| [bopomofo.koplugin](https://github.com/aminztw/bopomofo.koplugin) | 離線繁體中文注音輸入法 |

## 🙏 致謝與授權

### 版權與來源說明

本外掛僅作為 KOReader 的中立客戶端工具，**不託管、不重製、不散布任何電子書檔案**；各書源內容與授權狀態均由原站台與上傳者負責，請依所在地著作權法合理使用：

- **寶島書庫（epub.tw）**：站內書目皆標註創用 CC 或 CC0 授權；需透過外部平台取得的書籍僅顯示說明與網址，不代為抓取。
- **維基文庫（Chinese Wikisource）**：以公領域及創用 CC 授權文本為主。
- **古騰堡中文書庫（Project Gutenberg）**：公領域館藏。
- **公開數位圖書館（Internet Archive）**：查詢時已強制排除受限借閱項目（`NOT access-restricted-item:true`），惟該平台開放一般使用者上傳，下載前仍請留意個別項目授權標示。

### 開發與測試

專案內建零相依 LuaJIT 測試執行器，同時相容 `busted` 語法；格式與 lint 設定位於 `stylua.toml` 與 `.luacheckrc`：

```bash
# 使用系統 luajit 執行全部離線單元測試
luajit test.lua

# 若環境有安裝 busted 亦可直接執行
busted
```

完整目錄結構、`kaijuan.*` 模組隔離設計、新增書源規範與打包發佈流程請見 [`DEVELOPMENT.md`](DEVELOPMENT.md)；版本變更紀錄請見 [`CHANGELOG.md`](CHANGELOG.md)。

### 致謝與授權

- 感謝 **寶島書庫（epub.tw）**、**維基文庫（Wikimedia）**、**Project Gutenberg**、**Internet Archive** 與 KOReader 社群。
- 架構設計參考自 [`KindleFetch.koplugin`](https://github.com/william-spongberg/KindleFetch.koplugin)（MIT License），卡片式 UI 與下載進度設計對齊本系列外掛風格。
- 本專案採用 [`MIT License`](LICENSE) 授權。
- <sub>命名小記：`kaijuan` 取自「開卷有益」，外掛介面則以更直覺的「中文書城」呈現。</sub>
