# SPDX-License-Identifier: GPL-3.0-or-later
"""Live Activity: the study timer and a recording on the lock screen, the Dynamic Island, and their Android and HarmonyOS
counterparts (an ongoing notification with progress or a chronometer; the live view)."""

from ._common import classes, esc

AR = {
    "Focus · Biology": "تركيز · الأحياء",
    "Paused · Biology": "متوقف مؤقتًا · الأحياء",
    "Block 2 of 4": "الفترة ٢ من ٤",
    "18:42": "١٨:٤٢",
    "18:42 left": "بقي ١٨:٤٢",
    "Pause": "إيقاف مؤقت",
    "Resume": "استئناف",
    "Leave focus": "إنهاء التركيز",
    "Recording · Physics lab": "تسجيل · مختبر الفيزياء",
    "Page 48 · stays on this device": "الصفحة ٤٨ · يبقى على هذا الجهاز",
    "04:12": "٠٤:١٢",
    "Stop": "إيقاف",
    "Focus ended · Biology": "انتهى التركيز · الأحياء",
    "Saved · 2 of 4 blocks": "حُفظت · ٢ من ٤ فترات",
    "Inkstead · now": "Inkstead · الآن",
    "Open the study timer": "فتح مؤقّت الدراسة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PATHS = {
    "mic": "M12 3.5a2.5 2.5 0 0 1 2.5 2.5v5.5a2.5 2.5 0 0 1-5 0V6A2.5 2.5 0 0 1 12 3.5z M6.5 11.5a5.5 5.5 0 0 0 11 0 M12 17v3.5",
    "check": "M5 12.5l4.5 4.5L19 7.5",
    # Not in design/icons, drawn here as 24 by 24 line icons (pause, resume and leave focus are the canvas paths).
    "timer": "M12 7.5a6.5 6.5 0 1 0 0 13a6.5 6.5 0 1 0 0-13z M12 10.5v3.5l2 1.5 M10 3.5h4 M12 3.5v4",
    "pause": "M8 5v14 M16 5v14",
    "resume": "M8 5v14l11-7z",
    "leave": "M14 4h5v16h-5 M10 8l-4 4 4 4 M6 12h10",
    "stop": "M6.5 6.5h11v11h-11z",
}


def ic(name: str, cls: str = "ic") -> str:
    return f'<svg class="{cls}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.la{position:relative;display:grid;gap:10px;width:100%;max-width:380px;padding:var(--pad);border-radius:var(--r);
background:var(--e-live-activity-fill);color:var(--e-live-activity-title);font-size:var(--fs,15px);line-height:1.3;
box-shadow:0 4px 16px rgba(0,0,0,.14);transition:transform .45s var(--spring),opacity .3s ease-out}
.la svg.ic{flex:none;width:1.4em;height:1.4em;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.la .hd{display:flex;align-items:center;gap:10px;min-width:0}
.la .hd > .ic{color:var(--e-live-activity-icon)}
.la .tt{flex:1;display:grid;min-width:0}
.la .tt b{font-weight:600;color:var(--e-live-activity-title)}
.la .tt span,.la .ln{font-size:.88em;color:var(--e-live-activity-text)}
.la .big{flex:none;font-size:2em;font-weight:600;line-height:1;color:var(--e-live-activity-time);font-variant-numeric:tabular-nums}
.la .rec,.la .tt .rec{display:inline-flex;font-size:1em;align-items:center;gap:6px;font-weight:600;color:var(--e-live-activity-recording)}
.la .rec i{width:9px;height:9px;border-radius:50%;background:currentColor}
.la .bar{height:6px;border-radius:3px;background:var(--e-live-activity-track);overflow:hidden}
.la .bar i{display:block;width:55%;height:100%;border-radius:inherit;background:var(--e-live-activity-progress)}
[dir=rtl] .la .bar i{margin-inline-start:0}
.la .acts{display:flex;flex-wrap:wrap;gap:8px}
.la .bt{position:relative;flex:1;display:inline-flex;align-items:center;justify-content:center;gap:6px;min-height:var(--bh);padding:0 12px;
border-radius:var(--br);font-weight:600;font-size:.92em;white-space:nowrap;background:var(--e-live-activity-button);
color:var(--e-live-activity-button-label);box-shadow:inset 0 0 0 1px var(--e-live-activity-button-edge);transition:transform .15s ease-out}
.la .bt svg.ic{width:1.1em;height:1.1em}
.la .bt::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0}
.la .bt.pressed{transform:scale(.96)}.la .bt.pressed::after{opacity:.14}
.la .bt.focused{outline:2px solid var(--e-live-activity-focus);outline-offset:2px}
.la .bt .r,.la.paused .bt .p{display:none}.la.paused .bt .r{display:inline-flex}
.la .bt .p{display:inline-flex}
.la .bt .p,.la .bt .r{align-items:center;gap:6px;transition:opacity .12s ease-out}
[dir=rtl] .la .bt svg.flip{transform:scaleX(-1)}
.la .st-paused,.la.paused .st-run{display:none}.la.paused .st-paused{display:inline}
.la.paused .bar i{width:55%}
.la.done{grid-template-columns:1fr}
/* iPad and iPhone lock screen: our SwiftUI view in ActivityConfiguration, 22 pt corners like a notification, 14 pt margins,
   the large time from Text(timerInterval:), capsule buttons (Button(intent:)). At most 160 pt tall. */
