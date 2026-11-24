# SPDX-License-Identifier: GPL-3.0-or-later
"""Page strip: the pages along the leading edge of the editor, the PDF reader and scan review."""

from ._common import classes, esc

AR = {
    "45": "٤٥", "46": "٤٦", "47": "٤٧", "48": "٤٨", "1": "١", "2": "٢", "3": "٣", "4": "٤", "5": "٥",
    "i": "i", "ii": "ii", "Add": "إضافة", "Add page": "إضافة صفحة", "Add pages": "إضافة صفحات", "Pages": "الصفحات",
    "Bookmarked": "عليها إشارة مرجعية", "Has notes": "عليها تعليقات", "matches": "نتائج",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons: plus. The thumbnails' pages, lines and ink are content: page token, template lines, stored ink.
CSS = """
.pgs{display:inline-flex;flex-direction:column;align-items:center;gap:var(--gap);padding:10px 8px;border-radius:var(--sr);
background:var(--e-page-strip-fill);box-shadow:inset 0 0 0 1px var(--e-page-strip-edge),0 6px 18px rgba(0,0,0,.12);
font:500 calc(var(--fs,15px)*.73)/1.2 var(--ui);font-variant-numeric:tabular-nums}
.pgs.row{flex-direction:row;align-items:flex-end;max-width:100%;overflow:hidden}
.pgs.row .pgt{--tw:38px}
.pgt{position:relative;display:grid;justify-items:center;gap:4px;padding:4px;border-radius:var(--tr);color:var(--e-page-strip-number);
cursor:pointer;transition:transform .2s var(--spring),box-shadow .2s}
.pgt .pg{position:relative;width:var(--tw);aspect-ratio:210/297;border-radius:3px;background-color:var(--e-page-strip-page);
box-shadow:inset 0 0 0 1px var(--e-page-strip-page-edge);overflow:hidden;
background-image:repeating-linear-gradient(to bottom,transparent 0 5px,var(--c-template-line) 5px 6px);background-position:0 7px}
.pgt .pg svg{position:absolute;inset:0;width:100%;height:100%}
.pgt .pg svg path{fill:none;stroke:var(--c-ink-black);stroke-width:1.2;stroke-linecap:round}
.pgt.hover,.pgt.pressed{background:var(--e-page-strip-hover)}
.pgt.pressed{transform:scale(.96)}
.pgt.cur{color:var(--e-page-strip-current);font-weight:700}
.pgt.cur .pg{box-shadow:inset 0 0 0 1px var(--e-page-strip-page-edge),0 0 0 2px var(--e-page-strip-fill),0 0 0 4.5px var(--e-page-strip-current)}
.pgt.focused{outline:2px solid var(--e-page-strip-focus);outline-offset:2px}
.pgt .rib{position:absolute;top:0;inset-inline-end:5px;width:8px;height:13px;background:var(--e-page-strip-mark);
clip-path:polygon(0 0,100% 0,100% 100%,50% 72%,0 100%)}
.pgt .an{position:absolute;bottom:5px;inset-inline-end:5px;width:7px;height:7px;border-radius:999px;background:var(--e-page-strip-mark)}
.pgt .bdg{position:absolute;top:-2px;inset-inline-end:-2px;display:grid;place-items:center;min-width:18px;height:18px;padding:0 5px;
border-radius:999px;background:var(--e-page-strip-badge);color:var(--e-page-strip-badge-label);font:700 11px/1 var(--ui)}
.pgt.add .pg{display:grid;place-items:center;background:var(--e-page-strip-add);box-shadow:inset 0 0 0 1px var(--e-page-strip-add-edge);
color:var(--e-page-strip-add-icon)}
.pgt.add .pg svg{position:static;width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round}
.pgt.add{color:var(--e-page-strip-number)}
.pgt.add.off,.pgt.add.off .pg{color:var(--e-page-strip-disabled)}
.pgt.add.off .pg{box-shadow:inset 0 0 0 1px var(--e-page-strip-disabled)}
.pgt.lift{transform:translateY(-6px) rotate(-3deg);box-shadow:inset 0 0 0 1px var(--e-page-strip-lift-edge),0 10px 22px rgba(0,0,0,.22);
background:var(--e-page-strip-fill);z-index:1}
.pgs .drop{flex:none;width:3px;align-self:stretch;margin:6px 0 22px;border-radius:2px;background:var(--e-page-strip-drop)}
/* iPad and iPhone: thumbnails 44 pt wide in a 72 pt strip, 14 pt strip corners (Liquid Glass with this fallback). */
.pgs.p-apple{--tw:44px;--gap:8px;--sr:16px;--tr:8px}
/* Android: 48 dp thumbnails, 12 dp corners as a Material 3 navigation rail surface. */
.pgs.p-android{--tw:48px;--gap:8px;--sr:12px;--tr:12px}
/* HarmonyOS: 44 vp thumbnails, 16 vp corners as an HDS side panel. */
.pgs.p-harmony{--tw:44px;--gap:10px;--sr:16px;--tr:10px}
"""

INK = ('<svg viewBox="0 0 44 62" preserveAspectRatio="none" aria-hidden="true"><path d="M5 11c3-4 5-4 6-1s3 3 5 0 4-3 5 0 '
       'M5 23c3-4 6-4 7-1s3 2 5-1 M24 23c2-3 4-3 5 0 M5 35c3-4 5-4 6-1s3 3 5 0"/></svg>')
PLUS = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14 M5 12h14"/></svg>'


def thumb(n: str, rtl: bool, *mods: str, extra: str = "", label: str = "", toggle: bool = False) -> str:
    cur = "cur" in mods
    aria = f'aria-current="page" ' if cur else ""
    tog = ' data-toggle="cur"' if toggle else ""
    return (f'<span class="{classes("pgt", *mods)}" role="listitem" {aria}aria-label="{label or ar(n, rtl)}"{tog} data-press>'
            f'<span class="pg">{INK}{extra}</span>{ar(n, rtl)}</span>')


def add(rtl: bool, *mods: str, label: str = "Add") -> str:
    dis = ' aria-disabled="true"' if "off" in mods else ""
    return (f'<span class="{classes("pgt", "add", *mods)}" role="button" aria-label="{ar("Add page", rtl)}"{dis}>'
            f'<span class="pg">{PLUS}</span>{ar(label, rtl)}</span>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    strip = classes("pgs", f"p-{platform}")
    if state == "v-pdf":
        items = (thumb("i", rtl) + thumb("ii", rtl, extra='<span class="rib"></span>', label=ar("Bookmarked", rtl)) +
                 thumb("1", rtl, "cur") + thumb("2", rtl, extra='<span class="an"></span>', label=ar("Has notes", rtl)))
        return f'<div class="{strip}" role="list" aria-label="{ar("Pages", rtl)}">{items}</div>'
    if state == "v-find":
        items = "".join(thumb(n, rtl, n == "47" and "cur", extra=f'<span class="bdg">{ar(c, rtl)}</span>' if c else "")
                        for n, c in (("45", "2"), ("46", ""), ("47", "3"), ("48", "1")))
        return f'<div class="{strip}" role="list" aria-label="{ar("Pages", rtl)}">{items}</div>'
    if state == "v-scan":
        items = (thumb("1", rtl, "cur") + thumb("3", rtl) + '<span class="drop" aria-hidden="true"></span>' +
                 thumb("2", rtl, "lift") + add(rtl, label="Add pages"))
        return f'<div class="{strip} row" role="list" aria-label="{ar("Pages", rtl)}">{items}</div>'
    current = "47" if state == "selected" else "48"
    items = "".join(thumb(n, rtl, n == current and "cur", state == "hover" and n == "46" and "hover",
                          state == "pressed" and n == "46" and "pressed", toggle=state == "rest" and n in ("47", "48"))
                    for n in ("45", "46", "47", "48"))
    items += add(rtl, state == "focused" and "focused", state == "disabled" and "off")
    return f'<div class="{strip}" role="list" aria-label="{ar("Pages", rtl)}">{items}</div>'


VARIANT_STATES = [
    ("rest", "Editor strip, page 48 current"),
    ("v-pdf", "PDF strip: bookmark and notes"),
    ("v-find", "Find: matches per page"),
    ("v-scan", "Scan review strip: reordering"),
]
