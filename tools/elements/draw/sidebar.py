# SPDX-License-Identifier: GPL-3.0-or-later
"""Sidebar: the library sidebar on tablets: library switcher, search, places, folders, shared libraries, sync card."""

from ._common import classes, esc

AR = {
    "Sidebar": "الشريط الجانبي",
    "My library": "مكتبتي",
    "On this iPad": "على هذا الآيباد",
    "On this tablet": "على هذا الجهاز اللوحي",
    "Search": "بحث",
    "also handwriting": "ويشمل خط اليد",
    "Recent": "الأخيرة",
    "Pinned": "المثبتة",
    "All notes": "كل الملاحظات",
    "Folders": "المجلدات",
    "Physics": "الفيزياء",
    "Biology": "الأحياء",
    "Shared": "المشتركة",
    "Lab group": "مجموعة المختبر",
    "Synced": "تمت المزامنة",
    "2 min ago": "قبل دقيقتين",
    "Settings": "الإعدادات",
    "Tags": "الوسوم",
    "Saved searches": "عمليات بحث محفوظة",
    "Exam questions": "أسئلة الامتحان",
    "Handwritten, this week": "بخط اليد، هذا الأسبوع",
    "Views": "العروض",
    "Reading list": "قائمة القراءة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(n: str, rtl: bool) -> str:
    """Counts in Arabic-Indic digits in Arabic."""
    return n.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else n


# From design/icons: search, folder, notebook, synced. Drawn here: clock, star, stack, tag, people, gear, chevron,
# funnel, table (24 by 24, stroke 1.75).
PATHS = {
    "library": "M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17 M12 8h3.5",
    "chev": "M6 9.5l6 6 6-6",
    "search": "M10.5 4.5a6 6 0 1 1 0 12 6 6 0 0 1 0-12z M15 15l5 5",
    "clock": "M12 3.5a8.5 8.5 0 1 0 0 17 8.5 8.5 0 0 0 0-17z M12 7.5V12l3 2",
    "star": "M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1 5.8L12 16.8l-5.2 2.8 1-5.8-4.3-4.1 5.9-.8z",
    "stack": "M12 3.5l8.5 4.5L12 12.5 3.5 8z M3.5 12l8.5 4.5 8.5-4.5 M3.5 16l8.5 4.5 8.5-4.5",
    "folder": "M3.5 6.5a1 1 0 0 1 1-1H9l2 2h8.5a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1z",
    "people": ("M9 11.5a3 3 0 1 0 0-6 3 3 0 0 0 0 6z M3.5 19.5a5.5 5.5 0 0 1 11 0 M16 11.5a2.5 2.5 0 1 0 0-5 M17.5 14.2"
               "a4.5 4.5 0 0 1 3 4.3"),
    "synced": "M7 18.5h10a4 4 0 0 0 .6-8 6 6 0 0 0-11.4 1.6A3.3 3.3 0 0 0 7 18.5z M9.5 14.2l2 2 3.5-3.5",
    "gear": ("M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z M12 3v2.5 M12 18.5V21 M3 12h2.5 M18.5 12H21 M5.6 5.6l1.8 1.8 M16.6 16.6"
             "l1.8 1.8 M5.6 18.4l1.8-1.8 M16.6 7.4l1.8-1.8"),
    "tag": "M3.5 12V4.5H11l9 9-7.5 7.5z M7.5 8h.01",
    "funnel": "M4 5h16l-6 7.5V19l-4 1.5v-8z",
    "table": "M4 5h16v14H4z M4 10h16 M10 10v9",
}


def icon(name: str, cls: str = "sbx-i") -> str:
    return f'<svg class="{cls}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.sbx{display:flex;flex-direction:column;gap:2px;width:100%;max-width:300px;padding:var(--pp);font-family:var(--ui);
background:var(--e-sidebar-pane);color:var(--e-sidebar-row)}
.sbx .sbx-i{width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.sbx .lib{display:flex;align-items:center;gap:10px;min-height:52px;padding:4px 8px;border-radius:var(--rr)}
.sbx .lib .mk{display:grid;place-items:center;width:32px;height:32px;border-radius:9px;background:var(--e-sidebar-search);
color:var(--e-sidebar-row-icon)}
.sbx .lib .ln{display:grid;flex:1;min-width:0;font:600 var(--fs,17px)/1.2 var(--ui);color:var(--e-sidebar-title)}
.sbx .lib small{font-weight:400;font-size:calc(var(--fs,17px)*.76);color:var(--e-sidebar-subtitle)}
.sbx .lib .chev{width:18px;height:18px;color:var(--e-sidebar-subtitle)}
.sbx .srch{display:flex;align-items:center;gap:8px;min-height:40px;margin:4px 0 8px;padding:0 10px;border-radius:var(--sr);
background:var(--e-sidebar-search);color:var(--e-sidebar-subtitle);font-size:calc(var(--fs,17px)*.94)}
.sbx .srch small{font-size:calc(var(--fs,17px)*.72)}
.sbx .srch .sbx-i{width:18px;height:18px}
.sbx .hd{padding:14px 10px 4px;font:600 calc(var(--fs,17px)*.72)/1.2 var(--ui);letter-spacing:.04em;text-transform:var(--hcase);
color:var(--e-sidebar-subtitle)}
.sbx .row{position:relative;display:flex;align-items:center;gap:12px;min-height:var(--rh);padding:4px 10px;border-radius:var(--rr);
font-size:var(--fs,17px);line-height:1.25;color:var(--e-sidebar-row);cursor:pointer;transition:background .2s ease-out,box-shadow .2s ease-out}
.sbx .row .sbx-i{color:var(--e-sidebar-row-icon)}
.sbx .row .nm{flex:1;min-width:0;overflow-wrap:anywhere}
.sbx .row em{font-style:normal;font-size:calc(var(--fs,17px)*.82);color:var(--e-sidebar-subtitle);font-variant-numeric:tabular-nums}
.sbx .row.hover,.sbx .row.pressed{background:var(--e-sidebar-highlight)}
.sbx .row.sel{background:var(--e-sidebar-selected);color:var(--e-sidebar-selected-label);
box-shadow:inset 0 0 0 1.5px var(--e-sidebar-selected-edge);font-weight:600}
.sbx .row.sel .sbx-i,.sbx .row.sel em{color:var(--e-sidebar-selected-label)}
.sbx .row.focused{outline:2px solid var(--e-sidebar-focus);outline-offset:2px}
.sbx .row.dis,.sbx .row.dis .sbx-i,.sbx .row.dis em{color:var(--e-sidebar-row-disabled);cursor:default}
.sbx .foot{display:flex;align-items:center;gap:10px;margin-top:12px;padding:10px 6px 10px 12px;border-radius:var(--cr);
background:var(--e-sidebar-card)}
.sbx .foot .ok{color:var(--e-sidebar-sync)}
.sbx .foot .ft{display:grid;flex:1;min-width:0;font:500 calc(var(--fs,17px)*.88)/1.25 var(--ui);color:var(--e-sidebar-row)}
.sbx .foot small{font-weight:400;font-size:calc(var(--fs,17px)*.72);color:var(--e-sidebar-subtitle)}
.sbx .foot .gb{display:grid;place-items:center;width:40px;height:40px;border-radius:999px;color:var(--e-sidebar-row)}
/* iPad (iPadOS 26): the sidebar floats as a Liquid Glass pane inset from the screen's edges (P4 clear glass), drawn
   as its solid fallback with the 1 pt edge. Rows 44 pt, 10 pt corners. */
.sbx.p-apple{--pp:10px;--rr:10px;--sr:10px;--cr:14px;--rh:44px;--hcase:uppercase;border-radius:22px;
box-shadow:inset 0 0 0 1px var(--e-sidebar-edge),0 10px 30px rgba(0,0,0,.10)}
/* Android tablets: the list pane beside the navigation rail, flush with the screen, a 1 dp edge at its trailing side;
   rows are 56 dp pills as in Material's navigation items; headers in sentence case. */
.sbx.p-android{--pp:12px;--rr:999px;--sr:999px;--cr:16px;--rh:56px;--hcase:none;border-radius:12px 0 0 12px;
box-shadow:inset -1px 0 0 var(--e-sidebar-edge)}
[dir=rtl] .sbx.p-android{border-radius:0 12px 12px 0;box-shadow:inset 1px 0 0 var(--e-sidebar-edge)}
.sbx.p-android .row{padding:4px 16px}
/* HarmonyOS: SideBarContainer's side bar, 48 vp rows with 12 vp corners, a hairline at its trailing side. */
.sbx.p-harmony{--pp:12px 8px;--rr:12px;--sr:20px;--cr:16px;--rh:48px;--hcase:none;border-radius:16px 0 0 16px;
box-shadow:inset -1px 0 0 var(--e-sidebar-edge)}
[dir=rtl] .sbx.p-harmony{border-radius:0 16px 16px 0;box-shadow:inset 1px 0 0 var(--e-sidebar-edge)}
"""

VARIANT_STATES = [("v-sections", "Tags, saved searches and views")]


def row(ico: str, name: str, rtl: bool, count: str = "", *mods: str, toggle: bool = False, press: bool = False) -> str:
    cls = classes("row", *mods)
    attrs = 'role="link"'
    if "sel" in mods:
        attrs += ' aria-current="page"'
    if "dis" in mods:
        attrs += ' aria-disabled="true"'
    if toggle:
        attrs += ' data-toggle="sel"'
    if press:
        attrs += " data-press"
    em = f"<em>{num(count, rtl)}</em>" if count else ""
    return f'<span class="{cls}" {attrs}>{icon(ico)}<span class="nm">{ar(name, rtl)}</span>{em}</span>'


def head(rtl: bool, platform: str) -> str:
    where = "On this iPad" if platform == "apple" else "On this tablet"
    return (f'<span class="lib" role="button"><span class="mk">{icon("library")}</span><span class="ln">{ar("My library", rtl)}'
            f'<small>{ar(where, rtl)}</small></span>{icon("chev", "sbx-i chev")}</span>'
            f'<span class="srch" role="search">{icon("search")}<span>{ar("Search", rtl)} '
            f'<small>{ar("also handwriting", rtl)}</small></span></span>')


def foot(rtl: bool) -> str:
    return (f'<span class="foot">{icon("synced", "sbx-i ok")}<span class="ft">{ar("Synced", rtl)}<small>{ar("2 min ago", rtl)}</small>'
            f'</span><span class="gb" role="button" aria-label="{ar("Settings", rtl)}">{icon("gear")}</span></span>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    cls = classes("sbx", f"p-{platform}")
    nav = f'<nav class="{cls}" aria-label="{ar("Sidebar", rtl)}">'
    if state == "v-sections":
        return (nav + f'<span class="hd">{ar("Tags", rtl)}</span>' + row("tag", "#physics", rtl, "18") + row("tag", "#exam", rtl, "6") +
                f'<span class="hd">{ar("Saved searches", rtl)}</span>' + row("funnel", "Handwritten, this week", rtl, "9") +
                f'<span class="hd">{ar("Views", rtl)}</span>' + row("table", "Reading list", rtl, "", "sel") + "</nav>")
    phys = state == "selected"
    mods = [phys and "sel", state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused"]
    rows = (row("clock", "Recent", rtl) + row("star", "Pinned", rtl, "4") +
            row("stack", "All notes", rtl, "128", not phys and "sel", toggle=True) +
            f'<span class="hd">{ar("Folders", rtl)}</span>' +
            row("folder", "Physics", rtl, "24", *mods, toggle=True, press=True) + row("folder", "Biology", rtl, "17") +
            f'<span class="hd">{ar("Shared", rtl)}</span>' +
            row("people", "Lab group", rtl, "", state == "disabled" and "dis"))
    return nav + head(rtl, platform) + rows + foot(rtl) + "</nav>"
