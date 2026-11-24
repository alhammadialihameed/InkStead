# SPDX-License-Identifier: GPL-3.0-or-later
"""Streak: the days studied in a row, as a count and the week with a mark per day."""

from ._common import classes, esc

AR = {
    "12 days": "١٢ يومًا", "11 days": "١١ يومًا", "0 days": "٠ أيام", "in a row": "متتالية",
    "Study today to keep it": "ادرس اليوم لتحافظ عليها",
    "Goal met: 34 of 30 cards": "تحقق الهدف: ٣٤ من ٣٠ بطاقة",
    "Study today to start a streak": "ادرس اليوم لتبدأ سلسلة",
    "12-day streak": "سلسلة ١٢ يومًا",
    "Monday 17 November": "الاثنين ١٧ نوفمبر",
}
DAYS = {False: ["M", "T", "W", "T", "F", "S", "S"], True: ["ن", "ث", "ر", "خ", "ج", "س", "ح"]}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CHECK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
# Drawn here (not in design/icons): a calendar page with a check.
CAL = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 6h15v13.5h-15z M4.5 10h15 M8.5 3.5v4 M15.5 3.5v4 '
       'M9 14.5l2 2 4-4"/></svg>')

CSS = """
.sk{width:100%;max-width:380px;display:grid;gap:14px;padding:16px 14px;border-radius:var(--r);background:var(--c-surface-raised)}
.sk-c{display:flex;align-items:baseline;flex-wrap:wrap;gap:4px 8px}
.sk-n{font:700 calc(var(--fs,17px)*1.4)/1.1 var(--nfont);color:var(--e-streak-count);font-variant-numeric:tabular-nums}
.sk-u{font:500 calc(var(--fs,17px)*.82)/1.3 var(--ui);color:var(--e-streak-note)}
.sk-wk{display:flex;justify-content:space-between;gap:2px;padding:5px 5px 0}
.sk-d{flex:1 1 0;min-width:0;display:grid;justify-items:center;gap:6px;font:500 calc(var(--fs,17px)*.72)/1 var(--ui);color:var(--e-streak-day-letter)}
.sk-d .m{position:relative;width:min(var(--dot),100% - 8px);aspect-ratio:1;border-radius:999px;display:grid;place-items:center;
box-shadow:inset 0 0 0 1.5px var(--e-streak-day-edge);color:var(--e-streak-check);transition:background .3s var(--bounce),box-shadow .3s}
.sk-d .m svg{width:55%;height:55%;fill:none;stroke:currentColor;stroke-width:2.8;stroke-linecap:round;stroke-linejoin:round;
opacity:0;transform:scale(.4);transition:opacity .2s,transform .35s var(--bounce)}
.sk-d.on .m{background:var(--e-streak-day-fill);box-shadow:none}
.sk-d.on .m svg{opacity:1;transform:none}
.sk-d.td .m::after{content:"";position:absolute;inset:-5px;border-radius:999px;box-shadow:0 0 0 2px var(--e-streak-today-ring)}
.sk-d.td{color:var(--e-streak-today-letter);font-weight:700}
.sk-g{font:500 calc(var(--fs,17px)*.82)/1.3 var(--ui);color:var(--e-streak-note)}
.sk-pill{display:inline-flex;align-items:center;gap:10px;flex-wrap:wrap;font:600 var(--fs,17px)/1.2 var(--ui);color:var(--e-streak-count)}
.sk-pill .p{display:inline-flex;align-items:center;gap:6px;min-height:28px;padding:2px 12px 2px 8px;border-radius:999px;
background:var(--e-streak-pill-fill);font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui);color:var(--e-streak-pill-text)}
.sk-pill .p svg{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
/* iPad and iPhone: 32 pt day marks, the count in SF Rounded; 16 pt card corners. */
.sk.p-apple,.sk-pill.p-apple{--r:16px;--dot:32px;--nfont:ui-rounded,"SF Pro Rounded",var(--ui);--bounce:cubic-bezier(.3,1.6,.5,1)}
/* Material 3 Expressive: 36 dp day marks; the count in display small; 12 dp card. */
.sk.p-android,.sk-pill.p-android{--r:12px;--dot:36px;--nfont:var(--ui);--bounce:cubic-bezier(.3,1.6,.5,1)}
.sk.p-android .sk-n{font-weight:500}
/* HarmonyOS: 32 vp day marks; 16 vp card corners. */
.sk.p-harmony,.sk-pill.p-harmony{--r:16px;--dot:32px;--nfont:var(--ui);--bounce:cubic-bezier(.3,1.6,.5,1)}
"""


def _week(platform, rtl, done_today, studied=5, today=4, start=0, toggle=False):
    days = DAYS[rtl]
    out = ""
    for i, d in enumerate(days):
        on = start <= i < studied and (i != today or done_today)
        td = i == today
        data = ' data-toggle="on"' if toggle and td else ""
        out += (f'<span class="{classes("sk-d", on and "on", td and "td")}"{data}>'
                f'<span class="m">{CHECK}</span>{d}</span>')
    return f'<div class="sk-wk">{out}</div>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = f"p-{platform}"
    if state == "pill":
        return (f'<div class="{classes("sk-pill", p)}"><span>{ar("Monday 17 November", rtl)}</span>'
                f'<span class="p">{CAL}{ar("12-day streak", rtl)}</span></div>')
    if state == "none":
        week = _week(platform, rtl, False, studied=0)
        count, note = "0 days", "Study today to start a streak"
    elif state == "done":
        week = _week(platform, rtl, True)
        count, note = "12 days", "Goal met: 34 of 30 cards"
    else:
        week = _week(platform, rtl, False, toggle=True)
        count, note = "11 days", "Study today to keep it"
    return (f'<div class="{classes("sk", p)}" role="group" aria-label="{ar(count, rtl)} {ar("in a row", rtl)}">'
            f'<div class="sk-c"><span class="sk-n">{ar(count, rtl)}</span><span class="sk-u">{ar("in a row", rtl)}</span></div>'
            f'{week}<span class="sk-g">{ar(note, rtl)}</span></div>')
