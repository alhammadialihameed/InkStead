# SPDX-License-Identifier: GPL-3.0-or-later
"""Zoom window: the dashed box on the page and the large writing area under it, for small handwriting."""

from ._common import classes, esc

AR = {
    "Zoom window": "نافذة التكبير",
    "Writing area": "منطقة الكتابة",
    "Move back": "رجوع",
    "New line": "سطر جديد",
    "Close zoom window": "إغلاق نافذة التكبير",
    "Zoom box": "مربع التكبير",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# From design/icons: close. Drawn here (missing from design/icons), 24 by 24, stroke 1.75: arrow back, return.
CSS = """
.zww{display:grid;gap:12px;width:100%;max-width:440px;font-size:var(--fs,15px)}
.zwp{position:relative;height:96px;padding:14px 12px;border-radius:12px;background-color:var(--c-page);overflow:hidden;
background-image:linear-gradient(transparent 39px,var(--c-template-line) 39px 40px,transparent 40px),
linear-gradient(transparent 79px,var(--c-template-line) 79px 80px,transparent 80px)}
.zwp svg{position:absolute;left:12px;top:18px;width:120px;height:24px}
.zwp svg path,.zwa svg path{fill:none;stroke:var(--c-ink-black);stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.zwb{position:absolute;left:128px;top:14px;width:96px;height:30px;outline:1.5px dashed var(--e-zoom-window-box);
box-shadow:0 0 0 1.5px var(--e-zoom-window-halo);transition:left .3s var(--spring),top .3s var(--spring)}
.zwb.next{left:12px;top:54px}
.zwb.first{left:12px}
.zwq{display:flex;align-items:stretch;gap:4px;padding:6px;border-radius:var(--pr);background:var(--e-zoom-window-panel);
box-shadow:inset 0 0 0 1px var(--e-zoom-window-edge),0 -4px 18px rgba(0,0,0,.12);direction:ltr}
[dir=rtl] .zwq{direction:rtl}
.zwa{position:relative;flex:1;min-width:0;height:96px;border-radius:var(--ar);background-color:var(--e-zoom-window-area);
background-image:linear-gradient(transparent 70px,var(--e-zoom-window-line) 70px 71.5px,transparent 71.5px);
box-shadow:inset 0 0 0 1px var(--e-zoom-window-area-edge);overflow:hidden}
.zwa svg{position:absolute;left:10px;top:26px;width:85%;height:46px}
.zwa svg path{stroke-width:2.4}
.zwk{display:grid;align-content:space-between;gap:4px}
.zwi{display:grid;place-items:center;width:var(--tg);height:var(--tg);border-radius:var(--ir);color:var(--e-zoom-window-icon);cursor:pointer;
transition:transform .12s ease-out}
.zwi svg{width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.zwi.hover,.zwi.pressed{background:var(--e-zoom-window-hover)}
.zwi.pressed{transform:scale(.94)}
.zwi.off{color:var(--e-zoom-window-disabled);cursor:default}
.zwi.focused{outline:2px solid var(--e-zoom-window-focus);outline-offset:-2px}
[dir=rtl] .zwi.flip svg{transform:scaleX(-1)}
/* iPad (Zoom window is iPad only): a panel docked at the bottom, 16 pt corners, 44 pt buttons. */
.zww.p-apple{--pr:18px;--ar:10px;--tg:44px;--ir:10px}
/* Android tablets: a Material 3 bottom panel with 16 dp corners, 48 dp icon buttons (full round state layer). */
.zww.p-android{--pr:16px;--ar:8px;--tg:48px;--ir:999px}
/* HarmonyOS tablets: 20 vp corners, 40 vp buttons inside 48 vp targets. */
.zww.p-harmony{--pr:20px;--ar:12px;--tg:44px;--ir:12px}
"""

SMALL = "M2 16c4-9 7-10 9-3s3 7 6 0 5-9 8-1 4 7 7-1 M38 16c3-7 6-7 8 0s4 4 6-2 M62 18V6 M58 10h8 M74 16c4-9 7-9 9-2"
BIG = "M4 34c10-26 18-30 22-10s8 22 16 0 14-26 20-4 10 20 18-2 M96 34c8-20 14-20 18-2s10 10 16-6 M146 38V8 M138 18h16"
BACK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M19 12H5 M10 7l-5 5 5 5"/></svg>'
RETURN = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M19 6v6a3 3 0 0 1-3 3H5 M9 11l-4 4 4 4"/></svg>'
CLOSE = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12 M18 6L6 18"/></svg>'


def button(icon: str, label: str, rtl: bool, *mods: str, press: bool = False) -> str:
    dis = ' aria-disabled="true"' if "off" in mods else ""
    pr = " data-press" if press else ""
    return f'<span class="{classes("zwi", *mods)}" role="button" aria-label="{ar(label, rtl)}"{dis}{pr}>{icon}</span>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    back = button(BACK, "Move back", rtl, "flip", state == "focused" and "focused", state == "disabled" and "off")
    new = button(RETURN, "New line", rtl, "flip", state == "hover" and "hover", state == "pressed" and "pressed", press=True)
    close = button(CLOSE, "Close zoom window", rtl)
    tog = ' data-toggle="next"' if state == "rest" else ""
    box = classes("zwb", state == "disabled" and "first")
    small = "" if state == "disabled" else f'<svg viewBox="0 0 120 24" aria-hidden="true"><path d="{SMALL}"/></svg>'
    big = "" if state == "disabled" else f'<svg viewBox="0 0 200 46" preserveAspectRatio="xMinYMid meet" aria-hidden="true"><path d="{BIG}"/></svg>'
    return (f'<div class="{classes("zww", f"p-{platform}")}"><div class="zwp">{small}'
            f'<span class="{box}" role="img" aria-label="{ar("Zoom box", rtl)}"{tog}></span></div>'
            f'<div class="zwq" role="group" aria-label="{ar("Zoom window", rtl)}"><div class="zwk">{back}</div>'
            f'<div class="zwa" role="application" aria-label="{ar("Writing area", rtl)}">{big}</div>'
            f'<div class="zwk">{close}{new}</div></div></div>')
