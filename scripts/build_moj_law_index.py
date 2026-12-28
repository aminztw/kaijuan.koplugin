#!/usr/bin/env python3
"""從法務部全國法規資料庫官方開放資料 ZIP 產出輕量分層索引 JSON（data/moj_law/）。

僅使用 Python 3 標準庫，剔除已廢止法規，保留極簡欄位：
  p: pcode（法規代碼）
  t: title（法規名稱）
  c: category（法規類別／層級）
  m: modified_date（修正日期 YYYY-MM-DD）
"""

from __future__ import annotations

import argparse
import datetime
import io
import json
import os
import re
import sys
import urllib.parse
import urllib.request
import zipfile

LAW_ZIP_URL = "https://law.moj.gov.tw/api/Ch/Law/JSON"
ORDER_ZIP_URL = "https://law.moj.gov.tw/api/Ch/Order/JSON"
USER_AGENT = "kaijuan.koplugin-moj-builder/0.1 (+https://github.com/aminztw/kaijuan.koplugin)"

# 主管機關／類別代碼對照（保持檔名簡短且穩定）
AGENCY_SLUGS = {
    "內政部": "moi",
    "外交部": "mofa",
    "國防部": "mnd",
    "財政部": "mof",
    "教育部": "moe",
    "法務部": "moj",
    "經濟部": "moea",
    "交通部": "motc",
    "勞動部": "mol",
    "農業部": "moa",
    "衛生福利部": "mohw",
    "環境部": "moenv",
    "文化部": "moc",
    "數位發展部": "moda",
    "國家發展委員會": "ndc",
    "國家科學及技術委員會": "nstc",
    "海洋委員會": "oac",
    "金融監督管理委員會": "fsc",
    "大陸委員會": "mac",
    "僑務委員會": "ocac",
    "國軍退除役官兵輔導委員會": "vac",
    "原住民族委員會": "cip",
    "客家委員會": "hakka",
    "行政院公共工程委員會": "pcc",
    "中央選舉委員會": "cec",
    "公平交易委員會": "ftc",
    "國家通訊傳播委員會": "ncc",
    "中央銀行": "cbc",
    "院本部": "yuan",
    "人事行政總處": "dgpa",
    "主計總處": "dgbas",
    "故宮博物院": "npm",
    "飛航安全調查委員會": "ttsb",
    "國家運輸安全調查委員會": "ttsb",
    "核能安全委員會": "nusc",
}

PCODE_RE = re.compile(r"[?&]pcode=([A-Za-z0-9]+)", re.IGNORECASE)


def fetch_zip_json(url: str, timeout: int = 90) -> dict:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        raw = resp.read()
    with zipfile.ZipFile(io.BytesIO(raw)) as zf:
        json_names = [n for n in zf.namelist() if n.lower().endswith(".json")]
        if not json_names:
            raise RuntimeError(f"No JSON file found inside {url}")
        return json.loads(zf.read(json_names[0]).decode("utf-8-sig"))


def load_zip_json(path: str) -> dict:
    with zipfile.ZipFile(path) as zf:
        json_names = [n for n in zf.namelist() if n.lower().endswith(".json")]
        if not json_names:
            raise RuntimeError(f"No JSON file found inside {path}")
        return json.loads(zf.read(json_names[0]).decode("utf-8-sig"))


def format_date(raw: object) -> str:
    s = str(raw or "").strip()
    m = re.match(r"^(\d{4})(\d{2})(\d{2})", s)
    if m:
        return f"{m.group(1)}-{m.group(2)}-{m.group(3)}"
    m = re.match(r"^(\d{4}-\d{2}-\d{2})", s)
    if m:
        return m.group(1)
    return ""


def extract_pcode(law: dict) -> str:
    url = str(law.get("LawURL") or "")
    m = PCODE_RE.search(url)
    return m.group(1).upper() if m else ""


def extract_top_category(law: dict) -> str:
    raw = str(law.get("LawCategory") or "").strip()
    if not raw:
        return str(law.get("LawLevel") or "其他").strip()
    top = raw.split("＞")[0].strip()
    return top.split("（")[0].strip() or top


def extract_order_group(law: dict) -> str:
    raw = str(law.get("LawCategory") or "").strip()
    parts = [p.strip() for p in raw.split("＞") if p.strip()]
    if len(parts) >= 2:
        return parts[1].split("（")[0].strip() or parts[1]
    if parts:
        return parts[0].split("（")[0].strip() or parts[0]
    return "其他機關"


def compact_record(law: dict, category: str) -> dict | None:
    # 剔除已廢止法規
    if str(law.get("LawAbandonNote") or "").strip():
        return None
    pcode = extract_pcode(law)
    title = str(law.get("LawName") or "").strip()
    if not pcode or not title:
        return None
    return {
        "p": pcode,
        "t": title,
        "c": category,
        "m": format_date(law.get("LawModifiedDate")),
    }


def write_json(path: str, payload: object) -> int:
    data = json.dumps(payload, ensure_ascii=False, separators=(",", ":")) + "\n"
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(data)
    return len(data.encode("utf-8"))


