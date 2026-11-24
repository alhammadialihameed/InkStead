# SPDX-License-Identifier: GPL-3.0-or-later
"""Onboarding step: the welcome, and a step with its count, title, line, step dots and Continue."""

from ._common import classes, esc

AR = {
    "English": "العربية",
    "Language: English": "اللغة: العربية",
    "Your notes, by pen, in plain files.": "ملاحظاتك، بالقلم، في ملفات عادية.",
    "Every notebook is a file you can open without us": "كل دفتر ملف يمكنك فتحه من دوننا",
    "Works offline, syncs when you want it to": "يعمل دون اتصال، ويزامن متى أردت",
    "Bring your notes from the app you use now": "انقل ملاحظاتك من التطبيق الذي تستخدمه الآن",
    "Get started": "ابدأ",
    "Back": "رجوع",
    "Step 2 of 3": "الخطوة 2 من 3",
    "Which hand do you write with?": "بأي يد تكتب؟",
    "Inkstead keeps your palm off the page on that side.": "يُبعد Inkstead راحة يدك عن الصفحة في ذلك الجانب.",
    "Skip": "تخطٍّ",
    "Continue": "متابعة",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.ob{width:100%;max-width:360px;min-width:0;display:grid;gap:14px;font-family:var(--ui);color:var(--e-onboarding-step-title)}
.ob svg.i{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.ob-top{display:grid;grid-template-columns:1fr auto 1fr;align-items:center;min-height:44px}
.ob-top .l{justify-self:start}.ob-top .r{justify-self:end}
.ob-ib{width:44px;height:44px;display:inline-grid;place-items:center;border-radius:50%;color:var(--e-onboarding-step-icon)}
[dir=rtl] .ob-ib svg{transform:scaleX(-1)}
.ob-count{font:500 calc(var(--fs,17px)*.8)/1.2 var(--ui);color:var(--e-onboarding-step-count);font-variant-numeric:tabular-nums}
.ob-q{display:inline-flex;align-items:center;gap:6px;min-height:40px;padding:0 12px;border-radius:999px;
font:600 calc(var(--fs,17px)*.82)/1.2 var(--ui);color:var(--e-onboarding-step-quiet)}
.ob-q.focused{outline:2px solid var(--e-onboarding-step-focus);outline-offset:2px}
.ob-mid{display:grid;gap:10px;justify-items:start;transition:transform .3s var(--spring),opacity .3s}
.ob h4{margin:0;font:600 calc(var(--fs,17px)*1.4)/1.2 var(--word);text-wrap:balance}
.ob p{margin:0;font-size:calc(var(--fs,17px)*.88);line-height:1.4;color:var(--e-onboarding-step-text)}
.ob-hero{width:100%;height:110px;border-radius:12px;background:var(--e-onboarding-step-page)}
.ob-hero svg{width:100%;height:100%;display:block}
.ob-hero .dt{fill:var(--e-onboarding-step-dots)}
.ob-hero .st{fill:none;stroke:var(--e-onboarding-step-stroke);stroke-width:3;stroke-linecap:round;stroke-linejoin:round;
stroke-dasharray:420;stroke-dashoffset:0;transition:stroke-dashoffset 1.2s ease-out}
.ob.draw .ob-hero .st{stroke-dashoffset:420}
.t-eink .ob-hero{display:none}
.ob-chk{display:grid;gap:8px}
.ob-chk div{display:flex;gap:10px;align-items:flex-start;font-size:calc(var(--fs,17px)*.88);line-height:1.35}
.ob-chk svg.i{color:var(--e-onboarding-step-check)}
.ob-foot{display:flex;align-items:center;justify-content:space-between;gap:12px;min-height:50px}
.ob-dots{display:inline-flex;gap:6px;align-items:center}
.ob-dots i{width:8px;height:8px;border-radius:4px;box-shadow:inset 0 0 0 1.5px var(--e-onboarding-step-dot);transition:width .3s var(--spring)}
.ob-dots i.on,.ob-dots.next i:nth-child(3){width:24px;background:var(--e-onboarding-step-dot-now);box-shadow:none}
.ob-dots.next i.on{width:8px;background:none;box-shadow:inset 0 0 0 1.5px var(--e-onboarding-step-dot)}
.ob-b{display:inline-flex;align-items:center;justify-content:center;min-height:var(--bh);padding:0 22px;border-radius:999px;
font:600 calc(var(--fs,17px)*.88)/1.2 var(--ui);background:var(--e-onboarding-step-primary-fill);color:var(--e-onboarding-step-primary-label);
transition:transform .12s ease-out}
.ob-b.pressed{transform:scale(.97)}
.ob-b.focused{outline:2px solid var(--e-onboarding-step-focus);outline-offset:2px}
.ob-b.dis{background:var(--e-onboarding-step-disabled-fill);color:var(--e-onboarding-step-disabled-label)}
/* iPad and iPhone: Literata titles, a 50 pt capsule; below 640 pt the button is full width. */
.ob.p-apple{--bh:50px}
/* Material 3: a 40 dp filled button, Back as a 48 dp icon button. */
.ob.p-android{--bh:40px}
.ob.p-android .ob-ib{width:48px;height:48px}
/* HarmonyOS: a 40 vp capsule. */
.ob.p-harmony{--bh:40px}
"""

I = {
    "check": '<path d="M5 12.5l4.5 4.5L19 7.5" stroke-width="2.2"/>',
    # Drawn here (not in design/icons): back, globe.
    "back": '<path d="M15 5l-7 7 7 7"/>',
    "globe": '<path d="M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18z M3 12h18 M12 3c3 3.5 3 14.5 0 18 M12 3c-3 3.5-3 14.5 0 18"/>',
}


def ic(name: str) -> str:
    return f'<svg class="i" viewBox="0 0 24 24" aria-hidden="true">{I[name]}</svg>'


DOTS = "".join(f'<circle class="dt" cx="{8 + x * 16}" cy="{8 + y * 16}" r="1.4"/>' for y in range(7) for x in range(21))

VARIANT_STATES = [("welcome", "Welcome"), ("step", "Step count")]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    root = classes("ob", f"p-{platform}")
    bcls = classes("ob-b", state == "pressed" and "pressed", state == "focused" and "focused", state == "disabled" and "dis")
    dis = ' aria-disabled="true"' if state == "disabled" else ""
    if state == "welcome":
        lang = f'<span class="ob-q" role="button" aria-label="{tr("Language: English", rtl)}">{ic("globe")}{tr("English", rtl)}</span>'
        hero = ('<div class="ob-hero" aria-hidden="true"><svg viewBox="0 0 340 110" preserveAspectRatio="xMidYMid slice">'
                f'{DOTS}<path class="st" d="M30 74c18-40 42-42 48-14s26 24 46-8 34-26 40 4 26 18 44-12 30-12 40 10"/></svg></div>')
        promises = "".join(f'<div>{ic("check")}<span>{tr(s, rtl)}</span></div>' for s in (
            "Every notebook is a file you can open without us", "Works offline, syncs when you want it to",
            "Bring your notes from the app you use now"))
        return (f'<div class="{root}" data-toggle="draw"><div class="ob-top"><span class="l"></span><span></span>'
                f'<span class="r">{lang}</span></div>{hero}<div class="ob-mid"><h4>{tr("Your notes, by pen, in plain files.", rtl)}'
                f'</h4><div class="ob-chk">{promises}</div></div><div class="ob-foot"><span></span>'
                f'<span class="ob-b" role="button">{tr("Get started", rtl)}</span></div></div>')
    top = (f'<div class="ob-top"><span class="l"><span class="ob-ib" role="button" aria-label="{tr("Back", rtl)}">{ic("back")}'
           f'</span></span><span class="ob-count">{tr("Step 2 of 3", rtl)}</span><span class="r">'
           f'<span class="ob-q" role="button">{tr("Skip", rtl)}</span></span></div>')
    mid = (f'<div class="ob-mid"><h4>{tr("Which hand do you write with?", rtl)}</h4>'
           f'<p>{tr("Inkstead keeps your palm off the page on that side.", rtl)}</p></div>')
    dots = (f'<span class="ob-dots" data-toggle="next" role="img" aria-label="{tr("Step 2 of 3", rtl)}"><i></i><i class="on"></i><i></i></span>')
    foot = f'<div class="ob-foot">{dots}<span class="{bcls}" role="button"{dis} data-press>{tr("Continue", rtl)}</span></div>'
    return f'<div class="{root}">{top}{mid}{foot}</div>'
