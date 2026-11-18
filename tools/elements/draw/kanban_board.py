# SPDX-License-Identifier: GPL-3.0-or-later
"""Kanban board: a base's notes as cards in columns by status; a held card lifts."""

from ._common import classes, esc

AR = {
    "To do": "للقيام",
    "In progress": "قيد العمل",
    "Done": "تم",
    "Lab 5: damping": "المختبر ٥: التخامد",
    "Exam summary": "ملخص الامتحان",
    "Pendulum": "البندول",
    "#lab · Mon 17 Nov": "#مختبر · الاثنين ١٧ نوفمبر",
    "#exam · Fri 21 Nov": "#امتحان · الجمعة ٢١ نوفمبر",
    "#lab · Fri 14 Nov": "#مختبر · الجمعة ١٤ نوفمبر",
    "New": "جديد",
    "Status becomes In progress": "تصبح الحالة: قيد العمل",
    "Read-only": "للقراءة فقط",
    "Board": "اللوحة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(n: str, rtl: bool) -> str:
    return n.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else n


# From design/icons: plus. Drawn here (24 by 24, stroke 1.75): the status circles and a lock.
PATHS = {
    "plus": "M12 5v14 M5 12h14",
    "todo": "M12 3.5a8.5 8.5 0 1 1 0 17 8.5 8.5 0 0 1 0-17z",
    "prog": "M12 3.5a8.5 8.5 0 1 1 0 17 8.5 8.5 0 0 1 0-17z M12 3.5v8.5h8.5",
    "done": "M12 3.5a8.5 8.5 0 1 1 0 17 8.5 8.5 0 0 1 0-17z M8 12.5l3 3 5-6",
    "lock": "M6.5 10.5h11v9h-11z M9 10.5V8a3 3 0 0 1 6 0v2.5",
}


def icon(name: str) -> str:
    return f'<svg class="kb-i" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.kb-wrap{flex:1 1 100%;width:100%;min-width:0;contain:inline-size;overflow-x:auto;padding:6px 2px}
.kb{display:flex;gap:10px;align-items:flex-start;width:max-content;font-family:var(--ui)}
.kb .kb-i{width:16px;height:16px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.kb .col{display:grid;gap:8px;align-content:start;width:var(--cw);padding:8px;border-radius:var(--colr);background:var(--e-kanban-board-column)}
.kb .ch{display:flex;align-items:center;gap:6px;padding:4px 4px 2px;font:600 calc(var(--fs,17px)*.8)/1.2 var(--ui);
color:var(--e-kanban-board-column-title)}
.kb .ch .kb-i{color:var(--e-kanban-board-column-icon)}
.kb .ch span{flex:1}
.kb .ch em{font-style:normal;font-weight:500;color:var(--e-kanban-board-count)}
.kb .cd{position:relative;display:grid;gap:4px;padding:9px 10px;border-radius:var(--cr);background:var(--e-kanban-board-card);
box-shadow:inset 0 0 0 1px var(--e-kanban-board-card-edge);cursor:grab;
transition:transform .3s var(--spring),box-shadow .3s var(--spring)}
.kb .cd b{font:500 calc(var(--fs,17px)*.82)/1.3 var(--ui);color:var(--e-kanban-board-card-title)}
.kb .cd small{font-size:calc(var(--fs,17px)*.68);color:var(--e-kanban-board-card-meta)}
.kb .cd::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-kanban-board-card-title);opacity:0;
transition:opacity .12s;pointer-events:none}
.kb .cd.hover::after{opacity:.05}.kb .cd.pressed::after{opacity:.09}
.kb .cd.pressed{transform:scale(.98)}
.kb .cd.lift{transform:translateY(-3px) scale(1.03);box-shadow:inset 0 0 0 2px var(--e-kanban-board-lifted-edge),0 12px 28px rgba(0,0,0,.22);
z-index:1;cursor:grabbing}
.kb .cd.focused{outline:2px solid var(--e-kanban-board-focus);outline-offset:2px}
.kb .cd.ro{box-shadow:inset 0 0 0 1px var(--e-kanban-board-disabled);cursor:default}
.kb .cd.ro small{display:flex;align-items:center;gap:4px}
.kb .cd.ro .kb-i{width:13px;height:13px;color:var(--e-kanban-board-card-meta)}
.kb .drop{display:grid;place-items:center;min-height:54px;padding:6px 8px;border-radius:var(--cr);text-align:center;
outline:1.5px dashed var(--e-kanban-board-drop-edge);outline-offset:-1.5px;
font-size:calc(var(--fs,17px)*.7);color:var(--e-kanban-board-drop-note)}
.kb .nw{display:inline-flex;align-items:center;gap:4px;min-height:36px;padding:0 6px;font:600 calc(var(--fs,17px)*.76)/1 var(--ui);
color:var(--e-kanban-board-new);cursor:pointer}
.kb-ph{display:grid;gap:8px;width:100%;max-width:240px;font-family:var(--ui)}
.kb-ph .kb-wrap{overflow:hidden}
.kb-ph .dots{display:flex;justify-content:center;gap:6px}
.kb-ph .dots i{width:7px;height:7px;border-radius:50%;box-shadow:inset 0 0 0 1.5px var(--e-kanban-board-dot)}
.kb-ph .dots i.on{background:var(--e-kanban-board-dot-on);box-shadow:none;width:18px;border-radius:4px}
/* iPad and iPhone: lanes with 14 pt corners, cards with 10 pt corners. */
.kb.p-apple{--cw:156px;--colr:14px;--cr:10px}
/* Material 3: lanes with 16 dp corners, outlined cards with 12 dp corners. */
.kb.p-android{--cw:156px;--colr:16px;--cr:12px}
/* HarmonyOS: lanes and cards with 16 and 12 vp corners. */
.kb.p-harmony{--cw:156px;--colr:16px;--cr:12px}
"""

VARIANT_STATES = [
    ("v-phone", "Phone: one column, the next peeking"),
]


def card(title: str, meta: str, rtl: bool, *mods, toggle: bool = False) -> str:
    ro = "ro" in mods
    lock = icon("lock") + ar("Read-only", rtl) + " · " if ro else ""
    data = ' data-toggle="lift"' if toggle else ""
    grabbed = ' aria-grabbed="true"' if "lift" in mods else ""
    return (f'<div class="{classes("cd", *mods)}" role="button"{grabbed}{data}{"" if ro else " data-press"}>'
            f'<b>{ar(title, rtl)}</b><small>{lock}{ar(meta, rtl)}</small></div>')


def column(name: str, ic: str, n: int, cards: str, rtl: bool, extra: str = "") -> str:
    return (f'<div class="col" role="list" aria-label="{ar(name, rtl)}"><div class="ch">{icon(ic)}<span>{ar(name, rtl)}</span>'
            f'<em>{num(str(n), rtl)}</em></div>{cards}{extra}'
            f'<span class="nw" role="button">{icon("plus")}{ar("New", rtl)}</span></div>')


def board(platform: str, rtl: bool, state: str) -> str:
    second = [state == "hover" and "hover", state == "pressed" and "pressed", state == "lifted" and "lift",
              state == "focused" and "focused", state == "disabled" and "ro"]
    todo = (card("Lab 5: damping", "#lab · Mon 17 Nov", rtl) +
            card("Exam summary", "#exam · Fri 21 Nov", rtl, *second, toggle=state == "rest"))
    drop = f'<div class="drop">{ar("Status becomes In progress", rtl)}</div>' if state == "lifted" else ""
    prog = card("Pendulum", "#lab · Fri 14 Nov", rtl)
    return (f'<div class="{classes("kb", f"p-{platform}")}" role="group" aria-label="{ar("Board", rtl)}">'
            f'{column("To do", "todo", 2, todo, rtl)}{column("In progress", "prog", 1, prog, rtl, drop)}</div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-phone":
        dots = '<div class="dots" aria-hidden="true"><i class="on"></i><i></i><i></i></div>'
        b = board(platform, rtl, "rest").replace('data-toggle="lift"', "")
        return f'<div class="kb-ph">{dots}<div class="kb-wrap">{b}</div></div>'
    return f'<div class="kb-wrap">{board(platform, rtl, state)}</div>'
