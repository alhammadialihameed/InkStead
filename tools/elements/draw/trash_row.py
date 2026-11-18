# SPDX-License-Identifier: GPL-3.0-or-later
"""Trash row: a deleted item with where it came from, the days left, Restore and Delete permanently."""

from ._common import classes, esc

AR = {
    "Lab draft": "مسودة المختبر",
    "From Physics · Deleted 12 Nov on iPhone": "من الفيزياء · حُذف ١٢ نوفمبر على iPhone",
    "Lecture 4.pdf": "Lecture 4.pdf",
    "From All notes · Deleted 23 Oct on this iPad": "من كل الملاحظات · حُذف ٢٣ أكتوبر على هذا iPad",
    "24 days left": "بقي ٢٤ يومًا",
    "5 days left": "بقي ٥ أيام",
    "Restore": "استعادة",
    "Delete permanently": "حذف نهائي",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.tw-list{width:100%;max-width:440px;overflow:hidden;background:var(--e-trash-row-fill)}
.tw{position:relative;overflow:hidden;background:var(--e-trash-row-fill)}
.tw+.tw::before{content:"";position:absolute;top:0;inset-inline:48px 0;height:1px;background:var(--e-trash-row-divider);z-index:2}
.tw-c{position:relative;z-index:1;display:grid;grid-template-columns:auto minmax(0,1fr) auto;align-items:center;gap:4px 12px;
min-height:56px;padding:10px 14px;background:var(--e-trash-row-fill);cursor:default;transition:transform .3s var(--spring)}
.tw-c::after{content:"";position:absolute;inset:0;background:var(--e-trash-row-name);opacity:0;transition:opacity .12s;pointer-events:none}
.tw.hover .tw-c::after{opacity:.05}.tw.pressed .tw-c::after{opacity:.09}
.tw.focused::after{content:"";position:absolute;inset:3px;z-index:3;border-radius:inherit;box-shadow:inset 0 0 0 2px var(--e-trash-row-focus);pointer-events:none}
.tw-list .tw:only-child,.tw-list .tw:first-child{border-start-start-radius:inherit;border-start-end-radius:inherit}
.tw-list .tw:only-child,.tw-list .tw:last-child{border-end-start-radius:inherit;border-end-end-radius:inherit}
.tw-c>svg{width:22px;height:22px;fill:none;stroke:var(--e-trash-row-icon);stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.tw-t{display:grid;gap:2px;min-width:0}
.tw-n{font:400 var(--fs,17px)/1.3 var(--ui);color:var(--e-trash-row-name)}
.tw-m{font:400 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-trash-row-meta)}
.tw-d{font:500 calc(var(--fs,17px)*.8)/1.3 var(--ui);color:var(--e-trash-row-days);white-space:nowrap;font-variant-numeric:tabular-nums}
.tw.soon .tw-d{color:var(--e-trash-row-days-soon);font-weight:600}
.tw-a{grid-column:2/4;display:flex;flex-wrap:wrap;gap:4px 16px}
.tw-a span{display:inline-flex;align-items:center;gap:6px;min-height:32px;font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui);color:var(--e-trash-row-restore)}
.tw-a span svg{width:16px;height:16px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.tw-a .del{color:var(--e-trash-row-delete)}
.tw.dis .tw-a span{color:var(--e-trash-row-disabled)}
.tw-sw{position:absolute;inset-block:0;inset-inline-end:0;display:flex;visibility:hidden;transition:visibility 0s .3s}
.tw.swiped .tw-sw{visibility:visible;transition:none}
.tw-sw span{display:grid;place-items:center;align-content:center;gap:2px;width:84px;padding:0 6px;text-align:center;
font:600 calc(var(--fs,17px)*.7)/1.2 var(--ui)}
.tw-sw span svg{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.tw-sw .r{background:var(--e-trash-row-swipe-restore);color:var(--e-trash-row-swipe-restore-label)}
.tw-sw .x{background:var(--e-trash-row-swipe-delete);color:var(--e-trash-row-swipe-delete-label)}
.tw.swiped .tw-c{transform:translateX(-168px)}
[dir=rtl] .tw.swiped .tw-c{transform:translateX(168px)}
/* iOS: an inset grouped list, 26 pt container corners (iOS 26), swipe from the trailing edge for the two actions. */
.tw-list.p-apple{border-radius:26px}
/* Material 3: ListItem rows on a 16 dp rounded container (Expressive), 56 dp minimum; swipe reveals the actions (SwipeToDismissBox). */
.tw-list.p-android{border-radius:16px}.tw-list.p-android .tw-c{min-height:72px}
.tw-list.p-android .tw-sw span{width:84px}
/* HarmonyOS: a List in a 20 vp card; ListItem swipeAction shows the two actions. */
.tw-list.p-harmony{border-radius:20px}
"""

NOTEBOOK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17 M12 8h3.5"/></svg>'
PDF = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 13h1.5a1.25 1.25 0 0 1 0 2.5H9V13v5"/></svg>'
# Not in design/icons yet: restore (arrow back round) and delete permanently (bin with a slash), drawn inline.
RESTORE = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 14L4.5 9.5 9 5 M4.5 9.5H14a5.5 5.5 0 0 1 0 11h-3"/></svg>'
DELETE = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 6.5h15 M9.5 6.5V4.5h5v2 M6.5 6.5l1 13h9l1-13 '
          'M3.5 3.5l17 17"/></svg>')

VARIANT_STATES = [
    ("v-list", "Two rows in the trash"),
    ("soon", "Under a week left"),
    ("swiped", "Swiped open"),
]


def row(platform: str, rtl: bool, *, name="Lab draft", meta="From Physics · Deleted 12 Nov on iPhone", days="24 days left",
        icon=NOTEBOOK, cls="", toggle=False, dis=False) -> str:
    data = ' data-toggle="swiped" data-press' if toggle else ""
    dis_attr = ' aria-disabled="true"' if dis else ""
    return (f'<div class="{classes("tw", cls, dis and "dis")}"{data}>'
            f'<div class="tw-sw" aria-hidden="true"><span class="r">{RESTORE}{tr("Restore", rtl)}</span>'
            f'<span class="x">{DELETE}{tr("Delete permanently", rtl)}</span></div>'
            f'<div class="tw-c">{icon}<span class="tw-t"><span class="tw-n">{tr(name, rtl)}</span>'
            f'<span class="tw-m">{tr(meta, rtl)}</span></span><span class="tw-d">{tr(days, rtl)}</span>'
            f'<span class="tw-a"><span role="button"{dis_attr}>{RESTORE}{tr("Restore", rtl)}</span>'
            f'<span class="del" role="button"{dis_attr}>{tr("Delete permanently", rtl)}</span></span></div></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = platform
    lst = f'tw-list p-{p}'
    if state == "v-list":
        return (f'<div class="{lst}" role="list">{row(p, rtl)}'
                f'{row(p, rtl, name="Lecture 4.pdf", meta="From All notes · Deleted 23 Oct on this iPad", days="5 days left", icon=PDF, cls="soon")}</div>')
    soon = state == "soon"
    cls = classes(soon and "soon", state == "hover" and "hover", state == "pressed" and "pressed",
                  state == "focused" and "focused", state == "swiped" and "swiped")
    days = "5 days left" if soon else "24 days left"
    return f'<div class="{lst}" role="list">{row(p, rtl, days=days, cls=cls, toggle=True, dis=state == "disabled")}</div>'
