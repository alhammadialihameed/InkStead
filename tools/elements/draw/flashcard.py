# SPDX-License-Identifier: GPL-3.0-or-later
"""Flashcard: the card in a review, its new card form, the card types and the card drafts of M12."""

from ._common import classes, esc

AR = {
    "Card 4 of 7": "البطاقة ٤ من ٧",
    "Question": "سؤال",
    "Answer": "جواب",
    "What does a pendulum's period depend on?": "ممَّ يعتمد الزمن الدوري للبندول؟",
    "Only on its length and g, not on the mass.": "على الطول وg فقط، لا على الكتلة.",
    "Tap the card to turn it": "اضغط البطاقة لقلبها",
    "Newton's second law: F =": "قانون نيوتن الثاني: ق =",
    "m · a": "ك · ت",
    "Cloze": "فراغ",
    "Draw the forces on a pendulum.": "ارسم القوى المؤثرة في البندول.",
    "Weight mg points down; the string pulls along itself.": "الوزن ك·ج إلى الأسفل، والخيط يشد على امتداده.",
    "Only the part of mg across the string swings it back.": "الجزء العمودي على الخيط من الوزن وحده يعيده.",
    "New flashcard": "بطاقة جديدة",
    "Front": "الوجه",
    "Back": "الظهر",
    "Speed of sound in air": "سرعة الصوت في الهواء",
    "About 343 m/s at 20 °C": "نحو ٣٤٣ م/ث عند ٢٠ °س",
    "Type, add a picture or write": "اكتب أو أضف صورة أو اكتب بخط اليد",
    "Deck": "المجموعة",
    "Physics": "الفيزياء",
    "Add card": "إضافة البطاقة",
    "Card type": "نوع البطاقة",
    "Simple": "بسيطة",
    "Front and back": "وجه وظهر",
    "Both ways": "بالاتجاهين",
    "Asks both sides": "تسأل عن الوجهين",
    "Hide words in a sentence": "إخفاء كلمات في جملة",
    "From handwriting": "من خط اليد",
    "Lasso ink on a page": "حدّد الحبر على صفحة",
    "Cards from this note": "بطاقات من هذه الملاحظة",
    "5 cards from Pendulum notes": "٥ بطاقات من ملاحظات البندول",
    "What is the period of a pendulum 1 m long?": "ما الزمن الدوري لبندول طوله ١ م؟",
    "About 2 s": "نحو ٢ ث",
    "Page 2": "الصفحة ٢",
    "Page 3": "الصفحة ٣",
    "Already in Physics": "موجودة في الفيزياء",
    "Edit": "تعديل",
    "Keep 4 cards": "احتفظ بـ ٤ بطاقات",
    "Text": "نص",
    "Picture": "صورة",
    "Handwriting": "خط اليد",
}


Q = "What does a pendulum's period depend on?"
NEWTON = "Newton's second law: F ="


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


I = 'viewBox="0 0 24 24" aria-hidden="true"'
CHECK = f'<svg {I}><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
TEXT = f'<svg {I}><path d="M5 6.5v-2h14v2 M12 4.5v15 M9 19.5h6"/></svg>'
IMAGE = f'<svg {I}><path d="M4 5h16v14H4z M4 16l5-5 4 4 2-2 5 5 M15.5 8.5a1.3 1.3 0 1 0 0 .01"/></svg>'
PEN = f'<svg {I}><path d="M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3"/></svg>'
LASSO = (f'<svg {I}><path d="M12 4.5c4.4 0 8 2.1 8 4.7s-3.6 4.6-8 4.6-8-2-8-4.6 3.6-4.7 8-4.7z M7.4 13.1c-1 .6-1.5 '
         '1.5-1.2 2.4.5 1.6 2.6 1.9 3.2 3.5.3.7.1 1.4-.4 2"/></svg>')
