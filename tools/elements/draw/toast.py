# SPDX-License-Identifier: GPL-3.0-or-later
"""Toast: a short note after an action, in inverted colors at the bottom centre, with at most one action."""

from ._common import classes, esc

AR = {
    "Saved to Files.": "تم الحفظ في الملفات.",
    "Moved 3 items to the trash.": "نُقلت ٣ عناصر إلى سلة المهملات.",
    "Undo": "تراجع",
    "Undoing…": "جارٍ التراجع…",
    "Saved as “Lab 4 (2)”.": "حُفظ باسم “Lab 4 (2)”.",
    "Rename": "إعادة التسمية",
    "Exported “Physics.pdf”.": "تم تصدير “Physics.pdf”.",
    "Open": "فتح",
    "Closed “Physics”.": "تم إغلاق “الفيزياء”.",
    "Reopen": "إعادة الفتح",
    "Swipe again to go back": "اسحب مرة أخرى للرجوع",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.ts-wrap{display:flex;justify-content:center;width:100%;padding:8px 0}
.ts{position:relative;display:inline-flex;align-items:center;gap:8px;max-width:100%;min-height:var(--h);padding:var(--pad);
border-radius:var(--r);background:var(--e-toast-container);color:var(--e-toast-text);font-size:var(--fs,15px);line-height:1.3;
box-shadow:0 6px 20px rgba(0,0,0,.22);transition:transform .2s ease-out,opacity .2s ease-out}
.ts-wrap.out .ts{transform:translateY(18px);opacity:0}
.ts .tx{min-width:0;padding-block:8px}
.ts .ac{position:relative;flex:none;display:inline-flex;align-items:center;min-height:36px;padding:0 12px;border-radius:999px;
font-weight:600;color:var(--e-toast-action);white-space:nowrap;cursor:pointer}
.ts .ac::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0}
.ts .ac.hover::after{opacity:.12}.ts .ac.pressed::after{opacity:.2}
.ts .ac.focused{outline:2px solid var(--e-toast-focus);outline-offset:2px}
/* iPad and iPhone: our own capsule, bottom centre above the pen tray, 48 pt; the action is a capsule button. */
.ts.p-apple{--h:48px;--pad:0 6px 0 18px;--r:999px}
.ts.p-apple.plain{--pad:0 18px}
.ts.p-apple .ac{text-decoration:underline;text-underline-offset:3px}
.ts.p-apple .ac.pressed{transform:scale(.97)}
/* Material 3 Snackbar: 4 dp corners, 48 dp, 14 sp; a text button at the trailing end. */
.ts.p-android{--h:48px;--pad:0 8px 0 16px;--r:4px;font-size:calc(var(--fs,15px)*.94);justify-content:space-between;width:100%;max-width:560px}
.ts.p-android.plain{--pad:0 16px}
.ts.p-android .ac{padding:0 12px;border-radius:20px;font-weight:500;min-height:40px}
/* HarmonyOS: the HDS toast, a capsule 36 vp tall, 14 fp, 80 vp above the bottom; ours adds a text button when there is an action. */
.ts.p-harmony{--h:36px;--pad:0 4px 0 16px;--r:999px;font-size:calc(var(--fs,15px)*.94)}
.ts.p-harmony.plain{--pad:0 16px}
.ts.p-harmony .tx{padding-block:6px}
.ts.p-harmony .ac{min-height:32px;font-weight:500}
"""

# variant -> (text, action)
CONTENT = {
    "plain": ("Saved to Files.", None),
    "undo": ("Moved 3 items to the trash.", "Undo"),
    "rename": ("Saved as “Lab 4 (2)”.", "Rename"),
    "open": ("Exported “Physics.pdf”.", "Open"),
    "reopen": ("Closed “Physics”.", "Reopen"),
    "back": ("Swipe again to go back", None),
    "disabled": ("Undoing…", None),
}

VARIANT_STATES = [
    ("plain", "Plain"), ("undo", "With Undo"), ("rename", "With one action: Rename"),
    ("open", "With one action: Open"), ("reopen", "With one action: Reopen"),
    ("back", "Back-gesture toast (HarmonyOS, P7)"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    variant = {"hover": "undo", "pressed": "undo", "focused": "undo"}.get(state, state)
    text, action = CONTENT[variant]
    if variant == "back":
        platform = "harmony"  # HarmonyOS only (P7): Android shows the predictive back preview.
    ac = ""
    if action:
        cls = classes("ac", state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused")
        ac = f'<span class="{cls}" role="button" data-press>{ar(action, rtl)}</span>'
    return (f'<div class="ts-wrap" data-toggle="out"><div class="{classes("ts", f"p-{platform}", not action and "plain")}" '
            f'role="status"><span class="tx">{ar(text, rtl)}</span>{ac}</div></div>')
