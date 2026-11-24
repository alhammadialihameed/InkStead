# SPDX-License-Identifier: GPL-3.0-or-later
"""Writing pad: a piece of paper to write on that saves nothing, with Clear. The onboarding practice strip,
the Check your pen page and the scratch area under a card in a review."""

from ._common import classes, esc

AR = {
    "Scratch area": "مساحة التجربة", "Not saved": "لا يُحفظ", "Clear": "مسح",
    "Try the answer here": "جرّب الإجابة هنا",
    "Practice": "تمرّن", "Write anything here": "اكتب أي شيء هنا",
    "Check your pen": "اختبر قلمك", "Write to see the readings": "اكتب لترى القراءات",
    "Pressure": "الضغط", "Tilt": "الميل", "Speed": "السرعة",
    "0.62": "٠٫٦٢", "38°": "٣٨°", "12 cm/s": "١٢ سم/ث", "–": "–",
}
INK = {False: "length and g", True: "الطول و g"}
HELLO = {False: "Hello, Inkstead", True: "مرحبًا Inkstead"}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.wp{width:100%;max-width:420px;display:grid;gap:8px}
.wp-h{display:flex;align-items:center;gap:10px;min-height:32px}
.wp-h b{font:600 calc(var(--fs,17px)*.88)/1.25 var(--ui);color:var(--e-writing-pad-title)}
.wp-h .ns{font:400 calc(var(--fs,17px)*.76)/1.25 var(--ui);color:var(--e-writing-pad-note)}
.wp-clear{position:relative;margin-inline-start:auto;display:inline-flex;align-items:center;min-height:44px;padding:0 6px;border-radius:8px;
font:600 calc(var(--fs,17px)*.88)/1.2 var(--ui);color:var(--e-writing-pad-clear);cursor:pointer}
.wp-clear::after{content:"";position:absolute;inset:6px 0;border-radius:8px;background:var(--e-writing-pad-clear);opacity:0;transition:opacity .12s}
.wp-clear.hover::after{opacity:.08}.wp-clear.pressed::after{opacity:.14}
.wp-clear.focused{outline:2px solid var(--e-writing-pad-focus);outline-offset:-2px}
.wp-clear.dis{color:var(--e-writing-pad-disabled);cursor:default}
.wp-paper{position:relative;min-height:var(--ph,150px);border-radius:var(--r);overflow:hidden;
background-color:var(--e-writing-pad-paper);box-shadow:inset 0 0 0 1px var(--e-writing-pad-edge);
background-image:repeating-linear-gradient(to bottom,transparent 0 35px,var(--e-writing-pad-line) 35px 36px);background-position:0 6px}
.wp-ph{position:absolute;top:14px;inset-inline-start:16px;font:400 calc(var(--fs,17px)*.94)/1.3 var(--ui);color:var(--e-writing-pad-placeholder);
transition:opacity .2s}
.wp-ink{position:absolute;top:8px;inset-inline-start:16px;font:400 calc(var(--fs,17px)*1.45)/1.4 "Bradley Hand","Segoe Print","Noto Sans Arabic",cursive;
color:var(--e-writing-pad-ink);white-space:nowrap;transition:opacity .2s}
.wp-paper.empty .wp-ink{opacity:0}
.wp-paper:not(.empty) .wp-ph{opacity:0}
.wp-strip{--ph:76px}
.wp-strip .wp-paper{background-image:linear-gradient(to bottom,transparent 54px,var(--e-writing-pad-line) 54px 55px,transparent 55px)}
.wp-strip .wp-ph{top:28px}.wp-strip .wp-ink{top:18px}
.wp-read{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px}
.wp-read span{display:grid;gap:2px;font:400 calc(var(--fs,17px)*.76)/1.25 var(--ui);color:var(--e-writing-pad-note)}
.wp-read b{font:600 var(--fs,17px)/1.2 var(--ui);color:var(--e-writing-pad-title);font-variant-numeric:tabular-nums}
.wp-meter{height:4px;border-radius:2px;background:var(--e-writing-pad-meter-track);overflow:hidden}
.wp-meter i{display:block;height:100%;width:62%;background:var(--e-writing-pad-meter)}
.wp-check{--ph:190px}
/* iPad and iPhone: 12 pt corners, paper with ruled lines; Clear is a plain text button. */
.wp.p-apple{--r:12px}
/* Material 3: 12 dp corners, Clear is a TextButton with its state layer. */
.wp.p-android{--r:12px}.wp.p-android .wp-clear{border-radius:999px;padding:0 12px}.wp.p-android .wp-clear::after{border-radius:999px}
/* HarmonyOS: 16 vp corners; Clear is a text Button. */
.wp.p-harmony{--r:16px}
"""

VARIANT_STATES = [
    ("v-strip", "Practice strip (first run)"),
]


def _clear(rtl, mod="", dis=False):
    aria = ' aria-disabled="true"' if dis else ""
    return f'<span class="{classes("wp-clear", mod, dis and "dis")}" role="button"{aria} data-press>{ar("Clear", rtl)}</span>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = f"p-{platform}"
    mod = state if state in ("hover", "pressed", "focused") else ""
    if state == "v-strip":
        head = f'<div class="wp-h"><b>{ar("Practice", rtl)}</b><span class="ns">{ar("Not saved", rtl)}</span>{_clear(rtl)}</div>'
        paper = (f'<div class="wp-paper"><span class="wp-ph">{ar("Write anything here", rtl)}</span>'
                 f'<span class="wp-ink">{esc(HELLO[rtl])}</span></div>')
        return f'<div class="{classes("wp", "wp-strip", p)}">{head}{paper}</div>'
    if state in ("check", "v-check"):
        head = f'<div class="wp-h"><b>{ar("Check your pen", rtl)}</b><span class="ns">{ar("Not saved", rtl)}</span>{_clear(rtl)}</div>'
        paper = (f'<div class="wp-paper"><span class="wp-ph">{ar("Write to see the readings", rtl)}</span>'
                 f'<span class="wp-ink">{esc(HELLO[rtl])}</span></div>')
        reads = (f'<div class="wp-read"><span>{ar("Pressure", rtl)}<b>{ar("0.62", rtl)}</b><span class="wp-meter"><i></i></span></span>'
                 f'<span>{ar("Tilt", rtl)}<b>{ar("38°", rtl)}</b></span><span>{ar("Speed", rtl)}<b>{ar("12 cm/s", rtl)}</b></span></div>')
        return f'<div class="{classes("wp", "wp-check", p)}">{head}{paper}{reads}</div>'
    empty = state in ("empty", "disabled")
    data = ' data-toggle="empty"' if state == "written" else ""
    head = (f'<div class="wp-h"><b>{ar("Scratch area", rtl)}</b><span class="ns">{ar("Not saved", rtl)}</span>'
            f'{_clear(rtl, mod, dis=state == "disabled")}</div>')
    paper = (f'<div class="{classes("wp-paper", empty and "empty")}"{data} role="img" aria-label="{ar("Scratch area", rtl)}">'
             f'<span class="wp-ph">{ar("Try the answer here", rtl)}</span><span class="wp-ink">{esc(INK[rtl])}</span></div>')
    return f'<div class="{classes("wp", p)}">{head}{paper}</div>'
