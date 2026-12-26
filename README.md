<div align="center">

# kaijuan.koplugin — 中文書城

在 Kindle、Kobo 或 Android 上連 Wi-Fi 直接搜尋、逛書架與下載合法中文電子書。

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

- **四大合法中文書源＋私人書庫**：內建免費公開書源，也能連接自家 **Calibre／Calibre-Web／Kavita／Komga** OPDS 書庫。
- **繁簡雙向搜尋＋已下載標記**：查 `紅樓夢` 或 `红楼梦` 都會同時搜尋並去重；書架裡已存過的書自動標記 `✓ 已下載`。
- **連 Wi-Fi 直接抓，下載完馬上讀**：離線會詢問開 Wi-Fi、先檢查剩餘空間、點螢幕即可取消，完成後一鍵「**立即閱讀**」並保留最近下載清單。
- **電子紙友善大字卡片**：白底黑字高對比排版，支援左右滑動與實體翻頁鍵。

<a id="快速安裝"></a>
## 🚀 快速安裝

> [!TIP]
> **[KOReader TW](https://github.com/aminztw/koreader-tw)** 已內建本外掛（**搜尋 → 中文書城**），免另外安裝。

1. 下載 **[kaijuan.koplugin.zip](https://github.com/aminztw/kaijuan.koplugin/releases/latest/download/kaijuan.koplugin.zip)**（或至 [Releases](https://github.com/aminztw/kaijuan.koplugin/releases/latest) 下載／`git clone`）並解壓縮。
2. 將 `kaijuan.koplugin/` 複製到對應位置：

   | 裝置 | 路徑 |
   | --- | --- |
   | **Kindle** | `koreader/plugins/kaijuan.koplugin/` |
   | **Kobo** | `.adds/koreader/plugins/kaijuan.koplugin/`（須顯示隱藏檔案） |
   | **Android** | `/sdcard/koreader/plugins/kaijuan.koplugin/` |

3. 重新啟動 KOReader，從 **搜尋 → 中文書城** 開啟（也可綁定手勢或 QuickMenu）。

<a id="支援書源"></a>
## 📚 支援書源

| 書源名稱 | 內容特色 | 逛書架分類 | 支援格式 |
| --- | --- | --- | --- |
| **寶島書庫**（[`epub.tw`](https://www.epub.tw/)） | 台灣精選 CC 與公領域繁中電子書 | 依網站分類即時瀏覽 | EPUB（部分為外部頁面取得） |
| **維基文庫**（[`Wikisource`](https://zh.wikisource.org/)） | 古籍、詩詞與史書，官方即時打包 | 必讀名著（20 部）、小說、詩詞、歷史、諸子 | EPUB 3、TXT |
| **古騰堡中文書庫**（[`Project Gutenberg`](https://www.gutenberg.org/)） | 國際公領域中文館藏（排除有聲書） | 直接翻頁瀏覽全部館藏 | EPUB、MOBI、TXT |
| **公開數位圖書館**（[`Internet Archive`](https://archive.org/)） | 免借閱公開中文書與古籍掃描本 | 熱門、文學、歷史、哲學、臺灣文獻 | EPUB、MOBI、PDF、DjVu、TXT、CBZ、CBR |

- **自訂私人 OPDS 書庫**：到 **我的書庫** 填入網址即可（必要時自動補 `/opds`），支援多層資料夾與選填帳號密碼。
- **三分頁介面**：**找書**（搜尋／試搜／最近下載）、**逛書架**（免打字依分類找書）、**我的書庫**（管理 OPDS）；右上角可開 **說明** 與 **設定**（繁簡搜尋、偏好格式與下載資料夾）。

> [!TIP]
> 維基文庫分類頁快取 5 分鐘、寶島書庫搜尋快取 10 分鐘，逛書架更流暢也減少對原站的重複請求。

<a id="常見問題"></a>
## ❓ 常見問題

<details>
<summary>裝好後找不到「中文書城」？</summary>

請確認路徑為 `plugins/kaijuan.koplugin/main.lua` 與 `_meta.lua`（第一層不要多包資料夾），再重啟 KOReader。
</details>

<details>
<summary>維基文庫下載比較慢可以取消嗎？</summary>

維基文庫會在按下下載時即時打包 EPUB 3，大部頭名著約需 10～60 秒（逾時上限 90 秒）。過程點螢幕或按任意鍵就能取消並清掉暫存檔。
</details>

<details>
<summary>為什麼寶島書庫部分書籍只顯示「查看」？</summary>

少數書目是連到外部平台（如 Kobo、Gumroad）取得，非直接 EPUB 連結；點進去可查看書介與取得網址，不會誤抓網頁檔。
</details>

<details>
<summary>下載過的書會重複下載嗎？</summary>

不會。資料夾內已有同書時會標示 `✓ 已下載` 並將按鈕改為「**閱讀**」，詳情頁也會優先顯示「**立即閱讀**」。
</details>

<details>
<summary>怎麼連接家裡的 Calibre／Kavita／Komga？</summary>

切到 **我的書庫 → ＋ 新增私人書庫（OPDS）**，填入網址（如 `http://192.168.1.10:8080/opds`）；無密碼時帳號密碼留空即可。
</details>

<details>
<summary>同時裝 KindleFetch 或其他外掛會衝突嗎？</summary>

不會。所有內部模組皆隔離在 `kaijuan.*` 命名空間下，不會覆寫其他外掛的同名模組。
</details>

## 🧩 相關外掛與 KOReader TW

| 專案 | 簡介 |
| --- | --- |
| **[KOReader TW](https://github.com/aminztw/koreader-tw)** | 繁中直排版 KOReader（已內建下列全部四款外掛） |
| [tcfontman.koplugin](https://github.com/aminztw/tcfontman.koplugin) | 連 Wi-Fi 下載 15 款繁中、簡轉繁與注音字型 |
| [pocketdictionary.koplugin](https://github.com/aminztw/pocketdictionary.koplugin) | 離線教育部與多語辭典，支援 Kobo／BOOX／HyRead 原生字典 |
| [bopomofo.koplugin](https://github.com/aminztw/bopomofo.koplugin) | 離線大千注音鍵盤，支援繁簡切換與選字記憶 |

## 🙏 致謝與授權

- 本外掛僅為 KOReader 中立客戶端，**不託管、不重製、不散布任何電子書**；內容授權歸各原站台與上傳者所有，請依所在地法規合理使用。
- 感謝 **寶島書庫（epub.tw）**、**維基文庫（Wikimedia）**、**Project Gutenberg**、**Internet Archive** 與 KOReader 社群；架構參考自 [`KindleFetch.koplugin`](https://github.com/william-spongberg/KindleFetch.koplugin)（MIT）。
- 技術架構、測試指令與發佈流程見 [`DEVELOPMENT.md`](DEVELOPMENT.md)，變更紀錄見 [`CHANGELOG.md`](CHANGELOG.md)，授權採 [`MIT License`](LICENSE)。
- <sub>命名小記：`kaijuan` 取自「開卷有益」，介面以「中文書城」呈現。</sub>
