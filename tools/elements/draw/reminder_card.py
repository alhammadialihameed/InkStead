# SPDX-License-Identifier: GPL-3.0-or-later
"""Reminder card: an in-app reminder that drops from the top edge, with Done and Later."""

from ._common import classes, esc

AR = {
    "Reminder, today 16:00": "تذكير، اليوم ١٦:٠٠",
    "Hand in the lab report": "تسليم تقرير المختبر",
    "Week plan · line 12": "خطة الأسبوع · السطر ١٢",
    "Done": "تم",
    "Later": "لاحقًا",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# bell and chevron drawn here (bell is missing from design/icons; chevron-down is in it), 24 by 24, 1.75.
BELL = ('<svg class="bell" viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.5 2h-14z '
        'M10 20.5h4"/></svg>')
CHEV = '<svg class="chev" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 9.5l6 6 6-6"/></svg>'

CSS = """
.rmd-stage{position:relative;width:100%;max-width:460px;min-height:210px;border-radius:10px;overflow:hidden;
background:var(--c-surface);padding-top:var(--top,10px)}
.rmd-stage .bg{position:absolute;inset:0;display:grid;align-content:start;gap:8px;padding:72px 14px 0}
.rmd-stage .bg i{display:block;height:12px;border-radius:6px;background:var(--c-surface-sunken)}
.rmd-stage .bg i:nth-child(2){width:70%}.rmd-stage .bg i:nth-child(3){width:85%}
.rmd{position:relative;display:grid;gap:var(--gap);margin-inline:var(--mx);padding:var(--pad);border-radius:var(--r);
background:var(--e-reminder-card-container);box-shadow:inset 0 0 0 1px var(--e-reminder-card-edge),0 10px 30px rgba(0,0,0,.18);
transition:transform .2s ease-out,opacity .2s ease-out}
.rmd.up{transform:translateY(-120%);opacity:0}
.rmd .hd{display:flex;align-items:center;gap:8px;font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-reminder-card-when)}
.rmd .bell{width:calc(var(--fs,17px)*1.1);height:calc(var(--fs,17px)*1.1);flex:none;fill:none;stroke:var(--e-reminder-card-bell);
stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;transform-origin:50% 15%}
.rmd .task{margin:0;font:600 var(--fs,17px)/1.3 var(--ui);color:var(--e-reminder-card-task)}
.rmd .src{margin:0;font-size:calc(var(--fs,17px)*.82);line-height:1.3;color:var(--e-reminder-card-source)}
.rmd .acts{display:flex;flex-wrap:wrap;gap:8px;justify-content:var(--justify);margin-top:4px}
.rmd .a{position:relative;display:inline-flex;align-items:center;justify-content:center;gap:4px;min-height:var(--ah);padding:0 var(--apx);
border-radius:999px;font:600 var(--afs)/1.2 var(--ui);cursor:pointer;white-space:nowrap}
.rmd .a.done{background:var(--e-reminder-card-done-fill);color:var(--e-reminder-card-done-text)}
.rmd .a.later{background:var(--e-reminder-card-later-fill);color:var(--e-reminder-card-later-text)}
.rmd .chev{width:1em;height:1em;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.rmd .a.hover::after,.rmd .a.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:.1}
.rmd .a.pressed::after{opacity:.18}
.rmd .a.pressed{transform:scale(var(--press))}
.rmd .a.focused{outline:2px solid var(--e-reminder-card-focus);outline-offset:2px}
.rmd .a.dis{background:var(--e-reminder-card-disabled-fill);color:var(--e-reminder-card-disabled-text);cursor:default}
/* iPad and iPhone: like a system banner, 24 pt corners, at most 420 pt wide, two capsule buttons that share the width. */
.rmd.p-apple{--mx:10px;--pad:14px 16px 16px;--r:24px;--gap:4px;--justify:stretch;--ah:40px;--apx:16px;
--afs:calc(var(--fs,17px)*.88);--press:.96;max-width:420px}
.rmd.p-apple .a{flex:1 1 6em}
/* Material 3: an elevated card with 16 dp corners, a filled button for Done and a text button for Later, at the end. */
.rmd.p-android{--mx:8px;--pad:16px 16px 10px;--r:16px;--gap:4px;--justify:flex-end;--ah:40px;--apx:16px;
--afs:calc(var(--fs,17px)*.82);--press:1}
.rmd.p-android .a.later:not(.dis){background:transparent}
.rmd.p-android .a.later{order:-1}
/* HarmonyOS: a floating card with 20 vp corners, two capsule buttons side by side, 40 vp. */
.rmd.p-harmony{--mx:12px;--pad:14px 16px 14px;--r:20px;--gap:4px;--justify:stretch;--ah:40px;--apx:12px;
--afs:calc(var(--fs,17px)*.88);--press:.95}
.rmd.p-harmony .a{flex:1 1 6em}
.rmd.p-harmony .a.later{order:-1}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    dis = state == "disabled"
    done = classes("a", "done", state == "hover" and "hover", state == "pressed" and "pressed",
                   state == "focused" and "focused", dis and "dis")
    later = classes("a", "later", dis and "dis")
    dd = ' aria-disabled="true"' if dis else ""
    later_btn = f'<span class="{later}" role="button"{dd}>{ar("Later", rtl)}{CHEV}</span>'
    done_btn = f'<span class="{done}" role="button"{dd} data-press>{ar("Done", rtl)}</span>'
    return (f'<div class="rmd-stage"><div class="bg" aria-hidden="true"><i></i><i></i><i></i></div>'
            f'<div class="{classes("rmd", f"p-{platform}")}" role="alert" data-toggle="up">'
            f'<div class="hd">{BELL}<span>{ar("Reminder, today 16:00", rtl)}</span></div>'
            f'<p class="task">{ar("Hand in the lab report", rtl)}</p><p class="src">{ar("Week plan · line 12", rtl)}</p>'
            f'<div class="acts">{later_btn}{done_btn}</div></div></div>')
