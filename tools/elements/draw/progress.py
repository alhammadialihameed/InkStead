# SPDX-License-Identifier: GPL-3.0-or-later
"""Progress: the linear bar, the bar with a count and Cancel, the model download with Pause, and the loader."""

from ._common import classes, esc

AR = {
    "Exporting “Physics.pdf”": "تصدير “Physics.pdf”",
    "40%": "٪٤٠",
    "Importing from Goodnotes": "الاستيراد من Goodnotes",
    "12 of 40 notebooks": "١٢ من ٤٠ دفترًا",
    "Cancel": "إلغاء",
    "Speech model, English": "نموذج الكلام، الإنجليزية",
    "84 MB of 210 MB, about a minute left": "٨٤ من ٢١٠ ميغابايت، بقيت دقيقة تقريبًا",
    "Pause": "إيقاف مؤقت",
    "Paused, 84 MB of 210 MB": "متوقف مؤقتًا، ٨٤ من ٢١٠ ميغابايت",
    "Resume": "متابعة",
    "Finishing, 40 of 40 notebooks": "اللمسات الأخيرة، ٤٠ من ٤٠ دفترًا",
    "Bringing your notes over…": "جارٍ نقل ملاحظاتك…",
    "Loading": "جارٍ التحميل",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.pg{display:grid;gap:6px;width:100%;max-width:400px;padding:12px 14px;border-radius:12px;background:var(--c-surface-raised);
font-size:var(--fs,15px);line-height:1.3}
.pg .hd{display:flex;flex-wrap:wrap;align-items:center;gap:4px 12px;min-height:36px}
.pg .l{flex:1 1 160px;min-width:0;font-weight:600;color:var(--e-progress-label)}
.pg .d{font-size:calc(var(--fs,15px)*.87);color:var(--e-progress-detail);font-variant-numeric:tabular-nums}
.pg .ac{position:relative;display:inline-flex;align-items:center;min-height:36px;padding:0 10px;margin-inline-end:-10px;border-radius:999px;
font-weight:600;color:var(--e-progress-action);white-space:nowrap;cursor:pointer}
.pg .ac::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:0}
.pg .ac.hover::after{opacity:.08}.pg .ac.pressed::after{opacity:.14}
.pg .ac.focused{outline:2px solid var(--e-progress-focus);outline-offset:2px}
.pg .ac.dis{color:var(--e-progress-action-disabled);cursor:default}
.pg .bar{position:relative;height:var(--bh);border-radius:var(--br);overflow:hidden}
.pg .bar .tr{position:absolute;inset-block:0;inset-inline-end:0;inset-inline-start:calc(var(--v) + var(--gap));border-radius:var(--br);
background:var(--e-progress-track);transition:inset-inline-start .45s cubic-bezier(.4,0,.2,1)}
.pg .bar .fi{position:absolute;inset-block:0;inset-inline-start:0;width:var(--v);border-radius:var(--br);background:var(--e-progress-fill);
transition:width .45s cubic-bezier(.4,0,.2,1)}
.pg .bar .stop{display:none;position:absolute;top:0;inset-inline-end:0;width:var(--bh);height:var(--bh);border-radius:50%;
background:var(--e-progress-fill)}
.pg.more .bar{--v:75%!important}
/* iPad and iPhone: UIProgressView's default bar, 4 pt, rounded, no gap. */
.pg.p-apple{--bh:4px;--br:2px;--gap:0px}
/* Material 3 Expressive: 4 dp, a 4 dp gap between the indicator and the track, a stop dot at the end. */
.pg.p-android{--bh:4px;--br:2px;--gap:4px}
.pg.p-android .stop{display:block}
.pg.p-android .ac{font-weight:500}
/* HarmonyOS: Progress, linear, a 4 vp capsule. */
.pg.p-harmony{--bh:4px;--br:2px;--gap:0px}
.pg.p-harmony .ac{font-weight:500}
/* The loader: the mark's outline drawn as one stroke, then the door fills. Only after a second; never over the canvas. */
.pg-ld{display:grid;justify-items:center;gap:10px;width:100%;max-width:400px;padding:18px 14px;font-size:var(--fs,15px)}
.pg-ld svg{width:56px;height:56px;overflow:visible}
.pg-ld .arch{fill:none;stroke:var(--e-progress-loader);stroke-width:4;stroke-linejoin:round;stroke-linecap:round;
stroke-dasharray:1;stroke-dashoffset:0}
.pg-ld .door,.pg-ld .dot{fill:var(--e-progress-loader-door)}
.pg-ld .dot{fill:var(--e-progress-loader)}
.pg-ld .d{font-size:calc(var(--fs,15px)*.87);color:var(--e-progress-detail)}
.stage:not(.m-reduced):not(.m-eink) .pg-ld .arch{animation:pg-draw 2.4s cubic-bezier(.4,0,.2,1) infinite}
.stage:not(.m-reduced):not(.m-eink) .pg-ld .door,.stage:not(.m-reduced):not(.m-eink) .pg-ld .dot{animation:pg-fill 2.4s ease-out infinite}
.stage.m-reduced .pg-ld .door{animation:pg-pulse 2s ease-in-out infinite}
/* 1200 ms draw, then the door fills in duration-long (300 ms) and the mark holds. */
@keyframes pg-draw{0%{stroke-dashoffset:1}50%,100%{stroke-dashoffset:0}}
@keyframes pg-fill{0%,50%{opacity:0}62.5%,100%{opacity:1}}
@keyframes pg-pulse{0%,100%{opacity:1}50%{opacity:.4}}
@media (prefers-reduced-motion:reduce){.pg-ld .arch,.pg-ld .door,.pg-ld .dot{animation:none!important}}
"""

# state -> (label, detail, action, value)
CONTENT = {
    "rest": ("Exporting “Physics.pdf”", "40%", None, 40),
    "count": ("Importing from Goodnotes", "12 of 40 notebooks", "Cancel", 30),
    "download": ("Speech model, English", "84 MB of 210 MB, about a minute left", "Pause", 40),
    "paused": ("Speech model, English", "Paused, 84 MB of 210 MB", "Resume", 40),
    "disabled": ("Importing from Goodnotes", "Finishing, 40 of 40 notebooks", "Cancel", 100),
}

# The mark (design/logo/inkstead-mark.svg) in its 120-unit drawing space.
LOADER = ('<svg viewBox="26 30 68 72" aria-hidden="true"><path class="arch" pathLength="1" d="M32 96V58a28 28 0 0 1 56 0v38z"/>'
          '<path class="door" d="M52 96V72a8 8 0 0 1 16 0v24z"/><circle class="dot" cx="60" cy="46" r="5"/></svg>')

VARIANT_STATES = [
    ("rest", "Linear bar"), ("count", "Bar with count and Cancel"), ("download", "Model download with Pause"),
    ("paused", "Model download, paused"), ("loader", "Loader: the mark drawing itself"),
]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "loader":
        return (f'<div class="pg-ld" role="progressbar" aria-label="{ar("Loading", rtl)}">{LOADER}'
                f'<span class="d">{ar("Bringing your notes over…", rtl)}</span></div>')
    base = {"hover": "count", "pressed": "count", "focused": "count"}.get(state, state)
    label, detail, action, value = CONTENT[base]
    ac = ""
    if action:
        cls = classes("ac", state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused",
                      state == "disabled" and "dis")
        dis = ' aria-disabled="true"' if state == "disabled" else ""
        ac = f'<span class="{cls}" role="button"{dis} data-press>{ar(action, rtl)}</span>'
    return (f'<div class="{classes("pg", f"p-{platform}")}" data-toggle="more">'
            f'<div class="hd"><span class="l">{ar(label, rtl)}</span>{ac}</div>'
            f'<div class="bar" role="progressbar" aria-valuenow="{value}" aria-valuemin="0" aria-valuemax="100" '
            f'style="--v:{value}%"><span class="tr"></span><span class="fi"></span><span class="stop"></span></div>'
            f'<span class="d">{ar(detail, rtl)}</span></div>')
