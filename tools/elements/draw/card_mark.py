# SPDX-License-Identifier: GPL-3.0-or-later
"""Card mark: the small mark in a page's margin next to strokes that became a flashcard, with its popover."""

from ._common import classes, esc

AR = {
    "Flashcard": "بطاقة تعليمية",
    "Physics": "الفيزياء",
    "Due tomorrow": "مستحقة غدًا",
    "Last review: Good, 3 days ago": "آخر مراجعة: جيد، قبل ٣ أيام",
    "Suspended: not in reviews": "معلّقة: خارج المراجعات",
    "Review now": "راجع الآن",
    "Open card": "فتح البطاقة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# Drawn here (not in design/icons): a small card with two lines, the mark's glyph.
CARD = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 6.5h14v11H5z M8.5 10.5h7 M8.5 13.5h4.5"/></svg>')
INK = {False: "T = 2π √(L / g)", True: "ز = ٢π √(ل / ج)"}

CSS = """
.cm{width:100%;max-width:380px;display:grid;gap:0;justify-items:start}
.cm svg{fill:none;stroke:currentColor;stroke-linecap:round;stroke-linejoin:round}
.cm-page{position:relative;width:100%;overflow:hidden;padding:18px 16px 18px 52px;border-radius:10px;background-color:var(--c-page-tinted);
background-image:repeating-linear-gradient(to bottom,transparent 0 33px,var(--c-template-line-tinted) 33px 34px);background-position:0 8px}
[dir=rtl] .cm-page{padding:18px 52px 18px 16px}
.cm.white .cm-page{background-color:var(--c-page);background-image:repeating-linear-gradient(to bottom,transparent 0 33px,var(--c-template-line) 33px 34px)}
.cm-row{display:flex;align-items:center;min-height:34px}
.cm-ink{font:400 calc(var(--fs,17px)*1.25)/1 "Bradley Hand","Segoe Print","Noto Sans Arabic",cursive;color:var(--c-ink-display-cap);white-space:nowrap}
.cm-mark{position:absolute;top:21px;inset-inline-start:14px;width:26px;height:26px;border-radius:var(--mr);display:grid;place-items:center;
background:var(--e-card-mark-fill);color:var(--e-card-mark-icon);cursor:pointer;transition:transform .12s ease-out}
.cm-mark svg{width:18px;height:18px;stroke-width:2}
.cm-mark::before{content:"";position:absolute;inset:-9px}
.cm-mark::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-card-mark-icon);opacity:0;transition:opacity .12s}
.cm-mark.hover::after{opacity:.12}.cm-mark.pressed{transform:scale(.92)}
.cm-mark.focused{outline:2px solid var(--e-card-mark-focus);outline-offset:2px}
.cm-mark.sel{box-shadow:0 0 0 2px var(--c-page-tinted),0 0 0 4px var(--e-card-mark-ring)}
.cm.white .cm-mark{background:var(--e-card-mark-fill-untinted);color:var(--e-card-mark-icon-untinted)}
.cm.white .cm-mark.sel{box-shadow:0 0 0 2px var(--c-page),0 0 0 4px var(--e-card-mark-ring-untinted)}
.cm.white .cm-mark.focused{outline-color:var(--e-card-mark-focus-untinted)}
.cm-pop{position:relative;margin:12px 0 0 4px;width:min(290px,100%);display:grid;gap:4px;padding:14px 16px 8px;border-radius:var(--pr);
background:var(--e-card-mark-panel);box-shadow:inset 0 0 0 1px var(--e-card-mark-panel-edge),0 8px 24px rgba(0,0,0,.16);
transform-origin:24px 0;transition:transform .2s var(--spring),opacity .2s}
[dir=rtl] .cm-pop{margin:12px 4px 0 0;transform-origin:calc(100% - 24px) 0}
.cm-pop::before{content:"";position:absolute;top:-7px;inset-inline-start:20px;width:14px;height:14px;transform:rotate(45deg);
background:var(--e-card-mark-panel);box-shadow:-1px -1px 0 0 var(--e-card-mark-panel-edge)}
.cm-pop .k{font:600 calc(var(--fs,17px)*.7)/1.2 var(--ui);letter-spacing:.04em;text-transform:uppercase;color:var(--e-card-mark-text)}
.cm-pop .t{font:600 var(--fs,17px)/1.3 var(--ui);color:var(--e-card-mark-title)}
.cm-pop .s{font:400 calc(var(--fs,17px)*.82)/1.35 var(--ui);color:var(--e-card-mark-text)}
.cm-pop .a{display:flex;gap:18px;margin-top:4px}
.cm-pop .a span{min-height:44px;display:inline-flex;align-items:center;font:600 calc(var(--fs,17px)*.88)/1.2 var(--ui);color:var(--e-card-mark-action)}
.cm-pop .a span.dis{color:var(--e-card-mark-action-disabled)}
.cm.closed .cm-pop{transform:scale(.94);opacity:0}
/* iPad and iPhone: the popover with its arrow (13 pt corners); the mark a 26 pt rounded square, 44 pt target. */
.cm.p-apple{--mr:7px;--pr:13px}
/* Material 3: no popover in Material; our panel at 3 dp elevation, 16 dp corners, no arrow; 48 dp target. */
.cm.p-android{--mr:8px;--pr:16px}.cm.p-android .cm-pop::before{display:none}.cm.p-android .cm-pop{margin-top:8px}
/* HarmonyOS: bindPopup with its arrow, 16 vp corners. */
.cm.p-harmony{--mr:8px;--pr:16px}
"""

VARIANT_STATES = [
    ("v-white", "On a white page in the dark theme (Pages in dark theme: Untinted)"),
]


def _popover(rtl, suspended=False):
    status = "Suspended: not in reviews" if suspended else "Due tomorrow"
    review = classes(suspended and "dis")
    aria = ' aria-disabled="true"' if suspended else ""
    return (f'<div class="cm-pop" role="dialog" aria-label="{ar("Flashcard", rtl)}"><span class="k">{ar("Flashcard", rtl)}</span>'
            f'<span class="t">{ar("Physics", rtl)}</span><span class="s">{ar(status, rtl)}</span>'
            f'<span class="s">{ar("Last review: Good, 3 days ago", rtl)}</span><span class="a">'
            f'<span class="{review}" role="button"{aria}>{ar("Review now", rtl)}</span>'
            f'<span role="button">{ar("Open card", rtl)}</span></span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    """`motion` is the motion demo: tapping the mark opens and closes its popover."""
    white = state == "v-white"
    motion = state == "motion"
    mod = state if state in ("hover", "pressed", "focused") else ""
    sel = state in ("selected", "disabled", "v-white")
    pop = _popover(rtl, suspended=state == "disabled") if sel or motion else ""
    m_data = ' data-toggle="sel"' if motion else ""
    c_data = ' data-toggle="closed"' if motion else ""
    mark = (f'<span class="{classes("cm-mark", mod, sel and "sel")}" role="button" aria-label="{ar("Flashcard", rtl)}, '
            f'{ar("Physics", rtl)}" aria-expanded="{str(sel).lower()}"{m_data} data-press>{CARD}</span>')
    ink = "" if white else f'<span class="cm-ink">{esc(INK[rtl])}</span>'
    page = f'<div class="cm-page">{mark}<div class="cm-row">{ink}</div><div class="cm-row"></div></div>'
    cls = classes("cm", f"p-{platform}", white and "white", motion and "closed")
    return f'<div class="{cls}"{c_data}>{page}{pop}</div>'
