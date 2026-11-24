# SPDX-License-Identifier: GPL-3.0-or-later
"""Presence cursor: who else is in a shared notebook, their named pens on this page, and Follow."""

from ._common import classes, esc

AR = {
    "Noor": "نور",
    "Sam": "سام",
    "N": "ن",
    "S": "س",
    "Noor and Sam": "نور وسام",
    "on this page": "في هذه الصفحة",
    "Follow Sam": "متابعة سام",
    "Following Sam": "تتابع سام",
    "Offline": "غير متصل",
    "was here 2 min ago": "كان هنا قبل دقيقتين",
    "Who's here": "الموجودون الآن",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CHECK = ('<svg class="pc-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>')
OFFLINE = ('<svg class="pc-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M7 18.5h10.5 M17.8 10.6A6 6 0 0 0 8.1 7.3 '
           'M6.2 12.1A3.3 3.3 0 0 0 7 18.5 M4 4l16 16"/></svg>')

CSS = """
.pc{display:grid;gap:10px;width:100%;max-width:420px;font-family:var(--ui)}
.pc-bar{display:flex;align-items:center;gap:10px;min-height:52px;padding:6px 8px 6px 12px;border-radius:var(--br,16px);
background:var(--e-presence-cursor-bar);box-shadow:inset 0 0 0 1px var(--e-presence-cursor-bar-edge),0 4px 14px rgba(0,0,0,.10);
transition:transform .3s var(--spring),opacity .3s ease-out}
.pc-av{display:flex;flex:none}
.pc-av span{width:30px;height:30px;border-radius:999px;display:grid;place-items:center;background:var(--e-presence-cursor-avatar);
color:var(--e-presence-cursor-initial);font:600 calc(var(--fs,17px)*.76)/1 var(--ui);box-shadow:inset 0 0 0 2px var(--pc,transparent),0 0 0 2px var(--e-presence-cursor-bar)}
.pc-av span+span{margin-inline-start:-6px}
.pc-av .p1{--pc:var(--e-presence-cursor-pointer-1)}.pc-av .p2{--pc:var(--e-presence-cursor-pointer-2)}
.pc.off .pc-av span{--pc:var(--e-presence-cursor-avatar-edge-offline);background:var(--e-presence-cursor-bar)}
.pc-who{flex:1;min-width:0;font-size:calc(var(--fs,17px)*.82);line-height:1.3;color:var(--e-presence-cursor-who)}
.pc-who b{font-weight:600}
.pc-who em{font-style:normal;color:var(--e-presence-cursor-where)}
.pc-who .off{display:flex;align-items:center;gap:6px;font-weight:600;color:var(--e-presence-cursor-offline)}
.pc-i{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.pc-f{position:relative;flex:none;display:inline-flex;align-items:center;gap:6px;min-height:var(--bh,36px);padding:0 14px;border-radius:var(--fr,999px);
color:var(--e-presence-cursor-follow);font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui);cursor:pointer;white-space:nowrap;
transition:background .2s ease-out,box-shadow .2s ease-out}
.pc-f .pc-i{display:none}
.pc-f.on{background:var(--e-presence-cursor-following-fill);color:var(--e-presence-cursor-following-label);
box-shadow:inset 0 0 0 1.5px var(--e-presence-cursor-following-edge)}
.pc-f.on .pc-i{display:block}
.pc-f.hover::after,.pc-f.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:currentColor;opacity:.08}
.pc-f.pressed::after{opacity:.12}
.pc-f.focused{outline:2px solid var(--e-presence-cursor-focus);outline-offset:2px}
.pc-f.dis{color:var(--e-presence-cursor-disabled);cursor:default}
.pc-page{position:relative;height:150px;border-radius:12px;background-color:var(--c-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 29px,var(--c-template-line) 29px 30px);background-position:0 12px;
box-shadow:inset 0 0 0 1px var(--c-outline)}
.pc-page svg.ink{position:absolute;inset:18px 18px auto 18px;width:calc(100% - 36px);height:90px}
.pc-page svg.ink path{fill:none;stroke:var(--c-ink-black);stroke-width:1.6;stroke-linecap:round;stroke-linejoin:round}
.pc-cur{position:absolute;display:grid;gap:2px;justify-items:start;transition:left .1s linear,top .1s linear,opacity .3s ease-out}
.pc-cur svg{width:20px;height:20px;overflow:visible}
.pc-cur svg path{stroke:var(--e-presence-cursor-pointer-edge);stroke-width:1.5;stroke-linejoin:round}
.pc-cur .tag{display:inline-flex;align-items:center;gap:5px;padding:3px 8px 3px 6px;border-radius:var(--tr,8px);margin-inline-start:12px;
background:var(--e-presence-cursor-tag);color:var(--e-presence-cursor-name);font:600 min(calc(var(--fs,17px)*.72),18.4px)/1.2 var(--ui);white-space:nowrap}
.pc-cur .tag i{width:8px;height:8px;border-radius:999px;background:var(--pc);box-shadow:0 0 0 1.5px var(--e-presence-cursor-name)}
.pc.off .pc-cur{opacity:0}
/* iPad and iPhone: bar with 16 pt corners in the solid Liquid Glass fallback, Follow as a capsule text button.
   Android: Material 3 surface bar with 12 dp corners, Follow a tonal-style button 40 dp tall with 20 dp corners.
   HarmonyOS: bar with 20 vp corners, Follow a capsule 36 vp. Name tags keep their shape on every platform. */
.pc.p-apple{--br:16px;--bh:36px;--fr:999px}
.pc.p-android{--br:12px;--bh:40px;--fr:20px}
.pc.p-harmony{--br:20px;--bh:36px;--fr:999px}
"""

INK = ('<svg class="ink" viewBox="0 0 300 90" preserveAspectRatio="none" aria-hidden="true">'
       '<path d="M2 20c14-9 22 6 34-3s18 4 30-2 20 5 34-1 14 3 26 0"/><path d="M2 50c10-6 24 5 36-2s22 3 40-1 18 4 30 0"/>'
       '<path d="M2 80c16-7 24 4 40-2s20 4 32-1"/></svg>')


def cursor(x: str, y: str, token: str, name: str) -> str:
    return (f'<span class="pc-cur" dir="ltr" style="left:{x};top:{y};--pc:var(--e-presence-cursor-{token})" aria-hidden="true">'
            f'<svg viewBox="0 0 20 20"><path d="M3 2l13 6.5-6 1.6L7.4 16z" fill="var(--e-presence-cursor-{token})"/></svg>'
            f'<span class="tag"><i></i>{name}</span></span>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    off = state == "offline"
    on = state in ("following",)
    fcls = classes("pc-f", on and "on", state == "hover" and "hover", state == "pressed" and "pressed",
                   state == "focused" and "focused", off and "dis")
    label = ar("Following Sam" if on else "Follow Sam", rtl)
    aria = f'role="button" aria-pressed="{str(on).lower()}"' + (' aria-disabled="true"' if off else "")
    if off:
        who = f'<span class="off">{OFFLINE}{ar("Offline", rtl)}</span><em>{ar("Sam", rtl)}, {ar("was here 2 min ago", rtl)}</em>'
    else:
        who = f'<b>{ar("Noor and Sam", rtl)}</b><br><em>{ar("on this page", rtl)}</em>'
    group = ar("Who's here", rtl)
    bar = (f'<div class="pc-bar" role="group" aria-label="{group}"><span class="pc-av">'
           f'<span class="p1">{ar("N", rtl)}</span><span class="p2">{ar("S", rtl)}</span></span>'
           f'<span class="pc-who">{who}</span><span class="{fcls}" {aria} data-toggle="on" data-press>{CHECK}{label}</span></div>')
    page = (f'<div class="pc-page">{INK}{cursor("62%", "40px", "pointer-2", ar("Sam", rtl))}'
            f'{cursor("18%", "86px", "pointer-1", ar("Noor", rtl))}</div>')
    return f'<div class="{classes("pc", f"p-{platform}", off and "off")}">{bar}{page}</div>'


VARIANT_STATES = [("rest", "Named cursors and who's here"), ("following", "Follow: your view keeps to Sam's"),
                  ("offline", "Offline: cursors leave, avatars turn to outlines")]
