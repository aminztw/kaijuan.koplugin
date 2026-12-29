#!/usr/bin/env python3
"""Fetch MOEX (考選部) past exam questions/answers into slim split JSON files.

Standard-library only (no pip dependencies required).

Outputs:
  - <output-dir>/index.json          (all exams in the rolling ROC-year window, < 50 KB)
  - <output-dir>/{y}_{c}.json        (per-exam detail split, fetched on demand)
"""

from __future__ import annotations

import argparse
import hashlib
import html
import http.cookiejar
import json
import pathlib
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from html.parser import HTMLParser
from typing import Dict, List, Optional, Tuple

SEARCH_URL = "https://wwwq.moex.gov.tw/exam/wFrmExamQandASearch.aspx"
PDF_BASE = "https://wwwq.moex.gov.tw/exam/wHandExamQandA_File.ashx?"
YEAR_START_FIELD = "ctl00$holderContent$wUctlExamYearStart$ddlExamYear"
YEAR_END_FIELD = "ctl00$holderContent$wUctlExamYearEnd$ddlExamYear"
EXAM_CODE_FIELD = "ctl00$holderContent$ddlExamCode"
BTN_YEAR_FIELD = "ctl00$holderContent$btnYear"
BTN_SEARCH_FIELD = "ctl00$holderContent$btnSearch"
USER_AGENT = "kaijuan.koplugin-moex-indexer/1.0 (+https://github.com/aminztw/kaijuan.koplugin)"

TYPE_KEY_MAP = {
    "Q": "q",  # 試題
    "S": "a",  # 標準答案
    "M": "m",  # 更正答案
}

COMMON_KEYWORDS = (
    "國文",
    "法學知識與英文",
    "英文",
    "中華民國憲法",
    "法學緒論",
    "基礎能力測驗",
)


def classify_exam_group(exam_name: str) -> int:
    """Classify exam name into 1=高普初考與地特, 2=公務人員特考(預設), 3=專技人員."""
    name = exam_name or ""
    if "專門職業及技術人員" in name or "專技" in name:
        return 3
    group1_keywords = (
        "高等考試三級",
        "高等考試一級",
        "高等考試二級",
        "普通考試",
        "初等考試",
        "地方政府公務人員",
        "離島地區公務人員",
        "高普",
    )
    if any(k in name for k in group1_keywords):
        return 1
    return 2


def compute_detail_hash(common: List[Dict], groups: List[Dict]) -> str:
    payload = json.dumps(
        {"common": common, "groups": groups},
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
    )
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()[:8]


