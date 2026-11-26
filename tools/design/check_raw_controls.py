#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Screens use the design system's elements, not their own (#240).

Outside each platform's code library (apple/InkDesign, android/inkdesign, harmony/inkdesign) the
apps may not use:

- raw controls: SwiftUI and UIKit controls, Material 3 composables, ArkUI components that have an
  element in design/elements (Toggle, Button, Switch, Slider, TextField and the like);
- fixed color values: hex colors, Color(red:…), Color.Red and the like;
- opacity on tokens: colors.accent.opacity(…), .copy(alpha = …), withAlpha(…).

A native control that the platform ladder (#236) asks for on purpose, such as HarmonyOS's system
Tabs that holds the tab bar's InkTabBarItem, is marked on its own line with `// ink-native:` and the
reason (at least a few words); that line is not counted. Use it only where the element's page names
the platform's own control as the ladder step.

A fixed color that is content, not the app's look (a palette the user picks from, the white of a
PDF page, a QR code's white, the black presentation stage, a camera overlay), is marked with
`// ink-content:` and the reason on its line, or a table of them between `// ink-content-begin:`
with the reason and `// ink-content-end`. Only the fixed-color rule is left out there.

Screens not moved yet are listed in design/library-exceptions.json with how many of each they
still have. The list may only shrink: a file that is not listed fails, a count that grows fails,
and a count that went down fails until the list is lowered with --update (which never raises a
count). The list must be empty before the beta.

    python3 tools/design/check_raw_controls.py            # the check
    python3 tools/design/check_raw_controls.py --update   # lower the list after moving screens
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_text_room  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
EXCEPTIONS = Path("design/library-exceptions.json")

# The code libraries: everything inside may draw controls and use colors. The generated token files
# are where the colors are defined (tools/tokens/generate.py), not screens.
LIBRARIES = (
    "apple/InkDesign/",
    "android/inkdesign/",
    "harmony/inkdesign/",
    "harmony/entry/src/main/ets/design/Tokens.ets",
)

# Where each platform's screens live, and which files count.
SOURCES = {
    "swift": (["apple/Inkstead", "apple/InksteadWidgets"], ".swift"),
    "kotlin": (["android/app/src"], ".kt"),
    "arkts": (["harmony/entry/src/main"], ".ets"),
}

# Test code isn't a screen.
SKIP_PARTS = ("/test/", "/androidTest/", "/ohosTest/", "Tests/", "UITests/")

NOT_A_NAME = r"(?<![\w.])"

RULES: dict[str, dict[str, re.Pattern[str]]] = {
    "swift": {
        "raw-control": re.compile(
            NOT_A_NAME
            + r"(?:Toggle|Button|Picker|Slider|Stepper|TextField|SecureField|DatePicker|ColorPicker|Menu)(?:\(|\s*\{)"
            r"|\bUI(?:Switch|Slider|SegmentedControl|Stepper|TextField|Button|DatePicker)\("
            r"|\.borderedProminent\b|\.bordered\b"
        ),
        "fixed-color": re.compile(
            r"\b(?:UI)?Color\(\s*(?:red|white|hue|hex|displayP3Red|\.sRGB|\.displayP3)\s*:"
            r"|#colorLiteral"
            r"|\b(?:UI)?Color\.(?:red|blue|green|yellow|orange|purple|pink|gray|grey|black|white|cyan|mint|teal|indigo|brown)\b"
            r"|\bUIColor\.system(?:Red|Blue|Green|Yellow|Orange|Purple|Pink|Gray|Teal|Indigo|Brown|Mint|Cyan)\b"
        ),
        "token-opacity": re.compile(r"\b(?:colors|theme|Tokens(?:\.[A-Za-z]+)+)\.[A-Za-z]+\.opacity\("),
    },
    "kotlin": {
        "raw-control": re.compile(
            NOT_A_NAME
            + r"(?:Switch|Checkbox|TriStateCheckbox|RadioButton|Slider|RangeSlider|Button|OutlinedButton|TextButton"
            r"|FilledTonalButton|ElevatedButton|IconButton|FilledIconButton|OutlinedIconButton|IconToggleButton"
            r"|TextField|OutlinedTextField|FilterChip|AssistChip|InputChip|SuggestionChip|SegmentedButton"
            r"|SingleChoiceSegmentedButtonRow|MultiChoiceSegmentedButtonRow|DropdownMenu|AlertDialog|TabRow"
            r"|PrimaryTabRow|SecondaryTabRow|Tab|SearchBar|DockedSearchBar|DatePicker|TimePicker)\("
        ),
        "fixed-color": re.compile(
            r"\bColor\(\s*(?:0x|red\s*=|[0-9])"
            r"|\bColor\.(?:Red|Blue|Green|Yellow|Black|White|Gray|LightGray|DarkGray|Cyan|Magenta)\b"
            r"|\bColor\.parseColor\(|\bandroid\.graphics\.Color\.[A-Z]+\b"
        ),
        "token-opacity": re.compile(r"\.copy\(\s*alpha\s*="),
    },
    "arkts": {
        "raw-control": re.compile(
            NOT_A_NAME
            + r"(?:Toggle|Button|Checkbox|CheckboxGroup|Radio|Slider|TextInput|TextArea|Search|Select|Counter"
            r"|DatePicker|TimePicker|TextPicker|Rating|Tabs|SegmentButton)\("
        ),
        "fixed-color": re.compile(
            r"['\"]#[0-9A-Fa-f]{3,8}['\"]"
            r"|\bColor\.(?:Red|Blue|Green|Yellow|Orange|Black|White|Gray|Grey|Pink|Brown)\b"
        ),
        "token-opacity": re.compile(r"\b(?:withAlpha|alphaOf)\("),
    },
}


def _strip_comment(line: str) -> str:
    """The line without a // comment (a // inside a string, like a URL, is kept)."""
    s = line.lstrip()
    if s.startswith(("//", "*", "/*")):
        return ""
    quote = None
    for i, c in enumerate(line):
        if quote:
            if c == quote and line[i - 1] != "\\":
                quote = None
        elif c in "\"'":
            quote = c
        elif c == "/" and line[i : i + 2] == "//":
            return line[:i]
    return line


# A line that uses the platform's own control on purpose: `// ink-native: <why>` (see above).
NATIVE_MARK = re.compile(r"//\s*ink-native:\s*\S.{9,}")
# A fixed color that is content, on its line or in a marked table (see above).
CONTENT_MARK = re.compile(r"//\s*ink-content:\s*\S.{9,}")
CONTENT_BEGIN = re.compile(r"//\s*ink-content-begin:\s*\S.{9,}")
CONTENT_END = re.compile(r"//\s*ink-content-end\b")


def count(text: str, platform: str) -> dict[str, int]:
    """How often each rule is broken in `text`."""
    out: dict[str, int] = {}
    in_content = False
    for line in text.splitlines():
        if NATIVE_MARK.search(line):
            continue
        if CONTENT_BEGIN.search(line):
            in_content = True
            continue
        if CONTENT_END.search(line):
            in_content = False
            continue
        content = in_content or bool(CONTENT_MARK.search(line))
        code = _strip_comment(line)
        if not code.strip():
            continue
        for rule, pattern in RULES[platform].items():
            if content and rule == "fixed-color":
                continue
            n = len(pattern.findall(code))
            if n:
                out[rule] = out.get(rule, 0) + n
    return out


def scan(root: Path) -> dict[str, dict[str, int]]:
    """Every screen file that breaks a rule, with its counts, by repository path."""
    found: dict[str, dict[str, int]] = {}
    for platform, (dirs, suffix) in SOURCES.items():
        for d in dirs:
            for path in sorted((root / d).rglob(f"*{suffix}")):
                rel = path.relative_to(root).as_posix()
                if rel.startswith(LIBRARIES) or any(p in rel for p in SKIP_PARTS):
                    continue
                counts = count(path.read_text(encoding="utf-8", errors="replace"), platform)
                if counts:
                    found[rel] = dict(sorted(counts.items()))
    return found


def compare(found: dict[str, dict[str, int]], allowed: dict[str, dict[str, int]]) -> list[str]:
    """What is wrong, one line each; empty when the screens keep to the list."""
    problems = []
    for path, counts in sorted(found.items()):
        listed = allowed.get(path)
        for rule, n in counts.items():
            limit = (listed or {}).get(rule, 0)
            if n > limit:
                where = "is not on the list" if listed is None else f"is listed with {limit}"
                problems.append(
                    f"{path}: {n} × {rule}, {where}. Use an Ink… element from the library instead."
                )
    for path, rules in sorted(allowed.items()):
        for rule, limit in rules.items():
            n = found.get(path, {}).get(rule, 0)
            if n < limit:
                problems.append(
                    f"{path}: {rule} went down from {limit} to {n}. Lower the list: "
                    "python3 tools/design/check_raw_controls.py --update"
                )
    return problems


def lowered(found: dict[str, dict[str, int]], allowed: dict[str, dict[str, int]]) -> dict[str, dict[str, int]]:
    """The list with every count lowered to what is left; never raised, never a new file."""
    out: dict[str, dict[str, int]] = {}
    for path, rules in allowed.items():
        kept = {r: min(limit, found.get(path, {}).get(r, 0)) for r, limit in rules.items()}
        kept = {r: n for r, n in kept.items() if n}
        if kept:
            out[path] = kept
    return out


def read_list(root: Path) -> dict[str, dict[str, int]]:
    path = root / EXCEPTIONS
    if not path.exists():
        return {}
    return json.loads(path.read_text(encoding="utf-8"))["files"]


def write_list(root: Path, files: dict[str, dict[str, int]]) -> None:
    doc = {
        "about": "Screens not moved to the code library yet (#240). The list may only shrink and "
        "must be empty before the beta. Checked by tools/design/check_raw_controls.py.",
        "files": dict(sorted(files.items())),
    }
    (root / EXCEPTIONS).parent.mkdir(parents=True, exist_ok=True)
    (root / EXCEPTIONS).write_text(json.dumps(doc, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--update", action="store_true", help="lower the list to what is left")
    parser.add_argument("--baseline", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--root", type=Path, default=ROOT, help=argparse.SUPPRESS)
    args = parser.parse_args(argv)

    found = scan(args.root)
    if args.baseline:
        write_list(args.root, found)
        print(f"wrote {EXCEPTIONS} with {len(found)} files")
        return 0
    allowed = read_list(args.root)
    if args.update:
        write_list(args.root, lowered(found, allowed))
        allowed = read_list(args.root)
    problems = compare(found, allowed)
    for p in problems:
        print(p, file=sys.stderr)
    total = sum(sum(r.values()) for r in allowed.values())
    print(f"{len(allowed)} screens on the exceptions list, {total} uses left to move", file=sys.stderr)
    # The regular check also asks whether text has room at the largest font size and edges mirror (HarmonyOS editor).
    room = check_text_room.scan(args.root)
    for p in room:
        print(p, file=sys.stderr)
    if room:
        print(f"{len(room)} texts without room at the largest font size, or edges that don't mirror", file=sys.stderr)
    return 1 if problems or room else 0


if __name__ == "__main__":
    sys.exit(main())
