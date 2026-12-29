#!/usr/bin/env python3
"""Fetch and build lightweight index for Open Museum (openmuseum.tw).

Outputs data/openmuseum_index.json containing only metadata for exhibitions
that meet:
  - hosted under https://openmuseum.tw/muse/exhibition/<32-hex>
  - body text length >= 1,500 characters
  - >= 50% of exhibit objects under allowed open licenses (policy 1a)
  - not duplicated against data.gov.tw / api/datagov.lua / data.taipei

Uses only Python 3 standard library.
"""

from __future__ import annotations

import argparse
import html as html_lib
import json
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.request
from collections import Counter
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUT = ROOT / "data" / "openmuseum_index.json"
DATAGOV_INDEX = ROOT / "data" / "datagov_index.json"
DATAGOV_LUA = ROOT / "api" / "datagov.lua"
TAIPEI_PUB_DIR = ROOT / "data" / "taipei_pub"

BASE_URL = "https://openmuseum.tw"
LIST_URL = f"{BASE_URL}/exhibitions?page={{page}}"
EXHIBITION_URL = f"{BASE_URL}/muse/exhibition/{{eid}}"
def _read_plugin_version() -> str:
    ver_file = ROOT / "version.txt"
    if ver_file.exists():
        text = ver_file.read_text("utf-8").strip()
        if text:
            return text
    return "1.5.0"


USER_AGENT = f"kaijuan.koplugin/{_read_plugin_version()} (https://github.com/aminztw/kaijuan.koplugin)"

MIN_BODY_CHARS = 1500
MIN_OPEN_RATIO = 0.50

EXHIBITION_RE = re.compile(r"/muse/exhibition/([0-9a-f]{32})")
TAG_RE = re.compile(r"<[^>]+>")
SCRIPT_STYLE_RE = re.compile(r"<(script|style|noscript)[^>]*>.*?</\1>", re.S | re.I)

VARIANT_TRANS = str.maketrans(
    {
        "臺": "台",
        "峯": "峰",
        "舘": "館",
        "裏": "裡",
        "衞": "衛",
        "爲": "為",
        "綫": "線",
        "羣": "群",
        "衆": "眾",
        "啓": "啟",
        "牀": "床",
        "着": "著",
    }
)

TITLE_STRIP_WORDS = [
    "線上特展",
    "線上展",
    "主題展",
    "特展",
    "數位典藏",
    "導覽手冊",
    "圖錄",
    "專輯",
]

YEAR_TAG_RE = re.compile(
    r"[\(\[（【]?\s*(?:(?:19|20)\d{2}\s*年?|(?:1[0-2]\d|[89]\d)\s*年)\s*[\)\]）】]?"
)
PUNCT_SPACE_RE = re.compile(r"[\s\-–—―_:：;；,，.。!！?？'\"“”‘’「」『』《》〈〉（）()\[\]【】/／\\|｜·‧•●]+")

ACADEMIA_SINICA_KEYWORDS = (
    "中央研究院",
    "中研院",
    "史語所",
    "歷史語言研究所",
    "歷史文物陳列館",
    "臺史所",
    "台史所",
    "臺灣史研究所",
    "台灣史研究所",
    "近史所",
    "近代史研究所",
    "民族所",
    "民族學研究所",
    "數位文化中心",
    "ascdc",
)

NTM_KEYWORDS = (
    "國立臺灣博物館",
    "國立台灣博物館",
    "臺灣博物館",
    "台灣博物館",
    "臺博館",
    "台博館",
)

