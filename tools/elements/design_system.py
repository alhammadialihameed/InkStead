# SPDX-License-Identifier: GPL-3.0-or-later
"""Write the files of the Inkstead design system artifact from the repository.

    python3 tools/elements/design_system.py --out DIR --stamp SHA
    python3 tools/elements/design_system.py --out DIR --stamp SHA --index published-design-system.json

The repository is the truth; the design system artifact is a view of it, made again after every change
("Where the truth lives: artifact or repository", #239). Everything is written under `DIR/project/` in the
Design System artifact format:

- `design-system.json`: the index. Publish it last. With `--index`, the keys of the index that is already
  published are kept (its marker, sections, asset groups) and only the title, namespace, libraries and
  `lastChange` are set.
- `tokens.json`: the six color themes, the pen palette, type, spacing, radius, shadow and size, from
  `design/tokens`.
- `README.md`: the brand book.
- `components/<Name>/README.md` and `preview.html`: one per element in `design/elements`, drawn by
  `tools/elements/draw`.
- `components/Cover/preview.html`: the cover.

The page makes `tokens.css`, `manifest.json` and the `api/` cards itself; this never writes them.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import build as b  # noqa: E402
import model as m  # noqa: E402

TOKENS = m.ROOT / "design" / "tokens"
OWNER = "Ali Hameed Alhammadi"
TITLE = "Inkstead"
TAGLINE = "A place to keep what you write."
FONTS_LINK = ("https://fonts.googleapis.com/css2?family=Literata:ital,opsz,wght@0,7..72,400;0,7..72,600;"
              "1,7..72,400&family=IBM+Plex+Sans+Arabic:wght@400;500;600&display=swap")
esc = b.esc


# ---------------------------------------------------------------- helpers


def load(name: str) -> dict:
    return json.loads((TOKENS / name).read_text(encoding="utf-8"))


def pascal(element_id: str) -> str:
    return "".join(p[:1].upper() + p[1:] for p in element_id.split("-"))


def cell(text: str) -> str:
    """Text for one cell of a Markdown table."""
    return str(text).replace("|", "\\|").replace("\n", " ")


def plain(text: str) -> str:
    """A token description as a usage note: one line."""
    return " ".join(str(text).split())


def git_head() -> str:
    out = subprocess.run(["git", "-C", str(m.ROOT), "rev-parse", "HEAD"], capture_output=True, text=True, check=True)
    return out.stdout.strip()


# ---------------------------------------------------------------- tokens.json


# Fonts: the apps bundle Inkstead Text (Literata with the Arabic of Markazi Text, design/fonts). The artifact shows
# the hosted Google Fonts faces, Literata and IBM Plex Sans Arabic, first in each stack, then the app's own.
FAMILIES = {
    "ui": "{ui}",
    "read": "Literata, \"Inkstead Text\", \"Markazi Text\", Georgia, serif",
    "arabic": "\"IBM Plex Sans Arabic\", \"Inkstead Text\", \"Markazi Text\", \"SF Arabic\", "
              "\"HarmonyOS Sans Naskh Arabic\", serif",
    "mono": "{mono}",
}
FAMILY_GROUPS = [
    ("ui", "Interface", "The system font of each device, for every screen, control and heading. Arabic falls back to "
                        "IBM Plex Sans Arabic here."),
    ("read", "Reading", "Inkstead Text (Literata for Latin) for document titles, Markdown notes and the reader."),
    ("arabic", "Arabic reading", "Arabic Markdown. Line heights are 1.25 times the Latin ones so diacritics don't "
                                 "collide."),
    ("mono", "Code", "Code blocks, source mode, todo.txt and calendar.txt."),
]
SAMPLES = {
    "ar-body": "ملاحظات بخط اليد وملفات PDF في مكتبة واحدة.",
    "ar-heading": "دفتر الفيزياء",
    "md-h1": "Lecture notes, week 3",
    "md-body": "Handwriting, Markdown, PDF and EPUB live in one library made of plain files.",
    "md-quote": "Your notes stay readable without Inkstead.",
    "code": "- [ ] Revise chapter 4 due:2026-11-20",
}


def color_tokens() -> tuple[list, list]:
    themes = [{"id": t, "name": m.THEME_NAMES[t]} for t in m.THEMES]
    per_theme = {t: load(f"color.{t}.json")["color"] for t in m.THEMES}
    out = []
    for name, tok in per_theme[m.THEMES[0]].items():
        if name.startswith("$"):
            continue
        value = {t: str(per_theme[t][name]["$value"]).lower() if str(per_theme[t][name]["$value"]).startswith("#")
                 else per_theme[t][name]["$value"] for t in m.THEMES}
        out.append({"name": name, "value": value, "usage": plain(tok.get("$description", ""))})
    for name, tok in load("ink.json")["ink"].items():
        if name.startswith("$"):
            continue
        out.append({"name": name, "value": tok["$value"].lower(),
                    "usage": f"Pen palette: {tok['$description']}. A stored ink color, the same in every theme; "
                             "never used for interface text or parts."})
    return themes, out


def type_tokens() -> dict:
    src = load("type.json")["type"]
    fam_src = {k: v["$value"] for k, v in src["family"].items()}
    families = {}
    for key, value in FAMILIES.items():
        if value == "{ui}":
            value = fam_src["ui"].replace("\"Noto Sans Arabic\"", "\"IBM Plex Sans Arabic\", \"Noto Sans Arabic\"")
        elif value == "{mono}":
            value = fam_src["mono"]
        families[key] = value
    groups = {key: {"name": name, "family": key, "note": note, "styles": []} for key, name, note in FAMILY_GROUPS}
    for name, tok in src["style"].items():
        v = tok["$value"]
        family = v["fontFamily"].strip("{}").split(".")[-1]
        style = {"name": name, "fontSize": v["fontSize"], "lineHeight": v["lineHeight"], "fontWeight": v["fontWeight"]}
        if v.get("letterSpacing"):
            style["letterSpacing"] = v["letterSpacing"]
        if v.get("fontStyle"):
            style["fontStyle"] = v["fontStyle"]
        if name in SAMPLES:
            style["sample"] = SAMPLES[name]
        style["usage"] = plain(tok.get("$description", ""))
        groups[family]["styles"].append(style)
    return {"fonts": [], "families": families, "groups": [g for g in groups.values() if g["styles"]]}


def dimension_tokens(file: str, key: str, prefix: str) -> list:
    out = []
    for name, tok in load(file)[key].items():
        if name.startswith("$"):
            continue
        usage = plain(tok.get("$description", ""))
        plat = tok.get("$extensions", {}).get("org.inkstead.platform")
        if plat:
            usage += " Per platform: " + ", ".join(f"{m.PLATFORM_NAMES[p]} {v}" for p, v in plat.items()) + "."
        out.append({"name": f"{prefix}{name}", "value": tok["$value"], "usage": usage})
    return out


def shadow_tokens() -> list:
    out = []
    for name, tok in load("shadow.json")["shadow"].items():
        if name.startswith("$"):
            continue
        out.append({"name": f"shadow-{name}", "value": {t: tok[t]["$value"] for t in m.THEMES},
                    "usage": plain(tok.get("$description", "")) + " None in high contrast and e-ink: there, "
                             "edges set surfaces apart."})
    return out


def tokens_json(stamp: str) -> dict:
    themes, colors = color_tokens()
    return {
        "name": TITLE,
        "version": 1,
        "meta": {"source": "repository", "repo": b.REPO, "ref": stamp,
                 "paths": {"tokens": ["design/tokens"], "elements": ["design/elements"],
                           "drawings": ["tools/elements/draw"]},
                 "made_by": "tools/elements/design_system.py"},
        "color": {"note": "Six themes from design/tokens/color.<theme>.json, then the pen palette (design/tokens/"
                          "ink.json), which is stored with the ink and the same in every theme.",
                  "themes": themes, "tokens": colors},
        "type": type_tokens(),
        "spacing": {"note": "A 4px base.", "tokens": dimension_tokens("space.json", "space", "space-")},
        "radius": {"note": "Soft corners; full round only for pills.",
                   "tokens": dimension_tokens("radius.json", "radius", "radius-")},
        "shadow": {"note": "Shadows only where something floats; none in the high-contrast and e-ink themes.",
                   "tokens": shadow_tokens()},
        "size": {"note": "Touch targets and fixed sizes. Each platform keeps its own minimum.",
                 "tokens": dimension_tokens("size.json", "size", "")},
    }


# ---------------------------------------------------------------- the brand book


def words_table() -> str:
    text = (m.ROOT / "design" / "app-frame.md").read_text(encoding="utf-8")
    match = re.search(r"^## Words\n(.*?)(?=^## |\Z)", text, re.S | re.M)
    if not match:
        return ""
    rows = [ln for ln in match.group(1).splitlines() if ln.startswith("|")]
    return "\n".join(rows)


def motion_table() -> str:
    import generate as g  # tools/tokens, put on the path by model

    model = g.load_model(m.ROOT)
    rows = ["| Token | Value |", "|---|---|"]
    rows += [f"| `duration-{n}` | {v} ms |" for n, v in model.durations]
    rows += [f"| `ease-{n}` | cubic-bezier({', '.join(f'{x:g}' for x in v)}) |" for n, v in model.easings]
    rows += [f"| `spring-{n}` | response {s.response:g} s, damping {s.damping_fraction:g} |" for n, s in model.springs]
    rows += [f"| `scale-{n}` | {v:g} |" for n, v in model.scales]
    return "\n".join(rows)


def readme(elements: list, tokens: dict, stamp: str) -> str:
    icons = sorted(p.stem for p in (m.ROOT / "design" / "icons").glob("*.svg"))
    rules = "\n".join(
        f"| `{k}`: {cell(m.KIND_NAMES[k])} | {'none' if a is None else f'{a:g}:1'} | "
        f"{'none' if c is None else f'{c:g}:1'} |" for k, (a, c) in m.MINIMUM.items())
    ladder = "\n".join(f"{i}. **`{k}`**: {v}." for i, (k, v) in enumerate(m.LADDER.items(), 1))
    by_group: dict[int, list] = {}
    for e in elements:
        by_group.setdefault(e["group"], []).append(e)
    element_list = []
    for gnum in sorted(by_group):
        element_list.append(f"**{gnum} {m.GROUPS[gnum]}**: " + ", ".join(
            e["name"] for e in sorted(by_group[gnum], key=lambda x: x.get("order", 99))) + ".")
    themes = "\n".join(f"- **{m.THEME_NAMES[t]}** (`{t}`)" + {
        "light": ": the default. Petrol accent on cool grey-white surfaces.",
        "dark": ": dark surfaces; pages stay white unless Pages in dark theme is set to Tinted.",
        "paper": ": warm paper surfaces for long reading and writing.",
        "hc-light": ": high contrast. Text 7:1, parts 4.5:1, no shadows.",
        "hc-dark": ": high contrast on black. Text 7:1, parts 4.5:1, no shadows.",
        "eink": ": black, white and greys only; no motion, larger touch targets (`hit-target-eink`).",
    }[t] for t in m.THEMES)
    return f"""Inkstead is an open source notes app for pen tablets. Handwriting, Markdown, PDF and EPUB live in one
