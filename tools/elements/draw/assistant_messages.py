# SPDX-License-Identifier: GPL-3.0-or-later
"""Assistant messages: your message, an answer with numbered sources, voice notes, photos and typed notes."""

import math

from ._common import classes, esc

AR = {
    "What does the period depend on?": "على ماذا يعتمد الزمن الدوري؟",
    "Only on the length": "على الطول فقط",
    "and on g": "وعلى g",
    "not on the mass": "وليس على الكتلة",
    "Answered on this device": "أُجيب على هذا الجهاز",
    "Copy": "نسخ",
    "Insert": "إدراج",
    "Save as note": "حفظ كملاحظة",
    "Bring the stopwatch to Thursday's lab.": "أحضر ساعة الإيقاف إلى مختبر الخميس.",
    "10:42 · English · On this device": "١٠:٤٢ · الإنجليزية · على هذا الجهاز",
    "10:44": "١٠:٤٤",
    "Measure the string to the middle of the bob.": "قِس الخيط حتى منتصف الثقل.",
    "Leaves this device": "يغادر هذا الجهاز",
    "Answered by your engine (OpenAI)": "أجاب محركك (OpenAI)",
    "The period of a pendulum is 2π√(L/g).": "الزمن الدوري للبندول هو 2π√(L/g).",
    "It cites nothing from your notes.": "لا يستشهد بشيء من ملاحظاتك.",
    "Writing…": "جارٍ الكتابة…",
    "Source": "المصدر",
    "Play": "تشغيل",
    "Voice note": "ملاحظة صوتية",
    "Photo": "صورة",
    "Messages": "الرسائل",
}


VOICE_TEXT = "Bring the stopwatch to Thursday's lab."


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(s: str, rtl: bool) -> str:
    return s.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else s


# From design/icons: alert. Drawn here: play (24 by 24).
ALERT = ('<svg class="am-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4l9 16H3z M12 10v4 M12 17h.01"/></svg>')
PLAY = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M8 5.5v13l10-6.5z"/></svg>'


def wave(n: int, played: int, h: int = 22) -> str:
    bars = []
    for i in range(n):
        a = 4 + abs(math.sin(i * 1.3 + 1)) * (h - 8) * (0.4 + 0.6 * abs(math.cos(i * 0.5)))
        bars.append(f'<rect class="{"p" if i < played else "r"}" x="{i * 5}" y="{(h - a) / 2:.1f}" width="3" height="{a:.1f}" rx="1.5"/>')
    return (f'<svg class="wv" viewBox="0 0 {n * 5} {h}" preserveAspectRatio="none" aria-hidden="true">{"".join(bars)}</svg>')


CSS = """
.am{display:grid;gap:10px;width:100%;max-width:420px;padding:10px;font-family:var(--ui)}
.am .am-i{width:16px;height:16px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.am .msg{position:relative;max-width:85%;display:grid;gap:6px;padding:10px 14px;border-radius:var(--br);font:400 calc(var(--fs,17px)*.94)/1.45 var(--ui);
transition:opacity .2s ease-out,transform .2s ease-out}
.am .msg.out{opacity:0;transform:translateY(8px)}
.am .me{justify-self:end;background:var(--e-assistant-messages-mine);color:var(--e-assistant-messages-mine-text);border-end-end-radius:var(--tail)}
.am .ai{justify-self:start;background:var(--e-assistant-messages-answer);color:var(--e-assistant-messages-text);
box-shadow:inset 0 0 0 1px var(--e-assistant-messages-answer-edge);border-end-start-radius:var(--tail)}
.am .ai.pressed{background:var(--e-assistant-messages-highlight);transform:scale(.98)}
.am .src{display:inline-grid;place-items:center;min-width:20px;height:20px;margin:0 2px;padding:0 5px;border-radius:999px;vertical-align:1px;
background:var(--e-assistant-messages-source-fill);color:var(--e-assistant-messages-source);font:700 calc(var(--fs,17px)*.66)/1 var(--ui);cursor:pointer}
.am .src.hover{background:var(--e-assistant-messages-highlight)}
.am .src.focused{outline:2px solid var(--e-assistant-messages-focus);outline-offset:2px}
.am .meta{font:400 calc(var(--fs,17px)*.72)/1.3 var(--ui);color:var(--e-assistant-messages-meta)}
.am .acts{display:flex;flex-wrap:wrap;gap:4px 14px}
.am .acts span{display:inline-flex;align-items:center;min-height:32px;font:600 calc(var(--fs,17px)*.76)/1 var(--ui);color:var(--e-assistant-messages-action);cursor:pointer}
.am .acts.dis span{color:var(--e-assistant-messages-disabled);cursor:default}
.am .caret{display:inline-block;width:2px;height:1em;vertical-align:-2px;background:var(--e-assistant-messages-text);animation:am-blink 1s steps(1) infinite}
.stage.m-reduced .am .caret,.stage.m-eink .am .caret{animation:none}
@keyframes am-blink{50%{opacity:0}}
.am .msg.vn{width:85%}
.am .vp{display:flex;align-items:center;gap:10px;direction:ltr}
.am .vp .pl{display:grid;place-items:center;flex:none;width:36px;height:36px;border-radius:999px;background:var(--e-assistant-messages-play);
color:var(--e-assistant-messages-play-icon)}
.am .vp .pl svg{width:16px;height:16px;fill:currentColor}
.am .vp svg.wv{flex:1;min-width:60px;height:22px}
.am .vp svg rect.p{fill:var(--e-assistant-messages-played)}.am .vp svg rect.r{fill:var(--e-assistant-messages-wave)}
.am .vp .ln{font:500 calc(var(--fs,17px)*.72)/1 var(--ui);color:var(--e-assistant-messages-meta);font-variant-numeric:tabular-nums}
.am .photo{justify-self:start;display:grid;gap:4px}
.am .photo .pic{width:180px;height:120px;border-radius:var(--br);background:var(--c-page);box-shadow:inset 0 0 0 1px var(--e-assistant-messages-photo-edge);
display:grid;place-items:center;overflow:hidden}
.am .photo .pic svg{width:150px;height:80px}
.am .photo .pic path{fill:none;stroke:#1a1a1a;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.am .badge{justify-self:start;display:inline-flex;align-items:center;gap:6px;min-height:26px;padding:0 10px;border-radius:var(--bdr);
background:var(--e-assistant-messages-badge-fill);color:var(--e-assistant-messages-badge);font:600 calc(var(--fs,17px)*.72)/1.2 var(--ui)}
/* iPad and iPhone: bubbles with 18 pt corners and a smaller corner toward the sender. */
.am.p-apple{--br:18px;--tail:6px;--bdr:999px}
/* Android: Material 3 shapes, 20 dp corners with a 4 dp corner toward the sender; badge as an assist chip, 8 dp. */
.am.p-android{--br:20px;--tail:4px;--bdr:8px}
/* HarmonyOS: HDS bubbles with 16 vp corners and a 4 vp corner toward the sender. */
.am.p-harmony{--br:16px;--tail:4px;--bdr:999px}
"""


