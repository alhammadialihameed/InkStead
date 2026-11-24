# SPDX-License-Identifier: GPL-3.0-or-later
"""Sync status: the pill, the sync card at the sidebar foot, Needs attention and the indexing bar."""

from ._common import classes, esc

AR = {
    "Synced": "متزامن",
    "Up to date": "محدّث",
    "Syncing…": "جارٍ المزامنة…",
    "Sending 12 changes": "يُرسل ١٢ تغييرًا",
    "Offline": "غير متصل",
    "3 changes wait, saved on this iPad": "٣ تغييرات تنتظر، محفوظة على هذا الآيباد",
    "Needs attention": "يحتاج إلى انتباه",
    "Sync stopped a day ago. 14 changes are saved here.": "توقفت المزامنة قبل يوم. ١٤ تغييرًا محفوظة هنا.",
    "Indexing, 26%": "الفهرسة، ٢٦٪",
    "1,240 of 4,800 files": "١٬٢٤٠ من ٤٬٨٠٠ ملف",
    "Moving to a new server": "جارٍ النقل إلى خادم جديد",
    "Opens when the move ends": "يُفتح عند انتهاء النقل",
    "Sync": "المزامنة",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.ss{position:relative;display:grid;grid-template-columns:auto 1fr;align-items:center;column-gap:10px;width:100%;max-width:var(--w);
min-height:var(--h);padding:var(--pad);border-radius:var(--r);background:var(--e-sync-status-container);
box-shadow:inset 0 0 0 1px var(--e-sync-status-edge);cursor:pointer;text-align:start}
.ss::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-sync-status-label);opacity:0}
.ss.hover::after{opacity:.06}.ss.pressed::after{opacity:.1}
.ss.focused{outline:2px solid var(--e-sync-status-focus);outline-offset:2px}
.ss .ic,.ss .tx{display:grid}
.ss:not(.pill) .ic{align-self:start;margin-top:1px}
.ss .ic>*,.ss .tx>*{grid-area:1/1;transition:opacity .2s ease-out}
.ss .ic svg{width:calc(var(--fs,15px)*1.47);height:calc(var(--fs,15px)*1.47);fill:none;stroke:currentColor;stroke-width:1.75;
stroke-linecap:round;stroke-linejoin:round}
.ss .b{opacity:0}.ss.go .a{opacity:0}.ss.go .b{opacity:1}
.ss .l{font:600 var(--fs,15px)/1.3 var(--ui);color:var(--e-sync-status-label)}
.ss .d{display:block;font-weight:400;font-size:calc(var(--fs,15px)*.87);color:var(--e-sync-status-detail)}
.ss .ok{color:var(--e-sync-status-synced-icon)}.ss .run{color:var(--e-sync-status-syncing-icon)}
.ss .off{color:var(--e-sync-status-offline-icon)}.ss .att{color:var(--e-sync-status-attention-icon)}
.stage:not(.m-reduced):not(.m-eink) .ss.go .run svg{animation:ss-turn 2.4s linear infinite}
@keyframes ss-turn{to{transform:rotate(360deg)}}
.ss .bar{grid-column:1/-1;position:relative;height:4px;margin-top:8px;border-radius:2px;background:var(--e-sync-status-track);overflow:hidden}
.ss .bar i{position:absolute;inset-block:0;inset-inline-start:0;width:26%;border-radius:inherit;background:var(--e-sync-status-bar)}
.ss.dis{cursor:default;box-shadow:inset 0 0 0 1px var(--e-sync-status-disabled)}
.ss.dis .l,.ss.dis .d,.ss.dis .ic>span{color:var(--e-sync-status-disabled)}
/* The pill: in the toolbar's More menu and on iPhone's Notes tab; always an icon and words. */
.ss-row .ss.pill{display:inline-grid;width:auto;--h:28px;--pad:2px 12px 2px 8px;--r:999px;column-gap:6px}
.ss.pill .ic svg{width:18px;height:18px}
.ss.pill .l{font-weight:500;font-size:calc(var(--fs,15px)*.87)}
.ss-row{display:flex;flex-wrap:wrap;gap:8px}
/* iPad and iPhone: the card at the sidebar foot, 12 pt corners, 15 pt label, 13 pt detail. */
.ss.p-apple{--w:280px;--h:52px;--pad:8px 12px;--r:12px}
.ss.p-apple.pressed{transform:scale(.98)}
/* Material 3: an outlined card in the navigation drawer's foot, 12 dp corners, 14 sp label, 12 sp detail, 56 dp. */
.ss.p-android{--w:300px;--h:56px;--pad:8px 16px;--r:12px;font-size:calc(var(--fs,15px)*.94)}
.ss.p-android .l{font-weight:500;font-size:calc(var(--fs,15px)*.94)}
/* HarmonyOS: a card in the side bar's foot, 16 vp corners, 14 fp label, 12 fp detail. */
.ss.p-harmony{--w:280px;--h:56px;--pad:8px 12px;--r:16px}
.ss.p-harmony .l{font-weight:500;font-size:calc(var(--fs,15px)*.94)}
"""

ICONS = {
    "ok": '<path d="M7 18.5h10a4 4 0 0 0 .6-8 6 6 0 0 0-11.4 1.6A3.3 3.3 0 0 0 7 18.5z M9.5 14.2l2 2 3.5-3.5"/>',
    "run": '<path d="M19 12a7 7 0 0 1-12.2 4.7 M5 12a7 7 0 0 1 12.2-4.7 M17.5 3.5v4h-4 M6.5 20.5v-4h4"/>',
    "off": '<path d="M7 18.5h10.5 M17.8 10.6A6 6 0 0 0 8.1 7.3 M6.2 12.1A3.3 3.3 0 0 0 7 18.5 M4 4l16 16"/>',
    "att": '<path d="M12 4l9 16H3z M12 10v4 M12 17h.01"/>',
}

# state -> (icon, label, detail)
CONTENT = {
    "synced": ("ok", "Synced", "Up to date"),
    "syncing": ("run", "Syncing…", "Sending 12 changes"),
    "offline": ("off", "Offline", "3 changes wait, saved on this iPad"),
    "attention": ("att", "Needs attention", "Sync stopped a day ago. 14 changes are saved here."),
    "indexing": ("run", "Indexing, 26%", "1,240 of 4,800 files"),
    "disabled": ("run", "Moving to a new server", "Opens when the move ends"),
}

VARIANT_STATES = [
    ("pill", "Pill"), ("synced", "Sync card at the sidebar foot"), ("attention", "Needs attention"),
    ("indexing", "Indexing bar"),
]


def svg(key: str, cls: str = "") -> str:
    return f'<svg class="{classes(key, cls)}" viewBox="0 0 24 24" aria-hidden="true">{ICONS[key]}</svg>'


def layer(state: str, rtl: bool, cls: str) -> tuple[str, str]:
    icon, label, detail = CONTENT[state]
    return (f'<span class="{classes(icon, cls)}">{svg(icon)}</span>',
            f'<span class="{cls}"><span class="l">{ar(label, rtl)}<span class="d">{ar(detail, rtl)}</span></span></span>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "pill":
        pills = []
        for key in ("synced", "syncing", "offline"):
            icon, label, _ = CONTENT[key]
            pills.append(f'<span class="{classes("ss", "pill", f"p-{platform}", key == "syncing" and "go")}" role="button">'
                         f'<span class="ic"><span class="{icon}">{svg(icon)}</span></span>'
                         f'<span class="tx"><span class="l">{ar(label, rtl)}</span></span></span>')
        return f'<div class="ss-row">{"".join(pills)}</div>'
    base = {"hover": "synced", "pressed": "synced", "focused": "synced"}.get(state, state)
    two = base in ("synced", "syncing")
    if two:
        ia, ta = layer("synced", rtl, "a")
        ib, tb = layer("syncing", rtl, "b")
        icon, text = ia + ib, ta + tb
    else:
        icon, text = layer(base, rtl, "")
    bar = '<span class="bar" aria-hidden="true"><i></i></span>' if base == "indexing" else ""
    cls = classes("ss", f"p-{platform}", base == "syncing" and "go", state == "hover" and "hover",
                  state == "pressed" and "pressed", state == "focused" and "focused", state == "disabled" and "dis")
    dis = ' aria-disabled="true"' if state == "disabled" else ""
    toggle = ' data-toggle="go"' if two else ""
    return (f'<span class="{cls}" role="button" aria-label="{ar("Sync", rtl)}"{dis}{toggle} data-press>'
            f'<span class="ic">{icon}</span><span class="tx">{text}</span>{bar}</span>')
