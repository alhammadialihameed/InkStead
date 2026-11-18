# SPDX-License-Identifier: GPL-3.0-or-later
"""Backlinks: notes that link here, as mention cards with the sentence around the link."""

from ._common import classes, esc

AR = {
    "Backlinks": "روابط واردة",
    "Lab 5: damping": "المختبر ٥: التخامد",
    "Exam summary": "ملخص الامتحان",
    "Physics lab, p. 48": "مختبر الفيزياء، ص ٤٨",
    "Mentions not linked yet": "إشارات غير مرتبطة بعد",
    "Daily note, 12 Nov": "ملاحظة يومية، ١٢ نوفمبر",
    "Link": "ربط",
    "Links from this note": "روابط من هذه الملاحظة",
    "Lab 3: springs": "المختبر ٣: النوابض",
    "Lecture 4.pdf": "المحاضرة ٤.pdf",
    "Broken links in this vault": "الروابط المعطلة في هذا المخزن",
    "Building index, 43 %": "بناء الفهرس، ٤٣ ٪",
    "No links yet": "لا روابط بعد",
    "Type [[ in any note, or use Link, to link to this one.": "اكتب [[ في أي ملاحظة، أو استخدم «ربط»، للربط بهذه الملاحظة.",
    "Read-only": "للقراءة فقط",
}