def src(n: int, rtl: bool, *mods: str) -> str:
    return (f'<span class="{classes("src", *mods)}" role="link" aria-label="{ar("Source", rtl)} {n}">'
            f'{num(str(n), rtl)}</span>')


def answer(state: str, rtl: bool) -> str:
    s1 = src(1, rtl, state == "hover" and "hover", state == "focused" and "focused")
    body = (f'<span>{ar("Only on the length", rtl)} {s1} {ar("and on g", rtl)} {src(2, rtl)}, '
            f'{ar("not on the mass", rtl)} {src(3, rtl)}.</span>')
    if state == "disabled":
        body = f'<span>{ar("Only on the length", rtl)} {src(1, rtl)} {ar("and on g", rtl)}<span class="caret"></span></span>'
        meta = f'<span class="meta">{ar("Writing…", rtl)}</span>'
    else:
        meta = f'<span class="meta">{ar("Answered on this device", rtl)}</span>'
    dis = state == "disabled"
    da = ' aria-disabled="true"' if dis else ""
    acts = (f'<div class="{classes("acts", dis and "dis")}">' +
            "".join(f'<span role="button"{da}>{ar(a, rtl)}</span>' for a in ("Copy", "Insert", "Save as note")) + "</div>")
    return (f'<div class="{classes("msg", "ai", state == "pressed" and "pressed")}" role="article" data-press>'
            f'{body}{meta}{acts}</div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    root = classes("am", f"p-{platform}")
    if state == "voice":
        voice = (f'<div class="msg ai vn" role="article" aria-label="{ar("Voice note", rtl)}"><div class="vp">'
                 f'<span class="pl" role="button" aria-label="{ar("Play", rtl)}">{PLAY}</span>{wave(26, 6)}'
                 f'<span class="ln">{num("0:12", rtl)}</span></div>'
                 f'<span>{ar(VOICE_TEXT, rtl)}</span>'
                 f'<span class="meta">{ar("10:42 · English · On this device", rtl)}</span></div>')
        photo = (f'<div class="photo" role="img" aria-label="{ar("Photo", rtl)}"><span class="pic"><svg viewBox="0 0 150 80" aria-hidden="true">'
                 f'<path d="M10 60c10-30 20-34 26-10s12 24 20 0 14-28 22-4 M90 20v44 M90 20l30 34 M86 64h10 M126 54a6 6 0 1 0 0 .1"/>'
                 f'</svg></span><span class="meta">{ar("10:44", rtl)}</span></div>')
        typed = f'<div class="msg me" role="article">{ar("Measure the string to the middle of the bob.", rtl)}</div>'
        return f'<div class="{root}" role="list" aria-label="{ar("Messages", rtl)}">{voice}{photo}{typed}</div>'
    tog = ' data-toggle="out"' if state == "rest" else ""
    mine = (f'<div class="msg me" role="article"{tog}>'
            f'{ar("What does the period depend on?", rtl)}</div>')
    if state == "external":
        ext = (f'<div class="msg ai" role="article"><span class="badge">{ALERT}{ar("Leaves this device", rtl)}</span>'
               f'<span>{ar("The period of a pendulum is 2π√(L/g).", rtl)}</span>'
               f'<span class="meta">{ar("Answered by your engine (OpenAI)", rtl)} · {ar("It cites nothing from your notes.", rtl)}</span></div>')
        return f'<div class="{root}" role="list" aria-label="{ar("Messages", rtl)}">{mine}{ext}</div>'
    return f'<div class="{root}" role="list" aria-label="{ar("Messages", rtl)}">{mine}{answer(state, rtl)}</div>'
