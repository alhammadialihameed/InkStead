# SPDX-License-Identifier: GPL-3.0-or-later
"""Notebook tile: one item in the library grid, with its cover, title and a status line of icon plus words."""

from ._common import classes, esc

AR = {
    "Organic chemistry": "الكيمياء العضوية",
    "Synced, 24 pages": "متزامن، 24 صفحة",
    "Chemistry": "الكيمياء",
    "Synced, 12 pages": "متزامن، 12 صفحة",
    "More": "المزيد",
    "Summary": "ملخص",
    "A pendulum's period depends on its length, not its mass.": "يعتمد زمن دورة البندول على طوله لا على كتلته.",
    "Pendulum.md": "البندول.md",
    "Edited today": "عُدّل اليوم",
    "Lecture 4.pdf": "المحاضرة 4.pdf",
    "62 pages": "62 صفحة",
    "Mechanics.epub": "الميكانيكا.epub",
    "Mechanics": "الميكانيكا",
    "Chapter 3 of 12": "الفصل 3 من 12",
    "Forces": "القوى",
    "Whiteboard, 2 Nov": "سبورة، 2 نوفمبر",
    "Board": "سبورة",
    "PDF": "PDF",
    "ePub": "ePub",
    "Physics": "الفيزياء",
    "12 items": "12 عنصرًا",
    "New notebook": "دفتر جديد",
    "Write your first page": "اكتب صفحتك الأولى",
    "Welcome to Inkstead": "مرحبًا بك في Inkstead",
    "Sample": "نموذج",
    "Journal": "اليوميات",
    "Locked": "مقفل",
    "1 Nov": "1 نوفمبر",
    "Lab report": "تقرير المختبر",
    "Just added": "أُضيف للتو",
    "New": "جديد",
    "Pinned": "مثبّت",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.nt-row{display:flex;flex-wrap:wrap;gap:20px 16px;align-items:flex-start}
.nt{position:relative;width:136px;display:grid;gap:6px;font-family:var(--ui);cursor:pointer}
.nt svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.nt .cv{position:relative;aspect-ratio:3/4;overflow:hidden;background-color:var(--e-notebook-tile-page);
box-shadow:0 1px 3px rgba(0,0,0,.14),inset 0 0 0 1px var(--e-notebook-tile-edge);
transition:transform .2s var(--spring),box-shadow .2s var(--spring),outline-color .12s}
.nt .cv.ruled{background-image:repeating-linear-gradient(to bottom,transparent 0 13px,var(--e-notebook-tile-line) 13px 14px);background-position:0 18px}
.nt .cv.dots{background-image:radial-gradient(var(--e-notebook-tile-line) 1.2px,transparent 1.5px);background-size:14px 14px;background-position:7px 7px}
.nt .cv .ink{position:absolute;inset:0;width:100%;height:100%;stroke:var(--e-notebook-tile-ink);stroke-width:2.2}
/* A colored cover with its spine (a shade, drawn as an inset shadow) and a printed label. */
.nt .cv.solid{background:var(--c1)}
.nt .cv.solid::before{content:"";position:absolute;inset-block:0;inset-inline-start:0;width:12px;box-shadow:inset 12px 0 0 rgba(0,0,0,.22)}
.nt .cv .lb{position:absolute;inset-inline:26px 12px;top:22%;padding:8px 10px;border-radius:4px;background:var(--e-notebook-tile-label-fill);
color:var(--e-notebook-tile-label);font:600 13px/1.25 var(--word);overflow-wrap:anywhere}
.nt .c1{--c1:var(--e-notebook-tile-cover-1)}.nt .c2{--c1:var(--e-notebook-tile-cover-2)}.nt .c3{--c1:var(--e-notebook-tile-cover-3)}
/* PDF: its first page; note card: the note's first lines on a card. */
.nt .cv.pdf{padding:16px 14px;display:grid;align-content:start;gap:6px}
.nt .cv.pdf i{display:block;height:4px;border-radius:2px;background:var(--e-notebook-tile-line)}
.nt .cv.pdf i:first-child{height:7px;width:70%;background:var(--e-notebook-tile-ink)}
.nt .cv.card{background:var(--e-notebook-tile-card);padding:12px;display:grid;align-content:start;gap:6px;color:var(--e-notebook-tile-card-text)}
.nt .cv.card b{font:600 13px/1.25 var(--ui)}.nt .cv.card span{font:400 11px/1.4 var(--ui)}
/* The kind (PDF, ePub, Board) and the badges (Pinned, Locked, Sample, New). */
.nt .kd{position:absolute;inset-inline-start:8px;bottom:8px;padding:2px 7px;border-radius:6px;font:700 10px/1.4 var(--ui);
background:var(--e-notebook-tile-kind-fill);color:var(--e-notebook-tile-kind)}
.nt .bd{position:absolute;top:8px;inset-inline-end:8px;display:inline-flex;align-items:center;gap:3px;padding:3px 8px 3px 6px;
border-radius:999px;font:600 11px/1.2 var(--ui);background:var(--e-notebook-tile-badge-fill);color:var(--e-notebook-tile-badge);
box-shadow:0 1px 3px rgba(0,0,0,.16)}
.nt .bd svg{width:13px;height:13px;stroke-width:2}
.nt .bd.new{background:var(--e-notebook-tile-new-fill);color:var(--e-notebook-tile-new)}
.nt .tt{font:500 calc(var(--fs,17px)*.88)/1.3 var(--ui);color:var(--e-notebook-tile-title);
display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden;overflow-wrap:anywhere}
.nt .tm{display:flex;align-items:center;gap:4px;font-size:calc(var(--fs,17px)*.76);line-height:1.3;color:var(--e-notebook-tile-meta)}
.nt .tm svg{width:calc(var(--fs,17px)*.94);height:calc(var(--fs,17px)*.94)}
.nt .tm .tx{flex:1;min-width:0}
.nt .tm .mo{display:inline-grid;place-items:center;min-width:28px;min-height:28px;margin-inline-end:-6px}
/* Folder tile: a folder in its color with its symbol. */
.nt .fd{position:relative;aspect-ratio:3/4;display:grid;place-items:end center}
.nt .fd .body{position:relative;width:100%;height:78%;border-radius:12px;background:var(--e-notebook-tile-folder);display:grid;place-items:center;
color:var(--e-notebook-tile-folder-symbol);box-shadow:0 1px 3px rgba(0,0,0,.14)}
.nt .fd .body::before{content:"";position:absolute;top:-10px;inset-inline-start:0;width:46%;height:20px;border-radius:10px 10px 0 0;background:inherit}
.nt .fd .body svg{position:relative;width:40%;height:40%;stroke-width:1.6}
/* The dashed New notebook tile. */
.nt .cv.add{background:none;box-shadow:none;outline:2px dashed var(--e-notebook-tile-add-edge);outline-offset:-2px;
display:grid;place-items:center;color:var(--e-notebook-tile-add)}
.nt .cv.add svg{width:36px;height:36px;stroke-width:2}
/* Select mode: the empty circle and, when chosen, the filled check and the ring around the cover. */
.nt .sm{display:none;position:absolute;width:26px;height:26px;border-radius:50%;place-items:center;z-index:2;
background:var(--e-notebook-tile-select-fill);box-shadow:inset 0 0 0 2px var(--e-notebook-tile-select-edge),0 1px 3px rgba(0,0,0,.18)}
.nt .sm svg{width:16px;height:16px;stroke-width:2.6;color:var(--e-notebook-tile-check);visibility:hidden}
.nt.selmode .sm{display:grid}
.nt .smw{position:absolute;top:0;left:0;right:0;aspect-ratio:3/4;pointer-events:none}
.nt.sel .sm{background:var(--e-notebook-tile-selected);box-shadow:0 1px 3px rgba(0,0,0,.18)}
.nt.sel .sm svg{visibility:visible}
.nt.sel .cv,.nt.sel .fd{outline:2.5px solid var(--e-notebook-tile-selected);outline-offset:2px}
.nt.hover .cv{transform:translateY(-2px);box-shadow:0 8px 20px rgba(0,0,0,.18),inset 0 0 0 1px var(--e-notebook-tile-edge)}
.nt.pressed .cv{transform:scale(.97)}
.nt.focused .cv{outline:2px solid var(--e-notebook-tile-focus);outline-offset:2px}
.nt.dis{cursor:default}
.nt.dis .tt,.nt.dis .tm{color:var(--e-notebook-tile-disabled)}
.nt.dis .sm{box-shadow:inset 0 0 0 2px var(--e-notebook-tile-disabled)}
/* iPad and iPhone: 10 pt cover corners, the check at the bottom trailing corner, as in Files and Photos. */
.nt.p-apple .cv{border-radius:10px}
.nt.p-apple .smw .sm{bottom:8px;inset-inline-end:8px}
/* Material 3 Expressive: 16 dp corners, the check at the top start; a chosen cover shrinks inside its ring. */
.nt.p-android .cv{border-radius:16px}.nt.p-android .fd .body{border-radius:16px}
.nt.p-android .smw .sm{top:8px;inset-inline-start:8px}
.nt.p-android.sel .cv{transform:scale(.94)}
.nt.p-android.hover .cv{transform:none;box-shadow:0 1px 3px rgba(0,0,0,.14),inset 0 0 0 1px var(--e-notebook-tile-edge),inset 0 0 0 999px rgba(0,0,0,.06)}
/* HarmonyOS: 12 vp corners, the check at the top end. */
.nt.p-harmony .cv{border-radius:12px}
.nt.p-harmony .smw .sm{top:8px;inset-inline-end:8px}
.nt.p-harmony .bd{inset-inline-end:auto;inset-inline-start:8px}
"""

I = {
    "synced": '<path d="M7 18.5h10a4 4 0 0 0 .6-8 6 6 0 0 0-11.4 1.6A3.3 3.3 0 0 0 7 18.5z M9.5 14.2l2 2 3.5-3.5"/>',
    "more": '<path d="M6 12h.01 M12 12h.01 M18 12h.01" stroke-width="2.5"/>',
    "check": '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
    "lock": '<path d="M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"/>',
    "plus": '<path d="M12 5v14 M5 12h14"/>',
    "pdf": '<path d="M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 13h1.5a1.25 1.25 0 0 1 0 2.5H9V13v5"/>',
    "note": '<path d="M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 12h6 M9 15h6 M9 18h3"/>',
    "notebook": '<path d="M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17 M12 8h3.5"/>',
    # Drawn here (not in design/icons): star (Pinned), atom (a folder symbol), board.
    "star": '<path d="M12 3.8l2.5 5.1 5.6.8-4 4 .9 5.6-5-2.7-5 2.7.9-5.6-4-4 5.6-.8z"/>',
    "atom": '<path d="M12 10.8a1.2 1.2 0 1 0 0 2.4a1.2 1.2 0 1 0 0-2.4z M3 12A9 3.5 0 1 1 21 12A9 3.5 0 1 1 3 12z M7.5 4.2A9 3.5 60 1 1 16.5 19.8A9 3.5 60 1 1 7.5 4.2z M16.5 4.2A9 3.5 -60 1 1 7.5 19.8A9 3.5 -60 1 1 16.5 4.2z"/>',
    "board": '<path d="M4 4.5h16v11H4z M12 15.5v4 M8.5 20l3.5-4.5 3.5 4.5"/>',
}


def svg(name: str) -> str:
    return f'<svg viewBox="0 0 24 24" aria-hidden="true">{I[name]}</svg>'


INK = ('<svg class="ink" viewBox="0 0 136 181" aria-hidden="true"><path d="M18 28c10-6 22 6 32-2s18-4 26 2 18-6 26 0'
       'M18 56c14-4 20 4 34-1s22 3 30-2 M18 84c8-3 16 3 26-1 M18 112c12-3 20 4 30-1s16 2 24-1"/></svg>')
BOARD = ('<svg class="ink" viewBox="0 0 136 181" aria-hidden="true"><path d="M24 120l30-50 30 50z M88 46a16 16 0 1 0 0.1 0'
         'M30 150c20-10 50 8 80-4"/></svg>')


def mark(rtl: bool) -> str:
    return f'<span class="smw" aria-hidden="true"><span class="sm">{svg("check")}</span></span>'


def tile(cover: str, title: str, meta: str, icon: str, rtl: bool, cls: str = "", attrs: str = "",
         label: str = "") -> str:
    more = f'<span class="mo" role="button" aria-label="{tr("More", rtl)}">{svg("more")}</span>'
    aria = f' aria-label="{label}"' if label else ""
    return (f'<div class="{classes("nt", cls)}" role="button"{aria}{attrs}>{cover}{mark(rtl)}'
            f'<div class="tt">{title}</div><div class="tm">{svg(icon) if icon else ""}<span class="tx">{meta}</span>{more}</div></div>')


def first_page(badge: str = "") -> str:
    return f'<div class="cv ruled">{INK}{badge}</div>'


def solid(c: str, label: str, extra: str = "") -> str:
    lb = f'<span class="lb">{label}</span>' if label else ""
    return f'<div class="cv solid {c}">{lb}{extra}</div>'


def badge(icon: str, text: str, new: bool = False) -> str:
    ic = svg(icon) if icon else ""
    return f'<span class="{classes("bd", new and "new")}">{ic}{text}</span>'


def main(state: str, platform: str, rtl: bool) -> str:
    selmode = state in ("selected", "disabled")
    mod = {"hover": "hover", "pressed": "pressed", "focused": "focused", "selected": "sel", "disabled": "dis"}.get(state, "")
    p = f"p-{platform}"
    a = ' aria-pressed="true"' if state == "selected" else ""
    a += ' aria-disabled="true"' if state == "disabled" else ""
    one = tile(first_page(), tr("Organic chemistry", rtl), tr("Synced, 24 pages", rtl), "synced", rtl,
               classes(p, mod, selmode and "selmode"), f'{a} data-toggle="sel" data-press')
    two = tile(solid("c1", tr("Chemistry", rtl)), tr("Chemistry", rtl), tr("Synced, 12 pages", rtl), "synced", rtl,
               classes(p, selmode and "selmode"))
    return f'<div class="nt-row">{one}{two}</div>'


PENDULUM = "A pendulum's period depends on its length, not its mass."


def kinds(platform: str, rtl: bool) -> str:
    p = f"p-{platform}"
    card = (f'<div class="cv card"><b>{tr("Summary", rtl)}</b>'
            f'<span>{tr(PENDULUM, rtl)}</span></div>')
    pdf = f'<div class="cv pdf"><i></i><i></i><i></i><i style="width:80%"></i><i></i><i style="width:60%"></i><span class="kd">{tr("PDF", rtl)}</span></div>'
    epub = solid("c2", tr("Mechanics", rtl), f'<span class="kd">{tr("ePub", rtl)}</span>')
    board = f'<div class="cv dots">{BOARD}<span class="kd">{tr("Board", rtl)}</span></div>'
    return ('<div class="nt-row">'
            + tile(card, tr("Pendulum.md", rtl), tr("Edited today", rtl), "note", rtl, p)
            + tile(pdf, tr("Lecture 4.pdf", rtl), tr("62 pages", rtl), "pdf", rtl, p)
            + tile(epub, tr("Mechanics.epub", rtl), tr("Chapter 3 of 12", rtl), "notebook", rtl, p)
            + tile(board, tr("Forces", rtl), tr("Whiteboard, 2 Nov", rtl), "board", rtl, p)
            + "</div>")


def folder(platform: str, rtl: bool) -> str:
    p = f"p-{platform}"
    fd = f'<div class="fd"><div class="body">{svg("atom")}</div></div>'
    return ('<div class="nt-row">'
            + tile(fd, tr("Physics", rtl), tr("12 items", rtl), "", rtl, p)
            + "</div>")


def first_run(platform: str, rtl: bool) -> str:
    p = f"p-{platform}"
    sample = tile(first_page(badge("", tr("Sample", rtl))), tr("Welcome to Inkstead", rtl), tr("Synced, 12 pages", rtl),
                  "synced", rtl, p)
    add = (f'<div class="nt {p}" role="button" aria-label="{tr("New notebook", rtl)}"><div class="cv add">{svg("plus")}</div>'
           f'<div class="tt">{tr("New notebook", rtl)}</div><div class="tm"><span class="tx">'
           f'{tr("Write your first page", rtl)}</span></div></div>')
    return f'<div class="nt-row">{sample}{add}</div>'


def badges(platform: str, rtl: bool) -> str:
    p = f"p-{platform}"
    locked = tile(solid("c3", "", badge("lock", tr("Locked", rtl))), tr("Journal", rtl), tr("1 Nov", rtl), "lock", rtl, p)
    new = tile(first_page(badge("", tr("New", rtl), new=True)), tr("Lab report", rtl), tr("Just added", rtl), "synced", rtl, p)
    pinned = tile(first_page(badge("star", tr("Pinned", rtl))), tr("Organic chemistry", rtl), tr("Synced, 24 pages", rtl),
                  "synced", rtl, p)
    return f'<div class="nt-row">{pinned}{locked}{new}</div>'


VARIANT_STATES = [
    ("rest", "Notebook: first page or a colored cover"),
    ("v-kinds", "Note card, PDF, ePub, whiteboard"),
    ("v-folder", "Folder"),
    ("v-first-run", "Sample and the dashed New notebook tile"),
    ("v-badges", "Pinned, locked, just added"),
]

VARIANTS = {"v-kinds": kinds, "v-folder": folder, "v-first-run": first_run, "v-badges": badges}


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state in VARIANTS:
        return VARIANTS[state](platform, rtl)
    return main(state, platform, rtl)
