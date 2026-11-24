#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Text has room at the largest font size, and edges mirror in right to left (UI-20, HarmonyOS).

The HarmonyOS parts of the editor that stay as they are in Phase 4 (the canvas and its bars, the tool tray, the page
menu, the sheets, More tools and the tools' panels) are checked for what breaks at the largest font size (2.0) or in
Arabic, where an ArkUI screen can't be rendered without a device:

- fixed-text-size: a Text with a fixed .height(n) or .width(n), a number or a token such as Size.hitTarget: at twice
  the size its words are cut off. Use .constraintSize({ minHeight: n }) or { minWidth: n }, so it grows. The call may
  run over several lines; an invisible text (.opacity(0)) is passed over.
- bare-max-lines: .maxLines(n) without .textOverflow(...): the last line is cut off mid-letter. Add an ellipsis.
- one-sided-edge: .padding / .margin with left and right that differ: left and right don't mirror in right to left.
  Use start and end (LengthMetrics), which do (HDS bidirectional layout). A side that is meant to be physical (the
  side the person put the tray on) carries a `// physical` comment on its line.
- unmirrored-icon: an icon with a direction (back, undo, redo, a chevron or arrow to a side) without `directional`:
  in right to left it points the wrong way (Android's icons are autoMirrored, SF Symbols mirror by themselves).

    python3 tools/design/check_text_room.py

check_raw_controls.py, the check run before every merge, runs this one too.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ETS = "harmony/entry/src/main/ets"

# The parts that stay in Phase 4; the library and settings screens are rebuilt there.
FILES = [
    f"{ETS}/editor/ToolTray.ets",
    f"{ETS}/editor/TrayObject.ets",
    f"{ETS}/editor/PageMenu.ets",
    f"{ETS}/editor/PageOverview.ets",
    f"{ETS}/editor/PageCanvas.ets",
    f"{ETS}/editor/NotebookEditor.ets",
    f"{ETS}/canvas/ToolPanels.ets",
    f"{ETS}/canvas/InsertSheets.ets",
    f"{ETS}/canvas/PenSettingsSection.ets",
    f"{ETS}/canvas/StructurePanels.ets",
]

TEXT = re.compile(r"^\s*Text\(")
# A number, a design token (Size.hitTarget, Spacing.s10) or a constant (ROW_HEIGHT): all are fixed.
FIXED = re.compile(r"^\s*\.(height|width)\(\s*(\d+(\.\d+)?|[A-Z]\w*(\.\w+)+|[A-Z][A-Z0-9_]+)\s*\)")
HIDDEN = re.compile(r"^\s*\.opacity\(\s*0\s*\)")
EDGE = re.compile(r"\.(padding|margin)\(\{([^{}]*)\}\)")
SIDE = re.compile(r"\b(left|right)\s*:\s*([^,}]+)")
ICON = re.compile(r"InkIcon\(\{[^)]*?path:\s*IconPaths\.(undo|redo|back|chevronLeft|chevronRight|arrowLeft|arrowRight|forward)\b")


def call_end(lines: list[str], start: int) -> int:
    """The line where the call that opens on line `start` closes: Text( may run over a few lines."""
    depth = 0
    opened = False
    for i in range(start, min(len(lines), start + 40)):
        quote = ""
        for ch in lines[i]:
            if quote:
                if ch == quote:
                    quote = ""
            elif ch in "'\"`":
                quote = ch
            elif ch == "(":
                depth += 1
                opened = True
            elif ch == ")":
                depth -= 1
        if opened and depth <= 0:
            return i
    return start


def chain(lines: list[str], start: int) -> list[tuple[int, str]]:
    """The attribute lines after the call on line `start` (.width(...), .fontSize(...), ...); comments between them
    are passed over."""
    out = []
    i = call_end(lines, start) + 1
    while i < len(lines):
        stripped = lines[i].lstrip()
        if stripped.startswith("."):
            out.append((i, lines[i]))
        elif not stripped.startswith("//"):
            break
        i += 1
    return out


def problems(text: str) -> list[tuple[int, str, str]]:
    """(line, rule, source) for each problem in `text`; lines count from 1."""
    lines = text.split("\n")
    found: list[tuple[int, str, str]] = []
    for i, line in enumerate(lines):
        if line.lstrip().startswith("//"):
            continue
        if TEXT.match(line):
            attrs = chain(lines, i)
            # An invisible text (a debug value the device tests read) is not read by anyone.
            if any(HIDDEN.match(a) for _, a in attrs):
                continue
            for j, attr in attrs:
                if FIXED.match(attr):
                    found.append((j + 1, "fixed-text-size", attr.strip()))
            if any(".maxLines(" in a for _, a in attrs) and not any(".textOverflow(" in a for _, a in attrs):
                j = next(j for j, a in attrs if ".maxLines(" in a)
                found.append((j + 1, "bare-max-lines", lines[j].strip()))
        if "// physical" not in line:
            for m in EDGE.finditer(line):
                sides = dict((k, v.strip()) for k, v in SIDE.findall(m.group(2)))
                if sides and sides.get("left") != sides.get("right"):
                    found.append((i + 1, "one-sided-edge", m.group(0)))
        # The icon's options may run over a few lines.
        call = " ".join(lines[i:i + 4])
        m = ICON.search(line) if "InkIcon({" in line else None
        if m is None and "InkIcon({" in line:
            m = ICON.search(call)
        if m is not None:
            options = call[call.index("InkIcon({"):]
            options = options[:options.index("})") + 2] if "})" in options else options
            if "directional" not in options:
                found.append((i + 1, "unmirrored-icon", f"IconPaths.{m.group(1)}"))
    return found


def scan(root: Path = ROOT) -> list[str]:
    """Every problem in the checked files under `root`, as "file:line: rule: source"."""
    out = []
    for rel in FILES:
        path = root / rel
        if not path.exists():
            continue
        for line, rule, source in problems(path.read_text(encoding="utf-8")):
            out.append(f"{rel}:{line}: {rule}: {source}")
    return out


def main() -> int:
    found = scan()
    for p in found:
        print(p)
    total = len(found)
    if total:
        print(f"{total} problems: text without room at the largest font size, or edges that don't mirror")
        return 1
    print(f"{len(FILES)} files: text has room and edges mirror")
    return 0


if __name__ == "__main__":
    sys.exit(main())