CATEGORY_RULES = [
    (
        "nature",
        (
            "自然",
            "生態",
            "生物",
            "海洋",
            "魚類",
            "鳥類",
            "昆蟲",
            "植物",
            "動物",
            "標本",
            "化石",
            "地質",
            "礦物",
            "天文",
            "氣象",
            "森林",
            "濕地",
            "珊瑚",
            "鯨",
            "海馬",
            "蕨類",
            "蝴蝶",
            "科學",
            "科博",
            "海科",
            "海生",
            "農試",
            "林試",
            "水試",
            "農業改良",
            "岩石",
            "蛇紋石",
            "茶區",
            "河川",
        ),
    ),
    (
        "photo_life",
        (
            "攝影",
            "影像",
            "照片",
            "老照片",
            "膠捲",
            "電影",
            "生活",
            "日常",
            "飲食",
            "茶文化",
            "咖啡",
            "市場",
            "街區",
            "社區",
            "村落",
            "鐵道",
            "旅行",
            "旅遊",
            "家庭",
            "童年",
            "遊戲",
            "運動",
            "音樂",
            "歌謠",
            "唱片",
            "廣播",
            "報紙",
        ),
    ),
    (
        "art_culture",
        (
            "藝術",
            "美術",
            "繪畫",
            "書法",
            "雕塑",
            "陶藝",
            "陶瓷",
            "工藝",
            "織品",
            "刺繡",
            "服飾",
            "建築",
            "設計",
            "文學",
            "詩歌",
            "小說",
            "戲劇",
            "戲曲",
            "布袋戲",
            "歌仔戲",
            "原住民",
            "客家",
            "南島",
            "祭典",
            "信仰",
            "民俗",
            "宗教",
            "神話",
            "音樂",
            "筆會",
            "鶯歌",
        ),
    ),
    (
        "history",
        (
            "歷史",
            "考古",
            "史料",
            "古蹟",
            "文物",
            "檔案",
            "書信",
            "日記",
            "地圖",
            "戰爭",
            "民主",
            "政治",
            "法制",
            "法院",
            "日治",
            "清代",
            "明清",
            "古代",
            "遺址",
            "拓片",
            "碑",
            "古籍",
            "文獻",
            "故宮",
            "史博",
            "臺史博",
            "台史博",
            "國史館",
            "國家圖書館",
            "中研院",
            "中央研究院",
        ),
    ),
]


def truncate(text: str, max_len: int) -> str:
    text = re.sub(r"\s+", " ", (text or "").strip())
    if len(text) <= max_len:
        return text
    return text[: max_len - 1].rstrip() + "…"


def strip_html(raw: str | None) -> str:
    if not raw or not isinstance(raw, str):
        return ""
    cleaned = SCRIPT_STYLE_RE.sub(" ", raw)
    cleaned = re.sub(r"<br\s*/?>", "\n", cleaned, flags=re.I)
    cleaned = re.sub(r"</(?:p|div|li|h[1-6]|tr)>", "\n", cleaned, flags=re.I)
    text = html_lib.unescape(TAG_RE.sub(" ", cleaned))
    return re.sub(r"[ \t\r\f\v]+", " ", text).strip()


def classify_license(raw: str | None) -> tuple[str | None, bool]:
    """Return (canonical_code, is_allowed).

    Canonical code is a short display code like 'PDM', 'CC0', 'OGDL-TW-1.0',
    'CC BY', 'CC BY-SA', 'CC BY-NC', 'CC BY-NC-SA'.
    Returns (None, False) when restricted, ND, unknown, or missing.
    """
    if not raw or not isinstance(raw, str):
        return None, False
    s = raw.strip()
    if not s:
        return None, False
    sl = s.lower()

    # Hard exclusions first
    reject_markers = (
        "著作權利所有",
        "僅能瀏覽",
        "僅限本站",
        "可用於本站",
        "禁止改作",
        "-nd",
        "by-nd",
        "not evaluated",
        "undetermined",
        "all rights reserved",
        "權利不明",
    )
    if any(m in sl for m in reject_markers):
        return None, False

    # Allowed open licenses
    if "公眾領域標章" in s or "public domain mark" in sl or re.search(r"\bpdm\b", sl):
        return "PDM", True
    if "公眾領域貢獻" in s or "cc0" in sl or "zero" in sl:
        return "CC0", True
    if "政府資料開放授權" in s or "ogdl" in sl:
        return "OGDL-TW-1.0", True

    if "創用cc" in sl or "cc by" in sl or "cc-by" in sl:
        has_nc = "非商業性" in s or "nc" in sl
        has_sa = "相同方式分享" in s or "sa" in sl
        if has_nc and has_sa:
            return "CC BY-NC-SA", True
        if has_nc:
            return "CC BY-NC", True
        if has_sa:
            return "CC BY-SA", True
        if "姓名標示" in s or "by" in sl:
            return "CC BY", True

    return None, False


