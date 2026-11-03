#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Generate the sample notebook "Welcome to Inkstead" (UI-15 step 5, Q-UI-14).

One short notebook per app language (en, nl, ar): three pages with handwriting and text boxes,
written as the plain files of a notebook (`book.json`, `<page>.inkj`, `<page>.svg`, see
docs/formats/library-format.md and ink-format.md). Each language becomes one JSON bundle that
the iPad, Android and HarmonyOS apps ship as it is and copy into a new library before the core
opens it for the first time:

    { "format": "inkstead-sample", "version": 1, "folder": "Welcome to Inkstead.ink",
      "files": { "book.json": "...", "p-SAMPLEID1.inkj": "...", ... } }

Every id holds the placeholder SAMPLEID; the apps replace it (in names and contents) with fresh
random characters, so two libraries never share ids.

Usage:
    python3 tools/sample/generate.py           write the bundles
    python3 tools/sample/generate.py --check   exit 1 if a bundle is out of date

Standard library only.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# The same bytes in every app.
OUTPUTS = [
    "apple/Inkstead/Resources/Sample/SampleNotebook-{lang}.json",
    "android/app/src/main/assets/sample/{lang}.json",
    "harmony/entry/src/main/resources/rawfile/sample/{lang}.json",
]

PLACEHOLDER = "SAMPLEID"
W, H = 595.28, 841.89
CREATED = 1793750400000  # 2026-11-03, fixed so the bundles are stable
INK_BLACK = "#1A1A1AFF"
INK_BLUE = "#1F5FBFFF"
HL_YELLOW = "#FFE14DFF"
LINED_TOP, LINED_STEP, LINED_MARGIN = 60.38, 20.13, 70.87

TEXT = {
    "en": {
        "title": "Welcome to Inkstead",
        "p1": "# Welcome to Inkstead",
        "p1b": "This notebook is yours. Write on its pages with your pen, or delete it when you no longer need it.",
        "p2": "## Plain files",
        "p2b": "A notebook is a folder that ends in .ink, with one file per page. A note is a Markdown file. "
               "Other apps can open them, and they stay yours.",
        "p3": "## Your turn",
        "p3b": "This page is empty, for you.",
    },
    "nl": {
        "title": "Welkom bij Inkstead",
        "p1": "# Welkom bij Inkstead",
        "p1b": "Dit notitieboek is van jou. Schrijf op de pagina's met je pen, of verwijder het als je het niet meer nodig hebt.",
        "p2": "## Gewone bestanden",
        "p2b": "Een notitieboek is een map die eindigt op .ink, met één bestand per pagina. Een notitie is een "
               "Markdown-bestand. Andere apps kunnen ze openen, en ze blijven van jou.",
        "p3": "## Jouw beurt",
        "p3b": "Deze pagina is leeg, voor jou.",
    },
    "ar": {
        "title": "مرحبًا بك في Inkstead",
        "p1": "# مرحبًا بك في Inkstead",
        "p1b": "هذا الدفتر لك. اكتب على صفحاته بقلمك، أو احذفه حين لا تعود بحاجة إليه.",
        "p2": "## ملفات عادية",
        "p2b": "الدفتر مجلد ينتهي بـ ‎.ink‎، فيه ملف لكل صفحة. والملاحظة ملف Markdown. "
               "يمكن للتطبيقات الأخرى فتحها، وتبقى ملكك.",
        "p3": "## دورك",
        "p3b": "هذه الصفحة فارغة، لك.",
    },
}


# ---------------------------------------------------------------- strokes


def resample(points: list[tuple[float, float]], step: float = 2.0) -> list[tuple[float, float]]:
    """Points every `step` pt along the polyline, like a pen sampled at an even speed."""
    out = [points[0]]
    carry = 0.0
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        seg = math.hypot(x1 - x0, y1 - y0)
        d = step - carry
        while d <= seg:
            t = d / seg
            out.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t))
            d += step
        carry = seg - (d - step)
    if out[-1] != points[-1]:
        out.append(points[-1])
    return out


def curve(fn, n: int = 160) -> list[tuple[float, float]]:
    return [fn(i / (n - 1)) for i in range(n)]


def wave(x0: float, x1: float, y: float, amp: float, waves: float):
    return curve(lambda t: (x0 + (x1 - x0) * t, y + amp * math.sin(t * waves * 2 * math.pi) * (0.6 + 0.4 * t)))


