# SPDX-License-Identifier: GPL-3.0-or-later
"""Toolbar: the title bar at the top of a screen: the editor bar, the library heading, the reader bar, selection mode."""

from ._common import classes, esc

AR = {
    "Physics lab": "مختبر الفيزياء",
    "Physics · Notebook": "الفيزياء · دفتر",
    "Back": "رجوع",
    "Draw with finger": "الرسم بالإصبع",
    "Undo": "تراجع",
    "Redo": "إعادة",
    "More": "المزيد",
    "Text": "نص",
    "Shapes": "أشكال",
    "Image": "صورة",
    "Record": "تسجيل",
    "Insert": "إدراج",
    "Summary.md": "ملخص.md",
    "Physics · Markdown": "الفيزياء · ماركداون",
    "Views": "العروض",
    "Share": "مشاركة",
    "Lecture 4.pdf": "المحاضرة ٤.pdf",
    "Physics · PDF": "الفيزياء · PDF",
    "Search": "بحث",
    "Pages": "الصفحات",
    "Library": "المكتبة",
    "All notes": "كل الملاحظات",
    "Show sidebar": "إظهار الشريط الجانبي",
    "Import": "استيراد",
    "New": "جديد",
    "Select all": "تحديد الكل",
    "3 selected": "٣ محددة",
    "Move": "نقل",
    "Pin": "تثبيت",
    "Delete": "حذف",
    "Done": "تم",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# Icons from design/icons where they exist; back, hand, share and trash are drawn here (24 by 24, stroke 1.75).
PATHS = {
    "back": "M14.5 5.5L8 12l6.5 6.5",
    "hand": ("M8 12.5V6.2a1.4 1.4 0 0 1 2.8 0V11 M10.8 10.5V4.9a1.4 1.4 0 0 1 2.8 0v5.6 M13.6 10.5V5.9a1.4 1.4 0 0 1 2.8 0"
             "V11 M16.4 11V8.4a1.4 1.4 0 0 1 2.8 0v5.1a7 7 0 0 1-7 7h-.6a6.4 6.4 0 0 1-5-2.4L4.4 14.7a1.4 1.4 0 0 1 2.1-1.8"
             "L8 14.5"),
    "undo": "M9 6.5L4.5 11 9 15.5 M5 11h9.5a5 5 0 0 1 0 10H12",
    "redo": "M15 6.5l4.5 4.5-4.5 4.5 M19 11H9.5a5 5 0 0 0 0 10H12",
    "text": "M5 6.5v-2h14v2 M12 4.5v15 M9 19.5h6",
    "shapes": "M4 4h7v7H4z M17.5 13.5a3.5 3.5 0 1 1 0 7 3.5 3.5 0 0 1 0-7z M17.5 3.5l4 7h-8z M4 20.5l7-7",
    "image": "M4 5h16v14H4z M4 16l5-5 4 4 2-2 5 5 M15.5 8.5a1.3 1.3 0 1 0 0 .01",
    "mic": ("M12 3.5a2.5 2.5 0 0 1 2.5 2.5v5.5a2.5 2.5 0 0 1-5 0V6A2.5 2.5 0 0 1 12 3.5z M6.5 11.5a5.5 5.5 0 0 0 11 0 "
            "M12 17v3.5"),
    "plus": "M12 5v14 M5 12h14",
    "share": "M12 3.5v11 M8 7.5l4-4 4 4 M6.5 11H5.5v9h13v-9h-1",
    "search": "M10.5 4.5a6 6 0 1 1 0 12 6 6 0 0 1 0-12z M15 15l5 5",
    "sidebar": "M4 5h16v14H4z M9.5 5v14",
    "folder": "M3.5 6.5a1 1 0 0 1 1-1H9l2 2h8.5a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1z",
    "pin": "M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1-4.4-4.3 6.1-.9z",
    "trash": "M4.5 7h15 M10 11v6 M14 11v6 M6.5 7l1 13h9l1-13 M9.5 7V4h5v3",
    "chev": "M6 9.5l6 6 6-6",
}
FLIP = {"back", "undo", "redo"}


def icon(name: str) -> str:
    if name == "more":
        return ('<svg class="tbr-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 12h.01 M12 12h.01 M18 12h.01" '
                'stroke-width="2.5"/></svg>')
    flip = " flip" if name in FLIP else ""
    return f'<svg class="tbr-i{flip}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.tbr-wrap{flex:1 1 100%;width:100%;min-width:0;contain:inline-size;overflow-x:auto;padding:4px 2px}
.tbr{position:relative;display:flex;align-items:center;gap:var(--gap,4px);width:100%;min-width:min-content;min-height:var(--h);
padding:0 var(--px);font-family:var(--ui);color:var(--e-toolbar-icon)}
.tbr .tbr-i{width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
[dir=rtl] .tbr .tbr-i.flip{transform:scaleX(-1)}
.tbr .ttl{display:grid;min-width:3em;flex:1 1 auto;margin-inline:6px 4px;line-height:1.2}
.tbr .ttl small{font-size:calc(var(--fs,17px)*.72);color:var(--e-toolbar-context);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.tbr .ttl b{font-size:var(--tfs);font-weight:var(--tfw,600);color:var(--e-toolbar-title);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.tbr .grp{display:flex;align-items:center;flex:none}
.tbr .ib{position:relative;display:inline-grid;place-items:center;width:var(--ib);height:var(--ib);border-radius:var(--ibr);
color:var(--e-toolbar-icon);flex:none;cursor:pointer;transition:background .2s ease-out,box-shadow .2s ease-out}
.tbr .ib.hover::after,.tbr .ib.pressed::after{content:"";position:absolute;inset:2px;border-radius:inherit;background:var(--e-toolbar-icon);opacity:.08}
.tbr .ib.pressed::after{opacity:.14}
.tbr .ib.pressed{transform:scale(.94)}
.tbr .ib.focused{outline:2px solid var(--e-toolbar-focus);outline-offset:2px}
.tbr .ib.dis{color:var(--e-toolbar-icon-disabled);cursor:default}
.tbr .ib.on{background:var(--e-toolbar-on-fill);color:var(--e-toolbar-on-icon);box-shadow:inset 0 0 0 1.5px var(--e-toolbar-on-edge)}
.tbr .tx{display:inline-flex;align-items:center;gap:4px;min-height:var(--ib);padding:0 10px;border-radius:999px;flex:none;
font:500 calc(var(--fs,17px)*.94)/1.2 var(--ui);color:var(--e-toolbar-action);white-space:nowrap;cursor:pointer}
.tbr .tx .tbr-i{width:20px;height:20px}
.tbr .tx.strong{font-weight:600}
.tbr .ib.danger{color:var(--e-toolbar-danger)}
.tbr .sep{width:1px;height:22px;margin-inline:3px;background:var(--e-toolbar-divider);flex:none}
.tbr.compact{--ib:34px}.tbr.compact .tbr-i{width:20px;height:20px}
/* iPad and iPhone (iOS 26): no bar fill; the title sits over the content under the scroll-edge effect and the buttons
   rest in Liquid Glass capsules, grouped. P4: clear glass, the accent only on active items. Drawn here as the solid
   fallback (Reduce Transparency, high contrast, e-ink): surface-raised with a 1 pt outline-strong edge. */
.tbr.p-apple{--h:56px;--px:6px;--ib:40px;--ibr:999px;--tfs:var(--fs,17px)}
.tbr.p-apple .grp{background:var(--e-toolbar-bar);border-radius:999px;padding:2px;
box-shadow:inset 0 0 0 1px var(--e-toolbar-edge),0 4px 14px rgba(0,0,0,.10)}
.tbr.p-apple.compact{--ib:34px}
/* Material 3: small top app bar, 64 dp, container surface-raised, navigation icon at the leading end, title 22 sp,
   up to three 48 dp action icons, then the overflow. No edge at rest (Material uses no divider). */
.tbr.p-android{--h:64px;--px:4px;--ib:48px;--ibr:999px;--tfs:calc(var(--fs,17px)*1.29);--tfw:400;background:var(--e-toolbar-bar);
border-radius:12px 12px 0 0}
.tbr.p-android .sep{display:none}
.tbr.p-android.compact{--ib:38px}
/* HarmonyOS: the HDS title bar, 56 vp, back arrow, title 20 fp bold, 40 vp icon buttons; a hairline edge under it. */
.tbr.p-harmony{--h:56px;--px:8px;--ib:40px;--ibr:999px;--tfs:calc(var(--fs,17px)*1.18);--tfw:700;background:var(--e-toolbar-bar);
box-shadow:inset 0 -1px 0 var(--e-toolbar-edge);border-radius:12px 12px 0 0}
.tbr.p-harmony.compact{--ib:34px}
"""


def ib(name: str, label: str, rtl: bool, *extra, press: bool = False, toggle: str = "", aria: str = "") -> str:
    cls = classes("ib", *extra)
    attrs = f' role="button" aria-label="{ar(label, rtl)}"'
    if "dis" in extra:
        attrs += ' aria-disabled="true"'
    if toggle:
        attrs += f' data-toggle="{toggle}"'
    if press:
        attrs += " data-press"
    return f'<span class="{cls}"{attrs}{aria}>{icon(name)}</span>'


def title(main: str, ctx: str, rtl: bool) -> str:
    small = f"<small>{ar(ctx, rtl)}</small>" if ctx else ""
    return f'<span class="ttl" role="heading" aria-level="1">{small}<b>{ar(main, rtl)}</b></span>'


def bar(platform: str, inner: str, compact: bool = False, label: str = "Toolbar") -> str:
    return (f'<div class="tbr-wrap"><div class="{classes("tbr", f"p-{platform}", compact and "compact")}" role="toolbar" '
            f'aria-label="{label}">{inner}</div></div>')


VARIANT_STATES = [
    ("v-editor", "Editor title bar (decision 6)"),
    ("v-narrow", "Narrow window: Insert"),
    ("v-markdown", "Markdown title bar with views"),
    ("v-reader", "Reader bar (PDF, ePub)"),
    ("v-library", "Library heading"),
    ("v-select", "Selection mode"),
]


def variant(state: str, platform: str, rtl: bool) -> str:
    g = lambda *xs: f'<span class="grp">{"".join(xs)}</span>'  # noqa: E731
    back = g(ib("back", "Back", rtl))
    if state == "v-editor":
        inner = (back + title("Physics lab", "Physics · Notebook", rtl) +
                 g(ib("text", "Text", rtl), ib("shapes", "Shapes", rtl), ib("image", "Image", rtl), ib("mic", "Record", rtl)) +
                 g(ib("hand", "Draw with finger", rtl), ib("undo", "Undo", rtl), ib("redo", "Redo", rtl), ib("more", "More", rtl)))
        return bar(platform, inner, compact=True)
    if state == "v-narrow":
        inner = (back + title("Physics lab", "Physics · Notebook", rtl) +
                 g(ib("plus", "Insert", rtl), ib("hand", "Draw with finger", rtl), ib("undo", "Undo", rtl), ib("more", "More", rtl)))
        return bar(platform, inner)
    if state == "v-markdown":
        views = f'<span class="tx" role="button">{ar("Views", rtl)}{icon("chev")}</span>'
        inner = back + title("Summary.md", "Physics · Markdown", rtl) + g(views, ib("share", "Share", rtl), ib("more", "More", rtl))
        return bar(platform, inner)
    if state == "v-reader":
        inner = (back + title("Lecture 4.pdf", "Physics · PDF", rtl) +
                 g(ib("search", "Search", rtl), ib("sidebar", "Pages", rtl), ib("more", "More", rtl)))
        return bar(platform, inner)
    if state == "v-library":
        imp = f'<span class="tx" role="button">{ar("Import", rtl)}</span>'
        new = f'<span class="tx strong" role="button">{icon("plus")}{ar("New", rtl)}</span>'
        inner = g(ib("sidebar", "Show sidebar", rtl)) + title("All notes", "Library", rtl) + g(ib("search", "Search", rtl), imp, new)
        return bar(platform, inner)
    # Selection mode: the count is the title; Done ends it.
    inner = (g(f'<span class="tx" role="button">{ar("Select all", rtl)}</span>') + title("3 selected", "", rtl) +
             g(ib("folder", "Move", rtl), ib("pin", "Pin", rtl), ib("trash", "Delete", rtl, "danger")) +
             g(f'<span class="tx strong" role="button">{ar("Done", rtl)}</span>'))
    return bar(platform, inner, compact=True)


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state.startswith("v-"):
        return variant(state, platform, rtl)
    g = lambda *xs: f'<span class="grp">{"".join(xs)}</span>'  # noqa: E731
    on = state == "selected"
    undo_mods = [state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused"]
    finger = ib("hand", "Draw with finger", rtl, on and "on", toggle="on", aria=f' aria-pressed="{str(on).lower()}"')
    inner = (g(ib("back", "Back", rtl)) + title("Physics lab", "Physics · Notebook", rtl) +
             g(finger, ib("undo", "Undo", rtl, *undo_mods, press=True), ib("redo", "Redo", rtl, state == "disabled" and "dis"),
               ib("more", "More", rtl)))
    return bar(platform, inner)