class HiddenInputParser(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.hidden: Dict[str, str] = {}

    def handle_starttag(self, tag: str, attrs: List[Tuple[str, Optional[str]]]) -> None:
        if tag.lower() != "input":
            return
        d = {k.lower(): (v or "") for k, v in attrs}
        if d.get("type", "").lower() == "hidden" and d.get("name"):
            self.hidden[d["name"]] = d.get("value", "")


class SelectParser(HTMLParser):
    def __init__(self, target_name: str) -> None:
        super().__init__()
        self.target_name = target_name
        self.in_select = False
        self.in_option = False
        self.cur_value = ""
        self.cur_text_parts: List[str] = []
        self.options: List[Tuple[str, str]] = []

    def handle_starttag(self, tag: str, attrs: List[Tuple[str, Optional[str]]]) -> None:
        tl = tag.lower()
        d = {k.lower(): (v or "") for k, v in attrs}
        if tl == "select" and d.get("name") == self.target_name:
            self.in_select = True
        elif self.in_select and tl == "option":
            self.in_option = True
            self.cur_value = d.get("value", "")
            self.cur_text_parts = []

    def handle_data(self, data: str) -> None:
        if self.in_option:
            self.cur_text_parts.append(data)

    def handle_endtag(self, tag: str) -> None:
        tl = tag.lower()
        if tl == "option" and self.in_option:
            text = re.sub(r"\s+", " ", "".join(self.cur_text_parts)).strip()
            self.options.append((self.cur_value.strip(), text))
            self.in_option = False
        elif tl == "select" and self.in_select:
            self.in_select = False


def extract_hidden_fields(page_html: str) -> Dict[str, str]:
    parser = HiddenInputParser()
    parser.feed(page_html)
    return parser.hidden


def extract_select_options(page_html: str, select_name: str) -> List[Tuple[str, str]]:
    parser = SelectParser(select_name)
    parser.feed(page_html)
    return parser.options


def minimize_pdf_query(href: str, exam_code: str) -> Tuple[Optional[str], Optional[str]]:
    """Return (mapped_key 'q'|'a'|'m', minimal_query_string) or (None, None)."""
    raw = html.unescape(href or "").strip()
    m = re.search(r"wHandExamQandA_File\.ashx\?(.+)$", raw, re.I)
    if not m:
        return None, None
    qs = m.group(1)
    pairs = urllib.parse.parse_qsl(qs, keep_blank_values=False)
    t_val = None
    kept: List[Tuple[str, str]] = []
    for k, v in pairs:
        if k == "t":
            t_val = v.upper()
            kept.append((k, v))
        elif k == "code" and v == str(exam_code):
            continue
        else:
            kept.append((k, v))
    key = TYPE_KEY_MAP.get(t_val or "")
    if not key:
        return None, None
    # Deterministic compact query order: t, c, s, q, then any extras
    priority = {"t": 0, "c": 1, "s": 2, "q": 3}
    kept.sort(key=lambda kv: (priority.get(kv[0], 99), kv[0]))
    return key, urllib.parse.urlencode(kept)


def extract_full_exam_name(page_html: str, fallback: str) -> str:
    m = re.search(
        r'<td[^>]*class="level1"[^>]*>.*?<td[^>]*class="link_1Ua"[^>]*></td>\s*<td[^>]*>(.*?)</td>',
        page_html,
        re.S | re.I,
    )
    if not m:
        return fallback
    cleaned = re.sub(r"<[^>]+>", "", m.group(1))
    cleaned = html.unescape(re.sub(r"\s+", " ", cleaned)).strip()
    return cleaned if cleaned else fallback


def parse_exam_detail(page_html: str, exam_code: str) -> Tuple[List[Dict], List[Dict]]:
    """Parse MOEX search result HTML into (common_subjects, groups)."""
    # Split sequentially by level2 group labels and level3 subject labels inside the results table.
    token_re = re.compile(
        r'<label[^>]+for="ctl00_holderContent_chk_'
        + re.escape(str(exam_code))
        + r'_([^"_]+)"[^>]*>(.*?)</label>'
        r'|<label[^>]+for="ctl00_holderContent_chk_'
        + re.escape(str(exam_code))
        + r'_([^"_]+)_([^"]+)"[^>]*class="[^"]*exam-title[^"]*"[^>]*>(.*?)</label>'
        r'|<label[^>]+class="[^"]*exam-title[^"]*"[^>]*for="ctl00_holderContent_chk_'
        + re.escape(str(exam_code))
        + r'_([^"_]+)_([^"]+)"[^>]*>(.*?)</label>',
        re.S | re.I,
    )

    matches = list(token_re.finditer(page_html))
    raw_groups: List[Dict] = []
    cur_group: Optional[Dict] = None

    for idx, match in enumerate(matches):
        seg_start = match.end()
        seg_end = matches[idx + 1].start() if idx + 1 < len(matches) else min(len(page_html), match.end() + 4000)

        if match.group(1) is not None:
            # Level 2 group header
            gname = re.sub(r"<[^>]+>", "", match.group(2) or "")
            gname = html.unescape(re.sub(r"\s+", " ", gname)).strip()
            if gname:
                cur_group = {"g": gname, "s": []}
                raw_groups.append(cur_group)
            continue

        # Level 3 subject row
        raw_subj = match.group(5) if match.group(5) is not None else (match.group(8) or "")
        subj_name = re.sub(r"<[^>]+>", "", raw_subj)
        subj_name = html.unescape(re.sub(r"\s+", " ", subj_name)).strip()
        if not subj_name:
            continue

        if cur_group is None:
            cur_group = {"g": "綜合科目", "s": []}
            raw_groups.append(cur_group)

        # Look inside the same </tr> chunk for PDF links
        chunk = page_html[seg_start:seg_end]
        row_end = chunk.find("</tr>")
        if row_end != -1:
            chunk = chunk[:row_end]

        entry: Dict[str, str] = {"n": subj_name}
        for lm in re.finditer(r'href="([^"]*wHandExamQandA_File\.ashx\?[^"]+)"', chunk, re.I):
            key, min_qs = minimize_pdf_query(lm.group(1), exam_code)
            if key and min_qs and key not in entry:
                entry[key] = min_qs

        if "q" in entry:
            cur_group["s"].append(entry)

    # Drop empty groups
    raw_groups = [g for g in raw_groups if g["s"]]

    # Extract common subjects appearing across >= 2 distinct groups
    common: List[Dict] = []
    if len(raw_groups) >= 2:
        subject_group_counts: Dict[str, int] = {}
        first_seen: Dict[str, Dict] = {}
        for grp in raw_groups:
            seen_in_group = set()
            for subj in grp["s"]:
                sname = subj["n"]
                if sname not in seen_in_group:
                    seen_in_group.add(sname)
                    subject_group_counts[sname] = subject_group_counts.get(sname, 0) + 1
                    first_seen.setdefault(sname, subj)

        common_names = set()
        threshold = max(2, (len(raw_groups) + 1) // 2)
        for sname, cnt in subject_group_counts.items():
            is_common_kw = cnt >= 2 and any(k in sname for k in COMMON_KEYWORDS)
            if is_common_kw or cnt >= threshold:
                common_names.add(sname)

        # Keep common subjects ordered with well-known common subjects first, preserving discovery order
        ordered_common: List[Dict] = []
        added = set()
        for grp in raw_groups:
            for subj in grp["s"]:
                sname = subj["n"]
                if sname in common_names and sname not in added:
                    added.add(sname)
                    ordered_common.append(first_seen[sname])
        ordered_common.sort(
            key=lambda it: (0 if any(k in it["n"] for k in COMMON_KEYWORDS) else 1)
        )
        common = ordered_common

        if common_names:
            filtered_groups: List[Dict] = []
            for grp in raw_groups:
                remaining = [s for s in grp["s"] if s["n"] not in common_names]
                if remaining:
                    filtered_groups.append({"g": grp["g"], "s": remaining})
            raw_groups = filtered_groups

    return common, raw_groups


class MoexClient:
    def __init__(self, delay: float = 0.6, timeout: int = 30, retries: int = 3) -> None:
        self.delay = delay
        self.timeout = timeout
        self.retries = retries
        self.cj = http.cookiejar.CookieJar()
        self.opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(self.cj))
        self.opener.addheaders = [
            ("User-Agent", USER_AGENT),
            ("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"),
            ("Accept-Language", "zh-TW,zh;q=0.9,en;q=0.5"),
        ]
        self._last_req = 0.0

    def _sleep_polite(self) -> None:
        if self.delay <= 0:
            return
        elapsed = time.monotonic() - self._last_req
        if elapsed < self.delay:
            time.sleep(self.delay - elapsed)
        self._last_req = time.monotonic()

    def _request(self, url: str, data: Optional[bytes] = None) -> str:
        last_err: Optional[Exception] = None
        for attempt in range(1, self.retries + 1):
            self._sleep_polite()
            try:
                req = urllib.request.Request(url, data=data)
                with self.opener.open(req, timeout=self.timeout) as resp:
                    return resp.read().decode("utf-8", "replace")
            except (urllib.error.URLError, TimeoutError, OSError) as exc:
                last_err = exc
                if attempt < self.retries:
                    time.sleep(min(10.0, 1.5 * attempt))
        raise RuntimeError(f"MOEX request failed after {self.retries} retries: {last_err}")

    def load_search_page(self) -> str:
        return self._request(SEARCH_URL)

    def select_year(self, page_html: str, western_year: str) -> str:
        fields = extract_hidden_fields(page_html)
        fields[YEAR_START_FIELD] = western_year
        fields[YEAR_END_FIELD] = western_year
        fields[BTN_YEAR_FIELD] = "依考試年度設定考試簡稱"
        encoded = urllib.parse.urlencode(fields).encode("utf-8")
        return self._request(SEARCH_URL, data=encoded)

    def query_exam(self, year_page_html: str, western_year: str, exam_code: str) -> str:
        fields = extract_hidden_fields(year_page_html)
        fields[YEAR_START_FIELD] = western_year
        fields[YEAR_END_FIELD] = western_year
        fields[EXAM_CODE_FIELD] = exam_code
        fields[BTN_SEARCH_FIELD] = "查詢"
        encoded = urllib.parse.urlencode(fields).encode("utf-8")
        return self._request(SEARCH_URL, data=encoded)


def write_json_atomic(path: pathlib.Path, obj: Dict, compact: bool = True) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.with_suffix(path.suffix + ".tmp")
    if compact:
        text = json.dumps(obj, ensure_ascii=False, separators=(",", ":"))
    else:
        text = json.dumps(obj, ensure_ascii=False, indent=2)
    tmp_path.write_text(text + "\n", encoding="utf-8")
    tmp_path.replace(path)


def load_existing_index(index_path: pathlib.Path) -> Tuple[List[Dict], Dict[str, Dict]]:
    if not index_path.exists():
        return [], {}
    try:
        data = json.loads(index_path.read_text(encoding="utf-8"))
        exams = data.get("exams") or []
        by_key = {f"{e.get('y')}_{e.get('c')}": e for e in exams if e.get("y") and e.get("c")}
        return exams, by_key
    except Exception:
        return [], {}


def main() -> int:
    ap = argparse.ArgumentParser(description="Fetch MOEX exam indexes into data/moex/")
    ap.add_argument("--output-dir", default="data/moex", help="Output directory (default: data/moex)")
    ap.add_argument("--years", default="", help="Comma-separated ROC years (e.g. 114,115)")
    ap.add_argument("--max-exams", type=int, default=0, help="Optional cap on exams fetched per year (0=all)")
    ap.add_argument("--window-years", type=int, default=10, help="Rolling ROC-year window kept in index.json")
    ap.add_argument("--delay", type=float, default=0.6, help="Polite delay in seconds between requests")
    ap.add_argument("--timeout", type=int, default=30, help="HTTP timeout in seconds")
    args = ap.parse_args()

    out_dir = pathlib.Path(args.output_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    index_path = out_dir / "index.json"

    existing_exams, existing_by_key = load_existing_index(index_path)

    client = MoexClient(delay=args.delay, timeout=args.timeout)
    print("Loading MOEX search page...", flush=True)
    base_html = client.load_search_page()
    year_opts = extract_select_options(base_html, YEAR_START_FIELD)

    roc_to_western: Dict[int, str] = {}
    for wval, rtext in year_opts:
        if rtext.isdigit() and wval.isdigit():
            roc_to_western[int(rtext)] = wval

    if not roc_to_western:
        print("ERROR: Could not parse ROC year options from MOEX page.", file=sys.stderr)
        return 1

    all_roc_years = sorted(roc_to_western.keys(), reverse=True)
    window_years = set(all_roc_years[: max(1, args.window_years)])

    if args.years.strip():
        target_years = []
        for token in args.years.split(","):
            tok = token.strip()
            if tok.isdigit():
                y = int(tok)
                if y in roc_to_western:
                    target_years.append(y)
                else:
                    print(f"WARN: ROC year {y} not found on MOEX page, skipping.", file=sys.stderr)
        target_years = sorted(set(target_years), reverse=True)
    else:
        # Default incremental mode: always refresh latest 2 ROC years; keep older existing years.
        latest_two = all_roc_years[:2]
        target_years = list(latest_two)
        print(f"Incremental mode: refreshing latest years {target_years}", flush=True)

    merged_by_key: Dict[str, Dict] = {
        k: v for k, v in existing_by_key.items() if int(v.get("y", 0)) in window_years
    }

    details_written = 0
    details_unchanged = 0
    exams_fetched = 0

    for roc_year in target_years:
        western_year = roc_to_western[roc_year]
        print(f"Fetching exam list for ROC {roc_year} ({western_year})...", flush=True)
        year_html = client.select_year(base_html, western_year)
        exam_opts = [(c, n) for c, n in extract_select_options(year_html, EXAM_CODE_FIELD) if c]
        if args.max_exams and args.max_exams > 0:
            exam_opts = exam_opts[: args.max_exams]
        print(f"  Found {len(exam_opts)} exam(s) to process.", flush=True)

        for idx, (code, name) in enumerate(exam_opts, start=1):
            key = f"{roc_year}_{code}"
            filename = f"{key}.json"
            detail_path = out_dir / filename
            try:
                res_html = client.query_exam(year_html, western_year, code)
                full_name = extract_full_exam_name(res_html, name)
                common, groups = parse_exam_detail(res_html, code)
            except Exception as exc:
                print(f"  [{idx}/{len(exam_opts)}] ERROR {key} ({name[:24]}): {exc}", file=sys.stderr)
                continue

            exams_fetched += 1
            if not common and not groups:
                print(f"  [{idx}/{len(exam_opts)}] SKIP {key} (no downloadable PDFs yet)", flush=True)
                continue

            name = full_name

            digest = compute_detail_hash(common, groups)
            prev_detail_hash = None
            if detail_path.exists():
                try:
                    prev_obj = json.loads(detail_path.read_text(encoding="utf-8"))
                    prev_detail_hash = prev_obj.get("u")
                except Exception:
                    prev_detail_hash = None

            if prev_detail_hash == digest:
                details_unchanged += 1
                print(f"  [{idx}/{len(exam_opts)}] UNCHANGED {key} (u={digest})", flush=True)
            else:
                detail_obj = {
                    "u": digest,
                    "y": roc_year,
                    "c": str(code),
                    "n": name,
                    "common": common,
                    "groups": groups,
                }
                write_json_atomic(detail_path, detail_obj, compact=True)
                details_written += 1
                print(
                    f"  [{idx}/{len(exam_opts)}] WROTE {filename} "
                    f"(u={digest}, common={len(common)}, groups={len(groups)})",
                    flush=True,
                )

            merged_by_key[key] = {
                "y": roc_year,
                "c": str(code),
                "g": classify_exam_group(name),
                "n": name,
                "f": filename,
                "u": digest,
            }

    # Sort exams deterministically: newest ROC year first, then exam code descending
    sorted_exams = sorted(
        merged_by_key.values(),
        key=lambda e: (-int(e.get("y", 0)), str(e.get("c", ""))),
    )

    prev_exams_comparable = json.dumps(existing_exams, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    new_exams_comparable = json.dumps(sorted_exams, ensure_ascii=False, sort_keys=True, separators=(",", ":"))

    if prev_exams_comparable != new_exams_comparable or not index_path.exists():
        index_obj = {
            "schema_version": 1,
            "generated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "pdf_base": PDF_BASE,
            "exams": sorted_exams,
        }
        write_json_atomic(index_path, index_obj, compact=True)
        print(f"Updated {index_path} ({len(sorted_exams)} exams, {index_path.stat().st_size} bytes)", flush=True)
    else:
        print("index.json unchanged; skipping rewrite.", flush=True)

    print(
        f"Done. fetched={exams_fetched}, details_written={details_written}, details_unchanged={details_unchanged}",
        flush=True,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
