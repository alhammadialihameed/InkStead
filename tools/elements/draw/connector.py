# SPDX-License-Identifier: GPL-3.0-or-later
"""Connector: a line between two shapes on the page or whiteboard that stays attached when they move."""

from ._common import classes, esc

AR = {
    "pulls": "يسحب",
    "Rectangle": "مستطيل",
    "Circle": "دائرة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.cn-page{position:relative;width:100%;max-width:340px;height:170px;border-radius:12px;background:var(--c-page);
box-shadow:inset 0 0 0 1px var(--c-outline);overflow:hidden;font-family:var(--ui)}
.cn-page svg.cn-ink{position:absolute;inset:0;width:100%;height:100%}
.cn-page .cn-shape{fill:none;stroke:var(--e-connector-shape);stroke-width:2}
.cn-page .cn-line{fill:none;stroke:var(--e-connector-line);stroke-width:2;stroke-linecap:round;stroke-linejoin:round;
transition:d .3s var(--spring)}
.cn-page .cn-focus{fill:none;stroke:var(--e-connector-focus);stroke-width:2;display:none}
.cn-page.focused .cn-focus{display:block}
.cn-page .cn-pt{fill:var(--e-connector-point-fill);stroke:var(--e-connector-point);stroke-width:1.5;opacity:0;transition:opacity .12s ease-out}
.cn-page .cn-act{fill:var(--e-connector-point-active);opacity:0;transition:opacity .12s ease-out,r .3s var(--spring)}
.cn-page .cn-hd{fill:var(--e-connector-handle);stroke:var(--e-connector-point-fill);stroke-width:2;display:none}
.cn-page.pts .cn-pt{opacity:1}
.cn-page.pressed .cn-pt{opacity:1}.cn-page.pressed .cn-act{opacity:1}
.cn-page.sel .cn-hd{display:block}
.cn-page .cn-lbl{position:absolute;top:var(--ly,58px);left:50%;transform:translate(-50%,-50%);padding:1px 6px;border-radius:4px;
background:var(--e-connector-label-plate);color:var(--e-connector-label);font:400 calc(var(--pg,17px)*.82)/1.3 "Literata",Georgia,serif;
white-space:nowrap}
.cn-page.dis{cursor:default}
/* Handles follow each platform's selection handles: round on iPad and iPhone, round with a 2 dp page ring on Android,
   round on HarmonyOS. The line and shapes are page content and look the same everywhere. */
.cn-page.p-apple .cn-hd{r:6}.cn-page.p-android .cn-hd{r:7}.cn-page.p-harmony .cn-hd{r:6}
"""

# Rectangle on the leading side, circle on the trailing side, connector between them.
PATHS = {
    "straight": "M118 85 L218 85",
    "elbow": "M73 115 L73 140 L258 140 L258 125",
    "curved": "M118 85 C150 40 190 40 218 72",
}
ARROWS = {
    "straight": "M209 79 L218 85 L209 91",
    "elbow": "M252 133 L258 125 L264 133",
    "curved": "M207 70 L218 72 L214 61",
}
POINTS = [(73, 55), (118, 85), (73, 115), (28, 85)]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    kind = {"v-elbow": "elbow", "v-curved": "curved"}.get(state, "straight")
    pressed = state == "connecting"
    cls = classes("cn-page", f"p-{platform}", state in ("hover", "connecting") and "pts", pressed and "pressed",
                  state == "selected" and "sel", state == "focused" and "focused", state == "disabled" and "dis")
    pts = "".join(f'<circle class="cn-pt" cx="{x}" cy="{y}" r="5"/>' for x, y in POINTS)
    end = {"straight": (218, 85), "elbow": (258, 125), "curved": (218, 72)}[kind]
    start = {"straight": (118, 85), "elbow": (73, 115), "curved": (118, 85)}[kind]
    handles = "".join(f'<circle class="cn-hd" cx="{x}" cy="{y}" r="6"/>' for x, y in (start, end))
    label = ""
    if kind == "curved" or state in ("rest", "selected", "focused"):
        ly = "50px" if kind == "curved" else "85px"
        label = f'<span class="cn-lbl" style="--ly:{ly}">{ar("pulls", rtl)}</span>'
    name = f'{ar("Rectangle", rtl)} → {ar("Circle", rtl)}'
    aria = f'role="img" aria-label="{name}"' + (' aria-disabled="true"' if state == "disabled" else "")
    return (
        f'<div class="{cls}" {aria} data-toggle="pts" data-press>'
        '<svg class="cn-ink" viewBox="0 0 340 170" preserveAspectRatio="xMinYMid meet" aria-hidden="true">'
        '<rect class="cn-shape" x="28" y="55" width="90" height="60" rx="6"/>'
        '<circle class="cn-shape" cx="258" cy="85" r="40"/>'
        f'<path class="cn-line" d="{PATHS[kind]}"/><path class="cn-line" d="{ARROWS[kind]}"/>'
        '<rect class="cn-focus" x="108" y="66" width="120" height="38" rx="8"/>'
        f'{pts}<circle class="cn-act" cx="118" cy="85" r="7"/>{handles}</svg>{label}</div>'
    )


VARIANT_STATES = [("rest", "Straight, with an arrow and a label"), ("v-elbow", "Elbow"), ("v-curved", "Curved")]