CHEVRON = f'<svg {I}><path d="M6 9.5l6 6 6-6"/></svg>'
# Drawn here (not in design/icons): a card, two cards with arrows, a sentence with a gap.
CARD = f'<svg {I}><path d="M4 6h16v12H4z M7.5 10h9 M7.5 13.5h6"/></svg>'
BOTH = f'<svg {I}><path d="M4 7h11v9H4z M9 4h11v9 M17 18.5l2.5-2.5-2.5-2.5"/></svg>'
CLOZE = f'<svg {I}><path d="M3.5 12h4 M16.5 12h4 M9.5 9h5v6h-5z"/></svg>'
SKETCH = ('<svg class="fc-sketch" viewBox="0 0 120 80" aria-hidden="true"><path d="M20 6h80 M60 6l22 52" />'
          '<circle cx="84" cy="62" r="7"/><path d="M84 69v9 M80 74l4 4 4-4 M84 62l13-5 M93 54l4 3-3 4"/></svg>')

CSS = """
.fc{width:100%;max-width:400px;display:grid;gap:10px}
.fc svg,.fc-sheet svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.fc-top{display:flex;align-items:center;gap:12px}
.fc-seg{display:flex;gap:4px;flex:1}
.fc-seg i{flex:1;height:4px;border-radius:2px;background:var(--e-flashcard-segment)}
.fc-seg i.on{background:var(--e-flashcard-segment-done)}
.fc-count,.fc-hint{font:500 calc(var(--fs,17px)*.76)/1.25 var(--ui);color:var(--e-flashcard-count);font-variant-numeric:tabular-nums}
.fc-count{white-space:nowrap}.fc-hint{text-align:center}
.fc-card{position:relative;display:grid;gap:10px;align-content:start;padding:18px 20px;min-height:180px;cursor:pointer;
background:var(--e-flashcard-face);box-shadow:inset 0 0 0 1px var(--e-flashcard-edge),0 2px 6px rgba(0,0,0,.08);
transition:transform .12s ease-out}
.fc-card::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-flashcard-text);opacity:0;
transition:opacity .12s;pointer-events:none}
.fc-card.hover::after{opacity:.04}.fc-card.pressed::after{opacity:.08}
.fc-card.focused{outline:2px solid var(--e-flashcard-focus);outline-offset:2px}
.fc-lbl{font:600 calc(var(--fs,17px)*.65)/1.2 var(--ui);letter-spacing:.06em;text-transform:uppercase;color:var(--e-flashcard-label)}
.fc-q{font:600 calc(var(--fs,17px)*1.06)/1.4 var(--word);color:var(--e-flashcard-text)}
.fc-t{font:400 var(--fs,17px)/1.45 var(--word);color:var(--e-flashcard-text)}
.fc-ink{font:400 calc(var(--fs,17px)*1.12)/1.35 "Bradley Hand","Segoe Print","Noto Sans Arabic",cursive;color:var(--e-flashcard-ink)}
.fc-rule{height:0;border-top:1.5px dashed var(--e-flashcard-rule);margin:2px 0}
.fc-ans{display:grid;gap:10px;opacity:0;max-height:0;overflow:hidden;transition:opacity .25s ease-out,max-height .25s ease-out}
.fc-card.turned .fc-ans{opacity:1;max-height:420px}
.fc-card.turned .fc-hint{display:none}
.fc-gap{display:inline-block;min-width:3.6em;padding:0 8px;border-radius:6px;text-align:center;
border:1.5px dashed var(--e-flashcard-gap-edge);color:var(--e-flashcard-label);transition:background .2s ease-out}
.fc-gap .w{display:none}
.fc-card.turned .fc-gap{border-color:transparent;background:var(--e-flashcard-gap-fill);color:var(--e-flashcard-gap-text);font-weight:600}
.fc-card.turned .fc-gap .w{display:inline}.fc-card.turned .fc-gap .d{display:none}
.fc-card.cloze .fc-ans{display:none}
.fc-card.long{max-height:300px;overflow-y:auto}
.fc-sketch{width:120px;height:80px;color:var(--e-flashcard-ink);stroke-width:2}
/* The new card form, the card types and the drafts sit in a sheet. */
.fc-sheet{width:100%;max-width:420px;display:grid;gap:12px;padding:16px;border-radius:var(--rs);background:var(--c-surface-raised)}
.fc-h{font:600 calc(var(--fs,17px)*1.06)/1.3 var(--ui);color:var(--e-flashcard-field-label)}
.fc-sub{font:400 calc(var(--fs,17px)*.82)/1.3 var(--ui);color:var(--e-flashcard-placeholder)}
.fc-field{display:grid;gap:6px}
.fc-field>b{font:600 calc(var(--fs,17px)*.82)/1.3 var(--ui);color:var(--e-flashcard-field-label)}
.fc-in{display:flex;align-items:center;gap:8px;min-height:48px;padding:6px 12px;border-radius:var(--rf);
background:var(--e-flashcard-field);box-shadow:inset 0 0 0 1px var(--e-flashcard-field-edge);
font:400 var(--fs,17px)/1.3 var(--ui);color:var(--e-flashcard-field-label)}
.fc-in .v{flex:1;min-width:0}.fc-in .ph{flex:1;min-width:0;color:var(--e-flashcard-placeholder)}
.fc-in .k{display:flex;gap:2px;color:var(--e-flashcard-side)}
.fc-in .k svg{width:20px;height:20px}
.fc-deck{display:flex;align-items:center;gap:6px;min-height:44px;font:400 var(--fs,17px)/1.3 var(--ui);color:var(--e-flashcard-field-label)}
.fc-deck .v{margin-inline-start:auto;color:var(--e-flashcard-placeholder)}.fc-deck svg{width:18px;height:18px;color:var(--e-flashcard-placeholder)}
.fc-add{display:flex;align-items:center;justify-content:center;min-height:48px;border-radius:999px;font:600 var(--fs,17px)/1.2 var(--ui);
background:var(--e-flashcard-add-fill);color:var(--e-flashcard-add-label)}
.fc-add.dis{background:var(--e-flashcard-disabled-fill);color:var(--e-flashcard-disabled-label)}
.fc-types{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:8px}
.fc-type{position:relative;display:grid;gap:4px;padding:10px 12px;border-radius:var(--rf);background:var(--e-flashcard-type-fill);
box-shadow:inset 0 0 0 1px var(--e-flashcard-type-edge)}
.fc-type svg{width:22px;height:22px;color:var(--e-flashcard-type-title)}
.fc-type b{font:600 calc(var(--fs,17px)*.88)/1.25 var(--ui);color:var(--e-flashcard-type-title)}
.fc-type span{font:400 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-flashcard-type-line)}
.fc-type.sel{background:var(--e-flashcard-type-chosen-fill);box-shadow:inset 0 0 0 2px var(--e-flashcard-type-chosen-edge)}
.fc-type.sel b,.fc-type.sel span,.fc-type.sel svg{color:var(--e-flashcard-type-chosen-text)}
.fc-badge{position:absolute;top:8px;inset-inline-end:8px;width:20px;height:20px;border-radius:999px;display:grid;place-items:center;
background:var(--e-flashcard-check-fill);color:var(--e-flashcard-check)}
.fc-badge svg{width:14px;height:14px;stroke-width:2.6}
.fc-drafts{display:grid;gap:0}
.fc-draft{display:flex;gap:12px;align-items:flex-start;padding:10px 2px;border-top:1px solid var(--e-flashcard-edge)}
.fc-tick{flex:none;width:22px;height:22px;margin-top:2px;border-radius:var(--rt);display:grid;place-items:center;
box-shadow:inset 0 0 0 1.5px var(--e-flashcard-tick-edge);color:var(--e-flashcard-check)}
.fc-tick svg{width:16px;height:16px;stroke-width:2.6;opacity:0}
.fc-tick.on{background:var(--e-flashcard-check-fill);box-shadow:none}.fc-tick.on svg{opacity:1}
.fc-dt{flex:1;min-width:0;display:grid;gap:2px}
.fc-dt b{font:600 calc(var(--fs,17px)*.88)/1.35 var(--ui);color:var(--e-flashcard-field-label)}
.fc-dt span{font:400 calc(var(--fs,17px)*.82)/1.35 var(--ui);color:var(--e-flashcard-field-label)}
.fc-dt small{font:400 calc(var(--fs,17px)*.72)/1.3 var(--ui);color:var(--e-flashcard-placeholder)}
.fc-edit{flex:none;font:600 calc(var(--fs,17px)*.82)/1.3 var(--ui);color:var(--e-flashcard-edit);padding:2px 4px}
/* iPad and iPhone: 22 pt card corners (platform check, round 3); fields 10 pt; the press scales to 0.98. */
.fc-card.p-apple,.fc-sheet.p-apple{--rc:22px;--rs:22px;--rf:10px;--rt:6px}
.fc-card.p-apple.pressed{transform:scale(.98)}
/* Material 3 Expressive: an extra-large card (28 dp), outlined text fields (4 dp), square checkbox (2 dp), ripple. */
.fc-card.p-android,.fc-sheet.p-android{--rc:28px;--rs:28px;--rf:4px;--rt:2px}
.fc-sheet.p-android .fc-in{box-shadow:inset 0 0 0 1px var(--e-flashcard-field-edge)}
/* HarmonyOS: 24 vp card corners, 12 vp fields, round tick boxes as the HDS Checkbox; press effect darkens. */
.fc-card.p-harmony,.fc-sheet.p-harmony{--rc:24px;--rs:24px;--rf:12px;--rt:999px}
.fc-card{border-radius:var(--rc)}
"""

