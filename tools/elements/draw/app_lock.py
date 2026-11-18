# SPDX-License-Identifier: GPL-3.0-or-later
"""App lock: the lock screen, Face ID failed, the app switcher shield and the locked notebook tab."""

from ._common import classes, esc

AR = {
    "Inkstead is locked": "Inkstead مقفل",
    "Your notes stay hidden until you unlock.": "تبقى ملاحظاتك مخفية حتى تفتح القفل.",
    "Unlock with Face ID": "فتح بـ Face ID",
    "Unlock": "فتح القفل",
    "Unlock with face": "فتح بالوجه",
    "Use passcode": "استخدام رمز الدخول",
    "Use PIN": "استخدام رمز PIN",
    "Quick note": "ملاحظة سريعة",
    "Face ID didn't match. Try again, or use your passcode.": "لم يتطابق Face ID. حاول مرة أخرى، أو استخدم رمز الدخول.",
    "Too many tries. Use your passcode.": "محاولات كثيرة. استخدم رمز الدخول.",
    "Inkstead": "Inkstead",
    "Journal": "اليوميات",
    "Physics lab": "مختبر الفيزياء",
    "Locked notebook": "دفتر مقفل",
    "This notebook locked again.": "قُفل هذا الدفتر مرة أخرى.",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.al{width:100%;max-width:330px;min-width:0;display:grid;justify-items:center;gap:10px;padding:18px 12px;text-align:center;font-family:var(--ui);
color:var(--e-app-lock-title)}
.al svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.al-tile{width:64px;height:64px;border-radius:var(--r-tile);display:grid;place-items:center;background:var(--e-app-lock-tile);
box-shadow:inset 0 0 0 1px var(--e-app-lock-tile-edge);color:var(--e-app-lock-icon);transition:background .2s,box-shadow .2s}
.al-tile svg{width:30px;height:30px}
.al-tile.bad{background:var(--e-app-lock-failed-tile);box-shadow:inset 0 0 0 1.5px var(--e-app-lock-failed-icon);color:var(--e-app-lock-failed-icon)}
.stage:not(.m-reduced):not(.m-eink) .al-tile.bad{animation:al-shake .3s ease-out}
@keyframes al-shake{25%{transform:translateX(-6px)}50%{transform:translateX(5px)}75%{transform:translateX(-3px)}}
.al h5{margin:0;font:600 calc(var(--fs,17px)*1.18)/1.25 var(--ui)}
.al p{margin:0;font-size:calc(var(--fs,17px)*.82);line-height:1.4;color:var(--e-app-lock-text);max-width:260px}
.al-b{display:inline-flex;align-items:center;justify-content:center;gap:8px;min-height:var(--bh);padding:6px 20px;max-width:100%;border-radius:999px;
font:600 calc(var(--fs,17px)*.88)/1.2 var(--ui);background:var(--e-app-lock-unlock-fill);color:var(--e-app-lock-unlock-label);
transition:transform .12s ease-out;position:relative}
.al-b svg{width:20px;height:20px}
.al-b.hover::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-app-lock-unlock-label);opacity:.08}
.al-b.pressed{transform:scale(.97)}
.al-b.focused{outline:2px solid var(--e-app-lock-focus);outline-offset:2px}
.al-b.dis{background:var(--e-app-lock-disabled-fill);color:var(--e-app-lock-disabled)}
.al-q{display:inline-flex;align-items:center;min-height:40px;padding:0 12px;border-radius:999px;font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui);
color:var(--e-app-lock-quiet)}
.al-acts{display:grid;justify-items:center;gap:2px;margin-top:4px}
/* The app switcher shield: only the mark, nothing of the library. */
.al-shield{width:100%;max-width:220px;aspect-ratio:3/4;border-radius:var(--r-tile);display:grid;place-items:center;align-content:center;gap:8px;
background:var(--e-app-lock-screen);box-shadow:inset 0 0 0 1px var(--e-app-lock-tile-edge),0 8px 24px rgba(0,0,0,.18)}
.al-shield svg{width:56px;height:56px;color:var(--e-app-lock-mark);stroke-width:1.5}
.al-shield b{font:600 calc(var(--fs,17px)*.82)/1 var(--ui);color:var(--e-app-lock-title)}
/* Locked notebook tab: the tab title hidden, the page replaced by the lock. */
.al-tabs{width:100%;display:flex;gap:2px;padding:4px 4px 0;border-radius:12px 12px 0 0;background:var(--e-app-lock-tab-strip)}
.al-tab{display:flex;align-items:center;gap:6px;flex:1 1 0;width:0;max-width:150px;min-width:0;height:36px;padding:0 10px;border-radius:10px 10px 0 0;
font-size:calc(var(--fs,17px)*.76);color:var(--e-app-lock-tab-muted);white-space:nowrap;overflow:hidden}
.al-tab svg{width:15px;height:15px}
.al-tab.act{background:var(--e-app-lock-tab);color:var(--e-app-lock-tab-label);font-weight:600;
box-shadow:inset 0 0 0 1px var(--e-app-lock-tab-edge);clip-path:inset(-2px -2px 0 -2px)}
.al-tabbody{width:100%;display:grid;justify-items:center;gap:10px;padding:18px 12px 20px;background:var(--e-app-lock-tab);
box-shadow:inset 0 0 0 1px var(--e-app-lock-tab-edge);border-radius:0 0 12px 12px;margin-top:-10px}
.al.tab{padding-top:0;gap:0}
/* iPad and iPhone: an 18 pt squircle tile, 50 pt Unlock capsule. */
.al.p-apple{--r-tile:18px;--bh:50px}
/* Material 3: a 16 dp tile and a 40 dp filled button; BiometricPrompt is the system's sheet. */
.al.p-android{--r-tile:16px;--bh:40px}
/* HarmonyOS: a 20 vp tile and a 40 vp capsule; the face or fingerprint prompt is the system's. */
.al.p-harmony{--r-tile:20px;--bh:40px}
"""

I = {
    "lock": '<path d="M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"/>',
    # Drawn here (not in design/icons): Face ID, fingerprint, face, the Inkstead mark.
    "faceid": '<path d="M4 8V5.5A1.5 1.5 0 0 1 5.5 4H8 M16 4h2.5A1.5 1.5 0 0 1 20 5.5V8 M20 16v2.5a1.5 1.5 0 0 1-1.5 1.5H16 '
              'M8 20H5.5A1.5 1.5 0 0 1 4 18.5V16 M9 9.5v1.5 M15 9.5v1.5 M12 9.5v4h-1 M9.5 16a3.5 3.5 0 0 0 5 0"/>',
    "finger": '<path d="M7.5 6.5a7 7 0 0 1 11.5 5.5c0 2-.3 4-1 6 M5 10a7 7 0 0 0-.2 1.8c0 1.8-.4 3.4-1 4.7 M9 12a3 3 0 0 1 6 0c0 '
              '3-.6 5.5-1.8 8 M12 12c0 3.5-.8 6.5-2.6 9 M8 20.5c1-1.5 1.4-3 1.6-5"/>',
    "face": '<path d="M12 3.5a8.5 8.5 0 1 0 0 17a8.5 8.5 0 1 0 0-17z M9 10v1 M15 10v1 M9 15a4 4 0 0 0 6 0"/>',
    "mark": '<path d="M5 5.5h14v13H5z M14.5 8.2a1.2 1.2 0 0 1 1.7 1.7L11 15.1l-2.2.5.5-2.2z"/>',
    "book": '<path d="M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17"/>',
}


def ic(name: str) -> str:
    return f'<svg viewBox="0 0 24 24" aria-hidden="true">{I[name]}</svg>'


VARIANT_STATES = [("locked", "Lock screen"), ("failed", "Face ID failed"), ("shield", "App switcher shield"),
                  ("tab", "Locked notebook tab")]

UNLOCK = {"apple": ("faceid", "Unlock with Face ID", "Use passcode"), "android": ("finger", "Unlock", "Use PIN"),
          "harmony": ("face", "Unlock with face", "Use PIN")}


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    root = classes("al", f"p-{platform}", state == "tab" and "tab")
    icon, unlock, fallback = UNLOCK[platform]
    if state == "shield":
        return (f'<div class="{root}"><div class="al-shield" role="img" aria-label="{tr("Inkstead", rtl)}">{ic("mark")}'
                f'<b>{tr("Inkstead", rtl)}</b></div></div>')
    bcls = classes("al-b", state == "pressed" and "pressed", state == "focused" and "focused", state == "hover" and "hover",
                   state == "disabled" and "dis")
    dis = ' aria-disabled="true"' if state == "disabled" else ""
    button = f'<span class="{bcls}" role="button"{dis} data-press>{ic(icon)}{tr(unlock, rtl)}</span>'
    if state == "tab":
        tabs = (f'<div class="al-tabs"><span class="al-tab">{ic("book")}{tr("Physics lab", rtl)}</span>'
                f'<span class="al-tab act">{ic("lock")}{tr("Locked notebook", rtl)}</span></div>')
        body = (f'<div class="al-tabbody"><span class="al-tile">{ic("lock")}</span>'
                f'<p>{tr("This notebook locked again.", rtl)}</p>{button}</div>')
        return f'<div class="{root}">{tabs}{body}</div>'
    bad = state in ("failed", "disabled")
    if state == "failed":
        line = "Face ID didn't match. Try again, or use your passcode."
    elif state == "disabled":
        line = "Too many tries. Use your passcode."
    else:
        line = "Your notes stay hidden until you unlock."
    if platform != "apple":
        line = line.replace("Face ID", "Your face" if platform == "harmony" else "Fingerprint").replace("passcode", "PIN")
    tile = classes("al-tile", bad and "bad")
    return (f'<div class="{root}"><span class="{tile}" data-toggle="bad">{ic("lock")}</span>'
            f'<h5>{tr("Inkstead is locked", rtl)}</h5><p>{tr(line, rtl)}</p><div class="al-acts">{button}'
            f'<span class="al-q" role="button">{tr(fallback, rtl)}</span><span class="al-q" role="button">'
            f'{tr("Quick note", rtl)}</span></div></div>')
