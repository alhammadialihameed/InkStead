# SPDX-License-Identifier: GPL-3.0-or-later
"""Date quick picks: a task's date in one tap, then Remind me, Repeat and Priority."""

from ._common import classes, esc

AR = {
    "Today": "اليوم",
    "Tomorrow": "غدًا",
    "Next week": "الأسبوع القادم",
    "Pick a date…": "اختيار تاريخ…",
    "No date": "بلا تاريخ",
    "Remind me": "ذكّرني",
    "Repeat": "تكرار",
    "Priority": "الأولوية",
    "None": "لا شيء",
    "Never": "أبدًا",
    "9:00": "9:00",
    "Notifications are off for Inkstead.": "الإشعارات متوقفة لتطبيق Inkstead.",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.dq{display:grid;gap:12px;width:100%;max-width:360px}
.dq-chips{display:flex;flex-wrap:wrap;gap:8px}
.dq-c{position:relative;display:inline-flex;align-items:center;gap:6px;min-height:calc(var(--fs,17px)*1.88);padding:0 12px;
font:500 calc(var(--fs,17px)*.82)/1.2 var(--ui);white-space:nowrap;cursor:pointer;
background:var(--e-date-quick-picks-chip-fill);color:var(--e-date-quick-picks-chip-label);
box-shadow:inset 0 0 0 1px var(--e-date-quick-picks-chip-edge);transition:background .12s,box-shadow .12s,transform .12s}
.dq-c::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0;transition:opacity .12s}
.dq svg{width:calc(var(--fs,17px)*1.06);height:calc(var(--fs,17px)*1.06);flex:none;fill:none;stroke:currentColor;
stroke-width:1.9;stroke-linecap:round;stroke-linejoin:round}
.dq-c svg{width:calc(var(--fs,17px)*.94);height:calc(var(--fs,17px)*.94)}
.dq-c .ck{display:none;stroke-width:2.4}
.dq-c.sel{background:var(--e-date-quick-picks-chosen-fill);color:var(--e-date-quick-picks-chosen-label);
box-shadow:inset 0 0 0 1.5px var(--e-date-quick-picks-chosen-edge)}
.dq-c.sel .ck{display:block}
.dq-c.hover::after{opacity:.08}.dq-c.pressed::after{opacity:.12}
.dq-c.focused{outline:2px solid var(--e-date-quick-picks-focus);outline-offset:2px}
.dq-rows{display:grid}
.dq-r{display:flex;align-items:center;gap:12px;min-height:44px;padding:4px 2px;font:400 var(--fs,17px)/1.3 var(--ui);
color:var(--e-date-quick-picks-row-label)}
.dq-r + .dq-r{box-shadow:0 -1px 0 var(--e-date-quick-picks-divider)}
.dq-r .ic{color:var(--e-date-quick-picks-row-icon);display:grid}
.dq-r .lb{flex:1;min-width:0}
.dq-r .lb small{display:block;font-size:calc(var(--fs,17px)*.76);color:var(--e-date-quick-picks-row-value)}
.dq-r .v{color:var(--e-date-quick-picks-row-value);font-variant-numeric:tabular-nums;white-space:nowrap}
.dq-r .chev{color:var(--e-date-quick-picks-row-icon);width:calc(var(--fs,17px)*.82)}
.dq-r.dis,.dq-r.dis .ic,.dq-r.dis .v,.dq-r.dis .chev{color:var(--e-date-quick-picks-disabled)}
[dir=rtl] .dq-r .chev{transform:scaleX(-1)}
/* iOS: capsule chips, rows like a grouped list in the popover; Pick a date opens the graphical calendar. */
.dq.p-apple .dq-c{border-radius:999px;font-size:calc(var(--fs,17px)*.88);font-weight:400}
.dq.p-apple .dq-c.pressed{transform:scale(.97)}
/* Material 3: FilterChips with 8 dp corners and the leading check; ListItem rows. */
.dq.p-android .dq-c{border-radius:8px;padding:0 16px}
.dq.p-android .dq-c.sel{padding-inline-start:8px}
.dq.p-android .dq-r .chev{display:none}
/* HarmonyOS: capsule chips; list rows with the arrow at the end. */
.dq.p-harmony .dq-c{border-radius:999px}
"""

CHECK = '<svg class="ck" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
CAL = ('<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="4.5" y="6" width="15" height="13.5" rx="2.5"/>'
       '<path d="M4.5 10.5h15M8.5 4v4M15.5 4v4"/></svg>')
BELL = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.5 2H5z"/>'
        '<path d="M10 20.5a2 2 0 0 0 4 0"/></svg>')
REPEAT = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 11V9.5A2.5 2.5 0 0 1 7.5 7H18l-3-3M19 13v1.5'
          'a2.5 2.5 0 0 1-2.5 2.5H6l3 3"/></svg>')
FLAG = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 20.5V4.5M6 5h11l-2.5 4 2.5 4H6"/></svg>'
CHEV = '<svg class="chev" viewBox="0 0 24 24" aria-hidden="true"><path d="M9.5 6l6 6-6 6"/></svg>'

PICKS = ["Today", "Tomorrow", "Next week", "Pick a date…", "No date"]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    chosen = state == "selected"
    chips = []
    for w in PICKS:
        main = w == "Tomorrow"
        focus = state == "focused" and w == "Pick a date…"
        cls = classes("dq-c", main and chosen and "sel", main and state == "hover" and "hover",
                      main and state == "pressed" and "pressed", focus and "focused")
        data = ' data-toggle="sel" data-press' if main else ""
        lead = CAL if w == "Pick a date…" else ""
        sel = str(main and chosen).lower()
        chips.append(f'<span class="{cls}" role="radio" aria-checked="{sel}"{data}>{CHECK}{lead}{tr(w, rtl)}</span>')
    remind = tr("9:00", rtl) if chosen else tr("None", rtl)
    dis = state == "disabled"
    hint = f'<small>{tr("Notifications are off for Inkstead.", rtl)}</small>' if dis else ""
    rows = (
        f'<div class="{classes("dq-r", dis and "dis")}" role="button"{" aria-disabled=true" if dis else ""}>'
        f'<span class="ic">{BELL}</span><span class="lb">{tr("Remind me", rtl)}{hint}</span>'
        f'<span class="v">{remind}</span>{CHEV}</div>'
        f'<div class="dq-r" role="button"><span class="ic">{REPEAT}</span><span class="lb">{tr("Repeat", rtl)}</span>'
        f'<span class="v">{tr("Never", rtl)}</span>{CHEV}</div>'
        f'<div class="dq-r" role="button"><span class="ic">{FLAG}</span><span class="lb">{tr("Priority", rtl)}</span>'
        f'<span class="v">{tr("None", rtl)}</span>{CHEV}</div>'
    )
    return (f'<div class="dq p-{platform}"><div class="dq-chips" role="radiogroup">{"".join(chips)}</div>'
            f'<div class="dq-rows">{rows}</div></div>')
