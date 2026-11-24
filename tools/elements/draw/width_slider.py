# SPDX-License-Identifier: GPL-3.0-or-later
"""Width slider: any width from 0.1 to 20 mm on a ruler-like track, with a live preview stroke."""

from ._common import classes, esc

AR = {"Width": "السُّمك", "0.7 mm": "٠٫٧ مم", "4 mm": "٤ مم"}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.wsw{display:grid;gap:8px;width:100%;max-width:340px;padding:12px 14px;border-radius:16px;background:var(--c-surface-raised);
font-size:var(--fs,15px);--pos:38%;--sw:2.4px;cursor:pointer}
.wsw.big{--pos:72%;--sw:9px}
.wsw .hd{display:flex;flex-wrap:wrap;justify-content:space-between;gap:2px 12px;font-weight:600;color:var(--e-width-slider-label)}
.wsw .val{font-weight:500;color:var(--e-width-slider-value);font-variant-numeric:tabular-nums}
.wsw .val .v2,.wsw.big .val .v1{display:none}.wsw.big .val .v2{display:inline}
.wsw .tr{position:relative;height:var(--th);border-radius:var(--tr);background:var(--e-width-slider-track)}
.wsw .tr .mn,.wsw .tr .mj{position:absolute;inset-inline:12px;bottom:0}
.wsw .tr .mn{height:9px;background-image:repeating-linear-gradient(to right,var(--e-width-slider-tick-minor) 0 1px,transparent 1px 10px)}
.wsw .tr .mj{height:17px;background-image:repeating-linear-gradient(to right,var(--e-width-slider-tick) 0 1.5px,transparent 1.5px 50px)}
.wsw .th{position:absolute;inset-inline-start:var(--pos);top:var(--tt);bottom:var(--tt);width:var(--tw);margin-inline-start:calc(var(--tw) / -2);
border-radius:var(--tw);background:var(--e-width-slider-thumb);box-shadow:0 0 0 3px var(--e-width-slider-halo);
transition:inset-inline-start .3s var(--spring),width .15s ease-out}
.wsw .th.hover{box-shadow:0 0 0 3px var(--e-width-slider-halo),0 0 0 9px rgba(0,0,0,.06)}
.wsw .tr.focused{outline:2px solid var(--e-width-slider-focus);outline-offset:2px}
.wsw .pv{display:flex;align-items:center;min-height:40px;padding:0 12px;border-radius:10px;background:var(--e-width-slider-preview);
box-shadow:inset 0 0 0 1px var(--e-width-slider-preview-edge)}
.wsw .pv svg{display:block;width:100%;height:28px;overflow:visible}
.wsw .pv path{fill:none;stroke:var(--e-width-slider-stroke);stroke-width:var(--sw);stroke-linecap:round;transition:stroke-width .2s ease-out}
[dir=rtl] .wsw .pv svg{transform:scaleX(-1)}
.wsw.dis{cursor:default}.wsw.dis .hd,.wsw.dis .val{color:var(--e-width-slider-disabled)}
.wsw.dis .th{background:var(--e-width-slider-disabled)}
.wsw.dis .tr .mj{background-image:repeating-linear-gradient(to right,var(--e-width-slider-disabled) 0 1.5px,transparent 1.5px 50px)}
/* iPad and iPhone: a 44 pt ruler with 10 pt corners and a 4 pt bar thumb (UIKit track and thumb images). */
.wsw.p-apple{--th:44px;--tr:10px;--tw:4px;--tt:5px}
.wsw.p-apple .th.pressed{--tw:6px}
/* Android: Material 3 Expressive, a 40 dp track with 12 dp corners; the bar thumb is 4 dp and narrows to 2 dp while dragged. */
.wsw.p-android{--th:40px;--tr:12px;--tw:4px;--tt:-4px}
.wsw.p-android .th.pressed{--tw:2px}
/* HarmonyOS: a 36 vp track with full round ends and a round 20 vp block. */
.wsw.p-harmony{--th:36px;--tr:999px;--tw:20px;--tt:8px}
.wsw.p-harmony .tr .mn,.wsw.p-harmony .tr .mj{inset-inline:18px}
.wsw.p-harmony .th.pressed{transform:scale(1.1)}
"""

PATH = "M4 16c40-12 66 8 104 0s70-10 104 0 50 6 76-2"


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    big = state == "pressed"
    dis = state == "disabled"
    th = classes("th", state == "hover" and "hover", big and "pressed")
    tr = classes("tr", state == "focused" and "focused")
    extra = ' aria-disabled="true"' if dis else ""
    value = ar("4 mm" if big else "0.7 mm", rtl)
    return (f'<div class="{classes("wsw", f"p-{platform}", big and "big", dis and "dis")}" data-toggle="big">'
            f'<div class="hd"><span>{ar("Width", rtl)}</span><span class="val"><span class="v1">{ar("0.7 mm", rtl)}</span>'
            f'<span class="v2">{ar("4 mm", rtl)}</span></span></div>'
            f'<div class="{tr}" role="slider" aria-label="{ar("Width", rtl)}" aria-valuetext="{value}"{extra}>'
            f'<i class="mn"></i><i class="mj"></i><span class="{th}" data-press></span></div>'
            f'<div class="pv" aria-hidden="true"><svg viewBox="0 0 290 28" preserveAspectRatio="none"><path d="{PATH}" vector-effect="non-scaling-stroke"/></svg></div></div>')
