# SPDX-License-Identifier: GPL-3.0-or-later
"""Filter menu chip: a filter that opens a menu; it names its value once one is set."""

from ._common import classes, esc

AR = {
    "Folder": "المجلد",
    "Folder: Biology": "المجلد: الأحياء",
    "Tag": "الوسم",
    "Date": "التاريخ",
    "Kind": "النوع",
    "+chem": "+كيمياء",
    "Kind: Ink": "النوع: حبر",
    "Deck": "المجموعة",
    "Deck: Physics": "المجموعة: الفيزياء",
    "Clear filter": "مسح عامل التصفية",
    "2 of 11": "2 من 11",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.fm-row{display:flex;flex-wrap:wrap;gap:8px;align-items:center}
.fm-row .cnt{font:400 calc(var(--fs,17px)*.82)/1.2 var(--ui);color:var(--e-filter-menu-chip-count);font-variant-numeric:tabular-nums}
.fm{position:relative;display:inline-flex;align-items:center;gap:4px;min-height:calc(var(--fs,17px)*1.88);
padding-inline:12px 8px;font:500 calc(var(--fs,17px)*.82)/1.2 var(--ui);white-space:nowrap;cursor:pointer;
background:var(--e-filter-menu-chip-fill);color:var(--e-filter-menu-chip-label);
box-shadow:inset 0 0 0 1px var(--e-filter-menu-chip-edge);transition:background .12s,box-shadow .12s,transform .12s}
.fm::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0;transition:opacity .12s;pointer-events:none}
.fm svg{width:calc(var(--fs,17px)*.94);height:calc(var(--fs,17px)*.94);flex:none;fill:none;stroke:currentColor;
stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.fm .chev{color:var(--e-filter-menu-chip-chevron);transition:transform .2s var(--spring)}
.fm .ck,.fm .x,.fm .val{display:none}
.fm.set{background:var(--e-filter-menu-chip-set-fill);color:var(--e-filter-menu-chip-set-label);
box-shadow:inset 0 0 0 1.5px var(--e-filter-menu-chip-set-edge);padding-inline-end:4px}
.fm.set .val{display:inline}.fm.set .name{display:none}
.fm.set .chev{color:var(--e-filter-menu-chip-set-label)}
.fm.set .x{display:grid;place-items:center;width:calc(var(--fs,17px)*1.5);height:calc(var(--fs,17px)*1.5);border-radius:999px;
color:var(--e-filter-menu-chip-clear)}
.fm.open .chev{transform:rotate(180deg)}
.fm.hover::after{opacity:.08}.fm.pressed::after{opacity:.12}
.fm.focused{outline:2px solid var(--e-filter-menu-chip-focus);outline-offset:2px}
.fm.dis{cursor:default;color:var(--e-filter-menu-chip-disabled);box-shadow:inset 0 0 0 1px var(--e-filter-menu-chip-disabled)}
.fm.dis .chev{color:var(--e-filter-menu-chip-disabled)}
/* iOS: a Menu whose label is a 32 pt capsule; the menu grows from the chip. */
.fm.p-apple{border-radius:999px;font-size:calc(var(--fs,17px)*.88);font-weight:400}
.fm.p-apple.pressed{transform:scale(.97)}.fm.p-apple.pressed::after{opacity:.06}
/* Material 3 FilterChip with a trailing drop-down arrow: 8 dp corners; selected shows the leading check. */
.fm.p-android{border-radius:8px;padding-inline:16px 8px}
.fm.p-android.set{padding-inline-start:8px}
.fm.p-android.set .ck{display:block}
/* HarmonyOS: capsule 32 vp with a menu bound to it (bindMenu). */
.fm.p-harmony{border-radius:999px}
"""

CHEV = '<svg class="chev" viewBox="0 0 24 24" aria-hidden="true"><path d="M7 10l5 5 5-5"/></svg>'
CHECK = '<svg class="ck" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
CLOSE = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 7l10 10M17 7L7 17"/></svg>'

VARIANT_STATES = [
    ("rest", "No value set"),
    ("set", "Value set, with clear"),
    ("v-row", "A row of filters with N of M"),
]


def chip(name: str, value: str, platform: str, rtl: bool, *, set_=False, dis=False, cls="", toggle=False) -> str:
    aria = f'role="button" aria-haspopup="menu" aria-label="{value if set_ else name}"'
    aria += ' aria-disabled="true"' if dis else ""
    data = ' data-toggle="set" data-press' if toggle else ""
    clear = f'<span class="x" role="button" aria-label="{tr("Clear filter", rtl)}">{CLOSE}</span>'
    return (f'<span class="{classes("fm", f"p-{platform}", set_ and "set", dis and "dis", cls)}" {aria}{data}>'
            f'{CHECK}<span class="name">{name}</span><span class="val">{value}</span>{CHEV}{clear}</span>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = platform
    if state == "v-row":
        return (f'<div class="fm-row">{chip(tr("Kind", rtl), tr("Kind: Ink", rtl), p, rtl)}'
                f'{chip(tr("Folder", rtl), tr("Folder: Biology", rtl), p, rtl)}'
                f'{chip(tr("Tag", rtl), tr("+chem", rtl), p, rtl, set_=True)}'
                f'<span class="cnt">{tr("2 of 11", rtl)}</span></div>')
    set_ = state in ("set", "set-pressed", "open")
    dis = state == "disabled"
    cls = classes(state == "hover" and "hover", state in ("pressed", "set-pressed") and "pressed",
                  state == "focused" and "focused", state == "open" and "open")
    first = chip(tr("Folder", rtl), tr("Folder: Biology", rtl), p, rtl, set_=set_, dis=dis, cls=cls, toggle=True)
    other = chip(tr("Date", rtl), tr("Date", rtl), p, rtl, dis=dis)
    return f'<div class="fm-row">{first}{other}</div>'
