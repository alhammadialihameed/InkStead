# SPDX-License-Identifier: GPL-3.0-or-later
"""Tip: a raised bubble that points at what it explains, the tip pill, and the first-open hint over the page."""

from ._common import classes, esc

AR = {
    "Tip": "نصيحة",
    "Tap with two fingers to undo.": "انقر بإصبعين للتراجع.",
    "Squeeze the pencil for the Quick palette at its tip.": "اضغط على القلم لتظهر اللوحة السريعة عند طرفه.",
    "Turn off tips": "إيقاف النصائح",
    "Got it": "فهمت",
    "Show me": "أرني",
    "Close": "إغلاق",
    "Eraser": "الممحاة",
    "2 tips": "نصيحتان",
    "Write anywhere. Your notes save as you go.": "اكتب في أي مكان. تُحفظ ملاحظاتك أولًا بأول.",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.tp-stage{display:grid;justify-items:start;gap:0;width:100%;max-width:360px}
.tp-anchor{display:grid;place-items:center;width:44px;height:44px;margin-inline-start:18px;border-radius:10px;
background:var(--c-surface-sunken);color:var(--c-on-surface)}
.tp-anchor svg,.tp svg,.tp-pill svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.tp-anchor svg{width:24px;height:24px}
.tp{position:relative;display:grid;gap:4px;width:100%;max-width:var(--w);margin-top:12px;padding:var(--pad);border-radius:var(--r);
background:var(--e-tip-container);box-shadow:inset 0 0 0 1px var(--e-tip-edge),0 8px 24px rgba(0,0,0,.14);
font-size:calc(var(--fs,17px)*.88);line-height:1.4;color:var(--e-tip-text);transform-origin:32px -8px;
transition:transform .2s ease-out,opacity .2s ease-out}
[dir=rtl] .tp{transform-origin:calc(100% - 32px) -8px}
.tp-stage.out .tp{transform:scale(.94);opacity:0}
.tp::before{content:"";position:absolute;top:-7px;inset-inline-start:30px;width:12px;height:12px;background:var(--e-tip-container);
transform:rotate(45deg);box-shadow:-1px -1px 0 var(--e-tip-edge)}
.tp .lb{font-size:calc(var(--fs,17px)*.7);font-weight:700;letter-spacing:.05em;text-transform:uppercase;color:var(--e-tip-label)}
.tp .x{position:absolute;top:4px;inset-inline-end:4px;display:grid;place-items:center;width:36px;height:36px;border-radius:999px;
color:var(--e-tip-close);cursor:pointer}
.tp .x svg{width:18px;height:18px}
.tp .tx{padding-inline-end:28px}
.tp .acts{display:flex;flex-wrap:wrap;gap:4px 8px;align-items:center;margin-top:6px}
.tp .ac{position:relative;display:inline-flex;align-items:center;min-height:36px;padding:0 10px;border-radius:999px;font-weight:600;
color:var(--e-tip-action);white-space:nowrap;cursor:pointer}
.tp .ac.quiet{color:var(--e-tip-quiet-action);font-weight:500}
.tp .ac::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0}
.tp .ac.hover::after{opacity:.08}.tp .ac.pressed::after{opacity:.14}
.tp .ac.focused{outline:2px solid var(--e-tip-focus);outline-offset:2px}
.tp .ac.dis{color:var(--e-tip-action-disabled);cursor:default}
/* iPad and iPhone: TipKit's popover tip in our style, 16 pt corners; actions under a hairline, at the leading edge. */
.tp.p-apple{--w:320px;--pad:12px 14px 6px;--r:16px}
.tp.p-apple .acts{margin-inline:-14px;padding:4px 4px 0;box-shadow:inset 0 1px 0 var(--e-tip-divider)}
.tp.p-apple .ac.pressed{transform:scale(.97)}
/* Material 3 rich tooltip: 12 dp corners, a caret, title and text, text buttons at the start. */
.tp.p-android{--w:312px;--pad:12px 16px 8px;--r:12px}
.tp.p-android .ac{font-weight:500;padding:0 12px;min-height:40px;margin-inline-start:-12px}
.tp.p-android .ac+.ac{margin-inline-start:0}
/* HarmonyOS: a popup with an arrow, 16 vp corners; text buttons at the trailing end. */
.tp.p-harmony{--w:320px;--pad:12px 16px 8px;--r:16px}
.tp.p-harmony .acts{justify-content:flex-end}
.tp.p-harmony .ac{font-weight:500}
/* The tip pill: how many tips wait; a tap shows the next. */
.tp-pill{position:relative;display:inline-flex;align-items:center;gap:6px;min-height:32px;padding:0 14px 0 10px;border-radius:999px;
background:var(--e-tip-container);box-shadow:inset 0 0 0 1px var(--e-tip-edge),0 4px 12px rgba(0,0,0,.12);
font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui);color:var(--e-tip-text);cursor:pointer;transition:opacity .2s ease-out}
.tp-pill svg{width:18px;height:18px;color:var(--e-tip-label)}
.tp-pill.out{opacity:0}
/* The first-open hint: one line over the page until the first stroke. */
.tp-page{display:grid;place-items:center;width:100%;max-width:420px;min-height:150px;padding:16px;border-radius:8px;
background-color:var(--c-page);background-image:repeating-linear-gradient(to bottom,transparent 0 27px,var(--c-template-line) 27px 28px);
box-shadow:inset 0 0 0 1px var(--c-outline)}
.tp-hint{max-width:300px;padding:10px 16px;border-radius:20px;text-align:center;background:var(--e-tip-container);
box-shadow:inset 0 0 0 1px var(--e-tip-edge),0 4px 12px rgba(0,0,0,.12);font-size:calc(var(--fs,17px)*.88);line-height:1.35;
color:var(--e-tip-text);transition:opacity .2s ease-out}
.tp-page.out .tp-hint{opacity:0}
"""

CLOSE = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12 M18 6L6 18"/></svg>'
ERASER = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M8.5 19.5L3.9 14.9a1.5 1.5 0 0 1 0-2.1l8.9-8.9a1.5 1.5 0 0 1 '
          '2.1 0l5.2 5.2a1.5 1.5 0 0 1 0 2.1L12 19.5z M8.2 8.6l7.2 7.2 M12 19.5h8"/></svg>')
# lightbulb is not in design/icons yet: drawn here, 24 by 24, stroke 1.75.
BULB = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 18h6 M10 21h4 M8.5 14.5A6 6 0 1 1 15.5 14.5c-.7.6-1 1.4-1 '
        '2.2V17h-5v-.3c0-.8-.3-1.6-1-2.2z"/></svg>')

VARIANT_STATES = [("rest", "Raised bubble (decision 5)"), ("pill", "Tip pill"), ("hint", "First-open hint over the page")]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "pill":
        return f'<span class="tp-pill" role="button" data-toggle="out" data-press>{BULB}{ar("2 tips", rtl)}</span>'
    if state == "hint":
        return (f'<div class="tp-page" data-toggle="out"><div class="tp-hint" role="note">'
                f'{ar("Write anywhere. Your notes save as you go.", rtl)}</div></div>')
    palette = state == "disabled"
    text = "Squeeze the pencil for the Quick palette at its tip." if palette else "Tap with two fingers to undo."
    main = "Show me" if palette else "Got it"
    cls = classes("ac", state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused",
                  palette and "dis")
    dis = ' aria-disabled="true"' if palette else ""
    return (f'<div class="tp-stage" data-toggle="out"><span class="tp-anchor" aria-label="{ar("Eraser", rtl)}">{ERASER}</span>'
            f'<div class="{classes("tp", f"p-{platform}")}" role="dialog" aria-label="{ar("Tip", rtl)}">'
            f'<span class="lb">{ar("Tip", rtl)}</span><span class="tx">{ar(text, rtl)}</span>'
            f'<span class="x" role="button" aria-label="{ar("Close", rtl)}">{CLOSE}</span>'
            f'<div class="acts"><span class="ac quiet" role="button">{ar("Turn off tips", rtl)}</span>'
            f'<span class="{cls}" role="button"{dis} data-press>{ar(main, rtl)}</span></div></div></div>')
