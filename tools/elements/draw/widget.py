# SPDX-License-Identifier: GPL-3.0-or-later
"""Widget: home screen and lock screen widgets (Quick note, Quick capture, Today, Recent, Flashcards due, Pinned)."""

from ._common import classes, esc

AR = {
    "Quick note": "ملاحظة سريعة",
    "Quick capture": "التقاط سريع",
    "Write": "اكتب",
    "Type": "اطبع",
    "Photo": "صورة",
    "Goes to the Inbox": "تُحفظ في صندوق الوارد",
    "Today": "اليوم",
    "Mon 9 Nov · 1 overdue": "الاثنين ٩ نوفمبر · ١ متأخرة",
    "Hand in lab report": "تسليم تقرير المختبر",
    "Revise cell biology flashcards": "مراجعة بطاقات علم الخلية",
    "14:00 Group meeting": "١٤:٠٠ اجتماع المجموعة",
    "14:00": "١٤:٠٠", "16:00": "١٦:٠٠", "Overdue": "متأخرة",
    "Group meeting": "اجتماع المجموعة",
    "calendar": "التقويم",
    "Biology · reminder": "الأحياء · تذكير",
    "Physics 2 · overdue": "الفيزياء ٢ · متأخرة",
    "Recent": "الأخيرة",
    "Physics lab": "مختبر الفيزياء",
    "Page 3 · 08:58": "الصفحة ٣ · ٠٨:٥٨",
    "Page 12 · yesterday": "الصفحة ١٢ · أمس",
    "Edited 08:40": "عُدّل ٠٨:٤٠",
    "Flashcards due": "بطاقات مستحقة",
    "34": "٣٤",
    "cards waiting": "بطاقة في الانتظار",
    "Pinned": "مثبّتة",
    "Lab packing list": "قائمة تجهيز المختبر",
    "Lab coat": "معطف المختبر",
    "Safety goggles": "نظارات الأمان",
    "Open Inkstead to see today.": "افتح Inkstead لترى يومك.",
    "Nothing due today.": "لا شيء مستحق اليوم.",
    "Encrypted": "مشفّرة",
    "Unlock it in Inkstead to see it.": "افتحها في Inkstead لتراها.",
    "Can't reach your library": "تعذّر الوصول إلى مكتبتك",
    "Open Inkstead to look.": "افتح Inkstead لتتحقق.",
    "4 tasks · Group meeting 14:00": "٤ مهام · اجتماع المجموعة ١٤:٠٠",
    "Lock screen shortcut": "اختصار شاشة القفل",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PATHS = {
    # The Inkstead mark as the canvas draws it in widget headers (scaled to 24 by 24).
    "mark": "M6.4 19.2v-7.6a5.6 5.6 0 0 1 11.2 0v7.6z M10.4 19.2v-4.8a1.6 1.6 0 0 1 3.2 0v4.8",
    "pen": "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3",
    "lock": "M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5",
    "offline": "M7 18.5h10.5 M17.8 10.6A6 6 0 0 0 8.1 7.3 M6.2 12.1A3.3 3.3 0 0 0 7 18.5 M4 4l16 16",
    "notebook": "M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17 M12 8h3.5",
    "pdf": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 13h1.5a1.25 1.25 0 0 1 0 2.5H9V13v5",
    "note": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 12h6 M9 15h6 M9 18h3",
    # Not in design/icons, drawn here as 24 by 24 line icons (the canvas paths): keyboard, camera, done.
    "keyboard": "M3 6h18v12H3z M7 10h.01 M11 10h.01 M15 10h.01 M7 14h10",
    "camera": "M4 8h3.2l1.8-3h6l1.8 3H20v11H4z M12 10.5a3.2 3.2 0 1 0 0 6.4a3.2 3.2 0 1 0 0-6.4z",
    "done": "M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18z M8 12.5l2.8 2.8 5.7-5.8",
    # Not in design/icons: flashcards (two stacked cards) and a calendar day.
    "cards": "M7 7.5h11.5v12H7z M4.5 16.5V4.5H15",
    "calendar": "M4.5 6h15v14h-15z M4.5 10h15 M8.5 3.5v4 M15.5 3.5v4",
}


def ic(name: str, cls: str = "ic") -> str:
    return f'<svg class="{cls}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.wgw{display:flex;flex-wrap:wrap;gap:12px;width:100%;max-width:400px;font-size:var(--fs,15px);line-height:1.3}
.wg{position:relative;display:flex;flex-direction:column;gap:6px;min-width:0;overflow:hidden;padding:var(--pad);
border-radius:var(--r);background:var(--e-widget-fill);color:var(--e-widget-text);box-shadow:0 2px 10px rgba(0,0,0,.12)}
.wg svg.ic{flex:none;width:1.1em;height:1.1em;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.wg .wh{display:flex;align-items:center;gap:6px;font-size:.84em;font-weight:600;color:var(--e-widget-title)}
.wg .wh .ic{color:var(--e-widget-icon)}
.wg .wt{font-weight:600;color:var(--e-widget-text);overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.wg .wm{font-size:.84em;color:var(--e-widget-meta);overflow:hidden;text-overflow:ellipsis}
.wg .tl{display:flex;align-items:center;gap:8px;min-width:0;font-size:.92em}
.wg .tl span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.wg .tl i{flex:none;width:12px;height:12px;border-radius:50%;box-shadow:inset 0 0 0 1.5px var(--e-widget-task-mark)}
.wg .tl.late{color:var(--e-widget-overdue)}.wg .tl.late i{box-shadow:inset 0 0 0 1.5px var(--e-widget-overdue)}
.wg .big{font-size:2.3em;font-weight:600;line-height:1;color:var(--e-widget-text);font-variant-numeric:tabular-nums}
.wg .row{display:flex;align-items:center;gap:10px;min-height:40px;min-width:0}
.wg .row .ic{color:var(--e-widget-meta)}
.wg .row b{display:block;font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.wg .row .tm{flex:none;min-width:3em;font-size:.84em;font-weight:600;color:var(--e-widget-meta);font-variant-numeric:tabular-nums}
.wg .row .tx{display:grid;min-width:0}
.wg .row small{font-size:.84em;color:var(--e-widget-meta)}
.wg .row.late,.wg .row.late .tm{color:var(--e-widget-overdue)}
.wg .msg{flex:1;display:grid;place-items:center;align-content:center;text-align:center;gap:6px;font-size:.9em;color:var(--e-widget-meta)}
.wg .msg .ic{width:1.5em;height:1.5em}
.wg .acts{display:flex;gap:8px;margin-top:auto}
.wg .bt{position:relative;flex:1;display:inline-flex;align-items:center;justify-content:center;gap:6px;min-width:0;min-height:var(--bh);
padding:0 10px;border-radius:var(--br);font-weight:600;font-size:.92em;white-space:nowrap;background:var(--e-widget-button-2);
color:var(--e-widget-button-2-label);box-shadow:inset 0 0 0 1px var(--e-widget-button-2-edge);transition:transform .15s ease-out}
.wg .bt.pri{background:var(--e-widget-button);color:var(--e-widget-button-label);box-shadow:none}
.wg .bt::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0}
.wg .bt.pressed{transform:scale(.95)}.wg .bt.pressed::after{opacity:.14}
.wg .bt.focused{outline:2px solid var(--e-widget-focus);outline-offset:2px}
.wg .bt.ico{flex:0 0 auto;width:var(--bh);padding:0}
.wg{transition:transform .35s var(--spring),box-shadow .35s var(--spring)}
.wg.zoom{transform:scale(1.06);box-shadow:0 10px 28px rgba(0,0,0,.22)}
.wg.sq{width:var(--sq);height:var(--sq)}
.wg.md{width:100%;max-width:calc(var(--sq) * 2 + 12px)}
.wg.wide{width:100%}
.wgw.two{display:grid;grid-template-columns:repeat(auto-fill,minmax(140px,1fr));max-width:calc(var(--sq) * 2 + 12px)}
.wgw.two .wg.sq{width:auto;height:auto;aspect-ratio:1}
.wgw .pair{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px;width:100%;max-width:calc(var(--sq) * 2 + 12px)}
.wgw .pair .wg.sq{width:auto;height:auto;min-height:130px}
/* Lock screen: the system renders these in its vibrant look over the wallpaper; drawn here in stand-ins. */
.wgl{display:flex;flex-wrap:wrap;align-items:center;gap:10px;font-size:var(--fs,15px)}
.wgl .acc{display:grid;place-items:center;align-content:center;color:var(--e-widget-accessory-content);background:var(--e-widget-accessory)}
.wgl .acc svg.ic{width:24px;height:24px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.wgl .circ{width:72px;height:72px;border-radius:50%;line-height:1}
.wgl .circ b{font-size:.9em}
.wgl .rect{width:160px;min-height:72px;border-radius:16px;justify-items:start;padding:8px 12px;font-weight:600;gap:2px}
.wgl .rect span{font-weight:400;font-size:.84em}
.wgl .cap{flex-basis:100%;font-size:12px;color:var(--c-on-surface-muted)}
/* iPad and iPhone: WidgetKit, small 158 pt square and medium 338 by 158, 22 pt corners (the system's mask), 16 pt margins.
   Capsule buttons; on iOS 26 the system may show widgets tinted or clear (Liquid Glass): the mark and Write are the accented group. */
.wgw.p-apple{--sq:158px}
.wgw.p-apple .wg{--r:22px;--pad:14px;--bh:36px;--br:999px}
/* Android: Glance, wide 4 by 2 cells, the launcher's widget radius (up to 28 dp), 16 dp padding, 48 dp round icon buttons.
   Our tokens through GlanceTheme, never Material You dynamic color. */
.wgw.p-android{--sq:170px}
.wgw.p-android .wg{--r:24px;--pad:16px;--bh:48px;--br:999px}
.wgw.p-android .wg .wh{font-size:.92em;font-weight:500}
/* HarmonyOS: service widget (form card), 2 by 4 and 2 by 2, 24 vp corners as the canvas draws them (sizes not yet confirmed), 12 vp padding. */
.wgw.p-harmony{--sq:164px}
.wgw.p-harmony .wg{--r:24px;--pad:12px 14px;--bh:40px;--br:999px}
.wgw.p-harmony .wg .bt{font-weight:500}
"""


def head(icon: str, title: str, rtl: bool) -> str:
    return f'<div class="wh">{ic(icon)}<span>{ar(title, rtl)}</span></div>'


def btn(label: str, icon: str, rtl: bool, pri: bool = False, mod: str = "", only_icon: bool = False, press: bool = False) -> str:
    cls = classes("bt", pri and "pri", only_icon and "ico", mod)
    attrs = f' aria-label="{ar(label, rtl)}"' if only_icon else ""
    attrs += ' data-press' if press else ""
    text = "" if only_icon else ar(label, rtl)
    return f'<span class="{cls}" role="button"{attrs}>{ic(icon)}{text}</span>'


def quick_note(platform: str, rtl: bool, mod: str = "") -> str:
    if platform == "apple":
        return (f'<div class="wg sq" data-toggle="zoom">{head("mark", "Quick note", rtl)}'
                f'<div class="acts" style="flex-direction:column;gap:6px">{btn("Write", "pen", rtl, True, mod, press=True)}'
                f'{btn("Type", "keyboard", rtl)}</div></div>')
    return (f'<div class="wg wide" data-toggle="zoom">{head("mark", "Quick note", rtl)}<span class="wm">{ar("Goes to the Inbox", rtl)}</span>'
            f'<div class="acts">{btn("Write", "pen", rtl, True, mod, only_icon=True, press=True)}'
            f'{btn("Type", "keyboard", rtl, only_icon=True)}{btn("Photo", "camera", rtl, only_icon=True)}</div></div>')


def today(platform: str, rtl: bool) -> str:
    if platform == "apple":
        return (f'<div class="wg sq" role="button" aria-label="{ar("Today", rtl)}">{head("mark", "Today", rtl)}'
                f'<span class="wm">{ar("Mon 9 Nov · 1 overdue", rtl)}</span>'
                f'<span class="tl late"><i></i><span>{ar("Hand in lab report", rtl)}</span></span>'
                f'<span class="tl"><i></i><span>{ar("Revise cell biology flashcards", rtl)}</span></span>'
                f'<span class="wm">{ar("14:00 Group meeting", rtl)}</span></div>')
    rows = [("14:00", "Group meeting", "calendar", ""), ("16:00", "Revise cell biology flashcards", "Biology · reminder", ""),
            ("Overdue", "Hand in lab report", "Physics 2 · overdue", "late")]
    body = "".join(f'<div class="{classes("row", c)}"><span class="tm">{ar(t, rtl)}</span><span class="tx"><b>{ar(n, rtl)}</b>'
                   f'<small>{ar(m, rtl)}</small></span></div>' for t, n, m, c in rows)
    return f'<div class="wg wide" role="button" aria-label="{ar("Today", rtl)}">{head("mark", "Today", rtl)}{body}</div>'


def capture(platform: str, rtl: bool) -> str:
    only = platform != "apple"
    acts = (btn("Write", "pen", rtl, only_icon=only) + btn("Type", "keyboard", rtl, only_icon=only)
            + btn("Photo", "camera", rtl, only_icon=only))
    return f'<div class="wg md">{head("mark", "Quick capture", rtl)}<div class="acts">{acts}</div></div>'


def recent(rtl: bool) -> str:
    rows = [("notebook", "Physics lab", "Page 3 · 08:58"), ("pdf", "Lecture 4.pdf", "Page 12 · yesterday"),
            ("note", "Summary.md", "Edited 08:40")]
    body = "".join(f'<div class="row" role="button">{ic(i)}<span class="tx"><b>{ar(n, rtl)}</b><small>{ar(m, rtl)}</small></span></div>'
                   for i, n, m in rows)
    return f'<div class="wg md">{head("mark", "Recent", rtl)}{body}</div>'


def more(rtl: bool) -> str:
    cards = (f'<div class="wg sq" role="button">{head("mark", "Flashcards due", rtl)}<span class="big">{ar("34", rtl)}</span>'
             f'<span class="wm">{ar("cards waiting", rtl)}</span></div>')
    pinned = (f'<div class="wg sq" role="button">{head("mark", "Pinned", rtl)}<span class="wt">{ar("Lab packing list", rtl)}</span>'
              f'<span class="tl"><i></i><span>{ar("Lab coat", rtl)}</span></span>'
              f'<span class="tl"><i></i><span>{ar("Safety goggles", rtl)}</span></span></div>')
    return recent(rtl) + f'<div class="pair">{cards}{pinned}</div>'


def empty(rtl: bool) -> str:
    items = [("Today", "lock", "Open Inkstead to see today.", ""), ("Today", "done", "Nothing due today.", ""),
             ("Pinned", "lock", "Encrypted", "Unlock it in Inkstead to see it."),
             ("Recent", "offline", "Can't reach your library", "Open Inkstead to look.")]
    out = []
    for title, icon, line, sub in items:
        msg = f'<span class="wt">{ar(line, rtl)}</span><span>{ar(sub, rtl)}</span>' if sub else f'<span>{ar(line, rtl)}</span>'
        out.append(f'<div class="wg sq" role="button">{head("mark", title, rtl)}<span class="msg">{ic(icon)}{msg}</span></div>')
    return "".join(out)


def lock(platform: str, rtl: bool) -> str:
    if platform == "apple":
        return (f'<div class="wgl"><span class="acc circ" role="button" aria-label="{ar("Quick note", rtl)}">{ic("pen")}</span>'
                f'<span class="acc rect" role="button">{ar("Today", rtl)}<span>{ar("4 tasks · Group meeting 14:00", rtl)}</span></span>'
                f'<span class="acc circ" role="button" aria-label="{ar("Flashcards due", rtl)}">{ic("cards")}<b>{ar("34", rtl)}</b></span></div>')
    return (f'<div class="wgl"><span class="acc circ" role="button" aria-label="{ar("Quick note", rtl)}">{ic("pen")}</span>'
            f'<span class="cap">{ar("Lock screen shortcut", rtl)}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    wrap = f"wgw p-{platform}"
    mod = {"pressed": "pressed", "focused": "focused"}.get(state, "")
    if state == "capture":
        return f'<div class="{wrap}">{capture(platform, rtl)}</div>'
    if state == "more":
        return f'<div class="{wrap}">{more(rtl)}</div>'
    if state == "empty":
        return f'<div class="{wrap} two">{empty(rtl)}</div>'
    if state == "lock":
        return f'<div class="{wrap}">{lock(platform, rtl)}</div>'
    two = " two" if platform == "apple" else ""
    return f'<div class="{wrap}{two}">{quick_note(platform, rtl, mod)}{today(platform, rtl)}</div>'
