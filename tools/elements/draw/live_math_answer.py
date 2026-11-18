# SPDX-License-Identifier: GPL-3.0-or-later
"""Live math answer: answers after = on handwritten math, their card, the trace, what changed and problems."""

from ._common import classes, esc

AR = {
    "Read as": "قُرئت كـ",
    "Uses": "تستخدم",
    "Keep as ink": "إبقاء كحبر",
    "Copy": "نسخ",
    "Hide": "إخفاء",
    "2 of 4": "٢ من ٤",
    "Previous answer": "الإجابة السابقة",
    "Next answer": "الإجابة التالية",
    "Trace: t": "التتبّع: t",
    "Done": "تم",
    "comes from": "يأتي من",
    "t changed · 4 answers updated": "تغيّر t · تحدّثت ٤ إجابات",
    "Undefined": "غير معرّف",
    "Loop": "حلقة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


UP = '<svg class="lm-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 15l6-6 6 6"/></svg>'
DOWN = '<svg class="lm-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 9l6 6 6-6"/></svg>'

CSS = """
.lm{display:grid;gap:12px;width:100%;max-width:420px;font-family:var(--ui)}
.lm-page{position:relative;display:grid;gap:2px;padding:14px 16px;border-radius:12px;background-color:var(--c-page);
background-image:linear-gradient(to bottom,transparent calc(100% - 1px),var(--c-template-line) calc(100% - 1px));
background-size:100% calc(var(--pg,17px)*2.1);background-position:0 4px;box-shadow:inset 0 0 0 1px var(--c-outline)}
.lm-ln{display:flex;align-items:baseline;flex-wrap:wrap;gap:.25em;min-height:calc(var(--pg,17px)*2.1);align-items:center;
font:italic 400 calc(var(--pg,17px)*1.1)/1.2 "Literata",Georgia,serif;color:var(--c-ink-black);transition:opacity .3s ease-out}
.lm-ln .nm{padding:0 .15em;border-radius:3px;background:var(--e-live-math-answer-name-mark)}
.lm-ln .ans{position:relative;font:600 calc(var(--pg,17px)*1.05)/1.2 var(--ui);font-style:normal;color:var(--e-live-math-answer-answer);
padding:0 .2em;border-radius:6px;cursor:pointer;font-variant-numeric:tabular-nums}
.lm-ln .ans.ring{box-shadow:0 0 0 2px var(--e-live-math-answer-ring)}
.lm-ln .ans.dash{box-shadow:none;outline:2px dashed var(--e-live-math-answer-ring);outline-offset:1px}
.lm-ln .ans.hover{background:rgba(0,0,0,.05)}
.lm-ln .ans.pressed{background:rgba(0,0,0,.09);transform:scale(.97)}
.lm-ln .ans.focused{outline:2px solid var(--e-live-math-answer-page-focus);outline-offset:3px}
.lm-ln .nm.ring{box-shadow:0 0 0 2px var(--e-live-math-answer-ring)}
.lm-ln .nm.dash{outline:2px dashed var(--e-live-math-answer-ring);outline-offset:1px}
.lm-ln .pb{font:600 calc(var(--pg,17px)*.95)/1.2 var(--ui);font-style:normal;color:var(--e-live-math-answer-problem);
background:var(--e-live-math-answer-problem-plate);padding:1px 6px;border-radius:6px;
text-decoration:underline dotted;text-decoration-thickness:2px;text-underline-offset:3px}
.lm-page.fade .lm-ln:not(.keep){opacity:.3}
.lm-card{display:grid;gap:8px;padding:12px 14px;border-radius:var(--r,20px);background:var(--e-live-math-answer-card);
box-shadow:inset 0 0 0 1.5px var(--e-live-math-answer-card-edge),0 10px 28px rgba(0,0,0,.18);color:var(--e-live-math-answer-result);
transform-origin:30% 0;transition:transform .25s ease-out,opacity .25s ease-out}
.lm-card.out{transform:scale(.94);opacity:0}
.lm-card .top{display:flex;align-items:center;gap:6px}
.lm-card .res{flex:1;font:700 calc(var(--fs,17px)*1.2)/1.2 var(--ui);font-variant-numeric:tabular-nums}
.lm-card .cnt{font-size:calc(var(--fs,17px)*.72);color:var(--e-live-math-answer-working);font-variant-numeric:tabular-nums}
.lm-card .stp{width:32px;height:32px;display:grid;place-items:center;border-radius:999px;color:var(--e-live-math-answer-step)}
.lm-card .stp.dis{color:var(--e-live-math-answer-step-disabled)}
.lm-card .wk{font:500 calc(var(--fs,17px)*.76)/1.4 ui-monospace,"SF Mono",Menlo,monospace;color:var(--e-live-math-answer-working)}
.lm-card .row{display:flex;align-items:center;flex-wrap:wrap;gap:6px;font-size:calc(var(--fs,17px)*.76);color:var(--e-live-math-answer-working)}
.lm-card .chip{padding:2px 8px;border-radius:999px;background:var(--e-live-math-answer-chip);color:var(--e-live-math-answer-chip-text);
font:italic 500 calc(var(--fs,17px)*.82)/1.3 "Literata",Georgia,serif}
.lm-card .acts{display:flex;flex-wrap:wrap;gap:4px;margin-inline-start:-8px}
.lm-card .act{min-height:var(--ah,36px);display:inline-flex;align-items:center;padding:0 10px;border-radius:var(--ar,999px);
color:var(--e-live-math-answer-action);font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui)}
.lm-card .act.focused{outline:2px solid var(--e-live-math-answer-focus);outline-offset:2px}
.lm-i{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.lm-tr{display:inline-flex;align-items:center;flex-wrap:wrap;gap:4px;margin-inline-start:10px;padding:3px 8px;border-radius:8px;
background:var(--e-live-math-answer-card);box-shadow:inset 0 0 0 1.5px var(--e-live-math-answer-card-edge);
color:var(--e-live-math-answer-result);font:500 calc(var(--fs,17px)*.76)/1.3 var(--ui);font-style:normal;font-variant-numeric:tabular-nums}
.lm-tr .pill{padding:0 6px;border-radius:999px;background:var(--e-live-math-answer-pill);color:var(--e-live-math-answer-pill-text);font-weight:700}
.lm-tr .cf{color:var(--e-live-math-answer-working)}
.lm-head{display:flex;align-items:center;justify-content:space-between;gap:10px;padding:6px 6px 6px 14px;border-radius:999px;
background:var(--e-live-math-answer-card);box-shadow:inset 0 0 0 1.5px var(--e-live-math-answer-card-edge);
font:600 calc(var(--fs,17px)*.88)/1.2 var(--ui);color:var(--e-live-math-answer-result)}
.lm-head .act{color:var(--e-live-math-answer-action);padding:6px 10px}
.lm-lbl{justify-self:start;padding:4px 10px;border-radius:999px;background:var(--e-live-math-answer-problem-plate);
color:var(--e-live-math-answer-label);font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui)}
/* The answer card is the popover of each platform: 24 pt corners on iPad and iPhone (solid Liquid Glass fallback),
   16 dp on Android with Material text buttons 40 dp tall, 20 vp on HarmonyOS with capsule text buttons. */
.lm.p-apple{--r:24px;--ah:36px;--ar:999px}
.lm.p-android{--r:16px;--ah:40px;--ar:20px}
.lm.p-harmony{--r:20px;--ah:36px;--ar:999px}
"""


def ln(body: str, keep: bool = False) -> str:
    return f'<div class="{classes("lm-ln", keep and "keep")}" dir="ltr">{body}</div>'


def nm(x: str, cls: str = "") -> str:
    return f'<span class="{classes("nm", cls)}">{x}</span>'


def ans(x: str, cls: str = "", toggle: bool = False) -> str:
    t = ' data-toggle="ring" data-press' if toggle else ""
    return f'<span class="{classes("ans", cls)}" role="button" aria-label="Answer {x}"{t}>{x}</span>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    acls = {"hover": "hover", "pressed": "pressed", "focused": "focused", "card": "ring", "card-focused": "ring",
            "disabled": "ring"}.get(state, "")
    changed = state == "changed"
    tr = state == "trace"
    t_name = nm("t", "dash" if changed else "")
    a_cls = "ring" if changed else ""
    lines = [
        ln(f'{t_name} = 17.4', keep=tr),
        ln(f'{nm("n")} = 10'),
        ln(f'{nm("T")} = t / n = {ans("1.74", a_cls)}'
           + (f'<span class="lm-tr"><span class="cf">{ar("comes from", rtl)}</span> 17.4 / 10 = <span class="pill">1.74</span></span>'
              if tr else ""), keep=tr),
        ln(f'{nm("g")} = 4π²L / T² = {ans("10.4", acls or a_cls, toggle=state == "rest")}', keep=tr),
    ]
    if state == "errors":
        lines = [
            ln(f'{nm("g")} = 4π²L / T² = {ans("10.4")}'),
            ln(f'{nm("k")} = g / (L − 0.80) = <span class="pb">{ar("Undefined", rtl)}</span>'),
            ln(f'{nm("m")} = 7.9 × V = <span class="pb">?</span>'),
            ln(f'{nm("a")} = b + 1 = <span class="pb">{ar("Loop", rtl)}</span>'),
            ln(f'{nm("L", "dash")} = 0.80 &nbsp; {nm("L", "dash")} = 0.75'),
        ]
    page = f'<div class="{classes("lm-page", tr and "fade")}">{"".join(lines)}</div>'
    extra = ""
    if state in ("card", "card-focused", "disabled"):
        down_cls = classes("stp", state == "disabled" and "dis")
        dis = ' aria-disabled="true"' if state == "disabled" else ""
        keep_cls = classes("act", state == "card-focused" and "focused")
        extra = (f'<div class="lm-card" role="dialog" aria-label="g ≈ 10.4"><div class="top"><span class="res" dir="ltr">g ≈ 10.4 m/s²</span>'
                 f'<span class="cnt">{ar("2 of 4", rtl)}</span><span class="stp" role="button" aria-label="{ar("Previous answer", rtl)}">{UP}</span>'
                 f'<span class="{down_cls}" role="button" aria-label="{ar("Next answer", rtl)}"{dis}>{DOWN}</span></div>'
                 f'<span class="wk" dir="ltr">4 × 9.87 × 0.80 / 1.74² = 10.4</span>'
                 f'<span class="row">{ar("Read as", rtl)} <span class="wk" dir="ltr">g = \\frac{{4\\pi^2 L}}{{T^2}}</span></span>'
                 f'<span class="row">{ar("Uses", rtl)} <span class="chip">L</span><span class="chip">T</span></span>'
                 f'<span class="acts"><span class="{keep_cls}" role="button">{ar("Keep as ink", rtl)}</span>'
                 f'<span class="act" role="button">{ar("Copy", rtl)}</span><span class="act" role="button">{ar("Hide", rtl)}</span></span></div>')
    if tr:
        page = (f'<div class="lm-head"><span>{ar("Trace: t", rtl)}</span><span class="act" role="button">{ar("Done", rtl)}</span></div>'
                + page)
    if changed:
        extra = f'<span class="lm-lbl">{ar("t changed · 4 answers updated", rtl)}</span>'
    return f'<div class="{classes("lm", f"p-{platform}")}">{page}{extra}</div>'


VARIANT_STATES = [("rest", "Inline answer"), ("card", "Answer card"), ("trace", "Trace"), ("changed", "What changed"),
                  ("errors", "Problems: undefined, can't read, loop, the same name twice")]