# Snippets: (before, link, after) in each language.
SNIPPETS = {
    "Lab 5: damping": {False: ("We repeat the method from ", "Pendulum", " with a shorter string."),
                       True: ("نعيد الطريقة من ", "البندول", " بخيط أقصر.")},
    "Exam summary": {False: ("Know the formula from ", "Pendulum", " by heart."),
                     True: ("احفظ الصيغة من ", "البندول", " عن ظهر قلب.")},
    "Physics lab, p. 48": {False: ("T = 1.79 s, as in ", "Pendulum", "."),
                           True: ("ت = ١٫٧٩ ث، كما في ", "البندول", ".")},
    "Daily note, 12 Nov": {False: ("Started the ", "pendulum", " write-up after lunch."),
                           True: ("بدأت كتابة تقرير ", "البندول", " بعد الغداء.")},
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(n: str, rtl: bool) -> str:
    return n.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else n


# From design/icons: note, pen, pdf. Drawn here (24 by 24, stroke 1.75): link, broken link, chevron.
PATHS = {
    "note": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 12h6 M9 15h6 M9 18h3",
    "pen": "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3",
    "pdf": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 13h1.5a1.25 1.25 0 0 1 0 2.5H9V13v5",
    "link": "M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1 M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1",
    "broken": "M9 4.5v2 M4.5 9h2 M15 19.5v-2 M19.5 15h-2 M11 8l2-2a3.5 3.5 0 0 1 5 5l-2 2 M13 16l-2 2a3.5 3.5 0 0 1-5-5l2-2",
    "next": "M9.5 5.5L16 12l-6.5 6.5",
}


def icon(name: str) -> str:
    flip = " flip" if name == "next" else ""
    return f'<svg class="bl-i{flip}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.bl{display:grid;gap:8px;width:100%;max-width:360px;font-family:var(--ui)}
.bl .bl-i{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
[dir=rtl] .bl .bl-i.flip{transform:scaleX(-1)}
.bl .hd{display:flex;align-items:baseline;gap:6px;padding:2px 2px 0;font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);
color:var(--e-backlinks-title)}
.bl .cd{position:relative;display:grid;gap:4px;padding:10px 12px;border-radius:var(--r);background:var(--e-backlinks-card);
box-shadow:inset 0 0 0 1px var(--e-backlinks-card-edge);cursor:pointer;transition:transform .12s ease-out}
.bl .cd::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-backlinks-note);opacity:0;
transition:opacity .12s;pointer-events:none}
.bl .cd.hover::after{opacity:.05}.bl .cd.pressed::after{opacity:.09}
.bl .cd.pressed{transform:scale(.98)}
.bl .cd.focused{outline:2px solid var(--e-backlinks-focus);outline-offset:2px}
.bl .cd .tt{display:flex;align-items:center;gap:8px;font:600 calc(var(--fs,17px)*.94)/1.3 var(--ui);color:var(--e-backlinks-note)}
.bl .cd .tt .bl-i{color:var(--e-backlinks-icon)}
.bl .cd .tt span{flex:1;min-width:0}
.bl .cd .sn{font:400 calc(var(--fs,17px)*.82)/1.45 var(--ui);color:var(--e-backlinks-snippet)}
.bl .cd mark{background:var(--e-backlinks-mark-fill);color:var(--e-backlinks-mark);font-weight:700;border-radius:4px;padding:0 3px}
.bl .cd .uw{font-weight:700;color:var(--e-backlinks-word);text-decoration:underline dotted var(--e-backlinks-word-line);
text-decoration-thickness:1.5px;text-underline-offset:3px}
.bl .cd .lk{display:inline-flex;align-items:center;gap:4px;min-height:36px;padding:0 10px;margin:-6px -6px -6px 0;border-radius:999px;
font:600 calc(var(--fs,17px)*.82)/1 var(--ui);color:var(--e-backlinks-action);cursor:pointer}
[dir=rtl] .bl .cd .lk{margin:-6px 0 -6px -6px}
.bl .cd .lk.dis{color:var(--e-backlinks-disabled);cursor:default}
.bl .cd .ro{font-weight:500;font-size:calc(var(--fs,17px)*.72);color:var(--e-backlinks-snippet)}
.bl .rw{display:flex;align-items:center;gap:8px;min-height:44px;padding:0 12px;border-radius:var(--r);background:var(--e-backlinks-card);
box-shadow:inset 0 0 0 1px var(--e-backlinks-card-edge);font-size:calc(var(--fs,17px)*.88);color:var(--e-backlinks-note)}
.bl .rw .bl-i{color:var(--e-backlinks-icon)}
.bl .rw span{flex:1}
.bl .rw.act span,.bl .rw.act .bl-i{color:var(--e-backlinks-action);font-weight:600}
.bl .ix{display:grid;gap:6px;font-size:calc(var(--fs,17px)*.76);color:var(--e-backlinks-title)}
.bl .ix .tr{height:4px;border-radius:2px;background:var(--e-backlinks-track);overflow:hidden}
.bl .ix .tr i{display:block;width:43%;height:100%;background:var(--e-backlinks-progress);border-radius:2px}
.bl .em{display:grid;gap:4px;padding:16px 8px;text-align:center;justify-items:center}
.bl .em b{font:600 calc(var(--fs,17px)*.94)/1.3 var(--ui);color:var(--e-backlinks-note)}
.bl .em span{font-size:calc(var(--fs,17px)*.82);color:var(--e-backlinks-title);max-width:28ch}
.bl .em .bl-i{width:28px;height:28px;color:var(--e-backlinks-icon)}
/* iPad and iPhone: cards with 12 pt corners in the inspector; pressing scales to 0.98. */
.bl.p-apple{--r:12px}
/* Material 3: outlined cards with 12 dp corners; ripple state layer. */
.bl.p-android{--r:12px}
.bl.p-android .cd.pressed{transform:none}
/* HarmonyOS: cards with 16 vp corners; the press effect darkens. */
.bl.p-harmony{--r:16px}
.bl.p-harmony .cd.pressed{transform:scale(.98)}
"""

VARIANT_STATES = [
    ("v-unlinked", "Not linked yet, with Link"),
    ("v-outgoing", "Links from this note"),
    ("v-indexing", "While the index builds"),
    ("v-empty", "No links yet"),
]


def snippet(title: str, rtl: bool, unlinked=False) -> str:
    a, w, b = SNIPPETS[title][rtl]
    mid = f'<span class="uw">{esc(w)}</span>' if unlinked else f"<mark>{esc(w)}</mark>"
    return f'<span class="sn">{esc(a)}{mid}{esc(b)}</span>'


def card(title: str, kind: str, rtl: bool, *mods, unlinked=False, link_dis=False) -> str:
    link = ""
    if unlinked:
        attrs = ' aria-disabled="true"' if link_dis else ""
        link = f'<span class="{classes("lk", link_dis and "dis")}" role="button"{attrs}>{icon("link")}{ar("Link", rtl)}</span>'
    ro = f'<span class="ro">{ar("Read-only", rtl)}</span>' if link_dis else ""
    return (f'<div class="{classes("cd", *mods)}" role="button" data-press><span class="tt">{icon(kind)}'
            f'<span>{ar(title, rtl)}</span>{ro}{link}</span>{snippet(title, rtl, unlinked)}</div>')


def head(label: str, n: str, rtl: bool) -> str:
    return f'<div class="hd" role="heading" aria-level="3">{ar(label, rtl)} <span>{num(n, rtl)}</span></div>'


def wrap(platform: str, inner: str) -> str:
    return f'<div class="{classes("bl", f"p-{platform}")}">{inner}</div>'


def variant(state: str, platform: str, rtl: bool) -> str:
    if state == "v-unlinked":
        return wrap(platform, head("Mentions not linked yet", "1", rtl) + card("Daily note, 12 Nov", "note", rtl, unlinked=True))
    if state == "v-outgoing":
        rows = "".join(f'<div class="rw" role="link">{icon(k)}<span>{ar(n, rtl)}</span>{icon("next")}</div>'
                       for k, n in (("note", "Lab 3: springs"), ("pdf", "Lecture 4.pdf")))
        broken = f'<div class="rw act" role="button">{icon("broken")}<span>{ar("Broken links in this vault", rtl)}</span></div>'
        return wrap(platform, head("Links from this note", "2", rtl) + rows + broken)
    if state == "v-indexing":
        bar = (f'<div class="ix" role="progressbar" aria-valuenow="43" aria-valuemin="0" aria-valuemax="100">'
               f'<span>{ar("Building index, 43 %", rtl)}</span><span class="tr"><i></i></span></div>')
        return wrap(platform, bar + head("Backlinks", "1", rtl) + card("Lab 5: damping", "note", rtl))
    empty = (f'<div class="em">{icon("link")}<b>{ar("No links yet", rtl)}</b>'
             f'<span>{ar("Type [[ in any note, or use Link, to link to this one.", rtl)}</span></div>')
    return wrap(platform, empty)


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state.startswith("v-"):
        return variant(state, platform, rtl)
    if state == "disabled":
        return wrap(platform, head("Mentions not linked yet", "1", rtl) +
                    card("Daily note, 12 Nov", "note", rtl, unlinked=True, link_dis=True))
    first = [state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused"]
    return wrap(platform, head("Backlinks", "2", rtl) + card("Lab 5: damping", "note", rtl, *first) +
                card("Physics lab, p. 48", "pen", rtl))
