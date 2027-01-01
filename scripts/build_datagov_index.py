#!/usr/bin/env python3
"""從 data.gov.tw 全站資料集總表產出輕量、可閱讀的 PDF 政府出版品索引 JSON。

僅使用 Python 3 標準庫，供本機與 GitHub Actions 定期更新 data/datagov_index.json。
"""

from __future__ import annotations

import argparse
import concurrent.futures
import datetime
import gzip
import json
import re
import ssl
import sys
import urllib.error
import urllib.parse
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
    175470, 176485, 176486, 176452, 176438, 176439, 176417,
    178652, 178646, 14717,
}

INCLUDE_KEYWORDS = (
    "白皮書", "年報", "年鑑", "期刊", "季刊", "半年刊", "月刊", "專刊",
    "公報", "出版品", "手冊", "教材", "研究", "調查", "報告", "故事",
    "文化", "歷史", "導覽", "電子書", "叢書", "圖錄", "專書", "文獻",
    "特展", "博物", "科普", "生態", "海洋", "原住民", "客家",
    "旅遊", "漫遊", "指南", "秘笈", "百科", "辭典", "古蹟", "燈塔",
    "建築", "防災", "居家", "圖鑑", "辨識", "選集", "簡介",
    "專輯", "學報", "套書",
    "指引", "懶人包", "問答集", "實錄", "彙編", "論衡", "慢旅",
)

EXCLUDE_KEYWORDS = (
    "採購", "招標", "決標", "預算", "決算", "會計", "罰鍰", "違規",
    "名單", "名冊", "清冊", "表單", "申請書", "繳費", "費率", "薪資",
    "統計表", "簡表", "明細表", "座標", "停車場", "公廁", "測站",
    "招考", "簡章", "試題", "錄取", "資格", "補助對象", "補貼",
    "聯絡", "電話", "地址", "單位分", "會議紀錄", "議事錄", "質詢",
    "收支", "執行情形", "成效", "績效", "評估表",
    "評鑑結果", "核准", "評分", "公告欄", "計畫書",
    "議會", "施政計畫", "施政報告", "業務工作報告",
    "滿意度", "統計年報", "月統計", "承載量", "總體檢",
    "行政法人", "內部控制", "性別平等", "廉政", "政風",
    "出國報告", "考察報告", "檢討報告", "查核報告", "稽核", "自評",
    "補助計畫", "補助案", "經費", "財務報告",
    "審計", "人權報告", "工作計畫", "新聞稿",
    "修業規範", "系所簡介", "實施計畫", "擴展計畫",
    "國民旅遊卡", "修業規定", "宣導單張", "海報", "摺頁",
    "推廣計畫", "員工性別",
    # 排除法規條文類資料集（保留給未來全國法規資料庫書源，避免目錄重疊）
    "法規", "辦法", "要點", "條例", "規則", "施行細則", "法令",
    "評鑑基準", "審查注意事項",
    # 排除觀光公告類短訊
    "春節疏運", "封閉", "官網FAQ",
)

GENERIC_EXCLUDE_TITLES = {
    "研究報告", "成果報告", "調查報告", "年度報告",
    "工作報告", "專題報告", "出版品", "年報",
}

BOOKLIKE_TITLE_KEYWORDS = (
    "專書", "圖鑑", "手冊", "教材", "漫遊", "導覽", "指南", "秘笈",
    "白皮書", "年報", "年鑑", "年刊", "季刊", "月刊", "專刊", "叢書",
    "電子書", "百科", "辭典", "選集", "故事",
)

BOOKLIKE_DESC_KEYWORDS = BOOKLIKE_TITLE_KEYWORDS + (
    "出版品", "繪本", "遊記", "專論",
)

PUBLISHING_AGENCIES = (
    "觀光署", "國家公園署", "海洋保育署", "林業及自然保育署",
    "故宮博物院", "自然科學博物館", "臺灣博物館", "台灣博物館",
    "臺灣文學館", "台灣文學館", "歷史博物館", "文化資產局",
    "科學工藝博物館", "海洋生物博物館", "海洋科技博物館",
    "臺灣科學教育館", "台灣科學教育館", "公共資訊圖書館",
    "國家教育研究院", "國家圖書館", "臺灣圖書館", "台灣圖書館",
    "原住民族委員會", "原住民族文化發展中心",
    "客家委員會", "客家文化發展中心",
    "臺灣工藝研究發展中心", "台灣工藝研究發展中心",
    "傳統藝術中心",
    "中央氣象署", "地質調查及礦業管理中心",
    "農業試驗所", "林業試驗所", "水產試驗所",
    "國家災害防救科技中心",
)

