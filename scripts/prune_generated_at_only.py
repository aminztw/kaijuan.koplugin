#!/usr/bin/env python3
"""Restore JSON files whose only committed-data difference is generated_at.

Scheduled index builders always refresh generated_at, even when the source
content is unchanged. Run this before staging so those timestamp-only runs do
not create empty data commits.
"""

from __future__ import annotations

import argparse
import json
import pathlib
import subprocess
import sys


def read_json(body: bytes) -> object:
    return json.loads(body.decode("utf-8"))


def without_generated_at(value: object) -> object:
    if isinstance(value, dict):
        return {key: item for key, item in value.items() if key != "generated_at"}
    return value


def changed_paths(paths: list[str]) -> list[str]:
    result = subprocess.run(
        ["git", "diff", "--name-only", "--", *paths],
        check=False,
        capture_output=True,
        text=True,
    )
    return [line for line in result.stdout.splitlines() if line.endswith(".json")]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("paths", nargs="+", help="JSON file or directory to inspect")
    args = parser.parse_args()

    restored = []
    for rel_path in changed_paths(args.paths):
        current_path = pathlib.Path(rel_path)
        if not current_path.is_file():
            continue
        old = subprocess.run(["git", "show", f"HEAD:{rel_path}"], check=False, capture_output=True)
        if old.returncode != 0:
            continue
        try:
            before = without_generated_at(read_json(old.stdout))
            after = without_generated_at(read_json(current_path.read_bytes()))
        except (json.JSONDecodeError, UnicodeDecodeError):
            continue
        if before == after:
            subprocess.run(["git", "checkout", "--", rel_path], check=True)
            restored.append(rel_path)

    for rel_path in restored:
        print(f"Restored timestamp-only index: {rel_path}")
    print(f"Pruned {len(restored)} timestamp-only index file(s).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