def star(cx: float, cy: float, r: float):
    pts = []
    for i in range(6):
        a = -math.pi / 2 + i * 4 * math.pi / 5
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def arrow(x0: float, y0: float, x1: float, y1: float, bend: float):
    """A bent arrow drawn as one line, then its head as a second line."""
    cx, cy = (x0 + x1) / 2 + bend, (y0 + y1) / 2 - bend

    def body(t):
        u = 1 - t
        return (u * u * x0 + 2 * u * t * cx + t * t * x1, u * u * y0 + 2 * u * t * cy + t * t * y1)
    line = curve(body)
    ang = math.atan2(y1 - line[-8][1], x1 - line[-8][0])
    head = [(x1 + 12 * math.cos(ang + math.pi - s * 0.5), y1 + 12 * math.sin(ang + math.pi - s * 0.5)) for s in (-1, 1)]
    return [line, [head[0], (x1, y1), head[1]]]


def folder(x: float, y: float, w: float, h: float):
    return [(x, y + 8), (x, y + h), (x + w, y + h), (x + w, y + 8), (x + w * 0.45, y + 8),
            (x + w * 0.38, y), (x + 4, y), (x, y + 8)]


def stroke(sid: str, z: str, pts: list[tuple[float, float]], color: str = INK_BLACK, width: float = 1.98,
           tool: str = "fountain") -> dict:
    pts = resample(pts)
    n = len(pts)
    values: list[int] = []
    prev = None
    xs, ys = [], []
    for i, (x, y) in enumerate(pts):
        t = i / max(1, n - 1)
        p = int(round(380 + 220 * math.sin(math.pi * t) + 40 * math.sin(i * 0.7)))
        cur = (int(round(x * 100)), int(round(y * 100)), p, 5500, 13500, i * 6)
        xs.append(cur[0] / 100)
        ys.append(cur[1] / 100)
        values.extend(cur if prev is None else [c - q for c, q in zip(cur, prev)])
        prev = cur
    smoothing = {"fountain": 30, "ballpoint": 25, "highlighter": 40}[tool]
    return {
        "id": f"s-{PLACEHOLDER}{sid}",
        "layer": "l-main",
        "z": z,
        "tool": tool,
        "brush": {"formula": 1, "smoothing": smoothing, "taper": tool == "fountain"},
        "color": color,
        "width": width,
        "lineStyle": "solid",
        "created": CREATED,
        "author": "",
        "layout": ["x", "y", "p", "alt", "azi", "t"],
        "encoding": "delta",
        "pts": values,
        "bbox": [round(min(xs), 2), round(min(ys), 2), round(max(xs), 2), round(max(ys), 2)],
    }


def text_box(oid: str, z: str, x: float, y: float, w: float, md: str, size: int, rtl: bool) -> dict:
    return {
        "type": "text",
        "id": f"o-{PLACEHOLDER}{oid}",
        "layer": "l-main",
        "z": z,
        "x": round(W - x - w, 2) if rtl else x,
        "y": y,
        "w": w,
        "h": None,
        "rot": 0,
        "md": md,
        "style": {"font": "system", "size": size, "color": INK_BLACK, "bg": None, "border": None,
                  "align": "start", "dir": "rtl" if rtl else "auto"},
    }


def mirror(points: list[tuple[float, float]], rtl: bool) -> list[tuple[float, float]]:
    return [(W - x, y) for x, y in points] if rtl else points


# ---------------------------------------------------------------- pages


def pages(lang: str) -> list[dict]:
    t = TEXT[lang]
    rtl = lang == "ar"
    m = lambda pts: mirror(pts, rtl)  # noqa: E731
    p1 = {
        "template": "blank",
        "objects": [
            text_box("t1", "a2", 72, 110, 420, t["p1"], 16, rtl),
            text_box("t2", "a3", 72, 196, 400, t["p1b"], 16, rtl),
        ],
        "strokes": [
            stroke("001", "a0", m(wave(74, 330, 168, 3.2, 3.5))),
            stroke("002", "a1", m(star(470, 128, 22)), color=INK_BLUE),
        ],
    }
    to_folder = arrow(200, 250, 290, 322, 40)
    p2 = {
        "template": "lined",
        "objects": [
            text_box("t3", "a2", 96, 96, 420, t["p2"], 16, rtl),
            text_box("t4", "a3", 96, 156, 400, t["p2b"], 16, rtl),
        ],
        "strokes": [
            stroke("004", "a0", m([(98, 114), (230, 113.4)]), color=HL_YELLOW, width=14, tool="highlighter"),
            stroke("005", "a4", m(folder(280, 330, 110, 76)), color=INK_BLUE),
            stroke("006", "a5", m(to_folder[0])),
            stroke("007", "a6", m(to_folder[1])),
        ],
    }
    down = arrow(130, 190, 190, 290, -30)
    p3 = {
        "template": "lined",
        "objects": [
            text_box("t5", "a2", 96, 96, 420, t["p3"], 16, rtl),
            text_box("t6", "a3", 96, 136, 400, t["p3b"], 16, rtl),
        ],
        "strokes": [
            stroke("008", "a4", m(down[0]), color=INK_BLUE),
            stroke("009", "a5", m(down[1]), color=INK_BLUE),
        ],
    }
    return [p1, p2, p3]


