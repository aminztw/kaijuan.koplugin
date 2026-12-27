#!/usr/bin/env python3
"""建立輕量 CBETA 中華電子佛典離線經目索引 JSON（data/cbeta_index.json）。

使用 DILA-edu/CBETA-txt 官方純文字普及庫（T-wPunction），免 API Key、免解析複雜 XML P5。
執行時可透過 --check-links 驗證每個經號於 GitHub Raw 的實際檔案存活狀態。
"""

from __future__ import annotations

import argparse
import concurrent.futures
import datetime
import json
import sys
import urllib.request

RAW_BASE = "https://raw.githubusercontent.com/DILA-edu/CBETA-txt/master/T-wPunction"
USER_AGENT = "kaijuan.koplugin-cbeta-builder/0.1 (+https://github.com/aminztw/kaijuan.koplugin)"

# (work, title, aliases, byline, juans, category, featured)
CURATED_WORKS = [
    # 精選常用經典（亦歸屬各自部類）
    ("T0235", "金剛般若波羅蜜經", "金剛經", "姚秦 鳩摩羅什譯", 1, "般若部", True),
    ("T0251", "般若波羅蜜多心經", "心經", "唐 玄奘譯", 1, "般若部", True),
    ("T0262", "妙法蓮華經", "法華經", "姚秦 鳩摩羅什譯", 7, "法華部", True),
    ("T0475", "維摩詰所說經", "維摩詰經", "姚秦 鳩摩羅什譯", 3, "經集部", True),
    ("T0945", "大佛頂如來密因修證了義諸菩薩萬行首楞嚴經", "楞嚴經", "唐 般剌蜜帝譯", 10, "密教與其他經典", True),
    ("T0412", "地藏菩薩本願經", "地藏經", "唐 實叉難陀譯", 2, "經集部", True),
    ("T0366", "佛說阿彌陀經", "阿彌陀經", "姚秦 鳩摩羅什譯", 1, "淨土部", True),
    ("T0450", "藥師琉璃光如來本願功德經", "藥師經", "唐 玄奘譯", 1, "淨土部", True),
    ("T2008", "六祖大師法寶壇經", "六祖壇經", "元 宗寶編", 1, "禪宗部", True),
    ("T0842", "大方廣圓覺修多羅了義經", "圓覺經", "唐 佛陀多羅譯", 1, "華嚴／寶積／涅槃部", True),
    ("T0360", "佛說無量壽經", "無量壽經", "曹魏 康僧鎧譯", 2, "淨土部", True),
    # 淨土部
    ("T0365", "佛說觀無量壽佛經", "觀無量壽經", "劉宋 畺良耶舍譯", 1, "淨土部", False),
    # 華嚴／寶積／涅槃部（大部頭經典 > 10 卷採按卷下載）
    ("T0278", "大方廣佛華嚴經（六十華嚴）", "華嚴經", "東晉 佛陀跋陀羅譯", 60, "華嚴／寶積／涅槃部", False),
    ("T0279", "大方廣佛華嚴經（八十華嚴）", "華嚴經", "唐 實叉難陀譯", 80, "華嚴／寶積／涅槃部", False),
    ("T0374", "大般涅槃經", "涅槃經", "北涼 曇無讖譯", 40, "華嚴／寶積／涅槃部", False),
    ("T0310", "大寶積經", "寶積經", "唐 菩提流志等譯", 120, "華嚴／寶積／涅槃部", False),
    # 法華部
    ("T0800", "無量義經", "法華三經", "蕭齊 曇摩伽陀耶舍譯", 1, "法華部", False),
    # 禪宗／如來藏與論部
    ("T0670", "楞伽阿跋多羅寶經", "楞伽經", "劉宋 求那跋陀羅譯", 4, "禪宗部", False),
    ("T0676", "解深密經", "", "唐 玄奘譯", 5, "唯識／中觀與論部", False),
    ("T1666", "大乘起信論", "", "梁 真諦譯", 1, "唯識／中觀與論部", False),
    ("T1564", "中論", "", "龍樹菩薩造 姚秦 鳩摩羅什譯", 4, "唯識／中觀與論部", False),
    ("T1585", "成唯識論", "", "護法等菩薩造 唐 玄奘譯", 10, "唯識／中觀與論部", False),
    ("T1614", "大乘百法明門論", "", "天親菩薩造 唐 玄奘譯", 1, "唯識／中觀與論部", False),
    # 經集與阿含部
    ("T0156", "大方便佛報恩經", "報恩經", "失譯", 7, "經集部", False),
    ("T0684", "佛說父母恩重難報經", "父母恩重經", "唐 鳩摩羅什譯", 1, "經集部", False),
    ("T0685", "佛說盂蘭盆經", "盂蘭盆經", "西晉 竺法護譯", 1, "經集部", False),
    ("T0001", "長阿含經", "", "後秦 佛陀耶舍共竺佛念譯", 22, "阿含部", False),
    ("T0099", "雜阿含經", "", "劉宋 求那跋陀羅譯", 50, "阿含部", False),
]


def probe_work(work: str, timeout: int = 8) -> tuple[bool, str]:
    url = f"{RAW_BASE}/{work}/{work}_001.txt"
    try:
        req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            status = resp.getcode() or 200
            return (status < 400, f"HTTP {status}")
    except Exception as exc:
        return (False, str(exc))


def main() -> int:
    parser = argparse.ArgumentParser(description="Build lightweight CBETA index JSON")
    parser.add_argument("--output", default="data/cbeta_index.json", help="Output JSON file path")
    parser.add_argument("--check-links", action="store_true", help="Verify GitHub Raw links via HEAD")
    parser.add_argument("--workers", type=int, default=8, help="Concurrent workers for link check")
    args = parser.parse_args()

    items = []
    for work, title, aliases, byline, juans, category, featured in CURATED_WORKS:
        entry = {
            "work": work,
            "title": title,
            "byline": byline,
            "juans": juans,
            "category": category,
            "path": f"T-wPunction/{work}/{work}_000.txt" if juans <= 10 else f"T-wPunction/{work}/{work}_%03d.txt",
        }
        if aliases:
            entry["alias"] = aliases
        if featured:
            entry["featured"] = True
        items.append(entry)

    if args.check_links:
        kept = []
        dropped = []
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
            futs = {pool.submit(probe_work, it["work"]): it for it in items}
            for fut in concurrent.futures.as_completed(futs):
                it = futs[fut]
                ok, reason = fut.result()
                if ok:
                    kept.append(it)
                else:
                    dropped.append((it["work"], it["title"], reason))
        # 恢復原始排序
        order = {w[0]: i for i, w in enumerate(CURATED_WORKS)}
        kept.sort(key=lambda x: order.get(x["work"], 999))
        items = kept
        print(f"Link check: kept {len(items)} / {len(CURATED_WORKS)} works (dropped {len(dropped)})")
        for w, t, r in dropped:
            print(f"  DROP [{w}] {t} -> {r}")
        if not items:
            print("ERROR: no CBETA works remained after link check", file=sys.stderr)
            return 1

    payload = {
        "schema_version": 1,
        "generated_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "source": "https://github.com/DILA-edu/CBETA-txt",
        "license": "CBETA 非商業免費流通授權",
        "total": len(items),
        "items": items,
    }
    raw = json.dumps(payload, ensure_ascii=False, separators=(",", ":")) + "\n"
    with open(args.output, "w", encoding="utf-8") as fh:
        fh.write(raw)
    print(f"Wrote {len(items)} works to {args.output} ({len(raw.encode('utf-8'))} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
