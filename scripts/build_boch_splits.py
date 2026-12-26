#!/usr/bin/env python3
"""從文化部文化資產局（data.boch.gov.tw）下載大型文化資產 JSON，精簡並依區域拆分。

僅使用 Python 3 標準庫，產出輕量 JSON 供 GitHub Raw 託管，避免閱讀器端解析逾時或記憶體爆量。
"""

import argparse
import datetime
import json
import os
import re
import sys
import urllib.request

USER_AGENT = "kaijuan.koplugin-boch-builder/0.1 (+https://github.com/aminztw/kaijuan.koplugin)"

ENDPOINTS = {
    "monuments": {
        "url": "https://data.boch.gov.tw/opendata/v2/assetsCase/1.1.json",
        "title": "臺灣古蹟導覽",
        "default_classify": "古蹟",
        "split_by_region": True,
    },
    "historic": {
        "url": "https://data.boch.gov.tw/opendata/v2/assetsCase/1.2.json",
        "title": "臺灣歷史建築導覽",
        "default_classify": "歷史建築",
        "split_by_region": True,
    },
    "crafts": {
        "url": "https://data.boch.gov.tw/opendata/v2/assetsCase/4.2.json",
        "title": "臺灣傳統工藝",
        "default_classify": "傳統工藝",
        "split_by_region": False,
    },
    "folklore": {
        "url": "https://data.boch.gov.tw/opendata/v2/assetsCase/5.1.json",
        "title": "臺灣民俗典藏",
        "default_classify": "民俗",
        "split_by_region": False,
    },
}

REGION_RULES = (
    ("north", ("基隆", "臺北", "台北", "新北", "桃園", "新竹")),
    ("central", ("苗栗", "臺中", "台中", "彰化", "南投", "雲林")),
    ("south", ("嘉義", "臺南", "台南", "高雄", "屏東")),
    ("east", ("宜蘭", "花蓮", "臺東", "台東")),
    ("islands", ("澎湖", "金門", "連江", "馬祖")),
)

BODY_FIELDS = (
    "pastHistory",
    "buildingFeatures",
    "briefDescribe",
    "historyDevelopment",
    "ceremonyFeature",
    "registerReason",
)


def clean_text(val: object) -> str:
    if val is None:
        return ""
    text = str(val).replace("\r\n", "\n").replace("\r", "\n")
    text = re.sub(r"<\s*br\s*/?\s*>", "\n", text, flags=re.IGNORECASE)
    text = re.sub(r"</\s*(?:p|div|li|h[1-6])\s*>", "\n", text, flags=re.IGNORECASE)
    text = re.sub(r"<[^>]+>", " ", text)
    lines = []
    for line in text.split("\n"):
        cleaned = re.sub(r"[ \t\u3000]+", " ", line).strip()
        if cleaned:
            lines.append(cleaned)
    return "\n".join(lines)


def extract_address_hint(rec: dict) -> str:
    addrs = rec.get("addresses")
    if isinstance(addrs, list):
        parts = []
        for entry in addrs:
            if isinstance(entry, dict):
                parts.append(str(entry.get("cityName") or ""))
                parts.append(str(entry.get("address") or ""))
            elif isinstance(entry, str):
                parts.append(entry)
        return " ".join(parts)
    if isinstance(addrs, dict):
        return f"{addrs.get('cityName') or ''} {addrs.get('address') or ''}"
    if isinstance(addrs, str):
        return addrs
    return ""


def detect_region(rec: dict) -> str:
    addr_hint = extract_address_hint(rec)
    gov_hint = str(rec.get("govInstitutionName") or "")
    for hint in (addr_hint, gov_hint):
        if not hint:
            continue
        for region_id, keywords in REGION_RULES:
            if any(k in hint for k in keywords):
                return region_id
    return "islands"


