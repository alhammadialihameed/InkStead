# SPDX-License-Identifier: GPL-3.0-or-later
"""Toast stack: at most two toasts; the older steps back behind the new one and fades."""

from ._common import classes, esc

AR = {"Moved 3 items to the trash.": "نُقلت ٣ عناصر إلى سلة المهملات.", "Deleted page 12.": "حُذفت الصفحة ١٢.",
      "Undo": "تراجع", "Undoing…": "جارٍ التراجع…"}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.tk{position:relative;display:grid;justify-items:center;width:100%;padding:22px 0 8px;font-size:var(--fs,15px)}
.tk .ts{grid-area:1/1;position:relative;display:inline-flex;align-items:center;gap:8px;max-width:100%;min-height:48px;
padding:0 6px 0 18px;border-radius:999px;background:var(--e-toast-stack-container);color:var(--e-toast-stack-text);line-height:1.3;
box-shadow:0 12px 28px -10px rgba(10,14,30,.45);transition:transform 320ms cubic-bezier(.2,.8,.2,1),opacity 320ms cubic-bezier(.2,.8,.2,1)}
.tk .ts.plain{padding:0 18px}
.tk .ts .tx{padding-block:8px}
.tk .ts.back{background:var(--e-toast-stack-behind);transform:translateY(-10px) scale(.94);opacity:.5;pointer-events:none}
.tk .ac{position:relative;display:inline-flex;align-items:center;min-height:36px;padding:0 12px;border-radius:999px;font-weight:600;
color:var(--e-toast-stack-action);cursor:pointer}
/* E-ink: accent-inverse is the text color there, so the underline keeps the action reading as a button. */
.t-eink .tk .ac{text-decoration:underline;text-underline-offset:3px}
.tk .ac::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0}
.tk .ac.hover::after{opacity:.12}.tk .ac.pressed::after{opacity:.2}
.tk .ac.focused{outline:2px solid var(--e-toast-stack-focus);outline-offset:2px}
.tk .ts.next{transform:translateY(24px);opacity:0;pointer-events:none}
.tk.more .ts.next{transform:none;opacity:1;pointer-events:auto}
.tk.more .ts.front{background:var(--e-toast-stack-behind);transform:translateY(-10px) scale(.94);opacity:.5;pointer-events:none}
.stage.m-reduced .tk .ts.back,.stage.m-eink .tk .ts.back,.stage.m-reduced .tk.more .ts.front,.stage.m-eink .tk.more .ts.front{opacity:0}
.tk .ts.p-android{border-radius:4px;padding:0 8px 0 16px;justify-content:space-between;min-width:280px}
.tk .ts.p-android .ac{border-radius:20px}
"""


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    action = None if state == "disabled" else "Undo"
    text = "Undoing…" if state == "disabled" else "Deleted page 12."
    ac = ""
    if action:
        cls = classes("ac", state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused")
        ac = f'<span class="{cls}" role="button" data-press>{ar(action, rtl)}</span>'
    back = ""
    if state in ("two", "hover", "pressed", "focused"):
        back = (f'<div class="{classes("ts", "back", f"p-{platform}")}" aria-hidden="true">'
                f'<span class="tx">{ar("Moved 3 items to the trash.", rtl)}</span></div>')
    first = "Moved 3 items to the trash." if state == "one" else text
    front = (f'<div class="{classes("ts", "front", f"p-{platform}", not action and "plain")}" role="status">'
             f'<span class="tx">{ar(first, rtl)}</span>{ac}</div>')
    # The motion stage: tapping brings a second toast up in front while this one steps back.
    nxt = ""
    if state == "one":
        nxt = (f'<div class="{classes("ts", "next", f"p-{platform}")}" aria-hidden="true">'
               f'<span class="tx">{ar("Deleted page 12.", rtl)}</span><span class="ac">{ar("Undo", rtl)}</span></div>')
    return f'<div class="tk" data-toggle="more">{back}{front}{nxt}</div>'
