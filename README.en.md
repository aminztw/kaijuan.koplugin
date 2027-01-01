<div align="center">

# kaijuan.koplugin — 開卷文獻庫 (Chinese Ebook Catalog)

**Turn your e-reader into a pocket Taiwanese public library over Wi-Fi.**

No cables, no computer, no sketchy sites.<br />
National Palace Museum exhibitions, Academia Sinica Open Museum, Taiwan laws, MOEX past exams, Buddhist sutras, classics, and your own Calibre library—<br />
**one tap turns them into clean, readable offline ebooks.**

[![Release](https://img.shields.io/github/v/release/aminztw/kaijuan.koplugin?label=Release&style=flat-square&color=2f363d)](https://github.com/aminztw/kaijuan.koplugin/releases/latest)
[![Platforms](https://img.shields.io/badge/Platforms-Kindle%20%7C%20Kobo%20%7C%20Android-586069?style=flat-square)](#install)
[![License](https://img.shields.io/badge/License-AGPL--3.0-586069?style=flat-square)](LICENSE)

[⬇️ Download Latest](https://github.com/aminztw/kaijuan.koplugin/releases/latest/download/kaijuan.koplugin.zip) · [🚀 Quick Install](#install) · [📚 Sources](#sources) · [❓ FAQ](#faq) · [📝 Changelog](CHANGELOG.md) · [🛠️ Development](DEVELOPMENT.md) · [🌐 繁體中文](README.md)

<br />

<img src="docs/screenshots/hero.png" width="880" alt="KaiJuan screenshots: Browse shelves, Open Museum exhibitions, and pure-CSS vertical offline book cover" />

</div>

---

Finding your next book shouldn't start with plugging a cable into a laptop. **kaijuan.koplugin** brings curated Taiwanese public publications and world public-domain Chinese catalogs into one E-Ink-first bookshelf that stays browsable even in airplane mode.

## 1. Browse without typing: Taiwan catalogs meet public-domain classics

Typing on E-Ink is slow, so browsing comes first. Lightweight local indexes keep government publications, Open Museum exhibitions, MOEX exams, active laws, Wikimedia collections, and CBETA sutras browsable offline. Pin up to 8 favorite shelves with **`☆ 常逛`**, and jump right back via **`↺ 上次瀏覽`**.

| <img src="docs/screenshots/browse.png" width="220" alt="Browse shelves screen" /> | <img src="docs/screenshots/datagov.png" width="220" alt="Taiwan Gov Library categories" /> | <img src="docs/screenshots/openmuseum.png" width="220" alt="Open Museum exhibition shelf" /> |
| :---: | :---: | :---: |
| **Browse Shelves**<br />Growing legal Chinese catalogs | **Taiwan Gov Library**<br />Museums, heritage &amp; civic books | **Open Museum**<br />Academia Sinica open exhibitions |
| <img src="docs/screenshots/moex.png" width="220" alt="MOEX past exams year filter" /> | <img src="docs/screenshots/wikisource.png" width="220" alt="Wikisource shelves" /> | <img src="docs/screenshots/gutenberg.png" width="220" alt="Project Gutenberg Chinese catalog" /> |
| **MOEX Past Exams**<br />Tap-to-filter years &amp; clean names | **Wikimedia Open Library**<br />Classics, travel, textbooks &amp; essays | **Project Gutenberg**<br />Public-domain Chinese classics |

## 2. Remember only a title? Search Traditional & Simplified at once

Searching `紅樓夢` or `红楼梦` queries both scripts and deduplicates results automatically. The same query, enabled sources, and script settings reuse complete results for 10 minutes to avoid repeat network requests. Filter across sources with one tap, use local shelf filtering (including heritage building types like `寺廟` or `書院`), and spot already-saved titles marked `✓ 已下載`.

When a Wikisource page is structurally an anthology, collection, or version index, KaiJuan offers **Browse Items** or **Choose Version** instead of downloading a link-only table of contents as one EPUB. Complete works marked `edition=yes` still export as a whole; uncertain or failed analysis falls back to viewing or downloading the original whole page.

| <img src="docs/screenshots/home.png" width="240" alt="Home search screen" /> | <img src="docs/screenshots/search.png" width="240" alt="Multi-source search results" /> |
| :---: | :---: |
| **Search Home**<br />Quick picks &amp; top-right `☰` menu | **Multi-Source Search**<br />Cross-script dedup &amp; source chips |

## 3. No cluttered web pages—just pure-CSS covers and clean vertical reading

When downloading exhibitions, statutes, or sutras, KaiJuan strips scripts, sidebars, and ads, converts interactive blocks into clean text lists, and outputs a **pure-CSS cover page** plus crisp reflowable HTML with mandatory agency and license attribution in the footer.

| <img src="docs/screenshots/detail.png" width="220" alt="Book details and license badge" /> | <img src="docs/screenshots/reader_cover.png" width="220" alt="Pure-CSS vertical offline book cover" /> | <img src="docs/screenshots/reader_body.png" width="220" alt="Clean offline vertical body reading page" /> |
| :---: | :---: | :---: |
| **Clear Licensing &amp; Source**<br />Agency &amp; `OGDL-TW-1.0` / CC badges | **Pure-CSS Offline Cover**<br />Works in horizontal &amp; vertical modes | **Clean Vertical Reading**<br />Ad-free, scalable, airplane-mode ready |

## 4. Connect your own Calibre / OPDS home library too

- **Custom OPDS**: Add any URL under **我的書庫** (auto-probes `/opds`), with nested folder browsing and optional login credentials.
- **Stock Kobo compatible (no `curl`)**: Automatically falls back to KOReader's LuaSec/HTTP stack with manual redirect handling, same-origin credential protection, and streaming downloads.
- **Monochrome & Kaleido 3 tuned**: High-contrast pure black-and-white on standard E-Ink; subtle per-source color ribbons and status pills on color panels.
- **Safe offline downloads**: Free-space checks, tap-to-cancel temp cleanup, per-source subfolders, plus **Update Local Indexes** and **Check for Updates** inside the top-right `☰` menu.

---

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

<details open>
<summary><b>Expand / collapse full source, license, and format table (in default Browse order; actively growing)</b></summary>

| Source | Highlights | Browse Categories | Formats |
| --- | --- | --- | --- |
| **臺灣政府書庫** ([`data.gov.tw`](https://data.gov.tw/) / [`data.boch.gov.tw`](https://data.boch.gov.tw/) / [`data.taipei`](https://data.taipei/)) | Official Taiwanese public publications, cultural heritage guides & Taipei City open publications (`OGDL-TW-1.0` / `CC` / `CC BY-NC` attribution; `NC` for personal non-commercial reading; law/regulation datasets excluded) | 5 curated categories; exploration index (7 balanced themes; weekly link-checked PDFs); plus Taipei City Publications (`臺北文獻`, Culture & Arts, Science & Nature, City Life) | PDF, clean offline HTML (with pure-CSS E-Ink cover page) |
| **開放博物館** ([`openmuseum.tw`](https://openmuseum.tw/)) | Academia Sinica Center for Digital Cultures exhibitions (only long-form exhibitions with ≥ 50% exhibits under `PDM`/`CC0`/`OGDL-TW-1.0`/`CC BY`/`CC BY-SA`/`CC BY-NC`/`CC BY-NC-SA`; restricted exhibits skipped; `NC` for personal non-commercial reading) | **4 quick filters**: History & Archaeology, Art & Culture, Nature & Science, Photo & Life (lightweight offline index, converted on download) | Clean offline HTML (pure-CSS cover, degraded interactive lists, attribution footer) |
| **國家文化記憶庫** ([`tcmb.culture.tw`](https://tcmb.culture.tw/)) | Ministry of Culture Taiwan Cultural Memory Bank keyless OpenData API (strictly excludes `ND`, restricted, and undetermined items; allows `OGDL-TW-1.0`/`CC0`/`PDM`/`CC BY`/`CC BY-SA`/`CC BY-NC`/`CC BY-NC-SA`; `NC` for personal non-commercial reading) | **9 official themes**: Art & Humanity, Culture & Religion, Space & Geography, People & Group, Social & Politic, Ethnic & Language, Industry & Economic, Ecology & Environment, Other (offline theme search & paginated browsing) | Clean offline HTML (single entries plus per-page anthology with TOC, preserving agency, license &amp; source URL) |
| **維基開放書庫** ([`Wikisource`](https://zh.wikisource.org/) / [`Wikivoyage`](https://zh.wikivoyage.org/) / [`Wikibooks`](https://zh.wikibooks.org/) / [`Wikipedia`](https://zh.wikipedia.org/)) | Table-driven integration of 4 Wikimedia sites (CC BY-SA 4.0): classics, travel guides, open textbooks, and encyclopedia articles | **Wikisource** (14 curated/live categories); **Wikivoyage** (Taiwan & Japan cities); **Wikibooks** (chapter subpage picker); **Wikipedia** (featured topics); in-library capped 4-site search | EPUB 3, TXT (Wikisource); clean offline HTML (others, prefixed to avoid collisions) |
| **寶島書庫** ([`epub.tw`](https://www.epub.tw/)) | Taiwanese CC & public-domain Traditional Chinese ebooks | Live site categories | EPUB (some link externally) |
| **古騰堡中文書庫** ([`Project Gutenberg`](https://www.gutenberg.org/)) | Public-domain Chinese catalog (no audiobooks) | Full paginated catalog | EPUB, MOBI, TXT |
| **公開數位圖書館** ([`Internet Archive`](https://archive.org/)) | Public Chinese books & scans (restricted loans excluded) | Popular, literature, history, philosophy, Taiwan | EPUB, MOBI, PDF, DjVu, TXT, CBZ, CBR |
| **全國法規資料庫** ([`law.moj.gov.tw`](https://law.moj.gov.tw/)) | Active Taiwan laws & orders (Copyright Act Art. 9; abolished entries excluded) | **Constitution & Laws** (six-laws taxonomy, bundled offline); **Orders** (slim agency splits loaded on demand, synced weekly) | Clean offline HTML (line-by-line streaming parser, chapter/part TOC, pure-CSS cover) |
| **考選部歷屆試題** ([`moex.gov.tw`](https://wwwq.moex.gov.tw/exam/wFrmExamQandASearch.aspx)) | Taiwan MOEX past exam questions & answers (Copyright Act Art. 9 public domain) | **3 categories**: Civil Service General/Local, Special Exams, Professional/Technical Exams (year filter chips, pinned common subjects, hash-validated cache) | PDF (questions, standard answers, revised answers in FAT32-safe folders) |
| **宗教經典書庫** ([`CBETA`](https://github.com/DILA-edu/CBETA-txt) / [`Wikisource`](https://zh.wikisource.org/) / [`QuranEnc.com`](https://quranenc.com/)) | Unified 4-tradition open scriptures: CBETA non-commercial free distribution, 1919 CUV Bible &amp; Daozang classics (public domain, Wikisource CC BY-SA 4.0), QuranEnc verbatim translation (with version attribution) + early public-domain translations | **Buddhism** (28 core CBETA sutras, per-juan download); **Daoism** (28 classics incl. *Daodejing* &amp; *Zhuangzi*); **Christianity** (7 featured picks + all 66 CUV Bible books); **Islam** (full EPUB &amp; early translations surfaced first + all 114 Surahs) | Clean offline HTML (pure-CSS cover, streaming parser, attribution footer), EPUB |

</details>

> [!TIP]
> Inside **臺灣政府書庫**, tap **自訂** to explore official publications, bookmark items with **`★ 收藏`**, or add a `data.gov.tw` dataset ID directly.

<a id="faq"></a>
## ❓ FAQ

<details>
<summary>The plugin doesn't appear after installation?</summary>

Confirm `plugins/kaijuan.koplugin/main.lua` and `_meta.lua` sit directly inside one folder (no extra nesting), then restart KOReader.
</details>

<details>
<summary>How are Taiwan Gov Library licenses and A4 PDFs handled?</summary>

All built-in and indexed items use **OGDL-TW-1.0** or compatible open licenses with mandatory agency and license attribution on every entry and HTML footer. For A4 government PDFs, enable KOReader's built-in **Auto Crop** or **Reflow**; HTML articles scale font size natively.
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
<summary>Why does the same search open without querying again?</summary>

To reduce network waits and repeated requests to source sites, the same query, enabled sources, and Traditional/Simplified setting reuse complete results for 10 minutes. Results refresh after the cache expires, when those conditions change, or after using **Update Local Indexes** from the top-right menu; results containing a source error are not cached.
</details>

<details>
<summary>Can I read individual works from a Wikisource index page?</summary>

Yes. KaiJuan detects high-density linked collections and version pages and offers **Browse Items / Choose Version**. For example, *300 Tang Poems* can be exported one poem at a time. Complete works marked `edition=yes` remain whole-book exports, and ambiguous pages always offer the original whole-page fallback.
</details>

<details>
<summary>Will it conflict with KindleFetch or other plugins?</summary>

No. All internal modules live under the isolated `kaijuan.*` namespace and never overwrite sibling plugins' modules.
</details>

---

<p align="center">
  <em>A good bookshelf needs no manual—open it, pick a book, and read in peace.</em>
</p>

## 🧭 KOReader TW Plugin Ecosystem

| Project | Highlights |
| --- | --- |
| **[KOReader TW](https://github.com/aminztw/koreader-tw)** | Traditional Chinese vertical reading &amp; color e-ink tuning, bundling all four plugins below |
| **KaiJuan Library** *(This plugin)* | Browse free legal Chinese catalogs &amp; private OPDS over Wi-Fi as clean offline books |
| **[Pocket Dictionary](https://github.com/aminztw/pocketdictionary.koplugin)** | Official MOE dictionaries, vertical Moedict mode, cross-script lookup &amp; native sync |
| **[TC Font Manager](https://github.com/aminztw/tcfontman.koplugin)** | One-tap Wi-Fi installer for open-source TC, S2T, CNS Ext-B &amp; Bopomofo fonts |
| **[Offline Bopomofo](https://github.com/aminztw/bopomofo.koplugin)** | 170K+ phrase Daqian Zhuyin keyboard with low-flash updates &amp; live T/S toggle |

## 🙏 Credits & License

- Neutral KOReader client — **does not host, reproduce, or redistribute any ebook files**. Only lightweight open-data indexes (`data/datagov_index.json`, `data/openmuseum_index.json`, `data/cbeta_index.json`, `data/moj_law/`, `data/taipei_pub/`, `data/moex/`) and slim OGDL-TW-1.0 cultural heritage splits (`data/boch/`) are hosted on GitHub. Rights remain with each source platform, agency, and uploader.
- Thanks to **data.gov.tw**, **Taipei Open Data (`data.taipei`)**, **Bureau of Cultural Heritage (`data.boch.gov.tw`)**, **Taiwan Cultural Memory Bank (`tcmb.culture.tw`)**, **Academia Sinica Open Museum (`openmuseum.tw`)**, **Laws & Regulations Database of the ROC (`law.moj.gov.tw`)**, **MOEX Past Exam Platform (`moex.gov.tw`)**, **CBETA (`DILA-edu/CBETA-txt`)**, **epub.tw**, **Wikimedia**, **Project Gutenberg**, **Internet Archive**, and the KOReader community.
- Architecture, tests, and packaging: [`DEVELOPMENT.md`](DEVELOPMENT.md) · Changelog: [`CHANGELOG.md`](CHANGELOG.md) · Plugin code is licensed under **GNU AGPLv3** ([`LICENSE`](LICENSE)); bundled `data/` indexes and downloaded books remain governed by each source's original license (OGDL-TW-1.0, CC, public domain, CBETA, etc.).
- <sub>Naming note: `kaijuan` comes from 「開卷有益」 (opening a book is beneficial); the UI displays 「開卷文獻庫」.</sub>