POLICY_ANNUAL_TITLE_KEYWORDS = (
    "白皮書", "金融穩定", "年鑑", "公報", "產業報告", "轉型現況",
    "人力資源", "都市發展年報", "民航局年報", "文化政策",
)

OCEAN_CULTURE_KEYWORDS = (
    "文化資產", "兒童畫", "意象", "傳統海洋知識", "阿美族", "原住民",
)

CATEGORY_RULES = (
    ("culture_travel", (
        "古蹟", "燈塔", "歷史建築", "博物館", "文化資產", "文獻", "遺址",
        "漫遊", "導覽", "旅遊", "故事", "工藝", "展覽", "特展", "戲曲",
        "民俗", "客家", "古道", "兒童畫", "意象", "傳統海洋知識", "阿美族",
    )),
    ("transport_tech", (
        "鐵道", "公路", "橋梁", "橋樑", "商港", "港口", "防波堤", "機場",
        "航空", "航運", "軌道", "空側", "海運", "港灣", "隧道", "鋪面",
        "物流",
    )),
    ("nature_ocean", (
        "海洋", "海域", "鯨豚", "海龜", "海鳥", "軟骨魚", "賞鯨", "珊瑚",
        "保育", "生態", "棲地", "猛禽", "植物", "動物", "地質", "氣象",
        "氣候", "水質", "水資源", "生物", "濕地", "減塑", "科普", "農業",
        "林業", "漁業",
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


OCEAN_CONSERVATION_KEYWORDS = (
    "海洋保育", "白海豚", "鯨豚", "海龜", "海鳥", "軟骨魚", "珊瑚",
    "棲地", "賞鯨", "減塑", "垂釣", "廢棄物", "淨海", "水質", "保育",
    "濕地",
)

MARITIME_AVIATION_KEYWORDS = (
    "港", "海運", "航港", "船舶", "海氣象", "防波堤", "機場", "航空",
    "空側", "民航", "航運", "碼頭", "越波", "波浪", "潮位", "風浪",
)

HEALTH_AGENCIES = (
    "衛生福利部", "國民健康署", "疾病管制署", "中醫藥司", "中央健康保險署",
    "食品藥物管理署", "醫事司", "衛生局",
)

HEALTH_KEYWORDS = (
    "臨床", "診療指引", "癌症", "照護", "傳染病", "防治", "中醫", "中藥",
    "口腔", "慢性病", "健康", "醫療", "長照", "營養", "保健", "COVID",
    "BMI", "篩檢", "衛教", "防疫",
)

JUDICIAL_LEG_AGENCIES = (
    "司法院", "憲法法庭", "立法院", "監察院", "檢察署", "法務部",
    "法制局", "預算中心",
)

ACADEMIC_AGENCIES = (
    "中央研究院", "國立自然科學博物館", "中央銀行", "國家科學及技術委員會",
    "國家教育研究院", "科學工藝博物館", "海洋生物博物館", "海洋科技博物館",
    "國家災害防救科技中心",
)

HERITAGE_PD_AGENCIES = (
    "國家圖書館", "國史館", "臺灣文獻館", "台灣文獻館", "檔案管理局",
    "臺灣圖書館", "台灣圖書館",
)

HERITAGE_PD_KEYWORDS = (
    "華文電子書", "古籍", "日治", "公領域", "臺灣文獻", "台灣文獻",
)

ALLOWED_CONTENT_TYPE_SUBSTRINGS = (
    "application/pdf",
    "application/x-pdf",
    "application/json",
    "application/xml",
    "text/xml",
    "text/csv",
    "application/csv",
    "application/octet-stream",
    "binary/octet-stream",
)


def extract_license_code(raw_lic: str) -> str:
    lic = clean_text(raw_lic)
    if not lic:
        return ""
    if any(bad in lic for bad in ("保留", "館內", "限閱")):
        return ""
    if "政府資料開放授權條款" in lic:
        return "OGDL-TW-1.0"
    upper = lic.upper()
    if "CC " in upper or "CC-" in upper or "CC0" in upper or "創作共用" in lic or "創用CC" in upper or "創用 CC" in upper:
        m = re.search(r"(CC[\s-]+BY(?:-[A-Z]+)*(?:\s+[\d.]+)?|CC0(?:\s+[\d.]+)?)", upper)
        if m:
            code = re.sub(r"^CC-", "CC ", m.group(1)).strip()
            return re.sub(r"\s+", " ", code)
        if "非商業" in lic:
            parts = ["BY", "NC"]
            if "相同方式分享" in lic:
                parts.append("SA")
            elif "禁止改作" in lic:
                parts.append("ND")
            return "CC " + "-".join(parts)
        return "CC"
    return ""


def is_allowed_content_type(content_type: str, url: str) -> bool:
    if not content_type:
        return True
    mime = content_type.split(";", 1)[0].strip().lower()
    if mime in ("text/html", "application/xhtml+xml"):
        return False
    if any(sub in mime for sub in ALLOWED_CONTENT_TYPE_SUBSTRINGS):
        return True
    # 部分政府檔案主機對 PDF 回傳空或通用型別，若網址本身以 .pdf 結尾且非 HTML 錯誤頁則放行
    if url.lower().split("?", 1)[0].endswith(".pdf") and not mime.startswith("text/"):
        return True
    return False


def classify(title: str, agency: str) -> str:
    # 1. 明確的政策／年報／產業報告（但中央銀行季刊／專輯／專書優先歸學術期刊）
    if any(ag in agency for ag in HERITAGE_PD_AGENCIES) or any(k in title for k in HERITAGE_PD_KEYWORDS):
        return "public_domain_heritage"
    if any(ag in agency for ag in JUDICIAL_LEG_AGENCIES):
        return "judicial_legislative"
    if any(ag in agency for ag in HEALTH_AGENCIES) and (
        any(k in title for k in HEALTH_KEYWORDS) or "衛生" in agency or "健康" in agency
    ):
        return "medical_health"
    if any(ag in agency for ag in ACADEMIC_AGENCIES) and not any(
        k in title for k in ("年報", "金融穩定")
    ):
        return "academic_science"
    if any(k in title for k in ("學報", "季刊", "科普專刊")) and "機場" not in agency:
        return "academic_science"
    if any(k in title for k in POLICY_ANNUAL_TITLE_KEYWORDS):
        return "policy_annual"
    # 2. 數位通訊研討會與 NCC（避免因「展覽」誤歸旅遊區）
    if "通訊傳播委員會" in agency or "數位多媒體" in title:
        if any(k in title for k in ("數位", "資安", "廣播")):
            return "digital_life"
        return "policy_annual"
    # 3. 海洋研究／保育主管機關（細分為保育生態 vs 海洋科學研究，保留人文海洋給文化旅遊區）
    if (
        ("海洋保育" in title or "海洋保育署" in agency or "海洋研究院" in agency)
        and not any(k in title for k in OCEAN_CULTURE_KEYWORDS)
    ):
        if "海洋保育署" in agency or any(k in title for k in OCEAN_CONSERVATION_KEYWORDS):
            return "ocean_conservation"
        return "marine_science"
    # 4. 觀光旅遊與文化古蹟
    if "觀光署" in agency or any(k in title for k in CATEGORY_RULES[0][1]):
        return "culture_travel"
    # 5. 交通工程與運輸研究（細分為港灣海運航空 vs 公路鐵道道路安全）
    if "運輸研究所" in agency or "高速公路局" in agency or any(k in title for k in CATEGORY_RULES[1][1]):
        if any(k in title for k in MARITIME_AVIATION_KEYWORDS):
            return "maritime_aviation"
        return "land_transport"
    # 6. 自然生態與科普（已改用雙字詞避免誤中布農族）
    hay = f"{title} {agency}"
    if any(k in hay for k in CATEGORY_RULES[2][1]):
        if any(k in title for k in OCEAN_CONSERVATION_KEYWORDS):
            return "ocean_conservation"
        return "marine_science"
    # 7. 數位科技、建築與生活手冊
    if (
        any(ag in agency for ag in ("數位發展部", "建築研究所"))
        or any(k in title for k in CATEGORY_RULES[3][1])
    ):
        return "digital_life"
    # 8. 其餘歸入政策年報與產業報告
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


def encode_probe_url(url: str) -> str:
    parts = urllib.parse.urlsplit(url)
    path = urllib.parse.quote(parts.path, safe="/:@!$&'()*+,;=-._~%")
    query = urllib.parse.quote(parts.query, safe="=&/:@!$'()*+,;=-._~%?")
    return urllib.parse.urlunsplit((parts.scheme, parts.netloc, path, query, ""))


def probe_single_url(url: str, timeout: int = 8) -> tuple:
    safe_url = encode_probe_url(url)
    headers = {"User-Agent": USER_AGENT}
    for attempt in range(2):
        try:
            req = urllib.request.Request(safe_url, method="HEAD", headers=headers)
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                status = resp.getcode() or 200
                ct = resp.headers.get("Content-Type", "")
                if status >= 400:
                    return (False, f"HTTP {status}")
                if not is_allowed_content_type(ct, safe_url):
                    return (False, f"Content-Type: {ct}")
                return (True, f"HTTP {status}")
        except urllib.error.HTTPError as exc:
            if exc.code in (400, 403, 404, 405, 501):
                try:
                    get_headers = {"User-Agent": USER_AGENT, "Range": "bytes=0-0"}
                    req = urllib.request.Request(safe_url, method="GET", headers=get_headers)
                    with urllib.request.urlopen(req, timeout=timeout) as resp:
                        resp.read(1)
                        status = resp.getcode() or 200
                        ct = resp.headers.get("Content-Type", "")
                        if status >= 400:
                            return (False, f"HTTP {status}")
                        if not is_allowed_content_type(ct, safe_url):
                            return (False, f"Content-Type: {ct}")
                        return (True, f"HTTP {status}")
                except urllib.error.HTTPError as get_exc:
                    return (False, f"HTTP {get_exc.code}")
                except ssl.SSLError as get_exc:
                    return (False, f"SSL: {get_exc}")
                except Exception as get_exc:
                    if attempt == 0 and "timed out" in str(get_exc).lower():
                        continue
                    return (False, str(get_exc))
            return (False, f"HTTP {exc.code}")
        except ssl.SSLError as exc:
            return (False, f"SSL: {exc}")
        except Exception as exc:
            if attempt == 0 and "timed out" in str(exc).lower():
                continue
            return (False, str(exc))
    return (False, "timeout")


def check_dataset_alive(probe_urls: list, timeout: int = 8) -> tuple:
    if not probe_urls:
        return (False, "no urls")
    ok, reason = probe_single_url(probe_urls[0], timeout=timeout)
    if ok:
        return (True, reason)
    if len(probe_urls) > 1 and probe_urls[-1] != probe_urls[0]:
        return probe_single_url(probe_urls[-1], timeout=timeout)
    return (False, reason)


def filter_live_datasets(candidates: list, workers: int = 24, timeout: int = 8) -> tuple:
    results = [None] * len(candidates)
    dropped_reasons = []

    def _task(idx: int, item: dict):
        return idx, check_dataset_alive(item.get("_probe_urls") or [], timeout=timeout)

    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, workers)) as pool:
        futures = [pool.submit(_task, idx, item) for idx, item in enumerate(candidates)]
        for fut in concurrent.futures.as_completed(futures):
            idx, (alive, reason) = fut.result()
            results[idx] = (alive, reason)

    kept = []
    for item, (alive, reason) in zip(candidates, results):
        if alive:
            kept.append(item)
        else:
            dropped_reasons.append((item["id"], item["t"], reason))
    return kept, dropped_reasons


def is_pdf_url(url: str) -> bool:
    path = url.split("#", 1)[0].split("?", 1)[0].strip().lower()
    return path.endswith(".pdf")


def select_balanced_items(candidates: list, limit: int = 550, max_per_category: int = 130) -> list:
    if limit <= 0 or not candidates:
        return []
    buckets: dict[str, list] = {}
    order: list[str] = []
    for item in candidates:
        cid = item.get("c") or "policy_annual"
        if cid not in buckets:
            buckets[cid] = []
            order.append(cid)
        if max_per_category <= 0 or len(buckets[cid]) < max_per_category:
            buckets[cid].append(item)

    selected = []
    idx = 0
    while len(selected) < limit:
        added_any = False
        for cid in order:
            bucket = buckets[cid]
            if idx < len(bucket):
                selected.append(bucket[idx])
                added_any = True
                if len(selected) >= limit:
                    break
        if not added_any:
            break
        idx += 1
    return selected


def build_index(
    raw_items: list,
    limit: int = 550,
    keep_probe_urls: bool = False,
    max_per_category: int = 130,
) -> list:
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

        lic_code = extract_license_code(it.get("授權方式"))
        if not lic_code:
            continue

        urls = [u.strip() for u in str(it.get("資料下載網址") or "").split(";") if u.strip().startswith("https://")]
        if not urls:
            continue

        fmts = [f.strip().upper() for f in str(it.get("檔案格式") or "").split(";") if f.strip()]
        pdf_fmt_count = sum(1 for f in fmts if f == "PDF")
        pdf_url_count = sum(1 for u in urls if is_pdf_url(u))
        if pdf_fmt_count == 0 and pdf_url_count == 0:
            continue

        title = clean_text(it.get("資料集名稱"))
        if not title or len(title) < 4 or title in GENERIC_EXCLUDE_TITLES:
            continue
        if any(k in title for k in EXCLUDE_KEYWORDS):
            continue

        agency = clean_text(it.get("提供機關")) or "政府機關"
        full_summary = clean_text(it.get("資料集描述"))
        rescued_by = None
        if not any(k in title for k in INCLUDE_KEYWORDS):
            if any(k in full_summary for k in BOOKLIKE_DESC_KEYWORDS):
                rescued_by = "desc"
            elif any(ag in agency for ag in PUBLISHING_AGENCIES):
                rescued_by = "agency"
            else:
                continue

        summary = clean_text(full_summary, limit=64)
        updated = normalize_date(it.get("詮釋資料更新時間") or it.get("上架日期"))
        category = classify(title, agency)
        effective_pdf_count = pdf_fmt_count if pdf_fmt_count > 0 else pdf_url_count
        count = min(effective_pdf_count, len(urls)) if len(urls) >= effective_pdf_count else len(urls)

        seen_ids.add(ds_id)
        entry = {
            "id": ds_id,
            "t": clean_text(title, limit=60),
            "a": clean_text(agency, limit=28),
            "c": category,
            "n": count,
            "u": updated,
            "s": summary,
        }
        if lic_code != "OGDL-TW-1.0":
            entry["l"] = lic_code
        if rescued_by:
            entry["_rescued_by"] = rescued_by
        if keep_probe_urls:
            entry["_probe_urls"] = urls
        candidates.append(entry)

    # 優先排入專書／圖鑑／教材／手冊等具書本感的讀物，其次為多期合輯與近期更新
    candidates.sort(
        key=lambda x: (
            1 if any(k in x["t"] for k in BOOKLIKE_TITLE_KEYWORDS) else 0,
            min(x["n"], 30),
            x["u"],
        ),
        reverse=True,
    )
    if keep_probe_urls:
        return candidates
    return select_balanced_items(candidates, limit=limit, max_per_category=max_per_category)


def main() -> int:
    parser = argparse.ArgumentParser(description="Build lightweight data.gov.tw readable index JSON")
    parser.add_argument("--input", help="Optional local export JSON file path")
    parser.add_argument("--output", default="data/datagov_index.json", help="Output JSON file path")
    parser.add_argument("--limit", type=int, default=550, help="Maximum number of indexed datasets")
    parser.add_argument("--max-per-category", type=int, default=130, help="Maximum datasets per category")
    parser.add_argument("--check-links", action="store_true", help="Probe HTTPS links and drop dead/bad-TLS entries")
    parser.add_argument("--workers", type=int, default=24, help="Concurrent workers for --check-links")
    parser.add_argument("--timeout", type=int, default=8, help="Per-request timeout seconds for --check-links")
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

    limit = max(1, args.limit)
    items = build_index(
        raw_items,
        limit=limit,
        keep_probe_urls=args.check_links,
        max_per_category=args.max_per_category,
    )
    if not items:
        print("ERROR: no readable datasets matched filters", file=sys.stderr)
        return 1

    if args.check_links:
        before = len(items)
        items, dropped = filter_live_datasets(items, workers=args.workers, timeout=args.timeout)
        print(f"Link check: kept {len(items)} / {before} datasets (dropped {len(dropped)})")
        for ds_id, title, reason in dropped[:15]:
            print(f"  DROP [{ds_id}] {title} -> {reason}")
        if not items:
            print("ERROR: no live datasets remained after link check", file=sys.stderr)
            return 1
        for item in items:
            item.pop("_probe_urls", None)
        items = select_balanced_items(items, limit=limit, max_per_category=args.max_per_category)

    rescued_items = [it for it in items if it.get("_rescued_by")]
    if rescued_items:
        print(f"Rescued via two-track rules: {len(rescued_items)} datasets")
        for it in rescued_items:
            print(f"  RESCUE [{it['id']}] ({it['_rescued_by']}) {it['a']} | {it['t']}")
    for it in items:
        it.pop("_rescued_by", None)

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