VARIANT_STATES = [
    ("v-long", "Long answer with a drawing"),
    ("v-form", "New card form"),
    ("v-types", "Card types"),
    ("v-drafts", "Card drafts (M12)"),
]


def _top(rtl: bool) -> str:
    seg = "".join(f'<i class="{"on" if i < 3 else ""}"></i>' for i in range(7))
    return f'<div class="fc-top"><span class="fc-seg" aria-hidden="true">{seg}</span><span class="fc-count">{ar("Card 4 of 7", rtl)}</span></div>'


def _card(platform, rtl, turned=False, extra=(), toggle=False) -> str:
    cls = classes("fc-card", f"p-{platform}", turned and "turned", *extra)
    data = ' data-toggle="turned"' if toggle else ""
    return (f'<div class="{cls}" role="button" aria-label="{ar("Question", rtl)}"{data} data-press>'
            f'<span class="fc-lbl">{ar("Question", rtl)}</span>'
            f'<span class="fc-q">{ar(Q, rtl)}</span>'
            f'<span class="fc-hint">{ar("Tap the card to turn it", rtl)}</span>'
            f'<div class="fc-ans"><span class="fc-rule"></span><span class="fc-lbl">{ar("Answer", rtl)}</span>'
            f'<span class="fc-ink">{ar("Only on its length and g, not on the mass.", rtl)}</span></div></div>')


