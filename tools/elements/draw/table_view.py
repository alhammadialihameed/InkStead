# SPDX-License-Identifier: GPL-3.0-or-later
"""Table view: a folder's notes as a table of their properties, with filters, a column menu, cards and a list."""

from ._common import classes, esc

AR = {
    "Lab reports": "تقارير المختبر",
    "Table": "جدول",
    "tag is lab": "الوسم: مختبر",
    "Add filter": "إضافة مرشح",
    "Name": "الاسم",
    "Status": "الحالة",
    "Due": "الموعد",
    "Pendulum": "البندول",
    "Lab 5: damping": "المختبر ٥: التخامد",
    "Exam summary": "ملخص الامتحان",
    "In progress": "قيد العمل",
    "To do": "للقيام",
    "Done": "تم",
    "14 Nov": "١٤ نوفمبر",
    "17 Nov": "١٧ نوفمبر",
    "21 Nov": "٢١ نوفمبر",
    "Tasks: 3 of 5 done": "المهام: ٣ من ٥ تمت",
    "Sort ascending": "ترتيب تصاعدي",
    "Sort descending": "ترتيب تنازلي",
    "Filter by this": "التصفية بهذا",
    "Group by": "التجميع حسب",
    "Type: Text": "النوع: نص",
    "Hide column": "إخفاء العمود",
    "Name always shows": "الاسم يظهر دائمًا",
    "Measured five lengths, three times each.": "قيست خمسة أطوال، ثلاث مرات لكل منها.",
    "Shorter string, same method.": "خيط أقصر، الطريقة نفسها.",
    "Formulas to know by heart.": "صيغ للحفظ.",
    "More": "المزيد",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons: plus, chevron-down, more, check. Drawn here (24 by 24, stroke 1.75): filter, status, sort arrows,
# group, eye-off.
PATHS = {
    "plus": "M12 5v14 M5 12h14",
    "chev": "M6 9.5l6 6 6-6",
    "filter": "M4 5.5h16l-6 7.5v5l-4 2v-7z",
    "prog": "M12 3.5a8.5 8.5 0 1 1 0 17 8.5 8.5 0 0 1 0-17z M12 3.5v8.5h8.5",
    "todo": "M12 3.5a8.5 8.5 0 1 1 0 17 8.5 8.5 0 0 1 0-17z",
    "done": "M12 3.5a8.5 8.5 0 1 1 0 17 8.5 8.5 0 0 1 0-17z M8 12.5l3 3 5-6",
    "up": "M12 19V5 M6.5 10.5L12 5l5.5 5.5",
    "down": "M12 5v14 M6.5 13.5L12 19l5.5-5.5",
    "group": "M4 5h16v5H4z M4 14h16v5H4z",
    "type": "M5 6.5v-2h14v2 M12 4.5v15 M9 19.5h6",
    "hide": "M4 4l16 16 M10 6.2A9.6 9.6 0 0 1 12 6c5 0 8.5 6 8.5 6a15 15 0 0 1-2.6 3.3 M14.1 14.1A3 3 0 0 1 9.9 9.9 M6.6 8.1A15 15 0 0 0 3.5 12s3.5 6 8.5 6a8.6 8.6 0 0 0 3.6-.8",
}
STATUS = {"In progress": "prog", "To do": "todo", "Done": "done"}


def icon(name: str) -> str:
    return f'<svg class="tv-i" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


MORE = ('<svg class="tv-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 12h.01 M12 12h.01 M18 12h.01" '
        'stroke-width="2.5"/></svg>')

CSS = """
.tv{display:grid;gap:8px;flex:1 1 100%;width:100%;min-width:0;contain:inline-size;max-width:440px;padding:10px;border-radius:var(--r);background:var(--e-table-view-container);
box-shadow:inset 0 0 0 1px var(--e-table-view-edge);font-family:var(--ui);color:var(--e-table-view-cell)}
.tv .tv-i{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.tv .hd{display:flex;align-items:center;gap:6px;min-width:0}
.tv .hd b{flex:1;min-width:0;font:600 calc(var(--fs,17px)*.94)/1.25 var(--ui);color:var(--e-table-view-title)}
.tv .vb{display:inline-flex;align-items:center;gap:2px;min-height:36px;padding:0 8px;border-radius:999px;
font:600 calc(var(--fs,17px)*.82)/1 var(--ui);color:var(--e-table-view-action);cursor:pointer}
.tv .mo{display:inline-grid;place-items:center;width:36px;height:36px;border-radius:999px;color:var(--e-table-view-action)}
.tv .fl{display:flex;flex-wrap:wrap;gap:6px;align-items:center}
.tv .fc{display:inline-flex;align-items:center;gap:4px;height:30px;padding:0 10px 0 8px;border-radius:var(--cr);
background:var(--e-table-view-filter-fill);color:var(--e-table-view-filter-label);box-shadow:inset 0 0 0 1.5px var(--e-table-view-filter-edge);
font:500 calc(var(--fs,17px)*.76)/1 var(--ui)}
.tv .fc .tv-i{width:15px;height:15px}
.tv .af{display:inline-flex;align-items:center;gap:4px;min-height:30px;padding:0 6px;font:600 calc(var(--fs,17px)*.76)/1 var(--ui);
color:var(--e-table-view-action)}
.tv .af .tv-i{width:16px;height:16px}
.tv .sc{overflow-x:auto;contain:inline-size}
.tv table{width:100%;border-collapse:separate;border-spacing:0;font-size:calc(var(--fs,17px)*.82)}
.tv th{padding:6px;text-align:start;white-space:nowrap;font:600 calc(var(--fs,17px)*.7)/1.2 var(--ui);color:var(--e-table-view-header);
border-bottom:1.5px solid var(--e-table-view-header-line)}
.tv th.srt{color:var(--e-table-view-header-sorted)}
.tv th.srt .tv-i{width:13px;height:13px;vertical-align:-2px;margin-inline-start:2px}
.tv td{padding:8px 6px;border-bottom:1px solid var(--e-table-view-divider);color:var(--e-table-view-cell);white-space:nowrap}
.tv td.nm{font-weight:500;white-space:normal}
.tv td .st{display:inline-flex;align-items:center;gap:5px;color:var(--e-table-view-meta)}
.tv td .st .tv-i{width:15px;height:15px}
.tv td.focused{outline:2px solid var(--e-table-view-focus);outline-offset:-3px;border-radius:6px}
.tv tr.rw{cursor:pointer}
.tv tr.hover td,.tv tr.pressed td{background:var(--e-table-view-hover)}
.tv tr.sel td{background:var(--e-table-view-selected-fill);color:var(--e-table-view-selected-text);
box-shadow:inset 0 1.5px 0 var(--e-table-view-selected-edge),inset 0 -1.5px 0 var(--e-table-view-selected-edge)}
.tv tr.sel td .st{color:var(--e-table-view-selected-text)}
.tv tr.sel td:first-child{box-shadow:inset 0 1.5px 0 var(--e-table-view-selected-edge),inset 0 -1.5px 0 var(--e-table-view-selected-edge),
inset 1.5px 0 0 var(--e-table-view-selected-edge);border-start-start-radius:8px;border-end-start-radius:8px}
.tv tr.sel td:last-child{box-shadow:inset 0 1.5px 0 var(--e-table-view-selected-edge),inset 0 -1.5px 0 var(--e-table-view-selected-edge),
inset -1.5px 0 0 var(--e-table-view-selected-edge);border-start-end-radius:8px;border-end-end-radius:8px}
[dir=rtl] .tv tr.sel td:first-child{box-shadow:inset 0 1.5px 0 var(--e-table-view-selected-edge),inset 0 -1.5px 0 var(--e-table-view-selected-edge),
inset -1.5px 0 0 var(--e-table-view-selected-edge)}
[dir=rtl] .tv tr.sel td:last-child{box-shadow:inset 0 1.5px 0 var(--e-table-view-selected-edge),inset 0 -1.5px 0 var(--e-table-view-selected-edge),
inset 1.5px 0 0 var(--e-table-view-selected-edge)}
.tv .tb{display:flex;align-items:center;gap:10px;font-size:calc(var(--fs,17px)*.72);color:var(--e-table-view-meta)}
.tv .tb .tr{flex:1;height:4px;border-radius:2px;background:var(--e-table-view-track);overflow:hidden}
.tv .tb .tr i{display:block;width:60%;height:100%;background:var(--e-table-view-progress)}
.tv .menu{position:relative;margin-top:-4px;margin-inline-start:10%;width:min(240px,90%);padding:4px;border-radius:var(--mr);
background:var(--e-table-view-container);box-shadow:inset 0 0 0 1px var(--e-table-view-edge),0 10px 30px rgba(0,0,0,.16)}
.tv .menu .mi{display:flex;align-items:center;gap:10px;min-height:40px;padding:0 10px;border-radius:8px;font-size:calc(var(--fs,17px)*.82);
color:var(--e-table-view-cell)}
.tv .menu .mi .tv-i{color:var(--e-table-view-meta)}
.tv .menu .mi .lb{display:grid;gap:1px;padding:4px 0}
.tv .menu .mi small{font-size:calc(var(--fs,17px)*.66);color:var(--e-table-view-meta)}
.tv .menu .mi.dis,.tv .menu .mi.dis .tv-i{color:var(--e-table-view-disabled)}
.tv .menu .sep{height:1px;margin:4px 10px;background:var(--e-table-view-divider)}
.tv-cards{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:10px;flex:1 1 100%;width:100%;min-width:0;
contain:inline-size;max-width:440px;font-family:var(--ui)}
.tv-cards .cd{display:grid;gap:6px;align-content:start;padding:10px 12px;border-radius:var(--r);background:var(--e-table-view-container);
box-shadow:inset 0 0 0 1px var(--e-table-view-card-edge);font-size:calc(var(--fs,17px)*.76);color:var(--e-table-view-meta)}
.tv-cards .cd b{font:600 calc(var(--fs,17px)*.88)/1.25 var(--ui);color:var(--e-table-view-cell)}
.tv-cards .cd .st{display:inline-flex;align-items:center;gap:5px}
.tv-cards .tv-i{width:14px;height:14px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.tv .ls{display:grid}
.tv .ls .lr{display:grid;gap:2px;padding:8px 6px;border-bottom:1px solid var(--e-table-view-divider)}
.tv .ls .lr b{font:600 calc(var(--fs,17px)*.88)/1.25 var(--ui);color:var(--e-table-view-cell)}
.tv .ls .lr span{font-size:calc(var(--fs,17px)*.76);color:var(--e-table-view-meta)}
/* iPad: a SwiftUI Table in a 12 pt card; chips as capsules. */
.tv.p-apple,.tv-cards.p-apple{--r:12px;--cr:999px;--mr:14px}
/* Material 3: a 12 dp card, filter chips with 8 dp corners, menus with 4 dp corners. */
.tv.p-android,.tv-cards.p-android{--r:12px;--cr:8px;--mr:4px}
/* HarmonyOS: a 16 vp card, capsule chips, menus with 16 vp corners. */
.tv.p-harmony,.tv-cards.p-harmony{--r:16px;--cr:999px;--mr:16px}
"""

ROWS = [("Pendulum", "In progress", "14 Nov"), ("Lab 5: damping", "To do", "17 Nov"), ("Exam summary", "Done", "21 Nov")]
LINES = {"Pendulum": "Measured five lengths, three times each.", "Lab 5: damping": "Shorter string, same method.",
         "Exam summary": "Formulas to know by heart."}

VARIANT_STATES = [
    ("v-filters", "Filters and column menu"),
    ("v-cards", "Cards"),
    ("v-list", "List"),
]


def status(s: str, rtl: bool) -> str:
    return f'<span class="st">{icon(STATUS[s])}{ar(s, rtl)}</span>'


def head(rtl: bool) -> str:
    return (f'<div class="hd"><b>{ar("Lab reports", rtl)}</b><span class="vb" role="button">{ar("Table", rtl)}{icon("chev")}</span>'
            f'<span class="mo" role="button" aria-label="{ar("More", rtl)}">{MORE}</span></div>')


def filters(rtl: bool) -> str:
    return (f'<div class="fl"><span class="fc" role="button">{icon("filter")}{ar("tag is lab", rtl)}{icon("chev")}</span>'
            f'<span class="af" role="button">{icon("plus")}{ar("Add filter", rtl)}</span></div>')


def table(rtl: bool, state: str) -> str:
    th = (f'<tr><th>{ar("Name", rtl)}</th><th>{ar("Status", rtl)}</th>'
          f'<th class="srt" aria-sort="ascending">{ar("Due", rtl)}{icon("up")}</th></tr>')
    body = []
    for i, (n, s, d) in enumerate(ROWS):
        mods = [i == 1 and state == "hover" and "hover", i == 1 and state == "pressed" and "pressed",
                i == 0 and state == "selected" and "sel"]
        focus = ' class="focused"' if i == 1 and state == "focused" else ""
        sel = ' aria-selected="true"' if "sel" in mods else ""
        sel += ' data-toggle="sel"' if i == 0 and state == "rest" else ""
        body.append(f'<tr class="{classes("rw", *mods)}"{sel} data-press><td class="nm">{ar(n, rtl)}</td><td>{status(s, rtl)}</td>'
                    f'<td{focus}>{ar(d, rtl)}</td></tr>')
    return f'<div class="sc"><table role="grid">{th}{"".join(body)}</table></div>'


def tasks(rtl: bool) -> str:
    return (f'<div class="tb" role="progressbar" aria-valuenow="3" aria-valuemax="5"><span>{ar("Tasks: 3 of 5 done", rtl)}</span>'
            f'<span class="tr"><i></i></span></div>')


def menu(rtl: bool) -> str:
    items = [("up", "Sort ascending", ""), ("down", "Sort descending", ""), ("filter", "Filter by this", ""),
             ("group", "Group by", ""), ("type", "Type: Text", "")]
    rows = "".join(f'<div class="mi" role="menuitem">{icon(i)}{ar(t, rtl)}</div>' for i, t, _ in items)
    hide = (f'<div class="sep"></div><div class="mi dis" role="menuitem" aria-disabled="true">{icon("hide")}'
            f'<span class="lb">{ar("Hide column", rtl)}<small>{ar("Name always shows", rtl)}</small></span></div>')
    return f'<div class="menu" role="menu">{rows}{hide}</div>'


def wrap(platform: str, inner: str) -> str:
    return f'<div class="{classes("tv", f"p-{platform}")}">{inner}</div>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-cards":
        cards = "".join(f'<div class="cd" role="button"><b>{ar(n, rtl)}</b><span>{ar(LINES[n], rtl)}</span>'
                        f'<span class="st">{icon(STATUS[s])}{ar(s, rtl)} · {ar(d, rtl)}</span></div>' for n, s, d in ROWS)
        return f'<div class="{classes("tv-cards", f"p-{platform}")}">{cards}</div>'
    if state == "v-list":
        rows = "".join(f'<div class="lr" role="button"><b>{ar(n, rtl)}</b><span>{ar(LINES[n], rtl)}</span>'
                       f'<span>{ar(s, rtl)} · {ar(d, rtl)}</span></div>' for n, s, d in ROWS)
        return wrap(platform, head(rtl) + f'<div class="ls">{rows}</div>')
    if state in ("v-filters", "disabled"):
        th = (f'<div class="sc"><table><tr><th>{ar("Name", rtl)} {icon("chev")}</th><th>{ar("Status", rtl)}</th>'
              f'<th class="srt">{ar("Due", rtl)}{icon("up")}</th></tr></table></div>')
        return wrap(platform, head(rtl) + filters(rtl) + th + menu(rtl))
    return wrap(platform, head(rtl) + filters(rtl) + table(rtl, state) + tasks(rtl))
