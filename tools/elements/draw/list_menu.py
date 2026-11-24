# SPDX-License-Identifier: GPL-3.0-or-later
"""List menu: a list of actions or choices from a button or a long press: overflow, item menu, sort, filters."""

from ._common import classes, esc

AR = {
    "Sort by": "الترتيب حسب",
    "Name": "الاسم",
    "Date edited": "تاريخ التعديل",
    "Date created": "تاريخ الإنشاء",
    "Folders first": "المجلدات أولًا",
    "Paste": "لصق",
    "Add text box": "إضافة مربع نص",
    "Insert image": "إدراج صورة",
    "Open in new window": "فتح في نافذة جديدة",
    "Rename": "إعادة التسمية",
    "Move to…": "نقل إلى…",
    "Share": "مشاركة",
    "Pin": "تثبيت",
    "Move to trash": "نقل إلى سلة المهملات",
    "Show": "إظهار",
    "Notebooks": "الدفاتر",
    "PDFs": "ملفات PDF",
    "Markdown notes": "ملاحظات ماركداون",
    "Menu": "قائمة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(n: str, rtl: bool) -> str:
    return n.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else n


# From design/icons: pencil, folder, text, image, check. Drawn here: clipboard, window, share, star, trash, chevron.
PATHS = {
    "check": "M5 12.5l4.5 4.5L19 7.5",
    "paste": "M9 4.5h6v3H9z M9 6H6.5v14.5h11V6H15",
    "text": "M5 6.5v-2h14v2 M12 4.5v15 M9 19.5h6",
    "image": "M4 5h16v14H4z M4 16l5-5 4 4 2-2 5 5 M15.5 8.5a1.3 1.3 0 1 0 0 .01",
    "window": "M4 5h16v14H4z M4 9h16 M13 13h4v3",
    "pencil": ("M4.5 19.5l1.1-4.6L15.6 4.9a2 2 0 0 1 2.8 0l.7.7a2 2 0 0 1 0 2.8L9.1 18.4z M14.2 6.3l3.5 3.5 "
               "M5.6 14.9l3.5 3.5"),
    "folder": "M3.5 6.5a1 1 0 0 1 1-1H9l2 2h8.5a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1z",
    "share": "M12 3.5v11 M8 7.5l4-4 4 4 M6.5 11H5.5v9h13v-9h-1",
    "star": "M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1 5.8L12 16.8l-5.2 2.8 1-5.8-4.3-4.1 5.9-.8z",
    "trash": "M4.5 7h15 M10 11v6 M14 11v6 M6.5 7l1 13h9l1-13 M9.5 7V4h5v3",
    "next": "M9.5 5.5L16 12l-6.5 6.5",
}


def icon(name: str, cls: str = "lmn-i") -> str:
    flip = " flip" if name == "next" else ""
    return f'<svg class="{cls}{flip}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.lmn-wrap{display:grid;justify-items:center;width:100%;padding:6px 0}
.lmn{display:grid;width:100%;max-width:280px;padding:var(--pad);border-radius:var(--r);font-family:var(--ui);
background:var(--e-list-menu-container);box-shadow:inset 0 0 0 1px var(--e-list-menu-edge),0 10px 30px rgba(0,0,0,.18);
color:var(--e-list-menu-label);transform-origin:50% 0;transition:transform .2s ease-out,opacity .2s ease-out}
.lmn.out{transform:scale(.94);opacity:0}
.lmn .lmn-i{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
[dir=rtl] .lmn .lmn-i.flip{transform:scaleX(-1)}
.lmn .ttl{padding:8px 12px 4px;font:500 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-list-menu-title)}
.lmn .it{position:relative;display:flex;align-items:center;gap:10px;min-height:var(--ih);padding:0 12px;border-radius:var(--ir);
font-size:var(--ifs);line-height:1.25;cursor:pointer}
.lmn .it .lb{flex:1;min-width:0;overflow-wrap:anywhere}
.lmn .it .ic{color:var(--e-list-menu-icon);display:inline-flex}
.lmn .it .tk{display:inline-flex;width:20px;color:var(--e-list-menu-tick)}
.lmn .it .tk svg{stroke-width:2.2;visibility:hidden}
.lmn .it.on .tk svg{visibility:visible}
.lmn .it.on .lb{font-weight:600}
.lmn .it em{font-style:normal;font-size:calc(var(--ifs)*.82);color:var(--e-list-menu-count);font-variant-numeric:tabular-nums}
.lmn .it .sub{color:var(--e-list-menu-icon)}
.lmn .it.hl{background:var(--e-list-menu-highlight)}
.lmn .it.focused{outline:2px solid var(--e-list-menu-focus);outline-offset:-2px}
.lmn .it.dis,.lmn .it.dis .ic{color:var(--e-list-menu-disabled);cursor:default}
.lmn .it.danger,.lmn .it.danger .ic{color:var(--e-list-menu-danger)}
.lmn .sep{height:1px;margin:4px 12px;background:var(--e-list-menu-separator)}
.lmn .box{display:grid;place-items:center;width:20px;height:20px;border-radius:5px;flex:none;box-shadow:inset 0 0 0 1.5px var(--e-list-menu-box)}
.lmn .box svg{width:15px;height:15px;stroke-width:2.6;visibility:hidden;color:var(--e-list-menu-box-check)}
.lmn .it.on .box{background:var(--e-list-menu-box-on);box-shadow:none}
.lmn .it.on .box svg{visibility:visible}
/* iPad and iPhone (iOS 26): the menu's shape: 22 pt corners, 44 pt rows, the tick before the label, the icon at the
   end; groups split by a hairline. Liquid Glass (P4 clear), drawn as the solid fallback. */
.lmn.p-apple{--pad:6px;--r:22px;--ih:44px;--ir:12px;--ifs:var(--fs,17px)}
.lmn.p-apple .it .ic{order:3}
.lmn.p-apple .it .sub{order:4}
/* Material 3 Expressive: menu with 16 dp corners, 48 dp items, the icon before the label; a chosen item shows a tick
   as its leading icon. */
.lmn.p-android{--pad:4px;--r:16px;--ih:48px;--ir:10px;--ifs:calc(var(--fs,17px)*.88)}
/* HarmonyOS: Menu with 20 vp corners, 48 vp items, icon before the label, the tick at the end. */
.lmn.p-harmony{--pad:4px;--r:20px;--ih:48px;--ir:14px;--ifs:calc(var(--fs,17px)*.94)}
.lmn.p-harmony .it .tk{order:3}
"""

VARIANT_STATES = [("v-item", "Item menu with a submenu (note menu, #174)"), ("v-filter", "Filters with tick boxes and counts")]


def item(label: str, rtl: bool, *mods: str, ic: str = "", count: str = "", sub: bool = False, tick: bool = True,
         box: bool = False, toggle: bool = False, press: bool = False) -> str:
    attrs = 'role="menuitem"'
    if tick or box:
        attrs = f'role="menuitemcheckbox" aria-checked="{str("on" in mods).lower()}"'
    if "dis" in mods:
        attrs += ' aria-disabled="true"'
    if toggle:
        attrs += ' data-toggle="on"'
    if press:
        attrs += " data-press"
    if sub:
        attrs += ' aria-haspopup="menu"'
    lead = f'<span class="tk">{icon("check")}</span>' if tick else ""
    if box:
        lead = f'<span class="box">{icon("check")}</span>'
    icn = f'<span class="ic">{icon(ic)}</span>' if ic else ""
    em = f"<em>{num(count, rtl)}</em>" if count else ""
    chev = f'<span class="sub">{icon("next")}</span>' if sub else ""
    return f'<div class="{classes("it", *mods)}" {attrs}>{lead}<span class="lb">{ar(label, rtl)}</span>{em}{icn}{chev}</div>'


def menu(platform: str, inner: str, rtl: bool, toggle: bool = False) -> str:
    tog = ' data-toggle="out"' if toggle else ""
    return (f'<div class="lmn-wrap"><div class="{classes("lmn", f"p-{platform}")}" role="menu" aria-label="{ar("Menu", rtl)}"{tog}>'
            f'{inner}</div></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-item":
        inner = (item("Open in new window", rtl, ic="window", tick=False) + item("Rename", rtl, ic="pencil", tick=False) +
                 item("Move to…", rtl, ic="folder", sub=True, tick=False) + item("Share", rtl, ic="share", sub=True, tick=False) +
                 item("Pin", rtl, ic="star", tick=False) + '<div class="sep" role="separator"></div>' +
                 item("Move to trash", rtl, "danger", ic="trash", tick=False))
        return menu(platform, inner, rtl)
    if state == "v-filter":
        inner = (f'<div class="ttl">{ar("Show", rtl)}</div>' + item("Notebooks", rtl, "on", count="42", tick=False, box=True) +
                 item("PDFs", rtl, count="18", tick=False, box=True) + item("Markdown notes", rtl, "on", count="9", tick=False, box=True))
        return menu(platform, inner, rtl)
    if state == "disabled":
        inner = (item("Paste", rtl, "dis", ic="paste", tick=False) + item("Add text box", rtl, ic="text", tick=False) +
                 item("Insert image", rtl, ic="image", tick=False))
        return menu(platform, inner, rtl)
    name_on = state == "selected"
    hl = state in ("hover", "pressed")
    inner = (f'<div class="ttl">{ar("Sort by", rtl)}</div>' +
             item("Name", rtl, name_on and "on", hl and "hl", state == "focused" and "focused", toggle=True, press=True) +
             item("Date edited", rtl, not name_on and "on", toggle=True) + item("Date created", rtl) +
             '<div class="sep" role="separator"></div>' + item("Folders first", rtl, "on"))
    return menu(platform, inner, rtl, toggle=False)
