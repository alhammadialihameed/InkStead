# SPDX-License-Identifier: GPL-3.0-or-later
"""Lock badge: says a notebook or a page is locked, with an icon and a word."""

from ._common import classes, esc

AR = {
    "Locked": "مقفل",
    "Journal": "اليوميات",
    "Encrypted, 12 pages": "مشفّر، ١٢ صفحة",
    "Page 4": "الصفحة ٤",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


LOCK = ('<svg class="lb-i" viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 10.5h11v9h-11z '
        'M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"/></svg>')

CSS = """
.lb-wrap{display:flex;flex-wrap:wrap;gap:18px;align-items:flex-start;font-family:var(--ui)}
.lb{display:inline-flex;align-items:center;gap:4px;padding:var(--pad,3px 9px 3px 7px);border-radius:var(--r,999px);
background:var(--e-lock-badge-plate);color:var(--e-lock-badge-word);font:600 min(calc(var(--fs,17px)*.72),18.4px)/1.2 var(--ui);
box-shadow:0 1px 3px rgba(0,0,0,.22);white-space:nowrap;transition:opacity .12s ease-out}
.lb .lb-i{width:1.2em;height:1.2em;fill:none;stroke:var(--e-lock-badge-icon);stroke-width:1.9;stroke-linecap:round;stroke-linejoin:round;flex:none}
.lb.gone{opacity:0}
.lb-tile{display:grid;gap:6px;width:132px}
.lb-cover{position:relative;aspect-ratio:3/4;border-radius:var(--cr,12px);background:var(--e-lock-badge-cover);overflow:hidden;
box-shadow:0 1px 3px rgba(0,0,0,.18)}
.lb-cover::before{content:"";position:absolute;inset-block:0;inset-inline-start:0;width:12px;background:rgba(0,0,0,.22)}
.lb-cover .lb{position:absolute;top:8px;inset-inline-end:8px}
.lb-tile .tt{font:600 calc(var(--fs,17px)*.88)/1.3 var(--ui);color:var(--c-on-surface)}
.lb-tile .tm{font-size:calc(var(--fs,17px)*.76);color:var(--c-on-surface-muted)}
.lb-page{position:relative;width:230px;max-width:100%;aspect-ratio:210/240;border-radius:6px;background-color:var(--c-page);
background-image:repeating-linear-gradient(to bottom,transparent 0 23px,var(--c-template-line) 23px 24px);background-position:0 40px;
box-shadow:0 1px 3px rgba(0,0,0,.18)}
.lb-page .lb{position:absolute;top:10px;inset-inline-end:10px}
.lb-page .pn{position:absolute;top:12px;inset-inline-start:14px;font:500 calc(var(--fs,17px)*.7)/1 var(--ui);color:var(--c-ink-gray)}
.lb-page svg.ink{position:absolute;inset:44px 14px auto 14px;width:calc(100% - 28px);height:90px}
.lb-page svg.ink path{fill:none;stroke:var(--c-ink-black);stroke-width:1.6;stroke-linecap:round;stroke-linejoin:round}
/* iPad and iPhone: a capsule, as status badges in iOS. Android: Material 3 small chip shape, 8 dp corners.
   HarmonyOS: a capsule with HDS's tighter padding. */
.lb.p-apple{--r:999px}
.lb.p-android{--r:8px;--pad:4px 10px 4px 8px}
.lb.p-harmony{--r:999px;--pad:3px 8px 3px 6px}
.lb-tile.p-harmony{--cr:16px}
"""

INK = ('<svg class="ink" viewBox="0 0 200 90" preserveAspectRatio="none" aria-hidden="true">'
       '<path d="M2 18c14-9 22 6 34-3s18 4 30-2 20 5 34-1"/><path d="M2 42c10-6 24 5 36-2s22 3 40-1"/>'
       '<path d="M2 66c16-7 24 4 40-2s20 4 32-1 16 3 28 0"/></svg>')


def badge(platform: str, rtl: bool) -> str:
    word = ar("Locked", rtl)
    return f'<span class="lb p-{platform}" data-toggle="gone">{LOCK}{word}</span>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "on-page":
        return (f'<div class="lb-wrap"><div class="lb-page p-{platform}" role="img" '
                f'aria-label="{ar("Page 4", rtl)}, {ar("Locked", rtl)}"><span class="pn">{ar("Page 4", rtl)}</span>'
                f'{INK}{badge(platform, rtl)}</div></div>')
    return (f'<div class="lb-wrap"><div class="{classes("lb-tile", f"p-{platform}")}"><div class="lb-cover">'
            f'{badge(platform, rtl)}</div><span class="tt">{ar("Journal", rtl)}</span>'
            f'<span class="tm">{ar("Encrypted, 12 pages", rtl)}</span></div></div>')


VARIANT_STATES = [("on-tile", "On a tile"), ("on-page", "On a locked page")]
