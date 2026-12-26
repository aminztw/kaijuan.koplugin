#!/usr/bin/env python3
"""從 data.gov.tw 全站資料集總表產出輕量、可閱讀的 PDF 政府出版品索引 JSON。

僅使用 Python 3 標準庫，供本機與 GitHub Actions 定期更新 data/datagov_index.json。
"""

import argparse
import datetime
import gzip
import json
import re
import sys
import urllib.request

EXPORT_URL = "https://data.gov.tw/datasets/export/json?type=json"
USER_AGENT = "kaijuan.koplugin-index-builder/0.1 (+https://github.com/aminztw/kaijuan.koplugin)"

# 已內建於 api/datagov.lua 的資料集識別碼（避免索引重複列出）
BUILTIN_IDS = {
    175492, 175747, 175616, 175658, 174780, 174272, 175666,
    174271, 178075, 178074, 174163, 175312,
    177527, 177528, 177529,
    178718, 178716, 178617, 178664,
    175030, 175026, 175031, 166148, 169563, 6402,
    113747, 113750, 114126, 6967,
    24402, 41564, 41563, 27267,
}

INCLUDE_KEYWORDS = (
    "白皮書", "年報", "年鑑", "期刊", "季刊", "半年刊", "月刊", "專刊",
    "公報", "出版品", "手冊", "教材", "研究", "調查", "報告", "故事",
    "文化", "歷史", "導覽", "電子書", "叢書", "圖錄", "專書", "文獻",
    "特展", "博物", "科普", "生態", "海洋", "原住民", "客家",
    "旅遊", "漫遊", "指南", "秘笈", "百科", "辭典", "古蹟", "燈塔",
    "建築", "防災", "居家", "圖鑑", "辨識", "選集", "簡介",
)

EXCLUDE_KEYWORDS = (
    "採購", "招標", "決標", "預算", "決算", "會計", "罰鍰", "違規",
    "名單", "名冊", "清冊", "表單", "申請書", "繳費", "費率", "薪資",
    "統計表", "簡表", "明細表", "座標", "停車場", "公廁", "測站",
    "招考", "簡章", "試題", "錄取", "資格", "補助對象", "補貼",
    "聯絡", "電話", "地址", "單位分", "會議紀錄", "議事錄", "質詢",
    "決算書", "預算書", "收支", "執行情形", "成效", "績效", "評估表",
    "評鑑結果", "核准", "登錄名冊", "評分", "公告欄", "計畫書",
    "議會", "施政計畫", "施政報告", "業務工作報告", "委託研究",
    "滿意度調查", "滿意度", "統計年報", "月統計", "承載量", "總體檢",
    "委託服務案", "行政法人", "內部控制", "性別平等", "廉政", "政風",
    "出國報告", "考察報告", "檢討報告", "查核報告", "稽核", "自評",
    "決算審核", "補助計畫", "補助案", "經費", "財務報告", "會計報告",
    "決算報告", "預算案", "審計", "人權報告", "工作計畫", "新聞稿",
    "修業規範", "系所簡介", "實施計畫", "擴展計畫",
)

POLICY_ANNUAL_TITLE_KEYWORDS = (
    "白皮書", "金融穩定", "年鑑", "公報", "產業報告", "轉型現況",
    "人力資源", "都市發展年報", "民航局年報",
)

CATEGORY_RULES = (
    ("culture_travel", (
        "古蹟", "燈塔", "歷史建築", "博物館", "文化資產", "文獻", "遺址",
        "漫遊", "導覽", "旅遊", "故事", "工藝", "展覽", "特展", "戲曲",
        "民俗", "客家", "古道",
    )),
    ("transport_tech", (
        "鐵道", "公路", "橋梁", "橋樑", "商港", "港口", "防波堤", "機場",
        "航空", "航運", "軌道", "空側", "海運", "港灣", "隧道", "鋪面",
        "物流",
    )),
    ("nature_ocean", (
        "海洋", "海域", "鯨豚", "海龜", "海鳥", "軟骨魚", "賞鯨", "珊瑚",
        "保育", "生態", "棲地", "猛禽", "植物", "動物", "地質", "氣象",
        "氣候", "水質", "水資源", "生物", "濕地", "減塑", "科普", "農",
        "林", "漁",
    )),
    ("digital_life", (
        "數位", "資安", "AI", "人工智慧", "遊戲", "綠建築", "建築", "居家",
        "高齡", "防災", "健康", "口腔", "醫療", "慢性病", "原住民", "族語",
        "手冊", "教材", "指南", "秘笈", "安全", "生活", "長照", "反詐",
        "消防",
    )),
)


def fetch_raw_export(url: str, timeout: int = 90) -> bytes:
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept-Encoding": "gzip",
        },
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        raw = resp.read()
        if resp.headers.get("Content-Encoding", "").lower() == "gzip":
            return gzip.decompress(raw)
        return raw


def clean_text(val: object, limit: int = 0) -> str:
    if val is None:
        return ""
    text = re.sub(r"<[^>]+>", " ", str(val))
    text = re.sub(r"\s+", " ", text).strip()
    if limit > 0 and len(text) > limit:
        text = text[: limit - 1].rstrip() + "…"
    return text


