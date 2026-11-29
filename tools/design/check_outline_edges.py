#!/usr/bin/env python3
"""Fails on a control's edge drawn in `outline` (2026-11-28, with DS-1).

`outline` is 1.31:1 (light) and 1.45:1 (dark) against the surfaces: decoration only, for dividers and the edges of
containers and pictures (design/elements/README.md, "Edges"). The edge of something a person taps (a button, chip,
swatch, tile, field, page cell) is `outlineStrong` or the element's edge token, 3:1 and more.

A line fails when it strokes with `colors.outline` (not `outlineStrong`), or picks it in a condition, unless the line
says why it is decoration: `// outline-ok: <why>` (a bar's or panel's container, a picture's frame, a graph's axis).
A plain `.fill(colors.outline)` is a divider and isn't counted. Scope: the editor (Editor, Canvas, Math, History) and
InkDesign, whose owner keeps this rule; the other screens follow on their owners' branches.

    python3 tools/design/check_outline_edges.py
"""
import pathlib
import re
import sys

ROOTS = [
    "apple/Inkstead/Editor", "apple/Inkstead/Canvas", "apple/Inkstead/Math", "apple/Inkstead/History",
    "apple/InkDesign/Sources",
]
OUTLINE = r"\b(?:colors|c)\.outline\b(?!Strong)"
EDGE = re.compile(r"(?:strokeBorder|stroke)\([^)]*" + OUTLINE + r"|\?\s*[^:]*" + OUTLINE + r"\s*:|:\s*" + OUTLINE)


def main() -> int:
    repo = pathlib.Path(__file__).resolve().parents[2]
    failures = []
    for root in ROOTS:
        for path in sorted((repo / root).rglob("*.swift")):
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                if "outline-ok:" in line or line.strip().startswith("//"):
                    continue
                if EDGE.search(line):
                    failures.append(f"{path.relative_to(repo)}:{number}: {line.strip()}")
    if failures:
        print("A control's edge in `outline` (use outlineStrong or the element's edge token; decoration says "
              "`// outline-ok: <why>`):")
        print("\n".join(failures))
        return 1
    print("no control edge in `outline`")
    return 0


if __name__ == "__main__":
    sys.exit(main())
