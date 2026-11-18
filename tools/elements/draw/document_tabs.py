# SPDX-License-Identifier: GPL-3.0-or-later
"""Document tabs: the strip of open notes in the workspace, its tab menu, All tabs and the tabs pill."""

from ._common import classes, esc

AR = {
    "Physics lab": "مختبر الفيزياء",
    "Lecture 4.pdf": "المحاضرة ٤.pdf",
    "Summary.md": "ملخص.md",
    "Physics · page 3 of 48": "الفيزياء · صفحة ٣ من ٤٨",
    "Chapter 4 · page 12 of 62": "الفصل ٤ · صفحة ١٢ من ٦٢",
    "Inbox.md": "الوارد.md",
    "Locked notebook": "دفتر مقفل",
    "Open in new window": "فتح في نافذة جديدة",
    "Open beside": "فتح بجانبها",
    "Float": "تعويم",
    "Close tab": "إغلاق علامة التبويب",
    "Close other tabs": "إغلاق علامات التبويب الأخرى",
    "New tab": "علامة تبويب جديدة",
    "Library": "المكتبة",
    "Notes": "الملاحظات",
    "All tabs": "كل علامات التبويب",
    "Close all tabs": "إغلاق كل علامات التبويب",
    "3 tabs open": "٣ علامات تبويب مفتوحة",
    "Back to workspace": "العودة إلى مساحة العمل",
    "Close": "إغلاق",
    "Pinned": "مثبّتة",
    "Lab report draft": "مسودة تقرير المختبر",
    "Cell biology": "علم الخلية",
    "Exam plan.md": "خطة الامتحان.md",
    "Deleted": "محذوفة",
    "10": "١٠",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PATHS = {
    "notebook": "M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17 M12 8h3.5",
    "pdf": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 13h1.5a1.25 1.25 0 0 1 0 2.5H9V13v5",
    "note": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 12h6 M9 15h6 M9 18h3",
    "close": "M6 6l12 12 M18 6L6 18",
    "plus": "M12 5v14 M5 12h14",
    "lock": "M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5",
    "folder": "M3.5 6.5a1 1 0 0 1 1-1H9l2 2h8.5a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1z",
}


def ic(name: str) -> str:
    return f'<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.dtw{display:grid;gap:12px;width:100%;max-width:520px;font-size:var(--fs,15px);container-type:inline-size}
@container (max-width:300px){.dts .sb.lib{display:none}.dt{min-width:56px;padding-inline-start:8px}.dt.act{max-width:52%}}
.dtw svg.ic{width:calc(var(--fs,15px)*1.1);height:calc(var(--fs,15px)*1.1);flex:none;fill:none;stroke:currentColor;stroke-width:1.75;
stroke-linecap:round;stroke-linejoin:round}
.dts{display:flex;align-items:flex-end;gap:2px;padding:var(--sp);background:var(--e-document-tabs-strip);border-radius:var(--sr);min-width:0}
.dts .run{display:flex;align-items:flex-end;gap:2px;flex:1;min-width:0;overflow:hidden;padding:4px 4px 0;margin:-4px -4px 0}
.dts.many .run{-webkit-mask-image:linear-gradient(to right,#000 85%,transparent);mask-image:linear-gradient(to right,#000 85%,transparent)}
[dir=rtl] .dts.many .run{-webkit-mask-image:linear-gradient(to left,#000 85%,transparent);mask-image:linear-gradient(to left,#000 85%,transparent)}
.dt{position:relative;display:flex;align-items:center;gap:6px;flex:0 1 150px;min-width:72px;min-height:var(--th);padding:0 6px 0 10px;
border-radius:var(--tr);color:var(--e-document-tabs-label);cursor:pointer;transition:background .2s ease-out}
.dts.many .dt{flex:0 0 150px}
.dt em{flex:1;min-width:0;font-style:normal;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.dt .x{display:none;flex:none;width:28px;height:28px;place-items:center;border-radius:6px;color:var(--e-document-tabs-close)}
.dt .x svg.ic{width:14px;height:14px}
.dt.act{flex:0 0 auto;max-width:min(170px,62%);background:var(--e-document-tabs-open);color:var(--e-document-tabs-open-label);font-weight:600;
box-shadow:inset 0 0 0 1px var(--e-document-tabs-open-edge)}
.dt.act .x{display:grid}
.dt.lock em{font-style:italic}
.dt.gone em{text-decoration:line-through}
.dt.hover::before,.dt.pressed::before{content:"";position:absolute;inset:2px;border-radius:inherit;background:var(--e-document-tabs-label);opacity:.08}
.dt.pressed::before{opacity:.14}
.dt.focused{outline:2px solid var(--e-document-tabs-focus);outline-offset:2px;z-index:1}
.dts .sb{display:grid;place-items:center;flex:none;min-width:var(--th);min-height:var(--th);border-radius:8px;color:var(--e-document-tabs-button);
font-weight:600;font-variant-numeric:tabular-nums}
.dts .cnt span{min-width:24px;padding:1px 6px;border-radius:6px;box-shadow:inset 0 0 0 1.5px currentColor;font-size:.8em;text-align:center}
.dtbar{display:flex;align-items:center;gap:10px;padding:8px 14px;background:var(--e-document-tabs-open);margin-top:calc(-12px - 1px);
border-radius:0 0 12px 12px;box-shadow:inset 0 -1px 0 var(--e-document-tabs-menu-edge)}
.dtbar .tt{display:grid;min-width:0}
.dtbar small{font-size:.78em;color:var(--e-document-tabs-label)}
.dtbar b{color:var(--e-document-tabs-open-label);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.dtm{justify-self:start;display:grid;width:min(100%,250px);padding:4px;border-radius:14px;background:var(--e-document-tabs-menu);
box-shadow:inset 0 0 0 1px var(--e-document-tabs-menu-edge),0 10px 30px rgba(0,0,0,.18)}
.dtm .mi{display:flex;align-items:center;min-height:40px;padding:0 12px;border-radius:9px;color:var(--e-document-tabs-menu-item)}
.dtm .mi.off{color:var(--e-document-tabs-disabled)}
.dtm .sep{height:1px;margin:4px 12px;background:var(--e-document-tabs-menu-edge)}
.dtm .hd{display:flex;align-items:center;justify-content:space-between;padding:6px 12px;font-weight:600;color:var(--e-document-tabs-menu-item)}
.dtm .mi svg.ic{margin-inline-end:10px}
.dtm .mi small{margin-inline-start:auto;font-size:.8em;color:var(--e-document-tabs-label)}
.dtm .mi.gone span{text-decoration:line-through}
.dtm .mi.acc{color:var(--e-document-tabs-pill-action);font-weight:600}
.dtp{justify-self:center;display:flex;align-items:center;gap:10px;min-height:44px;padding:4px 6px 4px 16px;border-radius:999px;
background:var(--e-document-tabs-pill);box-shadow:inset 0 0 0 1px var(--e-document-tabs-pill-edge),0 6px 18px rgba(0,0,0,.14);
color:var(--e-document-tabs-pill-label)}
.dtp .go{display:inline-flex;align-items:center;min-height:36px;padding:0 12px;border-radius:999px;font-weight:600;color:var(--e-document-tabs-pill-action)}
/* iPad and iPhone: tabs with 10 pt top corners; the open tab is raised with an edge and joins the title bar below. */
.dtw.p-apple{--sp:4px 4px 0;--sr:12px 12px 0 0;--th:38px;--tr:10px 10px 0 0}
.dtw.p-apple .dt.act{clip-path:inset(-2px -2px 0 -2px)}
/* Android: a 48 dp strip; tabs with 12 dp top corners, label 14 sp medium. */
.dtw.p-android{--sp:4px 4px 0;--sr:16px 16px 0 0;--th:44px;--tr:12px 12px 0 0;font-size:calc(var(--fs,15px)*.93)}
.dtw.p-android .dt{font-weight:500}
.dtw.p-android .dt.act{clip-path:inset(-2px -2px 0 -2px)}
/* HarmonyOS: capsule tabs on a capsule strip (HDS capsule style); the open tab is a raised capsule with an edge. */
.dtw.p-harmony{--sp:4px;--sr:24px;--th:36px;--tr:999px}
.dtw.p-harmony .dtbar{margin-top:0;border-radius:12px}
.dtw.p-harmony .dt{padding-inline:12px 6px}
"""

TABS = [("notebook", "Physics lab"), ("pdf", "Lecture 4.pdf"), ("note", "Summary.md")]


def tab(icon, name, rtl, act=False, extra="", toggle=True, aria=""):
    cls = classes("dt", act and "act", extra)
    tg = ' data-toggle="act"' if toggle else ""
    close = f'<span class="x" role="button" aria-label="{ar("Close", rtl)} {ar(name, rtl)}">{ic("close")}</span>'
    return (f'<span class="{cls}" role="tab" aria-selected="{str(act).lower()}"{tg}{aria}>{ic(icon)}'
            f'<em>{ar(name, rtl)}</em>{close}</span>')


def strip(tabs_html, rtl, platform, many=False, phone=False):
    home = (f'<span class="sb" role="button" aria-label="{ar("Notes", rtl)}">{ic("folder")}</span>' if phone else "")
    cnt = (f'<span class="sb cnt" role="button" aria-label="{ar("All tabs", rtl)}"><span>{ar("10", rtl)}</span></span>'
           if many else "")
    lib = "" if phone else f'<span class="sb lib" role="button" aria-label="{ar("Library", rtl)}">{ic("folder")}</span>'
    return (f'<div class="{classes("dts", many and "many")}" role="tablist">{home}<div class="run">{tabs_html}</div>{cnt}'
            f'<span class="sb" role="button" aria-label="{ar("New tab", rtl)}">{ic("plus")}</span>{lib}</div>')


def bar(name, meta, rtl):
    return f'<div class="dtbar"><span class="tt"><small>{ar(meta, rtl)}</small><b>{ar(name, rtl)}</b></span></div>'


def menu(rtl, one=False):
    off = ' aria-disabled="true"' if one else ""
    return (f'<div class="dtm" role="menu"><span class="mi" role="menuitem">{ar("Open in new window", rtl)}</span>'
            f'<span class="mi" role="menuitem">{ar("Open beside", rtl)}</span><span class="mi" role="menuitem">{ar("Float", rtl)}</span>'
            f'<span class="sep"></span><span class="mi" role="menuitem">{ar("Close tab", rtl)}</span>'
            f'<span class="{classes("mi", one and "off")}" role="menuitem"{off}>{ar("Close other tabs", rtl)}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    wrap = f'<div class="{classes("dtw", f"p-{platform}")}">'
    if state == "disabled":
        one = tab("notebook", "Physics lab", rtl, act=True, toggle=False)
        return wrap + strip(one, rtl, platform) + menu(rtl, one=True) + "</div>"
    if state == "many":
        names = TABS + [("note", "Inbox.md"), ("notebook", "Lab report draft"), ("notebook", "Cell biology")]
        tabs = "".join(tab(i, n, rtl, act=(k == 0), toggle=False) for k, (i, n) in enumerate(names))
        return wrap + strip(tabs, rtl, platform, many=True) + "</div>"
    if state == "all":
        rows = (f'<span class="hd">{ar("All tabs", rtl)}<small></small></span>'
                f'<span class="mi" role="menuitem">{ic("notebook")}<span>{ar("Physics lab", rtl)}</span><small>{ar("Pinned", rtl)}</small></span>'
                f'<span class="mi" role="menuitem">{ic("pdf")}<span>{ar("Lecture 4.pdf", rtl)}</span></span>'
                f'<span class="mi gone" role="menuitem">{ic("note")}<span>{ar("Exam plan.md", rtl)}</span><small>{ar("Deleted", rtl)}</small></span>'
                f'<span class="sep"></span><span class="mi acc" role="menuitem">{ar("Close all tabs", rtl)}</span>')
        tabs = "".join(tab(i, n, rtl, act=(k == 0), toggle=False) for k, (i, n) in enumerate(TABS))
        return wrap + strip(tabs, rtl, platform, many=True) + f'<div class="dtm" role="menu">{rows}</div></div>'
    if state == "locked":
        tabs = (tab("notebook", "Physics lab", rtl, act=True, toggle=False)
                + tab("lock", "Locked notebook", rtl, extra="lock", toggle=False)
                + tab("note", "Summary.md", rtl, toggle=False))
        return wrap + strip(tabs, rtl, platform) + bar("Physics lab", "Physics · page 3 of 48", rtl) + "</div>"
    if state == "deleted":
        tabs = (tab("notebook", "Physics lab", rtl, toggle=False)
                + tab("note", "Exam plan.md", rtl, act=True, extra="gone", toggle=False)
                + tab("pdf", "Lecture 4.pdf", rtl, toggle=False))
        return wrap + strip(tabs, rtl, platform) + "</div>"
    if state == "menu":
        tabs = "".join(tab(i, n, rtl, act=(k == 0), toggle=False) for k, (i, n) in enumerate(TABS))
        return wrap + strip(tabs, rtl, platform) + menu(rtl) + "</div>"
    if state == "pill":
        return (wrap + f'<div class="dtp" role="button" data-press>{ar("3 tabs open", rtl)}'
                f'<span class="go">{ar("Back to workspace", rtl)}</span></div></div>')
    if state == "phone":
        tabs = "".join(tab(i, n, rtl, act=(k == 0), toggle=False) for k, (i, n) in enumerate(TABS[:2]))
        return wrap + strip(tabs, rtl, platform, phone=True) + bar("Physics lab", "Physics · page 3 of 48", rtl) + "</div>"
    chosen = 1 if state == "selected" else 0
    parts = []
    for k, (i, n) in enumerate(TABS):
        extra = classes(k == 1 and state == "hover" and "hover", k == 1 and state == "pressed" and "pressed",
                        k == 1 and state == "focused" and "focused")
        parts.append(tab(i, n, rtl, act=(k == chosen), extra=extra, toggle=(k < 2),
                         aria=(" data-press" if k == 1 else "")))
    name, meta = (TABS[chosen][1], "Chapter 4 · page 12 of 62" if chosen else "Physics · page 3 of 48")
    return wrap + strip("".join(parts), rtl, platform) + bar(name, meta, rtl) + "</div>"


VARIANT_STATES = [
    ("many", "Ten tabs: the strip scrolls"),
    ("all", "All tabs from the count"),
    ("locked", "Locked tab"),
    ("deleted", "Deleted note's tab"),
    ("menu", "Tab menu"),
    ("pill", "Tabs pill in the library"),
    ("phone", "Phone strip with Notes"),
]