def classify(title: str, agency: str) -> str:
    # 1. 明確的政策／年報／產業報告
    if any(k in title for k in POLICY_ANNUAL_TITLE_KEYWORDS):
        return "policy_annual"
    # 2. 海洋研究／保育主管機關（排除明確的文化資產調查）
    if ("海洋保育" in title or "海洋保育署" in agency or "海洋研究院" in agency) and "文化資產" not in title:
        return "nature_ocean"
    # 3. 觀光旅遊與文化古蹟
    if "觀光署" in agency or any(k in title for k in CATEGORY_RULES[0][1]):
        return "culture_travel"
    # 4. 交通工程與運輸研究
    if "運輸研究所" in agency or "高速公路局" in agency or any(k in title for k in CATEGORY_RULES[1][1]):
        return "transport_tech"
    # 5. 自然生態與科普（比對標題與機關）
    hay = f"{title} {agency}"
    if any(k in hay for k in CATEGORY_RULES[2][1]):
        return "nature_ocean"
    # 6. 數位科技、建築與生活手冊
    if (
        any(ag in agency for ag in ("數位發展部", "建築研究所", "衛生局", "衛生福利部"))
        or any(k in title for k in CATEGORY_RULES[3][1])
    ):
        return "digital_life"
    # 7. 其餘歸入政策年報與產業報告
    return "policy_annual"


def normalize_date(raw: object) -> str:
    s = clean_text(raw)
    m = re.match(r"^(\d{4}-\d{2}-\d{2})", s)
    if m:
        return m.group(1)
    m = re.match(r"^(\d{4})(\d{2})(\d{2})", s)
    if m:
        return f"{m.group(1)}-{m.group(2)}-{m.group(3)}"
    return ""


def build_index(raw_items: list, limit: int = 500) -> list:
    candidates = []
    seen_ids = set()

    for it in raw_items:
        if not isinstance(it, dict):
            continue
        try:
            ds_id = int(it.get("資料集識別碼") or 0)
        except (TypeError, ValueError):
            continue
        if ds_id <= 0 or ds_id in BUILTIN_IDS or ds_id in seen_ids:
            continue

        cost = clean_text(it.get("計費方式"))
        if cost and cost != "免費":
            continue

        lic = clean_text(it.get("授權方式"))
        if "政府資料開放授權條款" not in lic:
            continue

        fmts = [f.strip().upper() for f in str(it.get("檔案格式") or "").split(";") if f.strip()]
        pdf_fmt_count = sum(1 for f in fmts if f == "PDF")
        if pdf_fmt_count == 0:
            continue

        urls = [u.strip() for u in str(it.get("資料下載網址") or "").split(";") if u.strip().startswith("https://")]
        if not urls:
            continue

        title = clean_text(it.get("資料集名稱"))
        if not title or len(title) < 4:
            continue
        if any(k in title for k in EXCLUDE_KEYWORDS):
            continue
        if not any(k in title for k in INCLUDE_KEYWORDS):
            continue

        agency = clean_text(it.get("提供機關")) or "政府機關"
        summary = clean_text(it.get("資料集描述"), limit=64)
        updated = normalize_date(it.get("詮釋資料更新時間") or it.get("上架日期"))
        category = classify(title, agency)
        count = min(pdf_fmt_count, len(urls)) if len(urls) >= pdf_fmt_count else len(urls)

        seen_ids.add(ds_id)
        candidates.append({
            "id": ds_id,
            "t": clean_text(title, limit=60),
            "a": clean_text(agency, limit=28),
            "c": category,
            "n": count,
            "u": updated,
            "s": summary,
        })

    # 優先排入多期合輯與近期更新的資料集
    candidates.sort(key=lambda x: (min(x["n"], 30), x["u"]), reverse=True)
    return candidates[:limit]


def main() -> int:
    parser = argparse.ArgumentParser(description="Build lightweight data.gov.tw readable index JSON")
    parser.add_argument("--input", help="Optional local export JSON file path")
    parser.add_argument("--output", default="data/datagov_index.json", help="Output JSON file path")
    parser.add_argument("--limit", type=int, default=500, help="Maximum number of indexed datasets")
    args = parser.parse_args()

    if args.input:
        with open(args.input, "rb") as fh:
            raw = fh.read()
    else:
        raw = fetch_raw_export(EXPORT_URL)

    raw_items = json.loads(raw.decode("utf-8-sig"))
    if not isinstance(raw_items, list):
        print("ERROR: export JSON root is not a list", file=sys.stderr)
        return 1

    items = build_index(raw_items, limit=max(1, args.limit))
    if not items:
        print("ERROR: no readable datasets matched filters", file=sys.stderr)
        return 1

    payload = {
        "schema_version": 1,
        "generated_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "license": "OGDL-TW-1.0",
        "total": len(items),
        "items": items,
    }

    with open(args.output, "w", encoding="utf-8") as fh:
        json.dump(payload, fh, ensure_ascii=False, separators=(",", ":"))
        fh.write("\n")

    size_bytes = len(json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode("utf-8"))
    print(f"Wrote {len(items)} datasets to {args.output} ({size_bytes} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
