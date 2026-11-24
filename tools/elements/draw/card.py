# SPDX-License-Identifier: GPL-3.0-or-later
"""Card: status, library ready, today's study plan, info, quick action, the Inkstead Sync plan, the AI features card."""

from ._common import classes, esc

AR = {
    "Import PDF": "استيراد PDF",
    "From Files or another app": "من الملفات أو من تطبيق آخر",
    "New notebook": "دفتر جديد",
    "Write your first page": "اكتب صفحتك الأولى",
    "This library is read-only": "هذه المكتبة للقراءة فقط",
    "Synced": "تمت المزامنة",
    "4 devices · last change 2 minutes ago": "٤ أجهزة · آخر تغيير قبل دقيقتين",
    "Sync now": "زامن الآن",
    "Your library is ready": "مكتبتك جاهزة",
    "It lives in Files › On My iPad › Inkstead. Nothing leaves this iPad unless you turn on sync.":
        "توجد في الملفات › على الـiPad › Inkstead. لا يغادر شيء هذا الجهاز ما لم تشغّل المزامنة.",
    "Got it": "حسنًا",
    "Today's plan": "خطة اليوم",
    "34 cards are waiting, about 10 minutes.": "٣٤ بطاقة في الانتظار، نحو ١٠ دقائق.",
    "18 new": "١٨ جديدة", "6 learning": "٦ قيد التعلّم", "10 due": "١٠ مستحقة",
    "Start studying": "ابدأ الدراسة",
    "Notebook info": "معلومات الدفتر",
    "Pages": "الصفحات", "48": "٤٨", "Size": "الحجم", "12 MB": "١٢ م.ب",
    "Created": "أُنشئ", "2 September": "٢ سبتمبر", "Edited": "عُدّل", "Today, 09:41": "اليوم، ٠٩:٤١",
    "Inkstead Sync": "مزامنة Inkstead",
    "Notebooks, notes, tasks and settings": "الدفاتر والملاحظات والمهام والإعدادات",
    "PDFs, ePubs and recordings": "ملفات PDF وePub والتسجيلات",
    "All your devices, end-to-end encrypted": "كل أجهزتك، بتشفير تام بين الطرفين",
    "Syncing through your own cloud, server or Wi-Fi stays free.": "المزامنة عبر سحابتك أو خادمك أو شبكة Wi-Fi تبقى مجانية.",
    "Price from the App Store": "السعر من App Store",
    "Start 14 days free": "ابدأ ١٤ يومًا مجانًا",
    "Turn on AI features?": "تشغيل ميزات الذكاء الاصطناعي؟",
    "Ask about your notes, note views and cards from handwriting. You choose where it runs.":
        "اسأل عن ملاحظاتك، واعرضها بطرق أخرى، واصنع بطاقات من خط يدك. أنت تختار أين تعمل.",
    "Turn on": "تشغيل",
    "Not now": "ليس الآن",
}


