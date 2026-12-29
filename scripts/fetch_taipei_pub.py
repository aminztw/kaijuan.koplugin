#!/usr/bin/env python3
"""Fetch Taipei Open Data (data.taipei) publication PDFs into data/taipei_pub_index.json.

Targets 《臺北文獻》 issues and historical / cultural monograph PDFs.
Standard-library only (no API key, no pip dependencies).
"""

from __future__ import annotations

import argparse
import concurrent.futures
import datetime
import hashlib
import json
import pathlib
import re
import ssl
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from typing import Dict, List, Optional, Tuple

SEARCH_URL = "https://data.taipei/api/v2/frontstage/tpeod/dataset.search"
DETAIL_URL = "https://data.taipei/api/frontstage/tpeod/dataset.view?id="
SITE_BASE = "https://data.taipei"
PDF_BASE = "https://data.taipei/api/dataset/"
STD_PDF_RE = re.compile(
    r"^https://data\.taipei/api/dataset/([A-Za-z0-9-]+)/resource/([A-Za-z0-9-]+)/download$"
)
USER_AGENT = "kaijuan.koplugin-taipei-indexer/1.0 (+https://github.com/aminztw/kaijuan.koplugin)"

CATEGORY_META = (
    ("taipei_wenxian", "臺北文獻", "《臺北文獻》直字與季刊歷期全文", "wenxian.json"),
    ("taipei_culture", "文史藝術", "文獻館、文化局、美術館、客委會與市圖專書", "culture.json"),
    ("taipei_science", "科普自然", "動物園雜誌、臺北星空、防災與健康手冊", "science.json"),
    ("taipei_city", "城市生活", "《臺北畫刊》、河堤城市故事與生活指南", "city.json"),
)
MULTI_ITEM_THRESHOLD = 5

EXCLUDE_KEYWORDS = (
    "出國報告",
    "施政報告",
    "工作報告",
    "業務報告",
    "成果報告",
    "考核報告",
    "檢討報告",
    "工作年報",
    "統計年報",
    "統計要覽",
    "統計專輯",
    "業務年報",
    "年報",
    "年刊",
    "會議紀錄",
    "預算",
    "決算",
    "統計表",
    "招標",
    "活動簡章",
    "公報",
    "法令月報",
    "法規彙編",
    "市集快訊",
    "文化快遞",
    "英文版",
    "日文版",
    "韓文版",
    "discover taipei",
    "taipei yearbook",
    "犯罪統計",
    "統計摘要",
    "地政統計",
    "教育統計",
    "區務統計",
    "statistical abstract",
    "annual report",
    "biennial",
    "international monograph",
    "post pandemic industrial",
    "a playground for animals",
    "の変遷",
    "confucius, the sage adaptable",
    "時限表",
    "研考工作手冊",
    "法令彙編",
    "行政法令",
    "員工自行研究報告",
    "委託專業服務",
    "宣導簡報",
    "會務管理手冊",
)

EXCLUDE_TITLE_RE = re.compile(r"^《\s*TAIPEI\s*》", re.IGNORECASE)

SCIENCE_AGENCY_KEYWORDS = (
    "動物園",
    "天文館",
    "衛生局",
    "消防局",
    "環保局",
    "翡翠水庫",
)

SCIENCE_TITLE_KEYWORDS = (
    "動物園",
    "星空",
    "天文",
    "生態",
    "科學",
    "防災",
    "火災",
    "地震",
    "颱風",
    "健康",
    "醫療",
    "自然",
)

CULTURE_AGENCY_KEYWORDS = (
    "文獻館",
    "文化局",
    "北美館",
    "美術館",
    "二二八",
    "客委會",
    "圖書館",
    "孔廟",
    "北市國",
    "中山堂",
    "原民會",
)

CULTURE_TITLE_KEYWORDS = (
    "人物志",
    "傳記",
    "傳：",
    "史料",
    "口述歷史",
    "地方志",
    "老街",
    "古蹟",
    "歷史建築",
    "文學",
    "藝術",
    "遺址",
    "專書",
    "客家",
    "原住民",
    "博物館",
    "戲曲",
    "音樂",
    "臺北市志",
    "臺北志",
    "區志",
)