def _cloze(platform, rtl, turned=True) -> str:
    data = "" if turned else ' data-toggle="turned"'
    return (f'<div class="{classes("fc-card", f"p-{platform}", "cloze", turned and "turned")}" role="button"{data} data-press>'
            f'<span class="fc-lbl">{ar("Cloze", rtl)}</span>'
            f'<span class="fc-q">{ar(NEWTON, rtl)} '
            f'<span class="fc-gap"><span class="d">…</span><span class="w">{ar("m · a", rtl)}</span></span></span>'
            f'<div class="fc-ans"></div></div>')


def _long(platform, rtl) -> str:
    return (f'<div class="{classes("fc-card", f"p-{platform}", "turned", "long")}" role="button" tabindex="-1">'
            f'<span class="fc-lbl">{ar("Question", rtl)}</span><span class="fc-q">{ar("Draw the forces on a pendulum.", rtl)}</span>'
            f'<div class="fc-ans"><span class="fc-rule"></span><span class="fc-lbl">{ar("Answer", rtl)}</span>{SKETCH}'
            f'<span class="fc-ink">{ar("Weight mg points down; the string pulls along itself.", rtl)}</span>'
            f'<span class="fc-t">{ar("Only the part of mg across the string swings it back.", rtl)}</span></div></div>')