library made of plain files, and everything syncs live between iPad, Android and HarmonyOS tablets. The interface
stays out of the way of the page: quiet surfaces, one accent, and ink in the colors the writer chose.

## Voice

- Write short, plain sentences. Say what happens, not how clever it is: "Sync: up to date", "Notebook locked".
- Name controls in a few words: "Undo", "Pages", "More". No "Double-tap to…" in labels; the screen reader says that.
- No exclamation marks, no emoji, no jokes in errors. An error says what went wrong and what to do.
- Every feature is free; never write upsell copy. The only paid product is Sync Plus.
- Use the app's own words everywhere, in the apps, the prototypes and the spec:

{words_table()}

## Visual foundations

- **Color.** Surfaces are `surface` (the app background), `surface-raised` (toolbars, cards, sheets) and
  `surface-sunken` (search fields, tracks). Text is `on-surface`, secondary text `on-surface-muted`, disabled text
  and parts `on-surface-disabled` (never opacity). `accent` is petrol: the current selection, the primary action and
  links, never decoration; text on it is `on-accent`. Status colors always come with an icon or a word: `danger`,
  `warning`, and `success`, which is blue so it never relies on a red/green difference. Banners use the
  `*-container` colors with `on-surface` text.
- **Ink.** The pen palette (`ink-black` … `ink-white`, `hl-yellow` … `hl-blue`) is stored with the strokes and is
  the same in every theme. It is the writer's, not the interface's: never use it for text or parts. Colors have
  names for the screen reader ("Blue", never "#1F5FBF").
