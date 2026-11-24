#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The icons InkDesign's elements use, for Android: every icon an element of design/elements names (its `icons`),
as a vector drawable `ink_<name>.xml` in android/inkdesign. They are the app's drawables of design/icons
(android/app/src/main/res/drawable/ic_<name>.xml), copied, so an element needs nothing from the app.

    python3 tools/elements/android_icons.py [--groups 1,2] [--check]
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
APP = Path("android/app/src/main/res/drawable")
OUT = Path("android/inkdesign/src/main/res/drawable")


def wanted(root: Path, groups: set[int]) -> dict[str, str]:
    """{file name in InkDesign: its text}."""
    names: set[str] = set()
    for path in (root / "design" / "elements").glob("*.json"):
        element = json.loads(path.read_text(encoding="utf-8"))
        if element["group"] in groups:
            names.update(element["icons"])
    out = {}
    for name in sorted(names):
        source = root / APP / f"ic_{name.replace('-', '_')}.xml"
        if not source.exists():
            raise SystemExit(f"{source.relative_to(root)} is missing: draw design/icons/{name}.svg for Android first")
        out[f"ink_{name.replace('-', '_')}.xml"] = source.read_text(encoding="utf-8")
    return out


def main() -> int:
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("--groups", default="1", help="element groups whose icons InkDesign has (comma separated)")
    a.add_argument("--check", action="store_true")
    a.add_argument("--root", type=Path, default=ROOT)
    args = a.parse_args()
    files = wanted(args.root, {int(g) for g in args.groups.split(",")})
    out = args.root / OUT
    stale = [n for n, t in files.items() if not (out / n).exists() or (out / n).read_text(encoding="utf-8") != t]
    if args.check:
        for n in stale:
            print(f"{OUT / n} is out of date: run python3 tools/elements/android_icons.py", file=sys.stderr)
        return 1 if stale else 0
    out.mkdir(parents=True, exist_ok=True)
    for n in stale:
        (out / n).write_text(files[n], encoding="utf-8")
    print(f"{len(files)} icons in {OUT}, {len(stale)} written")
    return 0


if __name__ == "__main__":
    sys.exit(main())
