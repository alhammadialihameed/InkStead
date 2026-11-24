# SPDX-License-Identifier: GPL-3.0-or-later
"""Outline: the headings of a notebook, a Markdown note, a PDF or an ePub, nested, with the one you are in marked."""

from ._common import classes, esc

AR = {
    "48 pages, grouped by your headings": "٤٨ صفحة، حسب عناوينك",
    "Lab 4: the pendulum": "المختبر ٤: البندول", "Measurements": "القياسات", "Next time": "المرة القادمة",
    "Lab 3: springs": "المختبر ٣: النوابض", "Hooke's law": "قانون هوك",
    "p.": "ص", "47": "٤٧", "48": "٤٨", "41": "٤١", "43": "٤٣",
    "Outline": "المخطط", "Pendulum lab report": "تقرير مختبر البندول", "Method": "الطريقة", "Results": "النتائج",
    "Error bars": "أشرطة الخطأ", "Conclusion": "الخلاصة",
    "Contents": "المحتويات", "1 Kinematics": "١ الحركة", "2 Forces": "٢ القوى", "2.1 Newton's laws": "٢٫١ قوانين نيوتن",
    "2.2 Friction": "٢٫٢ الاحتكاك", "Here": "هنا", "Your outline": "مخططك", "Exam questions": "أسئلة الامتحان",
    "12": "١٢", "34": "٣٤", "36": "٣٦", "112": "١١٢", "88": "٨٨",
    "Answers to exercises": "إجابات التمارين", "No page": "بلا صفحة",
    "A Brief History of Time": "تاريخ موجز للزمن", "38 % read · 3 h left": "قُرئ ٣٨ ٪ · بقي ٣ س",
    "Chapter 1: Our picture of the universe": "الفصل ١: صورتنا عن الكون", "Chapter 2: Space and time": "الفصل ٢: المكان والزمان",
    "Chapter 3: The expanding universe": "الفصل ٣: الكون المتمدد", "18 min": "١٨ د", "24 min": "٢٤ د", "9 min left": "بقي ٩ د",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.ol{display:grid;gap:2px;width:100%;max-width:340px;padding:2px;font-size:var(--fs,15px)}
.ol .ol-cap{font:500 calc(var(--fs,15px)*.8)/1.3 var(--ui);color:var(--e-outline-caption);padding:4px 10px 8px}
.ol .sec{font:600 calc(var(--fs,15px)*.8)/1.3 var(--ui);color:var(--e-outline-caption);padding:12px 10px 6px;letter-spacing:.03em;text-transform:uppercase}
[dir=rtl] .ol .sec{letter-spacing:0}
.ol-r{position:relative;display:flex;align-items:center;gap:8px;min-height:44px;padding:0 10px;cursor:pointer;color:var(--e-outline-heading)}
.ol-r .tx{flex:1;min-width:0;line-height:1.3;padding:6px 0}
.ol-r .tx small{display:block;font-size:.84em;color:var(--e-outline-page)}
.ol-r .pg{font-size:.86em;color:var(--e-outline-page);font-variant-numeric:tabular-nums;white-space:nowrap}
.ol-r .dc{flex:none;display:grid;place-items:center;width:20px;height:20px;color:var(--e-outline-disclosure);transition:transform .25s var(--spring)}
.ol-r .dc svg{width:16px;height:16px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.ol-r .dc.open{transform:rotate(90deg)}[dir=rtl] .ol-r .dc{transform:scaleX(-1)}[dir=rtl] .ol-r .dc.open{transform:rotate(90deg)}
.ol-r .sp{flex:none;width:20px}
.ol-r.l2{padding-inline-start:38px}
.ol-r.l2::before{content:"";position:absolute;inset-block:8px;inset-inline-start:20px;width:1px;background:var(--e-outline-indent)}
.ol-r.l1{font-weight:600}
.ol-r::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-outline-heading);opacity:0;transition:opacity .12s;pointer-events:none}
.ol-r.hover::after{opacity:.05}.ol-r.pressed::after{opacity:.1}
.ol-r.cur{background:var(--e-outline-current-fill);color:var(--e-outline-current-text);box-shadow:inset 0 0 0 1.5px var(--e-outline-current-edge)}
.ol-r.cur .pg,.ol-r.cur .dc,.ol-r.cur .tx small{color:var(--e-outline-current-text)}
.ol-r.cur.l2::before{display:none}
.ol-r .here{font:700 calc(var(--fs,15px)*.72)/1 var(--ui);letter-spacing:.04em;text-transform:uppercase;padding:4px 6px;border-radius:6px;
box-shadow:inset 0 0 0 1px currentColor}
[dir=rtl] .ol-r .here{letter-spacing:0}
.ol-r.focused{outline:2px solid var(--e-outline-focus);outline-offset:2px}
.ol-r.dis{cursor:default;color:var(--e-outline-disabled)}.ol-r.dis .pg{color:var(--e-outline-disabled)}
.ol-bk{display:flex;gap:12px;align-items:center;padding:6px 10px 10px}
.ol-bk .cv{display:block;width:40px;height:60px;flex:none;background:var(--e-outline-cover);box-shadow:inset 0 0 0 1px var(--e-outline-indent)}
.ol-bk b{display:block;font-weight:600;color:var(--e-outline-heading)}
.ol-bk small{display:block;font-size:.84em;color:var(--e-outline-page);margin:2px 0 6px}
.ol-bk .bar{display:block;height:4px;border-radius:999px;background:var(--e-outline-track);overflow:hidden}
.ol-bk .bar i{display:block;width:38%;height:100%;background:var(--e-outline-progress)}
/* iPad and iPhone: OutlineGroup rows in a sidebar list, 10 pt row corners, the chevron on the leading side. */
.p-apple .ol-r{border-radius:10px}.p-apple .ol-bk .cv{border-radius:3px}
/* Material 3: 28 dp full-round active indicator as in the navigation drawer, 56 dp rows on phones. */
.p-android .ol-r{border-radius:999px;min-height:48px}.p-android .ol-r.l1{font-weight:500}.p-android .ol-bk .cv{border-radius:4px}
/* HarmonyOS: 12 vp rows (HDS list), 48 vp tall. */
.p-harmony .ol-r{border-radius:12px;min-height:48px}.p-harmony .ol-r.l1{font-weight:500}.p-harmony .ol-bk .cv{border-radius:4px}
"""

CHEV = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9.5 6l6 6-6 6"/></svg>'


def row(text, rtl, *, level=1, page=None, cls="", open_=None, here=False, sub=None, data="", aria="") -> str:
    dc = (f'<span class="{classes("dc", open_ and "open")}">{CHEV}</span>' if open_ is not None else '<span class="sp"></span>')
    pg = f'<span class="pg">{tr("p.", rtl)} {tr(page, rtl)}</span>' if page else ""
    hr = f'<span class="here">{tr("Here", rtl)}</span>' if here else ""
    sb = f'<small>{tr(sub, rtl)}</small>' if sub else ""
    exp = f' aria-expanded="{str(bool(open_)).lower()}"' if open_ is not None else ""
    return (f'<div class="{classes("ol-r", f"l{level}", cls)}" role="treeitem" aria-level="{level}"{exp}{aria}{data}>'
            f'{dc if level == 1 else ""}<span class="tx">{tr(text, rtl)}{sb}</span>{hr}{pg}</div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = f"p-{platform}"
    if state == "v-markdown":
        rows = (row("Pendulum lab report", rtl, open_=True)
                + row("Method", rtl, level=2) + row("Results", rtl, level=2, cls="cur", aria=' aria-current="location"')
                + row("Error bars", rtl, level=2) + row("Conclusion", rtl, level=2))
        return f'<div class="ol {p}" role="tree"><div class="ol-cap">{tr("Outline", rtl)}</div>{rows}</div>'
    if state in ("v-pdf", "disabled"):
        dis = state == "disabled"
        rows = (row("1 Kinematics", rtl, page="12", open_=False) + row("2 Forces", rtl, page="34", open_=True)
                + row("2.1 Newton's laws", rtl, level=2, page="36")
                + row("2.2 Friction", rtl, level=2, page="41", cls="cur", here=True, aria=' aria-current="location"')
                + (row("Answers to exercises", rtl, page=None, cls="dis", sub="No page", aria=' aria-disabled="true"')
                   if dis else "")
                + f'<div class="sec">{tr("Your outline", rtl)}</div>' + row("Exam questions", rtl, page="112"))
        return f'<div class="ol {p}" role="tree"><div class="ol-cap">{tr("Contents", rtl)}</div>{rows}</div>'
    if state == "v-epub":
        head = (f'<div class="ol-bk"><span class="cv"></span><span><b>{tr("A Brief History of Time", rtl)}</b>'
                f'<small>{tr("38 % read · 3 h left", rtl)}</small><span class="bar"><i></i></span></span></div>')
        rows = (row("Chapter 1: Our picture of the universe", rtl, sub="18 min")
                + row("Chapter 2: Space and time", rtl, cls="cur", sub="9 min left", aria=' aria-current="location"')
                + row("Chapter 3: The expanding universe", rtl, sub="24 min"))
        return f'<div class="ol {p}" role="tree">{head}{rows}</div>'
    target = {"hover": "hover", "pressed": "pressed", "selected": "cur", "focused": "focused"}.get(state, "")
    cur_first = state != "selected"
    data = ' data-toggle="cur" data-press' if state == "rest" else ""
    rows = (row("Lab 4: the pendulum", rtl, page="47", open_=True, cls="cur" if cur_first else "",
                aria=' aria-current="page"' if cur_first else "")
            + row("Measurements", rtl, level=2, page="47") + row("Next time", rtl, level=2, page="48")
            + row("Lab 3: springs", rtl, page="41", open_=False, cls=target, data=data,
                  aria=' aria-current="page"' if target == "cur" else ""))
    return f'<div class="ol {p}" role="tree"><div class="ol-cap">{tr("48 pages, grouped by your headings", rtl)}</div>{rows}</div>'


VARIANT_STATES = [
    ("rest", "Pages by heading (Pages panel)"),
    ("v-markdown", "Markdown outline"),
    ("v-pdf", "PDF contents, with your own outline"),
    ("v-epub", "ePub contents"),
]
