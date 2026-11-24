# SPDX-License-Identifier: GPL-3.0-or-later
"""Laser pointer: a glowing dot under the pen and a thin trail that fades; nothing is written."""

from ._common import classes, esc

AR = {"Laser pointer": "مؤشر الليزر", "Forces and motion": "القوى والحركة"}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# The page and the ink already on it are the stage. The laser's color is the stored ink-red (the default; the laser
# panel picks another), with a page-colored ring that keeps the dot visible on a tinted page.
CSS = """
.lsw{position:relative;width:100%;max-width:440px;padding:18px 16px;border-radius:12px;background-color:var(--c-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 31px,var(--c-template-line) 31px 32px);background-position:0 12px}
.lsw .hd{display:block;font:600 calc(var(--fs,15px)*1.2)/1.2 Georgia,serif;color:var(--c-ink-black);margin-bottom:10px}
.lsw svg{display:block;width:100%;height:110px;overflow:visible}
.lsw .ink{fill:none;stroke:var(--c-ink-black);stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.lsw .trail{fill:none;stroke-width:3.5;stroke-linecap:round;stroke-linejoin:round;transition:opacity .6s ease-in;
filter:drop-shadow(0 0 3px var(--e-laser-pointer-trail))}
.lsw .trail.gone{opacity:0}
.lsw .trail.fade{opacity:.35}
.lsw .dot{fill:var(--e-laser-pointer-dot);stroke:var(--e-laser-pointer-halo);stroke-width:2;
filter:drop-shadow(0 0 6px var(--e-laser-pointer-dot))}
.lsw .hov{fill:none;stroke:var(--e-laser-pointer-dot);stroke-width:1.5;stroke-dasharray:2 3}
.stage.m-reduced .lsw .trail,.stage.m-eink .lsw .trail,.stage.m-eink .lsw .dot{filter:none}
.lsw.p-android .dot,.lsw.p-harmony .dot{stroke-width:2.5}
"""

INK = ("M6 24c6-12 10-14 12-4s4 10 8 0 6-12 10-2 6 8 10-2 M54 24c4-10 8-10 10 0s6 6 8-2 M86 26V10 M80 16h12 "
       "M100 24c6-12 10-12 12-2s4 8 8-2 M6 70c4-10 8-10 10 0s6 6 10-2 4-10 8-2 M46 72c6-12 10-12 12-2")


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    path = "M20 96C60 40 110 108 150 70S200 40 228 52"
    grad = f"lsg-{state}-{platform}-{int(rtl)}"
    trail = ""
    if state != "dot":
        cls = classes("trail", state == "fading" and "fade")
        tog = ' data-toggle="gone"' if state == "rest" else ""
        trail = (f'<defs><linearGradient id="{grad}" x1="0" x2="1"><stop offset="0" style="stop-color:var(--e-laser-pointer-trail);'
                 f'stop-opacity:0"/><stop offset="1" style="stop-color:var(--e-laser-pointer-trail);stop-opacity:.85"/>'
                 f'</linearGradient></defs><path class="{cls}" d="{path}" stroke="url(#{grad})"{tog}/>')
    hover = '<circle class="hov" cx="228" cy="52" r="13"/>' if state == "hover" else ""
    return (f'<div class="{classes("lsw", f"p-{platform}")}" role="img" aria-label="{ar("Laser pointer", rtl)}">'
            f'<span class="hd">{ar("Forces and motion", rtl)}</span><svg viewBox="0 0 240 110" preserveAspectRatio="xMidYMid meet" '
            f'aria-hidden="true"><path class="ink" d="{INK}"/>{trail}{hover}<circle class="dot" cx="228" cy="52" r="7"/></svg></div>')


VARIANT_STATES = [
    ("rest", "Trail (the default)"),
    ("dot", "Dot"),
    ("fading", "Trail fading after the set time"),
]
