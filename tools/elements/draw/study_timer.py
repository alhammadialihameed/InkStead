# SPDX-License-Identifier: GPL-3.0-or-later
"""Study timer: the ring with the time left, the pill in the title bar, and the break."""

from ._common import classes, esc

AR = {
    "18:42": "١٨:٤٢", "4:12": "٤:١٢", "41:07": "٤١:٠٧",
    "Focus · Block 2 of 4": "تركيز · الجلسة ٢ من ٤",
    "Short break": "استراحة قصيرة", "Block 3 starts after it": "تبدأ الجلسة ٣ بعدها",
    "Stopwatch": "ساعة إيقاف", "Counts toward Physics": "يُحسب للفيزياء",
    "25 / 5": "٢٥ / ٥", "50 / 10": "٥٠ / ١٠",
    "Pause": "إيقاف مؤقت", "Skip": "تخطٍّ", "Stop timer": "إيقاف المؤقت",
    "Study timer": "مؤقت الدراسة", "Study": "الدراسة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


I = 'viewBox="0 0 24 24" aria-hidden="true"'
CHECK = f'<svg {I}><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
# Drawn here (not in design/icons): pause, skip to the next phase, stop.
PAUSE = f'<svg {I}><path d="M8.5 5.5v13 M15.5 5.5v13"/></svg>'
SKIP = f'<svg {I}><path d="M6 6l8 6-8 6z M18 6v12"/></svg>'
STOP = f'<svg {I}><path d="M6.5 6.5h11v11h-11z"/></svg>'

CSS = """
.tm{width:100%;max-width:340px;display:grid;justify-items:center;gap:14px;padding:18px 16px;border-radius:var(--r);
background:var(--c-surface-raised)}
.tm svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.tm-ring{position:relative;width:180px;height:180px}
.tm-ring>svg{width:180px;height:180px;transform:rotate(-90deg)}
[dir=rtl] .tm-ring>svg{transform:rotate(-90deg) scaleY(-1)}
.tm-ring .tr{stroke:var(--e-study-timer-track);stroke-width:var(--sw)}
.tm-ring .pr{stroke:var(--e-study-timer-progress);stroke-width:var(--sw);stroke-dasharray:502.65;stroke-dashoffset:191;
transition:stroke-dashoffset .6s linear,stroke .2s}
.tm-ring.brk .pr{stroke:var(--e-study-timer-break)}
.tm-ring.run .pr{stroke-dashoffset:260}
.tm-ring .in{position:absolute;inset:0;display:grid;place-content:center;justify-items:center;gap:6px;text-align:center}
.tm-t{font:600 calc(var(--fs,17px)*1.9)/1 var(--nfont);color:var(--e-study-timer-time);font-variant-numeric:tabular-nums}
.tm-l{font:500 calc(var(--fs,17px)*.76)/1.25 var(--ui);color:var(--e-study-timer-label);max-width:130px}
.tm-ring.brk .tm-l{color:var(--e-study-timer-break)}
.tm-sub{font:400 calc(var(--fs,17px)*.82)/1.3 var(--ui);color:var(--e-study-timer-label);text-align:center}
.tm-pre{display:flex;flex-wrap:wrap;justify-content:center;gap:8px}
.tm-chip{display:inline-flex;align-items:center;gap:6px;min-height:var(--ch);padding:0 14px;border-radius:var(--cr);
font:500 calc(var(--fs,17px)*.82)/1.2 var(--ui);color:var(--e-study-timer-chip-text);box-shadow:inset 0 0 0 1px var(--e-study-timer-chip-edge)}
.tm-chip svg{width:16px;height:16px;stroke-width:2.4;display:none}
.tm-chip.sel{background:var(--e-study-timer-chosen-fill);color:var(--e-study-timer-chosen-text);
box-shadow:inset 0 0 0 1.5px var(--e-study-timer-chosen-edge);padding-inline-start:10px}
.tm-chip.sel svg{display:block}
.tm-act{display:flex;flex-wrap:wrap;justify-content:center;gap:4px 18px}
.tm-a{position:relative;display:inline-flex;align-items:center;gap:6px;min-height:44px;padding:0 6px;border-radius:10px;
font:600 calc(var(--fs,17px)*.88)/1.2 var(--ui);color:var(--e-study-timer-action)}
.tm-a svg{width:1.2em;height:1.2em}
.tm-a.stop{color:var(--e-study-timer-stop)}
.tm-a.dis{color:var(--e-study-timer-disabled)}
.tm-a.focused{outline:2px solid var(--e-study-timer-focus);outline-offset:2px}
/* The pill in the title bar. */
.tm-bar{width:100%;max-width:340px;display:flex;align-items:center;justify-content:space-between;gap:12px;padding:8px 12px;
border-radius:12px;background:var(--c-surface-raised);font:600 var(--fs,17px)/1.2 var(--ui);color:var(--c-on-surface)}
.tm-pill{position:relative;display:inline-flex;align-items:center;gap:8px;min-height:var(--ph);padding:0 12px 0 8px;border-radius:999px;
background:var(--e-study-timer-pill-fill);box-shadow:inset 0 0 0 1px var(--e-study-timer-pill-edge);
font:600 calc(var(--fs,17px)*.88)/1 var(--ui);color:var(--e-study-timer-time);font-variant-numeric:tabular-nums;cursor:pointer;
transition:transform .12s ease-out}
.tm-pill::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-study-timer-time);opacity:0;transition:opacity .12s}
.tm-pill.hover::after{opacity:.06}.tm-pill.pressed::after{opacity:.1}
.tm-pill.focused{outline:2px solid var(--e-study-timer-focus);outline-offset:2px}
.tm-pill .mini{width:18px;height:18px;transform:rotate(-90deg)}
.tm-pill .mini .tr{stroke:var(--e-study-timer-track);stroke-width:3.5}
.tm-pill .mini .pr{stroke:var(--e-study-timer-progress);stroke-width:3.5;stroke-dasharray:43.98;stroke-dashoffset:16.7}
.tm-pill.brk .mini .pr{stroke:var(--e-study-timer-break)}
/* iPad and iPhone: SF Rounded digits, a 10 pt ring; the pill is a 32 pt capsule in the title bar; pressing scales to 0.97. */
:is(.tm,.tm-bar).p-apple{--r:20px;--sw:10px;--nfont:ui-rounded,"SF Pro Rounded",var(--ui);--ch:34px;--cr:999px;--ph:32px}
.tm-bar.p-apple .tm-pill.pressed{transform:scale(.97)}
/* Material 3 Expressive: the CircularProgressIndicator's thick track with a gap, 8 dp chips (FilterChip), a 40 dp pill. */
:is(.tm,.tm-bar).p-android{--r:28px;--sw:12px;--nfont:var(--ui);--ch:32px;--cr:8px;--ph:40px}
.tm.p-android .tm-t{font-weight:400}
/* HarmonyOS: Progress ring with a 10 vp stroke; capsule chips and a 36 vp pill. */
:is(.tm,.tm-bar).p-harmony{--r:24px;--sw:10px;--nfont:var(--ui);--ch:36px;--cr:999px;--ph:36px}
"""

VARIANT_STATES = [
    ("pill-break", "Pill during a break"),
    ("stopwatch", "Stopwatch"),
]


def _ring(rtl, time="18:42", label="Focus · Block 2 of 4", brk=False, toggle=False, full=False):
    data = ' data-toggle="run"' if toggle else ""
    offset = ' style="stroke-dashoffset:0"' if full else ""
    return (f'<div class="{classes("tm-ring", brk and "brk")}"{data}><svg viewBox="0 0 180 180" aria-hidden="true">'
            f'<circle class="tr" cx="90" cy="90" r="80"/><circle class="pr" cx="90" cy="90" r="80"{offset}/></svg>'
            f'<span class="in"><span class="tm-t">{ar(time, rtl)}</span><span class="tm-l">{ar(label, rtl)}</span></span></div>')


def _presets(rtl, chosen="25 / 5"):
    out = ""
    for name in ("25 / 5", "50 / 10", "Stopwatch"):
        sel = name == chosen
        out += (f'<span class="{classes("tm-chip", sel and "sel")}" role="radio" aria-checked="{str(sel).lower()}">'
                f'{CHECK}{ar(name, rtl)}</span>')
    return f'<div class="tm-pre" role="radiogroup">{out}</div>'


def _actions(rtl, focus=False, skip_off=False):
    skip = classes("tm-a", skip_off and "dis")
    sk_aria = ' aria-disabled="true"' if skip_off else ""
    return (f'<div class="tm-act"><span class="{classes("tm-a", focus and "focused")}" role="button">{PAUSE}{ar("Pause", rtl)}</span>'
            f'<span class="{skip}" role="button"{sk_aria}>{SKIP}{ar("Skip", rtl)}</span>'
            f'<span class="tm-a stop" role="button">{STOP}{ar("Stop timer", rtl)}</span></div>')


def _pill(platform, rtl, mod="", brk=False):
    time = "4:12" if brk else "18:42"
    cls = classes("tm-pill", brk and "brk", mod)
    return (f'<div class="{classes("tm-bar", f"p-{platform}")}"><span>{ar("Study", rtl)}</span>'
            f'<span class="{cls}" role="button" aria-label="{ar("Study timer", rtl)}, {ar(time, rtl)}" data-press>'
            f'<svg class="mini" viewBox="0 0 18 18" aria-hidden="true"><circle class="tr" cx="9" cy="9" r="7" fill="none"/>'
            f'<circle class="pr" cx="9" cy="9" r="7" fill="none"/></svg>{ar(time, rtl)}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    p = f"p-{platform}"
    if state in ("pill", "hover", "pressed", "focused"):
        return _pill(platform, rtl, "" if state == "pill" else state)
    if state == "pill-break":
        return _pill(platform, rtl, brk=True)
    if state == "break":
        body = (_ring(rtl, "4:12", "Short break", brk=True) + f'<span class="tm-sub">{ar("Block 3 starts after it", rtl)}</span>'
                + _actions(rtl))
    elif state in ("stopwatch", "disabled"):
        body = (_ring(rtl, "41:07", "Stopwatch", full=True) + f'<span class="tm-sub">{ar("Counts toward Physics", rtl)}</span>'
                + _presets(rtl, "Stopwatch") + _actions(rtl, skip_off=True))
    elif state == "selected":
        body = _ring(rtl) + _presets(rtl, "50 / 10") + _actions(rtl)
    else:
        body = (_ring(rtl, toggle=state == "rest") + f'<span class="tm-sub">{ar("Counts toward Physics", rtl)}</span>'
                + _presets(rtl) + _actions(rtl, focus=state == "focused-action"))
    return f'<div class="{classes("tm", p)}">{body}</div>'
