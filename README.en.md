<div align="center">

# kaijuan.koplugin — Chinese Ebook Catalog

Search, browse, and download legal Chinese ebooks directly over Wi-Fi on Kindle, Kobo, or Android.

[![Release](https://img.shields.io/github/v/release/aminztw/kaijuan.koplugin?label=Release&style=flat-square&color=2f363d)](https://github.com/aminztw/kaijuan.koplugin/releases/latest)
[![Platforms](https://img.shields.io/badge/Platforms-Kindle%20%7C%20Kobo%20%7C%20Android-586069?style=flat-square)](#install)
[![License](https://img.shields.io/badge/License-MIT-586069?style=flat-square)](LICENSE)

[⬇️ Download Latest](https://github.com/aminztw/kaijuan.koplugin/releases/latest/download/kaijuan.koplugin.zip) · [🚀 Quick Install](#install) · [⭐ Key Features](#features) · [📚 Sources](#sources) · [❓ FAQ](#faq) · [📝 Changelog](CHANGELOG.md) · [🛠️ Development](DEVELOPMENT.md) · [🌐 繁體中文](README.md)

</div>

---

| <img src="docs/screenshots/home.png" width="240" alt="Home search screen" /> | <img src="docs/screenshots/browse.png" width="240" alt="Browse shelves screen" /> | <img src="docs/screenshots/guide.png" width="240" alt="Beginner guide" /> |
| :---: | :---: | :---: |
| **Search Home**<br />Quick picks &amp; scope toggle | **Browse Shelves**<br />All 4 built-in sources on 1 page | **Beginner Guide**<br />Built-in 4-page walkthrough |

<a id="features"></a>
## ⭐ Key Features

- **Four legal Chinese catalogs + private OPDS**: Browse free public sources or add your own **Calibre / Calibre-Web / Kavita / Komga** library.
- **Bidirectional Traditional/Simplified search**: Searching `紅樓夢` or `红楼梦` queries both scripts and deduplicates results; existing files show `✓ 已下載`.
- **Direct Wi-Fi downloads**: Prompts to enable Wi-Fi, checks free space, supports tap-to-cancel progress, offers one-tap **Read Now**, and keeps a recent downloads list.
- **High-contrast E-Ink card UI**: Clean black-on-white layout with swipe and hardware page-turn support.

<a id="install"></a>
## 🚀 Quick Install

> [!TIP]
> **[KOReader TW](https://github.com/aminztw/koreader-tw)** already bundles this plugin at **Search → 中文書城**.

1. Download **[kaijuan.koplugin.zip](https://github.com/aminztw/kaijuan.koplugin/releases/latest/download/kaijuan.koplugin.zip)** (or from [Releases](https://github.com/aminztw/kaijuan.koplugin/releases/latest) / `git clone`) and unzip it.
2. Copy `kaijuan.koplugin/` into your KOReader `plugins/` folder:

   | Device | Path |
   | --- | --- |
   | **Kindle** | `koreader/plugins/kaijuan.koplugin/` |
   | **Kobo** | `.adds/koreader/plugins/kaijuan.koplugin/` (show hidden files) |
   | **Android** | `/sdcard/koreader/plugins/kaijuan.koplugin/` |

3. Restart KOReader and open **Search → 中文書城** (also bindable to gestures or QuickMenu).

<a id="sources"></a>
## 📚 Supported Sources

| Source | Highlights | Browse Categories | Formats |
| --- | --- | --- | --- |
| **寶島書庫** ([`epub.tw`](https://www.epub.tw/)) | Taiwanese CC & public-domain Traditional Chinese ebooks | Live site categories | EPUB (some link externally) |
| **維基文庫** ([`Wikisource`](https://zh.wikisource.org/)) | Classics, poetry, and history exported on demand | 20 must-reads, novels, poetry, history, philosophy | EPUB 3, TXT |
| **古騰堡中文書庫** ([`Project Gutenberg`](https://www.gutenberg.org/)) | Public-domain Chinese catalog (no audiobooks) | Full paginated catalog | EPUB, MOBI, TXT |
| **公開數位圖書館** ([`Internet Archive`](https://archive.org/)) | Public Chinese books & scans (restricted loans excluded) | Popular, literature, history, philosophy, Taiwan | EPUB, MOBI, PDF, DjVu, TXT, CBZ, CBR |

- **Custom OPDS**: Add a URL under **我的書庫** (auto-probes `/opds`), with nested folder navigation and optional login credentials.
- **Three tabs**: **找書** (search, quick picks, recent downloads), **逛書架** (browse by category), and **我的書庫** (manage OPDS). Top-right opens **Guide** and **Settings**.

> [!TIP]
> Wikisource categories cache for 5 minutes and epub.tw searches cache for 10 minutes to speed up browsing and limit repeat requests.

<a id="faq"></a>
## ❓ FAQ

<details>
<summary>The plugin doesn't appear after installation?</summary>

Confirm `plugins/kaijuan.koplugin/main.lua` and `_meta.lua` sit directly inside one folder (no extra nesting), then restart KOReader.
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

## 🧩 Related Plugins & KOReader TW

| Project | Description |
| --- | --- |
| **[KOReader TW](https://github.com/aminztw/koreader-tw)** | Traditional Chinese vertical-reading fork (bundles all four plugins) |
| [tcfontman.koplugin](https://github.com/aminztw/tcfontman.koplugin) | Download 15 free TC, S2T, and Bopomofo fonts over Wi-Fi |
| [pocketdictionary.koplugin](https://github.com/aminztw/pocketdictionary.koplugin) | Offline MOE & multilingual dictionaries with native reader export |
| [bopomofo.koplugin](https://github.com/aminztw/bopomofo.koplugin) | Offline Traditional Chinese Bopomofo keyboard |

## 🙏 Credits & License

- Neutral KOReader client — **does not host, reproduce, or redistribute any ebooks**. Rights remain with each source platform and uploader.
- Thanks to **epub.tw**, **Wikimedia**, **Project Gutenberg**, **Internet Archive**, and the KOReader community; architecture inspired by [`KindleFetch.koplugin`](https://github.com/william-spongberg/KindleFetch.koplugin) (MIT).
- Architecture, tests, and packaging: [`DEVELOPMENT.md`](DEVELOPMENT.md) · Changelog: [`CHANGELOG.md`](CHANGELOG.md) · License: [`MIT License`](LICENSE).
- <sub>Naming note: `kaijuan` comes from 「開卷有益」 (opening a book is beneficial); the UI displays 「中文書城」.</sub>
