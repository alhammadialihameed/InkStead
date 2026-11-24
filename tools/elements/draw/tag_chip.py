# SPDX-License-Identifier: GPL-3.0-or-later
"""Tag and filter chip: a tag on a note, or a filter that turns on and off at once."""

from ._common import classes, esc

AR = {
    "homework": "واجبات",
    "chemistry": "الكيمياء",
    "exam": "امتحان",
    "Remove chemistry": "إزالة الكيمياء",
    "Speaker 1": "المتحدث 1",
    "Speaker 2": "المتحدث 2",
    "Fri 6 Nov": "الجمعة 6 نوفمبر",
    "+chem": "+كيمياء",
    "@lab": "@المختبر",
    # Alternatives for one handwritten word, in the handwriting's own language.
    "their": "كتب",
    "there": "كتاب",
    "they’re": "كاتب",
    "Tags": "الوسوم",
    "New": "جديد",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.tc-row{display:flex;flex-wrap:wrap;gap:8px;align-items:center}
.tc{position:relative;display:inline-flex;align-items:center;gap:6px;min-height:calc(var(--fs,17px)*1.88);
padding:0 12px;font:500 calc(var(--fs,17px)*.82)/1.2 var(--ui);white-space:nowrap;cursor:pointer;
background:var(--e-tag-chip-fill);color:var(--e-tag-chip-label);box-shadow:inset 0 0 0 1px var(--e-tag-chip-edge);
transition:background .12s ease-out,box-shadow .12s ease-out,transform .12s ease-out}
.tc::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0;transition:opacity .12s}
.tc svg{width:calc(var(--fs,17px)*.94);height:calc(var(--fs,17px)*.94);flex:none;fill:none;stroke:currentColor;
stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.tc .ck{display:none;color:var(--e-tag-chip-check);stroke-width:2.4}
.tc .x{color:var(--e-tag-chip-clear);margin-inline-end:-4px}
.tc .n{color:var(--e-tag-chip-meta);font-variant-numeric:tabular-nums}
.tc.sel{background:var(--e-tag-chip-selected-fill);color:var(--e-tag-chip-selected-label);
box-shadow:inset 0 0 0 1.5px var(--e-tag-chip-selected-edge)}
.tc.sel .ck{display:block}
.tc.sel .x,.tc.sel .n{color:var(--e-tag-chip-selected-label)}
.tc.hover::after{opacity:.08}.tc.pressed::after{opacity:.12}
.tc.focused{outline:2px solid var(--e-tag-chip-focus);outline-offset:2px}
.tc.dis{cursor:default;color:var(--e-tag-chip-disabled-label);box-shadow:inset 0 0 0 1px var(--e-tag-chip-disabled-edge)}
.tc.dis.sel{background:var(--e-tag-chip-disabled-fill)}
.tc.dis .ck{color:var(--e-tag-chip-disabled-label)}
.tc-new{display:inline-flex;align-items:center;min-height:calc(var(--fs,17px)*1.2);padding:0 8px;border-radius:999px;
font:600 calc(var(--fs,17px)*.7)/1 var(--ui);background:var(--e-tag-chip-new-fill);color:var(--e-tag-chip-new-label)}
.tc-lbl{font:600 calc(var(--fs,17px)*.88)/1.3 var(--ui);color:var(--e-tag-chip-label);display:inline-flex;gap:8px;align-items:center}
/* iOS: capsule, 32 pt, 15 pt label; pressing scales to 0.97 (our own ToggleStyle). */
.tc.p-apple{border-radius:999px;font-size:calc(var(--fs,17px)*.88);font-weight:400}
.tc.p-apple.pressed{transform:scale(.97)}.tc.p-apple.pressed::after{opacity:.06}
/* Material 3 FilterChip: 32 dp, 8 dp corners, 14 sp medium; selected shows the leading check, 8 dp before it. */
.tc.p-android{border-radius:8px;padding:0 16px}
.tc.p-android.sel{padding-inline-start:8px}
.tc.p-android .ck{width:calc(var(--fs,17px)*1.06);height:calc(var(--fs,17px)*1.06)}
/* HarmonyOS Design chip: capsule 32 vp, 14 fp; press darkens (the platform's press effect). */
.tc.p-harmony{border-radius:999px;padding:0 14px}
"""

CHECK = '<svg class="ck" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
CLOSE = '<svg class="x" viewBox="0 0 24 24" aria-hidden="true"><path d="M7 7l10 10M17 7L7 17"/></svg>'
PERSON = ('<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="8.5" r="3.5"/>'
          '<path d="M5 19.5c1.2-3.6 3.8-5.5 7-5.5s5.8 1.9 7 5.5"/></svg>')
CAL = ('<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="4.5" y="6" width="15" height="13.5" rx="2.5"/>'
       '<path d="M4.5 10.5h15M8.5 4v4M15.5 4v4"/></svg>')

VARIANT_STATES = [
    ("rest", "Tag"),
    ("selected", "Selected filter"),
    ("v-clear", "With clear (×)"),
    ("v-speaker", "Speaker chip"),
    ("v-parsed", "Parsed chips"),
    ("v-alt", "Alternative words"),
    ("v-new", "“New” chip"),
]


def chip(label: str, platform: str, *, sel=False, dis=False, extra="", lead="", toggle=False, cls="") -> str:
    aria = f'role="button" aria-pressed="{str(sel).lower()}"' + (' aria-disabled="true"' if dis else "")
    data = ' data-toggle="sel" data-press' if toggle else ""
    return (f'<span class="{classes("tc", f"p-{platform}", sel and "sel", dis and "dis", cls)}" {aria}{data}>'
            f'{CHECK}{lead}<span>{label}</span>{extra}</span>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = platform
    if state == "v-clear":
        x = f'<span role="button" aria-label="{tr("Remove chemistry", rtl)}">{CLOSE}</span>'
        return f'<div class="tc-row">{chip(tr("chemistry", rtl), p, extra=x)}{chip(tr("exam", rtl), p, extra=x)}</div>'
    if state == "v-speaker":
        return (f'<div class="tc-row">{chip(tr("Speaker 1", rtl), p, sel=True, lead=PERSON, extra="<span class=n>12</span>")}'
                f'{chip(tr("Speaker 2", rtl), p, lead=PERSON, extra="<span class=n>7</span>")}</div>')
    if state == "v-parsed":
        return (f'<div class="tc-row">{chip(tr("Fri 6 Nov", rtl), p, lead=CAL)}{chip(tr("+chem", rtl), p)}'
                f'{chip(tr("@lab", rtl), p)}</div>')
    if state == "v-alt":
        return (f'<div class="tc-row">{chip(tr("their", rtl), p)}{chip(tr("there", rtl), p, sel=True)}'
                f'{chip(tr("they’re", rtl), p)}</div>')
    if state == "v-new":
        return f'<div class="tc-row"><span class="tc-lbl">{tr("Tags", rtl)}<span class="tc-new">{tr("New", rtl)}</span></span></div>'
    sel = state in ("selected", "selected-disabled")
    dis = state in ("disabled", "selected-disabled")
    first = chip(tr("homework", rtl), p, sel=sel, dis=dis, toggle=True,
                 cls=classes(state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused"))
    rest = "".join(chip(tr(w, rtl), p, dis=dis) for w in ("chemistry", "exam"))
    return f'<div class="tc-row">{first}{rest}</div>'