- **Pages.** A page is `page` with `template-line` rules, dots or grids. In the dark theme pages stay white unless
  Pages in dark theme is set to Tinted (`page-tinted`, `template-line-tinted`).
- **Type.** Every screen, control and heading uses the system font of the device (`ui`) in the platform's text
  styles, so Dynamic Type and font scale work: `large-title` once per screen, `title` for sheets, `headline` for
  row titles, `body`, `callout` for button labels, `subhead`, `footnote`, `caption`. Literata (`read`) is only for
  document titles, the welcome line, large empty-state headlines and Markdown (`md-*`). Arabic Markdown uses
  `ar-body` and `ar-heading`, with taller lines. The apps bundle Inkstead Text, which is Literata with the Arabic of
  Markazi Text in one file; here Literata and IBM Plex Sans Arabic come from Google Fonts.
- **Spacing.** A 4px base: `space-1` between an icon and its label, `space-3` inside rows and chips, `space-4`
  for the phone gutter and popover padding, `space-6` for the tablet gutter and between sections.
- **Corners.** `radius-m` for buttons, inputs and tool buttons, `radius-l` for tiles, popovers and banners,
  `radius-xl` for sheets and dialogs, `radius-full` for pills.
- **Depth.** Shadows only on what floats: `shadow-popover`, `shadow-sheet`, `shadow-tile`. High contrast and e-ink
  have none; edges (`outline-strong`) set surfaces apart there. `outline` is a hairline between rows and never the
  only edge of a control.