def inkj(page_id: str, page: dict) -> str:
    doc = {
        "format": "inkj",
        "version": 1,
        "generator": "Inkstead sample",
        "page": {"id": page_id, "width": W, "height": H, "unit": "pt"},
        "strokes": page["strokes"],
        "objects": [dict(sorted(o.items())) for o in page["objects"]],
    }
    return json.dumps(doc, ensure_ascii=False, indent=2) + "\n"


def wrap(text: str, width: int) -> list[str]:
    lines, line = [], ""
    for word in text.split():
        if line and len(line) + 1 + len(word) > width:
            lines.append(line)
            line = word
        else:
            line = f"{line} {word}" if line else word
    return lines + [line] if line else lines


def svg(page: dict, rtl: bool) -> str:
    """A preview for thumbnails until the core writes its own when the page is first saved."""
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}pt" height="{H}pt" viewBox="0 0 {W} {H}">',
           f'<rect width="{W}" height="{H}" fill="#FFFFFF"/>']
    if page["template"] == "lined":
        y = LINED_TOP
        while y < H:
            out.append(f'<path d="M0 {y:.2f}H{W}" stroke="#BCD0E2" stroke-width="0.5"/>')
            y += LINED_STEP
        mx = W - LINED_MARGIN if rtl else LINED_MARGIN
        out.append(f'<path d="M{mx:.2f} 0V{H}" stroke="#BCD0E2" stroke-width="0.5"/>')
    for s in sorted(page["strokes"], key=lambda s: (s["tool"] != "highlighter", s["z"])):
        x, y = 0, 0
        d = []
        vals = s["pts"]
        for i in range(0, len(vals), 6):
            x += vals[i]
            y += vals[i + 1]
            d.append(f'{"M" if i == 0 else "L"}{x / 100:.2f} {y / 100:.2f}')
        extra = ' stroke-opacity="0.35" style="mix-blend-mode:multiply"' if s["tool"] == "highlighter" else ""
        cap = "butt" if s["tool"] == "highlighter" else "round"
        out.append(f'<path data-id="{s["id"]}" d="{" ".join(d)}" fill="none" stroke="{s["color"][:7]}" '
                   f'stroke-width="{s["width"]}" stroke-linecap="{cap}" stroke-linejoin="round"{extra}/>')
    for o in page["objects"]:
        md = o["md"]
        heading = md.startswith("#")
        size = 26 if md.startswith("# ") else 20 if heading else 13
        for i, line in enumerate(wrap(md.lstrip("# "), int(o["w"] / (size * 0.5)))):
            text = line.replace("&", "&amp;").replace("<", "&lt;")
            anchor = ' direction="rtl"' if rtl else ""
            x = o["x"] + o["w"] if rtl else o["x"]
            out.append(f'<text x="{x}" y="{round(o["y"] + size + i * size * 1.4, 2)}" font-family="sans-serif" '
                       f'font-size="{size}" fill="#1A1A1A"{anchor}>{text}</text>')
    out.append("</svg>")
    return "\n".join(out) + "\n"


def bundle(lang: str) -> str:
    t = TEXT[lang]
    rtl = lang == "ar"
    ps = pages(lang)
    ids = [f"p-{PLACEHOLDER}{i + 1}" for i in range(len(ps))]
    book = {
        "format": "inkstead-book",
        "version": 1,
        "id": f"b-{PLACEHOLDER}",
        "title": t["title"],
        "direction": "rtl" if rtl else "ltr",
        "created": CREATED,
        "layers": [{"id": "l-main", "name": "Layer 1", "order": "a0", "visible": True, "locked": False,
                    "opacity": 1.0}],
        "pages": [{"id": pid, "order": f"a{i}", "size": "A4", "orientation": "portrait", "template": p["template"]}
                  for i, (pid, p) in enumerate(zip(ids, ps))],
    }
    files = {"book.json": json.dumps(book, ensure_ascii=False, indent=2) + "\n"}
    for pid, p in zip(ids, ps):
        files[f"{pid}.inkj"] = inkj(pid, p)
        files[f"{pid}.svg"] = svg(p, rtl)
    doc = {"format": "inkstead-sample", "version": 1, "folder": f"{t['title']}.ink", "files": files}
    return json.dumps(doc, ensure_ascii=False, indent=1) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--check", action="store_true", help="exit 1 if a bundle is out of date")
    args = parser.parse_args()
    stale = []
    for lang in TEXT:
        content = bundle(lang)
        for pattern in OUTPUTS:
            path = ROOT / pattern.format(lang=lang)
            if args.check:
                if not path.exists() or path.read_text(encoding="utf-8") != content:
                    stale.append(str(path.relative_to(ROOT)))
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(content, encoding="utf-8")
    if stale:
        print("Out of date (run python3 tools/sample/generate.py):", *stale, sep="\n  ", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
