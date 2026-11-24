# SPDX-License-Identifier: GPL-3.0-or-later
"""Video on the page: a video as its first frame with play and its length; ink written while it plays links to it."""

from ._common import classes, esc

AR = {
    "Play": "تشغيل",
    "Pause": "إيقاف مؤقت",
    "Pendulum lab, video, 12 minutes 14 seconds": "تجربة البندول، فيديو، ١٢ دقيقة و١٤ ثانية",
    "12:14": "١٢:١٤",
    "3:42 / 12:14": "٣:٤٢ / ١٢:١٤",
    "Linked to 3:42": "مرتبط بـ ٣:٤٢",
    "Can't play here": "لا يمكن تشغيله هنا",
    "Open in another app": "فتح في تطبيق آخر",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PLAY = '<svg class="vp-i" viewBox="0 0 24 24" aria-hidden="true"><path class="fill" d="M8 5.5v13l10.5-6.5z"/></svg>'
PAUSE = '<svg class="vp-i" viewBox="0 0 24 24" aria-hidden="true"><path class="fill" d="M7 5h3.5v14H7zM13.5 5H17v14h-3.5z"/></svg>'
NOPLAY = ('<svg class="vp-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M8 5.5v13l10.5-6.5z M4 4l16 16"/></svg>')
LINK = ('<svg class="vp-i sm" viewBox="0 0 24 24" aria-hidden="true"><path d="M10 14a4 4 0 0 0 5.66 0l3-3a4 4 0 0 0-5.66-5.66l-1 1 '
        'M14 10a4 4 0 0 0-5.66 0l-3 3a4 4 0 0 0 5.66 5.66l1-1"/></svg>')

CSS = """
.vp-page{display:grid;grid-template-columns:minmax(0,1fr);gap:12px;justify-items:start;width:100%;max-width:380px;padding:16px;border-radius:12px;background:var(--c-page);
box-shadow:inset 0 0 0 1px var(--c-outline);font-family:var(--ui)}
.vp{position:relative;width:100%;max-width:320px;aspect-ratio:16/9;border-radius:var(--r,12px);overflow:visible;cursor:pointer}
.vp .poster{position:absolute;inset:0;border-radius:inherit;overflow:hidden;
background:linear-gradient(160deg,var(--c-ink-light-blue),var(--c-ink-blue) 70%)}
.vp .poster svg{position:absolute;inset:0;width:100%;height:100%}
.vp .poster path{fill:none;stroke:var(--c-ink-white);stroke-width:2;stroke-linecap:round}
.vp .poster circle{fill:var(--c-ink-white)}
.vp-i{width:24px;height:24px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.vp-i .fill{fill:currentColor;stroke:none}
.vp-i.sm{width:16px;height:16px}
.vp .play{position:absolute;top:50%;left:50%;width:var(--pb,52px);height:var(--pb,52px);margin:calc(var(--pb,52px)/-2) 0 0 calc(var(--pb,52px)/-2);
border-radius:var(--pr,999px);display:grid;place-items:center;background:var(--e-video-on-page-plate);color:var(--e-video-on-page-icon);
box-shadow:0 2px 8px rgba(0,0,0,.25);transition:transform .15s ease-out}
.vp .play .vp-i{width:26px;height:26px}
.vp.pressed .play{transform:scale(.94)}
.vp.hover .play{box-shadow:0 0 0 4px rgba(255,255,255,.35),0 2px 8px rgba(0,0,0,.25)}
.vp .len{position:absolute;bottom:8px;inset-inline-end:8px;padding:2px 7px;border-radius:var(--lr,6px);background:var(--e-video-on-page-plate);
color:var(--e-video-on-page-time);font:600 calc(var(--fs,17px)*.7)/1.3 var(--ui);font-variant-numeric:tabular-nums}
.vp .ctl{position:absolute;inset-inline:8px;bottom:8px;display:none;align-items:center;gap:8px;padding:4px 10px 4px 4px;border-radius:var(--cr,999px);
background:var(--e-video-on-page-plate);color:var(--e-video-on-page-icon)}
.vp .ctl .pp{width:32px;height:32px;display:grid;place-items:center;flex:none}
.vp .ctl .trk{position:relative;flex:1;height:4px;border-radius:2px;background:var(--e-video-on-page-track)}
.vp .ctl .trk b{position:absolute;inset-block:0;inset-inline-start:0;width:30%;border-radius:2px;background:var(--e-video-on-page-played)}
.vp .ctl .tm{font:500 calc(var(--fs,17px)*.66)/1 var(--ui);color:var(--e-video-on-page-elapsed);font-variant-numeric:tabular-nums;white-space:nowrap}
.vp.playing .ctl{display:flex}.vp.playing .play,.vp.playing .len{display:none}
.vp.sel{outline:1.5px solid var(--e-video-on-page-handle);outline-offset:3px;box-shadow:0 0 0 6.5px var(--e-video-on-page-handle-ring)}
.vp .h{display:none;position:absolute;width:10px;height:10px;border-radius:999px;background:var(--e-video-on-page-handle);
box-shadow:0 0 0 2px var(--e-video-on-page-handle-ring)}
.vp.sel .h{display:block}
.vp .h.a{top:-8px;inset-inline-start:-8px}.vp .h.b{top:-8px;inset-inline-end:-8px}
.vp .h.c{bottom:-8px;inset-inline-start:-8px}.vp .h.d{bottom:-8px;inset-inline-end:-8px}
.vp.focused{outline:2px solid var(--e-video-on-page-focus);outline-offset:3px;box-shadow:0 0 0 7px var(--e-video-on-page-handle-ring)}
.vp .err{position:absolute;inset-inline:10px;bottom:10px;display:none;gap:2px;padding:8px 10px;border-radius:10px;
background:var(--e-video-on-page-plate);font-size:calc(var(--fs,17px)*.76);line-height:1.3}
.vp .err b{color:var(--e-video-on-page-message);font-weight:600}
.vp .err span{color:var(--e-video-on-page-action);font-weight:600}
.vp.dis{cursor:default}.vp.dis .err{display:grid}.vp.dis .len{display:none}
.vp.dis .play{color:var(--e-video-on-page-disabled);top:38%}
.vp-ink{display:flex;align-items:center;gap:10px;width:100%;max-width:320px}
.vp-ink svg.hw{flex:1 1 60px;min-width:0;height:30px}
.vp-ink svg.hw path{fill:none;stroke:var(--c-ink-blue);stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round}
.vp-chip{display:inline-flex;align-items:center;gap:5px;padding:4px 9px 4px 7px;border-radius:var(--kr,8px);background:var(--e-video-on-page-link-chip);
color:var(--e-video-on-page-link-text);font:600 calc(var(--fs,17px)*.7)/1.2 var(--ui);white-space:nowrap;font-variant-numeric:tabular-nums}
/* iPad and iPhone: 12 pt corners, a 52 pt round play button and capsule controls (solid fallback of Liquid Glass).
   Android: 12 dp corners, Media3-style 56 dp play button and a controls row with 8 dp corners.
   HarmonyOS: 16 vp corners, a 48 vp play button and capsule controls. */
.vp.p-apple{--r:12px;--pb:52px;--cr:999px}
.vp.p-android{--r:12px;--pb:56px;--cr:8px;--lr:4px}
.vp.p-harmony{--r:16px;--pb:48px;--cr:999px}
"""

SCENE = ('<svg viewBox="0 0 320 180" preserveAspectRatio="xMidYMid slice" aria-hidden="true">'
         '<path d="M60 30h200"/><path d="M160 30l-38 92"/><circle cx="122" cy="126" r="11"/>'
         '<path d="M160 30l38 92" stroke-dasharray="4 6"/></svg>')
HW = ('<svg class="hw" viewBox="0 0 200 30" preserveAspectRatio="none" aria-hidden="true">'
      '<path d="M2 18c10-10 16 6 26-2s14 6 24 0 14-6 22 2 12-6 22-1 14 4 24-2"/></svg>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    playing = state == "playing"
    dis = state == "disabled"
    cls = classes("vp", f"p-{platform}", playing and "playing", state == "pressed" and "pressed", state == "hover" and "hover",
                  state == "selected" and "sel", state == "focused" and "focused", dis and "dis")
    name = ar("Pendulum lab, video, 12 minutes 14 seconds", rtl)
    aria = f'role="button" aria-label="{name}"' + (' aria-disabled="true"' if dis else "")
    handles = '<span class="h a"></span><span class="h b"></span><span class="h c"></span><span class="h d"></span>'
    ctl = (f'<span class="ctl"><span class="pp" aria-label="{ar("Pause", rtl)}">{PAUSE}</span><span class="trk"><b></b></span>'
           f'<span class="tm">{ar("3:42 / 12:14", rtl)}</span></span>')
    err = f'<span class="err"><b>{ar(CANT, rtl)}</b><span>{ar("Open in another app", rtl)}</span></span>'
    video = (f'<div class="{cls}" {aria} data-toggle="playing" data-press><span class="poster">{SCENE}</span>'
             f'<span class="play">{NOPLAY if dis else PLAY}</span><span class="len">{ar("12:14", rtl)}</span>{ctl}{err}{handles}</div>')
    ink = ""
    if playing:
        ink = f'<div class="vp-ink">{HW}<span class="vp-chip">{LINK}{ar("Linked to 3:42", rtl)}</span></div>'
    return f'<div class="vp-page">{video}{ink}</div>'


CANT = "Can't play here"

VARIANT_STATES = [("rest", "First frame, play and length"), ("playing", "Playing, ink linked"),
                  ("disabled", "Can't play here")]
