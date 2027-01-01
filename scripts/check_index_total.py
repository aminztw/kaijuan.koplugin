#!/usr/bin/env python3
"""比對重建後索引的 total 與已提交版本，筆數驟減時以非零狀態結束。

GitHub runner 連不到部分臺灣政府網站（例如國家海洋研究院回 Network is unreachable），
連結檢查會把仍然有效的資料集當成死連結刪除；此檢查避免把縮水的索引提交出去。
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys


def read_total(raw: bytes | str) -> int:
    return int(json.loads(raw)["total"])


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path", help="Index JSON path relative to the repository root")
    parser.add_argument("--max-drop", type=float, default=0.10, help="Allowed fraction of lost entries")
    args = parser.parse_args()

    with open(args.path, "rb") as fh:
        new_total = read_total(fh.read())

    shown = subprocess.run(["git", "show", f"HEAD:{args.path}"], capture_output=True)
    if shown.returncode != 0:
        print(f"{args.path}: no committed version, skipping shrink check")
        return 0
    old_total = read_total(shown.stdout)

    if new_total < old_total * (1 - args.max_drop):
        print(
            f"::error::{args.path}: total {old_total} -> {new_total} "
            f"(more than {args.max_drop:.0%} fewer), keeping the committed index"
        )
        return 1
    print(f"{args.path}: total {old_total} -> {new_total}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
