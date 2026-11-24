# SPDX-License-Identifier: GPL-3.0-or-later
"""Link suggestions: notes to link to while typing [[, headings after #, and the Simple editor's note picker."""

from ._common import classes, esc

AR = {
    "See": "انظر",
    "Suggestions": "اقتراحات",
    "Pendulum": "البندول",
    "Penicillin": "البنسلين",
    "Pen lists": "قوائم الأقلام",
    "Physics": "الفيزياء",
    "Biology": "الأحياء",
    "Inbox": "الوارد",
    "Create note": "إنشاء ملاحظة",
    "Headings in The pendulum": "العناوين في البندول",
    "The pendulum": "البندول",
    "Method": "الطريقة",
    "Results": "النتائج",
    "Error in the period": "الخطأ في الزمن الدوري",
    "Discussion": "النقاش",
    "Link to a note": "ربط بملاحظة",
    "Search your notes": "ابحث في ملاحظاتك",
    "Recent": "الأخيرة",
    "Exam summary": "ملخص الامتحان",
    "Lab 5: damping": "المختبر ٥: التخامد",
    "Physics lab": "مختبر الفيزياء",
    "Paste a web address": "لصق عنوان ويب",
    "No note is called “Pendulm”.": "لا توجد ملاحظة باسم «Pendulm».",
    "Create “Pendulm” in Physics": "إنشاء «Pendulm» في الفيزياء",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons: note, pdf, plus, search, pen. Drawn here (24 by 24, stroke 1.75): link, return.
PATHS = {
    "note": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 12h6 M9 15h6 M9 18h3",
    "pdf": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 13h1.5a1.25 1.25 0 0 1 0 2.5H9V13v5",
    "pen": "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3",
    "plus": "M12 5v14 M5 12h14",
    "search": "M10.5 4.5a6 6 0 1 1 0 12 6 6 0 0 1 0-12z M15 15l5 5",
    "link": "M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1 M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1",
    "return": "M19 5.5v6a3 3 0 0 1-3 3H6 M9.5 11L6 14.5 9.5 18",
}


def icon(name: str, cls: str = "ls-i") -> str:
    flip = " flip" if name == "return" else ""
    return f'<svg class="{cls}{flip}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.ls-wrap{display:grid;gap:6px;width:100%;max-width:340px;font-family:var(--ui)}
.ls-ctx{font:400 var(--fs,17px)/1.4 var(--ui);color:var(--c-on-surface)}
.ls-ctx b{font-weight:400;color:var(--c-on-surface-muted)}
.ls-ctx i{display:inline-block;width:2px;height:1.1em;vertical-align:-3px;background:var(--c-accent)}
.ls{display:grid;padding:var(--pad);border-radius:var(--r);background:var(--e-link-suggestions-panel);
box-shadow:inset 0 0 0 1px var(--e-link-suggestions-edge),0 10px 30px rgba(0,0,0,.16);color:var(--e-link-suggestions-name);
transition:opacity .12s ease-out}
.ls .ls-i{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
[dir=rtl] .ls .ls-i.flip{transform:scaleX(-1)}
.ls .sec{padding:8px 12px 4px;font:600 calc(var(--fs,17px)*.72)/1.3 var(--ui);color:var(--e-link-suggestions-section)}
.ls .rw{position:relative;display:flex;align-items:center;gap:10px;min-height:var(--rh);padding:4px 12px;border-radius:var(--ir);
font-size:calc(var(--fs,17px)*.94);line-height:1.25;cursor:pointer}
.ls .rw .ic{color:var(--e-link-suggestions-icon);display:inline-flex}
.ls .rw .nm{flex:1;min-width:0;overflow-wrap:anywhere}
.ls .rw .nm b{font-weight:700;color:var(--e-link-suggestions-match)}
.ls .rw .fd{font-size:calc(var(--fs,17px)*.72);color:var(--e-link-suggestions-folder);white-space:nowrap}
.ls .rw .rk{display:none;color:var(--e-link-suggestions-ready-text)}
.ls .rw.ready{background:var(--e-link-suggestions-ready-fill);color:var(--e-link-suggestions-ready-text);
box-shadow:inset 0 0 0 1.5px var(--e-link-suggestions-ready-edge)}
.ls .rw.ready .nm b,.ls .rw.ready .fd,.ls .rw.ready .ic{color:var(--e-link-suggestions-ready-text)}
.ls .rw.ready .rk{display:inline-flex}
.ls .rw.hover,.ls .rw.pressed{background:var(--e-link-suggestions-hover)}
.ls .rw.pressed{transform:scale(.99)}
.ls .rw.focused{outline:2px solid var(--e-link-suggestions-focus);outline-offset:-2px}
.ls .rw.mk{color:var(--e-link-suggestions-create);font-weight:600}
.ls .rw.mk .ic{color:var(--e-link-suggestions-create)}
.ls .rw.dis,.ls .rw.dis .ic{color:var(--e-link-suggestions-disabled);cursor:default}
.ls .rw .lv{font:600 calc(var(--fs,17px)*.72)/1 var(--mono);color:var(--e-link-suggestions-folder);min-width:2.2em}
.ls .rw.l3{padding-inline-start:30px}
.ls .rw.ready .lv{color:var(--e-link-suggestions-ready-text)}
.ls .sep{height:1px;margin:4px 12px;background:var(--e-link-suggestions-edge)}
.ls .fld{display:flex;align-items:center;gap:8px;min-height:40px;margin:6px 6px 4px;padding:0 10px;border-radius:var(--fr);
background:var(--e-link-suggestions-field);box-shadow:inset 0 0 0 1px var(--e-link-suggestions-field-edge);
color:var(--e-link-suggestions-placeholder);font-size:calc(var(--fs,17px)*.94)}
.ls .fld .ls-i{color:var(--e-link-suggestions-placeholder)}
.ls .ttl{padding:8px 12px 2px;font:600 var(--fs,17px)/1.3 var(--ui);color:var(--e-link-suggestions-name)}
.ls .none{padding:8px 12px 4px;font-size:calc(var(--fs,17px)*.88);color:var(--e-link-suggestions-folder)}
/* iOS 26: the floating list in the menu shape: 16 pt corners, 44 pt rows with 10 pt row corners. */
.ls.p-apple{--pad:5px;--r:16px;--ir:10px;--rh:44px;--fr:10px}
/* Material 3: a dropdown menu, 4 dp corners, 48 dp items, no row corners (the ready row keeps a small corner for its edge). */
.ls.p-android{--pad:8px 0;--r:4px;--ir:2px;--rh:48px;--fr:28px}
.ls.p-android .rw{border-radius:0}.ls.p-android .rw.ready{border-radius:2px}
/* HarmonyOS: a popup with 16 vp corners, 48 vp rows with 8 vp corners. */
.ls.p-harmony{--pad:4px;--r:16px;--ir:8px;--rh:48px;--fr:20px}
"""

ROWS = [("note", "Pendulum", "Physics", "Pen", "dulum"), ("note", "Penicillin", "Biology", "Pen", "icillin"),
        ("pen", "Pen lists", "Inbox", "Pen", " lists")]
# Arabic names with the typed letters (بن) in the middle: before, matched, after.
ARABIC_MATCH = {"Pendulum": ("ال", "بن", "دول"), "Penicillin": ("ال", "بن", "سلين"), "Pen lists": ("", "بن", "ود القوائم")}

VARIANT_STATES = [
    ("v-heading", "Link to a heading"),
    ("v-picker", "Note picker (Simple editor)"),
    ("v-none", "No match"),
]


def row(kind: str, name: str, folder: str, rtl: bool, *mods, matched=True) -> str:
    if rtl:
        a, m, b = ARABIC_MATCH.get(name, ("", "", AR.get(name, name)))
        nm = f"{esc(a)}<b>{esc(m)}</b>{esc(b)}" if matched else ar(name, rtl)
    else:
        typed = name[:3]
        nm = f"<b>{esc(typed)}</b>{esc(name[3:])}" if matched else esc(name)
    ready = "ready" in mods
    return (f'<div class="{classes("rw", *mods)}" role="option" aria-selected="{str(ready).lower()}" data-press>'
            f'<span class="ic">{icon(kind)}</span><span class="nm">{nm}</span>'
            f'<span class="fd">{ar(folder, rtl)}</span><span class="rk">{icon("return")}</span></div>')


def create(label: str, rtl: bool, *mods) -> str:
    return (f'<div class="{classes("rw mk", *mods)}" role="option" aria-selected="false">'
            f'<span class="ic">{icon("plus")}</span><span class="nm">{label}</span></div>')


def panel(platform: str, inner: str, rtl: bool, label: str = "Suggestions") -> str:
    return f'<div class="{classes("ls", f"p-{platform}")}" role="listbox" aria-label="{ar(label, rtl)}">{inner}</div>'


def context(rtl: bool, typed: str) -> str:
    return f'<div class="ls-ctx" aria-hidden="true">{ar("See", rtl)} <b>[[</b>{esc(typed)}<i></i></div>'


def picker(platform: str, rtl: bool, dis: bool) -> str:
    rows = "".join(row(k, n, f, rtl, matched=False) for k, n, f in
                   (("note", "Exam summary", "Physics"), ("note", "Lab 5: damping", "Physics"), ("pen", "Physics lab", "Physics")))
    paste = (f'<div class="{classes("rw", dis and "dis")}" role="button"{" aria-disabled=" + chr(34) + "true" + chr(34) if dis else ""}>'
             f'<span class="ic">{icon("link")}</span><span class="nm">{ar("Paste a web address", rtl)}</span></div>')
    inner = (f'<div class="ttl">{ar("Link to a note", rtl)}</div><div class="fld" role="searchbox">{icon("search")}'
             f'{ar("Search your notes", rtl)}</div><div class="sec">{ar("Recent", rtl)}</div>{rows}<div class="sep"></div>{paste}')
    return panel(platform, inner, rtl, "Link to a note")


def variant(state: str, platform: str, rtl: bool) -> str:
    if state == "v-heading":
        heads = [("#", "Method", False, "ready"), ("##", "Results", False, ""), ("###", "Error in the period", True, ""),
                 ("##", "Discussion", False, "")]
        rows = "".join(
            f'<div class="{classes("rw", mod, deep and "l3")}" role="option" aria-selected="{str(mod == "ready").lower()}">'
            f'<span class="lv">{lv}</span><span class="nm">{ar(h, rtl)}</span><span class="rk">{icon("return")}</span></div>'
            for lv, h, deep, mod in heads)
        inner = f'<div class="sec">{ar("Headings in The pendulum", rtl)}</div>{rows}'
        return f'<div class="ls-wrap">{context(rtl, ar("The pendulum", rtl) + "#")}{panel(platform, inner, rtl)}</div>'
    if state == "v-picker":
        return f'<div class="ls-wrap">{picker(platform, rtl, False)}</div>'
    inner = (f'<div class="none">{ar("No note is called “Pendulm”.", rtl)}</div>'
             + create(ar("Create “Pendulm” in Physics", rtl), rtl, "ready"))
    return f'<div class="ls-wrap">{context(rtl, "Pendulm")}{panel(platform, inner, rtl)}</div>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state.startswith("v-"):
        return variant(state, platform, rtl)
    if state == "disabled":
        return f'<div class="ls-wrap">{picker(platform, rtl, True)}</div>'
    ready = 1 if state == "next" else 0
    rows = []
    for i, (kind, name, folder, _, _) in enumerate(ROWS):
        mods = ["ready" if i == ready else "", state == "hover" and i == 2 and "hover",
                state == "pressed" and i == 2 and "pressed"]
        rows.append(row(kind, name, folder, rtl, *mods))
    create_label = f'{ar("Create note", rtl)} “{"بن" if rtl else "pen"}”'
    rows.append(create(create_label, rtl, state == "focused" and "focused"))
    typed = "بن" if rtl else "pen"
    return f'<div class="ls-wrap">{context(rtl, typed)}{panel(platform, "".join(rows), rtl)}</div>'
