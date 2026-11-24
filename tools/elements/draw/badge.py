# SPDX-License-Identifier: GPL-3.0-or-later
"""Badge: a small label on a tile, row or answer: count, Pinned, Sample, New, Leaves this device, Encrypted."""

from ._common import classes, esc

AR = {
    "Pinned": "مثبّت",
    "Sample": "نموذج",
    "New": "جديد",
    "Leaves this device": "يغادر هذا الجهاز",
    "Encrypted": "مشفّر",
    "Inbox": "الوارد",
    "Physics": "الفيزياء",
    "Edited today": "عُدّل اليوم",
    "Welcome": "مرحبًا",
    "Answered by your engine": "أجاب محرّكك",
    "Handwriting recognition": "التعرّف على الكتابة اليدوية",
    "Journal": "اليوميات",
    "3": "٣",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


# alert and lock-shield from design/icons; pin drawn here (missing from design/icons), 24 by 24, 1.75.
ICON = {
    "pin": '<path d="M9 4h6l-1 5 3.5 3.5v1.5h-11v-1.5L10 9z M12 14v6"/>',
    "alert": '<path d="M12 4l9 16H3z M12 10v4 M12 17h.01"/>',
    "lock-shield": ('<path d="M12 3.25l7 2.75v5.5c0 4.2-2.9 7.6-7 9.25-4.1-1.65-7-5.05-7-9.25V6z M9.5 12h5v4h-5z '
                    'M10.5 12v-1.25a1.5 1.5 0 0 1 3 0V12"/>'),
}


def icon(name: str) -> str:
    return f'<svg class="ic" viewBox="0 0 24 24" aria-hidden="true">{ICON[name]}</svg>'


CSS = """
.bdg-row{display:flex;flex-wrap:wrap;gap:10px;align-items:center}
.bdg{display:inline-flex;align-items:center;gap:4px;min-height:var(--h);padding:0 var(--px);border-radius:var(--r);
font:600 var(--bfs)/1.15 var(--ui);white-space:nowrap;transition:opacity .2s ease-out,transform .2s ease-out}
.bdg .ic{width:calc(var(--bfs)*1.15);height:calc(var(--bfs)*1.15);flex:none;fill:none;stroke:currentColor;stroke-width:1.75;
stroke-linecap:round;stroke-linejoin:round}
.bdg.neutral{background:var(--e-badge-neutral-fill);color:var(--e-badge-neutral-text)}
.bdg.new{background:var(--e-badge-new-fill);color:var(--e-badge-new-text)}
.bdg.warn{background:var(--e-badge-warning-fill);color:var(--e-badge-warning-text)}
.bdg.count{background:var(--e-badge-count-fill);color:var(--e-badge-count-text);justify-content:center;min-width:var(--h);
padding:0 var(--cpx);border-radius:999px;font-variant-numeric:tabular-nums}
.bdg.gone{opacity:0;transform:scale(.8)}
/* iPad and iPhone: capsules, caption 1 semibold (12 pt), 22 pt high; the count as in a list row. */
.bdg.p-apple{--h:22px;--px:8px;--cpx:7px;--r:999px;--bfs:calc(var(--fs,17px)*.72)}
/* Material 3: the Badge for counts (16 dp, label small 11 sp); labels with 8 dp corners (shape small), 24 dp. */
.bdg.p-android{--h:24px;--px:8px;--r:8px;--bfs:calc(var(--fs,17px)*.7)}
.bdg.p-android.count{--h:16px;--cpx:4px;--bfs:calc(var(--fs,17px)*.66)}
/* HarmonyOS: the HDS Badge for counts (16 vp); labels as capsules 20 vp, 12 fp. */
.bdg.p-harmony{--h:20px;--px:8px;--r:999px;--bfs:calc(var(--fs,17px)*.7)}
.bdg.p-harmony.count{--h:16px;--cpx:4px;--bfs:calc(var(--fs,17px)*.62)}
/* The place around the badge (stage only). */
.bdg-ctx{display:flex;align-items:center;gap:10px;min-height:44px;padding:6px 12px;border-radius:12px;width:100%;max-width:360px;
background:var(--c-surface-raised);color:var(--c-on-surface);font-size:var(--fs,17px)}
.bdg-ctx .nm{flex:1;min-width:0}
.bdg-ctx .nm small{display:block;font-size:calc(var(--fs,17px)*.76);color:var(--c-on-surface-muted)}
.bdg-ctx .cv{width:34px;height:44px;flex:none;border-radius:6px;background:var(--c-page);box-shadow:inset 0 0 0 1px var(--c-outline)}
"""

BADGES = {
    "count": ("count", None, "3"),
    "pinned": ("neutral", "pin", "Pinned"),
    "sample": ("neutral", None, "Sample"),
    "new": ("new", None, "New"),
    "leaves": ("warn", "alert", "Leaves this device"),
    "encrypted": ("neutral", "lock-shield", "Encrypted"),
}

VARIANT_STATES = [
    ("v-count", "Count, on a sidebar row"),
    ("v-pinned", "Pinned, under a tile"),
    ("v-sample", "Sample, the Welcome notebook"),
    ("v-new", "New, on a setting"),
    ("v-leaves", "Leaves this device, on an answer"),
    ("v-encrypted", "Encrypted, on a notebook"),
]

CONTEXT = {
    "count": ("Inbox", None, False),
    "pinned": ("Physics", "Edited today", True),
    "sample": ("Welcome", None, True),
    "new": ("Handwriting recognition", None, False),
    "leaves": ("Answered by your engine", None, False),
    "encrypted": ("Journal", "Edited today", True),
}


def badge(key: str, platform: str, rtl: bool, extra: str = "") -> str:
    tone, ic, words = BADGES[key]
    inner = (icon(ic) if ic else "") + ar(words, rtl)
    label = (' aria-label="' + ("٣ عناصر" if rtl else "3 items") + '"') if key == "count" else ""
    return f'<span class="{classes("bdg", tone, f"p-{platform}", extra)}"{label} data-toggle="gone">{inner}</span>'


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state.startswith("v-"):
        key = state[2:]
        name, sub, cover = CONTEXT[key]
        cv = '<span class="cv" aria-hidden="true"></span>' if cover else ""
        sub_html = f"<small>{ar(sub, rtl)}</small>" if sub else ""
        return (f'<div class="bdg-ctx">{cv}<span class="nm">{ar(name, rtl)}{sub_html}</span>'
                f'{badge(key, platform, rtl)}</div>')
    return '<div class="bdg-row">' + "".join(badge(k, platform, rtl) for k in BADGES) + "</div>"
