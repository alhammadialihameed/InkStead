# SPDX-License-Identifier: GPL-3.0-or-later
"""Side panel: a panel beside the open note (Pages, Note info, Transcript, PDF sidebar, source page, card editor)."""

from ._common import classes, esc

AR = {
    "Pages": "الصفحات",
    "Select": "تحديد",
    "Close": "إغلاق",
    "Page": "الصفحة",
    "Forces": "القوى",
    "Pendulum": "البندول",
    "Lab notes": "ملاحظات المختبر",
    "Note info": "معلومات الملاحظة",
    "Folder": "المجلد",
    "Physics": "الفيزياء",
    "Created": "أُنشئت",
    "3 Nov": "٣ نوفمبر",
    "Edited": "عُدّلت",
    "10 min ago": "قبل ١٠ دقائق",
    "Size": "الحجم",
    "18.2 MB": "١٨٫٢ م.ب",
    "Done": "تم",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(n: int, rtl: bool) -> str:
    s = str(n)
    return s.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else s


CLOSE = ('<svg class="spn-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12 M18 6L6 18"/></svg>')

CSS = """
.spn{position:relative;display:flex;flex-direction:column;width:100%;max-width:320px;min-height:300px;font-family:var(--ui);
background:var(--e-side-panel-pane);color:var(--e-side-panel-text);transition:transform .35s var(--spring),opacity .25s ease-out}
.spn.out{transform:translateX(24px);opacity:0}
[dir=rtl] .spn.out{transform:translateX(-24px)}
.spn .spn-i{width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.spn .hd{display:flex;align-items:center;gap:4px;min-height:var(--hh);padding:0 6px 0 16px}
.spn .hd h3{flex:1;min-width:0;margin:0;font:var(--tw) var(--tfs)/1.2 var(--ui);color:var(--e-side-panel-title)}
.spn .tx{display:inline-flex;align-items:center;min-height:40px;padding:0 10px;border-radius:999px;
font:500 calc(var(--fs,17px)*.94)/1.2 var(--ui);color:var(--e-side-panel-action);cursor:pointer}
.spn .tx.dis{color:var(--e-side-panel-action-disabled);cursor:default}
.spn .cl{position:relative;display:grid;place-items:center;width:40px;height:40px;border-radius:999px;color:var(--e-side-panel-icon);cursor:pointer}
.spn .cl.hover,.spn .cl.pressed{background:var(--e-side-panel-highlight)}
.spn .cl.pressed{transform:scale(.94)}
.spn .cl.focused{outline:2px solid var(--e-side-panel-focus);outline-offset:2px}
.spn .body{display:grid;gap:4px;padding:4px 12px 14px}
.spn .pg{display:flex;align-items:center;gap:12px;padding:6px 6px;border-radius:12px}
.spn .th{flex:none;width:44px;aspect-ratio:210/297;border-radius:4px;background:var(--e-side-panel-page);
box-shadow:inset 0 0 0 1px var(--e-side-panel-page-edge);transition:box-shadow .2s ease-out}
.spn .pg.cur .th{box-shadow:inset 0 0 0 1px var(--e-side-panel-page-edge),0 0 0 2.5px var(--e-side-panel-current)}
.spn .pg span{display:grid;min-width:0;font:500 calc(var(--fs,17px)*.94)/1.25 var(--ui);color:var(--e-side-panel-text)}
.spn .pg small{font-weight:400;font-size:calc(var(--fs,17px)*.76);color:var(--e-side-panel-meta)}
.spn .pg.cur span{color:var(--e-side-panel-current);font-weight:700}
.spn .kv{display:flex;justify-content:space-between;gap:12px;min-height:44px;align-items:center;padding:0 4px;
font-size:calc(var(--fs,17px)*.88);box-shadow:inset 0 -1px 0 var(--e-side-panel-page-edge)}
.spn .kv b{font-weight:400;color:var(--e-side-panel-meta)}
.spn .grab{width:36px;height:5px;margin:8px auto 2px;border-radius:3px;background:var(--e-side-panel-grabber)}
/* iPad (SwiftUI inspector): a trailing column the height of the editor, a 1 pt edge on its leading side; header with
   the title, a text action and Close. */
.spn.p-apple{--hh:52px;--tfs:var(--fs,17px);--tw:600;box-shadow:inset 1px 0 0 var(--e-side-panel-edge);border-radius:0 12px 12px 0}
[dir=rtl] .spn.p-apple{box-shadow:inset -1px 0 0 var(--e-side-panel-edge);border-radius:12px 0 0 12px}
/* Android: our own pane in the shape of Material's standard side sheet: 56 dp header, title 22 sp, Close at the end. */
.spn.p-android{--hh:64px;--tfs:calc(var(--fs,17px)*1.29);--tw:400;box-shadow:inset 1px 0 0 var(--e-side-panel-edge);
border-radius:0 12px 12px 0}
[dir=rtl] .spn.p-android{box-shadow:inset -1px 0 0 var(--e-side-panel-edge);border-radius:12px 0 0 12px}
.spn.p-android .hd{padding-inline-start:24px}
/* HarmonyOS: SideBarContainer's side bar at the end, title 20 fp bold, 16 vp corners on the open side. */
.spn.p-harmony{--hh:56px;--tfs:calc(var(--fs,17px)*1.18);--tw:700;box-shadow:inset 1px 0 0 var(--e-side-panel-edge);
border-radius:0 16px 16px 0}
[dir=rtl] .spn.p-harmony{box-shadow:inset -1px 0 0 var(--e-side-panel-edge);border-radius:16px 0 0 16px}
/* Phones: the same content in a sheet from the bottom edge, with a grabber. */
.spn.phone{border-radius:22px 22px 0 0;box-shadow:inset 0 0 0 1px var(--e-side-panel-edge),0 -6px 24px rgba(0,0,0,.12);min-height:0}
"""

VARIANT_STATES = [("v-info", "Note info"), ("v-phone", "On a phone: a sheet")]


def header(title: str, rtl: bool, state: str = "rest", action: str = "Select", close: bool = True) -> str:
    cl = classes("cl", state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused")
    dis = state == "disabled"
    dd = ' aria-disabled="true"' if dis else ""
    act = f'<span class="{classes("tx", dis and "dis")}" role="button"{dd}>{ar(action, rtl)}</span>' if action else ""
    btn = f'<span class="{cl}" role="button" aria-label="{ar("Close", rtl)}" data-press>{CLOSE}</span>' if close else ""
    return f'<div class="hd"><h3>{ar(title, rtl)}</h3>{act}{btn}</div>'


def pages(current: int, rtl: bool) -> str:
    out = []
    for n, name in ((41, "Forces"), (42, "Pendulum"), (43, "Lab notes")):
        cur = n == current
        attrs = ' aria-current="page"' if cur else ""
        out.append(f'<div class="{classes("pg", cur and "cur")}" role="button"{attrs}><span class="th"></span>'
                   f'<span>{ar("Page", rtl)} {num(n, rtl)}<small>{ar(name, rtl)}</small></span></div>')
    return "".join(out)


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-info":
        rows = "".join(f'<div class="kv"><span>{ar(k, rtl)}</span><b>{ar(v, rtl)}</b></div>' for k, v in
                       (("Folder", "Physics"), ("Created", "3 Nov"), ("Edited", "10 min ago"), ("Size", "18.2 MB")))
        return (f'<aside class="{classes("spn", f"p-{platform}")}" aria-label="{ar("Note info", rtl)}">'
                f'{header("Note info", rtl, action="")}<div class="body">{rows}</div></aside>')
    if state == "v-phone":
        return (f'<aside class="{classes("spn", f"p-{platform}", "phone")}" aria-label="{ar("Pages", rtl)}">'
                f'<span class="grab"></span>{header("Pages", rtl, action="Done", close=False)}<div class="body">{pages(42, rtl)}</div></aside>')
    current = 43 if state == "selected" else 42
    return (f'<aside class="{classes("spn", f"p-{platform}")}" aria-label="{ar("Pages", rtl)}" data-toggle="out">'
            f'{header("Pages", rtl, state)}<div class="body">{pages(current, rtl)}</div></aside>')
