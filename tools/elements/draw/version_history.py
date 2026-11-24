# SPDX-License-Identifier: GPL-3.0-or-later
"""Version history: a timeline of versions by day, show changes, named versions and the web page's refresh."""

from ._common import classes, esc

AR = {
    "Today": "اليوم",
    "Yesterday": "أمس",
    "10:42": "١٠:٤٢",
    "09:15": "٠٩:١٥",
    "18:10": "١٨:١٠",
    "Current": "الحالية",
    "Pen strokes on page 3 · This iPad": "ضربات قلم في الصفحة ٣ · هذا iPad",
    "Before the exam": "قبل الامتحان",
    "Autosave · iPhone": "حفظ تلقائي · iPhone",
    "Synced from Mac": "مزامنة من Mac",
    "Restore this version": "استعادة هذه النسخة",
    "This is the current version.": "هذه هي النسخة الحالية.",
    "Added": "مضاف",
    "Removed": "محذوف",
    "Show changes": "إظهار التغييرات",
    "Changes on the web page": "تغييرات صفحة الويب",
    "Fetched just now · 2 added, 1 removed": "جُلبت الآن · ٢ مضاف، ١ محذوف",
    "The old text stays in Version history.": "يبقى النص القديم في سجل النسخ.",
    "Cancel": "إلغاء",
    "Replace": "استبدال",
}

