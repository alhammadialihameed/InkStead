# SPDX-License-Identifier: GPL-3.0-or-later
"""Template tile: a paper template in the Add page sheet, or a Markdown template card in the New note gallery."""

from ._common import classes, esc

AR = {
    "Blank": "فارغ",
    "Lined": "مسطر",
    "Grid": "مربعات",
    "Dotted": "نقاط",
    "Lecture notes": "ملاحظات محاضرة",
    "Date, course and three questions": "التاريخ والمقرر وثلاثة أسئلة",
    "Meeting": "اجتماع",
    "Who came, what was decided, next steps": "من حضر وما تقرر والخطوات التالية",
    "Weekly review": "مراجعة أسبوعية",
    "Can't read this template": "تعذّرت قراءة هذا القالب",
}

PAPERS = [("Blank", ""), ("Lined", "lined"), ("Grid", "grid"), ("Dotted", "dot")]


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.tt-set{display:flex;flex-wrap:wrap;gap:14px 12px;padding:6px 4px}
.tt{position:relative;display:grid;justify-items:center;gap:6px;cursor:pointer;font:500 calc(var(--fs,17px)*.76)/1.2 var(--ui);
color:var(--e-template-tile-name)}
.tt .pv{position:relative;width:60px;aspect-ratio:210/297;background-color:var(--e-template-tile-page);
box-shadow:inset 0 0 0 1px var(--e-template-tile-edge);transition:box-shadow .2s ease-out,transform .12s ease-out}
.tt .pv.lined{background-image:repeating-linear-gradient(to bottom,transparent 0 7px,var(--e-template-tile-line) 7px 8px);background-position:0 10px}
.tt .pv.grid{background-image:linear-gradient(var(--e-template-tile-line) 1px,transparent 1px),linear-gradient(90deg,var(--e-template-tile-line) 1px,transparent 1px);background-size:8px 8px}
.tt .pv.dot{background-image:radial-gradient(var(--e-template-tile-line) 1.2px,transparent 1.4px);background-size:8px 8px}
.tt .pv::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-template-tile-name);opacity:0;transition:opacity .12s}
.tt.hover .pv::after{opacity:.05}.tt.pressed .pv::after{opacity:.09}
.tt.focused .pv{outline:2px solid var(--e-template-tile-focus);outline-offset:5px}
.tt-ck{position:absolute;top:-7px;inset-inline-end:-7px;width:22px;height:22px;border-radius:999px;display:grid;place-items:center;
background:var(--e-template-tile-check-fill);color:var(--e-template-tile-check);transform:scale(0);transition:transform .2s var(--spring)}
.tt-ck svg{width:14px;height:14px;fill:none;stroke:currentColor;stroke-width:3;stroke-linecap:round;stroke-linejoin:round}
.tt.sel{font-weight:700}
.tt.sel .pv{box-shadow:inset 0 0 0 1px var(--e-template-tile-edge),0 0 0 3px var(--e-template-tile-ring)}
.tt.sel .tt-ck,.mc.sel .tt-ck{transform:scale(1)}
/* Markdown template cards */
.mc-set{display:grid;gap:10px;width:100%;max-width:360px}
.mc{position:relative;display:flex;gap:12px;align-items:flex-start;padding:12px 14px;cursor:pointer;background:var(--e-template-tile-card);
box-shadow:inset 0 0 0 1px var(--e-template-tile-edge);transition:background .2s ease-out,box-shadow .2s ease-out,transform .12s ease-out}
.mc::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-template-tile-name);opacity:0;transition:opacity .12s;pointer-events:none}
.mc.hover::after{opacity:.05}.mc.pressed::after{opacity:.09}
.mc.focused{outline:2px solid var(--e-template-tile-focus);outline-offset:2px}
.mc>svg{flex:none;width:22px;height:22px;margin-top:1px;fill:none;stroke:var(--e-template-tile-card-title);stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.mc span.tx{display:grid;gap:2px;min-width:0}
.mc b{font:600 calc(var(--fs,17px)*.94)/1.3 var(--ui);color:var(--e-template-tile-card-title)}
.mc small{font:400 calc(var(--fs,17px)*.8)/1.3 var(--ui);color:var(--e-template-tile-card-line)}
.mc .tt-ck{top:-7px}
.mc.sel{background:var(--e-template-tile-selected-fill);box-shadow:inset 0 0 0 2px var(--e-template-tile-ring)}
.mc.sel b,.mc.sel small,.mc.sel>svg{color:var(--e-template-tile-selected-text);stroke:var(--e-template-tile-selected-text)}
.mc.dis{cursor:default;box-shadow:inset 0 0 0 1px var(--e-template-tile-disabled)}
.mc.dis b,.mc.dis small{color:var(--e-template-tile-disabled)}.mc.dis>svg{stroke:var(--e-template-tile-disabled)}
/* iOS: paper tiles with 6 pt page corners and the check badge; cards with 16 pt corners; pressing scales to 0.97. */
.p-apple .pv{border-radius:6px}.p-apple .mc{border-radius:16px}.p-apple .tt.pressed .pv,.p-apple .mc.pressed{transform:scale(.97)}
/* Material 3: 8 dp page corners; cards 12 dp (medium shape), ripple. */
.p-android .pv{border-radius:8px}.p-android .mc{border-radius:12px}.p-android .mc b{font-weight:500}
/* HarmonyOS: 8 vp page corners; cards 16 vp, press effect. */
.p-harmony .pv{border-radius:8px}.p-harmony .mc{border-radius:16px}.p-harmony .mc b{font-weight:500}
"""

CHECK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
NOTE = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 12h6 M9 15h6 M9 18h3"/></svg>'

VARIANT_STATES = [
    ("selected", "Paper templates, Lined chosen"),
    ("v-markdown", "Markdown template cards"),
]


def papers(platform: str, rtl: bool, state: str) -> str:
    out = []
    for i, (name, pat) in enumerate(PAPERS):
        target = i == 1
        sel = target and state == "selected"
        cls = classes("tt", sel and "sel", target and state in ("hover", "pressed", "focused") and state)
        data = ' data-toggle="sel" data-press' if target and state == "rest" else ""
        out.append(f'<span class="{cls}" role="radio" aria-checked="{str(sel).lower()}"{data}>'
                   f'<span class="pv {pat}"><span class="tt-ck">{CHECK}</span></span>{tr(name, rtl)}</span>')
    return f'<div class="tt-set p-{platform}" role="radiogroup">{"".join(out)}</div>'


def card(title, line, rtl, *, cls="", sel=False, dis=False) -> str:
    aria = f'role="radio" aria-checked="{str(sel).lower()}"' + (' aria-disabled="true"' if dis else "")
    return (f'<div class="{classes("mc", sel and "sel", dis and "dis", cls)}" {aria}>{NOTE}'
            f'<span class="tx"><b>{tr(title, rtl)}</b><small>{tr(line, rtl)}</small></span><span class="tt-ck">{CHECK}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = platform
    if state == "v-markdown":
        return (f'<div class="mc-set p-{p}" role="radiogroup">{card("Lecture notes", "Date, course and three questions", rtl, sel=True)}'
                f'{card("Meeting", "Who came, what was decided, next steps", rtl)}</div>')
    if state == "disabled":
        broken = card("Weekly review", "Can't read this template", rtl, dis=True)
        return (f'<div class="mc-set p-{p}" role="radiogroup">{card("Lecture notes", "Date, course and three questions", rtl)}'
                f'{broken}</div>')
    return papers(p, rtl, state)