.la.p-apple{--r:22px;--pad:14px 16px;--bh:40px;--br:999px}
/* Android: an ongoing notification, Android 16 progress-centric (ProgressStyle, live updates) with 4 segments, one per block;
   a chronometer in the title on earlier versions. Text buttons in the notification's color. */
.la.p-android{--r:24px;--pad:14px 16px;--bh:40px;--br:20px;gap:6px}
.la.p-android .nh{display:flex;align-items:center;gap:8px;font-size:.8em;color:var(--e-live-activity-text)}
.la.p-android .nh .sm{display:grid;place-items:center;color:var(--e-live-activity-icon)}
.la.p-android .nh .sm svg.ic{width:18px;height:18px}
.la.p-android .tt b{font-weight:500}
.la.p-android .seg{display:flex;gap:4px;margin-top:4px}
.la.p-android .seg i{flex:1;height:6px;border-radius:3px;background:var(--e-live-activity-track)}
.la.p-android .seg i.f{background:var(--e-live-activity-progress)}
.la.p-android .seg i.h{background:linear-gradient(to var(--end,right),var(--e-live-activity-progress) 50%,var(--e-live-activity-track) 50%)}
[dir=rtl] .la.p-android .seg i.h{--end:left}
.la.p-android .bt{flex:0 0 auto;background:none;box-shadow:none;color:var(--e-live-activity-action);padding:0 12px}
.la.p-android .bt svg.ic{display:none}
/* HarmonyOS: the live view (Live View Kit) on the lock screen, a capsule progress and capsule buttons, 20 vp corners. */
.la.p-harmony{--r:20px;--pad:14px 16px;--bh:40px;--br:999px}
.la.p-harmony .bt{font-weight:500}
.la.p-harmony .bar{height:8px;border-radius:4px}
/* The Dynamic Island: the system's black capsule. Stand-ins in this drawing (shown in the light theme only). */
.lai{display:flex;flex-wrap:wrap;align-items:center;gap:14px;font-size:var(--fs,15px)}
.lai .isl{display:inline-flex;align-items:center;justify-content:space-between;gap:10px;background:var(--e-live-activity-island);
color:var(--e-live-activity-island-text);border-radius:999px;font-weight:600;font-variant-numeric:tabular-nums}
.lai .isl svg.ic{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.lai .cmp{width:250px;height:37px;padding:0 14px}
.lai .min{width:37px;height:37px;justify-content:center}
.lai .exp{display:grid;gap:10px;width:100%;max-width:360px;padding:14px 18px;border-radius:44px}
.lai .exp .row{display:flex;align-items:center;gap:10px}
.lai .exp .row span{flex:1;display:grid;font-weight:600}
.lai .exp .row small{font-weight:400;font-size:.84em}
.lai .exp .row b{font-size:1.6em}
.lai .lnote{flex-basis:100%;font-size:12px;color:var(--c-on-surface-muted)}
"""

RUN = ("timer", "Focus · Biology", "Block 2 of 4", "18:42")


def apple_or_harmony(state: str, platform: str, rtl: bool) -> str:
    mod_p = {"pressed": "pressed", "focused": "focused"}.get(state, "")
    if state == "ended":
        return (f'<div class="la done p-{platform}" role="group"><div class="hd">{ic("check")}<span class="tt">'
                f'<b>{ar("Focus ended · Biology", rtl)}</b><span>{ar("Saved · 2 of 4 blocks", rtl)}</span></span></div></div>')
    if state == "recording":
        return (f'<div class="la p-{platform}" role="group"><div class="hd">{ic("mic")}<span class="tt">'
                f'<span class="rec"><i></i>{ar("Recording · Physics lab", rtl)}</span><span>{ar("Page 48 · stays on this device", rtl)}</span>'
                f'</span><span class="big">{ar("04:12", rtl)}</span></div><div class="acts">'
                f'<span class="{classes("bt", mod_p)}" role="button" data-press>{ic("pause")}{ar("Pause", rtl)}</span>'
                f'<span class="bt" role="button">{ic("stop")}{ar("Stop", rtl)}</span></div></div>')
    paused = state == "paused"
    return (f'<div class="{classes("la", f"p-{platform}", paused and "paused")}" role="group" data-toggle="paused">'
            f'<div class="hd" role="button" aria-label="{ar("Open the study timer", rtl)}">{ic("timer")}<span class="tt">'
            f'<b><span class="st-run">{ar("Focus · Biology", rtl)}</span><span class="st-paused">{ar("Paused · Biology", rtl)}</span></b>'
            f'<span>{ar("Block 2 of 4", rtl)}</span></span><span class="big">{ar("18:42", rtl)}</span></div>'
            f'<div class="bar" role="progressbar" aria-valuenow="55" aria-valuemin="0" aria-valuemax="100"><i></i></div>'
            f'<div class="acts"><span class="{classes("bt", mod_p)}" role="button" data-press>'
            f'<span class="p">{ic("pause")}{ar("Pause", rtl)}</span><span class="r">{ic("resume")}{ar("Resume", rtl)}</span></span>'
            f'<span class="bt" role="button">{ic("leave", "ic flip")}{ar("Leave focus", rtl)}</span></div></div>')


def android(state: str, rtl: bool) -> str:
    mod_p = {"pressed": "pressed", "focused": "focused"}.get(state, "")
    head = (f'<div class="nh"><span class="sm">{ic("mic" if state == "recording" else "timer")}</span>'
            f'<span>{ar("Inkstead · now", rtl)}</span></div>')
    if state == "ended":
        return (f'<div class="la done p-android" role="group">{head}<span class="tt"><b>{ar("Focus ended · Biology", rtl)}</b>'
                f'<span>{ar("Saved · 2 of 4 blocks", rtl)}</span></span></div>')
    if state == "recording":
        return (f'<div class="la p-android" role="group">{head}<span class="tt"><span class="rec"><i></i>'
                f'{ar("Recording · Physics lab", rtl)} · {ar("04:12", rtl)}</span><span>{ar("Page 48 · stays on this device", rtl)}</span></span>'
                f'<div class="acts"><span class="{classes("bt", mod_p)}" role="button" data-press>{ar("Pause", rtl)}</span>'
                f'<span class="bt" role="button">{ar("Stop", rtl)}</span></div></div>')
    paused = state == "paused"
    return (f'<div class="{classes("la", "p-android", paused and "paused")}" role="group" data-toggle="paused">{head}'
            f'<span class="tt"><b><span class="st-run">{ar("Focus · Biology", rtl)}</span><span class="st-paused">'
            f'{ar("Paused · Biology", rtl)}</span> · {ar("18:42 left", rtl)}</b><span>{ar("Block 2 of 4", rtl)}</span></span>'
            f'<div class="seg" role="progressbar" aria-valuenow="2" aria-valuemin="0" aria-valuemax="4"><i class="f"></i><i class="h"></i><i></i><i></i></div>'
            f'<div class="acts"><span class="{classes("bt", mod_p)}" role="button" data-press><span class="p">{ar("Pause", rtl)}</span>'
            f'<span class="r">{ar("Resume", rtl)}</span></span><span class="bt" role="button">{ar("Leave focus", rtl)}</span></div></div>')


def island(rtl: bool, expanded: bool) -> str:
    if expanded:
        return (f'<div class="lai"><div class="isl exp"><div class="row">{ic("timer")}<span>{ar("Focus · Biology", rtl)}'
                f'<small>{ar("Block 2 of 4", rtl)}</small></span><b>{ar("18:42", rtl)}</b></div></div>'
                f'<span class="lnote">Expanded: a long press on the island. Stand-in colors: the island is the system\'s black.</span></div>')
    return (f'<div class="lai"><span class="isl cmp">{ic("timer")}<span>{ar("18:42", rtl)}</span></span>'
            f'<span class="isl min">{ic("timer")}</span>'
            f'<span class="lnote">Compact, and minimal when another app shares the island. Stand-in colors.</span></div>')


VARIANT_STATES = [
    ("paused", "Paused: Resume takes Pause's place"),
    ("recording", "Recording"),
    ("island", "Dynamic Island: compact and minimal"),
    ("island-expanded", "Dynamic Island: expanded"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "island":
        return island(rtl, False)
    if state == "island-expanded":
        return island(rtl, True)
    if platform == "android":
        return android(state, rtl)
    return apple_or_harmony(state, platform, rtl)