def clean_text(val: object, limit: int = 0) -> str:
    if val is None:
        return ""
    text = re.sub(r"<[^>]+>", " ", str(val))
    text = re.sub(r"\s+", " ", text).strip()
    if limit > 0 and len(text) > limit:
        text = text[: limit - 1].rstrip() + "…"
    return text


def normalize_title_for_dedup(title: str) -> str:
    s = unicodedata.normalize("NFKC", str(title or ""))
    s = s.replace("台", "臺").lower()
    s = re.sub(r"[\s\W_]+", "", s)
    return s


def normalize_agency_name(org_name: str, sub_org_name: str, main_org_name: str = "") -> str:
    sub = clean_text(sub_org_name)
    org = clean_text(org_name)
    main = clean_text(main_org_name)
    picked = sub or org or main or "臺北市政府"
    if picked == "文獻館":
        return "臺北市立文獻館"
    if picked == "二二八紀念館":
        return "臺北二二八紀念館"
    if picked == "文化局":
        return "臺北市政府文化局"
    if not picked.startswith(("臺北", "台北")) and org and org != picked:
        return clean_text(f"臺北市政府{org}{picked}", 28)
    return clean_text(picked, 28)


def extract_license_code(payload: Dict) -> Optional[str]:
    """Return license code string if open/free, or None if restrictive/non-open."""
    charge = clean_text(payload.get("charge")).lower()
    # Note: `price` on data.taipei publications is often the physical print retail price;
    # rely on `charge` (e.g. "free" vs "charge"/"收費") to determine whether the PDF is free.
    is_explicit_free = (charge in ("free", "免費", "0")) or ("免費" in charge)
    if not is_explicit_free and any(tok in charge for tok in ("收費", "付費", "charge", "paid")):
        return None

    raw_lic = " ".join(
        clean_text(payload.get(k))
        for k in ("license_name", "license_id", "authorization_info")
        if payload.get(k)
    )
    if any(bad in raw_lic for bad in ("保留", "限閱", "館內", "禁止重製")):
        return None
    if not raw_lic:
        # data.taipei open_mode=1 public open-data datasets default to OGDL-TW-1.0
        if str(payload.get("open_mode") or "") == "1":
            return "OGDL-TW-1.0"
        return "OGDL-TW-1.0"
    if "政府資料開放授權條款" in raw_lic or "OGDL" in raw_lic.upper() or "tpeod" in raw_lic.lower():
        return "OGDL-TW-1.0"
    upper = raw_lic.upper()
    if "CC" in upper or "創用" in raw_lic or "創作共用" in raw_lic:
        m = re.search(r"(CC[\s-]+BY(?:-[A-Z]+)*(?:\s+[\d.]+)?|CC0(?:\s+[\d.]+)?)", upper)
        if m:
            code = re.sub(r"^CC-", "CC ", m.group(1)).strip()
            return re.sub(r"\s+", " ", code)
        if "非商業" in raw_lic:
            parts = ["BY", "NC"]
            if "相同方式分享" in raw_lic:
                parts.append("SA")
            elif "禁止改作" in raw_lic:
                parts.append("ND")
            return "CC " + "-".join(parts)
        return "CC"
    # Unrecognized explicit license text: treat as non-open only if clearly restrictive
    if "授權利用" in raw_lic or "開放" in raw_lic or "公眾" in raw_lic:
        return "OGDL-TW-1.0"
    return "OGDL-TW-1.0"


def classify_candidate(title: str, org_text: str) -> Optional[str]:
    if not title:
        return None
    if "臺北文獻" in title or "台北文獻" in title:
        return "taipei_wenxian"
    lower_title = title.lower()
    if EXCLUDE_TITLE_RE.search(title):
        return None
    if any(ex in lower_title for ex in EXCLUDE_KEYWORDS):
        return None
    if (
        any(ag in org_text for ag in ("文獻館", "二二八"))
        or any(kw in title for kw in ("臺北市志", "臺北志", "區志"))
    ):
        return "taipei_culture"
    if any(ag in org_text for ag in SCIENCE_AGENCY_KEYWORDS) or any(kw in title for kw in SCIENCE_TITLE_KEYWORDS):
        return "taipei_science"
    if any(ag in org_text for ag in CULTURE_AGENCY_KEYWORDS) or any(kw in title for kw in CULTURE_TITLE_KEYWORDS):
        return "taipei_culture"
    return "taipei_city"


