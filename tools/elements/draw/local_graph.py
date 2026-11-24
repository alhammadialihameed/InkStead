# SPDX-License-Identifier: GPL-3.0-or-later
"""Local graph: the notes and files this note links with, one or two links deep."""

from ._common import classes, esc

AR = {
    "Local graph": "الرسم المحلي",
    "Pendulum": "البندول",
    "Lab 3: springs": "المختبر ٣",
    "Exam summary": "ملخص الامتحان",
    "Physics lab, p. 48": "مختبر الفيزياء ص ٤٨",
    "Lecture 4.pdf": "المحاضرة ٤.pdf",
    "Hooke's law": "قانون هوك",
    "Lab 5: damping": "المختبر ٥",
    "Note": "ملاحظة",
    "Handwriting page": "صفحة خط اليد",
    "File": "ملف",
    "Depth": "العمق",
    "Expand": "توسيع",
    "Open": "فتح",
    "Physics · note · 2 links": "الفيزياء · ملاحظة · رابطان",
    "Physics · PDF · not on this device": "الفيزياء · PDF · ليس على هذا الجهاز",
    "No links yet. Type [[ in this note to link it.": "لا روابط بعد. اكتب [[ في هذه الملاحظة لربطها.",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(n: str, rtl: bool) -> str:
    return n.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else n


# Drawn here (24 by 24, stroke 1.75): expand.
EXPAND = ('<svg class="lg-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M14 4.5h5.5V10 M19.5 4.5l-6 6 M10 19.5H4.5V14 '
          'M4.5 19.5l6-6"/></svg>')

CSS = """
.lg{position:relative;display:grid;gap:8px;width:100%;max-width:380px;font-family:var(--ui)}
.lg .lg-i{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.lg .top{display:flex;align-items:center;gap:8px}
.lg .dp{display:inline-flex;align-items:center;gap:4px;font:500 calc(var(--fs,17px)*.76)/1 var(--ui);color:var(--e-local-graph-depth)}
.lg .dp span{display:inline-grid;place-items:center;min-width:32px;min-height:32px;border-radius:var(--cr);cursor:pointer}
.lg .dp span.on{box-shadow:inset 0 0 0 1.5px var(--e-local-graph-depth-edge);font-weight:700}
.lg .ex{margin-inline-start:auto;display:inline-grid;place-items:center;width:40px;height:40px;border-radius:999px;
color:var(--e-local-graph-icon);cursor:pointer}
.lg svg.gr{display:block;width:100%;height:auto;overflow:visible}
.lg svg.gr .ln{stroke:var(--e-local-graph-line);stroke-width:1.5;fill:none}
.lg svg.gr .ln.d2{stroke-dasharray:3 3}
.lg svg.gr .nd{cursor:pointer}
.lg svg.gr .nd .sh{fill:var(--e-local-graph-node);stroke:var(--e-local-graph-node-edge);stroke-width:1.75;transition:transform .3s var(--spring)}
.lg svg.gr .nd text{fill:var(--e-local-graph-label);font:500 calc(var(--fs,17px)*.7) var(--ui);text-anchor:middle}
.lg svg.gr .nd.cur .sh{fill:var(--e-local-graph-current);stroke:var(--e-local-graph-current)}
.lg svg.gr .nd.cur text{fill:var(--e-local-graph-current-label);font-weight:700;font-size:calc(var(--fs,17px)*.8)}
.lg svg.gr .nd.hover .sh,.lg svg.gr .nd.pressed .sh{fill:var(--e-local-graph-hover)}
.lg svg.gr .nd.pressed .sh{stroke-width:2.5}
.lg svg.gr .nd .rg{fill:none;stroke:none;stroke-width:2.5}
.lg svg.gr .nd.sel .rg{stroke:var(--e-local-graph-ring)}
.lg svg.gr .nd.sel text{fill:var(--e-local-graph-card-title);font-weight:700}
.lg svg.gr .nd .fr{fill:none;stroke:none;stroke-width:2}
.lg svg.gr .nd.focused .fr{stroke:var(--e-local-graph-focus)}
.lg svg.gr .nd.off .sh{stroke:var(--e-local-graph-disabled);stroke-dasharray:3 2.5}
.lg .lgd{display:flex;flex-wrap:wrap;gap:4px 14px;font-size:calc(var(--fs,17px)*.72);color:var(--e-local-graph-legend)}
.lg .lgd span{display:inline-flex;align-items:center;gap:5px}
.lg .lgd svg{width:12px;height:12px;fill:none;stroke:var(--e-local-graph-legend-mark);stroke-width:1.75}
.lg .card{display:flex;align-items:center;gap:10px;padding:10px 12px;border-radius:var(--kr);background:var(--e-local-graph-card);
box-shadow:inset 0 0 0 1px var(--e-local-graph-card-edge),0 8px 24px rgba(0,0,0,.14);transition:transform .12s ease-out,opacity .12s}
.lg .card .tx{flex:1;min-width:0;display:grid;gap:2px}
.lg .card b{font:600 calc(var(--fs,17px)*.94)/1.25 var(--ui);color:var(--e-local-graph-card-title)}
.lg .card small{font-size:calc(var(--fs,17px)*.72);color:var(--e-local-graph-card-meta)}
.lg .card .op{display:inline-flex;align-items:center;min-height:36px;padding:0 16px;border-radius:var(--br);
background:var(--e-local-graph-open);color:var(--e-local-graph-open-label);font:600 calc(var(--fs,17px)*.82)/1 var(--ui);cursor:pointer}
.lg .card .op.dis{background:var(--e-local-graph-disabled-fill);color:var(--e-local-graph-disabled);cursor:default}
.lg .em{font-size:calc(var(--fs,17px)*.82);color:var(--e-local-graph-legend);text-align:center}
/* iPad and iPhone: the card with 16 pt corners, a capsule Open; the depth choice as small capsules. */
.lg.p-apple{--kr:16px;--br:999px;--cr:999px}
/* Material 3: the card with 12 dp corners, a 40 dp filled button; depth as a small segmented choice (8 dp). */
.lg.p-android{--kr:12px;--br:999px;--cr:8px}
.lg.p-android .card .op{min-height:40px}
/* HarmonyOS: the card with 16 vp corners and a capsule button. */
.lg.p-harmony{--kr:16px;--br:999px;--cr:8px}
"""

# id, label, kind, x, y
NODES = [("a", "Lab 3: springs", "note", 56, 40), ("b", "Exam summary", "note", 224, 38),
         ("c", "Physics lab, p. 48", "page", 60, 146), ("d", "Lecture 4.pdf", "file", 220, 144)]
DEPTH2 = [("e", "Hooke's law", "note", 38, 100, "a"), ("f", "Lab 5: damping", "note", 244, 98, "b")]
CX, CY = 140, 90

VARIANT_STATES = [
    ("v-full", "Full screen, two links deep"),
    ("v-empty", "No links yet"),
]


def shape(kind: str, x: float, y: float) -> str:
    if kind == "note":
        return f'<circle class="sh" cx="{x}" cy="{y}" r="10"/>'
    if kind == "page":
        return f'<rect class="sh" x="{x - 9}" y="{y - 9}" width="18" height="18" rx="4"/>'
    return f'<path class="sh" d="M{x} {y - 11}l11 11-11 11-11-11z"/>'


def node(nid: str, label: str, kind: str, x: float, y: float, rtl: bool, *mods, toggle: bool = False) -> str:
    sel = "sel" in mods
    ring = f'<circle class="rg" cx="{x}" cy="{y}" r="16"/>'
    focus = f'<circle class="fr" cx="{x}" cy="{y}" r="17"/>'
    return (f'<g class="{classes("nd", *mods)}" role="button" aria-label="{ar(label, rtl)}"'
            f'{" aria-pressed=" + chr(34) + "true" + chr(34) if sel else ""}{" data-toggle=" + chr(34) + "sel" + chr(34) if toggle else ""} data-press>'
            f'{ring}{focus}{shape(kind, x, y)}<text x="{x}" y="{y + 27}">{ar(label, rtl)}</text></g>')


def graph(rtl: bool, state: str = "rest", depth2: bool = False, alone: bool = False) -> str:
    lines, nodes = [], []
    if not alone:
        for nid, label, kind, x, y in NODES:
            lines.append(f'<line class="ln" x1="{CX}" y1="{CY}" x2="{x}" y2="{y}"/>')
            mods = []
            if nid == "a":
                mods += [state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused",
                         state in ("selected", "v-full") and "sel"]
            if nid == "d" and state == "disabled":
                mods += ["off", "sel"]
            nodes.append(node(nid, label, kind, x, y, rtl, *mods, toggle=nid == "a" and state == "rest"))
        if depth2:
            for nid, label, kind, x, y, parent in DEPTH2:
                px, py = next((n[3], n[4]) for n in NODES if n[0] == parent)
                lines.append(f'<line class="ln d2" x1="{px}" y1="{py}" x2="{x}" y2="{y}"/>')
                nodes.append(node(nid, label, kind, x, y, rtl))
    cur = (f'<g class="nd cur" role="img" aria-label="{ar("Pendulum", rtl)}"><circle class="sh" cx="{CX}" cy="{CY}" r="14"/>'
           f'<text x="{CX}" y="{CY + 32}">{ar("Pendulum", rtl)}</text></g>')
    return (f'<svg class="gr" viewBox="0 0 280 186" role="group" aria-label="{ar("Local graph", rtl)}">'
            f'{"".join(lines)}{"".join(nodes)}{cur}</svg>')


def legend(rtl: bool) -> str:
    marks = [('<circle cx="6" cy="6" r="4.5"/>', "Note"), ('<rect x="1.5" y="1.5" width="9" height="9" rx="2"/>', "Handwriting page"),
             ('<path d="M6 .8L11.2 6 6 11.2.8 6z"/>', "File")]
    return '<div class="lgd">' + "".join(
        f'<span><svg viewBox="0 0 12 12" aria-hidden="true">{m}</svg>{ar(w, rtl)}</span>' for m, w in marks) + "</div>"


def top(rtl: bool, depth: int, expand: bool = True) -> str:
    opts = "".join(f'<span class="{classes(d == depth and "on")}" role="radio" aria-checked="{str(d == depth).lower()}">'
                   f'{num(str(d), rtl)}</span>' for d in (1, 2))
    ex = f'<span class="ex" role="button" aria-label="{ar("Expand", rtl)}">{EXPAND}</span>' if expand else ""
    return f'<div class="top"><span class="dp" role="radiogroup" aria-label="{ar("Depth", rtl)}">{ar("Depth", rtl)}{opts}</span>{ex}</div>'


def card(rtl: bool, dis: bool = False) -> str:
    if dis:
        title, meta = "Lecture 4.pdf", "Physics · PDF · not on this device"
    else:
        title, meta = "Lab 3: springs", "Physics · note · 2 links"
    op = (f'<span class="{classes("op", dis and "dis")}" role="button"{" aria-disabled=" + chr(34) + "true" + chr(34) if dis else ""}'
          f'{"" if dis else " data-press"}>{ar("Open", rtl)}</span>')
    return f'<div class="card"><span class="tx"><b>{ar(title, rtl)}</b><small>{ar(meta, rtl)}</small></span>{op}</div>'


def wrap(platform: str, inner: str) -> str:
    return f'<div class="{classes("lg", f"p-{platform}")}">{inner}</div>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-full":
        return wrap(platform, top(rtl, 2, expand=False) + graph(rtl, "v-full", depth2=True) + card(rtl))
    if state == "v-empty":
        return wrap(platform, graph(rtl, alone=True) +
                    f'<p class="em">{ar("No links yet. Type [[ in this note to link it.", rtl)}</p>')
    body = top(rtl, 1) + graph(rtl, state) + legend(rtl)
    if state in ("selected", "disabled"):
        body += card(rtl, dis=state == "disabled")
    return wrap(platform, body)
