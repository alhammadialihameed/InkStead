# SPDX-License-Identifier: GPL-3.0-or-later
"""Layers panel: the notebook's layers, top first, in the Pages panel; the layer menu and Deleted layers."""

from ._common import classes, esc

AR = {
    "Layers": "الطبقات",
    "Add layer": "إضافة طبقة",
    "Comments": "التعليقات",
    "Ink": "الحبر",
    "Photo": "الصورة",
    "Template": "القالب",
    "Show": "إظهار",
    "Hidden on this page": "مخفية في هذه الصفحة",
    "Locked": "مقفلة",
    "Layer menu": "قائمة الطبقة",
    "Rename": "إعادة التسمية",
    "Hide on this page": "إخفاء في هذه الصفحة",
    "Duplicate": "تكرار",
    "Merge down": "دمج مع التي تحتها",
    "Delete layer": "حذف الطبقة",
    "Deleted layers": "الطبقات المحذوفة",
    "Sketch": "رسم أولي",
    "27 days left": "بقي ٢٧ يومًا",
    "Restore": "استعادة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons: plus, more, lock, pen (Rename). Drawn here (missing from design/icons), 24 by 24, stroke 1.75:
# eye, eye-off, unlock, grip, duplicate, merge-down, trash.
PATHS = {
    "plus": "M12 5v14 M5 12h14",
    "more": "M6 12h.01 M12 12h.01 M18 12h.01",
    "lock": "M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5",
    "unlock": "M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 6.8-1.2",
    "eye": "M2.5 12s3.5-6.5 9.5-6.5 9.5 6.5 9.5 6.5-3.5 6.5-9.5 6.5S2.5 12 2.5 12z M12 9.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5z",
    "eye-off": ("M4 4l16 16 M9.9 5.8A9.6 9.6 0 0 1 12 5.5c6 0 9.5 6.5 9.5 6.5a16 16 0 0 1-2.7 3.4 M6.4 7.6C3.9 9.3 2.5 12 2.5 12"
                "s3.5 6.5 9.5 6.5c1.6 0 3-.4 4.2-1"),
    "grip": "M9 6h.01 M15 6h.01 M9 12h.01 M15 12h.01 M9 18h.01 M15 18h.01",
    "pen": "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3",
    "duplicate": "M8.5 8.5h11v11h-11z M15.5 8.5V4.5h-11v11h4",
    "merge": "M12 4v10 M8 10l4 4 4-4 M5 19h14",
    "trash": "M4.5 6.5h15 M9.5 6.5V4.5h5v2 M6.5 6.5l1 13h9l1-13",
}


def icon(name: str) -> str:
    sw = ' stroke-width="2.5"' if name in ("more", "grip") else ""
    return f'<svg class="lyi" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"{sw}/></svg>'


CSS = """
.lyp{display:grid;gap:2px;width:100%;max-width:360px;font-size:var(--fs,15px);color:var(--e-layers-panel-text)}
.lyi{width:20px;height:20px;flex:none;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.lyp .hd{display:flex;align-items:center;gap:8px;min-height:44px;padding:0 4px 0 10px;font:600 calc(var(--fs,15px)*1.07)/1.25 var(--ui);
color:var(--e-layers-panel-title)}
.lyp .hd span{flex:1}
.lyp .add{display:inline-grid;place-items:center;width:var(--tg);height:var(--tg);border-radius:999px;color:var(--e-layers-panel-action)}
.lyr{position:relative;display:flex;align-items:center;gap:10px;min-height:var(--rh);padding:0 6px 0 8px;border-radius:var(--rr);
color:var(--e-layers-panel-text);transition:transform .3s var(--spring),box-shadow .2s}
.lyr + .lyr::before{content:"";position:absolute;top:-1px;inset-inline:38px 8px;height:1px;background:var(--e-layers-panel-divider)}
.lyr .nm{flex:1;min-width:0;line-height:1.3;overflow-wrap:anywhere}
.lyr .ic{color:var(--e-layers-panel-icon);display:inline-grid;place-items:center;width:32px;height:32px}
.lyr .grip{color:var(--e-layers-panel-icon)}
.lyr.off .nm{color:var(--e-layers-panel-muted)}
.lyr .eye .lyi.o{display:none}.lyr.off .eye .lyi.v{display:none}.lyr.off .eye .lyi.o{display:block}
.lyr.hover{background:var(--e-layers-panel-hover)}
.lyr.sel{background:var(--e-layers-panel-selected);color:var(--e-layers-panel-selected-text);
box-shadow:inset 0 0 0 1.5px var(--e-layers-panel-selected-edge);font-weight:600}
.lyr.sel .ic,.lyr.sel .grip{color:var(--e-layers-panel-selected-text)}
.lyr.sel::before,.lyr.sel + .lyr::before,.lyr.hover::before,.lyr.hover + .lyr::before,.lyr.lift::before,.lyr.lift + .lyr::before{display:none}
.lyr.lift{background:var(--e-layers-panel-lift);box-shadow:inset 0 0 0 1px var(--e-layers-panel-lift-edge),0 8px 22px rgba(0,0,0,.2);
transform:translateY(-3px) scale(1.02);z-index:1}
.lyr .ic.focused{outline:2px solid var(--e-layers-panel-focus);outline-offset:2px;border-radius:8px}
.lyp .sec{padding:12px 10px 4px;font:600 calc(var(--fs,15px)*.8)/1.3 var(--ui);color:var(--e-layers-panel-muted)}
.lyr .days{font-size:calc(var(--fs,15px)*.87);color:var(--e-layers-panel-muted);white-space:nowrap}
.lyr .rs{display:inline-flex;align-items:center;min-height:36px;padding:0 8px;font-weight:600;color:var(--e-layers-panel-action)}
.lym{display:grid;width:min(100%,260px);padding:4px;margin-inline-start:auto;margin-top:-6px;border-radius:var(--mr);
background:var(--e-layers-panel-menu);box-shadow:inset 0 0 0 1px var(--e-layers-panel-menu-edge),0 10px 30px rgba(0,0,0,.2);z-index:2}
.lym .mi{display:flex;align-items:center;gap:12px;min-height:44px;padding:0 12px;border-radius:calc(var(--mr) - 4px);color:var(--e-layers-panel-text)}
.lym .mi .lyi{color:var(--e-layers-panel-icon)}
.lym .mi.off,.lym .mi.off .lyi{color:var(--e-layers-panel-disabled)}
.lym .mi.dg,.lym .mi.dg .lyi{color:var(--e-layers-panel-danger)}
.lym .sp{height:1px;margin:4px 12px;background:var(--e-layers-panel-menu-edge)}
/* iPad and iPhone: rows 44 pt in the Pages panel (an inset grouped list), 10 pt row corners; menu 13 pt corners. */
.lyp.p-apple{--rh:44px;--rr:10px;--tg:44px;--mr:14px}
/* Android: Material 3 list items 56 dp, 16 dp corners on the chosen row; menu 4 dp as Material 3 menus. */
.lyp.p-android{--rh:56px;--rr:16px;--tg:48px;--mr:8px}
/* HarmonyOS: HDS list items 48 vp, 12 vp corners; menu 16 vp. */
.lyp.p-harmony{--rh:48px;--rr:12px;--tg:48px;--mr:16px}
"""

LAYERS = [("Comments", True, False), ("Ink", True, False), ("Photo", False, False), ("Template", True, True)]


def row(name: str, visible: bool, locked: bool, rtl: bool, *mods: str, focus_eye: bool = False, toggle: bool = False) -> str:
    eye_cls = classes("ic", "eye", focus_eye and "focused")
    eye_label = ar("Show", rtl)
    tog = ' data-toggle="off"' if toggle else ""
    lock = ('<span class="ic" role="switch" aria-checked="true" aria-label="' + ar("Locked", rtl) + '">' + icon("lock") + "</span>"
            if locked else '<span class="ic" role="switch" aria-checked="false" aria-label="' + ar("Locked", rtl) + '">'
            + icon("unlock") + "</span>")
    return (f'<div class="{classes("lyr", not visible and "off", *mods)}" role="listitem"{tog}>'
            f'<span class="grip">{icon("grip")}</span><span class="nm">{ar(name, rtl)}</span>'
            f'<span class="{eye_cls}" role="switch" aria-checked="{str(visible).lower()}" aria-label="{eye_label}">'
            f'<svg class="lyi v" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS["eye"]}"/></svg>'
            f'<svg class="lyi o" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS["eye-off"]}"/></svg></span>'
            f'{lock}<span class="ic" role="button" aria-label="{ar("Layer menu", rtl)}">{icon("more")}</span></div>')


def menu(rtl: bool, bottom: bool) -> str:
    def mi(ic: str, label: str, *mods: str) -> str:
        dis = ' aria-disabled="true"' if "off" in mods else ""
        return f'<div class="{classes("mi", *mods)}" role="menuitem"{dis}>{icon(ic)}<span>{ar(label, rtl)}</span></div>'
    return (f'<div class="lym" role="menu" aria-label="{ar("Layer menu", rtl)}">{mi("pen", "Rename")}'
            f'{mi("eye-off", "Hide on this page")}{mi("duplicate", "Duplicate")}{mi("merge", "Merge down", bottom and "off")}'
            f'<div class="sp"></div>{mi("trash", "Delete layer", "dg")}</div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    head = (f'<div class="hd"><span>{ar("Layers", rtl)}</span><span class="add" role="button" '
            f'aria-label="{ar("Add layer", rtl)}">{icon("plus")}</span></div>')
    current = "Comments" if state == "selected" else "Ink"
    rows = []
    order = LAYERS
    if state == "pressed":
        order = [LAYERS[0], LAYERS[2], LAYERS[1], LAYERS[3]]
    for name, visible, locked in order:
        mods = [name == current and "sel", state == "hover" and name == "Photo" and "hover",
                state == "pressed" and name == "Photo" and "lift"]
        rows.append(row(name, visible, locked, rtl, *mods, focus_eye=state == "focused" and name == "Photo",
                        toggle=state == "rest" and name == "Photo"))
        if state in ("v-menu", "disabled") and name == ("Template" if state == "disabled" else "Photo"):
            rows.append(menu(rtl, bottom=state == "disabled"))
    extra = ""
    if state == "v-deleted":
        extra = (f'<div class="sec">{ar("Deleted layers", rtl)}</div><div class="lyr off" role="listitem">'
                 f'<span class="grip">{icon("trash")}</span><span class="nm">{ar("Sketch", rtl)}</span>'
                 f'<span class="days">{ar("27 days left", rtl)}</span><span class="rs" role="button">{ar("Restore", rtl)}</span></div>')
    return (f'<div class="{classes("lyp", f"p-{platform}")}" role="list" aria-label="{ar("Layers", rtl)}">{head}'
            f'{"".join(rows)}{extra}</div>')


VARIANT_STATES = [
    ("rest", "Layer rows: Photo hidden, Template locked"),
    ("v-menu", "Layer menu"),
    ("v-deleted", "Deleted layers"),
]
