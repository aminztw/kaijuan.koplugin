# kaijuan.koplugin — Chinese Ebook Catalog

[繁體中文](README.md) | English

![KOReader Plugin](https://img.shields.io/badge/KOReader-Plugin-2ea44f)
![Devices](https://img.shields.io/badge/Devices-Kindle%20%7C%20Kobo%20%7C%20Android-blue)
![License](https://img.shields.io/badge/License-MIT-lightgrey)

**Search, browse, and download legal Chinese ebooks directly on Kindle, Kobo, or Android e-readers over Wi-Fi—no hunting for files or transferring over USB.**

Includes four built-in free Chinese ebook catalogs (**epub.tw / 寶島書庫**, **Chinese Wikisource**, **Project Gutenberg Chinese**, and **Internet Archive Public Chinese**) plus custom **Calibre / Calibre-Web / Kavita / Komga** OPDS libraries. Designed with a high-contrast, large-text E-Ink card UI, bidirectional Traditional/Simplified search, already-downloaded detection, free-space checks, and tap-to-cancel downloads.

[Features](#features) · [Sources](#sources) · [Install](#install) · [Quick Start](#usage) · [FAQ](#faq) · [Related Plugins](#related) · [Development](DEVELOPMENT.md) · [Changelog](CHANGELOG.md)

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/home.png" width="260" alt="Home search screen" /><br /><sub>Search home (quick picks &amp; scope toggle)</sub></td>
    <td align="center"><img src="docs/screenshots/browse.png" width="260" alt="Browse shelves screen" /><br /><sub>Browse shelves (all 4 built-in sources on 1 page)</sub></td>
    <td align="center"><img src="docs/screenshots/guide.png" width="260" alt="Beginner guide" /><br /><sub>Built-in 4-page beginner guide</sub></td>
  </tr>
</table>

<a id="features"></a>
## 📖 Features

- **Direct Wi-Fi search & download**: Prompts to enable Wi-Fi when offline, checks free disk space before downloading, shows live progress on a tap-to-cancel toast, and offers a one-tap **Read Now** button when finished.
- **Recent downloads quick open**: Keeps the latest 10 downloaded books (deduplicated by path) so you can reopen them in one tap from the home screen even after continuing to browse.
- **Four built-in legal Chinese catalogs + custom OPDS**: Browse every built-in source by shelf/category without typing, or add your own self-hosted OPDS 1.2 library.
- **Bidirectional Traditional/Simplified search**: Searching `紅樓夢` or `红楼梦` queries both scripts simultaneously and deduplicates merged results automatically.
- **E-Ink friendly card layout**: High-contrast black-on-white design that measures actual widget height to compute `per_page` dynamically (fits 5+ complete book cards on a 6" 300dpi Kindle without clipping), with swipe and hardware page-turn support.
- **Already-downloaded detection**: Marks books already present in your download folder as `✓ 已下載` and flips the action button to **Read** to avoid accidental duplicate downloads.
- **Safe filenames & integrity verification**: Truncates Chinese filenames strictly on UTF-8 boundaries, downloads to `.part` temporary files, and rejects HTML/JSON error pages or truncated EPUB/PDF files before saving.
- **Isolated `kaijuan.*` module namespace**: Keeps all internal modules isolated via `kaijuan_loader.lua`, preventing `package.loaded` collisions with sibling plugins such as `KindleFetch.koplugin`.

<a id="sources"></a>
## 📚 Supported Sources

### 1. Built-in free Chinese catalogs (all support Browse)

| Source | Highlights | Browse Categories | Formats |
| --- | --- | --- | --- |
| **寶島書庫** ([`epub.tw`](https://www.epub.tw/)) | Curated Taiwanese Creative Commons and public-domain Traditional Chinese ebooks | Live website categories (biography, history, society, tech, etc.) | EPUB (some titles link to external pages) |
| **維基文庫** ([`Wikisource`](https://zh.wikisource.org/)) | Public-domain classics, poetry, and history exported on demand via WS-Export | Must-read classics (20 curated titles), classic novels, poetry, Song ci, ancient history, Hundred Schools | EPUB 3, TXT |
| **古騰堡中文書庫** ([`Project Gutenberg`](https://www.gutenberg.org/)) | Public-domain Chinese catalog (audiobooks automatically excluded) | Paginated full Chinese catalog | EPUB, MOBI, TXT |
| **公開數位圖書館** ([`Internet Archive`](https://archive.org/)) | Publicly accessible Chinese ebooks and scans (restricted lending items excluded) | Popular Chinese books, classic literature, Chinese history, philosophy, Taiwan archives | EPUB, MOBI, PDF, DjVu, TXT, CBZ, CBR |

> **Caching**: Wikisource categories cache for 5 minutes and epub.tw searches cache for 10 minutes to speed up browsing and reduce repeated requests.

### 2. Custom OPDS libraries

Supports **Calibre, Calibre-Web, Kavita, Komga**, and static OPDS 1.2 feeds:
- Automatically probes the catalog URL (retrying with `/opds` if needed) and discovers OpenSearch templates.
- Supports nested folder navigation with a back stack.
- Supports optional HTTP authentication passed securely via a temporary `curl` config file (never exposed on CLI arguments or logs).

<a id="install"></a>
## 📥 Installation

### 1. Download the plugin

Download the latest release directly: **[kaijuan.koplugin.zip](https://github.com/aminztw/kaijuan.koplugin/releases/latest/download/kaijuan.koplugin.zip)** (or visit the [Releases page](https://github.com/aminztw/kaijuan.koplugin/releases/latest) or `git clone`).

Extract it to get the single-level `kaijuan.koplugin/` folder (`main.lua` and `_meta.lua` sit directly inside—no extra nested wrapper folder).

### 2. Copy to KOReader

Copy `kaijuan.koplugin/` into your device's KOReader `plugins/` directory:

- **Kindle**: `koreader/plugins/kaijuan.koplugin/`
- **Kobo**: `.adds/koreader/plugins/kaijuan.koplugin/` (enable hidden files on your computer if `.adds` is not visible)
- **Android (HyRead, BOOX, etc.)**: `/sdcard/koreader/plugins/kaijuan.koplugin/`

### 3. Restart and open

Restart KOReader and open **Search → 中文書城** (placed at the top of the Search menu). You can also bind it to a gesture or QuickMenu action.

<a id="usage"></a>
## 🧭 Quick Start

Opening the plugin shows a three-tab full-screen interface:

- **找書 (Search)**: Tap the search bar or pick a tag under recent searches / recommended classics. Toggle active catalogs via the scope pill, and reopen recently downloaded books via the **最近下載** pill when available.
- **逛書架 (Browse)**: Pick any built-in catalog or custom library to browse by category without typing.
- **我的書庫 (My Libraries)**: Add and manage private OPDS libraries with two-step removal confirmation.
- **Guide (top-right)**: Built-in 4-page beginner walkthrough.
- **Settings (top-right)**: Toggle bidirectional Traditional/Simplified search, preferred script, preferred ebook formats (EPUB recommended), active sources, download folder, and clear search history.

<a id="faq"></a>
## ❓ FAQ

<details>
<summary>The plugin doesn't appear after installation?</summary>

Verify the directory layout is `plugins/kaijuan.koplugin/_meta.lua` and `main.lua` (no extra nested folder), then restart KOReader.
</details>

<details>
<summary>Why are Wikisource downloads slower, and can I cancel them?</summary>

Wikisource packages fresh EPUB 3 files on demand via WS-Export. Large classic works can take 10–60 seconds (timeout is 90s). Live progress is shown on screen; tap anywhere or press a key to cancel and clean up temporary files.
</details>

<details>
<summary>Why do some epub.tw entries only show a "View" button?</summary>

A small number of epub.tw titles link to external storefronts (such as Kobo or Gumroad) rather than a direct EPUB download. The plugin displays the book description and external URL instead of accidentally saving an HTML webpage.
</details>

<details>
<summary>Will it conflict with KindleFetch or other plugins?</summary>

No. All internal modules are isolated under the `kaijuan.*` namespace so they never overwrite identically named modules in `package.loaded`.
</details>

<a id="related"></a>
## 🔗 Compatibility and Related Plugins

Works on stock [KOReader](https://github.com/koreader/koreader) and [KOReader-TW](https://github.com/aminztw/koreader-tw) across Kindle, Kobo, and Android.

Related plugins:
- [tcfontman.koplugin](https://github.com/aminztw/tcfontman.koplugin) — download and manage 15 free Traditional Chinese, S2T, and Bopomofo fonts over Wi-Fi
- [pocketdictionary.koplugin](https://github.com/aminztw/pocketdictionary.koplugin) — download MOE Chinese and multilingual offline dictionaries with S2T/T2S and Kobo/BOOX/HyRead native export
- [bopomofo.koplugin](https://github.com/aminztw/bopomofo.koplugin) — offline Traditional Chinese Bopomofo input

<a id="license"></a>
## 📄 Copyright, Development, and License

- This plugin is a neutral KOReader client and **does not host, reproduce, or redistribute any ebooks**. Rights and licensing remain with each source platform and uploader.
- Architecture, module isolation, tests, and release packaging are documented in [`DEVELOPMENT.md`](DEVELOPMENT.md); version history is in [`CHANGELOG.md`](CHANGELOG.md).
- Run offline unit tests locally with `luajit test.lua` (or `busted`).
- Architecture inspired by [`KindleFetch.koplugin`](https://github.com/william-spongberg/KindleFetch.koplugin) (MIT License); UI cards and download progress align with the companion plugins above.
- Licensed under the [`MIT License`](LICENSE).
- <sub>Naming note: `kaijuan` comes from the idiom 「開卷有益」 (opening a book is always beneficial), while the UI displays the more intuitive name 「中文書城」.</sub>
