# SPDX-License-Identifier: GPL-3.0-or-later
"""Context bar: the slim bar under the title that says the editor is in a special mode, with one or two actions."""

from ._common import classes, esc

AR = {
    "Focus on · 18 min left": "وضع التركيز · بقي ١٨ دقيقة",
    "Leave focus": "إنهاء التركيز",
    "Practice: ratings are not saved": "تدريب: لا تُحفظ التقييمات",
    "Next lasso is a question, then its answer · 3 cards made": "التحديد التالي سؤال ثم جوابه · ٣ بطاقات",
    "Stop": "إيقاف",
    "This looks like a scan. Recognize text?": "يبدو هذا مسحًا ضوئيًا. هل نتعرّف على النص؟",
    "Not now": "ليس الآن",
    "Recognize": "تعرّف",
    "Reminder, today 16:00 · line 12": "تذكير، اليوم ١٦:٠٠ · السطر ١٢",
    "Done": "تم",
    "Later": "لاحقًا",
    "Tasks": "المهام",
    "Read only: shared with you to read": "للقراءة فقط: شاركه أحدهم معك للقراءة",
    "Locked: nothing else shows": "مقفل: لا يظهر شيء آخر",
    "Unlock": "فتح القفل",
    "Week plan": "خطة الأسبوع",
    "Physics": "الفيزياء",
    "Physics deck": "مجموعة الفيزياء",
    "Lecture 4": "المحاضرة ٤",
    "Scan, 12 May.pdf": "مسح، ١٢ مايو.pdf",
    "Group notes": "ملاحظات المجموعة",
    "Quick note": "ملاحظة سريعة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# Icons: lock and text from design/icons; clock, cards, bell drawn here (missing from design/icons), 24 by 24, 1.75.
ICON = {
    "clock": '<path d="M12 4a8 8 0 1 1 0 16 8 8 0 0 1 0-16z M12 8v4.5l3 2"/>',
    "cards": '<path d="M8 5.5h11v13H8z M5 8.5v11h11"/>',
    "lasso": ('<path d="M12 4.5c4.4 0 8 2.1 8 4.7s-3.6 4.6-8 4.6-8-2-8-4.6 3.6-4.7 8-4.7z M7.4 13.1c-1 .6-1.5 1.5-1.2 '
              '2.4.5 1.6 2.6 1.9 3.2 3.5.3.7.1 1.4-.4 2"/>'),
    "text": '<path d="M5 6.5v-2h14v2 M12 4.5v15 M9 19.5h6"/>',
    "bell": '<path d="M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.5 2h-14z M10 20.5h4"/>',
    "lock": '<path d="M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"/>',
}


def icon(name: str) -> str:
    return f'<svg class="ic" viewBox="0 0 24 24" aria-hidden="true">{ICON[name]}</svg>'


CSS = """
.cb-stage{display:grid;gap:0;width:100%;max-width:520px}
.cb-title{display:flex;align-items:center;min-height:40px;padding:0 12px;font:600 var(--fs,17px)/1.2 var(--ui);color:var(--c-on-surface)}
.cb{display:flex;align-items:center;flex-wrap:wrap;gap:6px 10px;min-height:var(--h);padding:var(--pad);border-radius:var(--r);
background:var(--e-context-bar-fill);box-shadow:inset 0 0 0 1.5px var(--e-context-bar-edge);color:var(--e-context-bar-words);
font:500 var(--wfs)/1.3 var(--ui);transition:transform .2s ease-out,opacity .2s ease-out;margin-inline:var(--mx)}
.cb.out{transform:translateY(-12px);opacity:0}
.cb .ic{width:calc(var(--fs,17px)*1.1);height:calc(var(--fs,17px)*1.1);flex:none;fill:none;stroke:var(--e-context-bar-icon);
stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.cb .w{flex:1 1 12em;min-width:0}
.cb .acts{display:flex;align-items:center;gap:4px;flex-wrap:wrap;margin-inline-start:auto}
.cb .a{position:relative;display:inline-flex;align-items:center;justify-content:center;min-height:var(--ah);padding:0 var(--apx);
border-radius:var(--ar);font:600 var(--afs)/1.2 var(--ui);color:var(--e-context-bar-action);white-space:nowrap;cursor:pointer}
.cb .a.main{background:var(--e-context-bar-main-fill);color:var(--e-context-bar-main-text)}
.cb .a.hover::after,.cb .a.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:.1}
.cb .a.pressed::after{opacity:.18}
.cb .a.pressed{transform:scale(var(--press))}
.cb .a.focused{outline:2px solid var(--e-context-bar-focus);outline-offset:2px}
.cb .a.dis{background:var(--e-context-bar-main-fill-disabled);color:var(--e-context-bar-action-disabled);cursor:default}
/* iPad and iPhone: an inset bar with 14 pt corners under the title bar, capsule buttons (iOS 26), solid fill. */
.cb.p-apple{--h:44px;--pad:6px 6px 6px 12px;--r:14px;--mx:8px;--wfs:calc(var(--fs,17px)*.88);--ah:32px;--apx:12px;--ar:999px;
--afs:calc(var(--fs,17px)*.88);--press:.96}
[dir=rtl] .cb.p-apple{--pad:6px 12px 6px 6px}
/* Material 3: a strip with 12 dp corners (shape medium), body medium words, text buttons and a filled button, 40 dp. */
.cb.p-android{--h:52px;--pad:6px 8px 6px 16px;--r:12px;--mx:8px;--wfs:calc(var(--fs,17px)*.82);--ah:40px;--apx:12px;--ar:999px;
--afs:calc(var(--fs,17px)*.82);--press:1}
[dir=rtl] .cb.p-android{--pad:6px 16px 6px 8px}
/* HarmonyOS: 16 vp corners, 14 fp words, capsule buttons 28 vp with the press effect (scale .95). */
.cb.p-harmony{--h:48px;--pad:6px 8px 6px 14px;--r:16px;--mx:12px;--wfs:calc(var(--fs,17px)*.82);--ah:28px;--apx:12px;--ar:999px;
--afs:calc(var(--fs,17px)*.82);--press:.95}
[dir=rtl] .cb.p-harmony{--pad:6px 14px 6px 8px}
.cb-page{height:34px;margin:8px 8px 0;border-radius:8px 8px 0 0;background:var(--c-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 11px,var(--c-template-line) 11px 12px)}
"""

TITLES = {"focus": "Physics", "practice": "Physics deck", "quick": "Lecture 4", "scan": "Scan, 12 May.pdf",
          "reminder": "Week plan", "readonly": "Group notes", "locked": "Quick note"}

# variant -> (icon, words, [(action, is_main)])
VARIANTS = {
    "focus": ("clock", "Focus on · 18 min left", [("Leave focus", False)]),
    "practice": ("cards", "Practice: ratings are not saved", []),
    "quick": ("lasso", "Next lasso is a question, then its answer · 3 cards made", [("Stop", False)]),
    "scan": ("text", "This looks like a scan. Recognize text?", [("Not now", False), ("Recognize", True)]),
    "reminder": ("bell", "Reminder, today 16:00 · line 12", [("Later", False), ("Tasks", False), ("Done", True)]),
    "readonly": ("lock", "Read only: shared with you to read", []),
    "locked": ("lock", "Locked: nothing else shows", [("Unlock", True)]),
}

VARIANT_STATES = [
    ("v-focus", "Focus mode"),
    ("v-practice", "Practice, not saved"),
    ("v-quick", "Quick mode"),
    ("rest", "Recognize this scan"),
    ("v-reminder", "Reminder at the task"),
    ("v-readonly", "Read-only"),
    ("v-locked", "Quick note while locked"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    variant = state[2:] if state.startswith("v-") else "scan"
    ic, words, actions = VARIANTS[variant]
    acts = []
    for label, main in actions:
        mine = main and not state.startswith("v-")
        cls = classes("a", main and "main", mine and state == "hover" and "hover", mine and state == "pressed" and "pressed",
                      mine and state == "focused" and "focused", mine and state == "disabled" and "dis")
        extra = ' aria-disabled="true"' if mine and state == "disabled" else ""
        press = " data-press" if main else ""
        acts.append(f'<span class="{cls}" role="button"{extra}{press}>{ar(label, rtl)}</span>')
    acts_html = f'<span class="acts">{"".join(acts)}</span>' if acts else ""
    return (f'<div class="cb-stage"><div class="cb-title">{ar(TITLES[variant], rtl)}</div>'
            f'<div class="{classes("cb", f"p-{platform}")}" role="status" data-toggle="out">{icon(ic)}'
            f'<span class="w">{ar(words, rtl)}</span>{acts_html}</div><div class="cb-page"></div></div>')
