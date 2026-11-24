# SPDX-License-Identifier: GPL-3.0-or-later
"""Audio player: play a recording back over the page, plus the mini player, voice-note player, stroke replay and Listen."""

import math

from ._common import classes, esc

AR = {
    "Lecture 4": "المحاضرة ٤",
    "Physics": "الفيزياء",
    "Play": "تشغيل",
    "Pause": "إيقاف مؤقت",
    "Back 15 seconds": "رجوع ١٥ ثانية",
    "Forward 15 seconds": "تقديم ١٥ ثانية",
    "Playback options": "خيارات التشغيل",
    "Hide player": "إخفاء المشغّل",
    "Position": "الموضع",
    "Fetching recording…": "جارٍ جلب التسجيل…",
    "Open the notebook": "فتح الدفتر",
    "Close player": "إغلاق المشغّل",
    "Open": "فتح",
    "Replay strokes": "إعادة تشغيل الخطوط",
    "Close": "إغلاق",
    "Listen: Lab 4": "استماع: المختبر ٤",
    "Listen as a conversation": "استماع كمحادثة",
    "Now reading": "تجري القراءة الآن",
    "The period of a pendulum depends on its length.": "الزمن الدوري للبندول يعتمد على طوله.",
    "Not on its mass?": "وليس على كتلته؟",
    "No. Double the mass, and the period stays the same.": "لا. ضاعف الكتلة ويبقى الزمن الدوري كما هو.",
    "So only the length matters.": "إذن الطول وحده هو المهم.",
    "Sam": "سام",
    "Noor": "نور",
    "Voice note": "ملاحظة صوتية",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(s: str, rtl: bool) -> str:
    return s.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else s


# From design/icons: more, close, chevron-down (Hide). Drawn here: play, pause, back 15, forward 15 (24 by 24, stroke 1.75).
PATHS = {
    "more": "M6 12h.01 M12 12h.01 M18 12h.01",
    "close": "M6 6l12 12 M18 6L6 18",
    "back15": "M4.5 12a7.5 7.5 0 1 0 2.2-5.3 M4.5 4.5v3h3",
    "fwd15": "M19.5 12a7.5 7.5 0 1 1-2.2-5.3 M19.5 4.5v3h-3",
    "hide": "M6 9.5l6 6 6-6",
}
PLAY = '<svg class="ap-f" viewBox="0 0 24 24" aria-hidden="true"><path d="M8 5.5v13l10-6.5z"/></svg>'
PAUSE = '<svg class="ap-f" viewBox="0 0 24 24" aria-hidden="true"><path d="M7 5h3.5v14H7z M13.5 5H17v14h-3.5z"/></svg>'


def icon(name: str, label: str = "") -> str:
    extra = ""
    if name in ("back15", "fwd15"):
        extra = '<text x="12" y="15" text-anchor="middle">15</text>'
    sw = ' stroke-width="2.5"' if name == "more" else ""
    return f'<svg class="ap-i" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"{sw}/>{extra}</svg>'


def wave(n: int, played: int, h: int = 30, cls: str = "wv") -> str:
    bars = []
    for i in range(n):
        a = 4 + abs(math.sin(i * 1.7)) * (h - 8) * (0.4 + 0.6 * abs(math.cos(i * 0.6)))
        c = "p" if i < played else "r"
        bars.append(f'<rect class="{c}" x="{i * 5}" y="{(h - a) / 2:.1f}" width="3" height="{a:.1f}" rx="1.5"/>')
    return (f'<svg class="{cls}" viewBox="0 0 {n * 5} {h}" preserveAspectRatio="none" aria-hidden="true">'
            f'{"".join(bars)}</svg>')


CSS = """
.ap-wrap{display:grid;justify-items:center;gap:10px;width:100%;max-width:440px;padding:14px 10px;border-radius:12px;
background-color:var(--c-page);background-image:repeating-linear-gradient(to bottom,transparent 0 27px,var(--c-template-line) 27px 28px)}
.ap-wrap.lib{background:var(--c-surface);background-image:none}
.ap-wrap svg.ink{width:200px;height:40px}
.ap-wrap svg.ink path{fill:none;stroke:#1a1a1a;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.ap-wrap svg.ink path.dim{stroke-dasharray:2 4;opacity:.35}
.ap{position:relative;display:grid;gap:8px;width:100%;padding:var(--pp);border-radius:var(--pr);font-family:var(--ui);
background:var(--e-audio-player-bar);color:var(--e-audio-player-title);
box-shadow:inset 0 0 0 1px var(--e-audio-player-edge),0 8px 26px rgba(0,0,0,.18);transition:transform .2s ease-out,opacity .2s ease-out}
.ap.out{transform:translateY(16px);opacity:0}
.ap .ap-i{width:24px;height:24px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.ap .ap-i text{fill:currentColor;stroke:none;font:700 7px/1 var(--ui)}
.ap .ap-f{width:20px;height:20px;fill:currentColor}
.ap .hd{display:flex;align-items:center;gap:6px;min-width:0}
.ap .hd .ti{flex:1;min-width:0;font:600 calc(var(--fs,17px)*.88)/1.25 var(--ui);overflow-wrap:anywhere}
.ap .sc{position:relative;direction:ltr;padding-top:22px;border-radius:6px}
.ap .sc.focused{outline:2px solid var(--e-audio-player-focus);outline-offset:2px}
.ap svg.wv{display:block;width:100%;height:30px}
.ap svg rect.p{fill:var(--e-audio-player-played)}.ap svg rect.r{fill:var(--e-audio-player-wave)}
.ap .head{position:absolute;bottom:-3px;width:2px;height:36px;margin-left:-1px;border-radius:1px;background:var(--e-audio-player-head);
transition:left .2s ease-out}
.ap .fl{position:absolute;top:0;display:grid;justify-items:start}
.ap .fl b{display:grid;place-items:center;min-width:18px;height:18px;padding:0 4px;border-radius:4px 9px 9px 4px;
background:var(--e-audio-player-mark);color:var(--e-audio-player-mark-number);font:700 11px/1 var(--ui)}
.ap .fl i{display:block;width:2px;height:6px;background:var(--e-audio-player-mark)}
.ap .tms{display:flex;justify-content:space-between;direction:ltr;font:500 calc(var(--fs,17px)*.72)/1 var(--ui);
color:var(--e-audio-player-time);font-variant-numeric:tabular-nums}
.ap .ctl{display:flex;align-items:center;gap:4px;direction:ltr;flex-wrap:wrap}
.ap .ctl .sp{flex:1}
.ap .bn{position:relative;display:grid;place-items:center;width:44px;height:44px;border-radius:999px;color:var(--e-audio-player-icon);cursor:pointer}
.ap .bn.hover,.ap .bn.pressed{background:var(--e-audio-player-highlight)}
.ap .bn.pressed{transform:scale(.94)}
.ap .bn.dis{color:var(--e-audio-player-disabled);cursor:default}
.ap .pl{display:grid;place-items:center;width:var(--pw);height:var(--pw);border-radius:var(--plr);background:var(--e-audio-player-play);
color:var(--e-audio-player-play-icon);cursor:pointer}
.ap .pl.dis{background:none;box-shadow:inset 0 0 0 1.5px var(--e-audio-player-disabled);color:var(--e-audio-player-disabled)}
.ap .spd{display:inline-flex;align-items:center;min-height:36px;padding:0 10px;border-radius:var(--sr);
box-shadow:inset 0 0 0 1px var(--e-audio-player-speed-edge);font:700 calc(var(--fs,17px)*.76)/1 var(--ui);color:var(--e-audio-player-title);
font-variant-numeric:tabular-nums}
.ap .fetch{display:grid;gap:8px;padding-top:4px;font:500 calc(var(--fs,17px)*.76)/1.2 var(--ui);color:var(--e-audio-player-time)}
.ap .bar{position:relative;height:4px;border-radius:2px;background:var(--e-audio-player-progress-track);overflow:hidden;direction:ltr}
.ap .bar i{position:absolute;inset-block:0;left:0;width:var(--v,40%);background:var(--e-audio-player-progress);border-radius:2px}
.ap .lines{display:grid;gap:4px}
.ap .ln{display:grid;gap:2px;padding:6px 10px;border-radius:8px;font:400 calc(var(--fs,17px)*.88)/1.35 var(--ui);color:var(--e-audio-player-other-line);
transition:background .2s ease-out}
.ap .ln small{font:600 calc(var(--fs,17px)*.7)/1.2 var(--ui);color:var(--e-audio-player-other-line)}
.ap .ln.now{background:var(--e-audio-player-line);color:var(--e-audio-player-line-text);box-shadow:inset 3px 0 0 var(--e-audio-player-line-mark)}
[dir=rtl] .ap .ln.now{box-shadow:inset -3px 0 0 var(--e-audio-player-line-mark)}
.ap .ln.now small{color:var(--e-audio-player-line-text)}
/* Mini player: a pill over the library. */
.ap.mini{grid-template-columns:auto minmax(0,1fr) auto auto;align-items:center;gap:8px;padding:6px 6px 14px 12px;border-radius:var(--mr)}
.ap.mini .nm{display:grid;font:600 calc(var(--fs,17px)*.82)/1.25 var(--ui);min-width:0}
.ap.mini .nm small{font-weight:400;color:var(--e-audio-player-time)}
.ap.mini .bar{position:absolute;inset-inline:16px;bottom:4px;height:3px}
.ap.mini .pl{--pw:36px}
.ap.mini .tx{font:600 calc(var(--fs,17px)*.82)/1 var(--ui);color:var(--e-audio-player-played);padding:0 6px}
/* Voice-note player: inside a message. */
.ap.voice{grid-template-columns:auto minmax(0,1fr) auto;align-items:center;gap:10px;padding:8px 12px 8px 8px;border-radius:999px;max-width:300px;
box-shadow:inset 0 0 0 1px var(--e-audio-player-edge)}
.ap.voice .pl{--pw:36px}
.ap.voice svg.wv{height:22px}
/* Stroke replay: the bar takes the place of the tray. */
.ap.replay{grid-template-columns:auto auto minmax(0,1fr) auto auto;align-items:center;gap:8px}
.ap.replay .tl{position:relative;display:block;min-width:60px;height:28px;direction:ltr}
.ap.replay .tl .tr{position:absolute;left:0;right:0;top:12px;height:4px;border-radius:2px;background:var(--e-audio-player-wave)}
.ap.replay .tl .dn{position:absolute;left:0;width:38%;top:12px;height:4px;border-radius:2px;background:var(--e-audio-player-played)}
.ap.replay .tl .th{position:absolute;left:38%;top:4px;width:20px;height:20px;margin-left:-10px;border-radius:50%;background:var(--e-audio-player-played)}
.ap.replay .tm{font:600 calc(var(--fs,17px)*.82)/1 var(--ui);font-variant-numeric:tabular-nums}
/* iPad and iPhone: Liquid Glass shape with the solid fallback, 22 pt corners, a 52 pt Play. */
.ap.p-apple{--pp:10px 12px 8px;--pr:22px;--pw:52px;--plr:999px;--sr:999px;--mr:999px}
/* Android: Material 3 Expressive: 28 dp corners, a FilledIconButton Play with the squarer 16 dp shape. */
.ap.p-android{--pp:12px 14px 8px;--pr:28px;--pw:52px;--plr:16px;--sr:8px;--mr:28px}
/* HarmonyOS: HDS card shape, 24 vp corners, a 48 vp circular Play. */
.ap.p-harmony{--pp:10px 12px 8px;--pr:24px;--pw:48px;--plr:999px;--sr:999px;--mr:999px}
"""

VARIANT_STATES = [
    ("v-fetching", "Fetching the recording"),
    ("v-mini", "Mini player in the library"),
    ("v-voice", "Voice-note player"),
    ("v-replay", "Stroke replay"),
    ("v-read", "Listen: read aloud (M12)"),
]

INK = ('<svg class="ink" viewBox="0 0 200 40" aria-hidden="true"><path d="M4 28c6-14 10-16 12-5s5 12 10 0 8-14 12-2 6 10 11 0 '
       'M58 26c4-9 9-10 10-2s-8 8-5 2 M80 30V12 M75 18h10"/><path class="dim" d="M98 28c5-12 10-12 12-3s5 7 9-3 5-5 9 3 '
       'M142 24h18 M151 16v16 M170 28c4-10 8-10 10-2s5 6 8-2"/></svg>')


def button(name: str, label: str, rtl: bool, *mods: str, press: bool = False) -> str:
    attrs = f'role="button" aria-label="{ar(label, rtl)}"' + (' aria-disabled="true"' if "dis" in mods else "")
    attrs += " data-press" if press else ""
    return f'<span class="{classes("bn", *mods)}" {attrs}>{icon(name)}</span>'


def play_button(rtl: bool, playing: bool, dis: bool = False, toggle: bool = False) -> str:
    lab = "Pause" if playing else "Play"
    attrs = f'role="button" aria-label="{ar(lab, rtl)}"' + (' aria-disabled="true"' if dis else "")
    return f'<span class="{classes("pl", dis and "dis")}" {attrs}>{PAUSE if playing else PLAY}</span>'


def scrubber(rtl: bool, played: int, focused: bool = False) -> str:
    n = 56
    flags = "".join(f'<span class="fl" style="left:{x}%"><b>{num(str(i), rtl)}</b><i></i></span>'
                    for i, x in ((1, 9), (2, 31), (3, 64)))
    head = f'<span class="head" style="left:{played / n * 100:.1f}%"></span>'
    return (f'<div class="{classes("sc", focused and "focused")}" role="slider" aria-label="{ar("Position", rtl)}" '
            f'aria-valuetext="14:02 / 48:00">{flags}{wave(n, played)}{head}</div>'
            f'<div class="tms"><span>{num("14:02", rtl)}</span><span>{num("48:00", rtl)}</span></div>')


def player(platform: str, state: str, rtl: bool, inner_top: str = "", title: str = "Lecture 4", playing: bool = True,
           dis: bool = False, toggle: bool = False) -> str:
    back = button("back15", "Back 15 seconds", rtl, state == "hover" and "hover", state == "pressed" and "pressed",
                  dis and "dis", press=True)
    fwd = button("fwd15", "Forward 15 seconds", rtl, dis and "dis")
    ctl = (f'<div class="ctl">{back}{play_button(rtl, playing, dis)}{fwd}<span class="sp"></span>'
           f'<span class="spd" role="button" aria-label="1.5×">1.5×</span>'
           f'{button("more", "Playback options", rtl)}</div>')
    hd = f'<div class="hd"><span class="ti">{ar(title, rtl)}</span>{button("hide", "Hide player", rtl)}</div>'
    tog = ' data-toggle="out"' if toggle else ""
    return (f'<div class="{classes("ap", f"p-{platform}")}" role="group" aria-label="{ar(title, rtl)}"{tog}>'
            f'{hd}{inner_top}{ctl}</div>')


CUR = ' aria-current="true"'


def listen_lines(rtl: bool, convo: bool) -> str:
    if convo:
        rows = [("Sam", "The period of a pendulum depends on its length.", False),
                ("Noor", "Not on its mass?", True),
                ("Sam", "No. Double the mass, and the period stays the same.", False)]
        return '<div class="lines">' + "".join(
            f'<div class="{classes("ln", now and "now")}"{CUR if now else ""}>'
            f'<small>{ar(who, rtl)}</small><span>{ar(text, rtl)}</span></div>' for who, text, now in rows) + "</div>"
    return (f'<div class="lines"><div class="ln now" aria-current="true"><small>{ar("Now reading", rtl)}</small>'
            f'<span>{ar("The period of a pendulum depends on its length.", rtl)}</span></div>'
            f'<div class="ln"><span>{ar("So only the length matters.", rtl)}</span></div></div>')


def listen_bar(rtl: bool) -> str:
    return (f'<div class="bar" role="progressbar" aria-valuenow="35" style="--v:35%"><i></i></div>'
            f'<div class="tms"><span>{num("1:12", rtl)}</span><span>{num("3:40", rtl)}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "v-mini":
        pill = (f'<div class="{classes("ap", f"p-{platform}", "mini")}" role="group" aria-label="{ar("Lecture 4", rtl)}">'
                f'{play_button(rtl, True)}<span class="nm">{ar("Physics", rtl)}<small>{ar("Lecture 4", rtl)} · {num("14:02", rtl)}</small></span>'
                f'<span class="tx" role="button" aria-label="{ar("Open the notebook", rtl)}">{ar("Open", rtl)}</span>'
                f'{button("close", "Close player", rtl)}<span class="bar" style="--v:30%"><i></i></span></div>')
        return f'<div class="ap-wrap lib">{pill}</div>'
    if state == "v-voice":
        return (f'<div class="{classes("ap", f"p-{platform}", "voice")}" role="group" aria-label="{ar("Voice note", rtl)}">'
                f'{play_button(rtl, False)}{wave(30, 0, 22)}<span class="tms">{num("0:12", rtl)}</span></div>')
    if state == "v-replay":
        bar = (f'<div class="{classes("ap", f"p-{platform}", "replay")}" role="group" aria-label="{ar("Replay strokes", rtl)}">'
               f'{play_button(rtl, True)}<span class="tm">{num("0:42", rtl)}</span>'
               f'<span class="tl" role="slider" aria-valuetext="0:42"><span class="tr"></span><span class="dn"></span><span class="th"></span></span>'
               f'<span class="spd" role="button">2×</span>{button("close", "Close", rtl)}</div>')
        return f'<div class="ap-wrap">{INK}{bar}</div>'
    if state == "v-fetching" or state == "disabled":
        fetch = (f'<div class="fetch" role="progressbar" aria-valuenow="40"><span>{ar("Fetching recording…", rtl)} {num("40", rtl)} %</span>'
                 f'<div class="bar" style="--v:40%"><i></i></div></div>')
        return f'<div class="ap-wrap">{INK}{player(platform, state, rtl, fetch, playing=False, dis=True)}</div>'
    if state in ("listen", "v-read"):
        convo = state == "listen"
        title = "Listen as a conversation" if convo else "Listen: Lab 4"
        top = listen_lines(rtl, convo) + listen_bar(rtl)
        return f'<div class="ap-wrap">{player(platform, state, rtl, top, title=title)}</div>'
    playing = state != "paused"
    top = scrubber(rtl, 20, focused=state == "focused")
    return f'<div class="ap-wrap">{INK}{player(platform, state, rtl, top, playing=playing, toggle=state == "playing")}</div>'