def ar(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


PATHS = {
    "synced": "M7 18.5h10a4 4 0 0 0 .6-8 6 6 0 0 0-11.4 1.6A3.3 3.3 0 0 0 7 18.5z M9.5 14.2l2 2 3.5-3.5",
    "pdf": "M6.5 3.5h7l4 4v13h-11z M13.5 3.5v4h4 M9 13h1.5a1.25 1.25 0 0 1 0 2.5H9V13v5",
    "notebook": "M6 3.5h11.5a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H6z M9 3.5v17 M12 8h3.5",
    "check": "M5 12.5l4.5 4.5L19 7.5",
    "folder": "M3.5 6.5a1 1 0 0 1 1-1H9l2 2h8.5a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1z",
    # Not in design/icons: the AI features mark, drawn here as a 24 by 24 line icon.
    "spark": "M12 3.5l1.9 5.1 5.1 1.9-5.1 1.9L12 17.5l-1.9-5.1L5 10.5l5.1-1.9z M18.5 15.5v4 M16.5 17.5h4",
}


def ic(name: str, cls: str = "ic") -> str:
    return f'<svg class="{cls}" viewBox="0 0 24 24" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'


CSS = """
.cdw{display:grid;gap:12px;width:100%;max-width:440px;font-size:var(--fs,15px)}
.cdw.two{grid-template-columns:repeat(auto-fit,minmax(min(100%,140px),1fr))}
.cd{position:relative;display:grid;gap:8px;align-content:start;padding:var(--pad);border-radius:var(--r);background:var(--e-card-fill);
box-shadow:inset 0 0 0 1px var(--e-card-edge);color:var(--e-card-title);transition:transform .2s var(--spring),opacity .2s ease-out}
.cd.out{transform:translateY(-16px);opacity:0}
.cd svg.ic{flex:none;width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
.cd .hd{display:flex;align-items:center;gap:10px;min-width:0}
.cd .tt{font-weight:600;line-height:1.3;color:var(--e-card-title)}
.cd .ln{font-size:.88em;line-height:1.4;color:var(--e-card-text)}
.cd .st{color:var(--e-card-status)}
.cd .acts{display:flex;flex-wrap:wrap;align-items:center;gap:8px;margin-top:2px}
.cd .qa{display:inline-flex;align-items:center;min-height:36px;padding:0 4px;font-weight:600;color:var(--e-card-action)}
.cd .bt{display:inline-flex;align-items:center;justify-content:center;min-height:var(--bh);padding:0 18px;border-radius:999px;font-weight:600;
background:var(--e-card-button);color:var(--e-card-button-label)}
.cd.quick{cursor:pointer;box-shadow:inset 0 0 0 1px var(--e-card-action-edge)}
.cd.quick .hd{color:var(--e-card-icon)}
.cd.quick.hover::after,.cd.quick.pressed::after{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--e-card-title);opacity:.05}
.cd.quick.pressed{transform:scale(.97)}.cd.quick.pressed::after{opacity:.1}
.cd.focused{outline:2px solid var(--e-card-focus);outline-offset:2px}
.cd.quick.dis{cursor:default;box-shadow:inset 0 0 0 1px var(--e-card-disabled)}
.cd.quick.dis .hd,.cd.quick.dis .tt{color:var(--e-card-disabled)}
.cd .eb{font-size:.78em;font-weight:600;color:var(--e-card-text)}
.cd .big{font-size:1.15em;font-weight:600;line-height:1.3}
.cd .bar{display:flex;gap:3px;height:8px}
.cd .bar i{border-radius:4px}
.cd .mix{display:flex;flex-wrap:wrap;gap:4px 14px;font-size:.84em;color:var(--e-card-text)}
.cd .mix span{display:inline-flex;align-items:center;gap:6px}
.cd .mix i{width:9px;height:9px;border-radius:50%}
.cd .ir{display:flex;justify-content:space-between;gap:12px;flex-wrap:wrap;padding:8px 0;font-size:.92em;border-top:1px solid var(--e-card-divider)}
.cd .ir:first-of-type{border-top:0}
.cd .ir span{color:var(--e-card-text)}.cd .ir b{font-weight:500;color:var(--e-card-title)}
.cd .fl{display:flex;gap:8px;font-size:.92em;line-height:1.35}
.cd .fl svg.ic{width:18px;height:18px;color:var(--e-card-check)}
.cd .ai{color:var(--e-card-icon)}
/* iPad and iPhone: 16 pt corners (inset grouped), 44 pt buttons. */
.cdw.p-apple .cd{--r:16px;--pad:16px;--bh:44px}
/* Android: Material 3 outlined card, 12 dp corners, 40 dp buttons. */
.cdw.p-android .cd{--r:12px;--pad:16px;--bh:40px}
.cdw.p-android .cd .tt{font-weight:500}
/* HarmonyOS: HDS card, 16 vp corners, 12 vp padding, 40 vp capsule buttons. */
.cdw.p-harmony .cd{--r:16px;--pad:14px 12px;--bh:40px}
"""


def quick(icon, title, line, rtl, cls="", toggle=False):
    dis = "dis" in cls.split()
    d = ' aria-disabled="true"' if dis else ""
    return (f'<div class="{classes("cd quick", cls)}" role="button"{d}{" data-press" if toggle else ""}>'
            f'<span class="hd">{ic(icon)}</span><span class="tt">{ar(title, rtl)}</span><span class="ln">{ar(line, rtl)}</span></div>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    wrap = classes("cdw", f"p-{platform}")
    if state in ("rest", "hover", "pressed", "focused", "disabled"):
        mod = classes(state == "hover" and "hover", state == "pressed" and "pressed", state == "focused" and "focused",
                      state == "disabled" and "dis")
        first = quick("pdf", "Import PDF", "This library is read-only" if state == "disabled" else "From Files or another app",
                      rtl, mod, toggle=True)
        return f'<div class="{wrap} two">{first}{quick("notebook", "New notebook", "Write your first page", rtl)}</div>'
    if state == "status":
        body = (f'<span class="hd st">{ic("synced")}<span class="tt">{ar("Synced", rtl)}</span></span>'
                f'<span class="ln">{ar("4 devices · last change 2 minutes ago", rtl)}</span>'
                f'<span class="acts"><span class="qa" role="button">{ar("Sync now", rtl)}</span></span>')
    elif state == "ready":
        body = (f'<span class="hd">{ic("folder")}<span class="tt">{ar("Your library is ready", rtl)}</span></span>'
                f'<span class="ln">{ar("It lives in Files › On My iPad › Inkstead. Nothing leaves this iPad unless you turn on sync.", rtl)}</span>'
                f'<span class="acts"><span class="qa" role="button">{ar("Got it", rtl)}</span></span>')
    elif state == "plan":
        mix = [("18 new", "new", 18), ("6 learning", "learning", 6), ("10 due", "due", 10)]
        bar = "".join(f'<i style="flex:{n};background:var(--e-card-{k})"></i>' for _, k, n in mix)
        dots = "".join(f'<span><i style="background:var(--e-card-{k})"></i>{ar(t, rtl)}</span>' for t, k, _ in mix)
        plan = ar("Today's plan", rtl)
        body = (f'<span class="eb">{plan}</span>'
                f'<span class="big">{ar("34 cards are waiting, about 10 minutes.", rtl)}</span>'
                f'<span class="bar" aria-hidden="true">{bar}</span><span class="mix">{dots}</span>'
                f'<span class="acts"><span class="bt" role="button">{ar("Start studying", rtl)}</span></span>')
    elif state == "info":
        rows = [("Pages", "48"), ("Size", "12 MB"), ("Created", "2 September"), ("Edited", "Today, 09:41")]
        body = (f'<span class="tt">{ar("Notebook info", rtl)}</span><div>'
                + "".join(f'<div class="ir"><span>{ar(k, rtl)}</span><b>{ar(v, rtl)}</b></div>' for k, v in rows) + "</div>")
    elif state == "sync":
        items = ["Notebooks, notes, tasks and settings", "PDFs, ePubs and recordings", "All your devices, end-to-end encrypted"]
        body = (f'<span class="tt big">{ar("Inkstead Sync", rtl)}</span>'
                + "".join(f'<span class="fl">{ic("check")}{ar(i, rtl)}</span>' for i in items)
                + f'<span class="ln">{ar("Syncing through your own cloud, server or Wi-Fi stays free.", rtl)}</span>'
                f'<span class="eb">{ar("Price from the App Store", rtl)}</span>'
                f'<span class="acts"><span class="bt" role="button">{ar("Start 14 days free", rtl)}</span></span>')
    else:  # ai
        body = (f'<span class="hd ai">{ic("spark")}<span class="tt">{ar("Turn on AI features?", rtl)}</span></span>'
                f'<span class="ln">{ar("Ask about your notes, note views and cards from handwriting. You choose where it runs.", rtl)}</span>'
                f'<span class="acts"><span class="bt" role="button">{ar("Turn on", rtl)}</span>'
                f'<span class="qa" role="button">{ar("Not now", rtl)}</span></span>')
    return f'<div class="{wrap}"><div class="cd" role="group" data-toggle="out">{body}</div></div>'


VARIANT_STATES = [
    ("status", "Status card"),
    ("ready", "Library ready card"),
    ("plan", "Today's study plan"),
    ("info", "Info card"),
    ("rest", "Quick action cards"),
    ("sync", "Inkstead Sync plan (one plan)"),
    ("ai", "AI features card (M12)"),
]