def normalize_exhibition_title(text: str) -> str:
    s = unicodedata.normalize("NFKC", text or "").lower()
    s = s.translate(VARIANT_TRANS)
    s = YEAR_TAG_RE.sub("", s)
    for word in TITLE_STRIP_WORDS:
        s = s.replace(word.lower(), "")
    s = PUNCT_SPACE_RE.sub("", s)
    return s


def institution_family(name: str) -> str | None:
    s = unicodedata.normalize("NFKC", name or "").lower().translate(VARIANT_TRANS)
    if any(k.lower().translate(VARIANT_TRANS) in s for k in ACADEMIA_SINICA_KEYWORDS):
        return "academia_sinica"
    if any(k.lower().translate(VARIANT_TRANS) in s for k in NTM_KEYWORDS):
        return "ntm"
    return None


def char_jaccard(a: str, b: str) -> float:
    sa, sb = set(a), set(b)
    if not sa or not sb:
        return 0.0
    return len(sa & sb) / len(sa | sb)


def load_existing_catalog() -> list[dict[str, str]]:
    """Load existing entries from datagov_index.json, api/datagov.lua, taipei_pub."""
    catalog: list[dict[str, str]] = []

    if DATAGOV_INDEX.exists():
        data = json.loads(DATAGOV_INDEX.read_text("utf-8"))
        for item in data.get("items", []):
            title = item.get("t") or ""
            agency = item.get("a") or ""
            norm = normalize_exhibition_title(title)
            if norm:
                catalog.append(
                    {
                        "source": "datagov",
                        "id": str(item.get("id", "")),
                        "title": title,
                        "agency": agency,
                        "norm": norm,
                        "family": institution_family(agency) or "",
                    }
                )

    if DATAGOV_LUA.exists():
        lua_text = DATAGOV_LUA.read_text("utf-8")
        for m in re.finditer(r"\{([^{}]{10,400})\}", lua_text):
            block = m.group(1)
            tm = re.search(r'title\s*=\s*"([^"]+)"', block)
            am = re.search(r'agency\s*=\s*"([^"]+)"', block)
            idm = re.search(r"id\s*=\s*(\d+)", block)
            if tm and am:
                title, agency = tm.group(1), am.group(1)
                norm = normalize_exhibition_title(title)
                if norm:
                    catalog.append(
                        {
                            "source": "datagov_builtin",
                            "id": idm.group(1) if idm else "builtin",
                            "title": title,
                            "agency": agency,
                            "norm": norm,
                            "family": institution_family(agency) or "",
                        }
                    )

    if TAIPEI_PUB_DIR.exists():
        for fp in sorted(TAIPEI_PUB_DIR.glob("*.json")):
            if fp.name == "manifest.json":
                continue
            data = json.loads(fp.read_text("utf-8"))
            items = data.get("items", data) if isinstance(data, dict) else data
            for item in items:
                title = item.get("t") or ""
                agency = item.get("a") or ""
                norm = normalize_exhibition_title(title)
                if norm:
                    catalog.append(
                        {
                            "source": "taipei_pub",
                            "id": str(item.get("id", "")),
                            "title": title,
                            "agency": agency,
                            "norm": norm,
                            "family": institution_family(agency) or "",
                        }
                    )

    return catalog


