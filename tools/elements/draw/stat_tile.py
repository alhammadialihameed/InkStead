# SPDX-License-Identifier: GPL-3.0-or-later
"""Stat tile: a number with its label, in Statistics, the import report and Free up space."""

from ._common import classes, esc

AR = {
    "12 days": "١٢ يومًا", "30 days": "٣٠ يومًا", "Streak": "سلسلة الأيام",
    "148": "١٤٨", "612": "٦١٢", "Reviews": "مراجعات",
    "91 %": "٪٩١", "89 %": "٪٨٩", "Retention": "الاحتفاظ", "Target 90 %": "الهدف ٪٩٠",
    "24 min": "٢٤ دقيقة", "21 min": "٢١ دقيقة", "A day": "في اليوم",
    "42": "٤٢", "Notebooks imported": "دفاتر مستوردة",
    "3": "٣", "Need a look": "تحتاج إلى نظرة",
    "1.2 GB": "١٫٢ غ.ب", "Cache": "ذاكرة مؤقتة", "Downloads again when needed": "يُنزَّل مجددًا عند الحاجة",
    "4.6 GB": "٤٫٦ غ.ب", "Free on this iPad": "متاح على هذا الجهاز",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


ALERT = '<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4l9 16H3z M12 10v4 M12 17h.01"/></svg>'

CSS = """
.stt-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:var(--g,10px);width:100%;max-width:400px}
.stt-sheet{width:100%;max-width:420px;padding:16px;border-radius:16px;background:var(--c-surface-raised);display:grid;gap:12px}
.stt-sheet .h{font:600 var(--fs,17px)/1.25 var(--ui);color:var(--c-on-surface)}
.stt{display:flex;flex-direction:var(--dir);gap:var(--tg);min-width:0;padding:var(--pad);border-radius:var(--r);
background:var(--e-stat-tile-fill);box-shadow:inset 0 0 0 1px var(--e-stat-tile-edge)}
.stt.in-sheet{background:var(--e-stat-tile-fill-in-sheet);box-shadow:none}
.stt .num{display:grid;font:var(--nw) var(--nfs)/1.1 var(--nfont);color:var(--e-stat-tile-number);font-variant-numeric:tabular-nums;
overflow:hidden}
.stt .num span{grid-area:1/1;transition:opacity .2s ease-out,transform .2s ease-out}
.stt .num .b{opacity:0;transform:translateY(40%)}
.stt-grid.alt .stt .num .a{opacity:0;transform:translateY(-40%)}
.stt-grid.alt .stt .num .b{opacity:1;transform:none}
.stt .lbl{font:500 var(--lfs)/1.3 var(--ui);color:var(--e-stat-tile-label)}
.stt .note{font-size:calc(var(--fs,17px)*.72);line-height:1.3;color:var(--e-stat-tile-label)}
.stt.warn .num,.stt.warn .lbl{color:var(--e-stat-tile-warning)}
.stt.warn .lbl{display:flex;align-items:center;gap:4px}
.stt .ic{width:1.1em;height:1.1em;flex:none;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
/* iPad and iPhone: label above the number, as in Health and Fitness; 16 pt corners, the number in SF Rounded bold. */
.stt.p-apple{--dir:column-reverse;--tg:2px;--pad:12px 14px;--r:16px;--nw:700;--nfs:calc(var(--fs,17px)*1.65);
--nfont:ui-rounded,"SF Pro Rounded",var(--ui);--lfs:calc(var(--fs,17px)*.76)}
.stt.p-apple .note{order:-1}
/* Material 3: a filled card with 12 dp corners, the number in headline medium (28 sp), the label in label large. */
.stt.p-android{--dir:column;--tg:4px;--pad:16px;--r:12px;--nw:400;--nfs:calc(var(--fs,17px)*1.65);--nfont:var(--ui);
--lfs:calc(var(--fs,17px)*.82)}
/* HarmonyOS: 16 vp corners, the number bold 28 fp over the label 14 fp. */
.stt.p-harmony{--dir:column;--tg:2px;--pad:12px 16px;--r:16px;--nw:700;--nfs:calc(var(--fs,17px)*1.65);--nfont:var(--ui);
--lfs:calc(var(--fs,17px)*.82)}
"""

STATS = [("12 days", "30 days", "Streak", None), ("148", "612", "Reviews", None),
         ("91 %", "89 %", "Retention", "Target 90 %"), ("24 min", "21 min", "A day", None)]

VARIANT_STATES = [
    ("rest", "Statistics, on the page"),
    ("in-sheet", "Import report, in a sheet"),
    ("v-space", "Free up space, in a sheet"),
]


def tile(num, alt, label, note, platform, rtl, extra=()):
    b = f'<span class="b" aria-hidden="true">{ar(alt, rtl)}</span>' if alt else ""
    note_html = f'<span class="note">{ar(note, rtl)}</span>' if note else ""
    warn = "warn" in extra
    lbl = (ALERT if warn else "") + ar(label, rtl)
    return (f'<div class="{classes("stt", f"p-{platform}", *extra)}" role="group" aria-label="{ar(label, rtl)}, {ar(num, rtl)}">'
            f'<span class="num"><span class="a">{ar(num, rtl)}</span>{b}</span><span class="lbl">{lbl}</span>{note_html}</div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    if state == "in-sheet":
        tiles = (tile("42", None, "Notebooks imported", None, platform, rtl, ("in-sheet",)) +
                 tile("3", None, "Need a look", None, platform, rtl, ("in-sheet", "warn")))
        head = "Imported from Goodnotes" if not rtl else "استيراد من Goodnotes"
        return f'<div class="stt-sheet"><span class="h">{esc(head)}</span><div class="stt-grid">{tiles}</div></div>'
    if state == "v-space":
        tiles = (tile("4.6 GB", None, "Free on this iPad", None, platform, rtl, ("in-sheet",)) +
                 tile("1.2 GB", None, "Cache", "Downloads again when needed", platform, rtl, ("in-sheet",)))
        head = "Free up space" if not rtl else "إخلاء مساحة"
        return f'<div class="stt-sheet"><span class="h">{esc(head)}</span><div class="stt-grid">{tiles}</div></div>'
    tiles = "".join(tile(n, a, l, note, platform, rtl) for n, a, l, note in STATS)
    return f'<div class="stt-grid" data-toggle="alt">{tiles}</div>'
