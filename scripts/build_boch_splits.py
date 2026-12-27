#!/usr/bin/env python3
"""從文化部文化資產局（data.boch.gov.tw）下載大型文化資產 JSON，精簡並依縣市拆分。

僅使用 Python 3 標準庫，產出縣市級超輕量 JSON 與國定古蹟專檔供 GitHub Raw 託管，
並保留建築類型（assetsTypes）方便閱讀器端即時過濾。
"""

import argparse
import datetime
import json
import os
import re
import sys
import urllib.request

USER_AGENT = "kaijuan.koplugin-boch-builder/0.2 (+https://github.com/aminztw/kaijuan.koplugin)"

ENDPOINTS = {
    "monuments": {
        "url": "https://data.boch.gov.tw/opendata/v2/assetsCase/1.1.json",
        "title": "臺灣古蹟導覽",
        "default_classify": "古蹟",
        "split_by_city": True,
        "include_national": True,
    },
    "historic": {
        "url": "https://data.boch.gov.tw/opendata/v2/assetsCase/1.2.json",
        "title": "臺灣歷史建築導覽",
        "default_classify": "歷史建築",
        "split_by_city": True,
        "include_national": False,
    },
    "crafts": {
        "url": "https://data.boch.gov.tw/opendata/v2/assetsCase/4.2.json",
        "title": "臺灣傳統工藝",
        "default_classify": "傳統工藝",
        "split_by_city": False,
        "include_national": False,
    },
    "folklore": {
        "url": "https://data.boch.gov.tw/opendata/v2/assetsCase/5.1.json",
        "title": "臺灣民俗典藏",
        "default_classify": "民俗",
        "split_by_city": False,
        "split_by_region": True,
        "include_important": True,
        "include_national": False,
    },
}

REGION_CITY_GROUPS = (
    ("north", ("taipei", "new_taipei", "taoyuan", "hsinchu_city", "hsinchu_county", "keelung")),
    ("central", ("taichung", "changhua", "yunlin", "miaoli", "nantou")),
    ("south", ("tainan", "kaohsiung", "pingtung", "chiayi_county", "chiayi_city")),
    ("east", ("yilan", "hualien", "taitung")),
    ("islands", ("kinmen", "penghu", "lienchiang")),
)

CITY_TO_REGION = {
    slug: reg_id
    for reg_id, slugs in REGION_CITY_GROUPS
    for slug in slugs
}

# 22 縣市對照（依完整 3 字縣市名稱比對，避免新竹市／縣、嘉義市／縣混淆）
CITY_RULES = (
    ("taipei", "臺北市", ("臺北市", "台北市")),
    ("new_taipei", "新北市", ("新北市", "臺北縣", "台北縣")),
    ("taoyuan", "桃園市", ("桃園市", "桃園縣")),
    ("hsinchu_city", "新竹市", ("新竹市",)),
    ("hsinchu_county", "新竹縣", ("新竹縣",)),
    ("keelung", "基隆市", ("基隆市",)),
    ("taichung", "臺中市", ("臺中市", "台中市", "臺中縣", "台中縣")),
    ("changhua", "彰化縣", ("彰化縣",)),
    ("yunlin", "雲林縣", ("雲林縣",)),
    ("miaoli", "苗栗縣", ("苗栗縣",)),
    ("nantou", "南投縣", ("南投縣",)),
    ("tainan", "臺南市", ("臺南市", "台南市", "臺南縣", "台南縣")),
    ("kaohsiung", "高雄市", ("高雄市", "高雄縣")),
    ("pingtung", "屏東縣", ("屏東縣",)),
    ("chiayi_county", "嘉義縣", ("嘉義縣",)),
    ("chiayi_city", "嘉義市", ("嘉義市",)),
    ("yilan", "宜蘭縣", ("宜蘭縣",)),
    ("hualien", "花蓮縣", ("花蓮縣",)),
    ("taitung", "臺東縣", ("臺東縣", "台東縣")),
    ("kinmen", "金門縣", ("金門縣",)),
    ("penghu", "澎湖縣", ("澎湖縣",)),
    ("lienchiang", "連江縣", ("連江縣", "馬祖")),
)

