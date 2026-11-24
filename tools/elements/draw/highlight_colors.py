# SPDX-License-Identifier: GPL-3.0-or-later
"""Highlight colors: the five named highlight colors with a check on the current one (decision 2)."""

from ._common import classes, esc

AR = {
    "Color": "اللون",
    "Yellow": "أصفر",
    "Green": "أخضر",
    "Pink": "وردي",
    "Blue": "أزرق",
    "Orange": "برتقالي",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# The swatches are stored colors, not theme colors: hl-yellow, hl-green, hl-pink and hl-blue from
# design/tokens/ink.json, and Orange from decision 2 and P1 (#ffb766, not yet in ink.json). They look the same in
# every theme, so they are content, like the ink in the Edit bar's drawing; the edge (an element token) carries 3:1.
COLORS = [("Yellow", "#ffe14d"), ("Green", "#9be67a"), ("Pink", "#ff9ccb"), ("Blue", "#8ccbff"), ("Orange", "#ffb766")]

CHECK = '<svg class="hlc-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'

CSS = """
.hlc{display:grid;width:100%;max-width:300px;font-family:var(--ui)}
.hlc .gl{padding:0 12px 6px;font:500 calc(var(--fs,17px)*.72)/1.3 var(--ui);letter-spacing:.03em;text-transform:var(--gcase,uppercase);
color:var(--e-highlight-colors-label)}
.hlc .rw{position:relative;display:flex;align-items:center;gap:12px;min-height:var(--rh);padding:6px 12px;border-radius:var(--ir);
font-size:calc(var(--fs,17px)*.94);line-height:1.25;color:var(--e-highlight-colors-name);cursor:pointer}
.hlc .rw .sw{flex:none;width:var(--sw);height:var(--sw);border-radius:var(--sr);box-shadow:inset 0 0 0 1px var(--e-highlight-colors-edge)}
.hlc.line .rw .sw{background:none!important;box-shadow:none;display:grid;place-items:center}
.hlc.line .rw .sw i{display:block;width:100%;height:4px;border-radius:2px;box-shadow:0 0 0 1px var(--e-highlight-colors-edge)}
.hlc .rw .nm{flex:1;min-width:0}
.hlc .rw .ck{flex:none;width:22px;height:22px;color:var(--e-highlight-colors-check);visibility:hidden}
.hlc .rw.sel .ck{visibility:visible}
.hlc .rw.sel .nm{font-weight:600}
.hlc .hlc-i{width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}
.hlc .rw.hover,.hlc .rw.pressed{background:var(--e-highlight-colors-highlight)}
.hlc .rw.pressed{transform:scale(.98)}
.hlc .rw.focused{outline:2px solid var(--e-highlight-colors-focus);outline-offset:-2px}
.hlc.dis .gl,.hlc.dis .rw,.hlc.dis .rw .ck{color:var(--e-highlight-colors-disabled);cursor:default}
.hlc.dis .rw .sw{box-shadow:inset 0 0 0 1px var(--e-highlight-colors-disabled)}
/* iPad and iPhone: 44 pt rows in the editor's list, rounded-square swatches, the checkmark at the trailing end. */
.hlc.p-apple{--rh:44px;--ir:10px;--sw:22px;--sr:6px}
/* Android: Material 3 list items, 48 dp, round swatches, group label in sentence case. */
.hlc.p-android{--rh:48px;--ir:12px;--sw:24px;--sr:50%;--gcase:none}
/* HarmonyOS: 48 vp list rows, round swatches, the HDS check. */
.hlc.p-harmony{--rh:48px;--ir:12px;--sw:24px;--sr:50%;--gcase:none}
"""

VARIANT_STATES = [("v-line", "Underline chosen: the colors apply to the line")]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    chosen = "Blue" if state == "selected" else "Yellow"
    dis = state == "disabled"
    rows = []
    for name, color in COLORS:
        sel = name == chosen
        t = name == "Green"
        cls = classes("rw", sel and "sel", t and state == "hover" and "hover", t and state == "pressed" and "pressed",
                      t and state == "focused" and "focused")
        press = " data-press" if t else ""
        tog = ' data-toggle="sel"' if name in ("Yellow", "Green") and state == "rest" else ""
        dd = ' aria-disabled="true"' if dis else ""
        swatch = (f'<span class="sw"><i style="background:{color}"></i></span>' if state == "v-line"
                  else f'<span class="sw" style="background:{color}"></span>')
        rows.append(f'<span class="{cls}" role="radio" aria-checked="{str(sel).lower()}"{dd}{press}{tog}>{swatch}'
                    f'<span class="nm">{ar(name, rtl)}</span><span class="ck">{CHECK}</span></span>')
    return (f'<div class="{classes("hlc", f"p-{platform}", dis and "dis", state == "v-line" and "line")}" role="radiogroup" '
            f'aria-label="{ar("Color", rtl)}"><div class="gl">{ar("Color", rtl)}</div>{"".join(rows)}</div>')
