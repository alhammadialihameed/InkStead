# SPDX-License-Identifier: GPL-3.0-or-later
"""Formula and graph: handwriting read as a formula, typed math on the page, and graphs with sliders."""

from ._common import classes, esc

AR = {
    "Formula": "الصيغة",
    "LaTeX": "LaTeX",
    "Evaluate": "احسب",
    "Solve for L": "حلّ لـ L",
    "Graph": "رسم بياني",
    "Copy LaTeX": "نسخ LaTeX",
    "Insert as formula": "إدراج كصيغة",
    "Functions": "الدوال",
    "Add function": "إضافة دالة",
    "Insert graph": "إدراج الرسم",
    "Check the formula: it ends in /": "تحقّق من الصيغة: تنتهي بـ /",
    "Edit graph": "تعديل الرسم",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.fg{display:grid;gap:12px;width:100%;max-width:400px;font-family:var(--ui)}
.fg-sheet{display:grid;gap:10px;padding:14px;border-radius:var(--r,24px);background:var(--e-formula-graph-sheet);
box-shadow:0 8px 24px rgba(0,0,0,.14);color:var(--e-formula-graph-text)}
.fg-lbl{font:500 calc(var(--fs,17px)*.72)/1.3 var(--ui);color:var(--e-formula-graph-label);letter-spacing:.02em}
.fg-prev{display:grid;place-items:center;min-height:72px;padding:10px;border-radius:12px;background:var(--e-formula-graph-preview);
color:var(--e-formula-graph-text)}
.fg-math{display:inline-flex;align-items:center;gap:.2em;font:italic 400 calc(var(--fs,17px)*1.35)/1 "Literata","Latin Modern Math",Georgia,serif;white-space:nowrap}
.fg-math .up{font-style:normal}
.fg-frac{display:inline-grid;text-align:center;font-size:.8em;vertical-align:middle}
.fg-frac span:first-child{border-bottom:1.5px solid currentColor;padding:0 .15em}
.fg-sqrt{display:inline-flex;align-items:center}
.fg-sqrt .bar{border-top:1.5px solid currentColor;padding-top:.08em}
.fg-field{display:flex;align-items:center;min-height:44px;padding:0 12px;border-radius:var(--fr,10px);background:var(--e-formula-graph-sheet);
box-shadow:inset 0 0 0 1px var(--e-formula-graph-field-edge);font:500 calc(var(--fs,17px)*.8)/1.3 ui-monospace,"SF Mono",Menlo,monospace;
color:var(--e-formula-graph-text);overflow:hidden;white-space:nowrap}
.fg-field.err{box-shadow:inset 0 0 0 2px var(--e-formula-graph-error)}
.fg-err{font-size:calc(var(--fs,17px)*.76);color:var(--e-formula-graph-error);font-weight:600}
.fg-acts{display:flex;flex-wrap:wrap;gap:2px 4px;margin-inline-start:-10px}
.fg-act{min-height:var(--ah,36px);display:inline-flex;align-items:center;padding:0 10px;border-radius:var(--ar,999px);
color:var(--e-formula-graph-action);font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui)}
.fg-act.dis{color:var(--e-formula-graph-disabled)}
.fg-fn{display:flex;align-items:center;gap:8px;font-size:calc(var(--fs,17px)*.88)}
.fg-fn i{width:12px;height:12px;border-radius:999px;flex:none;background:var(--c);box-shadow:0 0 0 1.5px var(--e-formula-graph-sheet),0 0 0 2.5px var(--e-formula-graph-field-edge)}
.fg-fn .fg-math{font-size:calc(var(--fs,17px)*.95)}
.fg-sl{display:grid;grid-template-columns:auto 1fr auto;align-items:center;gap:12px;min-height:44px}
.fg-sl .nm{font:italic 600 calc(var(--fs,17px)*.95)/1 "Literata",Georgia,serif}
.fg-sl .val{font-size:calc(var(--fs,17px)*.82);color:var(--e-formula-graph-label);font-variant-numeric:tabular-nums}
.fg-trk{position:relative;height:var(--th,4px);border-radius:999px;background:var(--e-formula-graph-track)}
.fg-trk b{position:absolute;inset-block:0;inset-inline-start:0;width:62%;border-radius:999px;background:var(--e-formula-graph-fill)}
.fg-trk .th{position:absolute;top:50%;inset-inline-start:62%;width:var(--kw,24px);height:var(--kh,24px);margin-inline-start:calc(var(--kw,24px)/-2);
transform:translateY(-50%);border-radius:var(--kr,999px);background:var(--e-formula-graph-thumb);
box-shadow:inset 0 0 0 1.5px var(--e-formula-graph-thumb-edge),0 1px 3px rgba(0,0,0,.2);transition:inset-inline-start .3s var(--spring),width .15s}
.fg-trk.pressed .th{--kw:calc(var(--kw0,24px) + 4px)}
.fg-trk.focused .th{outline:2px solid var(--e-formula-graph-focus);outline-offset:2px}
.fg-trk.moved b{width:35%}.fg-trk.moved .th{inset-inline-start:35%}
.fg-plot{position:relative;border-radius:10px;background:var(--c-page);box-shadow:inset 0 0 0 1px var(--c-outline);overflow:hidden}
.fg-plot svg{display:block;width:100%;height:auto}
.fg-plot .grid{stroke:var(--e-formula-graph-grid);stroke-width:1}
.fg-plot .axis{stroke:var(--e-formula-graph-axis);stroke-width:1.5}
.fg-plot text{fill:var(--e-formula-graph-axis);font:500 11px var(--ui)}
.fg-plot .c1{fill:none;stroke:var(--e-formula-graph-curve-1);stroke-width:2.5;stroke-linecap:round}
.fg-plot .c2{fill:none;stroke:var(--e-formula-graph-curve-2);stroke-width:2.5;stroke-linecap:round}
.fg-plot .mk{fill:var(--c-page);stroke:var(--e-formula-graph-axis);stroke-width:2}
.fg-plot .tipbg{fill:var(--e-formula-graph-tip)}.fg-plot .tiptx{fill:var(--e-formula-graph-tip-text);font-weight:600}
.fg-plot .tipdot{fill:var(--e-formula-graph-tip)}
.fg-page{position:relative;display:grid;gap:14px;justify-items:start;padding:18px 16px;border-radius:12px;background:var(--c-page);
box-shadow:inset 0 0 0 1px var(--c-outline)}
.fg-page .fg-math{color:var(--e-formula-graph-formula)}
.fg-page .fg-math{font-size:calc(var(--pg,17px)*1.35)}
.fg-page .hw{font:italic 400 calc(var(--pg,17px)*1.2)/1 "Literata",Georgia,serif;color:var(--c-ink-blue)}
.fg-obj{position:relative;padding:6px 10px}
.fg-obj .h{display:none;position:absolute;width:10px;height:10px;border-radius:999px;background:var(--e-formula-graph-handle);
box-shadow:0 0 0 2px var(--e-formula-graph-handle-ring)}
.fg-obj.sel{outline:1.5px solid var(--e-formula-graph-handle)}
.fg-obj.sel .h{display:block}
.fg-obj .h.a{top:-6px;inset-inline-start:-6px}.fg-obj .h.b{top:-6px;inset-inline-end:-6px}
.fg-obj .h.c{bottom:-6px;inset-inline-start:-6px}.fg-obj .h.d{bottom:-6px;inset-inline-end:-6px}
.fg-page .fg-plot{width:100%;background:transparent;box-shadow:none}
/* The sheet is each platform's sheet (24 pt corners on iPad and iPhone, 28 dp on Android, 32 vp on HarmonyOS);
   the sliders take each platform's slider shape: iOS 4 pt track and round thumb, Material 3 Expressive 16 dp track
   with a bar thumb, HarmonyOS 4 vp track and round thumb. */
