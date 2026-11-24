# SPDX-License-Identifier: GPL-3.0-or-later
"""List row: one item in a list or the sidebar, with its icon, title, metadata and what sits at its end."""

from ._common import classes, esc

AR = {
    "Semester 2": "الفصل الدراسي 2",
    "12 items": "12 عنصرًا",
    "Organic chemistry": "الكيمياء العضوية",
    "Yesterday · 24 pages": "أمس · 24 صفحة",
    "Lecture 4.pdf": "المحاضرة 4.pdf",
    "3 November": "3 نوفمبر",
    "Recent": "الأخيرة",
    "Pinned": "المثبّتة",
    "All notes": "كل الملاحظات",
    "Folders": "المجلدات",
    "Physics": "الفيزياء",
    "Biology": "الأحياء",
    "Whisper small": "Whisper small",
    "466 MB · In use": "466 م.ب · قيد الاستخدام",
    "Whisper medium": "Whisper medium",
    "1.5 GB · Downloading, 62 %": "1.5 ج.ب · جارٍ التنزيل، 62 %",
    "Arabic handwriting": "الكتابة اليدوية العربية",
    "38 MB": "38 م.ب",
    "Get": "تنزيل",
    "In use": "قيد الاستخدام",
    "Lecture 4 recording": "تسجيل المحاضرة 4",
    "48:12 · Physics": "48:12 · الفيزياء",
    "Lab notes": "ملاحظات المختبر",
    "06:40 · Biology": "06:40 · الأحياء",
    "Play": "تشغيل",
    "More": "المزيد",
    "09:00": "09:00",
    "11:30": "11:30",
    "Physics lab": "مختبر الفيزياء",
    "Room 2.14": "القاعة 2.14",
    "Review: cell biology": "مراجعة: بيولوجيا الخلية",
    "18 cards due": "18 بطاقة مستحقة",
    "New notebook": "دفتر جديد",
    "Search": "بحث",
    "Undo": "تراجع",
    "Pen": "القلم",
    "Highlighter": "قلم التظليل",
    "Eraser": "الممحاة",
    "Reorder": "إعادة الترتيب",
    "Physics group": "مجموعة الفيزياء",
    "From Sara · 3 people": "من سارة · 3 أشخاص",
    "Shared": "مشترك",
    "S": "س",
    "M": "م",
    "+1": "+1",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.lr-list{width:100%;max-width:400px;display:grid;font-family:var(--ui)}
.lr-list svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.lr-h{padding:10px 12px 4px;font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-list-row-meta)}
.lr{position:relative;display:flex;align-items:center;gap:12px;min-height:44px;padding:6px 12px;cursor:pointer;
color:var(--e-list-row-title);transition:background .2s ease-out,box-shadow .2s ease-out}
.lr .ic{width:calc(var(--fs,17px)*1.3);height:calc(var(--fs,17px)*1.3);color:var(--e-list-row-icon)}
.lr .tx{flex:1;min-width:0}
.lr .ti{display:block;font-size:var(--fs,17px);line-height:1.3;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.lr .me{display:block;font-size:calc(var(--fs,17px)*.8);line-height:1.3;color:var(--e-list-row-meta)}
.lr .ct{font-size:calc(var(--fs,17px)*.88);color:var(--e-list-row-meta);font-variant-numeric:tabular-nums}
.lr .dot{width:10px;height:10px;border-radius:50%;background:var(--e-list-row-dot);flex:none}
.lr .end{display:inline-flex;align-items:center;gap:6px;flex:none;color:var(--e-list-row-meta)}
.lr .end svg{width:calc(var(--fs,17px)*1.2);height:calc(var(--fs,17px)*1.2)}
.lr + .lr::before{content:"";position:absolute;top:0;inset-inline:calc(24px + var(--fs,17px)*1.3) 0;height:1px;
background:var(--e-list-row-divider)}
.lr.sel{background:var(--e-list-row-selected-fill);box-shadow:inset 0 0 0 1.5px var(--e-list-row-selected-edge);
color:var(--e-list-row-selected-text)}
.lr.sel .ic,.lr.sel .me,.lr.sel .ct{color:var(--e-list-row-selected-text)}
.lr.hover,.lr.pressed{background:var(--e-list-row-hover)}
.lr.sel::before,.lr.sel + .lr::before,.lr.hover::before,.lr.hover + .lr::before,
.lr.pressed::before,.lr.pressed + .lr::before,.lr.lift::before,.lr.lift + .lr::before{display:none}
.lr.focused{outline:2px solid var(--e-list-row-focus);outline-offset:2px;z-index:1}
.lr.dis{color:var(--e-list-row-disabled);cursor:default}
.lr.dis .ic,.lr.dis .me,.lr.dis .ct{color:var(--e-list-row-disabled)}
/* Model row: Get, the download ring, In use. */
.lr .get{font:600 calc(var(--fs,17px)*.88)/1 var(--ui);color:var(--e-list-row-action);display:inline-flex;align-items:center;gap:4px;min-height:44px}
.lr .ring{transform:rotate(-90deg)}.lr .ring circle{fill:none;stroke-width:3}
.lr .ring .tk{stroke:var(--e-list-row-track)}.lr .ring .pg{stroke:var(--e-list-row-action)}
.lr .use{color:var(--e-list-row-action)}
.lr .use b{font:500 calc(var(--fs,17px)*.8)/1 var(--ui);color:var(--e-list-row-meta)}
/* Recording row: the play button. */
.lr .play{width:calc(var(--fs,17px)*2);height:calc(var(--fs,17px)*2);border-radius:50%;flex:none;display:grid;place-items:center;
background:var(--e-list-row-action);color:var(--e-list-row-on-action)}
.lr .play svg{width:55%;height:55%;fill:currentColor;stroke:none}
[dir=rtl] .lr .play svg{transform:scaleX(-1)}
/* Agenda row: the time, the calendar's color bar. */
.lr .tm{width:calc(var(--fs,17px)*3);flex:none;font-size:calc(var(--fs,17px)*.88);color:var(--e-list-row-meta);font-variant-numeric:tabular-nums}
.lr .bar{width:4px;align-self:stretch;margin-block:4px;border-radius:2px;background:var(--e-list-row-dot);flex:none}
/* Shortcut row: the keys. */
.lr .keys{display:inline-flex;gap:4px;flex:none;direction:ltr}
.lr .keys kbd{min-width:calc(var(--fs,17px)*1.6);padding:2px 6px;border-radius:6px;text-align:center;
font:500 calc(var(--fs,17px)*.82)/1.3 var(--ui);background:var(--e-list-row-key);color:var(--e-list-row-title)}
/* Drag handle: a lifted row while it moves. */
.lr .hd{color:var(--e-list-row-icon);cursor:grab}
.lr.lift{background:var(--e-list-row-lift);box-shadow:0 6px 18px rgba(0,0,0,.18);transform:scale(1.02)}
/* Mount row (proposal): the people and the Shared badge. */
.lr .bdg{display:inline-flex;vertical-align:1px;margin-inline-end:4px;align-items:center;min-height:calc(var(--fs,17px)*1.3);padding:0 8px;border-radius:999px;
font:600 calc(var(--fs,17px)*.7)/1 var(--ui);background:var(--e-list-row-badge-fill);color:var(--e-list-row-badge-label)}
.lr .ppl{display:inline-flex;direction:ltr}
.lr .ppl i{width:calc(var(--fs,17px)*1.5);height:calc(var(--fs,17px)*1.5);border-radius:50%;display:grid;place-items:center;
font:600 calc(var(--fs,17px)*.7)/1 var(--ui);font-style:normal;background:var(--e-list-row-avatar-fill);
color:var(--e-list-row-avatar-label);box-shadow:0 0 0 2px var(--e-list-row-avatar-ring)}
.lr .ppl i + i{margin-left:-6px}
.lr .icw{position:relative;display:inline-grid}
.lr .icw .pb{position:absolute;inset-inline-end:-5px;bottom:-4px;width:15px;height:15px;border-radius:50%;display:grid;place-items:center;
background:var(--e-list-row-avatar-ring);color:var(--e-list-row-icon)}
.lr .icw .pb svg{width:13px;height:13px;stroke-width:2}
/* iPad and iPhone: inset rows with 10 pt corners; the sidebar's selection is the same rounded rectangle. */
.lr-list.p-apple .lr{border-radius:10px}
.lr-list.p-apple .lr.pressed{transform:none}
/* Material 3: 56 dp one-line and 72 dp two-line ListItem, 16 dp padding, no dividers; selection is the drawer's pill. */
.lr-list.p-android .lr{min-height:56px;padding:8px 16px;gap:16px;border-radius:999px}
.lr-list.p-android .lr + .lr::before{display:none}
.lr-list.p-android .lr .ic{width:24px;height:24px}
/* HarmonyOS: rows of 48 vp in a list with 12 vp corners on the selected row; dividers inset as on iOS. */
.lr-list.p-harmony .lr{min-height:48px;padding:6px 12px;border-radius:12px}
"""

I = {
    "folder": '<path d="M3.5 6.5a1 1 0 0 1 1-1H9l2 2h8.5a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1z"/>',
    "notebook": '<path d="M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17 M12 8h3.5"/>',
    "pdf": '<path d="M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 13h1.5a1.25 1.25 0 0 1 0 2.5H9V13v5"/>',
    "mic": '<path d="M12 3.5a2.5 2.5 0 0 1 2.5 2.5v5.5a2.5 2.5 0 0 1-5 0V6A2.5 2.5 0 0 1 12 3.5z M6.5 11.5a5.5 5.5 0 0 0 11 0 M12 17v3.5"/>',
    "pen": '<path d="M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3"/>',
    "highlighter": '<path d="M8.5 13.5l7.3-9.2a1.4 1.4 0 0 1 2-.2l2.1 2.1a1.4 1.4 0 0 1-.2 2l-9.2 7.3z M8.5 13.5l-1 3.5 1.5 1.5 3.5-1 M7.5 18.5L5 21h4"/>',
    "eraser": '<path d="M8.5 19.5L3.9 14.9a1.5 1.5 0 0 1 0-2.1l8.9-8.9a1.5 1.5 0 0 1 2.1 0l5.2 5.2a1.5 1.5 0 0 1 0 2.1L12 19.5z M8.2 8.6l7.2 7.2 M12 19.5h8"/>',
    "more": '<path d="M6 12h.01 M12 12h.01 M18 12h.01" stroke-width="2.5"/>',
    "check": '<path d="M5 12.5l4.5 4.5L19 7.5" stroke-width="2.2"/>',
    # Drawn here (not in design/icons): clock, star, download, drag handle, people, play.
    "clock": '<path d="M12 3.5a8.5 8.5 0 1 0 0 17a8.5 8.5 0 1 0 0-17z M12 7.5V12l3 2"/>',
    "star": '<path d="M12 3.8l2.5 5.1 5.6.8-4 4 .9 5.6-5-2.7-5 2.7.9-5.6-4-4 5.6-.8z"/>',
    "download": '<path d="M12 4.5v11 M7.5 11l4.5 4.5 4.5-4.5 M5.5 19.5h13"/>',
    "handle": '<path d="M5 8.5h14 M5 12h14 M5 15.5h14"/>',
    "people": '<path d="M9 11a3 3 0 1 0 0-6a3 3 0 1 0 0 6z M3.5 19a5.5 5.5 0 0 1 11 0 M16 11a2.5 2.5 0 1 0 0-5 M17 14a4.5 4.5 0 0 1 3.5 5"/>',
}
PLAY = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M8 5.5v13l10.5-6.5z"/></svg>'


def ic(name: str, cls: str = "ic") -> str:
    return f'<svg class="{cls}" viewBox="0 0 24 24" aria-hidden="true">{I[name]}</svg>'


def row(lead: str, title: str, meta: str = "", end: str = "", cls: str = "", attrs: str = "") -> str:
    me = f'<span class="me">{meta}</span>' if meta else ""
    return (f'<div class="{classes("lr", cls)}" role="listitem"{attrs}>{lead}<span class="tx"><span class="ti">{title}</span>'
            f'{me}</span>{end}</div>')


def wrap(rows: list, platform: str, label: str = "") -> str:
    return f'<div class="lr-list p-{platform}" role="list"{label}>{"".join(rows)}</div>'


def folder_list(state: str, platform: str, rtl: bool) -> str:
    mod = {"selected": "sel", "hover": "hover", "pressed": "pressed", "focused": "focused", "disabled": "dis"}.get(state, "")
    aria = ' aria-selected="true"' if state == "selected" else ""
    aria += ' aria-disabled="true"' if state == "disabled" else ""
    rows = [
        row(ic("folder"), tr("Semester 2", rtl), tr("12 items", rtl), '<span class="dot" aria-hidden="true"></span>'),
        row(ic("notebook"), tr("Organic chemistry", rtl), tr("Yesterday · 24 pages", rtl), cls=mod,
            attrs=f'{aria} data-toggle="sel" data-press'),
        row(ic("pdf"), tr("Lecture 4.pdf", rtl), tr("3 November", rtl)),
    ]
    return wrap(rows, platform)


def sidebar(platform: str, rtl: bool) -> str:
    rows = [
        row(ic("clock"), tr("Recent", rtl)),
        row(ic("star"), tr("Pinned", rtl), end='<span class="ct">4</span>'),
        row(ic("notebook"), tr("All notes", rtl), end='<span class="ct">128</span>', cls="sel", attrs=' aria-selected="true"'),
        f'<div class="lr-h">{tr("Folders", rtl)}</div>',
        row(ic("folder"), tr("Physics", rtl), end='<span class="dot" aria-hidden="true"></span><span class="ct">24</span>'),
        row(ic("folder"), tr("Biology", rtl), end='<span class="ct">17</span>'),
    ]
    return wrap(rows, platform)


def models(platform: str, rtl: bool) -> str:
    ring = ('<svg class="ring" viewBox="0 0 24 24" width="24" height="24" aria-hidden="true"><circle class="tk" cx="12" cy="12" '
            'r="9" pathLength="100"/><circle class="pg" cx="12" cy="12" r="9" pathLength="100" stroke-dasharray="62 100"/></svg>')
    rows = [
        row(ic("mic"), tr("Whisper small", rtl), tr("466 MB · In use", rtl),
            f'<span class="end use" role="img" aria-label="{tr("In use", rtl)}">{ic("check", "")}</span>'),
        row(ic("mic"), tr("Whisper medium", rtl), tr("1.5 GB · Downloading, 62 %", rtl), f'<span class="end">{ring}</span>'),
        row(ic("pen"), tr("Arabic handwriting", rtl), tr("38 MB", rtl),
            f'<span class="end"><span class="get" role="button">{ic("download", "")}{tr("Get", rtl)}</span></span>'),
    ]
    return wrap(rows, platform)


def recordings(platform: str, rtl: bool) -> str:
    more = f'<span class="end" role="button" aria-label="{tr("More", rtl)}">{ic("more", "")}</span>'
    play = f'<span class="play" role="button" aria-label="{tr("Play", rtl)}">{PLAY}</span>'
    rows = [row(play, tr("Lecture 4 recording", rtl), tr("48:12 · Physics", rtl), more),
            row(play, tr("Lab notes", rtl), tr("06:40 · Biology", rtl), more)]
    return wrap(rows, platform)


def agenda(platform: str, rtl: bool) -> str:
    rows = [row(f'<span class="tm">{tr("09:00", rtl)}</span><span class="bar" aria-hidden="true"></span>',
                tr("Physics lab", rtl), tr("Room 2.14", rtl)),
            row(f'<span class="tm">{tr("11:30", rtl)}</span><span class="bar" aria-hidden="true"></span>',
                tr("Review: cell biology", rtl), tr("18 cards due", rtl))]
    return wrap(rows, platform)


def shortcuts(platform: str, rtl: bool) -> str:
    def keys(*k):
        return '<span class="keys">' + "".join(f"<kbd>{esc(x)}</kbd>" for x in k) + "</span>"
    rows = [row("", tr("New notebook", rtl), end=keys("⌘", "N")),
            row("", tr("Search", rtl), end=keys("⌘", "F")),
            row("", tr("Undo", rtl), end=keys("⌘", "Z"))]
    return wrap(rows, platform)


def handles(platform: str, rtl: bool) -> str:
    hd = f'<span class="end hd" role="button" aria-label="{tr("Reorder", rtl)}">{ic("handle", "")}</span>'
    rows = [row(ic("pen"), tr("Pen", rtl), end=hd),
            row(ic("highlighter"), tr("Highlighter", rtl), end=hd, cls="lift"),
            row(ic("eraser"), tr("Eraser", rtl), end=hd)]
    return wrap(rows, platform)


def mount(platform: str, rtl: bool) -> str:
    lead = (f'<span class="icw">{ic("folder")}<span class="pb" aria-hidden="true">'
            f'<svg viewBox="0 0 24 24">{I["people"]}</svg></span></span>')
    end = (f'<span class="end"><span class="ppl" aria-hidden="true"><i>{tr("S", rtl)}</i><i>{tr("M", rtl)}</i>'
           f'<i>{tr("+1", rtl)}</i></span></span>')
    meta = f'<span class="bdg">{tr("Shared", rtl)}</span> {tr("From Sara · 3 people", rtl)}'
    rows = [row(lead, tr("Physics group", rtl), meta, end),
            row(ic("folder"), tr("Biology", rtl), tr("12 items", rtl))]
    return wrap(rows, platform)


VARIANT_STATES = [
    ("v-sidebar", "Sidebar rows"),
    ("rest", "Folder rows"),
    ("v-model", "Model rows with size and state"),
    ("v-recording", "Recording rows"),
    ("v-agenda", "Agenda rows"),
    ("v-shortcut", "Shortcut rows"),
    ("v-drag", "Drag handles, one row lifted"),
    ("v-mount", "Mount row (proposal)"),
]

VARIANTS = {"v-sidebar": sidebar, "v-model": models, "v-recording": recordings, "v-agenda": agenda,
            "v-shortcut": shortcuts, "v-drag": handles, "v-mount": mount}


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state in VARIANTS:
        return VARIANTS[state](platform, rtl)
    return folder_list(state, platform, rtl)
