# SPDX-License-Identifier: GPL-3.0-or-later
"""Shape picker: the shape panel in three groups (M12), its style row and hint; the polyline and the pie on the page."""

from ._common import classes, esc

AR = {
    "Shapes": "الأشكال",
    "Lines and curves": "خطوط ومنحنيات",
    "Marks": "علامات",
    "Fill": "تعبئة",
    "Dashed": "متقطع",
    "Arrow ends": "رؤوس الأسهم",
    "Or draw a shape and hold still": "أو ارسم شكلًا وتوقف لحظة",
    "Done": "تم",
    "25 %": "٢٥ ٪",
    "Rectangle": "مستطيل", "Circle": "دائرة", "Triangle": "مثلث", "Diamond": "معيّن", "Pentagon": "مخمّس",
    "Hexagon": "مسدّس", "Star": "نجمة", "Heart": "قلب", "Line": "خط", "Arrow": "سهم", "Double arrow": "سهم مزدوج",
    "Polyline": "خط متعدد", "Freeform polygon": "مضلّع حر", "Curve": "منحنى", "Arc": "قوس", "Sine wave": "موجة جيبية",
    "Pie": "قطاع دائري", "Curly brace": "قوس معقوف", "Callout": "تعليق توضيحي", "Speech bubble": "فقاعة كلام",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons: none fit; the shape glyphs are drawn here, 24 by 24, stroke 1.75.
GLYPH = {
    "Rectangle": "M4 6h16v12H4z",
    "Circle": "M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16z",
    "Triangle": "M12 4.5l8.5 15h-17z",
    "Diamond": "M12 3.5l8.5 8.5-8.5 8.5-8.5-8.5z",
    "Pentagon": "M12 3.5l8.5 6.2-3.2 10H6.7l-3.2-10z",
    "Hexagon": "M7.5 4.5h9L21 12l-4.5 7.5h-9L3 12z",
    "Star": "M12 3.5l2.6 5.6 6 .7-4.5 4.1 1.2 6L12 17l-5.3 2.9 1.2-6-4.5-4.1 6-.7z",
    "Heart": "M12 19.5s-7.5-4.6-7.5-10A4.2 4.2 0 0 1 12 7.1a4.2 4.2 0 0 1 7.5 2.4c0 5.4-7.5 10-7.5 10z",
    "Line": "M5 19L19 5",
    "Arrow": "M5 19L19 5 M10.5 5H19v8.5",
    "Double arrow": "M5 19L19 5 M10.5 5H19v8.5 M13.5 19H5v-8.5",
    "Polyline": "M4 18l5-9 5 6 6-10",
    "Freeform polygon": "M5 17.5l2-10.5 7-3 6 7.5-4 7.5z",
    "Curve": "M4 17c4-13 9 5 16-10",
    "Arc": "M4 18A10 10 0 0 1 20 9",
    "Sine wave": "M3 12c2-5.5 4-5.5 6 0s4 5.5 6 0 4-5.5 6 0",
    "Pie": "M11 5a8 8 0 1 0 8 8h-8z M14 3v7h7a7 7 0 0 0-7-7z",
    "Curly brace": ("M9.5 4C7.5 4 7.5 5.5 7.5 7v2c0 1.5-1 3-2.5 3 1.5 0 2.5 1.5 2.5 3v2c0 1.5 0 3 2 3 "
                    "M14.5 4c2 0 2 1.5 2 3v2c0 1.5 1 3 2.5 3-1.5 0-2.5 1.5-2.5 3v2c0 1.5 0 3-2 3"),
    "Callout": "M4 5h16v10h-9l-4 4v-4H4z",
    "Speech bubble": ("M12 5c4.7 0 8 2.6 8 6s-3.3 6-8 6c-1 0-2-.1-2.8-.4L5 18.5l1.2-3.2C4.8 14.2 4 12.7 4 11"
                      "c0-3.4 3.3-6 8-6z"),
}

GROUPS = [
    ("Shapes", ["Rectangle", "Circle", "Triangle", "Diamond", "Pentagon", "Hexagon", "Star", "Heart"]),
    ("Lines and curves", ["Line", "Arrow", "Double arrow", "Polyline", "Freeform polygon", "Curve", "Arc", "Sine wave"]),
    ("Marks", ["Pie", "Curly brace", "Callout", "Speech bubble"]),
]


def glyph(name: str) -> str:
    return f'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="{GLYPH[name]}"/></svg>'


CSS = """
.shpw{display:grid;justify-items:center;gap:12px;width:100%;max-width:440px;padding:16px 12px;border-radius:12px;
background:var(--c-page);font-size:var(--fs,15px)}
.shpp{display:grid;gap:6px;width:calc(var(--ts)*4 + 32px);max-width:100%;padding:10px;border-radius:var(--pr);background:var(--e-shape-picker-panel);
box-shadow:inset 0 0 0 1px var(--e-shape-picker-edge),0 10px 30px rgba(0,0,0,.18)}
.shpp .gl{padding:6px 4px 2px;font:600 calc(var(--fs,15px)*.8)/1.3 var(--ui);color:var(--e-shape-picker-label)}
.shpp .g{display:grid;grid-template-columns:repeat(4,var(--ts));gap:4px}
.shpt{position:relative;width:var(--ts);height:var(--ts);display:grid;place-items:center;border-radius:var(--tr);
color:var(--e-shape-picker-icon);cursor:pointer;transition:transform .12s ease-out,background .2s var(--spring)}
.shpt svg{width:24px;height:24px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.shpt.hover,.shpt.pressed{background:var(--e-shape-picker-hover)}
.shpt.pressed{transform:scale(.94)}
.shpt.sel{background:var(--e-shape-picker-selected);color:var(--e-shape-picker-selected-icon);
box-shadow:inset 0 0 0 1.5px var(--e-shape-picker-selected-edge)}
.shpt.focused{outline:2px solid var(--e-shape-picker-focus);outline-offset:2px}
.shpp .sty{display:flex;flex-wrap:wrap;gap:6px;padding:8px 2px 2px;border-top:1px solid var(--e-shape-picker-edge);margin-top:4px}
.shpo{display:inline-flex;align-items:center;gap:6px;min-height:36px;padding:0 12px;border-radius:var(--or);
font:500 calc(var(--fs,15px)*.87)/1.2 var(--ui);color:var(--e-shape-picker-icon);box-shadow:inset 0 0 0 1px var(--e-shape-picker-option-edge)}
.shpo svg{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.shpo.off{color:var(--e-shape-picker-disabled);box-shadow:inset 0 0 0 1px var(--e-shape-picker-disabled)}
.shpp .hint{padding:4px 4px 2px;font-size:calc(var(--fs,15px)*.8);line-height:1.35;color:var(--e-shape-picker-label)}
.shpg{display:block;width:240px;height:140px;overflow:visible}
.shpg .ink{fill:none;stroke:var(--c-ink-blue);stroke-width:2.4;stroke-linecap:round;stroke-linejoin:round}
.shpg .inkf{fill:var(--c-hl-yellow);stroke:var(--c-ink-blue);stroke-width:2.4;stroke-linejoin:round}
.shpg .halo{fill:none;stroke:var(--e-shape-picker-halo);stroke-width:4;stroke-linecap:round}
.shpg .dash{fill:none;stroke:var(--e-shape-picker-line);stroke-width:1.75;stroke-dasharray:6 4;stroke-linecap:round}
.shpg .pt{fill:var(--e-shape-picker-handle);stroke:var(--e-shape-picker-line);stroke-width:1.5}
.shpg .act{fill:var(--e-shape-picker-line);stroke:var(--e-shape-picker-halo);stroke-width:1.5}
.shpc{display:inline-flex;align-items:center;min-height:26px;padding:3px 11px;border-radius:var(--cr);background:var(--e-shape-picker-chip);
color:var(--e-shape-picker-chip-label);font:600 calc(var(--fs,15px)*.84)/1.2 var(--ui);font-variant-numeric:tabular-nums;
box-shadow:0 0 0 1.5px var(--e-shape-picker-halo)}
/* iPad and iPhone (iOS 26): a popover from Shapes in the title bar, 44 pt tiles, 20 pt corners. */
.shpw.p-apple{--pr:20px;--ts:44px;--tr:10px;--or:999px;--cr:999px}
/* Android: a Material 3 popup with 16 dp corners, 48 dp tiles, 8 dp chips. */
.shpw.p-android{--pr:16px;--ts:48px;--tr:12px;--or:8px;--cr:8px}
/* HarmonyOS: an HDS popup with 20 vp corners, 44 vp tiles, capsule options. */
.shpw.p-harmony{--pr:20px;--ts:44px;--tr:12px;--or:999px;--cr:999px}
"""

ICON_FILL = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 5h14v14H5z M5 13l8-8 M5 19l14-14 M11 19l8-8"/></svg>'
ICON_DASH = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 12h4 M10 12h4 M17 12h4"/></svg>'
ICON_ARROW = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 12h15 M14 7l5 5-5 5"/></svg>'


def panel(state: str, rtl: bool) -> str:
    chosen = {"selected": "Pie", "disabled": "Rectangle"}.get(state, "Line")
    groups = []
    for label, names in GROUPS:
        tiles = []
        for n in names:
            sel = n == chosen
            cls = classes("shpt", sel and "sel", state == "hover" and n == "Circle" and "hover",
                          state == "pressed" and n == "Pie" and "pressed", state == "focused" and n == "Curve" and "focused")
            tog = ' data-toggle="sel"' if state == "rest" and n in ("Line", "Arrow") else ""
            press = " data-press" if n == "Arrow" else ""
            tiles.append(f'<span class="{cls}" role="radio" aria-checked="{str(sel).lower()}" aria-label="{ar(n, rtl)}"'
                         f'{tog}{press}>{glyph(n)}</span>')
        groups.append(f'<div class="gl">{ar(label, rtl)}</div><div class="g" role="radiogroup" '
                      f'aria-label="{ar(label, rtl)}">{"".join(tiles)}</div>')
    closed = chosen != "Line"
    dis = ' aria-disabled="true"' if closed else ""
    arrows = (f'<span class="{classes("shpo", closed and "off")}" role="switch" aria-checked="false"{dis}>'
              f'{ICON_ARROW}{ar("Arrow ends", rtl)}</span>')
    style = (f'<div class="sty"><span class="shpo" role="switch" aria-checked="false">{ICON_FILL}{ar("Fill", rtl)}</span>'
             f'<span class="shpo" role="switch" aria-checked="false">{ICON_DASH}{ar("Dashed", rtl)}</span>{arrows}</div>')
    return (f'<div class="shpp" role="dialog" aria-label="{ar("Shapes", rtl)}">{"".join(groups)}{style}'
            f'<div class="hint">{ar("Or draw a shape and hold still", rtl)}</div></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    wrap = classes("shpw", f"p-{platform}")
    if state == "v-polyline":
        pts = [(20, 110), (70, 40), (130, 90), (170, 30)]
        poly = "M" + " L".join(f"{x} {y}" for x, y in pts)
        dots = "".join(f'<circle class="pt" cx="{x}" cy="{y}" r="5.5"/>' for x, y in pts)
        return (f'<div class="{wrap}"><svg class="shpg" viewBox="0 0 240 140" aria-label="{ar("Polyline", rtl)}">'
                f'<path class="ink" d="{poly}"/><path class="halo" d="M170 30 L220 104"/><path class="dash" d="M170 30 L220 104"/>'
                f'{dots}<circle class="act" cx="220" cy="104" r="6"/></svg>'
                f'<span class="shpc" role="button">{ar("Done", rtl)}</span></div>')
    if state == "v-pie":
        return (f'<div class="{wrap}"><svg class="shpg" viewBox="0 0 240 140" aria-label="{ar("Pie", rtl)}">'
                f'<path class="inkf" d="M120 70 L120 14 A56 56 0 0 0 64 70 Z"/><circle class="ink" cx="120" cy="70" r="56"/>'
                f'<path class="ink" d="M64 70 L120 70 L120 14"/>'
                f'<circle class="act" cx="64" cy="70" r="7"/></svg><span class="shpc" role="status">{ar("25 %", rtl)}</span></div>')
    return f'<div class="{wrap}">{panel(state, rtl)}</div>'


VARIANT_STATES = [
    ("rest", "Shape panel in three groups"),
    ("v-polyline", "Polyline: drawing (M12)"),
    ("v-pie", "Pie with its angle chip (M12)"),
]
