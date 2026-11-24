# SPDX-License-Identifier: GPL-3.0-or-later
"""Swatch: one pen or highlighter color you can pick, round for pens and square for highlighters."""

from ._common import classes, esc

AR = {
    "Black": "أسود", "Blue": "أزرق", "Red": "أحمر", "Green": "أخضر", "White": "أبيض",
    "Yellow": "أصفر", "Pink": "وردي", "Light blue": "أزرق فاتح",
    "Pen colors": "ألوان القلم", "Highlighter colors": "ألوان القلم الفسفوري",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PENS = [("Black", "ink-black"), ("Blue", "ink-blue"), ("Red", "ink-red"), ("Green", "ink-green"), ("White", "ink-white")]
HIGHLIGHTERS = [("Yellow", "hl-yellow"), ("Green", "hl-green"), ("Pink", "hl-pink"), ("Light blue", "hl-blue")]

CSS = """
.swr{display:flex;flex-wrap:wrap;align-items:center;gap:var(--gap);padding:6px 10px;border-radius:16px;background:var(--c-surface-raised);
max-width:100%}
.swt{position:relative;display:grid;place-items:center;width:var(--t);height:var(--t);border-radius:999px;cursor:pointer;
transition:background .12s ease-out}
.swt .ink{display:block;width:var(--d);height:var(--d);border-radius:999px;box-shadow:inset 0 0 0 1px var(--e-swatch-ring);
outline:0 solid var(--e-swatch-selected);outline-offset:0;transition:outline-width .12s ease-out,outline-offset .12s ease-out,transform .3s var(--spring)}
.swt.sq .ink{border-radius:var(--sq)}
.swt.sel .ink{outline-width:2px;outline-offset:2px}
.swt.hover,.swt.pressed{background:var(--e-swatch-highlight)}
.swt.pressed .ink{transform:scale(.92)}
.swt.focused{outline:2px solid var(--e-swatch-focus);outline-offset:2px}
.swt.off{cursor:default}
.swt.off .ink{background:var(--e-swatch-empty)!important;box-shadow:inset 0 0 0 1px var(--e-swatch-disabled);
background-image:linear-gradient(135deg,transparent calc(50% - 1px),var(--e-swatch-disabled) calc(50% - 1px),var(--e-swatch-disabled) calc(50% + 1px),transparent calc(50% + 1px))!important}
/* iPad and iPhone: a 28 pt circle in a 44 pt target; highlighters a 28 pt square with 6 pt corners. */
.swr.p-apple{--t:44px;--d:28px;--sq:6px;--gap:2px}
/* Android: a 32 dp circle in a 48 dp target; the state layer fills the target. */
.swr.p-android{--t:48px;--d:32px;--sq:8px;--gap:0px}
/* HarmonyOS: a 24 vp circle in a 40 vp target, the press effect shrinks it. */
.swr.p-harmony{--t:40px;--d:24px;--sq:6px;--gap:6px}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    hl = state == "highlighters"
    colors = HIGHLIGHTERS if hl else PENS
    chosen = 1 if state == "selected" else 0
    dis = state == "disabled"
    items = []
    for i, (name, token) in enumerate(colors):
        subject = i == 1
        sel = i == chosen and not dis
        cls = classes("swt", hl and "sq", sel and "sel", dis and "off",
                      subject and state == "hover" and "hover", subject and state == "pressed" and "pressed",
                      subject and state == "focused" and "focused")
        flip = ' data-toggle="sel"' if i < 2 else ""
        press = " data-press" if subject else ""
        extra = ' aria-disabled="true"' if dis else ""
        items.append(f'<span class="{cls}" role="radio" aria-checked="{str(sel).lower()}" aria-label="{ar(name, rtl)}"'
                     f'{extra}{flip}{press}><span class="ink" style="background:var(--e-swatch-{token})"></span></span>')
    group = ar("Highlighter colors" if hl else "Pen colors", rtl)
    return (f'<div class="{classes("swr", f"p-{platform}")}" role="radiogroup" aria-label="{group}">'
            f'{"".join(items)}</div>')


VARIANT_STATES = [
    ("rest", "Round: pen colors, with white"),
    ("highlighters", "Square: highlighter colors"),
]
