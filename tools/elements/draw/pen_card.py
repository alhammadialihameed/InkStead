# SPDX-License-Identifier: GPL-3.0-or-later
"""Pen card: the current pen's width, opacity and pressure, grown out of the tray at the pen."""

from ._common import classes, esc

AR = {"Fountain pen": "قلم حبر", "Width": "العرض", "Opacity": "العتامة", "Pressure": "الضغط",
      "Soft": "ناعم", "Natural": "طبيعي", "Firm": "ثابت", "Pen box": "علبة الأقلام"}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.pc-wrap{display:grid;justify-items:center;width:100%}
.pc{width:100%;max-width:340px;padding:14px 16px;border-radius:28px;background:var(--e-pen-card-fill);color:var(--e-pen-card-title);
font-size:var(--fs,15px);box-shadow:0 0 0 .5px rgba(10,14,30,.10),0 22px 48px -12px rgba(10,14,30,.30),0 4px 12px -2px rgba(10,14,30,.10);
transform-origin:50% 100%;transition:transform 260ms cubic-bezier(.2,.8,.2,1),opacity 160ms cubic-bezier(.2,.8,.2,1)}
.t-hc-light .pc,.t-hc-dark .pc,.t-eink .pc{box-shadow:0 0 0 1.5px var(--e-pen-card-edge)}
.pc-wrap.closed .pc{transform:scale(.94) translateY(16px);opacity:0}
.stage.m-reduced .pc{transition:opacity 160ms linear;transform:none!important}
.stage.m-eink .pc{transition:none}
.pc .hd{display:flex;justify-content:space-between;align-items:baseline;gap:8px;font-weight:600}
.pc .hd small{font-weight:500;color:var(--e-pen-card-label);font-size:.8em}
.pc .lb{color:var(--e-pen-card-label);font-size:.8em;font-weight:600;padding:12px 0 6px}
.pc .ws{display:grid;grid-template-columns:repeat(4,1fr);gap:6px}
.pc .w{position:relative;display:flex;align-items:center;justify-content:center;min-height:34px;border-radius:999px;
box-shadow:inset 0 0 0 1px var(--e-pen-card-chip-edge);font-variant-numeric:tabular-nums}
.pc .w.on{background:var(--e-pen-card-selected-fill);box-shadow:inset 0 0 0 1.5px var(--e-pen-card-selected-edge);
color:var(--e-pen-card-selected-text);font-weight:600}
.pc .w.hover::after,.pc .w.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:.08}
.pc .w.pressed::after{opacity:.14}
.pc .w.focused{outline:2px solid var(--e-pen-card-focus);outline-offset:2px}
.pc .sl{position:relative;height:4px;border-radius:2px;background:var(--e-pen-card-track);margin:10px 0}
.pc .sl::before{content:"";position:absolute;inset-block:0;inset-inline-start:0;width:80%;border-radius:2px;background:var(--e-pen-card-thumb)}
.pc .sl::after{content:"";position:absolute;top:-8px;inset-inline-start:calc(80% - 10px);width:20px;height:20px;border-radius:50%;
background:var(--e-pen-card-fill);box-shadow:inset 0 0 0 2px var(--e-pen-card-thumb)}
.pc .pr{display:flex;align-items:center;justify-content:space-between;gap:8px;margin-top:6px}
.pc .seg{display:flex;gap:2px}
.pc .seg span{display:inline-flex;align-items:center;min-height:30px;padding:0 10px;border-radius:999px;color:var(--e-pen-card-label);font-size:.85em}
.pc .seg span.on{background:var(--e-pen-card-selected-fill);box-shadow:inset 0 0 0 1.5px var(--e-pen-card-selected-edge);
color:var(--e-pen-card-selected-text);font-weight:600}
.pc.off .seg span,.pc.off .pr>b{color:var(--e-pen-card-disabled)}
.pc.off .seg span.on{background:transparent;box-shadow:inset 0 0 0 1.5px var(--e-pen-card-disabled);color:var(--e-pen-card-disabled)}
.pc.p-android{border-radius:28px;max-width:360px}
.pc.p-android .w{border-radius:8px}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    chosen = state != "rest"
    ws = []
    for i, w in enumerate(("0.3", "0.5", "0.7", "1.0")):
        cls = classes("w", (chosen or state == "rest") and i == 1 and "on", i == 2 and state == "hover" and "hover",
                      i == 2 and state == "pressed" and "pressed", i == 2 and state == "focused" and "focused")
        ws.append(f'<span class="{cls}" role="radio" aria-checked="{"true" if i == 1 else "false"}" data-press>{w}</span>')
    seg = "".join(f'<span class="{classes(i == 1 and "on")}">{ar(x, rtl)}</span>' for i, x in enumerate(("Soft", "Natural", "Firm")))
    return (f'<div class="pc-wrap" data-toggle="closed"><div class="{classes("pc", f"p-{platform}", state == "disabled" and "off")}">'
            f'<div class="hd"><span>{ar("Fountain pen", rtl)} <small>0.5 mm</small></span></div>'
            f'<div class="lb">{ar("Width", rtl)}</div><div class="ws" role="radiogroup">{"".join(ws)}</div>'
            f'<div class="lb">{ar("Opacity", rtl)}</div><div class="sl" role="slider" aria-valuenow="80"></div>'
            f'<div class="pr"><b>{ar("Pressure", rtl)}</b><div class="seg">{seg}</div></div></div></div>')