- **Focus.** A 2pt ring of `focus-ring` with a 2pt gap, at least 3:1 on every surface (4.5:1 in high contrast and
  e-ink).
- **Touch.** At least `hit-target`: 44pt on iPad and iPhone, 48dp on Android, 48vp on HarmonyOS; 56 in e-ink.
- **Motion.** Motion shows where something came from and where it went, never decoration, and never makes the pen
  wait. Reduced motion crossfades in `duration-short` or changes at once; e-ink changes at once. No blur, glass,
  parallax, mascots or confetti.

{motion_table()}

- **Iconography.** Inkstead's own line icons, 24 by 24 with a 1.75 stroke, in `design/icons`. Tool icons are always
  these, on every platform: {", ".join(f"`{i}`" for i in icons)}. An icon next to a text is hidden from the screen
  reader; an icon-only button has a label.
- **The mark.** An arch: a doorway, a house and the tip of a nib, with a yellow door and the dot of an i. It lives in
  `design/logo`; the wordmark is "Inkstead" in Literata SemiBold in `on-surface`. Never redraw, recolor or rotate it.

## The six themes

{themes}

Every theme has every color token; a value missing in a theme is a mistake, not an inheritance.

## Contrast (#237)

Every part of every element is checked in every state and all six themes against each surface it may sit on.

| Kind of part | Light, dark, paper | High contrast and e-ink |
|---|---|---|
{rules}

