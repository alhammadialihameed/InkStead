# SPDX-License-Identifier: GPL-3.0-or-later
"""Finger chip: while a finger is held on the page, a pill above it names what the pen does now (chip A1)."""

from ._common import classes, esc

AR = {
    "Fill": "تعبئة",
    "Straight line": "خط مستقيم",
    "Add to selection": "إضافة إلى التحديد",
    "Other eraser": "الممحاة الأخرى",
    "Held finger": "إصبع مثبّت",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons: lasso, eraser. Drawn here (missing from design/icons), 24 by 24, stroke 1.75: fill (bucket),
# straight line.
ICON = {
    "fill": "M5 11l6-6 8 8-6 6a2 2 0 0 1-2.8 0L5 13.8a2 2 0 0 1 0-2.8z M5 12h13.5 M20 16.5s1.5 1.7 1.5 2.8a1.5 1.5 0 0 1-3 0c0-1.1 1.5-2.8 1.5-2.8z",
    "line": "M4.5 19.5l15-15 M4.5 19.5h.01 M19.5 4.5h.01",
    "lasso": ("M12 4.5c4.4 0 8 2.1 8 4.7s-3.6 4.6-8 4.6-8-2-8-4.6 3.6-4.7 8-4.7z M7.4 13.1c-1 .6-1.5 1.5-1.2 2.4.5 1.6 2.6 "
              "1.9 3.2 3.5.3.7.1 1.4-.4 2"),
    "eraser": ("M8.5 19.5L3.9 14.9a1.5 1.5 0 0 1 0-2.1l8.9-8.9a1.5 1.5 0 0 1 2.1 0l5.2 5.2a1.5 1.5 0 0 1 0 2.1L12 19.5z "
               "M8.2 8.6l7.2 7.2 M12 19.5h8"),
}
STATE = {
    "rest": ("fill", "Fill"),
    "line": ("line", "Straight line"),
    "add": ("lasso", "Add to selection"),
    "eraser": ("eraser", "Other eraser"),
    "pressed": ("fill", "Fill"),
}

CSS = """
.fcw{position:relative;display:grid;justify-items:center;align-content:end;gap:6px;width:100%;max-width:440px;min-height:200px;
padding:20px 16px 18px;border-radius:12px;background:var(--c-page);overflow:hidden;font-size:var(--fs,15px)}
.fcw svg.ink{position:absolute;left:14px;top:12px;width:150px;height:68px}
.fcw svg.ink path{fill:none;stroke:var(--c-ink-black);stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.fcw svg.ink .hl{fill:var(--c-hl-yellow);stroke:none}
.fcc{position:relative;display:inline-flex;align-items:center;gap:6px;min-height:30px;padding:4px 12px 4px 9px;border-radius:var(--cr);
background:var(--e-finger-chip-pill);color:var(--e-finger-chip-label);font:600 calc(var(--fs,15px)*.87)/1.2 var(--ui);
box-shadow:0 0 0 1.5px var(--e-finger-chip-halo),0 4px 12px rgba(0,0,0,.18);transition:opacity .12s ease-out,transform .12s ease-out}
.fcc svg{width:17px;height:17px;flex:none;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.fcc.out{opacity:0;transform:translateY(4px)}
.fcc.pressed{transform:scale(.95)}
.fcc.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-finger-chip-label);opacity:.16}
.fcf{width:var(--fr);height:var(--fr);border-radius:999px;box-shadow:inset 0 0 0 2px var(--e-finger-chip-ring),
0 0 0 2px var(--e-finger-chip-halo),inset 0 0 0 4px var(--e-finger-chip-halo)}
.fcw.edge{justify-items:end}
/* iPad and iPhone: a capsule 30 pt high just above the finger, a 44 pt ring. */
.fcw.p-apple{--cr:999px;--fr:44px}
/* Android: 8 dp corners as Material 3 assist chips, 32 dp high, a 48 dp ring. */
.fcw.p-android{--cr:8px;--fr:48px}
/* HarmonyOS: a capsule as HDS tags, a 48 vp ring. */
.fcw.p-harmony{--cr:999px;--fr:48px}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    icon, label = STATE.get(state, STATE["rest"])
    ink = ('<svg class="ink" viewBox="0 0 150 68" aria-hidden="true">'
           '<path class="hl" d="M14 34C34 8 92 8 112 34 92 60 34 60 14 34z"/>'
           '<path d="M14 34C34 8 92 8 112 34 92 60 34 60 14 34z M112 34l24-18v36z M36 28h.01"/></svg>')
    tog = ' data-toggle="out"' if state == "rest" else ""
    chip = classes("fcc", state == "pressed" and "pressed")
    svg = f'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="{ICON[icon]}"/></svg>'
    return (f'<div class="{classes("fcw", f"p-{platform}", state == "eraser" and "edge")}">{ink}'
            f'<span class="{chip}" role="status"{tog} data-press>{svg}{ar(label, rtl)}</span>'
            f'<span class="fcf" role="img" aria-label="{ar("Held finger", rtl)}"></span></div>')


VARIANT_STATES = [
    ("rest", "Highlighter: Fill"),
    ("line", "Pen: Straight line"),
    ("add", "Lasso: Add to selection"),
    ("eraser", "Eraser near the edge: moved inward"),
]