TEXT = {
    False: [("", "The pendulum's period depends on its "), ("rem", "mass"), ("add", "length"), ("", " and on "), ("add", "gravity"),
            ("", ".")],
    True: [("", "يعتمد الزمن الدوري للبندول على "), ("rem", "كتلته"), ("add", "طوله"), ("", " وعلى "), ("add", "الجاذبية"), ("", ".")],
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.vh{display:grid;gap:2px;width:100%;max-width:380px}
.vh-day{font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-version-history-day);padding:8px 10px 4px;
letter-spacing:.02em}
.vh-r{position:relative;display:grid;grid-template-columns:20px minmax(0,1fr);gap:2px 10px;padding:8px 10px;cursor:pointer;
transition:background .2s ease-out,box-shadow .2s ease-out}
.vh-r::before{content:"";position:absolute;top:0;bottom:0;inset-inline-start:19px;width:2px;background:var(--e-version-history-line)}
.vh-r.first::before{top:50%}.vh-r.last::before{bottom:50%}.vh-r.first.last::before{display:none}
.vh-r::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-version-history-time);opacity:0;transition:opacity .12s;pointer-events:none}
.vh-r.hover::after{opacity:.05}.vh-r.pressed::after{opacity:.09}
.vh-r.focused{outline:2px solid var(--e-version-history-focus);outline-offset:2px}
.vh-nd{position:relative;z-index:1;align-self:center;justify-self:center;width:12px;height:12px;border-radius:999px;
background:var(--e-version-history-node-fill);box-shadow:inset 0 0 0 2px var(--e-version-history-node);grid-row:1/3}
.vh-tm{display:flex;flex-wrap:wrap;align-items:center;gap:4px 8px;font:600 var(--fs,17px)/1.3 var(--ui);color:var(--e-version-history-time);
font-variant-numeric:tabular-nums}
.vh-dt{font:400 calc(var(--fs,17px)*.8)/1.3 var(--ui);color:var(--e-version-history-detail)}
.vh-cur{font:600 calc(var(--fs,17px)*.7)/1.3 var(--ui);color:var(--e-version-history-current)}
.vh-nm{display:inline-flex;align-items:center;gap:4px;padding:1px 8px 1px 6px;border-radius:999px;font:600 calc(var(--fs,17px)*.7)/1.4 var(--ui);
background:var(--e-version-history-name-fill);color:var(--e-version-history-name);box-shadow:inset 0 0 0 1px var(--e-version-history-name-edge)}
.vh-nm svg{width:13px;height:13px;fill:none;stroke:currentColor;stroke-width:2;stroke-linejoin:round}
.vh-r.chosen{background:var(--e-version-history-chosen-fill);box-shadow:inset 0 0 0 2px var(--e-version-history-chosen-edge)}
.vh-r.chosen .vh-tm,.vh-r.chosen .vh-dt{color:var(--e-version-history-chosen-text)}
.vh-r.chosen .vh-nd{background:var(--e-version-history-chosen-edge);box-shadow:none}
.vh-ft{display:grid;gap:2px;padding:10px 10px 4px}
.vh-btn{font:600 calc(var(--fs,17px)*.94)/1.3 var(--ui);color:var(--e-version-history-restore);min-height:36px;display:flex;align-items:center}
.vh-btn.dis{color:var(--e-version-history-disabled)}
.vh-note{font:400 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-version-history-detail)}
/* Show changes on a page */
.vh-pv{display:grid;gap:10px;width:100%;max-width:380px}
.vh-pg{position:relative;padding:14px 16px;border-radius:6px;background:var(--e-version-history-page);box-shadow:inset 0 0 0 1px var(--e-version-history-page-edge);color:var(--e-version-history-ink);
font:400 calc(var(--fs,17px)*1.05)/1.6 "Bradley Hand","Segoe Print","Noto Sans Arabic",cursive;display:grid;gap:6px}
.vh-pg .ad{background:var(--e-version-history-added-fill);box-shadow:inset 0 0 0 1.5px var(--e-version-history-added-edge);border-radius:4px;padding:0 6px;
transition:opacity .3s ease-out}
.vh-pg .rm{border-radius:4px;padding:0 6px;outline:1.5px dashed var(--e-version-history-removed-edge);outline-offset:-1.5px;
background:repeating-linear-gradient(135deg,transparent 0 8px,var(--e-version-history-removed-edge) 8px 9px);color:var(--e-version-history-ink);
transition:opacity .3s ease-out}
.vh-pv.off .ad{background:none;box-shadow:none}.vh-pv.off .rm{display:none}
.vh-lg{display:flex;flex-wrap:wrap;gap:6px 16px;font:500 calc(var(--fs,17px)*.8)/1.3 var(--ui);color:var(--e-version-history-legend)}
.vh-lg span{display:inline-flex;align-items:center;gap:6px}
.vh-lg i{width:18px;height:12px;border-radius:3px}
.vh-lg .a i{background:var(--e-version-history-added-fill);box-shadow:inset 0 0 0 1.5px var(--e-version-history-added-edge)}
.vh-lg .r i{outline:1.5px dashed var(--e-version-history-removed-edge);outline-offset:-1.5px;
background:repeating-linear-gradient(135deg,transparent 0 4px,var(--e-version-history-removed-edge) 4px 5px)}
/* Words added and removed in a typed note or a web page */
.vh-tx{font:400 calc(var(--fs,17px)*.94)/1.6 var(--ui);color:var(--e-version-history-time)}
.vh-tx ins{color:var(--e-version-history-added-text);text-decoration:underline 2px;text-underline-offset:3px;font-weight:600}
.vh-tx del{color:var(--e-version-history-removed-text);text-decoration:line-through 2px}
.vh-tx ins::before,.vh-tx del::before{content:" "}
.vh-hd{font:600 calc(var(--fs,17px)*1.05)/1.3 var(--ui);color:var(--e-version-history-time)}
.vh-acts{display:flex;justify-content:flex-end;flex-wrap:wrap;gap:8px;padding-top:4px}
.vh-acts span{display:inline-flex;align-items:center;min-height:40px;padding:0 16px;border-radius:999px;font:600 calc(var(--fs,17px)*.88)/1.2 var(--ui);color:var(--e-version-history-restore)}
.vh-acts .pri{background:var(--e-version-history-primary);color:var(--e-version-history-primary-label)}
/* iOS: in a sheet (iPhone) or beside the preview (iPad); rows with 12 pt corners, buttons as capsules. */
.p-apple .vh-r{border-radius:12px}
/* Material 3: on a bottom sheet; rows as ListItems with a 12 dp selected shape (Expressive). */
.p-android .vh-r{border-radius:12px}
.p-android .vh-tm{font-size:calc(var(--fs,17px)*.94);font-weight:500}
/* HarmonyOS: on a bind sheet; rows with 16 vp corners. */
.p-harmony .vh-r{border-radius:16px}
.p-harmony .vh-tm{font-size:calc(var(--fs,17px)*.94);font-weight:500}
"""

TAG = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 3.5h12v17l-6-4.5-6 4.5z"/></svg>'

VARIANT_STATES = [
    ("selected", "Timeline, a version chosen"),
    ("changes", "Show changes on a page"),
    ("changes-text", "Show changes in a typed note"),
    ("web", "Web page: Refresh with changes (M12)"),
]


def vrow(time, detail, rtl, *, extra="", cls="", toggle=False, first=False, last=False) -> str:
    data = ' data-toggle="chosen" data-press' if toggle else ""
    chosen = "chosen" in cls.split()
    return (f'<div class="{classes("vh-r", first and "first", last and "last", cls)}" role="button" '
            f'aria-pressed="{str(chosen).lower()}"{data}><span class="vh-nd"></span>'
            f'<span class="vh-tm">{tr(time, rtl)}{extra}</span><span class="vh-dt">{tr(detail, rtl)}</span></div>')


def timeline(platform: str, rtl: bool, state: str) -> str:
    cur = f'<span class="vh-cur">{tr("Current", rtl)}</span>'
    name = f'<span class="vh-nm">{TAG}{tr("Before the exam", rtl)}</span>'
    second = classes(state in ("hover", "pressed", "focused") and state, state == "selected" and "chosen")
    first = "chosen" if state == "disabled" else ""
    rows = (f'<div class="vh-day">{tr("Today", rtl)}</div>'
            + vrow("10:42", "Pen strokes on page 3 · This iPad", rtl, extra=cur, cls=first, first=True)
            + vrow("09:15", "Autosave · iPhone", rtl, extra=name, cls=second, toggle=state == "rest", last=True)
            + f'<div class="vh-day">{tr("Yesterday", rtl)}</div>'
            + vrow("18:10", "Synced from Mac", rtl, first=True, last=True))
    foot = ""
    if state == "selected":
        foot = f'<div class="vh-ft"><span class="vh-btn" role="button">{tr("Restore this version", rtl)}</span></div>'
    elif state == "disabled":
        foot = (f'<div class="vh-ft"><span class="vh-btn dis" role="button" aria-disabled="true">{tr("Restore this version", rtl)}</span>'
                f'<span class="vh-note">{tr("This is the current version.", rtl)}</span></div>')
    return f'<div class="vh p-{platform}" role="list">{rows}{foot}</div>'


def words(rtl: bool) -> str:
    out = []
    for kind, w in TEXT[rtl]:
        if kind == "add":
            out.append(f"<ins>{esc(w)}</ins>")
        elif kind == "rem":
            out.append(f"<del>{esc(w)}</del>")
        else:
            out.append(esc(w))
    return "".join(out)


def legend(rtl: bool) -> str:
    return (f'<div class="vh-lg"><span class="a"><i></i>{tr("Added", rtl)}</span>'
            f'<span class="r"><i></i>{tr("Removed", rtl)}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = platform
    if state == "changes":
        a, b = ("T = 2π√(L/g)", "m = 0.2 kg") if not rtl else ("ز = ٢π√(ل/ج)", "ك = ٠٫٢ كغ")
        c = "L = 0.8 m" if not rtl else "ل = ٠٫٨ م"
        return (f'<div class="vh-pv p-{p}"><div class="vh-pg"><span>{esc(a)}</span>'
                f'<span><span class="rm">{esc(b)}</span></span><span><span class="ad">{esc(c)}</span></span></div>{legend(rtl)}</div>')
    if state == "changes-text":
        return (f'<div class="vh-pv p-{p}"><div class="vh-tx">{words(rtl)}</div>'
                f'<div class="vh-lg"><span class="vh-tx"><ins>{tr("Added", rtl)}</ins></span>'
                f'<span class="vh-tx"><del>{tr("Removed", rtl)}</del></span></div></div>')
    if state == "web":
        return (f'<div class="vh-pv p-{p}"><div class="vh-hd">{tr("Changes on the web page", rtl)}</div>'
                f'<div class="vh-dt">{tr("Fetched just now · 2 added, 1 removed", rtl)}</div>'
                f'<div class="vh-tx">{words(rtl)}</div><div class="vh-note">{tr("The old text stays in Version history.", rtl)}</div>'
                f'<div class="vh-acts"><span role="button">{tr("Cancel", rtl)}</span>'
                f'<span class="pri" role="button">{tr("Replace", rtl)}</span></div></div>')
    return timeline(p, rtl, state)