def slug_for_group(name: str) -> str:
    if name in AGENCY_SLUGS:
        return AGENCY_SLUGS[name]
    ascii_part = re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")
    if ascii_part:
        return ascii_part
    # 穩定的短雜湊供少數未列舉機關使用
    h = 0
    for ch in name:
        h = (h * 31 + ord(ch)) & 0xFFFFFFFF
    return f"g_{h:08x}"


def main() -> int:
    parser = argparse.ArgumentParser(description="Build slim split indexes from law.moj.gov.tw")
    parser.add_argument("--output-dir", default="data/moj_law", help="Output directory")
    parser.add_argument("--law-zip", help="Optional local ChLaw ZIP path")
    parser.add_argument("--order-zip", help="Optional local ChOrder ZIP path")
    parser.add_argument("--skip-orders", action="store_true", help="Only build laws_core.json")
    args = parser.parse_args()

    os.makedirs(args.output_dir, exist_ok=True)

    # 1. 憲法與法律（核心輕量清單，隨外掛 zip 打包）
    core_path = os.path.join(args.output_dir, "laws_core.json")
    try:
        law_data = load_zip_json(args.law_zip) if args.law_zip else fetch_zip_json(LAW_ZIP_URL)
    except Exception as exc:
        if os.path.exists(core_path):
            print(f"WARN: failed to fetch {LAW_ZIP_URL} ({exc}); keeping existing {args.output_dir}/")
            return 0
        raise
    core_items = []
    seen_pcodes = set()
    for law in law_data.get("Laws") or []:
        if not isinstance(law, dict):
            continue
        cat = extract_top_category(law)
        rec = compact_record(law, cat)
        if rec and rec["p"] not in seen_pcodes:
            seen_pcodes.add(rec["p"])
            core_items.append(rec)

    # 依憲法優先、其次 pcode 排序，確保搜尋與瀏覽順序穩定
    core_items.sort(key=lambda x: (0 if x["c"] == "憲法" else 1, x["p"]))
    core_bytes = write_json(os.path.join(args.output_dir, "laws_core.json"), core_items)
    print(f"laws_core.json: {len(core_items)} active laws ({core_bytes} bytes)")

    # 2. 法規命令（依主管機關拆檔，不打包進外掛 zip，按需從 GitHub Raw 載入）
    order_groups_meta = []
    total_orders = 0
    if not args.skip_orders:
        try:
            order_data = load_zip_json(args.order_zip) if args.order_zip else fetch_zip_json(ORDER_ZIP_URL)
        except Exception as exc:
            if os.path.exists(os.path.join(args.output_dir, "manifest.json")):
                print(f"WARN: failed to fetch {ORDER_ZIP_URL} ({exc}); keeping existing {args.output_dir}/")
                return 0
            raise
        grouped: dict[str, list[dict]] = {}
        for law in order_data.get("Laws") or []:
            if not isinstance(law, dict):
                continue
            grp = extract_order_group(law)
            rec = compact_record(law, grp)
            if rec and rec["p"] not in seen_pcodes:
                seen_pcodes.add(rec["p"])
                grouped.setdefault(grp, []).append(rec)

        # 將筆數 < 40 的零星機關合併到「其他機關」，避免過多碎片檔
        merged: dict[str, list[dict]] = {}
        others: list[dict] = []
        for grp, items in grouped.items():
            if len(items) < 40:
                others.extend(items)
            else:
                merged[grp] = items
        if others:
            merged["其他機關"] = others

        # 清除舊的 orders_*.json
        for fn in os.listdir(args.output_dir):
            if fn.startswith("orders_") and fn.endswith(".json"):
                os.remove(os.path.join(args.output_dir, fn))

        used_files = set()
        for grp, items in sorted(merged.items(), key=lambda kv: (-len(kv[1]), kv[0])):
            items.sort(key=lambda x: x["p"])
            slug = "other" if grp == "其他機關" else slug_for_group(grp)
            filename = f"orders_{slug}.json"
            idx = 2
            while filename in used_files:
                filename = f"orders_{slug}_{idx}.json"
                idx += 1
            used_files.add(filename)
            fbytes = write_json(os.path.join(args.output_dir, filename), items)
            total_orders += len(items)
            order_groups_meta.append({
                "id": slug,
                "name": grp,
                "file": filename,
                "count": len(items),
                "bytes": fbytes,
            })
            print(f"  {filename}: {grp} ({len(items)} items, {fbytes} bytes)")

    manifest = {
        "schema_version": 1,
        "generated_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "source": "https://law.moj.gov.tw/",
        "source_update_date": str(law_data.get("UpdateDate") or "").strip(),
        "license": "OGDL-TW-1.0",
        "core": {
            "file": "laws_core.json",
            "count": len(core_items),
            "bytes": core_bytes,
        },
        "order_groups": order_groups_meta,
        "total_active": len(core_items) + total_orders,
    }
    mbytes = write_json(os.path.join(args.output_dir, "manifest.json"), manifest)
    print(f"manifest.json: total_active={manifest['total_active']} ({mbytes} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
