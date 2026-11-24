# SPDX-License-Identifier: GPL-3.0-or-later
"""Quick switcher: go to any note by name; > commands, # tags, @ headings; no match."""

from ._common import classes, esc

AR = {
    "Go to a note, or > for commands": "انتقل إلى ملاحظة، أو > للأوامر",
    "Physics lab": "مختبر الفيزياء",
    "Lecture 4.pdf": "المحاضرة ٤.pdf",
    "Summary.md": "ملخص.md",
    "Physics summary.md": "ملخص الفيزياء.md",
    "Physics": "الفيزياء",
    "Physics · Lectures": "الفيزياء · المحاضرات",
    "Semester 2": "الفصل الثاني",
    "phy": "phy",
    "phyx": "phyx",
    "New note “phy”": "ملاحظة جديدة «phy»",
    "New note “phyx”": "ملاحظة جديدة «phyx»",
    "Search everywhere for “phy”": "البحث في كل مكان عن «phy»",
    "Search everywhere for “phyx”": "البحث في كل مكان عن «phyx»",
    "Nothing is named “phyx”.": "لا يوجد شيء باسم «phyx».",
    "Commands": "الأوامر",
    "Tags": "الوسوم",
    "Headings": "العناوين",
    "Export as PDF…": "تصدير بصيغة PDF…",
    "Open a note first": "افتح ملاحظة أولًا",
    "Export library…": "تصدير المكتبة…",
    "Excerpt collection": "مجموعة المقتطفات",
    "24 items": "٢٤ عنصرًا",
    "6 items": "٦ عناصر",
    "3 items": "٣ عناصر",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PATHS = {
    "search": "M10.5 4.5a6 6 0 1 1 0 12 6 6 0 0 1 0-12z M15 15l5 5",
    "notebook": "M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17 M12 8h3.5",
    "note": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 12h6 M9 15h6 M9 18h3",
    "pdf": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 13h1.5a1.25 1.25 0 0 1 0 2.5H9V13v5",
    "folder": "M3.5 6.5a1 1 0 0 1 1-1H9l2 2h8.5a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1z",
    "plus": "M12 5v14 M5 12h14",
}


def ic(name: str) -> str:
    if name in ("#", ">"):
        return f'<span class="gl" aria-hidden="true">{name}</span>'
    return f'<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.qsw{display:grid;place-items:start center;width:100%;min-height:300px;padding:18px 12px;border-radius:10px;background:var(--c-scrim)}
.qs{display:grid;width:100%;max-width:420px;padding:8px;gap:4px;border-radius:var(--r);background:var(--e-quick-switcher-panel);
box-shadow:inset 0 0 0 1px var(--e-quick-switcher-edge),0 16px 44px rgba(0,0,0,.26);font-size:var(--fs,17px);transition:transform .2s ease-out,opacity .2s}
.qs svg.ic{flex:none;width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.qs .gl{flex:none;width:20px;text-align:center;font-weight:700}
.qs .fd{display:flex;align-items:center;gap:8px;min-height:44px;padding:0 12px;margin-bottom:4px;border-radius:var(--fr);
background:var(--e-quick-switcher-field);color:var(--e-quick-switcher-icon)}
.qs .fd .v{color:var(--e-quick-switcher-query)}.qs .fd .ph{color:var(--e-quick-switcher-placeholder)}
.qs .fd .v::after{content:"";display:inline-block;width:2px;height:1.1em;margin-inline-start:1px;vertical-align:-.2em;background:var(--e-quick-switcher-query)}
.qs .r{position:relative;display:flex;align-items:center;gap:12px;min-height:44px;padding:4px 12px;border-radius:var(--rr);color:var(--e-quick-switcher-icon)}
.qs .r .t{flex:1;min-width:0;display:grid}
.qs .r .n{color:var(--e-quick-switcher-name);overflow-wrap:anywhere;line-height:1.25}
.qs .r small{font-size:.76em;color:var(--e-quick-switcher-place)}
.qs .r kbd{flex:none;font:500 .72em/1 var(--ui);color:var(--e-quick-switcher-shortcut)}
.qs .r.top{background:var(--e-quick-switcher-top);box-shadow:inset 0 0 0 1.5px var(--e-quick-switcher-top-edge);color:var(--e-quick-switcher-top-text)}
.qs .r.top .n,.qs .r.top small,.qs .r.top kbd{color:var(--e-quick-switcher-top-text)}
.qs .r.hover::before,.qs .r.pressed::before{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-quick-switcher-name);opacity:.06}
.qs .r.pressed::before{opacity:.12}
.qs .r.off,.qs .r.off .n,.qs .r.off kbd{color:var(--e-quick-switcher-disabled)}
.qs .r.act .n{color:var(--e-quick-switcher-action);font-weight:600}.qs .r.act{color:var(--e-quick-switcher-action)}
.qs .r.act.top .n{color:var(--e-quick-switcher-top-text)}
.qs .r.focused{outline:2px solid var(--e-quick-switcher-focus);outline-offset:-2px}
.qs .msg{padding:10px 12px 4px;color:var(--e-quick-switcher-place);font-size:.88em}
.qs .ft{display:flex;flex-wrap:wrap;gap:4px 16px;padding:8px 12px 4px;margin-top:4px;border-top:1px solid var(--e-quick-switcher-divider);
font-size:.76em;color:var(--e-quick-switcher-prefix)}
.qs .ft b{font-weight:700;margin-inline-end:4px}
/* iPad: 16 pt corners, a capsule field, rows with 10 pt corners. */
.qsw.p-apple .qs{--r:18px;--fr:999px;--rr:10px}
/* Android: a 28 dp dialog, a full-round field, rows as list items. */
.qsw.p-android .qs{--r:28px;--fr:28px;--rr:12px;padding:12px}
.qsw.p-android .qs .r{min-height:48px}
/* HarmonyOS: 24 vp panel, capsule field. */
.qsw.p-harmony .qs{--r:24px;--fr:999px;--rr:12px}
"""


def row(icon, name, place, rtl, key="", cls="", toggle=False):
    tg = ' data-toggle="top"' if toggle else ""
    sel = "top" in cls.split()
    kb = f"<kbd dir=\"ltr\">{esc(key)}</kbd>" if key else ""
    pl = f"<small>{ar(place, rtl)}</small>" if place else ""
    dis = ' aria-disabled="true"' if "off" in cls.split() else ""
    return (f'<span class="{classes("r", cls)}" role="option" aria-selected="{str(sel).lower()}"{dis}{tg}>{ic(icon)}'
            f'<span class="t"><span class="n">{ar(name, rtl)}</span>{pl}</span>{kb}</span>')


def foot(rtl):
    return (f'<div class="ft"><span><b>&gt;</b>{ar("Commands", rtl)}</span><span><b>#</b>{ar("Tags", rtl)}</span>'
            f'<span><b>@</b>{ar("Headings", rtl)}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    q = {"rest": "", "disabled": "> ex", "tags": "#phys", "none": "phyx"}.get(state, "phy")
    field = (f'<span class="v" dir="ltr">{esc(q)}</span>' if q
             else f'<span class="ph">{ar("Go to a note, or > for commands", rtl)}</span>')
    rows = []
    if state == "rest":
        rows = [row("notebook", "Physics lab", "Physics", rtl, "⌘1"), row("pdf", "Lecture 4.pdf", "Physics · Lectures", rtl, "⌘2"),
                row("note", "Summary.md", "Semester 2", rtl, "⌘3")]
    elif state == "disabled":
        rows = [row(">", "Export as PDF…", "Open a note first", rtl, "⇧⌘E", "off"),
                row(">", "Export library…", "", rtl), row(">", "Excerpt collection", "", rtl)]
    elif state == "tags":
        rows = [row("#", "physics", "24 items", rtl, "", "top"), row("#", "physics/lab", "6 items", rtl),
                row("#", "physics/exam", "3 items", rtl)]
    elif state == "none":
        rows = [f'<div class="msg">{ar("Nothing is named “phyx”.", rtl)}</div>',
                row("plus", "New note “phyx”", "", rtl, "↩", "act top"),
                row("search", "Search everywhere for “phyx”", "", rtl, "", "act")]
    else:
        rows = [row("notebook", "Physics lab", "Physics", rtl, "↩", "top", toggle=True),
                row("note", "Physics summary.md", "Physics", rtl, "⌘2",
                    classes(state == "hover" and "hover", state == "pressed" and "pressed"), toggle=True),
                row("folder", "Physics", "Semester 2", rtl, "⌘3"),
                row("plus", "New note “phy”", "", rtl, "", classes("act", state == "focused" and "focused")),
                row("search", "Search everywhere for “phy”", "", rtl, "", "act")]
    return (f'<div class="{classes("qsw", f"p-{platform}")}"><div class="qs" role="dialog" aria-label="Quick switcher">'
            f'<div class="fd" role="searchbox">{ic("search")}{field}</div><div role="listbox">{"".join(rows)}</div>'
            f'{foot(rtl)}</div></div>')


VARIANT_STATES = [
    ("selected", "Names: typing “phy”"),
    ("disabled", "Commands (>)"),
    ("tags", "Tags (#)"),
    ("none", "No match"),
]
