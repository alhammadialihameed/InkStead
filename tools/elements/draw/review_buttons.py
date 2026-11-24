# SPDX-License-Identifier: GPL-3.0-or-later
"""Review buttons: the four ratings under a turned card, each with when the card comes back."""

from ._common import classes, esc

AR = {
    "Again": "مجددًا", "Hard": "صعب", "Good": "جيد", "Easy": "سهل",
    "1 min": "١ د", "6 min": "٦ د", "1 day": "يوم", "4 days": "٤ أيام",
    "Not saved": "لا يُحفظ",
}

RATINGS = [("Again", "1 min", "1"), ("Hard", "6 min", "2"), ("Good", "1 day", "3"), ("Easy", "4 days", "4")]


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.rb{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:var(--gap);width:100%;max-width:440px}
.rb-b{position:relative;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px;min-height:var(--h);
padding:6px 4px;border-radius:var(--r);background:var(--e-review-buttons-fill);box-shadow:inset 0 0 0 1px var(--e-review-buttons-edge);
cursor:pointer;transition:transform .12s ease-out}
.rb-b::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0;transition:opacity .12s;pointer-events:none}
.rb-b b{font:600 var(--fs,17px)/1.2 var(--ui);color:var(--e-review-buttons-label)}
.rb-b small{font:500 calc(var(--fs,17px)*.72)/1.2 var(--ui);color:var(--e-review-buttons-interval);font-variant-numeric:tabular-nums}
.rb-b kbd{position:absolute;top:5px;inset-inline-start:8px;font:500 calc(var(--fs,17px)*.6)/1 var(--ui);color:var(--e-review-buttons-interval)}
.rb-b.main{background:var(--e-review-buttons-main-fill);box-shadow:none}
.rb-b.main b,.rb-b.main small,.rb-b.main kbd{color:var(--e-review-buttons-main-label)}
.rb-b.hover::after{opacity:.06}.rb-b.pressed::after{opacity:.1}
.rb-b.focused{outline:2px solid var(--e-review-buttons-focus);outline-offset:2px}
.rb.dis .rb-b{background:var(--e-review-buttons-disabled-fill);box-shadow:inset 0 0 0 1px var(--e-review-buttons-disabled-edge);cursor:default}
.rb.dis .rb-b b,.rb.dis .rb-b small,.rb.dis .rb-b kbd{color:var(--e-review-buttons-disabled-label)}
.rb.dis .rb-b.main{box-shadow:none}
.rb.nokey kbd{display:none}
.rb.hidden small{display:none}
/* iPad and iPhone: four equal buttons 56 pt tall with 14 pt corners, as Show answer; pressing scales to 0.97 (InkButtonStyle). */
.rb.p-apple{--gap:8px;--h:56px;--r:14px}
.rb.p-apple .rb-b.pressed{transform:scale(.97)}
/* Material 3 Expressive: a button group of four medium buttons (56 dp), full round; the pressed one squeezes its shape. */
.rb.p-android{--gap:6px;--h:56px;--r:28px}
.rb.p-android .rb-b.pressed{border-radius:14px}
.rb.p-android .rb-b b{font-weight:500;font-size:calc(var(--fs,17px)*.94)}
/* HarmonyOS: capsule buttons 48 vp tall; the press effect darkens. */
.rb.p-harmony{--gap:8px;--h:48px;--r:24px}
.rb.p-harmony .rb-b b{font-weight:500}
"""

VARIANT_STATES = [
    ("v-keys", "With a keyboard: 1 to 4"),
    ("v-hidden", "Intervals hidden (setting off)"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    dis = state == "disabled"
    cls = classes("rb", f"p-{platform}", dis and "dis", state != "v-keys" and "nokey", state == "v-hidden" and "hidden")
    out = []
    for i, (name, interval, key) in enumerate(RATINGS):
        main = name == "Good"
        mod = ""
        if state == "hover" and name == "Hard":
            mod = "hover"
        if state in ("pressed", "focused") and main:
            mod = state
        label = f"{ar(name, rtl)}, {ar(interval, rtl)}"
        aria = f'role="button" aria-label="{label}"' + (' aria-disabled="true"' if dis else "")
        press = " data-press" if main and not dis else ""
        out.append(f'<span class="{classes("rb-b", main and "main", mod)}" {aria}{press}><kbd>{key}</kbd>'
                   f'<b>{ar(name, rtl)}</b><small>{ar(interval, rtl)}</small></span>')
    return f'<div class="{cls}" role="group">{"".join(out)}</div>'
