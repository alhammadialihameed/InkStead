# SPDX-License-Identifier: GPL-3.0-or-later
"""Ruler: the ruler with its angle, the protractor, the set square and the exact angle field (#168)."""

import math

from ._common import classes, esc

AR = {
    "8°": "٨°", "15°": "١٥°", "60°": "٦٠°", "45°": "٤٥°", "6.2 cm": "٦٫٢ سم",
    "0": "٠", "1": "١", "2": "٢", "3": "٣", "4": "٤", "30": "٣٠", "90": "٩٠", "45": "٤٥", "60": "٦٠", "15": "١٥",
    "Ruler": "المسطرة", "Protractor": "المنقلة", "Set square": "المثلث القائم", "Angle": "الزاوية",
    "Close ruler": "إغلاق المسطرة", "Exact angle": "زاوية محددة", "Done": "تم",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.rlw{position:relative;display:grid;justify-items:center;gap:16px;width:100%;max-width:440px;padding:40px 12px 44px;
border-radius:12px;background:var(--c-page);overflow:hidden;font-size:var(--fs,15px)}
.rlg{position:relative;width:min(300px,100%);transform:rotate(-8deg);transition:transform .35s var(--spring);direction:ltr}
.rlg.snap{transform:rotate(-15deg)}
.rlb{position:relative;width:100%;height:58px;border-radius:var(--br);background:var(--e-ruler-body);
box-shadow:inset 0 0 0 1.5px var(--e-ruler-mark),0 6px 18px rgba(0,0,0,.14)}
.rlb .tk,.rlb .tk2,.rlb .tk3{position:absolute;top:0;left:14px;right:14px}
.rlb .tk{height:9px;background-image:repeating-linear-gradient(to right,var(--e-ruler-mark) 0 1px,transparent 1px 2.2%)}
.rlb .tk2{height:14px;background-image:repeating-linear-gradient(to right,var(--e-ruler-mark) 0 1px,transparent 1px 11%)}
.rlb .tk3{height:19px;background-image:repeating-linear-gradient(to right,var(--e-ruler-mark) 0 1.5px,transparent 1.5px 22%)}
.rlb .nums{position:absolute;top:21px;left:14px;right:14px;display:flex;font:600 11px/1 var(--ui);color:var(--e-ruler-mark);
font-variant-numeric:tabular-nums}
.rlb .nums b{flex:none;width:22%;margin-left:-3px;font-weight:600}
.rlb .x{position:absolute;bottom:5px;right:5px;display:grid;place-items:center;width:24px;height:24px;color:var(--e-ruler-mark)}
.rlb .x svg{width:16px;height:16px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round}
.rlc{display:inline-flex;align-items:center;gap:2px;min-height:26px;padding:3px 11px;border-radius:var(--cr);white-space:nowrap;
background:var(--e-ruler-chip);color:var(--e-ruler-chip-label);font:600 calc(var(--fs,15px)*.84)/1.2 var(--ui);font-variant-numeric:tabular-nums}
.rlb .rlc{position:absolute;left:50%;bottom:7px;transform:translateX(-50%)}
.rlc .a2{display:none}.snap .rlc .a1{display:none}.snap .rlc .a2{display:inline}
.rlc.hover{box-shadow:inset 0 0 0 99px rgba(255,255,255,.14)}
.rlc.focused{box-shadow:0 0 0 2px var(--e-ruler-body),0 0 0 4px var(--e-ruler-focus-page)}
.rlg .line{position:relative;display:block;width:62%;height:2.4px;margin:3px 0 0 14px;border-radius:2px;background:var(--c-ink-blue)}
.rlg .len{position:absolute;left:calc(62% + 8px);top:58px;transform:rotate(8deg);box-shadow:0 0 0 1.5px var(--e-ruler-body)}
.rlw svg.tool{display:block;width:250px;height:160px;overflow:visible;filter:drop-shadow(0 6px 14px rgba(0,0,0,.14))}
.rlw svg .body{fill:var(--e-ruler-body);stroke:var(--e-ruler-mark);stroke-width:1.5}
.rlw svg .mk{stroke:var(--e-ruler-mark);stroke-width:1}
.rlw svg .arm{stroke:var(--e-ruler-mark);stroke-width:1.75}
.rlw svg text{fill:var(--e-ruler-mark);font:600 9px var(--ui)}
.rlw .mid{position:absolute;left:50%;transform:translateX(-50%)}
.rlp{display:grid;gap:10px;width:min(100%,280px);padding:14px;border-radius:var(--pr);background:var(--e-ruler-panel);
box-shadow:inset 0 0 0 1px var(--e-ruler-panel-edge),0 10px 30px rgba(0,0,0,.2);color:var(--e-ruler-text)}
.rlp .t{font:600 calc(var(--fs,15px)*1)/1.3 var(--ui)}
.rlp .fl{display:flex;align-items:center;gap:8px}
.rlp .fd{flex:1;display:flex;align-items:center;min-height:44px;padding:0 12px;border-radius:var(--fr);background:var(--e-ruler-field);
box-shadow:inset 0 0 0 1px var(--e-ruler-field-edge);font:600 calc(var(--fs,15px)*1.13)/1 var(--ui);font-variant-numeric:tabular-nums}
.rlp .fd .u{margin-inline-start:2px;color:var(--e-ruler-muted);font-weight:500}
.rlp .fd.empty::before{content:"";width:2px;height:1.1em;background:var(--e-ruler-text)}
.rlp .fd.focused{box-shadow:inset 0 0 0 1px var(--e-ruler-field-edge),0 0 0 2px var(--e-ruler-panel),0 0 0 4px var(--e-ruler-focus)}
.rlp .dn{display:inline-flex;align-items:center;min-height:44px;padding:0 12px;font-weight:600;color:var(--e-ruler-action)}
.rlp .dn.off{color:var(--e-ruler-disabled)}
.rlp .ch{display:flex;flex-wrap:wrap;gap:6px}
.rlp .ch span{display:inline-grid;place-items:center;min-width:40px;min-height:36px;padding:0 8px;border-radius:var(--or);
font:500 calc(var(--fs,15px)*.87)/1 var(--ui);font-variant-numeric:tabular-nums;box-shadow:inset 0 0 0 1px var(--e-ruler-option-edge)}
.rlp .ch span.sel{background:var(--e-ruler-selected);color:var(--e-ruler-selected-text);box-shadow:inset 0 0 0 1.5px var(--e-ruler-selected-edge);font-weight:600}
/* iPad and iPhone: capsule chips, 6 pt ruler corners; the field is a popover (iOS 26 glass, solid fallback). */
.rlw.p-apple{--br:6px;--cr:999px;--pr:20px;--fr:10px;--or:999px}
/* Android: 8 dp chips and options as Material 3 chips, 4 dp field corners (outlined text field). */
.rlw.p-android{--br:4px;--cr:8px;--pr:16px;--fr:4px;--or:8px}
/* HarmonyOS: capsule chips, 8 vp ruler corners, HDS popup with 20 vp corners. */
.rlw.p-harmony{--br:8px;--cr:999px;--pr:20px;--fr:12px;--or:999px}
"""

CLOSE = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12 M18 6L6 18"/></svg>'


def chip(rtl: bool, *mods: str, a1: str = "8°", a2: str = "15°") -> str:
    return (f'<span class="{classes("rlc", *mods)}" role="button" aria-label="{ar("Angle", rtl)}">'
            f'<span class="a1">{ar(a1, rtl)}</span><span class="a2">{ar(a2, rtl)}</span></span>')


def ruler(state: str, rtl: bool, line: bool = False) -> str:
    nums = "".join(f"<b>{ar(str(n), rtl)}</b>" for n in range(5))
    group = classes("rlg", state == "pressed" and "snap")
    tog = ' data-toggle="snap"' if state == "rest" else ""
    mods = [state == "hover" and "hover", state == "focused" and "focused"]
    drawn = (f'<span class="line"></span><span class="rlc len" role="status">{ar("6.2 cm", rtl)}</span>' if line else "")
    return (f'<div class="{group}"{tog} data-press><div class="rlb" role="slider" aria-label="{ar("Ruler", rtl)}" '
            f'aria-valuenow="8"><span class="tk"></span><span class="tk2"></span><span class="tk3"></span>'
            f'<span class="nums">{nums}</span>{chip(rtl, *mods)}<span class="x" role="button" '
            f'aria-label="{ar("Close ruler", rtl)}">{CLOSE}</span></div>{drawn}</div>')


def panel(state: str, rtl: bool) -> str:
    empty = state == "disabled"
    field = classes("fd", empty and "empty", empty and "focused")
    val = "" if empty else f'{ar("45", rtl)}<span class="u">°</span>'
    opts = "".join(f'<span class="{classes(not empty and n == "45" and "sel")}" role="radio" '
                   f'aria-checked="{str(not empty and n == "45").lower()}">{ar(n, rtl)}°</span>'
                   for n in ("0", "15", "30", "45", "60", "90"))
    dn = classes("dn", empty and "off")
    dis = ' aria-disabled="true"' if empty else ""
    return (f'<div class="rlp" role="dialog" aria-label="{ar("Exact angle", rtl)}"><div class="t">{ar("Exact angle", rtl)}</div>'
            f'<div class="fl"><span class="{field}" role="textbox" inputmode="decimal">{val}</span>'
            f'<span class="{dn}" role="button"{dis}>{ar("Done", rtl)}</span></div>'
            f'<div class="ch" role="radiogroup">{opts}</div></div>')


def protractor(rtl: bool) -> str:
    cx, cy, r = 125, 140, 110
    marks, labels = [], []
    for d in range(0, 181, 10):
        a = math.radians(180 - d)
        inner = r - (14 if d % 30 == 0 else 8)
        x1, y1 = cx + r * math.cos(a), cy - r * math.sin(a)
        x2, y2 = cx + inner * math.cos(a), cy - inner * math.sin(a)
        marks.append(f'<line class="mk" x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}"/>')
        if d % 30 == 0:
            lx, ly = cx + (r - 24) * math.cos(a), cy - (r - 24) * math.sin(a) + 3
            labels.append(f'<text x="{lx:.1f}" y="{ly:.1f}" text-anchor="middle">{ar(str(d), rtl) if d else ar("0", rtl)}</text>')
    a60 = math.radians(180 - 60)
    arm = f'<line class="arm" x1="{cx}" y1="{cy}" x2="{cx + (r + 18) * math.cos(a60):.1f}" y2="{cy - (r + 18) * math.sin(a60):.1f}"/>'
    return (f'<svg class="tool" viewBox="0 0 250 160" aria-label="{ar("Protractor", rtl)}">'
            f'<path class="body" d="M{cx - r} {cy} A{r} {r} 0 0 1 {cx + r} {cy} Z"/>{"".join(marks)}{"".join(labels)}'
            f'<line class="arm" x1="{cx}" y1="{cy}" x2="{cx - r - 10}" y2="{cy}"/>{arm}</svg>')


def square(rtl: bool) -> str:
    marks = "".join(f'<line class="mk" x1="{x}" y1="148" x2="{x}" y2="{148 - (10 if (x - 20) % 50 == 0 else 5)}"/>'
                    for x in range(20, 141, 10))
    side = "".join(f'<line class="mk" x1="20" y1="{y}" x2="{20 + (10 if (148 - y) % 50 == 0 else 5)}" y2="{y}"/>'
                   for y in range(148, 27, -10))
    return (f'<svg class="tool" viewBox="0 0 250 160" aria-label="{ar("Set square", rtl)}"><g transform="translate(50 0)">'
            f'<path class="body" fill-rule="evenodd" d="M20 148 L148 148 L20 20 Z M48 120 L92 120 L48 76 Z"/>'
            f'{marks}{side}</g></svg>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    wrap = classes("rlw", f"p-{platform}")
    if state == "v-protractor":
        return (f'<div class="{wrap}">{protractor(rtl)}<span class="mid" style="top:150px">{chip(rtl, a1="60°")}</span></div>')
    if state == "v-square":
        return (f'<div class="{wrap}">{square(rtl)}<span class="mid" style="top:150px">{chip(rtl, a1="45°")}</span></div>')
    if state in ("selected", "disabled"):
        return f'<div class="{wrap}">{ruler("rest", rtl)}{panel(state, rtl)}</div>'
    return f'<div class="{wrap}">{ruler(state, rtl, line=state == "rest")}</div>'


VARIANT_STATES = [
    ("rest", "Ruler with its angle and a ruled line"),
    ("v-protractor", "Protractor"),
    ("v-square", "Set square"),
    ("selected", "Exact angle"),
]