def check_duplicate(
    title: str,
    agency: str,
    catalog: list[dict[str, str]],
) -> tuple[bool, dict[str, str] | None, str]:
    norm = normalize_exhibition_title(title)
    if not norm:
        return False, None, ""
    fam = institution_family(agency)

    for entry in catalog:
        enorm = entry["norm"]
        if norm == enorm:
            return True, entry, "exact"
        if fam and entry["family"] == fam:
            shorter = min(len(norm), len(enorm))
            if shorter >= 4 and (norm in enorm or enorm in norm):
                return True, entry, "same_inst_substring"
            jac = char_jaccard(norm, enorm)
            if jac >= 0.78:
                return True, entry, f"same_inst_jaccard({jac:.2f})"
    return False, None, ""


def classify_category(title: str, agency: str, summary: str) -> str:
    best_cat = "history"
    best_score = 0
    for cat, keywords in CATEGORY_RULES:
        score = (
            sum(3 for kw in keywords if kw in title)
            + sum(2 for kw in keywords if kw in agency)
            + sum(1 for kw in keywords if kw in summary)
        )
        if score > best_score:
            best_score = score
            best_cat = cat
    return best_cat


def fetch_url(url: str, timeout: int = 20, retries: int = 2) -> str:
    last_err: Exception | None = None
    for attempt in range(retries + 1):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.read().decode("utf-8", "replace")
        except (urllib.error.URLError, TimeoutError, OSError) as err:
            last_err = err
            if attempt < retries:
                time.sleep(1.0 + attempt)
    raise RuntimeError(f"Failed to fetch {url}: {last_err}")


def extract_exhibition_json(page_html: str) -> dict[str, Any] | None:
    idx = page_html.find("field-name-field-exhibition-josn")
    if idx < 0:
        return None
    sub = page_html[idx:]
    m = re.search(r'<div class="field-item[^>]*">\s*(\{.*?\})\s*</div>', sub, re.S)
    if not m:
        return None
    try:
        data = json.loads(html_lib.unescape(m.group(1)))
    except json.JSONDecodeError:
        return None
    return data if isinstance(data, dict) else None


def extract_drupal_field(page_html: str, field_class: str) -> str:
    idx = page_html.find(f"field-name-{field_class}")
    if idx < 0:
        return ""
    m = re.search(r'<div class="field-item[^>]*">(.*?)</div>', page_html[idx : idx + 1200], re.S)
    if not m:
        return ""
    return strip_html(m.group(1))


def extract_meta_content(page_html: str, prop: str) -> str:
    pat = rf'<meta[^>]+(?:property|name)=["\']{re.escape(prop)}["\'][^>]+content=["\']([^"\']*)["\']'
    m = re.search(pat, page_html, re.I)
    return html_lib.unescape(m.group(1)).strip() if m else ""


