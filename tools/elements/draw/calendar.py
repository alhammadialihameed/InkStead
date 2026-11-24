# SPDX-License-Identifier: GPL-3.0-or-later
"""Calendar: the grid to see or pick a day. Month, week columns, week strip and a year of study days."""

from ._common import classes, esc

AR = {
    "November 2026": "نوفمبر 2026",
    "Previous month": "الشهر السابق",
    "Next month": "الشهر التالي",
    "Lab": "مختبر",
    "Quiz": "اختبار",
    "Read": "قراءة",
    "Talk": "ندوة",
    "Study days, 2026": "أيام الدراسة، 2026",
    "Jan": "يناير", "Apr": "أبريل", "Jul": "يوليو", "Oct": "أكتوبر",
}

# Monday first. November 2026 starts on a Sunday; today is Wednesday 18 November.
DAYS = {
    "apple": ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"],
    "android": ["M", "T", "W", "T", "F", "S", "S"],
    "harmony": ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"],
}
DAYS_AR = ["ن", "ث", "ر", "خ", "ج", "س", "ح"]
FIRST_BLANKS, LENGTH, TODAY, CHOSEN = 6, 30, 18, 20
WITH_NOTES = {3, 9, 10, 16, 18, 20, 24}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.cal{width:100%;max-width:360px;display:grid;gap:8px;font-family:var(--ui)}
.cal svg{fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.cal-hd{display:flex;align-items:center;gap:4px;min-height:44px}
.cal-hd .t{flex:1;font:600 var(--fs,17px)/1.2 var(--ui);color:var(--e-calendar-title)}
.cal-hd .nav{width:44px;height:44px;display:grid;place-items:center;color:var(--e-calendar-nav)}
.cal-hd .nav svg{width:calc(var(--fs,17px)*1.15);height:calc(var(--fs,17px)*1.15)}
[dir=rtl] .cal-hd .nav svg{transform:scaleX(-1)}
.cal-g{display:grid;grid-template-columns:repeat(7,minmax(0,1fr));row-gap:2px}
.cal-wd{text-align:center;font:600 calc(var(--fs,17px)*.65)/1.6 var(--ui);color:var(--e-calendar-weekday);letter-spacing:.02em}
.cal-d{position:relative;justify-self:center;width:min(100%,calc(var(--fs,17px)*2.6));aspect-ratio:1;display:grid;place-items:center;
border-radius:999px;font:400 calc(var(--fs,17px)*1.05)/1 var(--ui);color:var(--e-calendar-day);font-variant-numeric:tabular-nums;
cursor:pointer;transition:background .2s ease-out,color .2s ease-out,transform .12s}
.cal-d i{position:absolute;bottom:9%;left:50%;width:5px;height:5px;margin-left:-2.5px;border-radius:999px;background:var(--e-calendar-dot)}
.cal-d.today{color:var(--e-calendar-today-label);font-weight:600;box-shadow:inset 0 0 0 1.5px var(--e-calendar-today-ring)}
.cal-d.sel{background:var(--e-calendar-chosen-fill);color:var(--e-calendar-chosen-label);font-weight:600}
.cal-d.sel i{background:var(--e-calendar-dot-chosen)}
.cal-d.hover,.cal-d.pressed{background:var(--e-calendar-hover-fill)}
.cal-d.pressed{transform:scale(.94)}
.cal-d.focused{outline:2px solid var(--e-calendar-focus);outline-offset:1px}
.cal-d.dis{color:var(--e-calendar-disabled);cursor:default}
.cal-d.dis i{background:var(--e-calendar-disabled)}
/* Week columns (Planners, calendar.txt week). */
.cal-wk{display:grid;grid-template-columns:repeat(7,minmax(0,1fr))}
.cal-wk .col{display:grid;align-content:start;gap:4px;padding:0 3px;min-height:150px;box-shadow:inset 1px 0 0 var(--e-calendar-line)}
.cal-wk .col:first-child{box-shadow:none}
.cal-wk .h{display:grid;justify-items:center;gap:2px;padding-bottom:6px;font:600 calc(var(--fs,17px)*.6)/1.2 var(--ui);color:var(--e-calendar-weekday)}
.cal-wk .h b{width:calc(var(--fs,17px)*1.7);aspect-ratio:1;display:grid;place-items:center;border-radius:999px;
font:500 calc(var(--fs,17px)*.82)/1 var(--ui);color:var(--e-calendar-day)}
.cal-wk .h b.today{color:var(--e-calendar-chosen-label);background:var(--e-calendar-chosen-fill)}
.cal-wk .e{font:400 calc(var(--fs,17px)*.6)/1.25 var(--ui);color:var(--e-calendar-entry);padding:3px 4px;border-radius:4px;
box-shadow:inset 2px 0 0 var(--e-calendar-entry-edge);overflow-wrap:break-word;min-width:0}
[dir=rtl] .cal-wk .e{box-shadow:inset -2px 0 0 var(--e-calendar-entry-edge)}
.cal-wk .e small{display:block;color:var(--e-calendar-weekday);font-variant-numeric:tabular-nums}
/* Week strip (Today). */
.cal-st{display:grid;grid-template-columns:repeat(7,minmax(0,1fr));gap:2px}
.cal-st .c{display:grid;justify-items:center;gap:4px;font:600 calc(var(--fs,17px)*.65)/1.2 var(--ui);color:var(--e-calendar-weekday)}
.cal-st .cal-d{width:min(100%,calc(var(--fs,17px)*2.4))}
/* A year of study days (Statistics). */
.cal-yr{display:grid;gap:4px}
.cal-yr .ttl{font:600 calc(var(--fs,17px)*.82)/1.3 var(--ui);color:var(--e-calendar-title)}
.cal-yr .m{display:flex;justify-content:space-between;font:500 calc(var(--fs,17px)*.6)/1.2 var(--ui);color:var(--e-calendar-weekday)}
.cal-yr .h{display:grid;grid-template-rows:repeat(7,1fr);grid-auto-flow:column;grid-auto-columns:minmax(0,1fr);gap:2px}
.cal-yr .h span{aspect-ratio:1;border-radius:2px;background:var(--e-calendar-empty)}
.cal-yr .h span.s{background:var(--e-calendar-study)}
.cal-yr .h span.t{box-shadow:0 0 0 1.5px var(--e-calendar-today-ring);position:relative;z-index:1}
/* iOS graphical style: month and chevron on the left, arrows on the right; weekday names in small capitals. */
.cal.p-apple .cal-hd .t{color:var(--e-calendar-title)}
/* Material 3 DatePicker: 40 dp day circles; today is a 1 dp ring, the chosen day a filled circle. */
.cal.p-android .cal-d{width:min(100%,calc(var(--fs,17px)*2.35))}
.cal.p-android .cal-d.today{box-shadow:inset 0 0 0 1px var(--e-calendar-today-ring)}
.cal.p-android .cal-hd .t{font-weight:500;font-size:calc(var(--fs,17px)*.82)}
/* HarmonyOS CalendarPicker: the same circles; header with the month in the middle. */
.cal.p-harmony .cal-hd .t{text-align:center;order:1}
.cal.p-harmony .cal-hd .nav:last-child{order:2}
"""

PREV = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M14.5 6l-6 6 6 6"/></svg>'
NEXT = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9.5 6l6 6-6 6"/></svg>'

VARIANT_STATES = [
    ("selected", "Month"),
    ("v-week", "Week columns"),
    ("v-strip", "Week strip"),
    ("v-year", "A year of study days"),
]


def weekdays(platform: str, rtl: bool) -> list:
    return DAYS_AR if rtl else DAYS[platform]


def day(n: int, *, today=False, sel=False, dot=False, dis=False, cls="", toggle=False) -> str:
    c = classes("cal-d", today and "today", sel and "sel", dis and "dis", cls)
    aria = f'role="button" aria-pressed="{str(sel).lower()}"' + (' aria-disabled="true"' if dis else "")
    aria += ' aria-current="date"' if today else ""
    data = ' data-toggle="sel" data-press' if toggle else ""
    return f'<span class="{c}" {aria}{data}>{n}{"<i></i>" if dot else ""}</span>'


def month(state: str, platform: str, rtl: bool) -> str:
    wd = "".join(f'<span class="cal-wd">{esc(w)}</span>' for w in weekdays(platform, rtl))
    cells = ["<span></span>"] * FIRST_BLANKS
    for n in range(1, LENGTH + 1):
        mine = n == CHOSEN
        cls = classes(mine and state == "hover" and "hover", mine and state == "pressed" and "pressed",
                      mine and state == "focused" and "focused")
        cells.append(day(n, today=n == TODAY, sel=mine and state == "selected", dot=n in WITH_NOTES,
                         dis=state == "disabled" and n < TODAY, cls=cls, toggle=mine))
    hd = (f'<div class="cal-hd"><span class="t">{tr("November 2026", rtl)}</span>'
          f'<span class="nav" role="button" aria-label="{tr("Previous month", rtl)}">{PREV}</span>'
          f'<span class="nav" role="button" aria-label="{tr("Next month", rtl)}">{NEXT}</span></div>')
    return f'<div class="cal p-{platform}">{hd}<div class="cal-g" role="grid">{wd}{"".join(cells)}</div></div>'


def week(platform: str, rtl: bool) -> str:
    entries = {1: [("9:00", "Lab")], 2: [("14:00", "Quiz"), ("18:00", "Read")], 4: [("10:00", "Talk")]}
    cols = []
    for i, w in enumerate(weekdays(platform, rtl)):
        n = 16 + i
        es = "".join(f'<span class="e"><small>{esc(tm)}</small>{tr(t, rtl)}</span>' for tm, t in entries.get(i, []))
        cols.append(f'<div class="col"><span class="h">{esc(w)}<b class="{"today" if n == TODAY else ""}">{n}</b></span>{es}</div>')
    return f'<div class="cal p-{platform}"><div class="cal-wk">{"".join(cols)}</div></div>'


def strip(platform: str, rtl: bool) -> str:
    cells = []
    for i, w in enumerate(weekdays(platform, rtl)):
        n = 16 + i
        cells.append(f'<span class="c">{esc(w)}{day(n, sel=n == TODAY, dot=n in WITH_NOTES)}</span>')
    return f'<div class="cal p-{platform}"><div class="cal-st">{"".join(cells)}</div></div>'


def year(platform: str, rtl: bool) -> str:
    # 53 weeks of seven days; a fixed pattern of studied days up to today (day 321 of 2026).
    squares = []
    for i in range(53 * 7):
        studied = i < 321 and (i * 7 + i // 9) % 5 < 3
        squares.append(f'<span class="{classes(studied and "s", i == 320 and "t")}"></span>')
    months = "".join(f"<span>{tr(m, rtl)}</span>" for m in ("Jan", "Apr", "Jul", "Oct"))
    return (f'<div class="cal p-{platform}"><div class="cal-yr" role="img" aria-label="{tr("Study days, 2026", rtl)}">'
            f'<span class="ttl">{tr("Study days, 2026", rtl)}</span><div class="m">{months}</div>'
            f'<div class="h">{"".join(squares)}</div></div></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-week":
        return week(platform, rtl)
    if state == "v-strip":
        return strip(platform, rtl)
    if state == "v-year":
        return year(platform, rtl)
    return month(state, platform, rtl)
