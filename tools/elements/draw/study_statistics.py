# SPDX-License-Identifier: GPL-3.0-or-later
"""Study statistics: the charts of the Statistics tab and the ratings bar of the session summary."""

from ._common import classes, esc

AR = {
    "Reviews a day": "مراجعات في اليوم",
    "212 this week · 86 % right": "٢١٢ هذا الأسبوع · ٪٨٦ صحيحة",
    "Right": "صحيحة", "Again": "مجددًا", "Hard": "صعب", "Good": "جيد", "Easy": "سهل",
    "Today": "اليوم",
    "A year of study days": "سنة من أيام الدراسة",
    "Studied 142 of 365 days": "دُرست ١٤٢ يومًا من ٣٦٥",
    "Studied": "دُرس", "Not studied": "لم يُدرس",
    "Retention": "الاحتفاظ", "91 % this month, target 90 %": "٪٩١ هذا الشهر، الهدف ٪٩٠", "Target 90 %": "الهدف ٪٩٠",
    "How it went": "كيف كانت", "34 cards": "٣٤ بطاقة",
    "No reviews yet": "لا مراجعات بعد",
    "Study a deck and your days show here.": "ادرس مجموعة لتظهر أيامك هنا.",
    "Jun": "يونيو", "Jul": "يوليو", "Aug": "أغسطس", "Sep": "سبتمبر", "Oct": "أكتوبر", "Nov": "نوفمبر",
}
DAYS = {False: ["M", "T", "W", "T", "F", "S", "S"], True: ["ن", "ث", "ر", "خ", "ج", "س", "ح"]}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.ss{width:100%;max-width:420px;display:grid;gap:12px;padding:16px;border-radius:var(--r);
background:var(--e-study-statistics-card);box-shadow:inset 0 0 0 1px var(--e-study-statistics-card-edge)}
.ss-h{display:grid;gap:2px}
.ss-t{font:600 var(--fs,17px)/1.3 var(--ui);color:var(--e-study-statistics-title)}
.ss-s{font:400 calc(var(--fs,17px)*.82)/1.35 var(--ui);color:var(--e-study-statistics-summary);font-variant-numeric:tabular-nums}
.ss-leg{display:flex;flex-wrap:wrap;gap:4px 14px;font:500 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-study-statistics-legend)}
.ss-leg span{display:inline-flex;align-items:center;gap:6px}
.ss-leg i{width:10px;height:10px;border-radius:3px;display:inline-block}
.ss-bars{position:relative;display:flex;align-items:flex-end;gap:8px;height:110px;padding:0 2px;
background:repeating-linear-gradient(to top,var(--e-study-statistics-grid) 0 1px,transparent 1px 36px)}
.ss-col{position:relative;flex:1;display:flex;flex-direction:column;justify-content:flex-end;gap:2px;height:100%;border-radius:6px 6px 0 0;
transform-origin:bottom;transition:transform .45s var(--spring)}
.ss-col i{display:block;border-radius:3px}
.ss-col .r{background:var(--e-study-statistics-right)}
.ss-col .a,.ss-leg i.hatch{background:repeating-linear-gradient(135deg,var(--e-study-statistics-again) 0 2.5px,transparent 2.5px 4.5px);
box-shadow:inset 0 0 0 1.5px var(--e-study-statistics-again)}
.ss-col.td::before{content:"";position:absolute;inset:-4px -4px -2px;border-radius:8px;background:var(--e-study-statistics-today-band);z-index:-1}
.ss-bars{isolation:isolate}
.ss-days{display:flex;gap:8px;padding:0 2px;font:500 calc(var(--fs,17px)*.7)/1 var(--ui);color:var(--e-study-statistics-axis-label)}
.ss-days span{flex:1;text-align:center;padding-bottom:5px}
.ss-days span.td{font-weight:700;color:var(--e-study-statistics-title);box-shadow:inset 0 -3px 0 var(--e-study-statistics-today-mark)}
.ss-chart.grow .ss-col{transform:scaleY(.02)}
.ss-year{display:grid;grid-auto-flow:column;grid-template-rows:repeat(7,1fr);gap:3px;justify-content:start}
.ss-year i{width:11px;height:11px;border-radius:3px;background:var(--e-study-statistics-day-none)}
.ss-year i.fut{background:none}
.ss-year i.on{background:var(--e-study-statistics-day-studied)}
.ss-year i.td{box-shadow:0 0 0 1.5px var(--e-study-statistics-card),0 0 0 3px var(--e-study-statistics-today-mark)}
.ss-line{width:100%;height:120px;display:block;overflow:visible}
.ss-line .grid{stroke:var(--e-study-statistics-grid);stroke-width:1}
.ss-line .tgt{stroke:var(--e-study-statistics-target);stroke-width:1.5;stroke-dasharray:5 4}
.ss-line .ln{fill:none;stroke:var(--e-study-statistics-right);stroke-width:2.5;stroke-linecap:round;stroke-linejoin:round}
.ss-line .pt{fill:var(--e-study-statistics-card);stroke:var(--e-study-statistics-right);stroke-width:2}
.ss-line text{font:500 11px var(--ui);fill:var(--e-study-statistics-axis-label)}
.ss-line text.tl{fill:var(--e-study-statistics-target)}
.ss-rate{display:flex;gap:3px;height:14px}
.ss-rate i{border-radius:4px;transition:flex-grow .45s var(--spring)}
.ss-rate .a{background:var(--e-study-statistics-again)}.ss-rate .h{background:var(--e-study-statistics-hard)}
.ss-rate .g{background:var(--e-study-statistics-good)}.ss-rate .e{background:var(--e-study-statistics-easy)}
.ss-rlist{display:flex;flex-wrap:wrap;gap:4px 16px;font:500 calc(var(--fs,17px)*.76)/1.3 var(--ui);
color:var(--e-study-statistics-legend);font-variant-numeric:tabular-nums}
.ss-rlist span{display:inline-flex;align-items:center;gap:5px;white-space:nowrap}
.ss-rlist i{width:10px;height:10px;border-radius:3px}
.ss.empty .ss-col i{background:var(--e-study-statistics-empty)}
.ss.empty .ss-col.td::before{display:none}
.ss-empty{font:500 calc(var(--fs,17px)*.82)/1.35 var(--ui);color:var(--e-study-statistics-summary);text-align:center}
/* iPad and iPhone: an inset grouped card, 16 pt corners, Swift Charts look (rounded bar tops). */
.ss.p-apple{--r:16px}
/* Material 3: a filled card, 12 dp corners. */
.ss.p-android{--r:12px}.ss.p-android .ss-t{font-weight:500}
/* HarmonyOS: a card with 16 vp corners. */
.ss.p-harmony{--r:16px}.ss.p-harmony .ss-t{font-weight:500}
"""

REVIEWS = [(30, 6), (48, 10), (22, 4), (60, 12), (38, 8), (52, 6), (70, 9)]


def _leg(items, rtl):
    return '<div class="ss-leg">' + "".join(
        (f'<span><i class="hatch"></i>{ar(name, rtl)}</span>' if tok == "again" else
         f'<span><i style="background:var(--e-study-statistics-{tok})"></i>{ar(name, rtl)}</span>') for tok, name in items) + "</div>"


def _reviews(platform, rtl, empty=False):
    days = DAYS[rtl]
    cols = ""
    for i, (r, a) in enumerate(REVIEWS):
        if empty:
            r, a = (12, 0) if i % 2 else (18, 0)
        td = i == 6
        ai = f'<i class="a" style="height:{a}%"></i>' if a else ""
        cols += f'<span class="{classes("ss-col", td and "td")}">{ai}<i class="r" style="height:{r}%"></i></span>'
    labels = "".join(f'<span class="{"td" if i == 6 else ""}">{d}</span>' for i, d in enumerate(days))
    head = (f'<div class="ss-h"><span class="ss-t">{ar("Reviews a day", rtl)}</span>'
            f'<span class="ss-s">{ar("No reviews yet" if empty else "212 this week · 86 % right", rtl)}</span></div>')
    leg = "" if empty else _leg([("right", "Right"), ("again", "Again")], rtl)
    note = f'<span class="ss-empty">{ar("Study a deck and your days show here.", rtl)}</span>' if empty else ""
    return (f'<div class="{classes("ss", f"p-{platform}", empty and "empty")}" role="img" aria-label="{ar("Reviews a day", rtl)}">'
            f'{head}{leg}<div class="ss-chart" data-toggle="grow"><div class="ss-bars">{cols}</div>'
            f'<div class="ss-days">{labels}</div></div>{note}</div>')


def _year(platform, rtl):
    cells = ""
    pattern = "1101101011100110111011010011101110110111011110111"
    today = 101
    for n in range(15 * 7):
        on = pattern[n % len(pattern)] == "1" and n <= today
        cells += f'<i class="{classes(on and "on", n == today and "td", n > today and "fut")}"></i>'
    return (f'<div class="{classes("ss", f"p-{platform}")}" role="img" aria-label="{ar("Studied 142 of 365 days", rtl)}">'
            f'<div class="ss-h"><span class="ss-t">{ar("A year of study days", rtl)}</span>'
            f'<span class="ss-s">{ar("Studied 142 of 365 days", rtl)}</span></div>'
            f'<div class="ss-year">{cells}</div>{_leg([("day-studied", "Studied"), ("day-none", "Not studied")], rtl)}</div>')


def _retention(platform, rtl):
    months = ["Jun", "Jul", "Aug", "Sep", "Oct", "Nov"]
    vals = [84, 87, 86, 89, 92, 91]
    xs = [12 + i * 43 for i in range(6)]
    if rtl:
        xs = xs[::-1]
    y = lambda v: 110 - (v - 80) * 8  # noqa: E731
    pts = " ".join(f"{x},{y(v)}" for x, v in zip(xs, vals))
    dots = "".join(f'<circle class="pt" cx="{x}" cy="{y(v)}" r="3.5"/>' for x, v in zip(xs, vals))
    labels = "".join(f'<text x="{x}" y="128" text-anchor="middle">{ar(m, rtl)}</text>' for x, m in zip(xs, months))
    tx = 4 if not rtl else 236
    anchor = "start" if not rtl else "end"
    svg = (f'<svg class="ss-line" viewBox="0 0 240 132" aria-hidden="true"><line class="grid" x1="0" x2="240" y1="110" y2="110"/>'
           f'<line class="grid" x1="0" x2="240" y1="46" y2="46"/><line class="tgt" x1="0" x2="240" y1="30" y2="30"/>'
           f'<text class="tl" x="{tx}" y="24" text-anchor="{anchor}">{ar("Target 90 %", rtl)}</text>'
           f'<polyline class="ln" points="{pts}"/>{dots}{labels}</svg>')
    return (f'<div class="{classes("ss", f"p-{platform}")}" role="img" aria-label="{ar("91 % this month, target 90 %", rtl)}">'
            f'<div class="ss-h"><span class="ss-t">{ar("Retention", rtl)}</span>'
            f'<span class="ss-s">{ar("91 % this month, target 90 %", rtl)}</span></div>{svg}</div>')


def _ratings(platform, rtl):
    parts = [("a", "again", "Again", 5), ("h", "hard", "Hard", 4), ("g", "good", "Good", 19), ("e", "easy", "Easy", 6)]
    bar = "".join(f'<i class="{c}" style="flex-grow:{n}"></i>' for c, _, _, n in parts)
    num = {False: {5: "5", 4: "4", 19: "19", 6: "6"}, True: {5: "٥", 4: "٤", 19: "١٩", 6: "٦"}}[rtl]
    lst = "".join(f'<span><i class="{c}" style="background:var(--e-study-statistics-{tok})"></i>{ar(name, rtl)} {num[n]}</span>'
                  for c, tok, name, n in parts)
    return (f'<div class="{classes("ss", f"p-{platform}")}" role="img" aria-label="{ar("How it went", rtl)}">'
            f'<div class="ss-h"><span class="ss-t">{ar("How it went", rtl)}</span><span class="ss-s">{ar("34 cards", rtl)}</span></div>'
            f'<div class="ss-rate">{bar}</div><div class="ss-rlist">{lst}</div></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "year":
        return _year(platform, rtl)
    if state == "retention":
        return _retention(platform, rtl)
    if state == "ratings":
        return _ratings(platform, rtl)
    if state == "empty":
        return _reviews(platform, rtl, empty=True)
    return _reviews(platform, rtl)
