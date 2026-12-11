# SPDX-License-Identifier: GPL-3.0-or-later
"""Glow: the one blue Lumen light behind one hero surface; it breathes only while something is live."""

from ._common import classes, esc

AR = {
    "Today": "اليوم",
    "Thursday, 11 December": "الخميس، ١١ ديسمبر",
    "Syncing 3 notebooks": "تجري مزامنة ٣ دفاتر",
    "Recording · 02:14": "تسجيل · ٠٢:١٤",
    "Welcome to Inkstead": "مرحبًا بك في Inkstead",
    "Your notes stay yours.": "ملاحظاتك تبقى لك.",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# The light's strength is the shared glow token (--c-glow): tint with its alpha, transparent in high contrast and
# e-ink, so those themes show no light without a rule of their own.
CSS = """
.gl{position:relative;isolation:isolate;overflow:hidden;width:100%;max-width:340px;min-height:132px;padding:18px 20px;
background:var(--e-glow-card);color:var(--e-glow-title);display:grid;gap:4px;align-content:end;font-size:var(--fs,17px)}
.gl::before,.gl::after{content:"";position:absolute;pointer-events:none;z-index:-1;border-radius:50%}
.gl::before{inset-inline-start:-18%;top:-10%;width:92%;height:230%;
background:radial-gradient(closest-side,var(--c-glow),color-mix(in srgb,var(--c-glow) 40%,transparent) 55%,transparent)}
.gl::after{inset-inline-end:-12%;top:-70%;width:52%;height:170%;
background:radial-gradient(closest-side,color-mix(in srgb,var(--c-glow) 50%,transparent),transparent)}
.gl.hidden::before,.gl.hidden::after{display:none}
.gl.live::before{animation:gl-breathe 3800ms cubic-bezier(.45,0,.2,1) infinite alternate}
@keyframes gl-breathe{from{opacity:.55;transform:scale(.97)}to{opacity:.85;transform:none}}
.stage.m-reduced .gl.live::before{animation:none;opacity:.7}
.stage.m-eink .gl::before,.stage.m-eink .gl::after{display:none}
@media (prefers-reduced-motion:reduce){.gl.live::before{animation:none;opacity:.7}}
.gl .gt{font-weight:600;font-size:1.3em;line-height:1.15}
.gl .gs{color:var(--e-glow-text);font-size:.85em}
/* iPad and iPhone: the Today hero card, card radius 24, soft card shadow. */
.gl.p-apple{border-radius:24px;box-shadow:0 0 0 .5px rgba(10,14,30,.06),0 10px 24px -12px rgba(10,14,30,.25)}
/* Android: the same light in an M3 card, extra-large corners 28 dp. */
.gl.p-android{border-radius:28px}
.gl.p-harmony{border-radius:24px}
.gl.bleed{border-radius:0;max-width:none;min-height:150px;box-shadow:none;background:var(--c-surface)}
"""

VARIANT_STATES = [("live", "Hero card, live"), ("bleed", "Full bleed (FirstRun welcome)")]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "bleed":
        return (f'<div class="{classes("gl", f"p-{platform}", "bleed")}"><span class="gt">{ar("Welcome to Inkstead", rtl)}</span>'
                f'<span class="gs">{ar("Your notes stay yours.", rtl)}</span></div>')
    line = {"live": "Syncing 3 notebooks", "still": "Thursday, 11 December", "hidden": "Syncing 3 notebooks"}[state]
    return (f'<div class="{classes("gl", f"p-{platform}", state == "live" and "live", state == "hidden" and "hidden")}" '
            f'data-toggle="live"><span class="gt">{ar("Today", rtl)}</span><span class="gs">{ar(line, rtl)}</span></div>')