- **Selected** is always shown by a **selection mark** that reaches 3:1: a check, a bar, an edge or a raised thumb.
  A colored fill alone never shows selection; it may stay as decoration.
- **No opacity on tokens.** Disabled uses `on-surface-disabled`. Hover and pressed are the platform's own feedback.
- An element may only sit on the surfaces it lists.

## The platform ladder (#236)

Each element becomes, on each platform, the first step that meets the contrast rules:

{ladder}

Each platform keeps its own shape and behaviour; only colors and tokens are shared. A platform at `own-style` or
`own-control` is checked on a device with the screen reader, a keyboard and Reduce Motion before the element counts
as finished.

## Elements

- An **element** is one finished piece of the design system that the apps show: a button, a switch, a calendar.
  Apps use elements; they never draw their own.
- A **part** is one drawn piece of an element with its own color: track, knob, label, edge, fill.
- A **state** is how an element looks at a moment: rest, hover, pressed, selected (or on), disabled, focused. A
  variant is a different style of the same element, such as primary or quiet.
- An **element token** is a named color for one part of one element in one state, such as `switch-track-off`. It
  points to one shared color token, so one element can change without touching the others.
- A **selection mark** is the sign, besides color, that an element is selected or on.

Each element's card shows its states in the light theme with a dark row, and its guidelines list its parts, element
tokens, states, variants, each platform's step and control, what the screen reader says and its contrast.

{chr(10).join(element_list)}

## Changing an element

The repository is the truth; this design system is a view of it. To change an element, open a pull request in the
repository that changes `design/elements/<id>.json` (and its drawing in `tools/elements/draw/<id>.py`, or a token in
`design/tokens`), with the contrast test passing. A change to how an element looks or behaves waits for the owner's
approval. After the merge the design system is made again from the repository and published here. Edits made on
this page are overwritten by the next publish.

## Source

Made from commit [`{stamp[:8]}`]({b.REPO}/commit/{stamp}) of {b.REPO} by `tools/elements/design_system.py`.
"""


# ---------------------------------------------------------------- components


def contrast_summary(element: dict, tokens) -> str:
    rs = m.results(element, tokens)
    measured = [r for r in rs if r.need is not None]
    bad = [r for r in measured if r.status == "fail"]
    lines = []
    if bad:
        lines.append(f"{len(bad)} of {len(measured)} measured pairs are under the minimum:")
        lines += [f"- {m.THEME_NAMES[r.theme]}, {r.state}, {r.part}: `{r.token}` on `{r.against_semantic}` is "
                  f"{r.ratio:.2f}:1, needs {r.need:g}:1." for r in bad]
    else:
        lines.append(f"All {len(measured)} measured pairs meet the minimum in all six themes "
                     f"({len(element['checks'])} checks, each against every surface and theme).")
    lines += ["", "| Theme | Lowest text or icon | Lowest part, disabled or focus |", "|---|---|---|"]
    for t in m.THEMES:
        text = [r.ratio for r in measured if r.theme == t and r.kind == "text"]
        part = [r.ratio for r in measured if r.theme == t and r.kind in ("part", "disabled", "focus")]
        lines.append(f"| {m.THEME_NAMES[t]} | {f'{min(text):.2f}:1' if text else '–'} | "
                     f"{f'{min(part):.2f}:1' if part else '–'} |")
    return "\n".join(lines)


def component_readme(element: dict, tokens, stamp: str) -> str:
    light, dark = tokens["light"], tokens["dark"]
    parts = "\n".join(f"- **{k}**: {v}" for k, v in element["parts"].items())
    toks = "\n".join(f"| `{k}` | `{v}` | `{b.hexa(light[v])}` | `{b.hexa(dark[v])}` |"
                     for k, v in element["tokens"].items())
    states = "\n".join(f"| `{s['key']}` | {cell(s['label'])} | {s['kind']} |" for s in element["states"])
    variants = "\n".join(f"- **{v['name']}**: {v['use']}" for v in element["variants"]) or "None."
    plats = "\n".join(
        f"| {m.PLATFORM_NAMES[p['platform']]} | {cell(m.LADDER[p['step']])} | {cell(p['control'])} | "
        f"{cell(p['colors'])} | {cell(p.get('behaviour', ''))} |" for p in element["platforms"])
    reader = "\n".join(f"- **{m.PLATFORM_NAMES[r['platform']]}**: {r['says']}" for r in element["reader"])
    icons = element.get("icons") or []
    icon_line = f"\n\nIcons: {', '.join(f'`{i}`' for i in icons)} (from `design/icons`)." if icons else ""
    sources = "\n".join(f"- {s}" for s in element["sources"])
    target = element.get("touch_target", "44 pt on iPad and iPhone, 48 dp on Android, 48 vp on HarmonyOS; 56 in "
                                         "e-ink mode.")
    return f"""# {element['name']}

