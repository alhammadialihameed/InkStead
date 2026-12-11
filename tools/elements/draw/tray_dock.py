# SPDX-License-Identifier: GPL-3.0-or-later
"""Tray dock: the pen tray's frame, grip, drop zones and fold, docked to a physical edge or floating."""

from ._common import classes

# Docks are physical: the drawing sets dir="ltr" on the board so a left dock stays left in Arabic.
CSS = """
.td{position:relative;width:100%;max-width:300px;height:190px;border-radius:12px;background:var(--c-page);
box-shadow:inset 0 0 0 1px var(--c-outline);overflow:hidden}
.td .zone{position:absolute;border-radius:2px;background:var(--e-tray-dock-target);opacity:0;transition:opacity 180ms ease-out}
.td.dragging .zone,.td.near .zone{opacity:.25}.td.near .zone.z-bottom{opacity:1}
.td .z-bottom{left:28%;right:28%;bottom:6px;height:2px}.td .z-top{left:28%;right:28%;top:6px;height:2px}
.td .z-left{top:28%;bottom:28%;left:6px;width:2px}.td .z-right{top:28%;bottom:28%;right:6px;width:2px}
.td .tray{position:absolute;display:flex;align-items:center;gap:8px;background:var(--e-tray-dock-fill);
box-shadow:0 0 0 .5px rgba(10,14,30,.08),0 10px 24px -10px rgba(10,14,30,.3);
transition:left 180ms cubic-bezier(.2,.8,.2,1),top 180ms cubic-bezier(.2,.8,.2,1),transform 180ms cubic-bezier(.2,.8,.2,1)}
.t-hc-light .td .tray,.t-hc-dark .td .tray,.t-eink .td .tray{box-shadow:0 0 0 1.5px var(--e-tray-dock-edge)}
.td .tray .grip{display:flex;gap:3px;padding:0 6px;cursor:grab}
.td .tray .grip i{display:block;width:4px;height:24px;border-radius:2px;background:var(--e-tray-dock-grip)}
.td .tray .grip.focused{outline:2px solid var(--e-tray-dock-focus);outline-offset:2px;border-radius:6px}
.td.disabled .tray .grip i{background:var(--e-tray-dock-disabled)}
.td .tray .pen{display:block;width:12px;height:34px;border-radius:6px 6px 2px 2px;background:var(--e-tray-dock-icon);opacity:.85}
.td .tray .pen.b{opacity:.55}.td .tray .pen.c{opacity:.35}
/* horizontal docks */
.td .tray.h{height:44px;padding:0 10px 0 2px;border-radius:22px;left:50%;transform:translateX(-50%)}
.td .tray.bottom{bottom:12px}.td .tray.top{top:12px}
/* vertical docks */
.td .tray.v{flex-direction:column;width:44px;padding:2px 0 10px;border-radius:22px;top:50%;transform:translateY(-50%)}
.td .tray.v .grip{flex-direction:column;padding:6px 0}.td .tray.v .grip i{width:24px;height:4px}
.td .tray.v .pen{width:34px;height:12px;border-radius:6px 2px 2px 6px}
.td .tray.left{left:12px}.td .tray.right{right:12px}
.td .tray.right .pen{border-radius:2px 6px 6px 2px}
.td .tray.float{left:58%;top:38%;transform:translate(-50%,-50%) rotate(0deg)}
.td .tray.lift{box-shadow:0 2px 6px rgba(0,0,0,.18),0 22px 44px -12px rgba(10,14,30,.45)}
.td .tray.near{left:50%;top:auto;bottom:34px;transform:translateX(-50%)}
.td .tray.folded{width:44px;height:44px;padding:0;border-radius:50%;justify-content:center;left:50%;bottom:12px;transform:translateX(-50%)}
.td .tray.folded .grip{display:none}
/* The motion stage: tap to let go of a floating tray near the bottom; it snaps to the bottom dock. */
.td.docked .tray.float{left:50%;top:calc(100% - 56px);transform:translateX(-50%)}
.stage.m-reduced .td .tray,.stage.m-eink .td .tray,.stage.m-reduced .td .zone,.stage.m-eink .td .zone{transition:none}
.td.p-android .tray.h{height:48px;border-radius:24px}.td.p-android .tray.v{width:48px;border-radius:24px}
.td.p-android .tray.folded{width:48px;height:48px;border-radius:16px}
"""

VARIANT_STATES = [("bottom", "Docked (bottom)"), ("floating", "Floating"), ("folded", "Folded")]

POS = {"bottom": "h bottom", "top": "h top", "left": "v left", "right": "v right", "floating": "h float",
       "dragging": "h float lift", "near": "h near lift", "folded": "folded", "focused": "h bottom", "disabled": "h bottom"}


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    pens = '<i class="pen"></i>' if state == "folded" else '<i class="pen"></i><i class="pen b"></i><i class="pen c"></i>'
    grip = (f'<span class="{classes("grip", state == "focused" and "focused")}" role="button" tabindex="-1" '
            f'aria-label="Move pen tray"><i></i><i></i></span>')
    zones = "".join(f'<i class="zone z-{z}"></i>' for z in ("bottom", "top", "left", "right"))
    board = classes("td", f"p-{platform}", state in ("dragging",) and "dragging", state == "near" and "near",
                    state == "disabled" and "disabled")
    return (f'<div class="{board}" dir="ltr" data-toggle="docked">{zones}'
            f'<div class="tray {POS[state]}">{grip}{pens}</div></div>')
