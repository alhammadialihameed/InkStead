# SPDX-License-Identifier: GPL-3.0-or-later
"""Guide line: the insert space line with its handle, and the mirror axis; on-page overlays in the lasso color."""

from ._common import classes, esc

AR = {
    "Insert space": "إدراج مسافة",
    "+18 mm": "+١٨ مم",
    "Mirror axis": "محور الانعكاس",
    "Locked layer": "طبقة مقفلة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# The page and its ink are the stage (page token, stored ink-black); the guide is lasso over a page-colored halo.
CSS = """
.gdw{position:relative;width:100%;max-width:440px;padding:16px 14px;border-radius:12px;background:var(--c-page);overflow:hidden;
font-size:var(--fs,15px);direction:ltr}
.gdw .ink{display:block;width:100%;height:26px}
.gdw .ink path{fill:none;stroke:var(--c-ink-black);stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.gdw .below{transition:transform .3s var(--spring)}
.gdw.open .below{transform:translateY(34px)}
.gdl{position:relative;height:2px;margin:12px 0;background:var(--e-guide-line-line);box-shadow:0 0 0 1.5px var(--e-guide-line-halo);
transition:transform .3s var(--spring)}
.gdw.open .gdl.mv{transform:translateY(34px)}
.gdl.lk{background:repeating-linear-gradient(to right,var(--e-guide-line-line) 0 6px,var(--e-guide-line-halo) 6px 10px)}
.gdh{position:absolute;top:50%;right:-2px;display:grid;place-items:center;width:var(--hs);height:var(--hs);margin-top:calc(var(--hs)/-2);
border-radius:var(--hr);background:var(--e-guide-line-handle);color:var(--e-guide-line-handle-icon);
box-shadow:0 0 0 1.5px var(--e-guide-line-halo),0 2px 6px rgba(0,0,0,.2);transition:transform .15s ease-out}
.gdh svg{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.gdh.hover{transform:scale(1.15)}
.gdh.focused{box-shadow:0 0 0 2px var(--e-guide-line-halo),0 0 0 4px var(--e-guide-line-focus)}
.gdc{position:absolute;right:calc(var(--hs) + 8px);top:-30px;display:inline-flex;align-items:center;min-height:24px;padding:2px 10px;
border-radius:var(--cr);background:var(--e-guide-line-chip);color:var(--e-guide-line-chip-label);
font:600 calc(var(--fs,15px)*.8)/1.2 var(--ui);white-space:nowrap;box-shadow:0 0 0 1.5px var(--e-guide-line-halo)}
[dir=rtl] .gdl .gdh{right:auto;left:-2px}
[dir=rtl] .gdc{right:auto;left:calc(var(--hs) + 8px)}
.gdm{position:relative;height:150px}
.gdm svg.mi{position:absolute;inset:0;width:100%;height:100%}
.gdm svg.mi path{fill:none;stroke:var(--c-ink-blue);stroke-width:2.4;stroke-linecap:round;stroke-linejoin:round}
.gda{position:absolute;top:0;bottom:0;left:50%;width:2px;margin-left:-1px;
background:repeating-linear-gradient(to bottom,var(--e-guide-line-line) 0 3px,var(--e-guide-line-halo) 3px 7px);
box-shadow:0 0 0 1.5px var(--e-guide-line-halo)}
.gda.h{top:50%;bottom:auto;left:0;right:0;width:auto;height:2px;margin:-1px 0 0;
background:repeating-linear-gradient(to right,var(--e-guide-line-line) 0 3px,var(--e-guide-line-halo) 3px 7px)}
.gda .gdh{top:10px;right:auto;left:50%;margin:0 0 0 calc(var(--hs)/-2)}
.gda.h .gdh{top:50%;left:auto;right:6px;margin:calc(var(--hs)/-2) 0 0}
/* iPad and iPhone: a 28 pt round handle (44 pt touch area), capsule chip. */
.gdw.p-apple{--hs:28px;--hr:999px;--cr:999px}
/* Android: a 32 dp handle, 8 dp chip corners. */
.gdw.p-android{--hs:32px;--hr:999px;--cr:8px}
/* HarmonyOS: a 28 vp rounded square handle, capsule chip. */
.gdw.p-harmony{--hs:28px;--hr:9px;--cr:999px}
"""

ROWS = [
    "M4 18c6-10 10-12 12-4s4 8 8 0 6-9 10-1 6 7 10-1 M54 18c4-8 8-8 10 0s6 4 8-2 M84 20V8 M80 12h8 M98 18c6-10 10-10 12-2s4 6 8-2",
    "M4 16c4-8 8-8 10 0s6 6 10-2 4-8 8-2 M44 18c6-10 10-10 12-2 M66 18c4-8 8-8 10 0s4 4 8-2 6-6 8 0 M104 20V8",
    "M4 18c6-10 10-10 12-2s4 6 8-2 M34 18c4-8 8-8 10 0s6 4 10-2 M64 16c6-8 10-8 12 0s4 6 8 0 6-8 10-2",
]
ARROWS = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3v18 M8 7l4-4 4 4 M8 17l4 4 4-4"/></svg>'
ARROWS_H = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 12h18 M7 8l-4 4 4 4 M17 8l4 4-4 4"/></svg>'
LOCK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"/></svg>'


def ink(i: int) -> str:
    return f'<svg class="ink" viewBox="0 0 160 26" preserveAspectRatio="xMinYMid meet" aria-hidden="true"><path d="{ROWS[i]}"/></svg>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state in ("v-mirror", "v-mirror4"):
        four = state == "v-mirror4"
        left = "M40 40c10-14 30-16 40 0s0 34-20 40 M30 110c10 6 30 8 50-6"
        mirror = "M200 40c-10-14-30-16-40 0s0 34 20 40 M210 110c-10 6-30 8-50-6"
        strokes = f'<path d="{left}"/><path d="{mirror}"/>'
        axes = (f'<div class="gda" role="slider" aria-label="{ar("Mirror axis", rtl)}"><span class="gdh">{ARROWS_H}</span></div>')
        if four:
            axes += (f'<div class="gda h" role="slider" aria-label="{ar("Mirror axis", rtl)}"><span class="gdh">{ARROWS}</span></div>')
        return (f'<div class="{classes("gdw", f"p-{platform}")}"><div class="gdm"><svg class="mi" viewBox="0 0 240 150" '
                f'preserveAspectRatio="none" aria-hidden="true">{strokes}</svg>{axes}</div></div>')
    opened = state == "pressed"
    wrap = classes("gdw", f"p-{platform}", opened and "open")
    tog = ' data-toggle="open"' if state == "rest" else ""
    locked = state == "disabled"
    handle = classes("gdh", state == "hover" and "hover", state == "focused" and "focused")
    dis = ' aria-disabled="true"' if locked else ""
    label = ar("Locked layer", rtl) if locked else ar("Insert space", rtl)
    chip = f'<span class="gdc" role="status">{ar("+18 mm", rtl)}</span>' if opened else ""
    return (f'<div class="{wrap}"{tog}>{ink(0)}{ink(1)}<div class="{classes("gdl", "mv", locked and "lk")}">'
            f'<span class="{handle}" role="slider" aria-label="{label}"{dis} data-press>{LOCK if locked else ARROWS}</span>'
            f'{chip}</div><div class="below">{ink(2)}{ink(0)}</div></div>')


VARIANT_STATES = [
    ("rest", "Insert space: line and handle"),
    ("pressed", "Insert space: dragged down"),
    ("v-mirror", "Mirror axis, left and right"),
    ("v-mirror4", "Mirror axes, four ways"),
]