{element['purpose']}

Group {element['group']}, {m.GROUPS[element['group']]}. Allowed on: {', '.join(f'`{s}`' for s in element['surfaces'])};
it may not be placed on any other surface. Touch target: {target}

## Parts

{parts}{icon_line}

## Element tokens

Each element token points to one shared color token. No opacity.

| Element token | Shared token | Light | Dark |
|---|---|---|---|
{toks}

## States

| Key | State | Kind |
|---|---|---|
{states}

## Variants

{variants}

## Each platform

| Platform | Step | Control | Colors | Behaviour |
|---|---|---|---|---|
{plats}

## Screen reader

{reader}

## Arabic, large text and motion

- **Arabic**: {element['rtl']}
- **Large text**: {element['large_text']}
- **Motion**: {element['motion']}

## Contrast

{contrast_summary(element, tokens)}

## Built from

{sources}

The repository is the truth: `design/elements/{element['id']}.json`, drawn by
`tools/elements/draw/{element['id'].replace('-', '_')}.py`, made from commit `{stamp[:8]}`. Change it with a pull
request there.
"""


PREVIEW_CSS = """
:root{--ui:-apple-system,BlinkMacSystemFont,"SF Pro Text","Segoe UI",Roboto,"IBM Plex Sans Arabic",sans-serif;
--word:Literata,Georgia,serif;--mono:ui-monospace,"SF Mono","IBM Plex Mono",Menlo,monospace;
--spring:cubic-bezier(0.25,1.1,0.4,1)}
*{box-sizing:border-box}
html,body{margin:0}
body{font:15px/1.5 var(--ui);background:var(--surface);color:var(--on-surface);padding:12px}
.ds{display:grid;gap:10px}
.ds .row{font-size:12px;font-weight:600;letter-spacing:.04em;text-transform:uppercase;color:var(--on-surface-muted)}
.ds .grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(var(--min,220px),1fr));gap:10px}
.stage{border-radius:12px;padding:12px;display:grid;gap:8px;min-width:0;align-content:start;
background:var(--c-surface);color:var(--c-on-surface);box-shadow:0 0 0 1px var(--c-outline)}
.stage.on-surface-raised{background:var(--c-surface-raised)}.stage.on-surface-sunken{background:var(--c-surface-sunken)}
.stage .cap{font-size:11px;letter-spacing:.04em;text-transform:uppercase;color:var(--c-on-surface-muted);font-weight:600}
.stage .show{display:flex;flex-wrap:wrap;gap:12px;align-items:center;min-height:44px}
"""
WIDE = {"calendar": 300, "dialog": 300, "composer": 320, "font-picker": 280, "choice-card": 260,
        "date-quick-picks": 280, "text-field": 260, "search-field": 260}


def theme_vars(element: dict, tokens, theme: str) -> str:
    colors = tokens[theme]
    decl = [f"--c-{k}:{b.hexa(v)}" for k, v in colors.items()]
    decl += [f"--e-{k}:{b.hexa(colors[v])}" for k, v in element["tokens"].items()]
    return f".t-{theme}{{{';'.join(decl)}}}"


def preview(element: dict, tokens) -> str:
    d = b.drawer(element)
    states = element["states"]
    keys = [s["key"] for s in states]
    rest = next(s["key"] for s in states if s["kind"] == "rest")
    main = element.get("main_state", next((s["key"] for s in states if s["kind"] == "selected"), rest))
    disabled = next((s["key"] for s in states if s["kind"] == "disabled"), None)
    labels = {s["key"]: s["label"] for s in states}
    light = "".join(b.stage(element, d, s["key"], "light", cap=s["label"]) for s in states)
    extra = [(k, cap) for k, cap in getattr(d, "VARIANT_STATES", []) if k not in keys]
    variants = "".join(b.stage(element, d, k, "light", cap=cap) for k, cap in extra)
    dark_keys = list(dict.fromkeys(k for k in (rest, main, disabled) if k))
    dark = "".join(b.stage(element, d, k, "dark", cap=labels[k]) for k in dark_keys)
    min_w = WIDE.get(element["id"], 200)
    n_rows = math.ceil(len(states) / 3) + (math.ceil(len(extra) / 3) if extra else 0) + 1
    height = min(4000, 60 + n_rows * (150 if min_w > 240 else 104))
    group = m.GROUPS[element["group"]]
    body = (f'<div class="ds" style="--min:{min_w}px"><div class="row">Light</div><div class="grid">{light}</div>'
            + (f'<div class="row">Variants</div><div class="grid">{variants}</div>' if extra else "")
            + f'<div class="row">Dark</div><div class="grid">{dark}</div></div>')
    css = PREVIEW_CSS + getattr(d, "CSS", "") + "\n" + theme_vars(element, tokens, "light") + "\n" + \
        theme_vars(element, tokens, "dark")
    return (f'<!-- @dsCard group="{esc(group)}" height={height} -->\n<!doctype html>\n<html lang="en">\n<head>\n'
            f'<meta charset="utf-8">\n<title>{esc(element["name"])}</title>\n'
            f'<link rel="stylesheet" href="{esc(FONTS_LINK)}">\n<style>{css}</style>\n</head>\n<body>\n{body}\n'
            "</body>\n</html>\n")


# ---------------------------------------------------------------- the cover


def cover() -> str:
    dots = []
    for col in range(6):
        for row in range(7):
            dots.append(f'<circle class="dot" cx="{24 + col * 32}" cy="{80 + row * 32}" r="2"/>')
    return f"""<!-- @dsCard height=288 -->
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{TITLE}</title>
<link rel="stylesheet" href="{esc(FONTS_LINK)}">
<style>
  html, body {{ margin:0; height:100%; }}
  body {{ background:var(--surface); color:var(--on-surface); font-family:var(--font-ui); overflow:hidden; }}
  .cover {{ position:relative; height:288px; overflow:hidden; }}
  .art {{ position:absolute; top:0; left:480px; width:480px; height:288px; overflow:hidden; }}
  .art svg {{ display:block; width:480px; height:288px; }}
  .tint {{ fill:var(--accent-container); rx:var(--radius-l); }}
  .arch {{ fill:var(--accent); rx:var(--space-12); }}
  .deep {{ fill:var(--on-surface); rx:var(--radius-l); }}
  .hl {{ fill:var(--hl-yellow); rx:var(--radius-s); }}
  .dot {{ fill:var(--accent); }}
  .words {{ position:absolute; left:var(--space-6); bottom:var(--space-6); max-width:440px; }}
  .name {{ margin:0; font-family:var(--font-read); font-size:96px; line-height:.95; font-weight:600;
          letter-spacing:-.01em; color:var(--on-surface); }}
  .tag {{ margin:var(--space-2) 0 0 4px; font-size:14px; line-height:20px; color:var(--on-surface-muted); }}