LEGACY_FILES = (
    "monuments_north.json",
    "monuments_central.json",
    "monuments_south.json",
    "monuments_east.json",
    "monuments_islands.json",
    "historic_north.json",
    "historic_central.json",
    "historic_south.json",
    "historic_east.json",
    "historic_islands.json",
    "folklore.json",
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


def detect_city(rec: dict) -> str:
    addr_hint = extract_address_hint(rec)
    gov_hint = str(rec.get("govInstitutionName") or "")
    for hint in (addr_hint, gov_hint):
        if not hint:
            continue
        for slug, _name, keywords in CITY_RULES:
            if any(k in hint for k in keywords):
                return slug
    return ""


def extract_asset_types(rec: dict) -> str:
    raw_types = rec.get("assetsTypes")
    if not isinstance(raw_types, list):
        return ""
    names = []
    seen = set()
    for entry in raw_types:
        name = ""
        if isinstance(entry, dict):
            name = clean_text(entry.get("name")).replace("\n", " ")
        elif isinstance(entry, str):
            name = clean_text(entry).replace("\n", " ")
        if name and name not in seen:
            seen.add(name)
            names.append(name)
    return "、".join(names)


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
    asset_types = extract_asset_types(rec)
    full_classify = f"{classify} · {asset_types}" if asset_types else classify
    agency = clean_text(rec.get("govInstitutionName")).replace("\n", " ")
    raw_url = str(rec.get("caseUrl") or "").strip()
    ref_url = raw_url if raw_url.startswith(("http://", "https://")) else ""

    item = {
        "t": title,
        "c": full_classify,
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
    parser = argparse.ArgumentParser(description="Build slim city/region BOCH heritage JSON splits")
    parser.add_argument("--output-dir", default="data/boch", help="Directory for output JSON files")
    parser.add_argument("--timeout", type=int, default=90, help="HTTP timeout in seconds")
    parser.add_argument("--only", default="", help="Optional comma-separated endpoint keys to rebuild")
    args = parser.parse_args()

    out_dir = args.output_dir
    os.makedirs(out_dir, exist_ok=True)

    selected = {k.strip() for k in args.only.split(",") if k.strip()} if args.only else set(ENDPOINTS.keys())
    manifest_files = {}
    manifest_path = os.path.join(out_dir, "manifest.json")
    if args.only and os.path.exists(manifest_path):
        try:
            with open(manifest_path, "r", encoding="utf-8") as fh:
                old_manifest = json.load(fh)
            if isinstance(old_manifest.get("files"), dict):
                manifest_files.update(old_manifest["files"])
            manifest_files.pop("folklore.json", None)
        except Exception:
            pass

    succeeded = 0

    for key, cfg in ENDPOINTS.items():
        if key not in selected:
            continue
        expected_files = []
        if cfg.get("split_by_city"):
            if cfg.get("include_national"):
                expected_files.append(f"{key}_national.json")
            expected_files.extend(f"{key}_{slug}.json" for slug, _name, _kws in CITY_RULES)
        elif cfg.get("split_by_region"):
            if cfg.get("include_important"):
                expected_files.append(f"{key}_important.json")
            expected_files.extend(f"{key}_{reg_id}.json" for reg_id, _slugs in REGION_CITY_GROUPS)
        else:
            expected_files.append(f"{key}.json")

        try:
            records = fetch_json(cfg["url"], timeout=args.timeout)
        except Exception as exc:
            existing = any(os.path.exists(os.path.join(out_dir, fn)) for fn in expected_files)
            print(f"WARN {key}: fetch failed ({exc}); keep_existing={existing}", file=sys.stderr)
            if existing:
                for fn in expected_files:
                    fp = os.path.join(out_dir, fn)
                    if not os.path.exists(fp):
                        continue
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

        if cfg.get("split_by_city"):
            buckets = {slug: [] for slug, _name, _kws in CITY_RULES}
            national = []
            unknown = 0
            for rec in records:
                slim = simplify_record(rec, cfg["default_classify"])
                if not slim:
                    continue
                if cfg.get("include_national") and "國定古蹟" in str(rec.get("assetsClassifyName") or ""):
                    national.append(slim)
                city_slug = detect_city(rec)
                if not city_slug:
                    unknown += 1
                    continue
                buckets[city_slug].append(slim)

            if unknown:
                print(f"WARN {key}: {unknown} records had unrecognized city", file=sys.stderr)

            if cfg.get("include_national"):
                national.sort(key=lambda x: (x["g"], x["t"]))
                fn = f"{key}_national.json"
                size = write_json(os.path.join(out_dir, fn), national)
                manifest_files[fn] = {"count": len(national), "bytes": size}
                print(f"Wrote {fn}: {len(national)} records ({size:,} bytes)")

            for slug, _name, _kws in CITY_RULES:
                rows = sorted(buckets[slug], key=lambda x: (x["c"], x["t"]))
                fn = f"{key}_{slug}.json"
                fp = os.path.join(out_dir, fn)
                if not rows:
                    if os.path.exists(fp):
                        os.remove(fp)
                    print(f"Skipped {fn}: 0 records")
                    continue
                size = write_json(fp, rows)
                manifest_files[fn] = {"count": len(rows), "bytes": size}
                print(f"Wrote {fn}: {len(rows)} records ({size:,} bytes)")
        elif cfg.get("split_by_region"):
            buckets = {reg_id: [] for reg_id, _slugs in REGION_CITY_GROUPS}
            important = []
            unassigned = []
            for rec in records:
                slim = simplify_record(rec, cfg["default_classify"])
                if not slim:
                    continue
                cls_raw = str(rec.get("assetsClassifyName") or "")
                gov_raw = str(rec.get("govInstitutionName") or "")
                is_imp = ("重要民俗" in cls_raw) or (gov_raw == "文化部")
                if cfg.get("include_important") and is_imp:
                    important.append(slim)
                city_slug = detect_city(rec)
                reg_id = CITY_TO_REGION.get(city_slug)
                if reg_id:
                    buckets[reg_id].append(slim)
                elif not is_imp:
                    unassigned.append(slim["t"])
            if unassigned:
                print(f"WARN {key}: unassigned records: {unassigned}", file=sys.stderr)
            if cfg.get("include_important"):
                important.sort(key=lambda x: (x["g"], x["t"]))
                fn = f"{key}_important.json"
                size = write_json(os.path.join(out_dir, fn), important)
                manifest_files[fn] = {"count": len(important), "bytes": size}
                print(f"Wrote {fn}: {len(important)} records ({size:,} bytes)")
            for reg_id, _slugs in REGION_CITY_GROUPS:
                rows = sorted(buckets[reg_id], key=lambda x: (x["g"], x["t"]))
                fn = f"{key}_{reg_id}.json"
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

    # 清除舊版檔案，避免 repo 殘留重複舊檔
    for legacy_fn in LEGACY_FILES:
        legacy_fp = os.path.join(out_dir, legacy_fn)
        if os.path.exists(legacy_fp):
            os.remove(legacy_fp)
            print(f"Removed legacy file: {legacy_fn}")

    manifest = {
        "schema_version": 2,
        "generated_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "license": "OGDL-TW-1.0",
        "source": "https://data.boch.gov.tw/",
        "files": manifest_files,
        "total_files": len(manifest_files),
    }
    write_json(manifest_path, manifest)
    print(f"Wrote manifest.json: {len(manifest_files)} files")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