def extract_disambiguator(entry: Dict) -> str:
    """Extract an issue number or true publication date for same-title periodicals."""
    pdfs = entry.get("_pdfs") or []
    probe_texts = []
    for p in pdfs[:5]:
        probe_texts.append(str(p.get("_file_name") or ""))
        probe_texts.append(str(p.get("label") or ""))
    # Only probe summary if it isn't the generic "自第130期起改名..." boilerplate
    raw_summary = str(entry.get("_raw_summary") or "")
    if raw_summary and "自第130期起" not in raw_summary:
        probe_texts.append(raw_summary)

    for text in probe_texts:
        if not text:
            continue
        m = re.search(r"(第\s*\d+\s*期)", text)
        if m:
            return re.sub(r"\s+", "", m.group(1))
        m = re.search(r"(\d{2,4}\s*期)", text)
        if m:
            return "第" + re.sub(r"\s+", "", m.group(1))
        m = re.search(r"\b(No\.?\s*\d+)\b", text, re.IGNORECASE)
        if m:
            return re.sub(r"\s+", "", m.group(1))
        m = re.search(r"(1\d{2}\s*年\s*\d{1,2}\s*月)", text)
        if m:
            return re.sub(r"\s+", "", m.group(1))
        m = re.search(r"((?:19|20)\d{2})[-_年]((?:0[1-9]|1[0-2]))(?:\D|$)", text)
        if m:
            return f"{m.group(1)}-{m.group(2)}"

    pub_date = str(entry.get("u") or "")
    if len(pub_date) >= 7:
        return pub_date[:7]
    if len(pub_date) >= 4:
        return pub_date[:4]
    return ""


def apply_title_disambiguator(title: str, qualifier: str, max_len: int = 60) -> str:
    if not qualifier:
        return title
    if qualifier in title:
        return title
    suffix = f"（{qualifier}）"
    if len(title) + len(suffix) <= max_len:
        return title + suffix
    keep = max(1, max_len - len(suffix) - 1)
    return title[:keep].rstrip() + "…" + suffix


def extract_issue_number(title: str) -> int:
    m = re.search(r"第\s*(\d+)\s*期", str(title or ""))
    if m:
        return int(m.group(1))
    m2 = re.search(r"(\d+)\s*期", str(title or ""))
    if m2:
        return int(m2.group(1))
    return 0


def normalize_date(raw: object) -> str:
    s = clean_text(raw)
    m = re.match(r"^(\d{4}-\d{2}-\d{2})", s)
    if m:
        return m.group(1)
    m = re.match(r"^(\d{4})[-/](\d{1,2})$", s)
    if m:
        return f"{m.group(1)}-{int(m.group(2)):02d}"
    m = re.match(r"^(\d{4})(\d{2})(\d{2})", s)
    if m:
        return f"{m.group(1)}-{m.group(2)}-{m.group(3)}"
    m = re.match(r"^(\d{4})(\d{2})$", s)
    if m:
        return f"{m.group(1)}-{m.group(2)}"
    return ""


def request_json(url: str, data: Optional[bytes] = None, timeout: int = 25, retries: int = 3) -> Dict:
    headers = {"User-Agent": USER_AGENT, "Accept": "application/json"}
    if data is not None:
        headers["Content-Type"] = "application/json"
    last_err: Optional[Exception] = None
    for attempt in range(1, retries + 1):
        try:
            req = urllib.request.Request(url, data=data, headers=headers, method="POST" if data else "GET")
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return json.loads(resp.read().decode("utf-8", "replace"))
        except Exception as exc:
            last_err = exc
            if attempt < retries:
                time.sleep(min(8.0, 1.2 * attempt))
    raise RuntimeError(f"request failed for {url}: {last_err}")