</style>
</head>
<body>
<div class="cover">
<div class="art" aria-hidden="true">
<svg viewBox="0 0 480 288" width="480" height="288">
<!--
  blocks      accent-container 208 by 240 (the page), accent 96 wide and bled off the bottom (the arch: the selection
              colour and the mark's petrol), on-surface 160 by 184 bled off the top and right, hl-yellow 144 by 32
              (the highlighter of the mark's door, once): about 38% of 960 by 288
  arrangement one tall arch with a page beside it and a dark block above a highlighter stroke, bottoms on the edge
  pattern     a dot grid, from the onboarding and empty states' dot-grid motif and the dotted page template: 42 dots
              in accent on the page block at a space-8 pitch
  scales      gutters space-4; pitch space-8; corners radius-l, radius-s; the arch rx space-12 (half its 96 width)
-->
<rect class="tint" x="0" y="48" width="208" height="256" rx="16"/>
{chr(10).join(dots)}
<rect class="arch" x="224" y="24" width="96" height="300" rx="48"/>
<rect class="deep" x="336" y="-16" width="160" height="200" rx="16"/>
<rect class="hl" x="336" y="200" width="160" height="32" rx="6"/>
</svg>
</div>
<div class="words">
<h1 class="name">{TITLE}</h1>
<p class="tag">{TAGLINE}</p>
</div>
</div>
</body>
</html>
"""


# ---------------------------------------------------------------- the index


def index(stamp: str, now: str, keep: dict | None) -> dict:
    data = dict(keep) if keep else {
        "v": 3, "layout": "files", "createdOnFiles": {"v": 1, "at": now},
        "sections": {}, "groups": [], "assetGroups": {}, "blobs": {},
        "docs": {"readme": "project/README.md", "sections": []},
    }
    if "createdOnFiles" not in data and "convertedFrom" not in data:
        raise SystemExit("error: the published index has no createdOnFiles or convertedFrom marker")
    data.update({
        "title": TITLE,
        "namespace": TITLE,
        "libraries": [],
        "lastChange": {"by": OWNER, "at": now, "via": "repository",
                       "note": f"Made from commit {stamp[:8]} by tools/elements/design_system.py"},
    })
    return data


# ---------------------------------------------------------------- main


def write_all(out: Path, stamp: str, keep: dict | None) -> list[str]:
    tokens = m.load_tokens()
    elements = sorted(m.load_elements(), key=lambda e: (e["group"], e.get("order", 99), e["id"]))
    problems = [p for e in elements for p in m.validate(e, tokens)]
    if problems:
        raise m.ElementError("; ".join(problems))
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    files: dict[str, str] = {
        "tokens.json": json.dumps(tokens_json(stamp), ensure_ascii=False, indent=2) + "\n",
        "README.md": readme(elements, tokens, stamp),
    }
    for e in elements:
        name = pascal(e["id"])
        files[f"components/{name}/README.md"] = component_readme(e, tokens, stamp)
        files[f"components/{name}/preview.html"] = preview(e, tokens)
    files["components/Cover/preview.html"] = cover()
    files["design-system.json"] = json.dumps(index(stamp, now, keep), ensure_ascii=False, indent=2) + "\n"
    project = out / "project"
    if project.exists():
        shutil.rmtree(project)
    for path, text in files.items():
        p = project / path
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding="utf-8")
    return list(files)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--out", type=Path, required=True, help="folder to write project/ into")
    ap.add_argument("--stamp", help="the commit it is made from (default: HEAD)")
    ap.add_argument("--index", type=Path, help="the published project/design-system.json, to keep its keys")
    a = ap.parse_args()
    stamp = a.stamp or git_head()
    if not re.fullmatch(r"[0-9a-f]{7,40}", stamp):
        print(f"error: --stamp must be a commit sha, got {stamp!r}", file=sys.stderr)
        return 2
    keep = json.loads(a.index.read_text(encoding="utf-8")) if a.index else None
    try:
        paths = write_all(a.out, stamp, keep)
    except m.ElementError as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    others = sorted(p for p in paths if p != "design-system.json")
    print(f"wrote {len(paths)} files to {a.out / 'project'}")
    print("publish: file_path = project/design-system.json (last), files =")
    print(json.dumps({f"project/{p}": f"project/{p}" for p in others}, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
