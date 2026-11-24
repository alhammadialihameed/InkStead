# SPDX-License-Identifier: GPL-3.0-or-later
"""Ask card: ask about a selection on the page, next to it; the answer streams in and can be put on the page."""

from ._common import classes, esc

AR = {
    "Ask about this": "اسأل عن هذا",
    "Explain this step": "اشرح هذه الخطوة",
    "Check my answer": "تحقّق من إجابتي",
    "Make a flashcard": "أنشئ بطاقة",
    "Ask about the selection": "اسأل عن التحديد",
    "Why is T squared?": "لماذا T مربعة؟",
    "Send": "إرسال",
    "Reads the recognized text and maths · On this device": "يقرأ النص والرياضيات المتعرَّف عليهما · على هذا الجهاز",
    "Squaring both sides of T = 2π√(L/g) removes the root": "تربيع طرفي T = 2π√(L/g) يزيل الجذر",
    ", so g = 4π²L / T². With your numbers, g ≈ 9.86 m/s².": "، إذن g = 4π²L / T². بأرقامك، g ≈ 9.86 م/ث².",
    "Stop": "إيقاف",
    "Copy": "نسخ",
    "Continue in Ask": "المتابعة في اسأل",
    "Put on page": "ضعه على الصفحة",
    "What did Sam say about the mass?": "ماذا قال سام عن الكتلة؟",
    "That the period does not depend on the mass, ": "أن الزمن الدوري لا يعتمد على الكتلة، ",
    "at 4:10": "عند ٤:١٠",
    "Reads the transcript so far and your notes · On this device": "يقرأ النص المكتوب حتى الآن وملاحظاتك · على هذا الجهاز",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# Drawn here (not in design/icons): send arrow, sparkle (Ask), play (24 by 24, stroke 1.75).
SEND = ('<svg class="ak-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 19V5 M6 11l6-6 6 6"/></svg>')
SPARK = ('<svg class="ak-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3.5l1.8 4.7 4.7 1.8-4.7 1.8L12 16.5l-1.8-4.7'
         'L5.5 10l4.7-1.8z M18.5 15.5l.8 2 2 .8-2 .8-.8 2-.8-2-2-.8 2-.8z"/></svg>')
PLAY = '<svg class="ak-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M8 5.5v13l10-6.5z"/></svg>'

CSS = """
.ak-page{display:grid;justify-items:start;gap:10px;width:100%;max-width:440px;padding:14px 12px;border-radius:12px;background:var(--c-page)}
.ak-page .sel{padding:6px 10px;outline:1.5px dashed var(--c-lasso);border-radius:10px}
.ak-page .sel svg{display:block;width:170px;height:44px}
.ak-page .sel path{fill:none;stroke:#1a1a1a;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.ak{display:grid;gap:12px;width:100%;padding:var(--kp);border-radius:var(--kr);font-family:var(--ui);background:var(--e-ask-card-card);
color:var(--e-ask-card-answer);box-shadow:inset 0 0 0 1px var(--e-ask-card-edge),0 10px 30px rgba(0,0,0,.18);
transform-origin:top left;transition:opacity .2s ease-out,transform .2s ease-out}
[dir=rtl] .ak{transform-origin:top right}
.ak.out{opacity:0;transform:scale(.94)}
.ak .ak-i{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.ak .hd{display:flex;align-items:center;gap:8px;font:600 calc(var(--fs,17px)*.88)/1.3 var(--ui);color:var(--e-ask-card-title)}
.ak .sg{display:flex;flex-wrap:wrap;gap:8px}
.ak .ch{position:relative;display:inline-flex;align-items:center;min-height:var(--chh);padding:0 14px;border-radius:var(--chr);
box-shadow:inset 0 0 0 1px var(--e-ask-card-chip-edge);font:500 calc(var(--fs,17px)*.82)/1.2 var(--ui);color:var(--e-ask-card-chip-label);cursor:pointer}
.ak .ch.hover,.ak .ch.pressed{background:var(--e-ask-card-highlight)}
.ak .ch.pressed{transform:scale(.96)}
.ak .fd{display:flex;align-items:center;gap:8px;min-height:48px;padding:4px 4px 4px 14px;border-radius:var(--fr);background:var(--e-ask-card-field);
box-shadow:inset 0 0 0 1px var(--e-ask-card-field-edge)}
[dir=rtl] .ak .fd{padding:4px 14px 4px 4px}
.ak .fd.focused{outline:2px solid var(--e-ask-card-focus);outline-offset:2px}
.ak .fd .ph{flex:1;min-width:0;font:400 calc(var(--fs,17px)*.94)/1.3 var(--ui);color:var(--e-ask-card-placeholder)}
.ak .fd .vl{flex:1;min-width:0;font:400 calc(var(--fs,17px)*.94)/1.3 var(--ui);color:var(--e-ask-card-value)}
.ak .fd .vl i{display:inline-block;width:2px;height:1.1em;vertical-align:-3px;background:var(--e-ask-card-caret)}
.ak .snd{display:grid;place-items:center;flex:none;width:40px;height:40px;border-radius:999px;background:var(--e-ask-card-send);color:var(--e-ask-card-send-icon)}
.ak .snd.dis{background:var(--e-ask-card-send-disabled);color:var(--e-ask-card-send-disabled-icon)}
.ak .meta{font:400 calc(var(--fs,17px)*.72)/1.35 var(--ui);color:var(--e-ask-card-meta)}
.ak .q{font:600 calc(var(--fs,17px)*.88)/1.3 var(--ui);color:var(--e-ask-card-title)}
.ak .an{font:400 calc(var(--fs,17px)*.94)/1.5 var(--ui);color:var(--e-ask-card-answer)}
.ak .an .caret{display:inline-block;width:3px;height:1em;margin-inline-start:2px;vertical-align:-2px;border-radius:1px;background:var(--e-ask-card-caret);
animation:ak-blink 1s steps(1) infinite}
.stage.m-reduced .ak .caret,.stage.m-eink .ak .caret{animation:none}
@keyframes ak-blink{50%{opacity:0}}
.ak .an .src{display:inline-flex;align-items:center;gap:2px;font-weight:600;color:var(--e-ask-card-source);text-decoration:underline;text-underline-offset:3px;cursor:pointer}
.ak .an .src .ak-i{width:14px;height:14px}
.ak .acts{display:flex;flex-wrap:wrap;align-items:center;gap:4px 14px}
.ak .acts .sp{flex:1}
.ak .ac{display:inline-flex;align-items:center;min-height:40px;font:600 calc(var(--fs,17px)*.82)/1.1 var(--ui);color:var(--e-ask-card-action);cursor:pointer}
.ak .pr{display:inline-flex;align-items:center;min-height:44px;padding:0 18px;border-radius:var(--br);background:var(--e-ask-card-primary);
color:var(--e-ask-card-primary-label);font:600 calc(var(--fs,17px)*.82)/1.1 var(--ui);cursor:pointer}
/* iPad and iPhone: a card with 22 pt corners beside the selection (iPhone: a sheet); capsule chips and field. */
.ak.p-apple{--kp:16px;--kr:22px;--chh:36px;--chr:999px;--fr:999px;--br:999px}
/* Android: a 16 dp card; suggestion chips with 8 dp corners; a filled text field with 16 dp corners. */
.ak.p-android{--kp:16px;--kr:16px;--chh:32px;--chr:8px;--fr:16px;--br:999px}
/* HarmonyOS: HDS popup shape, 20 vp corners; capsule chips, a capsule TextInput. */
.ak.p-harmony{--kp:16px;--kr:20px;--chh:36px;--chr:999px;--fr:999px;--br:999px}
"""

VARIANT_STATES = [("v-recording", "Ask during a recording (M12)")]

FORMULA = ('<svg viewBox="0 0 170 44" aria-hidden="true"><path d="M6 10h14 M13 10v22 M30 22h10 M30 27h10 M52 30c4-10 6-14 8-4 '
           's4 6 8-6 M72 10v24 M72 10l20 0 M80 14c-2 10 2 18 6 18 M98 22l4 12 6-26h34 M112 16v14 M106 30h14 M126 30l10-14 M126 16l10 14"/></svg>')


def head(rtl: bool) -> str:
    return f'<div class="hd">{SPARK}<span>{ar("Ask about this", rtl)}</span></div>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    parts = [head(rtl)]
    if state in ("rest", "hover", "pressed", "focused", "disabled"):
        chips = []
        for i, s in enumerate(("Explain this step", "Check my answer", "Make a flashcard")):
            mods = [state if i == 0 and state in ("hover", "pressed") else ""]
            chips.append(f'<span class="{classes("ch", *mods)}" role="button" data-press>{ar(s, rtl)}</span>')
        typed = state == "focused"
        val = (f'<span class="vl">{ar("Why is T squared?", rtl)}<i></i></span>' if typed
               else f'<span class="ph">{ar("Ask about the selection", rtl)}</span>')
        dis = not typed
        snd = (f'<span class="{classes("snd", dis and "dis")}" role="button" aria-label="{ar("Send", rtl)}"'
               f'{" aria-disabled=" + chr(34) + "true" + chr(34) if dis else ""}>{SEND}</span>')
        parts += [f'<div class="sg">{"".join(chips)}</div>',
                  f'<div class="{classes("fd", typed and "focused")}" role="textbox" aria-label="{ar("Ask about the selection", rtl)}">{val}{snd}</div>',
                  f'<div class="meta">{ar("Reads the recognized text and maths · On this device", rtl)}</div>']
    elif state == "v-recording":
        parts += [f'<div class="q">{ar("What did Sam say about the mass?", rtl)}</div>',
                  f'<div class="an">{ar("That the period does not depend on the mass, ", rtl)}'
                  f'<span class="src" role="link">{PLAY}{ar("at 4:10", rtl)}</span>.</div>',
                  f'<div class="meta">{ar("Reads the transcript so far and your notes · On this device", rtl)}</div>',
                  f'<div class="acts"><span class="ac" role="button">{ar("Copy", rtl)}</span>'
                  f'<span class="ac" role="button">{ar("Continue in Ask", rtl)}</span></div>']
    else:
        done = state == "answer"
        tail = ar(", so g = 4π²L / T². With your numbers, g ≈ 9.86 m/s².", rtl) if done else ""
        caret = "" if done else '<span class="caret" aria-hidden="true"></span>'
        parts += [f'<div class="q">{ar("Explain this step", rtl)}</div>',
                  f'<div class="an" aria-live="polite">{ar("Squaring both sides of T = 2π√(L/g) removes the root", rtl)}{tail}{caret}</div>']
        if done:
            parts += [f'<div class="meta">{ar("Reads the recognized text and maths · On this device", rtl)}</div>',
                      f'<div class="acts"><span class="ac" role="button">{ar("Copy", rtl)}</span>'
                      f'<span class="ac" role="button">{ar("Continue in Ask", rtl)}</span><span class="sp"></span>'
                      f'<span class="pr" role="button" data-press>{ar("Put on page", rtl)}</span></div>']
        else:
            parts.append(f'<div class="acts"><span class="ac" role="button">{ar("Stop", rtl)}</span></div>')
    tog = ' data-toggle="out"' if state == "rest" else ""
    card = (f'<div class="{classes("ak", f"p-{platform}")}" role="dialog" aria-label="{ar("Ask about this", rtl)}"{tog}>'
            f'{"".join(parts)}</div>')
    return f'<div class="ak-page"><div class="sel">{FORMULA}</div>{card}</div>'