def parse_exhibition(eid: str, page_html: str) -> dict[str, Any] | None:
    data = extract_exhibition_json(page_html)
    if not data:
        return None

    front = data.get("front") if isinstance(data.get("front"), dict) else {}
    title = strip_html(front.get("title") or "") or extract_meta_content(page_html, "og:title")
    if not title:
        return None

    curators = extract_drupal_field(page_html, "field-curators")
    thanks = data.get("thanks") if isinstance(data.get("thanks"), dict) else {}
    thanks_list = thanks.get("thanksList") if isinstance(thanks.get("thanksList"), dict) else {}
    if not curators and thanks_list:
        curators = "、".join(str(k).strip() for k in list(thanks_list.keys())[:2] if str(k).strip())
    agency = curators or "開放博物館"

    # Compute body text length & license stats
    body_parts: list[str] = []
    if front.get("desc"):
        body_parts.append(strip_html(front.get("desc")))

    total_objs = 0
    open_objs = 0
    open_lic_counter: Counter[str] = Counter()

    def inspect_obj(obj: Any) -> None:
        nonlocal total_objs, open_objs
        if not isinstance(obj, dict):
            return
        total_objs += 1
        code, allowed = classify_license(obj.get("fileLicence"))
        if allowed and code:
            open_objs += 1
            open_lic_counter[code] += 1

    for block in data.values():
        if not isinstance(block, dict):
            continue
        btype = block.get("type")
        if btype in ("front", "thanks"):
            continue
        for tk in ("title", "desc"):
            txt = strip_html(block.get(tk))
            if txt:
                body_parts.append(txt)
        if btype == "embed_html" and block.get("embed_html"):
            txt = strip_html(block.get("embed_html"))
            if txt:
                body_parts.append(txt)
        if isinstance(block.get("primaryObj"), dict):
            obj = block["primaryObj"]
            inspect_obj(obj)
            odesc = strip_html(obj.get("desc"))
            if odesc:
                body_parts.append(odesc)
        for obj in block.get("multiObjs") or []:
            if isinstance(obj, dict):
                inspect_obj(obj)
                odesc = strip_html(obj.get("desc"))
                if odesc:
                    body_parts.append(odesc)

    # Also inspect front bgObj if no other objects exist
    if total_objs == 0 and isinstance(front.get("bgObj"), dict):
        inspect_obj(front["bgObj"])

    body_text = " ".join(p for p in body_parts if p)
    body_chars = len(body_text)
    if body_chars < MIN_BODY_CHARS:
        return {"skip_reason": "too_short", "title": title, "chars": body_chars}

    if total_objs == 0:
        return {"skip_reason": "no_license_info", "title": title}

    open_ratio = open_objs / total_objs
    if open_objs == 0 or open_ratio < MIN_OPEN_RATIO:
        return {
            "skip_reason": "license_restricted",
            "title": title,
            "open_ratio": round(open_ratio, 2),
        }

    dominant_lic = open_lic_counter.most_common(1)[0][0]
    summary = (
        extract_meta_content(page_html, "og:description")
        or strip_html(front.get("desc") or "")
        or body_text
    )

    # Try extracting ISO date from meta tags if present
    mod_date = extract_meta_content(page_html, "article:modified_time")
    u_date = mod_date[:10] if re.match(r"^\d{4}-\d{2}-\d{2}", mod_date) else ""

    return {
        "id": f"om_{eid}",
        "t": truncate(title, 60),
        "a": truncate(agency, 28),
        "c": classify_category(title, agency, summary),
        "l": dominant_lic,
        "u": u_date,
        "s": truncate(summary, 64),
        "_chars": body_chars,
        "_open_objs": open_objs,
        "_total_objs": total_objs,
    }


def collect_exhibition_ids(max_pages: int | None, delay: float) -> list[str]:
    first_html = fetch_url(LIST_URL.format(page=0))
    ids = list(dict.fromkeys(EXHIBITION_RE.findall(first_html)))

    last_page = 0
    m_last = re.search(r'<li class="pager-last[^"]*"><a[^>]+href="[^"]*[?&]page=(\d+)', first_html)
    if m_last:
        last_page = int(m_last.group(1))
    if max_pages is not None:
        last_page = min(last_page, max(0, max_pages - 1))

    print(f"Listing pages: 0..{last_page} (page 0 has {len(ids)} exhibitions)", file=sys.stderr)
    for pg in range(1, last_page + 1):
        time.sleep(delay)
        try:
            html = fetch_url(LIST_URL.format(page=pg))
        except RuntimeError as err:
            print(f"  WARN page {pg}: {err}", file=sys.stderr)
            continue
        found = EXHIBITION_RE.findall(html)
        for eid in found:
            if eid not in ids:
                ids.append(eid)
        if pg % 10 == 0 or pg == last_page:
            print(f"  scanned page {pg}/{last_page}, total unique ids: {len(ids)}", file=sys.stderr)
    return ids


