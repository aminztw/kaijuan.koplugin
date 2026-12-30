<div align="center">

# kaijuan.koplugin — 開卷文獻庫 (Chinese Ebook Catalog)

Search, browse, and download free legal Chinese ebooks directly over Wi-Fi on Kindle, Kobo, or Android.

[![Release](https://img.shields.io/github/v/release/aminztw/kaijuan.koplugin?label=Release&style=flat-square&color=2f363d)](https://github.com/aminztw/kaijuan.koplugin/releases/latest)
[![Platforms](https://img.shields.io/badge/Platforms-Kindle%20%7C%20Kobo%20%7C%20Android-586069?style=flat-square)](#install)
[![License](https://img.shields.io/badge/License-MIT-586069?style=flat-square)](LICENSE)

[⬇️ Download Latest](https://github.com/aminztw/kaijuan.koplugin/releases/latest/download/kaijuan.koplugin.zip) · [🚀 Quick Install](#install) · [⭐ Key Features](#features) · [📚 Sources](#sources) · [❓ FAQ](#faq) · [📝 Changelog](CHANGELOG.md) · [🛠️ Development](DEVELOPMENT.md) · [🌐 繁體中文](README.md)

</div>

---

| <img src="docs/screenshots/home.png" width="240" alt="Home search screen" /> | <img src="docs/screenshots/browse.png" width="240" alt="Browse shelves screen" /> | <img src="docs/screenshots/search.png" width="240" alt="Multi-source search results" /> |
| :---: | :---: | :---: |
| **Search Home**<br />Quick picks &amp; overflow menu | **Browse Shelves**<br />Taiwan Gov Library &amp; MOJ Laws | **Search Results**<br />Source tabs &amp; heritage guides |
| <img src="docs/screenshots/datagov.png" width="240" alt="Taiwan Gov Library categories" /> | <img src="docs/screenshots/openmuseum.png" width="240" alt="Open Museum exhibition shelf" /> | <img src="docs/screenshots/wikisource.png" width="240" alt="Wikisource shelves" /> |
| **Taiwan Gov Library**<br />Curated &amp; exploration index | **Open Museum**<br />Academia Sinica open exhibitions | **Wikisource Shelves**<br />Classics, Confucian/Daoist &amp; TCM |
| <img src="docs/screenshots/gutenberg.png" width="240" alt="Project Gutenberg Chinese catalog" /> | <img src="docs/screenshots/detail.png" width="240" alt="Book details and license badge" /> | <img src="docs/screenshots/reader_cover.png" width="240" alt="Pure-CSS vertical offline book cover" /> |
| **Project Gutenberg**<br />Public-domain Chinese classics | **Details &amp; Licensing**<br />Agency &amp; open-license attribution | **Pure-CSS Offline Cover**<br />Clean vertical reading layout |

<a id="features"></a>
## ⭐ Key Features

- **Multiple legal Chinese catalogs + private OPDS**: Built-in **臺灣政府書庫 (`data.gov.tw` / `data.boch.gov.tw`)**, **全國法規資料庫 (`law.moj.gov.tw`)**, **CBETA 中華電子佛典 (`DILA-edu/CBETA-txt`)**, epub.tw, Chinese Wikisource, Project Gutenberg, and Internet Archive, plus your own **Calibre / Calibre-Web / Kavita / Komga** library.
- **Bidirectional Traditional/Simplified search & local shelf filter**: Searching `紅樓夢` or `红楼梦` queries both scripts and deduplicates results; shelves support instant offline filtering (including heritage building types such as `寺廟`, `書院`, `城郭`) plus tap-to-filter heritage type chips for monuments and historic buildings, and existing files show `✓ 已下載`.
- **Offline-first browsing & direct Wi-Fi downloads**: Browse bundled indexes (Taiwan Gov Library, MOJ Laws, CBETA, Wikisource curated shelves) and read downloaded books even in airplane mode; Wi-Fi is only requested when downloading, updating indexes, or opening online-only catalogs. Downloads auto-sort into per-source subfolders (backward compatible with legacy root files), check free space, support tap-to-cancel progress, and work natively on **stock Kobo without `curl`**.
- **High-contrast E-Ink card UI & one-tap exit**: Clean black-on-white layout with swipe and hardware page-turn support; home's top-right menu icon (`☰`) consolidates Guide, Settings, Recent Downloads, Check for Updates, and Close, while sub-page **Close** exits the entire plugin at once.

<a id="install"></a>
## 🚀 Quick Install

> [!TIP]
> **[KOReader TW](https://github.com/aminztw/koreader-tw)** already bundles this plugin at **Search → 開卷文獻庫**.

1. Download **[kaijuan.koplugin.zip](https://github.com/aminztw/kaijuan.koplugin/releases/latest/download/kaijuan.koplugin.zip)** (or from [Releases](https://github.com/aminztw/kaijuan.koplugin/releases/latest) / `git clone`) and unzip it.
2. Copy `kaijuan.koplugin/` into your KOReader `plugins/` folder:

   | Device | Path |
   | --- | --- |
   | **Kindle** | `koreader/plugins/kaijuan.koplugin/` |
   | **Kobo** | `.adds/koreader/plugins/kaijuan.koplugin/` (show hidden files) |
   | **Android** | `/sdcard/koreader/plugins/kaijuan.koplugin/` |

3. Restart KOReader and open **Search → 開卷文獻庫** (also bindable to gestures or QuickMenu).

<a id="sources"></a>
## 📚 Supported Sources

Listed in default Browse order:

| Source | Highlights | Browse Categories | Formats |
| --- | --- | --- | --- |
| **臺灣政府書庫** ([`data.gov.tw`](https://data.gov.tw/) / [`data.boch.gov.tw`](https://data.boch.gov.tw/) / [`data.taipei`](https://data.taipei/)) | Official Taiwanese public publications, cultural heritage guides & Taipei City open publications (`OGDL-TW-1.0` / `CC` / `CC BY-NC` attribution; `NC` for personal non-commercial reading; law/regulation datasets excluded) | 5 curated categories; exploration index (7 balanced themes; weekly link-checked PDFs); plus Taipei City Publications (`臺北文獻`, Culture & Arts, Science & Nature, City Life) | PDF, clean offline HTML (with pure-CSS E-Ink cover page) |
| **開放博物館** ([`openmuseum.tw`](https://openmuseum.tw/)) | Academia Sinica Center for Digital Cultures exhibitions (only long-form exhibitions with ≥ 50% exhibits under `PDM`/`CC0`/`OGDL-TW-1.0`/`CC BY`/`CC BY-SA`/`CC BY-NC`/`CC BY-NC-SA`; restricted exhibits skipped; `NC` for personal non-commercial reading) | **4 quick filters**: History & Archaeology, Art & Culture, Nature & Science, Photo & Life (lightweight offline index, converted on download) | Clean offline HTML (pure-CSS cover, degraded interactive lists, attribution footer) |
| **維基開放書庫** ([`Wikisource`](https://zh.wikisource.org/) / [`Wikivoyage`](https://zh.wikivoyage.org/) / [`Wikibooks`](https://zh.wikibooks.org/) / [`Wikipedia`](https://zh.wikipedia.org/)) | Table-driven integration of 4 Wikimedia sites (CC BY-SA 4.0): classics, travel guides, open textbooks, and encyclopedia articles | **Wikisource** (14 curated/live categories); **Wikivoyage** (Taiwan & Japan cities); **Wikibooks** (chapter subpage picker); **Wikipedia** (featured topics); in-library capped 4-site search | EPUB 3, TXT (Wikisource); clean offline HTML (others, prefixed to avoid collisions) |
| **寶島書庫** ([`epub.tw`](https://www.epub.tw/)) | Taiwanese CC & public-domain Traditional Chinese ebooks | Live site categories | EPUB (some link externally) |
| **古騰堡中文書庫** ([`Project Gutenberg`](https://www.gutenberg.org/)) | Public-domain Chinese catalog (no audiobooks) | Full paginated catalog | EPUB, MOBI, TXT |
| **公開數位圖書館** ([`Internet Archive`](https://archive.org/)) | Public Chinese books & scans (restricted loans excluded) | Popular, literature, history, philosophy, Taiwan | EPUB, MOBI, PDF, DjVu, TXT, CBZ, CBR |
| **全國法規資料庫** ([`law.moj.gov.tw`](https://law.moj.gov.tw/)) | Active Taiwan laws & orders (Copyright Act Art. 9; abolished entries excluded) | **Constitution & Laws** (six-laws taxonomy, bundled offline); **Orders** (slim agency splits loaded on demand, synced weekly) | Clean offline HTML (line-by-line streaming parser, chapter/part TOC, pure-CSS cover) |
| **考選部歷屆試題** ([`moex.gov.tw`](https://wwwq.moex.gov.tw/exam/wFrmExamQandASearch.aspx)) | Taiwan MOEX past exam questions & answers (Copyright Act Art. 9 public domain) | **3 categories**: Civil Service General/Local, Special Exams, Professional/Technical Exams (year filter chips, pinned common subjects, hash-validated cache) | PDF (questions, standard answers, revised answers in FAT32-safe folders) |
| **CBETA 中華電子佛典** ([`DILA-edu/CBETA-txt`](https://github.com/DILA-edu/CBETA-txt)) | Non-commercial free distribution | **Featured Sutras** pinned + Prajñāpāramitā, Lotus, Pure Land, Chan, Avataṃsaka, etc. (per-juan download for long sutras) | Clean offline HTML (streaming parser, juan/chapter TOC, pure-CSS cover) |

- **Custom OPDS**: Add a URL under **我的書庫** (auto-probes `/opds`), with nested folder navigation and optional login credentials.
- **Three tabs & overflow menu**: **找書** (search, quick picks, recent downloads), **逛書架** (browse by category; tap **☆ 常逛** inside any shelf to pin up to 8 shortcuts, shown at the top of Browse alongside **★ 常逛分類** and **↺ 上次瀏覽**), and **我的書庫** (manage OPDS). Tap the top-right menu icon (`☰`) for **Guide**, **Settings** (including per-source subfolders), **Recent Downloads**, **Update Local Indexes**, **Check for Updates**, and **Close**.
- **Taiwan Gov Library customization**: Tap **自訂** inside the shelf to explore official publications, bookmark items with one tap (`★ 收藏`), or add a `data.gov.tw` dataset ID into **我的收藏與自訂**.

> [!TIP]
> Bundled indexes for Taiwan Gov Library, MOJ Laws, and CBETA work offline; tap **Update Local Indexes** in the top-right overflow menu anytime to fetch the latest indexes.

<a id="faq"></a>
## ❓ FAQ

<details>
<summary>The plugin doesn't appear after installation?</summary>

Confirm `plugins/kaijuan.koplugin/main.lua` and `_meta.lua` sit directly inside one folder (no extra nesting), then restart KOReader.
</details>

<details>
<summary>How are Taiwan Gov Library licenses and A4 PDFs handled?</summary>

All built-in and indexed items use **OGDL-TW-1.0** with mandatory agency and license attribution on every entry and HTML footer. For A4 government PDFs, enable KOReader's built-in **Auto Crop** or **Reflow**; HTML articles (exhibitions, museum stories, monuments, historic buildings) scale font size natively.
</details>

<details>
<summary>Does it work on stock Kobo without curl?</summary>

Yes. When `curl` is missing or fails, the plugin automatically falls back to KOReader's LuaSec/HTTP stack with manual redirect handling, same-origin credential protection, and streaming file downloads.
</details>

<details>
<summary>Why are Wikisource downloads slower, and can I cancel them?</summary>

WS-Export builds fresh EPUB 3 files on demand; large classics take 10–60s (90s timeout). Tap anywhere or press a key to cancel and clean up temp files.
</details>

<details>
<summary>Why do some epub.tw entries only show a "View" button?</summary>

A few titles link to external storefronts (Kobo, Gumroad) instead of direct EPUBs; tapping shows the description and URL rather than saving HTML.
</details>

<details>
<summary>Will it conflict with KindleFetch or other plugins?</summary>

No. All internal modules live under the isolated `kaijuan.*` namespace and never overwrite sibling plugins' modules.
</details>

## 🙏 Credits & License

- Neutral KOReader client — **does not host, reproduce, or redistribute any ebook files**. Only lightweight open-data indexes (`data/datagov_index.json`, `data/cbeta_index.json`, `data/moj_law/`, `data/taipei_pub/`, `data/moex/`) and slim OGDL-TW-1.0 cultural heritage splits (`data/boch/`) are hosted on GitHub. Rights remain with each source platform, agency, and uploader.
- Thanks to **data.gov.tw**, **Taipei Open Data (`data.taipei`)**, **Bureau of Cultural Heritage (`data.boch.gov.tw`)**, **Laws & Regulations Database of the ROC (`law.moj.gov.tw`)**, **MOEX Past Exam Platform (`moex.gov.tw`)**, **CBETA (`DILA-edu/CBETA-txt`)**, **epub.tw**, **Wikimedia**, **Project Gutenberg**, **Internet Archive**, and the KOReader community.
- Architecture, tests, and packaging: [`DEVELOPMENT.md`](DEVELOPMENT.md) · Changelog: [`CHANGELOG.md`](CHANGELOG.md) · License: [`MIT License`](LICENSE).
- <sub>Naming note: `kaijuan` comes from 「開卷有益」 (opening a book is beneficial); the UI displays 「開卷文獻庫」.</sub>
