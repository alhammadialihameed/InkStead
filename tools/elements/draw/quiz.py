# SPDX-License-Identifier: GPL-3.0-or-later
"""Quiz: a question with its segments, answer options marked with icon and words, true or false, a typed
answer, and the score ring of the results."""

from ._common import classes, esc

AR = {
    "Question 3 of 10": "السؤال ٣ من ١٠", "4:12": "٤:١٢",
    "What does a pendulum's period not depend on?": "على أي شيء لا يعتمد الزمن الدوري للبندول؟",
    "Its length": "طوله", "The mass of the bob": "كتلة الثقل", "The pull of gravity": "شدة الجاذبية",
    "Your answer": "إجابتك", "Right answer": "الإجابة الصحيحة",
    "The period depends only on the length and g.": "يعتمد الزمن الدوري على الطول وg فقط.",
    "Next": "التالي",
    "Goggles go on before you light the burner.": "تُلبس النظارات الواقية قبل إشعال الموقد.",
    "True": "صح", "False": "خطأ",
    "Question 2 of 3": "السؤال ٢ من ٣",
    "Which law says the force grows with the stretch?": "أي قانون يقول إن القوة تزداد مع الاستطالة؟",
    "Hookes law": "قانون هوك", "Almost right: Hooke's law. Count it?": "قريبة من الصحيح: قانون هوك. هل تُحتسب؟",
    "Count it": "احتسبها", "Not right": "ليست صحيحة",
    "7 of 10 right": "٧ من ١٠ صحيحة", "70 %": "٪٧٠", "7 right": "٧ صحيحة", "3 wrong": "٣ خاطئة",
    "Results don't change when cards come back.": "النتائج لا تغيّر موعد عودة البطاقات.",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


I = 'viewBox="0 0 24 24" aria-hidden="true"'
CHECK = f'<svg {I}><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
CLOSE = f'<svg {I}><path d="M6 6l12 12 M18 6L6 18"/></svg>'
ALERT = f'<svg {I}><path d="M12 4l9 16H3z M12 10v4 M12 17h.01"/></svg>'
Q = "What does a pendulum's period not depend on?"
ALMOST = "Almost right: Hooke's law. Count it?"
RESULTS = "Results don't change when cards come back."

CSS = """
.qz{width:100%;max-width:420px;display:grid;gap:12px}
.qz svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.qz-top{display:flex;align-items:center;gap:12px}
.qz-seg{display:flex;gap:4px;flex:1}
.qz-seg i{flex:1;height:4px;border-radius:2px;background:var(--e-quiz-segment)}
.qz-seg i.on{background:var(--e-quiz-segment-done)}
.qz-n{font:500 calc(var(--fs,17px)*.76)/1.2 var(--ui);color:var(--e-quiz-count);font-variant-numeric:tabular-nums;white-space:nowrap}
.qz-q{font:600 calc(var(--fs,17px)*1.12)/1.35 var(--word);color:var(--e-quiz-question)}
.qz-opts{display:grid;gap:8px}
.qz-o{position:relative;display:flex;align-items:center;gap:12px;min-height:var(--oh);padding:8px 14px;border-radius:var(--r);
background:var(--e-quiz-option-fill);box-shadow:inset 0 0 0 1px var(--e-quiz-option-edge);cursor:pointer;
font:500 var(--fs,17px)/1.3 var(--ui);color:var(--e-quiz-option-text);transition:transform .12s ease-out}
.qz-o::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-quiz-option-text);opacity:0;transition:opacity .12s;pointer-events:none}
.qz-o.hover::after{opacity:.05}.qz-o.pressed::after{opacity:.09}
.qz-o.focused{outline:2px solid var(--e-quiz-focus);outline-offset:2px}
.qz-o .k{flex:none;width:26px;height:26px;border-radius:999px;display:grid;place-items:center;font:600 calc(var(--fs,17px)*.76)/1 var(--ui);
color:var(--e-quiz-option-key);box-shadow:inset 0 0 0 1px var(--e-quiz-option-edge)}
.qz-o .t{flex:1;min-width:0}
.qz-o{flex-wrap:wrap}
.qz-o .m{display:none;align-items:center;gap:4px;flex-basis:100%;padding-inline-start:38px;margin-top:-6px;
font:600 calc(var(--fs,17px)*.76)/1.2 var(--ui)}
.qz-tf .qz-o .m{flex-basis:auto;padding:0;margin:0}
.qz-o .m svg{width:18px;height:18px;stroke-width:2.2}
.qz-o.right{background:var(--e-quiz-right-fill);box-shadow:inset 0 0 0 2px var(--e-quiz-right-edge)}
.qz-o.right .m{display:inline-flex;color:var(--e-quiz-right-mark)}
.qz-o.right .k{color:var(--e-quiz-right-mark);box-shadow:inset 0 0 0 1.5px var(--e-quiz-right-edge)}
.qz-o.wrong{background:var(--e-quiz-wrong-fill);box-shadow:inset 0 0 0 2px var(--e-quiz-wrong-edge)}
.qz-o.wrong .m{display:inline-flex;color:var(--e-quiz-wrong-mark)}
.qz-o.wrong .k{color:var(--e-quiz-wrong-mark);box-shadow:inset 0 0 0 1.5px var(--e-quiz-wrong-edge)}
.qz-o.dim{color:var(--e-quiz-disabled);box-shadow:inset 0 0 0 1px var(--e-quiz-disabled);cursor:default}
.qz-o.dim .k{color:var(--e-quiz-disabled);box-shadow:inset 0 0 0 1px var(--e-quiz-disabled)}
.qz-why{font:400 calc(var(--fs,17px)*.88)/1.4 var(--ui);color:var(--e-quiz-reason)}
.qz-next{justify-self:end;display:inline-flex;align-items:center;min-height:44px;padding:0 22px;border-radius:999px;
font:600 var(--fs,17px)/1.2 var(--ui);background:var(--e-quiz-next-fill);color:var(--e-quiz-next-label)}
.qz-tf{display:grid;grid-template-columns:1fr 1fr;gap:10px}
.qz-tf .qz-o{justify-content:center;min-height:64px;font-weight:600}
.qz-in{display:flex;align-items:center;min-height:48px;padding:0 14px;border-radius:var(--r);background:var(--e-quiz-option-fill);
box-shadow:inset 0 0 0 1px var(--e-quiz-option-edge);font:400 var(--fs,17px)/1.3 var(--ui);color:var(--e-quiz-option-text)}
.qz-almost{display:grid;gap:8px;padding:12px 14px;border-radius:var(--r);background:var(--e-quiz-almost-fill)}
.qz-almost p{display:flex;gap:8px;align-items:flex-start;margin:0;font:500 calc(var(--fs,17px)*.94)/1.35 var(--ui);color:var(--e-quiz-almost-text)}
.qz-almost p svg{flex:none;width:20px;height:20px;color:var(--e-quiz-almost-mark)}
.qz-almost .acts{display:flex;gap:20px;padding-inline-start:28px}
.qz-almost .acts span{font:600 calc(var(--fs,17px)*.94)/1.2 var(--ui);color:var(--e-quiz-action);min-height:32px;display:inline-flex;align-items:center}
.qz-score{display:grid;justify-items:center;gap:10px;padding:8px 0}
.qz-ring{position:relative;width:150px;height:150px}
.qz-ring svg{width:150px;height:150px;transform:rotate(-90deg)}
[dir=rtl] .qz-ring svg{transform:rotate(-90deg) scaleY(-1)}
.qz-ring .tr{stroke:var(--e-quiz-score-track);stroke-width:12}
.qz-ring .pr{stroke:var(--e-quiz-score-ring);stroke-width:12;stroke-dasharray:408.4;stroke-dashoffset:122.5;transition:stroke-dashoffset .45s var(--spring)}
.qz-ring.zero .pr{stroke-dashoffset:408.4}
.qz-ring .in{position:absolute;inset:0;display:grid;place-content:center;text-align:center;
font:700 calc(var(--fs,17px)*1.6)/1 var(--ui);color:var(--e-quiz-score-text);font-variant-numeric:tabular-nums}
.qz-sw{font:600 var(--fs,17px)/1.3 var(--ui);color:var(--e-quiz-score-text)}
.qz-rw{display:flex;gap:16px;font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui)}
.qz-rw span{display:inline-flex;gap:4px;align-items:center}.qz-rw svg{width:18px;height:18px;stroke-width:2.2}
.qz-rw .r{color:var(--e-quiz-right-mark)}.qz-rw .w{color:var(--e-quiz-wrong-mark)}
/* iPad and iPhone: options as 52 pt rounded rows (14 pt), pressing scales to 0.98. */
.qz.p-apple{--r:14px;--oh:52px}.qz.p-apple .qz-o.pressed{transform:scale(.98)}
/* Material 3: options as outlined cards (12 dp) with a ripple, 56 dp tall. */
.qz.p-android{--r:12px;--oh:56px}.qz.p-android .qz-next{border-radius:999px;font-weight:500}
/* HarmonyOS: 16 vp rounded options, 48 vp tall; the press effect darkens. */
.qz.p-harmony{--r:16px;--oh:48px}
"""

VARIANT_STATES = [
    ("v-tf", "True or false, answered"),
]


def _top(rtl, label="Question 3 of 10", done=2, total=10):
    seg = "".join(f'<i class="{"on" if i < done else ""}"></i>' for i in range(total))
    return (f'<div class="qz-top"><span class="qz-seg" aria-hidden="true">{seg}</span>'
            f'<span class="qz-n">{ar(label, rtl)} · {ar("4:12", rtl)}</span></div>')


def _opt(key, text, rtl, cls="", mark=""):
    m = ""
    if mark == "right":
        m = f'<span class="m">{CHECK}{ar("Right answer", rtl)}</span>'
    elif mark == "wrong":
        m = f'<span class="m">{CLOSE}{ar("Your answer", rtl)}</span>'
    dis = ' aria-disabled="true"' if "dim" in cls else ""
    return (f'<span class="{classes("qz-o", cls)}" role="button"{dis} data-press><span class="k">{key}</span>'
            f'<span class="t">{ar(text, rtl)}</span>{m}</span>')


def _question(platform, rtl, state):
    keys = ["A", "B", "C"] if not rtl else ["أ", "ب", "ج"]
    answered = state in ("selected", "disabled")
    mod = state if state in ("hover", "pressed", "focused") else ""
    if answered:
        opts = (_opt(keys[0], "Its length", rtl, "wrong", "wrong") + _opt(keys[1], "The mass of the bob", rtl, "right", "right")
                + _opt(keys[2], "The pull of gravity", rtl, "dim"))
        tail = f'<span class="qz-why">{ar("The period depends only on the length and g.", rtl)}</span>' \
               f'<span class="qz-next" role="button">{ar("Next", rtl)}</span>'
    else:
        opts = (_opt(keys[0], "Its length", rtl) + _opt(keys[1], "The mass of the bob", rtl, mod)
                + _opt(keys[2], "The pull of gravity", rtl))
        tail = ""
    return (f'<div class="{classes("qz", f"p-{platform}")}">{_top(rtl)}<span class="qz-q">{ar(Q, rtl)}</span>'
            f'<div class="qz-opts">{opts}</div>{tail}</div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = f"p-{platform}"
    if state == "v-tf":
        return (f'<div class="{classes("qz", p)}">{_top(rtl, "Question 2 of 3", 1, 3)}'
                f'<span class="qz-q">{ar("Goggles go on before you light the burner.", rtl)}</span><div class="qz-tf">'
                f'<span class="qz-o right" role="button"><span class="t">{ar("True", rtl)}</span>'
                f'<span class="m">{CHECK}{ar("Right answer", rtl)}</span></span>'
                f'<span class="qz-o dim" role="button" aria-disabled="true"><span class="t">{ar("False", rtl)}</span></span></div></div>')
    if state in ("typed", "v-typed"):
        return (f'<div class="{classes("qz", p)}">{_top(rtl, "Question 2 of 3", 1, 3)}'
                f'<span class="qz-q">{ar("Which law says the force grows with the stretch?", rtl)}</span>'
                f'<span class="qz-in">{ar("Hookes law", rtl)}</span><div class="qz-almost"><p>{ALERT}'
                f'{ar(ALMOST, rtl)}</p><span class="acts">'
                f'<span role="button">{ar("Count it", rtl)}</span><span role="button">{ar("Not right", rtl)}</span></span></div></div>')
    if state in ("score", "v-score"):
        return (f'<div class="{classes("qz", p)}"><div class="qz-score"><div class="qz-ring" data-toggle="zero">'
                f'<svg viewBox="0 0 150 150" aria-hidden="true"><circle class="tr" cx="75" cy="75" r="65"/>'
                f'<circle class="pr" cx="75" cy="75" r="65"/></svg><span class="in">{ar("70 %", rtl)}</span></div>'
                f'<span class="qz-sw">{ar("7 of 10 right", rtl)}</span><span class="qz-rw">'
                f'<span class="r">{CHECK}{ar("7 right", rtl)}</span><span class="w">{CLOSE}{ar("3 wrong", rtl)}</span></span>'
                f'<span class="qz-why">{ar(RESULTS, rtl)}</span></div></div>')
    return _question(platform, rtl, state)