def fetch_all_publication_candidates(page_limit: int = 100, delay: float = 0.15) -> List[Dict]:
    items: List[Dict] = []
    page = 1
    total = None
    while True:
        payload = {
            "page_num": page,
            "page_limit": page_limit,
            "qs": "",
            "sort": "",
            "post_filter": {"type": ["publication"], "file_format": ["PDF"]},
        }
        res = request_json(SEARCH_URL, data=json.dumps(payload).encode("utf-8"))
        body = res.get("payload") or {}
        if total is None:
            total = int(body.get("search_count") or 0)
        batch = body.get("search_result") or []
        if not batch:
            break
        items.extend(batch)
        if len(items) >= total or len(batch) < page_limit:
            break
        page += 1
        if delay > 0:
            time.sleep(delay)
    return items


def resolve_pdf_url(raw_url: str, pid: str, rid: str) -> Optional[str]:
    u = clean_text(raw_url)
    if not u and pid and rid:
        u = f"/api/frontstage/tpeod/dataset/resource.download?rid={rid}"
    if u.startswith("/"):
        u = SITE_BASE + u
    if not u.startswith("https://"):
        return None
    return u


def clean_volume_label(res: Dict, title: str, idx: int) -> str:
    label = clean_text(res.get("name") or res.get("file_name") or "")
    label = re.sub(r"\.pdf$", "", label, flags=re.I).strip()
    if not label or label == title:
        return f"第 {idx} 冊"
    if label.startswith(title):
        trimmed = label[len(title):].lstrip(" _-－—:：")
        if trimmed:
            label = trimmed
    return clean_text(label, 28) or f"第 {idx} 冊"


def extract_pdf_entries(payload: Dict, title: str) -> List[Dict[str, str]]:
    pid = clean_text(payload.get("pid"))
    resources = payload.get("resources") or []
    out: List[Dict[str, str]] = []
    seen_urls = set()
    for res in resources:
        if not isinstance(res, dict):
            continue
        mime = str(res.get("mimetype") or "").lower()
        fmt = str(res.get("format") or "").upper()
        fname = str(res.get("file_name") or "").lower()
        if ("pdf" not in mime) and (fmt != "PDF") and (not fname.endswith(".pdf")):
            continue
        url = resolve_pdf_url(res.get("url") or "", pid, clean_text(res.get("rid")))
        if not url or url in seen_urls:
            continue
        seen_urls.add(url)
        label = clean_volume_label(res, title, len(out) + 1)
        out.append({"label": label, "url": url, "_file_name": clean_text(res.get("file_name") or "")})
    return out


def encode_probe_url(url: str) -> str:
    parts = urllib.parse.urlsplit(url)
    path = urllib.parse.quote(parts.path, safe="/:@!$&'()*+,;=-._~%")
    query = urllib.parse.quote(parts.query, safe="=&/:@!$'()*+,;=-._~%?")
    return urllib.parse.urlunsplit((parts.scheme, parts.netloc, path, query, ""))


def probe_pdf_url(url: str, timeout: int = 10) -> Tuple[bool, str]:
    safe_url = encode_probe_url(url)
    headers = {"User-Agent": USER_AGENT, "Range": "bytes=0-31"}
    for attempt in range(2):
        try:
            req = urllib.request.Request(safe_url, method="GET", headers=headers)
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                status = resp.getcode() or 200
                ct = (resp.headers.get("Content-Type") or "").lower()
                head = resp.read(32)
                if status >= 400:
                    return False, f"HTTP {status}"
                if "text/html" in ct or "application/xhtml" in ct:
                    return False, f"Content-Type: {ct}"
                if ("pdf" not in ct) and (not head.startswith(b"%PDF-")):
                    return False, f"Not PDF (ct={ct})"
                return True, f"HTTP {status}"
        except urllib.error.HTTPError as exc:
            return False, f"HTTP {exc.code}"
        except ssl.SSLError as exc:
            return False, f"SSL: {exc}"
        except Exception as exc:
            if attempt == 0 and "timed out" in str(exc).lower():
                continue
            return False, str(exc)
    return False, "timeout"


def load_datagov_titles(datagov_index_path: pathlib.Path) -> set:
    if not datagov_index_path.exists():
        return set()
    data = json.loads(datagov_index_path.read_text(encoding="utf-8"))
    return {normalize_title_for_dedup(it.get("t") or "") for it in (data.get("items") or []) if it.get("t")}