def _form(platform, rtl, empty=False) -> str:
    kinds = (f'<span class="k"><span role="button" aria-label="{ar("Text", rtl)}">{TEXT}</span>'
             f'<span role="button" aria-label="{ar("Picture", rtl)}">{IMAGE}</span>'
             f'<span role="button" aria-label="{ar("Handwriting", rtl)}">{PEN}</span></span>')
    front = (f'<span class="ph">{ar("Type, add a picture or write", rtl)}</span>' if empty
             else f'<span class="v">{ar("Speed of sound in air", rtl)}</span>')
    back = (f'<span class="ph">{ar("Type, add a picture or write", rtl)}</span>' if empty
            else f'<span class="v">{ar("About 343 m/s at 20 °C", rtl)}</span>')
    add = classes("fc-add", empty and "dis")
    dis = ' aria-disabled="true"' if empty else ""
    return (f'<div class="{classes("fc-sheet", f"p-{platform}")}"><span class="fc-h">{ar("New flashcard", rtl)}</span>'
            f'<label class="fc-field"><b>{ar("Front", rtl)}</b><span class="fc-in">{front}{kinds}</span></label>'
            f'<label class="fc-field"><b>{ar("Back", rtl)}</b><span class="fc-in">{back}{kinds}</span></label>'
            f'<span class="fc-deck">{ar("Deck", rtl)}<span class="v">{ar("Physics", rtl)}</span>{CHEVRON}</span>'
            f'<span class="{add}" role="button"{dis} data-press>{ar("Add card", rtl)}</span></div>')


def _types(platform, rtl, chosen="Cloze") -> str:
    items = [(CARD, "Simple", "Front and back"), (BOTH, "Both ways", "Asks both sides"),
             (CLOZE, "Cloze", "Hide words in a sentence"), (LASSO, "From handwriting", "Lasso ink on a page")]
    tiles = ""
    for icon, name, line in items:
        sel = name == chosen
        badge = f'<span class="fc-badge">{CHECK}</span>' if sel else ""
        tiles += (f'<span class="{classes("fc-type", sel and "sel")}" role="radio" aria-checked="{str(sel).lower()}">{badge}'
                  f'{icon}<b>{ar(name, rtl)}</b><span>{ar(line, rtl)}</span></span>')
    return (f'<div class="{classes("fc-sheet", f"p-{platform}")}"><span class="fc-h">{ar("Card type", rtl)}</span>'
            f'<div class="fc-types" role="radiogroup">{tiles}</div></div>')


def _drafts(platform, rtl) -> str:
    rows = [
        (True, "What is the period of a pendulum 1 m long?", "About 2 s", "Page 2"),
        (True, Q, "Only on its length and g, not on the mass.", "Page 3"),
        (False, NEWTON, "m · a", "Already in Physics"),
    ]
    out = ""
    for on, q, a, src in rows:
        out += (f'<div class="fc-draft"><span class="{classes("fc-tick", on and "on")}" role="checkbox" '
                f'aria-checked="{str(on).lower()}">{CHECK}</span><span class="fc-dt"><b>{ar(q, rtl)}</b>'
                f'<span>{ar(a, rtl)}</span><small>{ar(src, rtl)}</small></span>'
                f'<span class="fc-edit" role="button">{ar("Edit", rtl)}</span></div>')
    return (f'<div class="{classes("fc-sheet", f"p-{platform}")}"><span class="fc-h">{ar("Cards from this note", rtl)}</span>'
            f'<span class="fc-sub">{ar("5 cards from Pendulum notes", rtl)}</span><div class="fc-drafts">{out}</div>'
            f'<span class="fc-add" role="button" data-press>{ar("Keep 4 cards", rtl)}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = platform
    if state in ("cloze", "cloze-question"):
        return f'<div class="fc">{_top(rtl)}{_cloze(p, rtl, state == "cloze")}</div>'
    if state == "v-long":
        return f'<div class="fc">{_top(rtl)}{_long(p, rtl)}</div>'
    if state == "v-form":
        return _form(p, rtl)
    if state == "disabled":
        return _form(p, rtl, empty=True)
    if state in ("v-types", "type-chosen"):
        return _types(p, rtl)
    if state in ("v-drafts", "drafts"):
        return _drafts(p, rtl)
    extra = [s for s in ("hover", "pressed", "focused") if state == s]
    turned = state == "answer"
    return f'<div class="fc">{_top(rtl)}{_card(p, rtl, turned, extra, toggle=state == "question")}</div>'
