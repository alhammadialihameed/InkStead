# SPDX-License-Identifier: GPL-3.0-or-later
"""Whiteboard minimap: a small map of the endless board in its corner, with the frame of what you see and the zoom."""

from ._common import classes, esc

AR = {"80%": "٨٠٪", "45%": "٤٥٪", "100%": "١٠٠٪", "Map": "الخريطة", "Forces": "القوى", "Friction": "الاحتكاك"}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.wbm{position:relative;width:100%;max-width:440px;height:220px;border-radius:10px;overflow:hidden;background-color:var(--c-page);
background-image:radial-gradient(var(--c-template-line) 1.2px,transparent 1.5px);background-size:18px 18px;box-shadow:0 0 0 1px var(--c-outline)}
.wbm .ink{position:absolute;inset:0;width:100%;height:100%}
.wbm .ink path{fill:none;stroke:var(--e-whiteboard-minimap-ink);stroke-width:2.4;stroke-linecap:round;stroke-linejoin:round}
.wbm .ink text{fill:var(--e-whiteboard-minimap-ink);font:600 22px "Caveat","Bradley Hand","Segoe Print",cursive}
.mm{position:absolute;bottom:14px;inset-inline-end:14px;width:150px;height:100px;overflow:hidden;cursor:grab;
background:var(--e-whiteboard-minimap-fill);box-shadow:inset 0 0 0 1.5px var(--e-whiteboard-minimap-edge),0 6px 18px rgba(0,0,0,.18);
transition:opacity .3s ease-out}
.mm.hide{opacity:0}
.mm svg{position:absolute;inset:0;width:100%;height:100%}
.mm svg path{fill:none;stroke:var(--e-whiteboard-minimap-content);stroke-width:4;stroke-linecap:round}
.mm .vp{position:absolute;top:16px;inset-inline-start:12px;width:78px;height:52px;border-radius:3px;
box-shadow:inset 0 0 0 2px var(--e-whiteboard-minimap-frame);transition:inset-inline-start .25s var(--spring),top .25s var(--spring),width .4s var(--spring),height .4s var(--spring)}
.mm .pct{position:absolute;bottom:6px;inset-inline-start:8px;font:600 calc(var(--fs,13px)*.85)/1 var(--ui);color:var(--e-whiteboard-minimap-zoom);
font-variant-numeric:tabular-nums}
.mm.hover .vp{box-shadow:inset 0 0 0 3px var(--e-whiteboard-minimap-frame)}
.mm.pressed{cursor:grabbing}.mm.pressed .vp{inset-inline-start:52px;top:26px;box-shadow:inset 0 0 0 3px var(--e-whiteboard-minimap-frame)}
.mm.fit .vp{top:5px;inset-inline-start:5px;width:140px;height:76px}
.mm.focused{outline:2px solid var(--e-whiteboard-minimap-focus);outline-offset:2px}
.mm.dis{cursor:default}.mm.dis .vp{top:5px;inset-inline-start:5px;width:140px;height:90px;box-shadow:inset 0 0 0 2px var(--e-whiteboard-minimap-disabled)}
.mm.dis .pct{color:var(--e-whiteboard-minimap-zoom)}
/* iPad and iPhone: 12 pt map corners, a material-like raised plate with the solid fallback. */
.p-apple .mm{border-radius:12px}
/* Android: 12 dp corners (medium shape), elevation level 2 as a neutral shadow. */
.p-android .mm{border-radius:12px}
/* HarmonyOS: 16 vp corners (HDS card). */
.p-harmony .mm{border-radius:16px}
"""

INK = ('<svg class="ink" viewBox="0 0 440 220" aria-hidden="true">'
       '<text x="34" y="52">F = m·a</text><path d="M34 62c40-4 80-3 110 0"/>'
       '<path d="M200 40h80v52h-80z"/><text x="212" y="72">μN</text>'
       '<path d="M60 120c30 20 60 22 90 4M120 160l40-30"/></svg>')
MAP = '<svg viewBox="0 0 150 100" aria-hidden="true"><path d="M18 20h24M18 27h16M64 16h22M64 30h18M24 60h28M100 54h22M100 64h14"/></svg>'

VARIANT_STATES = [
    ("rest", "Whiteboard with the minimap at 80%"),
    ("pressed", "Dragging the frame to move around"),
    ("v-fit", "Fit content: everything in view, 45%"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    cls = classes("mm", {"hover": "hover", "pressed": "pressed", "focused": "focused", "disabled": "dis", "v-fit": "fit"}.get(state))
    pct = {"v-fit": "45%", "disabled": "100%"}.get(state, "80%")
    data = ' data-toggle="hide" data-press' if state == "rest" else ""
    dis = ' aria-disabled="true"' if state == "disabled" else ""
    ink = "" if state == "disabled" else INK
    content = "" if state == "disabled" else MAP
    return (f'<div class="wbm p-{platform}">{ink}<div class="{cls}" role="slider" aria-label="{tr("Map", rtl)}" '
            f'aria-valuetext="{tr(pct, rtl)}"{dis}{data}>{content}<span class="vp"></span><span class="pct">{tr(pct, rtl)}</span></div></div>')
