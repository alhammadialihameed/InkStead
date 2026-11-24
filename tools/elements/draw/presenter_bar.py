# SPDX-License-Identifier: GPL-3.0-or-later
"""Presenter bar: the bar over a slide while a note is presented, and presenter view's time and clock."""

from ._common import classes, esc

AR = {
    "Presenter controls": "عناصر التحكم في العرض",
    "Previous slide": "الشريحة السابقة",
    "Next slide": "الشريحة التالية",
    "Pen": "القلم",
    "Laser": "مؤشر الليزر",
    "Export as PDF": "تصدير بصيغة PDF",
    "End": "إنهاء",
    "of": "من",
    "Notes": "الملاحظات",
    "4.2 The simple pendulum": "٤٫٢ البندول البسيط",
    "The period depends only on the length.": "الزمن الدوري يعتمد على الطول فقط.",
    "since Start": "منذ البدء",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(n: str, rtl: bool) -> str:
    return n.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else n


# From design/icons: pen. Drawn here: chevrons, laser, export (24 by 24, stroke 1.75).
PATHS = {
    "prev": "M14.5 5.5L8 12l6.5 6.5",
    "next": "M9.5 5.5L16 12l-6.5 6.5",
    "pen": "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3",
    "laser": "M12 9.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5z M12 3v2.5 M12 18.5V21 M3 12h2.5 M18.5 12H21 M5.6 5.6l1.8 1.8 "
             "M16.6 16.6l1.8 1.8 M5.6 18.4l1.8-1.8 M16.6 7.4l1.8-1.8",
    "export": "M12 3.5v11 M8 7.5l4-4 4 4 M6.5 11H5.5v9h13v-9h-1",
}


def icon(name: str) -> str:
    flip = " flip" if name in ("prev", "next") else ""
    return f'<svg class="prb-i{flip}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.prb-slide{display:grid;grid-template-columns:minmax(0,1fr);justify-items:center;gap:14px;width:100%;min-width:0;flex:1 1 100%;
container-type:inline-size;padding:14px 8px 6px;font-family:var(--ui)}
.prb-slide .sl{justify-self:stretch;display:grid;gap:4px;padding:6px 10px}
.prb-slide .sl b{font:700 calc(var(--fs,17px)*1.15)/1.2 var(--ui);color:var(--c-on-surface)}
.prb-slide .sl span{font-size:calc(var(--fs,17px)*.88);color:var(--c-on-surface-muted)}
.prb-slide .sl .stroke{width:120px;height:20px}
.prb-slide .sl .stroke path{fill:none;stroke:#1f5fbf;stroke-width:2.4;stroke-linecap:round}
.prb{display:flex;flex-wrap:wrap;align-items:center;justify-content:center;gap:2px;max-width:100%;padding:var(--pad);border-radius:var(--r);
background:var(--e-presenter-bar-bar);box-shadow:inset 0 0 0 1px var(--e-presenter-bar-edge),0 8px 24px rgba(0,0,0,.16);
transition:transform .2s ease-out,opacity .2s ease-out}
.prb.out{transform:translateY(10px);opacity:0}
.prb .bt{position:relative;display:grid;place-items:center;flex:none;width:var(--t);height:var(--t);border-radius:var(--ir);
color:var(--e-presenter-bar-icon);cursor:pointer}
.prb .bt.hover,.prb .bt.pressed{background:var(--e-presenter-bar-highlight)}
.prb .bt.pressed{transform:scale(.94)}
.prb .bt.focused{outline:2px solid var(--e-presenter-bar-focus);outline-offset:2px}
.prb .bt.sel{background:var(--e-presenter-bar-tool);color:var(--e-presenter-bar-tool-icon);
box-shadow:inset 0 0 0 1.5px var(--e-presenter-bar-tool-edge)}
.prb .bt.dis{color:var(--e-presenter-bar-disabled);cursor:default}
.prb .prb-i{width:24px;height:24px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
[dir=rtl] .prb .prb-i.flip{transform:scaleX(-1)}
.prb .no{min-width:64px;padding:0 6px;text-align:center;font:500 calc(var(--fs,17px)*.82)/1.2 var(--ui);font-variant-numeric:tabular-nums;
color:var(--e-presenter-bar-number);white-space:nowrap}
.prb .sep{align-self:stretch;width:1px;margin:10px 4px;background:var(--e-presenter-bar-edge)}
.prb .end{display:inline-flex;flex:none;align-items:center;min-height:var(--t);padding:0 14px;border-radius:var(--ir);
font:600 calc(var(--fs,17px)*.88)/1.2 var(--ui);color:var(--e-presenter-bar-end);cursor:pointer}
.prb .tm{display:grid;padding:0 10px;font-variant-numeric:tabular-nums;line-height:1.15;text-align:center}
.prb .tm b{font:600 calc(var(--fs,17px)*1.05)/1.15 var(--ui);color:var(--e-presenter-bar-time)}
.prb .tm small{font-size:calc(var(--fs,17px)*.7);color:var(--e-presenter-bar-clock)}
.prb-handle{width:40px;height:5px;border-radius:3px;background:var(--e-presenter-bar-handle)}
/* In a narrow window the slide number moves to the slide's corner, as on iPhone (it stays in the bar's spoken label). */
@container (max-width:370px){.prb .no{display:none}.prb .sep{margin-inline:2px}.prb .end{padding:0 10px}}
@container (max-width:320px){.prb{--t:40px}}
/* iPad and iPhone (iOS 26): a glass capsule over the slide (solid fallback drawn), 44 pt buttons. */
.prb.p-apple{--pad:4px;--r:26px;--t:44px;--ir:999px}
/* Android: Material 3 Expressive floating toolbar: full-round container, 48 dp buttons, the chosen toggle filled. */
.prb.p-android{--pad:6px;--r:30px;--t:48px;--ir:999px}
/* HarmonyOS: a rounded Row over the slide, 20 vp corners, 40 vp circular buttons. */
.prb.p-harmony{--pad:4px;--r:20px;--t:44px;--ir:999px}
"""

VARIANT_STATES = [("v-presenter", "Presenter view: time since Start and the clock"), ("v-phone", "On iPhone")]

STROKE = '<svg class="stroke" viewBox="0 0 120 20" aria-hidden="true"><path d="M4 14c18-10 34-10 52-2s34 6 60-6"/></svg>'


def button(name: str, label: str, rtl: bool, *mods: str, press: bool = False, toggle: str = "") -> str:
    attrs = f'role="button" aria-label="{ar(label, rtl)}"'
    if "dis" in mods:
        attrs += ' aria-disabled="true"'
    if name in ("pen", "laser"):
        attrs += f' aria-pressed="{str("sel" in mods).lower()}"'
    if press:
        attrs += " data-press"
    if toggle:
        attrs += f' data-toggle="{toggle}"'
    return f'<span class="{classes("bt", *mods)}" {attrs}>{icon(name)}</span>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    phone = state == "v-phone"
    last = state == "disabled"
    n = "12" if last else "4"
    nx = [state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused", last and "dis"]
    pen = state in ("selected", "v-presenter")
    items = [button("prev", "Previous slide", rtl)]
    if not phone:
        items.append(f'<span class="no">{num(n, rtl)} {ar("of", rtl)} {num("12", rtl)}</span>')
    items.append(button("next", "Next slide", rtl, *nx, press=True))
    items.append('<span class="sep"></span>')
    items.append(button("pen", "Pen", rtl, pen and "sel"))
    items.append(button("laser", "Laser", rtl))
    items.append(button("export", "Export as PDF", rtl))
    if state == "v-presenter":
        items.append('<span class="sep"></span>')
        items.append(f'<span class="tm"><b>{num("12:04", rtl)}</b><small>{ar("since Start", rtl)} · {num("10:42", rtl)}</small></span>')
    items.append(f'<span class="end" role="button">{ar("End", rtl)}</span>')
    tog = ' data-toggle="out"' if state == "rest" else ""
    aria = f'{ar("Presenter controls", rtl)}, {num(n, rtl)} {ar("of", rtl)} {num("12", rtl)}'
    bar = (f'<div class="{classes("prb", f"p-{platform}", phone and "phone")}" role="toolbar" aria-label="{aria}"{tog}>'
           f'{"".join(items)}</div>')
    ink = STROKE if pen else ""
    return (f'<div class="prb-slide"><div class="sl"><b>{ar("4.2 The simple pendulum", rtl)}</b>'
            f'<span>{ar("The period depends only on the length.", rtl)}</span>{ink}</div>{bar}'
            f'<span class="prb-handle" role="button" aria-label="{ar("Notes", rtl)}"></span></div>')