def compress_pdf_url(url: str) -> str:
    m = STD_PDF_RE.match(url or "")
    if m:
        return f"{m.group(1)}/{m.group(2)}"
    return url


def short_hash(obj: object) -> str:
    raw = json.dumps(obj, ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode("utf-8")
    return hashlib.sha256(raw).hexdigest()[:8]


def write_json_atomic(path: pathlib.Path, obj: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(obj, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    tmp.replace(path)


def read_existing_hash(path: pathlib.Path) -> Optional[str]:
    if not path.exists():
        return None
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        val = data.get("u")
        return str(val) if val else None
    except Exception:
        return None


def main() -> int:
    ap = argparse.ArgumentParser(description="Fetch data.taipei publication PDFs into data/taipei_pub/ splits")
    ap.add_argument("--output-dir", default="data/taipei_pub", help="Output split directory")
    ap.add_argument("--datagov-index", default="data/datagov_index.json", help="Path to datagov_index.json for dedup")
    ap.add_argument("--check-links", action="store_true", help="Verify PDF links return valid PDFs")
    ap.add_argument("--workers", type=int, default=8, help="Concurrent detail fetch workers")
    ap.add_argument("--link-workers", type=int, default=24, help="Concurrent PDF probe workers")
    ap.add_argument("--timeout", type=int, default=8, help="Per-link probe timeout in seconds")
    args = ap.parse_args()

    out_dir = pathlib.Path(args.output_dir)
    items_dir = out_dir / "items"
    out_dir.mkdir(parents=True, exist_ok=True)
    items_dir.mkdir(parents=True, exist_ok=True)

    datagov_titles = load_datagov_titles(pathlib.Path(args.datagov_index))
    print(f"Loaded {len(datagov_titles)} normalized titles from {args.datagov_index} for cross-platform dedup.", flush=True)

    print("Fetching data.taipei publication+PDF listing...", flush=True)
    raw_list = fetch_all_publication_candidates()
    print(f"Total listing entries fetched: {len(raw_list)}", flush=True)

    candidates = []
    excluded_count = 0
    seen_pids = set()

    for row in raw_list:
        title = clean_text(row.get("title"))
        pid = clean_text(row.get("pid"))
        if not pid or pid in seen_pids:
            continue
        org_text = " ".join(clean_text(row.get(k)) for k in ("org_name", "sub_org_name", "main_org_name"))
        cat = classify_candidate(title, org_text)
        if not cat:
            excluded_count += 1
            continue
        seen_pids.add(pid)
        candidates.append((row, cat))

    print(f"Matched candidates: {len(candidates)} (excluded {excluded_count} noise/non-Chinese entries)", flush=True)

    def fetch_detail(item: Tuple[Dict, str]) -> Optional[Dict]:
        row, cat = item
        pid = clean_text(row.get("pid"))
        if not pid:
            return None
        try:
            res = request_json(DETAIL_URL + urllib.parse.quote(pid, safe=""), timeout=25)
            payload = res.get("payload") or {}
        except Exception as exc:
            print(f"  DETAIL ERR [{pid[:8]}]: {exc}", file=sys.stderr)
            return None

        title = clean_text(payload.get("title") or row.get("title"), 60)
        lic = extract_license_code(payload)
        if not lic:
            return None
        pdfs = extract_pdf_entries(payload, title)
        if not pdfs:
            return None

        agency = normalize_agency_name(
            payload.get("org_name") or row.get("org_name") or "",
            payload.get("sub_org_name") or row.get("sub_org_name") or "",
            row.get("main_org_name") or "",
        )
        pub_date = (
            normalize_date(payload.get("publish_date"))
            or normalize_date(payload.get("publication_date"))
            or normalize_date(row.get("publish_date"))
            or normalize_date(payload.get("changed"))
            or normalize_date(row.get("changed"))
        )
        raw_summary = clean_text(payload.get("publish_summary") or payload.get("description") or row.get("description") or "")
        summary = clean_text(raw_summary, 64) if raw_summary and raw_summary != title else ""

        entry: Dict = {
            "id": "tp_" + pid[:8],
            "_pid": pid,
            "t": title,
            "a": agency,
            "c": cat,
            "u": pub_date,
            "s": summary,
            "_raw_summary": raw_summary,
            "_pdfs": pdfs,
        }
        if lic != "OGDL-TW-1.0":
            entry["l"] = lic
        return entry

    detailed_raw: List[Dict] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
        for res in pool.map(fetch_detail, candidates):
            if res:
                detailed_raw.append(res)
    print(f"Details fetched with valid open-license PDFs: {len(detailed_raw)}", flush=True)

    # Disambiguate same-title periodicals (e.g. 臺北畫刊, 臺北星空, 動物園雜誌, 捷運技術)
    title_freq: Dict[str, int] = {}
    for e in detailed_raw:
        norm = normalize_title_for_dedup(e["t"])
        title_freq[norm] = title_freq.get(norm, 0) + 1
    disambiguated_count = 0
    for e in detailed_raw:
        norm = normalize_title_for_dedup(e["t"])
        if title_freq.get(norm, 0) > 1:
            qual = extract_disambiguator(e)
            new_title = apply_title_disambiguator(e["t"], qual, 60)
            if new_title != e["t"]:
                e["t"] = new_title
                disambiguated_count += 1

    # Second pass: if any titles STILL collide (e.g. same month or missing issue #),
    # append publication_date (YYYY-MM) or distinct short summary/volume hint.
    after_freq: Dict[str, int] = {}
    for e in detailed_raw:
        norm = normalize_title_for_dedup(e["t"])
        after_freq[norm] = after_freq.get(norm, 0) + 1
    for e in detailed_raw:
        norm = normalize_title_for_dedup(e["t"])
        if after_freq.get(norm, 0) > 1:
            pub_ym = str(e.get("u") or "")[:7]
            if pub_ym and pub_ym not in e["t"]:
                e["t"] = apply_title_disambiguator(e["t"], pub_ym, 60)
                disambiguated_count += 1
    print(f"Disambiguated {disambiguated_count} same-title periodical entries.", flush=True)

    # Deduplicate against datagov_index.json and locally by (normalized title, first PDF URL)
    dedup_skipped = 0
    local_dup_skipped = 0
    seen_local_keys = set()
    detailed: List[Dict] = []
    for e in detailed_raw:
        norm = normalize_title_for_dedup(e["t"])
        if norm and norm in datagov_titles:
            dedup_skipped += 1
            continue
        local_key = (norm, e["_pdfs"][0]["url"])
        if local_key in seen_local_keys:
            local_dup_skipped += 1
            continue
        seen_local_keys.add(local_key)
        detailed.append(e)
    print(
        f"After dedup: {len(detailed)} items (datagov_skipped={dedup_skipped}, local_dup_skipped={local_dup_skipped})",
        flush=True,
    )

    # Resolve any rare tp_<8hex> ID collision deterministically
    id_counts: Dict[str, int] = {}
    for e in detailed:
        id_counts[e["id"]] = id_counts.get(e["id"], 0) + 1
    for e in detailed:
        if id_counts[e["id"]] > 1:
            e["id"] = "tp_" + e["_pid"].replace("-", "")[:12]

    dead_dropped = 0
    final_items: List[Dict] = []
    if args.check_links:
        all_urls = sorted({p["url"] for e in detailed for p in e["_pdfs"]})
        print(f"Probing {len(all_urls)} unique PDF URLs (workers={args.link_workers}, timeout={args.timeout}s)...", flush=True)
        url_ok: Dict[str, Tuple[bool, str]] = {}
        done_count = 0
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.link_workers)) as pool:
            futs = {pool.submit(probe_pdf_url, u, args.timeout): u for u in all_urls}
            for fut in concurrent.futures.as_completed(futs):
                u = futs[fut]
                url_ok[u] = fut.result()
                done_count += 1
                if done_count % 500 == 0 or done_count == len(all_urls):
                    ok_so_far = sum(1 for v in url_ok.values() if v[0])
                    print(f"  probed {done_count}/{len(all_urls)} (alive={ok_so_far})", flush=True)

        for e in detailed:
            alive_pdfs = [p for p in e["_pdfs"] if url_ok.get(p["url"], (False, ""))[0]]
            if not alive_pdfs:
                dead_dropped += 1
                continue
            e["_pdfs"] = alive_pdfs
            final_items.append(e)
        print(f"Link check complete: kept {len(final_items)} / {len(detailed)} items (dropped {dead_dropped} dead)", flush=True)
    else:
        final_items = detailed

    # Format split items (compress URL prefix; extract 5+ PDF sets to items/<id>.json)
    buckets: Dict[str, List[Dict]] = {cid: [] for cid, __, __, __ in CATEGORY_META}
    active_item_files = set()
    item_files_written = 0

    for e in final_items:
        cat_id = e["c"] if e["c"] in buckets else "taipei_city"
        pdfs = [{"l": p["label"], "p": compress_pdf_url(p["url"])} for p in e["_pdfs"]]
        item: Dict = {
            "id": e["id"],
            "t": e["t"],
            "a": e["a"],
            "u": e["u"],
            "s": e["s"],
        }
        if "l" in e:
            item["l"] = e["l"]

        if len(pdfs) >= MULTI_ITEM_THRESHOLD:
            rel_item = f"items/{e['id']}.json"
            item_path = out_dir / rel_item
            vu = short_hash(pdfs)
            active_item_files.add(item_path.name)
            if read_existing_hash(item_path) != vu:
                write_json_atomic(item_path, {
                    "u": vu,
                    "pdf_base": PDF_BASE,
                    "pdfs": pdfs,
                })
                item_files_written += 1
            item["n"] = len(pdfs)
            item["f"] = rel_item
            item["vu"] = vu
        elif len(pdfs) == 1:
            item["p"] = pdfs[0]["p"]
        else:
            item["pdfs"] = pdfs

        buckets[cat_id].append(item)

    # Prune stale item detail files
    pruned_items = 0
    for old_file in items_dir.glob("*.json"):
        if old_file.name not in active_item_files:
            old_file.unlink()
            pruned_items += 1

    # Sort & write each category split file only if hash changed
    categories_manifest: List[Dict] = []
    cat_files_written = 0
    total_count = 0
    for cid, cname, cdesc, fname in CATEGORY_META:
        cat_items = buckets[cid]
        if cid == "taipei_wenxian":
            cat_items.sort(key=lambda it: (extract_issue_number(it["t"]), it["u"]), reverse=True)
        else:
            cat_items.sort(key=lambda it: (it["u"], it["t"]), reverse=True)
        cu = short_hash(cat_items)
        cat_path = out_dir / fname
        if read_existing_hash(cat_path) != cu:
            write_json_atomic(cat_path, {
                "schema_version": 1,
                "id": cid,
                "u": cu,
                "license": "OGDL-TW-1.0",
                "pdf_base": PDF_BASE,
                "items": cat_items,
            })
            cat_files_written += 1
        categories_manifest.append({
            "id": cid,
            "name": cname,
            "desc": cdesc,
            "f": fname,
            "n": len(cat_items),
            "u": cu,
        })
        total_count += len(cat_items)

    # Preserve previous generated_at if all category hashes & total match
    manifest_path = out_dir / "manifest.json"
    generated_at = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    if manifest_path.exists():
        try:
            old_m = json.loads(manifest_path.read_text(encoding="utf-8"))
            if old_m.get("total") == total_count and old_m.get("categories") == categories_manifest:
                if old_m.get("generated_at"):
                    generated_at = old_m["generated_at"]
        except Exception:
            pass

    manifest_obj = {
        "schema_version": 1,
        "generated_at": generated_at,
        "source": "data.taipei",
        "license": "OGDL-TW-1.0",
        "pdf_base": PDF_BASE,
        "total": total_count,
        "categories": categories_manifest,
    }
    write_json_atomic(manifest_path, manifest_obj)

    summary_parts = [f"{c['name']}={c['n']}" for c in categories_manifest]
    print(
        f"Wrote {out_dir}/ (manifest={manifest_path.stat().st_size}B): "
        f"total={total_count} ({', '.join(summary_parts)}, "
        f"item_splits={len(active_item_files)}, written_cats={cat_files_written}, "
        f"written_items={item_files_written}, pruned_items={pruned_items}, "
        f"dedup_skipped={dedup_skipped}, dead_dropped={dead_dropped})",
        flush=True,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
