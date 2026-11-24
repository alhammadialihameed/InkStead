# SPDX-License-Identifier: GPL-3.0-or-later
"""Pen box: saved pens in named groups, each tile with a stroke in that pen; watercolor adds its settings."""

from ._common import classes, esc

AR = {
    "Ink": "حبر", "Brushes": "فُرَش", "Black": "أسود", "Blue": "أزرق", "Notes": "ملاحظات", "Marker": "تحديد",
    "Sky wash": "سماء مائية", "Ballpoint · 0.5": "جاف · ٠٫٥", "Fountain · 0.7": "حبر · ٠٫٧", "Pencil · 0.4": "رصاص · ٠٫٤",
    "Highlighter · 8": "فسفوري · ٨", "Watercolor · 6": "مائي · ٦", "Save this pen": "حفظ هذا القلم",
    "Width": "السُّمك", "6 mm": "٦ مم", "Wetness": "البلل", "60 %": "٦٠٪", "Paper texture": "ملمس الورق",
    "Smooth": "ناعم", "Cold press": "خشن قليلًا", "Rough": "خشن", "Saved pens": "الأقلام المحفوظة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.pbw{display:grid;gap:8px;width:100%;max-width:380px;padding:12px;border-radius:16px;background:var(--c-surface-raised);font-size:var(--fs,15px)}
.pbw .gl{font-size:.8em;font-weight:600;letter-spacing:.02em;color:var(--e-pen-box-label)}
.pbw .tiles{display:grid;grid-template-columns:repeat(auto-fill,minmax(var(--tw),1fr));gap:8px}
.pbw .pt{position:relative;display:grid;align-content:start;gap:2px;padding:8px 10px;border-radius:var(--r);background:var(--e-pen-box-tile);
box-shadow:inset 0 0 0 1px var(--e-pen-box-tile-edge);color:var(--e-pen-box-name);font-weight:600;line-height:1.25;cursor:pointer;
transition:transform .3s var(--spring),box-shadow .2s ease-out,background .12s ease-out;overflow-wrap:anywhere}
.pbw .pt small{font-size:.8em;font-weight:500;color:var(--e-pen-box-kind)}
.pbw .pt svg{display:block;width:100%;height:20px;margin-bottom:2px;overflow:visible}
.pbw .pt svg path{fill:none;stroke-linecap:round}
[dir=rtl] .pbw .pt svg{transform:scaleX(-1)}
.pbw .pt.sel{background:var(--e-pen-box-selected-fill);color:var(--e-pen-box-selected-text);box-shadow:inset 0 0 0 1.5px var(--e-pen-box-selected-edge)}
.pbw .pt.sel small{color:var(--e-pen-box-selected-text)}
.pbw .pt.hover{background:var(--e-pen-box-highlight)}
.pbw .pt.pressed{transform:translateY(-3px);box-shadow:inset 0 0 0 1px var(--e-pen-box-tile-edge),0 8px 20px rgba(0,0,0,.18)}
.pbw .pt.focused{outline:2px solid var(--e-pen-box-focus);outline-offset:2px}
.pbw .add{display:grid;place-items:center;min-height:64px;border-radius:var(--r);color:var(--e-pen-box-add);cursor:pointer;
background-image:repeating-linear-gradient(90deg,var(--e-pen-box-tile-edge) 0 5px,transparent 5px 9px),repeating-linear-gradient(90deg,var(--e-pen-box-tile-edge) 0 5px,transparent 5px 9px),
repeating-linear-gradient(0deg,var(--e-pen-box-tile-edge) 0 5px,transparent 5px 9px),repeating-linear-gradient(0deg,var(--e-pen-box-tile-edge) 0 5px,transparent 5px 9px);
background-size:100% 1.5px,100% 1.5px,1.5px 100%,1.5px 100%;background-position:0 0,0 100%,0 0,100% 0;background-repeat:no-repeat}
.pbw .add svg{width:24px;height:24px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round}
.pbw .add.off{color:var(--e-pen-box-disabled);cursor:default;
background-image:repeating-linear-gradient(90deg,var(--e-pen-box-disabled) 0 5px,transparent 5px 9px),repeating-linear-gradient(90deg,var(--e-pen-box-disabled) 0 5px,transparent 5px 9px),
repeating-linear-gradient(0deg,var(--e-pen-box-disabled) 0 5px,transparent 5px 9px),repeating-linear-gradient(0deg,var(--e-pen-box-disabled) 0 5px,transparent 5px 9px)}
.pbw .set{display:grid;gap:4px;margin-top:4px}
.pbw .set .hd{display:flex;flex-wrap:wrap;justify-content:space-between;gap:0 10px;font-weight:600;color:var(--e-pen-box-name)}
.pbw .set .hd span{font-weight:500;color:var(--e-pen-box-kind);font-variant-numeric:tabular-nums}
.pbw .trk{position:relative;height:4px;margin:10px 9px;border-radius:2px;background:var(--e-pen-box-track)}
.pbw .trk i{position:absolute;inset-block:0;inset-inline-start:0;width:var(--v);border-radius:2px;background:var(--e-pen-box-fill)}
.pbw .trk b{position:absolute;top:50%;inset-inline-start:var(--v);width:18px;height:18px;margin:-9px 0 0 -9px;border-radius:999px;background:var(--e-pen-box-fill)}
[dir=rtl] .pbw .trk b{margin:-9px -9px 0 0}
.pbw .chips{display:flex;flex-wrap:wrap;gap:6px}
.pbw .chips span{min-height:36px;display:inline-flex;align-items:center;padding:0 12px;border-radius:999px;font-weight:500;color:var(--e-pen-box-name);
box-shadow:inset 0 0 0 1px var(--e-pen-box-tile-edge)}
.pbw .chips span.sel{background:var(--e-pen-box-selected-fill);color:var(--e-pen-box-selected-text);box-shadow:inset 0 0 0 1.5px var(--e-pen-box-selected-edge)}
/* iPad and iPhone: tiles with 12 pt corners. */
.pbw.p-apple{--r:12px;--tw:92px}
/* Android: Material 3 outlined cards with 16 dp corners. */
.pbw.p-android{--r:16px;--tw:96px}
/* HarmonyOS: tiles with 12 vp corners on a 16 vp panel. */
.pbw.p-harmony{--r:12px;--tw:90px}
"""

WAVE = "M4 12c14-8 24 6 38 0s22-8 34 0"


def sample(ink: str, width: float, wash: bool = False) -> str:
    if wash:
        return (f'<svg viewBox="0 0 80 20" aria-hidden="true"><path d="{WAVE}" style="stroke:var(--e-pen-box-ink-blue);stroke-width:11"/>'
                f'<path d="{WAVE}" style="stroke:var(--e-pen-box-ink-light-blue);stroke-width:8"/></svg>')
    return f'<svg viewBox="0 0 80 20" aria-hidden="true"><path d="{WAVE}" style="stroke:var(--e-pen-box-{ink});stroke-width:{width}"/></svg>'


PLUS = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14 M5 12h14"/></svg>'


def tile(name, kind, svg, cls, rtl, attrs=""):
    return (f'<span class="{classes("pt", cls)}" role="radio" aria-label="{ar(name, rtl)}, {ar(kind, rtl)}"{attrs}>'
            f'{svg}{ar(name, rtl)}<small>{ar(kind, rtl)}</small></span>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    wrap = classes("pbw", f"p-{platform}")
    dis = state == "disabled"
    off = ' aria-disabled="true"' if dis else ""
    add = (f'<span class="{classes("add", dis and "off")}" role="button" aria-label="{ar("Save this pen", rtl)}"'
           f'{off}>{PLUS}</span>')
    if state == "selected":
        tiles = (tile("Marker", "Highlighter · 8", sample("hl-yellow", 9), "", rtl, ' aria-checked="false"')
                 + tile("Sky wash", "Watercolor · 6", sample("", 0, wash=True), "sel", rtl, ' aria-checked="true"') + add)

        def track(label, value, v):
            return (f'<div class="set"><div class="hd">{ar(label, rtl)}<span>{ar(value, rtl)}</span></div>'
                    f'<div class="trk" role="slider" aria-label="{ar(label, rtl)}" aria-valuetext="{ar(value, rtl)}" style="--v:{v}">'
                    f'<i></i><b></b></div></div>')
        chips = "".join(f'<span class="{classes(i == 1 and "sel")}" role="radio" aria-checked="{str(i == 1).lower()}">{ar(c, rtl)}</span>'
                        for i, c in enumerate(["Smooth", "Cold press", "Rough"]))
        return (f'<div class="{wrap}" role="radiogroup" aria-label="{ar("Saved pens", rtl)}"><div class="gl">{ar("Brushes", rtl)}</div>'
                f'<div class="tiles">{tiles}</div>{track("Width", "6 mm", "30%")}{track("Wetness", "60 %", "60%")}'
                f'<div class="set"><div class="hd">{ar("Paper texture", rtl)}</div><div class="chips">{chips}</div></div></div>')
    pens = [("Black", "Ballpoint · 0.5", sample("ink-black", 1.8)), ("Blue", "Fountain · 0.7", sample("ink-blue", 2.4)),
            ("Notes", "Pencil · 0.4", sample("ink-gray", 1.5))]
    tiles = []
    for i, (name, kind, svg) in enumerate(pens):
        cls = classes(i == 1 and "sel", i == 2 and state == "hover" and "hover", i == 2 and state == "pressed" and "pressed",
                      i == 2 and state == "focused" and "focused")
        attrs = f' aria-checked="{str(i == 1).lower()}"' + (' data-toggle="sel"' if i < 2 else "") + (" data-press" if i == 2 else "")
        tiles.append(tile(name, kind, svg, cls, rtl, attrs))
    return (f'<div class="{wrap}" role="radiogroup" aria-label="{ar("Saved pens", rtl)}"><div class="gl">{ar("Ink", rtl)}</div>'
            f'<div class="tiles">{"".join(tiles)}{add}</div></div>')


VARIANT_STATES = [
    ("rest", "Pen tiles in a named group"),
    ("selected", "Watercolor (M12): width, wetness, paper texture"),
]
