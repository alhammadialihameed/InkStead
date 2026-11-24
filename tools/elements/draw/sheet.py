# SPDX-License-Identifier: GPL-3.0-or-later
"""Sheet: a modal panel for a short task: form sheet, bottom sheet on phones, pushed page, share extension."""

from ._common import classes, esc

AR = {
    "New folder": "مجلد جديد",
    "Cancel": "إلغاء",
    "Done": "تم",
    "Name": "الاسم",
    "Physics lab": "مختبر الفيزياء",
    "Shown in the sidebar under Folders.": "يظهر في الشريط الجانبي تحت المجلدات.",
    "Color": "اللون",
    "Petrol": "بترولي",
    "Folder color": "لون المجلد",
    "Back": "رجوع",
    "Save to Inkstead": "حفظ في Inkstead",
    "Save": "حفظ",
    "Folder": "المجلد",
    "Inbox": "الوارد",
    "Lecture 5.pdf": "المحاضرة ٥.pdf",
    "Sand": "رملي",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


BACK = '<svg class="sht-i flip" viewBox="0 0 24 24" aria-hidden="true"><path d="M14.5 5.5L8 12l6.5 6.5"/></svg>'
NEXT = '<svg class="sht-i flip" viewBox="0 0 24 24" aria-hidden="true"><path d="M9.5 5.5L16 12l-6.5 6.5"/></svg>'
CHECK = '<svg class="sht-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'

CSS = """
.sht-scrim{display:grid;place-items:var(--place,center);width:100%;min-height:270px;padding:16px 10px;border-radius:10px;
background:var(--c-scrim);transition:background .25s ease-out}
.sht-scrim.out{background:transparent}
.sht{display:grid;gap:12px;width:100%;max-width:var(--w);padding:var(--pad);border-radius:var(--r);font-family:var(--ui);
background:var(--e-sheet-container);box-shadow:inset 0 0 0 1px var(--e-sheet-edge),0 18px 48px rgba(0,0,0,.22);
color:var(--e-sheet-body);transition:transform .4s var(--spring),opacity .25s ease-out}
.sht-scrim.out .sht{transform:translateY(40px);opacity:0}
.sht .sht-i{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.9;stroke-linecap:round;stroke-linejoin:round;flex:none}
[dir=rtl] .sht .sht-i.flip{transform:scaleX(-1)}
.sht .grab{width:36px;height:5px;margin:-4px auto 0;border-radius:3px;background:var(--e-sheet-grabber)}
.sht .hd{display:grid;grid-template-columns:1fr auto 1fr;align-items:center;gap:8px;min-height:44px}
.sht .hd h3{margin:0;font:600 var(--fs,17px)/1.2 var(--ui);color:var(--e-sheet-title);text-align:center}
.sht .hd .end{justify-self:end}
.sht .tb{position:relative;display:inline-flex;align-items:center;gap:2px;min-height:40px;padding:0 10px;border-radius:999px;
font:400 var(--fs,17px)/1.2 var(--ui);color:var(--e-sheet-action);cursor:pointer;white-space:nowrap;justify-self:start}
.sht .tb.strong{font-weight:600}
.sht .tb.hover::after,.sht .tb.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:.08}
.sht .tb.pressed::after{opacity:.14}
.sht .tb.focused{outline:2px solid var(--e-sheet-focus);outline-offset:2px}
.sht .tb.dis{color:var(--e-sheet-action-disabled);cursor:default}
.sht .fld{display:grid;gap:6px}
.sht .fld label{font:600 calc(var(--fs,17px)*.82)/1.3 var(--ui);color:var(--e-sheet-title)}
.sht .row{display:flex;align-items:center;gap:10px;min-height:46px;padding:0 14px;border-radius:12px;background:var(--e-sheet-field);
font-size:var(--fs,17px);color:var(--e-sheet-body)}
.sht .row .v{margin-inline-start:auto;color:var(--e-sheet-text);font-size:calc(var(--fs,17px)*.94)}
.sht .row .ph{color:var(--e-sheet-text)}
.sht .row .tick{margin-inline-start:auto;color:var(--e-sheet-action)}
.sht .row + .row{margin-top:-6px}
.sht p.x{margin:0;font-size:calc(var(--fs,17px)*.82);line-height:1.35;color:var(--e-sheet-text)}
.sht .acts{display:flex;justify-content:flex-end;gap:8px;flex-wrap:wrap}
/* iPad (iOS 26): a form sheet in the middle, at most 540 pt wide, 32 pt corners; Cancel leading, the title centered,
   Done trailing and bold (decision 25). Liquid Glass at the half-height detent on iPhone; solid here. */
.sht.p-apple{--w:420px;--pad:12px 14px 20px;--r:32px}
/* Material 3: modal bottom sheet, 28 dp top corners, a 32 by 4 dp drag handle, title at the start, Cancel and Done as
   text buttons at the end of the sheet. */
.sht.p-android{--w:440px;--pad:16px 20px 16px;--r:28px 28px 0 0}
.sht-scrim:has(.p-android){--place:end center;padding-bottom:0}
.sht.p-android .hd{display:block;min-height:0}
.sht.p-android .hd h3{text-align:start;font-weight:400;font-size:calc(var(--fs,17px)*1.29)}
.sht.p-android .grab{width:32px;height:4px;margin:-4px auto 4px}
.sht.p-android .tb{font-weight:500;font-size:calc(var(--fs,17px)*.82)}
/* HarmonyOS: bindSheet, 32 vp corners, a drag bar, Cancel and Done in the title row, title bold. */
.sht.p-harmony{--w:440px;--pad:12px 16px 20px;--r:32px 32px 0 0}
.sht-scrim:has(.p-harmony){--place:end center;padding-bottom:0}
.sht.p-harmony .hd h3{font-weight:700;font-size:calc(var(--fs,17px)*1.12)}
.sht.p-harmony .tb{font-size:calc(var(--fs,17px)*.94)}
.sht.p-harmony .grab{width:28px;height:4px}
/* iPhone: the same sheet rising from the bottom edge with a grabber. */
.sht.phone{--r:32px 32px 0 0}
.sht-scrim.phone{--place:end center;padding-bottom:0}
"""

VARIANT_STATES = [
    ("v-phone", "Bottom sheet on a phone"),
    ("v-pushed", "Pushed page inside a sheet"),
    ("v-share", "Share extension sheet"),
]


def tb(label: str, rtl: bool, *mods: str, press: bool = False) -> str:
    dd = ' aria-disabled="true"' if "dis" in mods else ""
    pp = " data-press" if press else ""
    return f'<span class="{classes("tb", *mods)}" role="button"{dd}{pp}>{ar(label, rtl)}</span>'


def body(rtl: bool, empty: bool = False) -> str:
    val = f'<span class="ph">{ar("Name", rtl)}</span>' if empty else ar("Physics lab", rtl)
    return (f'<div class="fld"><label>{ar("Name", rtl)}</label><div class="row">{val}</div>'
            f'<p class="x">{ar("Shown in the sidebar under Folders.", rtl)}</p></div>'
            f'<div class="row">{ar("Color", rtl)}<span class="v">{ar("Petrol", rtl)}</span>{NEXT}</div>')


def sheet(platform: str, inner: str, label: str, phone: bool = False) -> str:
    scrim = classes("sht-scrim", phone and "phone")
    return (f'<div class="{scrim}" data-toggle="out"><div class="{classes("sht", f"p-{platform}", phone and "phone")}" '
            f'role="dialog" aria-modal="true" aria-label="{label}">{inner}</div></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    title = f'<h3>{ar("New folder", rtl)}</h3>'
    if state == "v-phone":
        hd = f'<div class="hd">{tb("Cancel", rtl)}{title}<span class="end">{tb("Done", rtl, "strong")}</span></div>'
        return sheet("apple", '<span class="grab"></span>' + hd + body(rtl), ar("New folder", rtl), phone=True)
    if state == "v-pushed":
        back = f'<span class="tb" role="button">{BACK}{ar("Back", rtl)}</span>'
        hd = (f'<div class="hd">{back}<h3>{ar("Folder color", rtl)}</h3><span class="end">{tb("Done", rtl, "strong")}</span></div>')
        rows = (f'<div class="row">{ar("Petrol", rtl)}<span class="tick">{CHECK}</span></div>'
                f'<div class="row">{ar("Sand", rtl)}</div>')
        return sheet(platform, hd + rows, ar("Folder color", rtl))
    if state == "v-share":
        hd = (f'<div class="hd">{tb("Cancel", rtl)}<h3>{ar("Save to Inkstead", rtl)}</h3>'
              f'<span class="end">{tb("Save", rtl, "strong")}</span></div>')
        rows = (f'<div class="row">{esc("Lecture 5.pdf") if not rtl else ar("Lecture 5.pdf", rtl)}</div>'
                f'<div class="row">{ar("Folder", rtl)}<span class="v">{ar("Inbox", rtl)}</span>{NEXT}</div>')
        return sheet(platform, hd + rows, ar("Save to Inkstead", rtl))
    dis = state == "disabled"
    done = tb("Done", rtl, "strong", state == "hover" and "hover", state == "pressed" and "pressed",
              state == "focused" and "focused", dis and "dis", press=True)
    cancel = tb("Cancel", rtl)
    grab = '<span class="grab"></span>' if platform in ("android", "harmony") else ""
    if platform == "android":
        inner = (grab + f'<div class="hd">{title}</div>' + body(rtl, empty=dis) + f'<div class="acts">{cancel}{done}</div>')
    else:
        inner = grab + f'<div class="hd">{cancel}{title}<span class="end">{done}</span></div>' + body(rtl, empty=dis)
    return sheet(platform, inner, ar("New folder", rtl))
