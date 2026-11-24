# SPDX-License-Identifier: GPL-3.0-or-later
"""Control Center control: Quick note in iOS Control Center and as an Android Quick Settings tile.
HarmonyOS Control Panel has no entry for apps."""

from ._common import classes, esc

AR = {
    "Quick note": "ملاحظة سريعة",
    "Inkstead": "Inkstead",
    "Wi-Fi": "Wi-Fi",
    "Internet": "الإنترنت",
    "Bluetooth": "بلوتوث",
    "WLAN": "WLAN",
    "Flashlight": "المصباح",
    "Inkstead · Quick note": "Inkstead · ملاحظة سريعة",
    "Opens one blank note, also while locked.": "تفتح ملاحظة فارغة واحدة، حتى والجهاز مقفل.",
    "No entry for apps here: Quick note stays on the lock screen and the home screen card.":
        "لا مكان للتطبيقات هنا: تبقى الملاحظة السريعة على شاشة القفل وبطاقة الشاشة الرئيسية.",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PATHS = {
    "pen": "M17.5 3.6a2.1 2.1 0 0 1 3 3L9 18.1l-4 1 1-4z M15.4 5.7l3 3",
    "lock": "M6.5 10.5h11v9h-11z M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5",
    # Not in design/icons, drawn here as 24 by 24 line icons: Wi-Fi (the canvas path), Bluetooth, flashlight.
    "wifi": "M2.5 9.2a14 14 0 0 1 19 0 M5.6 12.5a9.5 9.5 0 0 1 12.8 0 M8.7 15.7a5 5 0 0 1 6.6 0 M12 19.2v.1",
    "bt": "M7 7.5l10 9-5 4.5v-18l5 4.5-10 9",
    "flash": "M8.5 3.5h7l-1 5h-5z M9.5 8.5h5v12h-5z M12 12v3",
}


def ic(name: str) -> str:
    return f'<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.ccw{display:grid;gap:10px;width:100%;max-width:340px;font-size:var(--fs,15px);line-height:1.25}
.ccw svg.ic{flex:none;width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.ccg{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:10px}
.cct{position:relative;display:flex;align-items:center;gap:10px;min-width:0;min-height:var(--th);padding:0 12px;border-radius:var(--tr);
background:var(--e-control-center-control-tile);color:var(--e-control-center-control-title);transition:transform .2s var(--spring)}
.cct.wide{grid-column:span 2}
.cct.small{justify-content:center;padding:0}
.cct .lb{display:grid;min-width:0}
.cct .lb b{font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.cct .lb small{font-size:.8em;color:var(--e-control-center-control-subtitle)}
.cct.ours .ic{color:var(--e-control-center-control-symbol)}
.cct.other{color:var(--e-control-center-control-subtitle)}
.cct::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0}
.cct.pressed{transform:scale(.95)}.cct.pressed::after{opacity:.1}
.cct.focused{outline:2px solid var(--e-control-center-control-focus);outline-offset:2px}
.ccw .note{font-size:.84em;color:var(--c-on-surface-muted)}
.ccw .note .ic{width:16px;height:16px;vertical-align:-3px;margin-inline-end:4px}
/* iOS 18 and later: Control Center modules, the 2 by 1 control with symbol, title and subtitle. The system draws the platter
   (glass on iOS 26), the text and the on look; our symbol takes our tint. */
.ccw.p-apple{--th:64px;--tr:32px}
.ccw.p-apple .cct.small{border-radius:50%;aspect-ratio:1;min-height:0}
/* Android Quick Settings: rounded tiles two to a row, icon, label and secondary label; an active tile is filled by the system. */
.ccw.p-android{--th:64px;--tr:20px}
.ccw.p-android .ccg{grid-template-columns:repeat(2,minmax(0,1fr))}
.ccw.p-android .cct.small{justify-content:flex-start;padding:0 14px}
.ccw.p-android .cct.on{background:var(--e-control-center-control-active);color:var(--e-control-center-control-active-label)}
.ccw.p-android .cct.on .ic,.ccw.p-android .cct.on .lb small{color:var(--e-control-center-control-active-label)}
.ccw.p-android .cct .lb b{font-weight:500}
/* HarmonyOS Control Panel: system switches only, no entry for apps. */
.ccw.p-harmony{--th:56px;--tr:16px}
.ccw.p-harmony .ccg{grid-template-columns:repeat(2,minmax(0,1fr))}
.ccw.p-harmony .cct.small{justify-content:flex-start;padding:0 14px}
"""


def tile(icon: str, label: str, rtl: bool, cls: str = "", sub: str = "", ours: bool = False) -> str:
    lb = f'<span class="lb"><b>{ar(label, rtl)}</b>{f"<small>{ar(sub, rtl)}</small>" if sub else ""}</span>' if label else ""
    attrs = ' role="button" data-toggle="pressed"' if ours else ' aria-hidden="true"'
    return f'<span class="{classes("cct", cls, ours and "ours", not ours and "other")}"{attrs}>{ic(icon)}{lb}</span>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    mod = {"pressed": "pressed", "focused": "focused"}.get(state, "")
    note = (f'<span class="note">{ic("lock")}{ar("Opens one blank note, also while locked.", rtl)}</span>'
            if state == "locked" else "")
    if platform == "android":
        grid = (tile("wifi", "Internet", rtl, "small") + tile("bt", "Bluetooth", rtl, "small")
                + tile("flash", "Flashlight", rtl, "small")
                + tile("pen", "Quick note", rtl, classes("small on", mod), "Inkstead", ours=True))
        return f'<div class="ccw p-android"><div class="ccg">{grid}</div>{note}</div>'
    if platform == "harmony":
        grid = tile("wifi", "WLAN", rtl, "small") + tile("bt", "Bluetooth", rtl, "small") + tile("flash", "Flashlight", rtl, "small")
        msg = ("No entry for apps here: Quick note stays on the lock screen and the home screen card.")
        return f'<div class="ccw p-harmony"><div class="ccg">{grid}</div><span class="note">{ar(msg, rtl)}</span></div>'
    grid = (tile("wifi", "Wi-Fi", rtl, "wide") + tile("bt", "", rtl, "small") + tile("flash", "", rtl, "small")
            + tile("pen", "Quick note", rtl, classes("wide", mod), "Inkstead", ours=True)
            + tile("lock", "", rtl, "small"))
    return f'<div class="ccw p-apple"><div class="ccg">{grid}</div>{note}</div>'
