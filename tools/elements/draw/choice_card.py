# SPDX-License-Identifier: GPL-3.0-or-later
"""Choice card: one of a few large choices, each a card with a title and a line."""

from ._common import classes, esc

AR = {
    "On this device": "على هذا الجهاز",
    "Your notes stay here. You can sync later.": "تبقى ملاحظاتك هنا. يمكنك المزامنة لاحقًا.",
    "Your cloud drive": "خدمة التخزين السحابي",
    "iCloud Drive, Google Drive, OneDrive or Dropbox.": "iCloud Drive أو Google Drive أو OneDrive أو Dropbox.",
    "A folder you choose": "مجلد تختاره",
    "Any folder, also on a USB drive.": "أي مجلد، حتى على قرص USB.",
    "Recommended": "موصى به",
    "Inkstead Sync": "مزامنة Inkstead",
    "Not available yet": "غير متاحة بعد",
    "End-to-end encrypted, from us.": "مشفرة من طرف إلى طرف، منا.",
    "Light": "فاتح",
    "Dark": "داكن",
    "Paper": "ورقي",
    "Left hand": "اليد اليسرى",
    "Right hand": "اليد اليمنى",
    "Suggested": "مقترح",
    "PDF": "PDF",
    "Keeps the look. Opens anywhere.": "يحتفظ بالشكل. يفتح في أي مكان.",
    "Inkstead notebook": "دفتر Inkstead",
    "Keeps ink you can edit.": "يحتفظ بحبر يمكنك تعديله.",
    "As a note": "كملاحظة",
    "Clean text you can search and write in.": "نص نظيف يمكنك البحث فيه والكتابة عليه.",
    "As a PDF": "كملف PDF",
    "Keeps the look of the page.": "يحتفظ بشكل الصفحة.",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.cc-set{display:grid;gap:10px;width:100%;max-width:380px}
.cc-set.cols{grid-template-columns:repeat(auto-fit,minmax(150px,1fr));max-width:420px}
.cc{position:relative;display:flex;align-items:flex-start;gap:12px;padding:14px 16px;cursor:pointer;
background:var(--e-choice-card-fill);box-shadow:inset 0 0 0 1px var(--e-choice-card-edge);
transition:background .2s ease-out,box-shadow .2s ease-out,transform .12s ease-out}
.cc::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-choice-card-title);opacity:0;transition:opacity .12s;pointer-events:none}
.cc .tx{flex:1;min-width:0;display:grid;gap:3px}
.cc .tt{font:600 calc(var(--fs,17px))/1.3 var(--ui);color:var(--e-choice-card-title);display:flex;flex-wrap:wrap;gap:6px 8px;align-items:center}
.cc .ln{font:400 calc(var(--fs,17px)*.82)/1.35 var(--ui);color:var(--e-choice-card-text)}
.cc .badge{display:inline-flex;align-items:center;padding:2px 8px;border-radius:999px;font:600 calc(var(--fs,17px)*.7)/1.3 var(--ui);
background:var(--e-choice-card-badge-fill);color:var(--e-choice-card-badge-label)}
.cc .pill{display:inline-flex;align-items:center;padding:2px 8px;border-radius:999px;font:600 calc(var(--fs,17px)*.7)/1.3 var(--ui);
background:var(--e-choice-card-pill-fill);color:var(--e-choice-card-pill-label)}
.cc .mk{flex:none;width:calc(var(--fs,17px)*1.3);height:calc(var(--fs,17px)*1.3);border-radius:999px;display:grid;place-items:center;
box-shadow:inset 0 0 0 1.5px var(--e-choice-card-mark);margin-top:1px;transition:background .2s,box-shadow .2s}
.cc .mk svg{width:70%;height:70%;fill:none;stroke:var(--e-choice-card-mark-check);stroke-width:3;stroke-linecap:round;stroke-linejoin:round;opacity:0;display:none}
.cc .mk i{display:block;width:50%;height:50%;border-radius:999px;background:var(--e-choice-card-selected-mark);transform:scale(0);transition:transform .2s var(--spring)}
.cc .pv{display:block;width:100%;aspect-ratio:4/3;border-radius:8px;margin-bottom:6px;background-color:var(--e-choice-card-preview-page);
box-shadow:inset 0 0 0 1px var(--e-choice-card-edge);
background-image:repeating-linear-gradient(to bottom,transparent 0 9px,var(--e-choice-card-preview-line) 9px 10px);background-position:0 12px}
.cc .gl{display:block;width:44px;height:44px;margin-bottom:6px;color:var(--e-choice-card-title)}
.cc .gl svg{width:100%;height:100%;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.cc.stack{flex-direction:column;gap:6px}
.cc.stack .mk{position:absolute;top:10px;inset-inline-end:10px}
.cc.sel{background:var(--e-choice-card-selected-fill);box-shadow:inset 0 0 0 2px var(--e-choice-card-selected-edge)}
.cc.sel .tt,.cc.sel .ln{color:var(--e-choice-card-selected-title)}
.cc.sel .mk{box-shadow:inset 0 0 0 1.5px var(--e-choice-card-selected-mark)}
.cc.sel .mk i{transform:scale(1)}
.cc.hover::after{opacity:.05}.cc.pressed::after{opacity:.09}
.cc.focused{outline:2px solid var(--e-choice-card-focus);outline-offset:2px}
.cc.dis{cursor:default;box-shadow:inset 0 0 0 1px var(--e-choice-card-disabled)}
.cc.dis .mk{box-shadow:inset 0 0 0 1.5px var(--e-choice-card-disabled)}
/* iOS: 16 pt corners, the choice as a filled check circle at the trailing end (iOS has no radio button). */
.cc.p-apple{border-radius:16px}
.cc.p-apple .mk{order:2;margin-inline-start:auto}
.cc.p-apple .mk i{display:none}.cc.p-apple .mk svg{display:block}
.cc.p-apple.sel .mk{background:var(--e-choice-card-selected-mark)}
.cc.p-apple.sel .mk svg{opacity:1}
.cc.p-apple.pressed{transform:scale(.98)}
/* Material 3: 12 dp corners (medium shape), RadioButton at the leading edge, ripple state layer. */
.cc.p-android{border-radius:12px}
/* HarmonyOS: 16 vp corners, Radio at the trailing end as in HarmonyOS Design lists. */
.cc.p-harmony{border-radius:16px}
.cc.p-harmony .mk{order:2;margin-inline-start:auto}
"""

CHECK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 12.5l4 4L18 8.5"/></svg>'
HAND_L = ('<svg viewBox="0 0 48 48" aria-hidden="true"><path d="M30 40c-6 0-11-4-12-10l-3-10c-.5-1.8 1.8-2.8 2.8-1.2L21 24V10'
          'c0-2 3-2 3 0v11-13c0-2 3-2 3 0v13-11c0-2 3-2 3 0v12-8c0-2 3-2 3 0v13c0 7-3 14-6 14z"/>'
          '<path d="M8 8l10 10" stroke-width="2.5"/></svg>')
DOC = ('<svg viewBox="0 0 48 48" aria-hidden="true"><path d="M13 6h15l9 9v27H13z"/><path d="M28 6v9h9M18 26h12M18 32h12"/></svg>')
NOTE = ('<svg viewBox="0 0 48 48" aria-hidden="true"><rect x="10" y="6" width="28" height="36" rx="4"/>'
        '<path d="M16 16h16M16 23h16M16 30h10"/></svg>')

VARIANT_STATES = [
    ("v-radio", "Radio cards, with Recommended"),
    ("v-theme", "Theme cards"),
    ("v-hand", "Hand cards"),
    ("v-format", "Export format cards"),
    ("v-webpage", "Web page: as a note or as a PDF (M12)"),
]


def card(title: str, line: str, platform: str, *, sel=False, dis=False, cls="", extra="", top="", toggle=False,
         stack=False) -> str:
    aria = f'role="radio" aria-checked="{str(sel).lower()}"' + (' aria-disabled="true"' if dis else "")
    data = ' data-toggle="sel" data-press' if toggle else ""
    ln = f'<span class="ln">{line}</span>' if line else ""
    return (f'<div class="{classes("cc", f"p-{platform}", sel and "sel", dis and "dis", stack and "stack", cls)}" {aria}{data}>'
            f'<span class="mk">{CHECK}<i></i></span><span class="tx">{top}<span class="tt">{title}{extra}</span>{ln}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = platform
    if state == "v-theme":
        cards = "".join(card(tr(n, rtl), "", p, sel=i == 0, stack=True, top='<span class="pv"></span>')
                        for i, n in enumerate(("Light", "Dark", "Paper")))
        return f'<div class="cc-set cols" role="radiogroup">{cards}</div>'
    if state == "v-hand":
        badge = f'<span class="badge">{tr("Suggested", rtl)}</span>'
        flip = ' style="transform:scaleX(-1)"'
        return (f'<div class="cc-set cols" role="radiogroup">'
                f'{card(tr("Left hand", rtl), "", p, stack=True, top=f"<span class=gl>{HAND_L}</span>")}'
                f'{card(tr("Right hand", rtl), "", p, sel=True, stack=True, extra=badge, top=f"<span class=gl{flip}>{HAND_L}</span>")}</div>')
    if state == "v-format":
        return (f'<div class="cc-set" role="radiogroup">'
                f'{card(tr("PDF", rtl), tr("Keeps the look. Opens anywhere.", rtl), p, sel=True)}'
                f'{card(tr("Inkstead notebook", rtl), tr("Keeps ink you can edit.", rtl), p)}</div>')
    if state == "v-webpage":
        return (f'<div class="cc-set cols" role="radiogroup">'
                f'{card(tr("As a note", rtl), tr("Clean text you can search and write in.", rtl), p, sel=True, stack=True, top=f"<span class=gl>{NOTE}</span>")}'
                f'{card(tr("As a PDF", rtl), tr("Keeps the look of the page.", rtl), p, stack=True, top=f"<span class=gl>{DOC}</span>")}</div>')
    if state == "disabled":
        pill = f'<span class="pill">{tr("Not available yet", rtl)}</span>'
        return (f'<div class="cc-set" role="radiogroup">'
                f'{card(tr("Inkstead Sync", rtl), tr("End-to-end encrypted, from us.", rtl), p, dis=True, extra=pill)}</div>')
    badge = f'<span class="badge">{tr("Recommended", rtl)}</span>'
    if state == "v-radio":
        return (f'<div class="cc-set" role="radiogroup">'
                f'{card(tr("On this device", rtl), tr("Your notes stay here. You can sync later.", rtl), p, sel=True, extra=badge)}'
                f'{card(tr("Your cloud drive", rtl), tr("iCloud Drive, Google Drive, OneDrive or Dropbox.", rtl), p)}'
                f'{card(tr("A folder you choose", rtl), tr("Any folder, also on a USB drive.", rtl), p)}</div>')
    sel = state == "selected"
    cls = classes(state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused")
    first = card(tr("On this device", rtl), tr("Your notes stay here. You can sync later.", rtl), p,
                 sel=sel, cls=cls, extra=badge, toggle=True)
    second = card(tr("Your cloud drive", rtl), tr("iCloud Drive, Google Drive, OneDrive or Dropbox.", rtl), p)
    return f'<div class="cc-set" role="radiogroup">{first}{second}</div>'