def main() -> int:
    parser = argparse.ArgumentParser(description="Build Open Museum lightweight index.")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT, help="Output JSON path")
    parser.add_argument("--limit", type=int, default=0, help="Max exhibitions to inspect (0 = all)")
    parser.add_argument("--max-pages", type=int, default=None, help="Max listing pages to scan")
    parser.add_argument("--delay", type=float, default=0.25, help="Polite delay between requests (s)")
    parser.add_argument("--workers", type=int, default=1, help="Concurrent fetch workers (default: 1)")
    args = parser.parse_args()

    catalog = load_existing_catalog()
    print(f"Loaded {len(catalog)} existing catalog entries for cross-source dedup.", file=sys.stderr)

    eids = collect_exhibition_ids(args.max_pages, args.delay)
    if args.limit > 0:
        eids = eids[: args.limit]
    print(f"Inspecting {len(eids)} exhibitions...", file=sys.stderr)

    items: list[dict[str, str]] = []
    skipped: Counter[str] = Counter()
    dedup_report: list[dict[str, str]] = []
    seen_titles: set[str] = set()

    def fetch_and_parse(eid: str) -> tuple[str, dict[str, Any] | None, str | None]:
        if args.delay > 0:
            time.sleep(args.delay)
        try:
            page_html = fetch_url(EXHIBITION_URL.format(eid=eid))
        except RuntimeError as err:
            return eid, None, str(err)
        return eid, parse_exhibition(eid, page_html), None

    def handle_result(idx: int, eid: str, parsed: dict[str, Any] | None, err: str | None) -> None:
        if err:
            skipped["fetch_error"] += 1
            print(f"  WARN [{idx}/{len(eids)}] {eid}: {err}", file=sys.stderr)
            return
        if not parsed:
            skipped["parse_error"] += 1
            return
        if "skip_reason" in parsed:
            skipped[parsed["skip_reason"]] += 1
            return

        norm_t = normalize_exhibition_title(parsed["t"])
        if norm_t in seen_titles:
            skipped["self_duplicate"] += 1
            return

        is_dup, match, reason = check_duplicate(parsed["t"], parsed["a"], catalog)
        if is_dup and match:
            skipped["cross_source_dup"] += 1
            dedup_report.append(
                {
                    "om_title": parsed["t"],
                    "om_agency": parsed["a"],
                    "match_source": match["source"],
                    "match_id": match["id"],
                    "match_title": match["title"],
                    "reason": reason,
                }
            )
            return

        seen_titles.add(norm_t)
        items.append(
            {
                "id": parsed["id"],
                "t": parsed["t"],
                "a": parsed["a"],
                "c": parsed["c"],
                "l": parsed["l"],
                "u": parsed["u"],
                "s": parsed["s"],
            }
        )

    if args.workers > 1:
        done = 0
        with ThreadPoolExecutor(max_workers=args.workers) as pool:
            futs = [pool.submit(fetch_and_parse, eid) for eid in eids]
            for fut in as_completed(futs):
                done += 1
                eid, parsed, err = fut.result()
                handle_result(done, eid, parsed, err)
                if done % 50 == 0 or done == len(eids):
                    print(
                        f"  [{done}/{len(eids)}] kept={len(items)} skipped={dict(skipped)}",
                        file=sys.stderr,
                    )
    else:
        for idx, eid in enumerate(eids, 1):
            eid, parsed, err = fetch_and_parse(eid)
            handle_result(idx, eid, parsed, err)
            if idx % 25 == 0 or idx == len(eids):
                print(
                    f"  [{idx}/{len(eids)}] kept={len(items)} skipped={dict(skipped)}",
                    file=sys.stderr,
                )

    cat_counts = Counter(x["c"] for x in items)
    lic_counts = Counter(x["l"] for x in items)

    payload = {
        "schema_version": 1,
        "generated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "source": "openmuseum.tw",
        "policy": "open_ratio>=0.50",
        "total": len(items),
        "items": items,
    }

    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(payload, ensure_ascii=False, separators=(",", ":")) + "\n", "utf-8")

    print("\n=== Open Museum Index Summary ===")
    print(f"Total kept: {len(items)} -> {args.out}")
    print(f"Categories: {dict(cat_counts)}")
    print(f"Licenses:   {dict(lic_counts)}")
    print(f"Skipped:    {dict(skipped)}")
    if dedup_report:
        print(f"\n=== Cross-Source Dedup Report ({len(dedup_report)}) ===")
        for row in dedup_report:
            print(
                f"  - [{row['reason']}] {row['om_title']!r} ({row['om_agency']}) "
                f"== {row['match_source']}:{row['match_id']} {row['match_title']!r}"
            )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
