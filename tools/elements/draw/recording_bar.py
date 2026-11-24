# SPDX-License-Identifier: GPL-3.0-or-later
"""Recording bar: the capsule in the title bar while recording, and the recording card that grows from it."""

from ._common import classes, esc

AR = {
    "Physics": "الفيزياء",
    "Recording": "تسجيل",
    "Paused": "متوقف مؤقتًا",
    "Timeline so far": "المخطط الزمني حتى الآن",
    "Mark moment": "تحديد لحظة",
    "Pause": "إيقاف مؤقت",
    "Resume": "متابعة",
    "Stop": "إيقاف",
    "Ask": "اسأل",
    "Live transcript": "النص المباشر",
    "so the period depends only on the length": "إذن الزمن الدوري يعتمد على الطول فقط",
    "and on g": "وعلى g",
    "Recording controls": "أدوات التسجيل",
    "Back": "رجوع",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


def num(s: str, rtl: bool) -> str:
    return s.translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")) if rtl else s


# Drawn here (not in design/icons): pause, play, flag, sparkle (Ask), back chevron (24 by 24, stroke 1.75).
PATHS = {
    "pause": "M9 5.5v13 M15 5.5v13",
    "play": "M8 5.5v13l10-6.5z",
    "flag": "M6 20.5v-16 M6 4.5h11l-2.5 4 2.5 4H6",
    "ask": "M12 3.5l1.8 4.7 4.7 1.8-4.7 1.8L12 16.5l-1.8-4.7L5.5 10l4.7-1.8z M18.5 15.5l.8 2 2 .8-2 .8-.8 2-.8-2-2-.8 2-.8z",
    "back": "M15 5.5L8.5 12l6.5 6.5",
}


def icon(name: str) -> str:
    return f'<svg class="rcb-i" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.rcb{position:relative;display:grid;gap:0;width:100%;max-width:420px;font-family:var(--ui);border-radius:12px;overflow:hidden;
background:var(--c-page)}
.rcb .rcb-i{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.rcb .tb{display:flex;align-items:center;gap:8px;min-height:52px;padding:0 10px;background:var(--c-surface-raised);
box-shadow:inset 0 -1px 0 var(--c-outline);color:var(--c-on-surface)}
[dir=rtl] .rcb .tb .bk svg{transform:scaleX(-1)}
.rcb .tb .ti{flex:1;min-width:0;font:600 var(--fs,17px)/1.2 var(--ui);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.rcb .cps{position:relative;display:inline-flex;align-items:center;gap:8px;min-height:var(--ch);padding:0 14px 0 12px;
border-radius:var(--cr);background:var(--e-recording-bar-capsule);color:var(--e-recording-bar-time);
box-shadow:inset 0 0 0 1.5px var(--e-recording-bar-capsule-edge);font:600 calc(var(--fs,17px)*.88)/1 var(--ui);
font-variant-numeric:tabular-nums;cursor:pointer;transition:background .2s ease-out,box-shadow .2s ease-out}
.rcb .cps.open{box-shadow:inset 0 0 0 2.5px var(--e-recording-bar-capsule-edge)}
.rcb .cps .dot{width:10px;height:10px;border-radius:50%;background:var(--e-recording-bar-dot);animation:rcb-breathe 1.6s ease-in-out infinite}
.stage.m-reduced .rcb .cps .dot,.stage.m-eink .rcb .cps .dot{animation:none}
@keyframes rcb-breathe{50%{opacity:.55;transform:scale(.8)}}
.rcb .cps.paused{background:var(--e-recording-bar-paused);box-shadow:inset 0 0 0 1.5px var(--e-recording-bar-paused-edge)}
.rcb .cps.paused .pz{display:inline-flex;align-items:center;gap:4px;color:var(--e-recording-bar-paused-icon)}
.rcb .cps.paused .tm{color:var(--e-recording-bar-time)}
.rcb .cps::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-recording-bar-time);opacity:0}
.rcb .cps.hover::after{opacity:.08}
.rcb .cps.focused{outline:2px solid var(--e-recording-bar-focus);outline-offset:2px}
.rcb .pg{position:relative;min-height:70px;padding:12px 16px;background-color:var(--c-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 27px,var(--c-template-line) 27px 28px)}
.rcb .pg svg{display:block;width:180px;height:40px}
.rcb .pg path{fill:none;stroke:#1a1a1a;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.rcb .stk{display:grid;grid-template-columns:minmax(0,1fr)}.rcb .stk>*{grid-area:1/1}
.rcb .card{position:relative;z-index:1;justify-self:end;align-self:start;margin:6px 8px 14px;width:min(340px,calc(100% - 16px));display:grid;gap:12px;padding:var(--kp);
border-radius:var(--kr);background:var(--e-recording-bar-card);color:var(--e-recording-bar-title);
box-shadow:inset 0 0 0 1px var(--e-recording-bar-card-edge),0 10px 30px rgba(0,0,0,.18);transform-origin:top right;
transition:opacity .2s ease-out,transform .2s ease-out}
[dir=rtl] .rcb .card{transform-origin:top left}
.rcb .card.out{opacity:0;transform:scale(.94)}
.rcb .big{font:600 calc(var(--fs,17px)*1.65)/1 var(--ui);font-variant-numeric:tabular-nums;display:flex;align-items:center;gap:10px}
.rcb .big .dot{width:12px;height:12px;border-radius:50%;background:var(--e-recording-bar-dot)}
.rcb .big .pz{color:var(--e-recording-bar-paused-icon);display:inline-flex}
.rcb .lbl{font:500 calc(var(--fs,17px)*.72)/1.3 var(--ui);color:var(--e-recording-bar-label)}
.rcb .tl{position:relative;direction:ltr;height:42px}
.rcb .tl .tr{position:absolute;left:0;right:0;bottom:6px;height:4px;border-radius:2px;background:var(--e-recording-bar-track)}
.rcb .tl .rec{position:absolute;left:0;width:var(--done,82%);bottom:5px;height:6px;border-radius:3px;background:var(--e-recording-bar-recorded)}
.rcb .tl .fl{position:absolute;bottom:12px;display:grid;justify-items:start;transform:translateX(-1px)}
.rcb .tl .fl b{display:grid;place-items:center;min-width:18px;height:18px;padding:0 4px;border-radius:4px 9px 9px 4px;
background:var(--e-recording-bar-mark);color:var(--e-recording-bar-mark-number);font:700 11px/1 var(--ui)}
.rcb .tl .fl i{display:block;width:2px;height:8px;background:var(--e-recording-bar-mark)}
.rcb .ends{display:flex;justify-content:space-between;direction:ltr;margin-top:-6px}
.rcb .acts{display:flex;flex-wrap:wrap;gap:8px}
.rcb .bt{position:relative;display:inline-flex;align-items:center;justify-content:center;gap:6px;flex:1 1 auto;min-height:44px;
padding:0 12px;border-radius:var(--br);background:var(--e-recording-bar-button);color:var(--e-recording-bar-button-label);
font:600 calc(var(--fs,17px)*.82)/1.15 var(--ui);cursor:pointer}
.rcb .bt.pressed{transform:scale(.96)}
.rcb .bt.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:.12}
.rcb .bt.dis{color:var(--e-recording-bar-disabled);cursor:default}
.rcb .bt.focused{outline:2px solid var(--e-recording-bar-focus);outline-offset:2px}
.rcb .bt.stop{flex:0 0 auto;width:52px;padding:0;background:var(--e-recording-bar-stop);color:var(--e-recording-bar-stop-icon)}
.rcb .bt.stop i{width:14px;height:14px;border-radius:3px;background:currentColor}
.rcb .live{display:grid;gap:2px;padding-top:10px;box-shadow:inset 0 1px 0 var(--e-recording-bar-card-edge)}
.rcb .live p{margin:0;font:400 calc(var(--fs,17px)*.88)/1.4 var(--ui);color:var(--e-recording-bar-live)}
.rcb .live p span{color:var(--e-recording-bar-tentative)}
/* iPad and iPhone: a capsule in the title bar, 32 pt; the card is a popover (iPhone: a sheet) with 20 pt corners. */
.rcb.p-apple{--ch:32px;--cr:999px;--kp:16px;--kr:20px;--br:12px}
/* Android: a 32 dp pill in the top app bar; the card in Material's popup shape, 16 dp corners, tonal buttons as pills. */
.rcb.p-android{--ch:32px;--cr:999px;--kp:16px;--kr:16px;--br:999px}
/* HarmonyOS: a 32 vp capsule in the title bar; the card in the HDS popup shape, 20 vp corners, 40 vp capsule buttons. */
.rcb.p-harmony{--ch:32px;--cr:999px;--kp:16px;--kr:20px;--br:999px}
"""

VARIANT_STATES = [
    ("v-live", "Live transcript in the card"),
    ("v-ask", "Ask during the recording (M12)"),
]

INK = ('<svg viewBox="0 0 180 40" aria-hidden="true"><path d="M4 28c6-14 10-16 12-5s5 12 10 0 8-14 12-2 6 10 11 0 '
       'M58 26c4-9 9-10 10-2s-8 8-5 2 M80 30V12 M75 18h10 M94 28c5-12 10-12 12-3s5 7 9-3 5-5 9 3 M132 24h18 M141 16v16"/></svg>')


def capsule(state: str, rtl: bool, paused: bool = False, open_: bool = False) -> str:
    t = num("12:48", rtl)
    cls = classes("cps", paused and "paused", open_ and "open", state == "hover" and "hover", state == "focused" and "focused")
    if paused:
        inner = (f'<span class="pz">{icon("pause")}<span>{ar("Paused", rtl)}</span></span>'
                 f'<span class="tm">{t}</span>')
        label = f'{ar("Paused", rtl)}, {t}'
    else:
        inner = f'<span class="dot" aria-hidden="true"></span><span>{t}</span>'
        label = f'{ar("Recording", rtl)}, {t}'
    tog = ' data-toggle="paused"' if state == "recording" else ""
    return (f'<span class="{cls}" role="button" aria-label="{label}" aria-expanded="{str(open_).lower()}" '
            f'data-press{tog}>{inner}</span>')


def timeline(rtl: bool) -> str:
    flags = "".join(f'<span class="fl" style="left:{x}%"><b>{num(str(n), rtl)}</b><i></i></span>'
                    for n, x in ((1, 18), (2, 46), (3, 71)))
    return (f'<div><div class="lbl">{ar("Timeline so far", rtl)}</div>'
            f'<div class="tl" role="img" aria-label="{ar("Timeline so far", rtl)}"><span class="tr"></span><span class="rec"></span>{flags}</div>'
            f'<div class="ends lbl"><span>{num("0:00", rtl)}</span><span>{num("12:48", rtl)}</span></div></div>')


def button(name: str, label: str, rtl: bool, *mods: str, press: bool = False) -> str:
    attrs = 'role="button"' + (' aria-disabled="true"' if "dis" in mods else "") + (" data-press" if press else "")
    return f'<span class="{classes("bt", *mods)}" {attrs}>{icon(name)}<span>{ar(label, rtl)}</span></span>'


def card(state: str, rtl: bool, paused: bool = False, live: bool = False, ask: bool = False) -> str:
    big = (f'<span class="pz">{icon("pause")}</span>' if paused else '<span class="dot" aria-hidden="true"></span>')
    mark = button("flag", "Mark moment", rtl, state == "pressed" and "pressed", paused and "dis", press=True)
    mid = button("play", "Resume", rtl) if paused else button("pause", "Pause", rtl)
    askb = button("ask", "Ask", rtl) if ask else ""
    stop = f'<span class="bt stop" role="button" aria-label="{ar("Stop", rtl)}"><i></i></span>'
    livep = ""
    if live or ask:
        livep = (f'<div class="live"><div class="lbl">{ar("Live transcript", rtl)}</div><p>…{ar("so the period depends only on the length", rtl)} '
                 f'<span>{ar("and on g", rtl)}</span></p></div>')
    tog = ' data-toggle="out"' if state == "card" else ""
    return (f'<div class="card" role="dialog" aria-label="{ar("Recording controls", rtl)}"{tog}>'
            f'<div class="big">{big}<span>{num("12:48", rtl)}</span></div>{timeline(rtl)}'
            f'<div class="acts">{mark}{mid}{askb}{stop}</div>{livep}</div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    paused = state in ("paused", "disabled")
    with_card = state in ("card", "pressed", "disabled", "paused", "v-live", "v-ask")
    cap = capsule(state, rtl, paused=paused, open_=with_card)
    bar = (f'<div class="tb"><span class="bk" aria-label="{ar("Back", rtl)}">{icon("back")}</span>'
           f'<span class="ti">{ar("Physics", rtl)}</span>{cap}</div>')
    page = f'<div class="pg">{INK}</div>'
    body = ""
    if with_card:
        body = card(state, rtl, paused=paused, live=state == "v-live", ask=state == "v-ask")
    return f'<div class="{classes("rcb", f"p-{platform}")}">{bar}<div class="stk">{page}{body}</div></div>'
