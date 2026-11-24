# SPDX-License-Identifier: GPL-3.0-or-later
"""Empty state: a dot-grid drawing, a title, one line and up to two actions."""

from ._common import classes, esc

AR = {
    "No notebooks yet": "لا توجد دفاتر بعد",
    "Make a notebook, or bring your notes over from another app.": "أنشئ دفترًا، أو انقل ملاحظاتك من تطبيق آخر.",
    "New notebook": "دفتر جديد",
    "Import": "استيراد",
    "Nothing opened yet": "لم يُفتح شيء بعد",
    "Notebooks and files you open show up here.": "تظهر هنا الدفاتر والملفات التي تفتحها.",
    "Go to the library": "الذهاب إلى المكتبة",
    "No results for “perid”": "لا نتائج لـ “perid”",
    "Check the spelling, or search handwriting in every notebook.": "تحقق من الإملاء، أو ابحث في خط اليد في كل الدفاتر.",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.es{display:grid;justify-items:center;gap:8px;width:100%;max-width:400px;margin-inline:auto;padding:20px 12px;text-align:center}
.es .art{width:120px;height:90px;margin-bottom:4px}
.es .art circle{fill:var(--e-empty-state-dots)}
.es .art path{fill:none;stroke:var(--e-empty-state-stroke);stroke-width:3;stroke-linecap:round;stroke-dasharray:1;stroke-dashoffset:0;
transition:stroke-dashoffset .3s cubic-bezier(.4,0,.2,1)}
.es.out .art path{stroke-dashoffset:1}
.stage.t-eink .es .art{display:none}
.es .tt{margin:0;font:600 calc(var(--fs,17px)*1.3)/1.25 var(--word);color:var(--e-empty-state-title);text-wrap:balance}
.es.sm .tt{font:600 var(--fs,17px)/1.3 var(--ui)}
[dir=rtl] .es .tt{font-family:var(--ui)}
.es .tx{margin:0;max-width:34ch;font-size:calc(var(--fs,17px)*.88);line-height:1.4;color:var(--e-empty-state-text)}
.es .acts{display:flex;flex-wrap:wrap;justify-content:center;gap:8px;margin-top:8px}
.es .b{position:relative;display:inline-flex;align-items:center;justify-content:center;min-height:var(--bh);padding:0 var(--bpx);
border-radius:999px;font:600 var(--bfs)/1.2 var(--ui);white-space:nowrap;cursor:pointer;transition:transform .12s ease-out}
.es .b::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0}
.es .b.pri{background:var(--e-empty-state-primary-fill);color:var(--e-empty-state-primary-label)}
.es .b.qu{background:none;color:var(--e-empty-state-quiet-label)}
.es .b.hover::after{opacity:.08}.es .b.pressed::after{opacity:.14}
.es .b.focused{outline:2px solid var(--e-empty-state-focus);outline-offset:2px}
.es .b.dis{background:var(--e-empty-state-disabled-fill);color:var(--e-empty-state-disabled-label);cursor:default}
.es .b.qu.dis{background:none}
/* iPad and iPhone: ContentUnavailableView's layout; capsule buttons, 44 pt; pressing scales to 0.97. */
.es.p-apple{--bh:44px;--bpx:20px;--bfs:var(--fs,17px)}
.es.p-apple .b.pressed{transform:scale(.97)}
/* Material 3: the empty-state pattern, filled and text buttons, 40 dp, 14 sp label. */
.es.p-android{--bh:40px;--bpx:24px;--bfs:calc(var(--fs,17px)*.82)}
.es.p-android .b{font-weight:500}
/* HarmonyOS: capsule buttons, 40 vp, 16 fp label. */
.es.p-harmony{--bh:40px;--bpx:20px;--bfs:calc(var(--fs,17px)*.94)}
.es.p-harmony .b{font-weight:500}
"""


def art() -> str:
    dots = "".join(f'<circle cx="{12 + c * 16}" cy="{12 + r * 16}" r="1.6"/>' for r in range(5) for c in range(7))
    return (f'<svg class="art" viewBox="0 0 120 90" aria-hidden="true">{dots}'
            '<path pathLength="1" d="M24 60c14-22 30 8 44-10s22 4 30-6"/></svg>')


# variant -> (title, line, actions as (label, kind), small)
CONTENT = {
    "rest": ("No notebooks yet", "Make a notebook, or bring your notes over from another app.",
             [("New notebook", "pri"), ("Import", "qu")], False),
    "one": ("Nothing opened yet", "Notebooks and files you open show up here.", [("Go to the library", "qu")], True),
    "none": ("No results for “perid”", "Check the spelling, or search handwriting in every notebook.", [], True),
}

VARIANT_STATES = [("rest", "Two actions (library)"), ("one", "One action (Recent)"), ("none", "No action (search)")]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    variant = state if state in CONTENT else "rest"
    title, line, actions, small = CONTENT[variant]
    btns = []
    for i, (label, kind) in enumerate(actions):
        first = i == 0
        cls = classes("b", kind, first and state == "hover" and "hover", first and state == "pressed" and "pressed",
                      first and state == "focused" and "focused", state == "disabled" and "dis")
        dis = ' aria-disabled="true"' if state == "disabled" else ""
        press = " data-press" if first else ""
        btns.append(f'<span class="{cls}" role="button"{dis}{press}>{ar(label, rtl)}</span>')
    acts = f'<div class="acts">{"".join(btns)}</div>' if btns else ""
    return (f'<div class="{classes("es", f"p-{platform}", small and "sm")}" data-toggle="out">{art()}'
            f'<p class="tt" role="heading" aria-level="2">{ar(title, rtl)}</p><p class="tx">{ar(line, rtl)}</p>{acts}</div>')