def simplify_record(rec: dict, default_classify: str) -> dict:
    if not isinstance(rec, dict):
        return None
    title = clean_text(rec.get("caseName")).replace("\n", " ").strip()
    if not title:
        return None

    paragraphs = []
    seen = set()
    for field in BODY_FIELDS:
        raw = clean_text(rec.get(field))
        if not raw or raw in ("無", "暫無", "詳見附件"):
            continue
        for para in raw.split("\n"):
            p = para.strip()
            if p and p not in ("無", "暫無") and p not in seen:
                seen.add(p)
                paragraphs.append(p)

    if not paragraphs:
        return None

    classify = clean_text(rec.get("assetsClassifyName")).replace("\n", " ") or default_classify
    agency = clean_text(rec.get("govInstitutionName")).replace("\n", " ")
    raw_url = str(rec.get("caseUrl") or "").strip()
    ref_url = raw_url if raw_url.startswith(("http://", "https://")) else ""

    item = {
        "t": title,
        "c": classify,
        "g": agency,
        "b": "\n\n".join(paragraphs),
    }
    if ref_url:
        item["u"] = ref_url
    return item


def fetch_json(url: str, timeout: int = 90) -> list:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        raw = resp.read()
    data = json.loads(raw.decode("utf-8-sig"))
    if not isinstance(data, list):
        raise ValueError(f"Expected list JSON from {url}")
    return data


def write_json(path: str, payload: object) -> int:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    serialized = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(serialized)
        fh.write("\n")
    return len(serialized.encode("utf-8"))


def main() -> int:
    parser = argparse.ArgumentParser(description="Build slim regional BOCH heritage JSON splits")
    parser.add_argument("--output-dir", default="data/boch", help="Directory for output JSON files")
    parser.add_argument("--timeout", type=int, default=90, help="HTTP timeout in seconds")
    args = parser.parse_args()

    out_dir = args.output_dir
    os.makedirs(out_dir, exist_ok=True)

    manifest_files = {}
    succeeded = 0

    for key, cfg in ENDPOINTS.items():
        expected_files = (
            [f"{key}_{rid}.json" for rid, _ in REGION_RULES]
            if cfg["split_by_region"]
            else [f"{key}.json"]
        )
        try:
            records = fetch_json(cfg["url"], timeout=args.timeout)
        except Exception as exc:
            existing = all(os.path.exists(os.path.join(out_dir, fn)) for fn in expected_files)
            print(f"WARN {key}: fetch failed ({exc}); keep_existing={existing}", file=sys.stderr)
            if existing:
                for fn in expected_files:
                    fp = os.path.join(out_dir, fn)
                    try:
                        with open(fp, "r", encoding="utf-8") as fh:
                            old_items = json.load(fh)
                        manifest_files[fn] = {
                            "count": len(old_items) if isinstance(old_items, list) else 0,
                            "bytes": os.path.getsize(fp),
                        }
                    except Exception:
                        pass
                succeeded += 1
            continue

        if cfg["split_by_region"]:
            buckets = {rid: [] for rid, _ in REGION_RULES}
            for rec in records:
                slim = simplify_record(rec, cfg["default_classify"])
                if not slim:
                    continue
                buckets[detect_region(rec)].append(slim)
            for rid, _ in REGION_RULES:
                rows = sorted(buckets[rid], key=lambda x: (x["g"], x["t"]))
                fn = f"{key}_{rid}.json"
                size = write_json(os.path.join(out_dir, fn), rows)
                manifest_files[fn] = {"count": len(rows), "bytes": size}
                print(f"Wrote {fn}: {len(rows)} records ({size:,} bytes)")
        else:
            rows = []
            for rec in records:
                slim = simplify_record(rec, cfg["default_classify"])
                if slim:
                    rows.append(slim)
            rows.sort(key=lambda x: (x["g"], x["t"]))
            fn = f"{key}.json"
            size = write_json(os.path.join(out_dir, fn), rows)
            manifest_files[fn] = {"count": len(rows), "bytes": size}
            print(f"Wrote {fn}: {len(rows)} records ({size:,} bytes)")

        succeeded += 1

    if succeeded == 0:
        print("ERROR: all BOCH endpoints failed", file=sys.stderr)
        return 1

    manifest = {
        "schema_version": 1,
        "generated_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "license": "OGDL-TW-1.0",
        "source": "https://data.boch.gov.tw/",
        "files": manifest_files,
        "total_records": sum(v["count"] for v in manifest_files.values()),
    }
    write_json(os.path.join(out_dir, "manifest.json"), manifest)
    print(f"Wrote manifest.json: {manifest['total_records']} total records across {len(manifest_files)} files")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
