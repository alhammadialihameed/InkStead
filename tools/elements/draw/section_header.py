# SPDX-License-Identifier: GPL-3.0-or-later
"""Section header: names a group of rows; a foldable group has a chevron and its count."""

from ._common import classes, esc

AR = {
    "Overdue": "متأخرة", "Today": "اليوم", "Tomorrow": "غدًا", "Yesterday": "أمس",
    "2": "٢", "3": "٣", "1": "١",
    "Move to today": "نقل إلى اليوم",
    "Hand in lab report": "تسليم تقرير المختبر",
    "Physics · Pendulum lab, p. 3": "الفيزياء · مختبر البندول، ص ٣",
    "Email Dr. Lewis about the retake": "مراسلة د. لويس بشأن الإعادة",
    "Inbox.md, line 4": "الوارد.md، السطر ٤",
    "Titration lab": "مختبر المعايرة",
    "Chemistry · tomorrow": "الكيمياء · غدًا",
    "Sync": "المزامنة",
    "Sync and devices": "المزامنة والأجهزة",
    "On, 4 devices": "تعمل، ٤ أجهزة",
    "Back up library": "نسخ المكتبة احتياطيًا",
    "Weekly": "أسبوعيًا",
    "Physics lab": "مختبر الفيزياء",
    "09:41": "٠٩:٤١",
    "Lecture 4.pdf": "المحاضرة ٤.pdf",
    "08:15": "٠٨:١٥",
    "Fold": "طي",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CHEV = "M6 9.5l6 6 6-6"

CSS = """
.shw{display:grid;width:100%;max-width:440px;font-size:var(--fs,15px)}
.shg{display:grid}
.sh{position:relative;display:flex;align-items:center;gap:8px;min-height:44px;padding:4px 8px;border-radius:10px;cursor:pointer}
.sh .ch{flex:none;width:22px;height:22px;fill:none;stroke:var(--e-section-header-chevron);stroke-width:1.75;stroke-linecap:round;
stroke-linejoin:round;transition:transform .2s var(--spring)}
.sh .tt{font-weight:var(--tw);font-size:var(--tf);color:var(--e-section-header-title)}
.sh.od .tt{color:var(--e-section-header-overdue)}
.sh .ct{font-size:.88em;font-variant-numeric:tabular-nums;color:var(--e-section-header-count)}
.sh .gr{flex:1}
.sh .ac{display:inline-flex;align-items:center;min-height:36px;padding:0 6px;font-weight:600;font-size:.92em;color:var(--e-section-header-action)}
.sh .ac.off{color:var(--e-section-header-disabled)}
.sh.hover::after,.sh.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-section-header-title);opacity:.06}
.sh.pressed::after{opacity:.12}
.sh.focused{outline:2px solid var(--e-section-header-focus);outline-offset:2px}
.shg .rows{display:grid;overflow:hidden;max-height:300px;transition:max-height .25s var(--spring),opacity .2s}
.shg.folded .rows{max-height:0;opacity:0}
.shg .rw{display:grid;gap:2px;padding:8px 8px 8px var(--ri);border-top:1px solid var(--e-section-header-divider)}
.shg .rw:first-child{border-top:0}
.shg .rw b{font-weight:400;color:var(--e-section-header-row)}
.shg .rw small{font-size:.8em;color:var(--e-section-header-row-meta)}
.shg.grp{border-radius:12px;background:var(--e-section-header-group);--ri:14px}
.shw .small{padding:14px 8px 6px;font-size:.82em;font-weight:500;color:var(--e-section-header-small)}
/* iPad and iPhone: the chevron leads (as in the Tasks canvas), down when open, to the trailing side when folded;
   title 17 pt semibold (headerProminence increased). */
.shw.p-apple{--tw:600;--tf:1.1em;--ri:38px}
.shw.p-apple .shg.folded .ch{transform:rotate(-90deg)}
[dir=rtl] .shw.p-apple .shg.folded .ch{transform:rotate(90deg)}
/* Android: a ListItem header, title 14 sp medium, the expand icon at the trailing end: up when open, down when folded. */
.shw.p-android{--tw:500;--tf:1em;--ri:16px}
.shw.p-android .sh{min-height:48px;padding-inline:16px 8px;border-radius:0}
.shw.p-android .sh .ch{order:5;transform:rotate(180deg)}
.shw.p-android .shg.folded .ch{transform:none}
/* HarmonyOS: a ListItemGroup header, title 16 fp medium, the arrow at the trailing end. */
.shw.p-harmony{--tw:500;--tf:1.05em;--ri:12px}
.shw.p-harmony .sh .ch{order:5;transform:rotate(180deg)}
.shw.p-harmony .shg.folded .ch{transform:none}
"""


def header(title, count, rtl, cls="", action="", off=False, toggle=False, expanded=True):
    chev = f'<svg class="ch" viewBox="0 0 24 24" aria-hidden="true"><path d="{CHEV}"/></svg>'
    d = ' aria-disabled="true"' if off else ""
    act = f'<span class="{classes("ac", off and "off")}" role="button"{d}>{ar(action, rtl)}</span>' if action else ""
    press = " data-press" if toggle else ""
    return (f'<div class="{classes("sh", cls)}" role="button" aria-expanded="{str(expanded).lower()}"{press}>{chev}'
            f'<span class="tt" role="heading">{ar(title, rtl)}</span><span class="ct">{ar(count, rtl)}</span><span class="gr"></span>{act}</div>')


def rows(items, rtl):
    return '<div class="rows">' + "".join(f'<div class="rw"><b>{ar(a, rtl)}</b><small>{ar(b, rtl)}</small></div>'
                                           for a, b in items) + "</div>"


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    wrap = classes("shw", f"p-{platform}")
    if state == "settings":
        return (f'<div class="{wrap}"><div class="small" role="heading">{ar("Sync", rtl)}</div>'
                f'<div class="shg grp">{rows([("Sync and devices", "On, 4 devices"), ("Back up library", "Weekly")], rtl)}</div></div>')
    if state == "recent":
        return (f'<div class="{wrap}"><div class="shg">{header("Today", "2", rtl)}'
                f'{rows([("Physics lab", "09:41"), ("Lecture 4.pdf", "08:15")], rtl)}</div>'
                f'<div class="shg folded">{header("Yesterday", "3", rtl, expanded=False)}</div></div>')
    folded = state == "folded"
    cls = classes("od", state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused")
    over = (f'<div class="{classes("shg", folded and "folded")}" data-toggle="folded">'
            f'{header("Overdue", "2", rtl, cls, "Move to today", off=state == "disabled", toggle=True, expanded=not folded)}'
            f'{rows([("Hand in lab report", "Physics · Pendulum lab, p. 3"), ("Email Dr. Lewis about the retake", "Inbox.md, line 4")], rtl)}</div>')
    today = (f'<div class="shg">{header("Tomorrow", "1", rtl)}{rows([("Titration lab", "Chemistry · tomorrow")], rtl)}</div>')
    return f'<div class="{wrap}">{over}{today}</div>'


VARIANT_STATES = [
    ("rest", "Foldable groups in Tasks"),
    ("recent", "Recent by day"),
    ("settings", "Settings group"),
]