.fg.p-apple{--r:24px;--fr:10px;--ah:36px;--ar:999px;--th:4px;--kw:24px;--kw0:24px;--kh:24px;--kr:999px}
.fg.p-android{--r:28px;--fr:4px;--ah:40px;--ar:20px;--th:16px;--kw:4px;--kw0:4px;--kh:40px;--kr:2px}
.fg.p-android .fg-trk .th{box-shadow:none;background:var(--e-formula-graph-fill)}
.fg.p-harmony{--r:32px;--fr:20px;--ah:36px;--ar:999px;--th:4px;--kw:20px;--kw0:20px;--kh:20px;--kr:999px}
"""


def formula(rtl: bool) -> str:
    return ('<span class="fg-math" dir="ltr">T <span class="up">=</span> 2π<span class="fg-sqrt"><span class="up">√</span>'
            '<span class="bar"><span class="fg-frac"><span>L</span><span>g</span></span></span></span></span>')


def plot(two: bool = False, tip: bool = False, labels: bool = True) -> str:
    grid = "".join(f'<path class="grid" d="M{x} 10V170"/>' for x in range(40, 300, 40))
    grid += "".join(f'<path class="grid" d="M20 {y}H300"/>' for y in range(30, 170, 30))
    c1 = '<path class="c1" d="M30 150C60 110 90 90 130 76S220 52 290 40"/>'
    c2 = '<path class="c2" d="M30 120L290 72"/>' if two else ""
    marks = '<circle class="mk" cx="30" cy="150" r="4"/>'
    if two:
        marks += '<circle class="mk" cx="152" cy="98" r="4.5"/>'
    t = ""
    if tip:
        t = ('<circle class="tipdot" cx="200" cy="58" r="5"/><rect class="tipbg" x="140" y="18" width="104" height="24" rx="6"/>'
             '<text class="tiptx" x="192" y="34" text-anchor="middle">L 1.20, T 2.20</text>')
    lab = ('<text x="292" y="166" text-anchor="end">L</text><text x="26" y="22">T</text>' if labels else "")
    return (f'<div class="fg-plot"><svg viewBox="0 0 300 180" aria-hidden="true">{grid}'
            '<path class="axis" d="M20 160H300 M30 170V10"/>'
            f'{c1}{c2}{marks}{t}{lab}</svg></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    root = f'fg p-{platform}'
    if state == "formula":
        return (f'<div class="{root}"><div class="fg-sheet"><span class="fg-lbl">{ar("Formula", rtl)}</span>'
                f'<div class="fg-prev">{formula(rtl)}</div><span class="fg-lbl">{ar("LaTeX", rtl)}</span>'
                '<div class="fg-field" dir="ltr">T = 2\\pi\\sqrt{\\frac{L}{g}}</div>'
                f'<div class="fg-acts"><span class="fg-act" role="button">{ar("Evaluate", rtl)}</span>'
                f'<span class="fg-act" role="button">{ar("Solve for L", rtl)}</span><span class="fg-act" role="button">{ar("Graph", rtl)}</span>'
                f'<span class="fg-act" role="button">{ar("Copy LaTeX", rtl)}</span><span class="fg-act" role="button">{ar("Insert as formula", rtl)}</span></div></div></div>')
    if state == "selected":
        return (f'<div class="{root}"><div class="fg-page"><span class="hw" dir="ltr">T = 2π √(L/g)</span>'
                f'<span class="fg-obj sel" role="img" aria-label="T equals 2 pi root of L over g">{formula(rtl)}'
                '<span class="h a"></span><span class="h b"></span><span class="h c"></span><span class="h d"></span></span></div></div>')
    if state in ("sheet", "pressed", "focused", "disabled"):
        trk = classes("fg-trk", state == "pressed" and "pressed", state == "focused" and "focused")
        two = state != "sheet"
        fn2 = ('<div class="fg-fn" style="--c:var(--e-formula-graph-curve-2)"><i></i><span class="fg-math" dir="ltr">T = 0.18 L + 1.9</span></div>'
               if two else "")
        err = ""
        if state == "disabled":
            err = (f'<div class="fg-field err" dir="ltr">T = L /</div><span class="fg-err">{ar("Check the formula: it ends in /", rtl)}</span>')
        add_cls = classes("fg-act", state == "disabled" and "dis")
        dis = ' aria-disabled="true"' if state == "disabled" else ""
        return (f'<div class="{root}"><div class="fg-sheet"><span class="fg-lbl">{ar("Functions", rtl)}</span>'
                f'<div class="fg-fn" style="--c:var(--e-formula-graph-curve-1)"><i></i>{formula(rtl)}</div>{fn2}{err}'
                f'<div class="fg-sl"><span class="nm">g</span><span class="{trk}" role="slider" aria-label="g" aria-valuenow="9.81" '
                f'data-toggle="moved" data-press><b></b><span class="th"></span></span><span class="val">9.81</span></div>'
                f'{plot(two=two)}<div class="fg-acts"><span class="{add_cls}" role="button"{dis}>{ar("Add function", rtl)}</span>'
                f'<span class="fg-act" role="button">{ar("Insert graph", rtl)}</span></div></div></div>')
    # rest and hover: the graph on the page.
    return (f'<div class="{root}"><div class="fg-page"><div class="fg-obj" style="width:100%" role="img" '
            f'aria-label="Graph of T against L">{plot(two=True, tip=state == "hover")}</div></div></div>')


VARIANT_STATES = [("formula", "Formula preview"), ("selected", "Formula on the page"), ("sheet", "Graph with sliders"),
                  ("rest", "Graph on the page")]
