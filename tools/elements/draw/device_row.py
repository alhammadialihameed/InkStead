# SPDX-License-Identifier: GPL-3.0-or-later
"""Device row: a device in Sync and devices, with its state as an icon and words; and the device details."""

from ._common import classes, esc

AR = {
    "Devices": "الأجهزة",
    "Sam's iPad": "آيباد سام",
    "This device": "هذا الجهاز",
    "iPhone": "آيفون",
    "Synced 2 min ago": "مُزامَن قبل دقيقتين",
    "Synced just now": "مُزامَن الآن",
    "Mac": "ماك",
    "Last seen 3 days ago": "آخر ظهور قبل 3 أيام",
    "Galaxy Tab": "Galaxy Tab",
    "Joined 5 Nov": "انضم في 5 نوفمبر",
    "Synced": "متزامن",
    "Syncing": "يزامن",
    "Offline": "غير متصل",
    "Revoking…": "جارٍ الإلغاء…",
    "Kind": "النوع",
    "iPhone 16": "iPhone 16",
    "Joined": "انضم",
    "2 November": "2 نوفمبر",
    "Syncs through": "يزامن عبر",
    "Your own server": "خادمك الخاص",
    "Waiting for it": "بانتظاره",
    "Nothing": "لا شيء",
    "Fingerprint": "البصمة",
    "Revoke iPhone…": "إلغاء الآيفون…",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.dr{width:100%;max-width:400px;min-width:0;display:grid;font-family:var(--ui)}
.dr svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.dr-h{padding:10px 12px 4px;font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-device-row-meta)}
.dr-r{position:relative;display:flex;flex-wrap:wrap;align-items:center;gap:10px;min-height:var(--rh);padding:6px 12px;border-radius:var(--r-row);
color:var(--e-device-row-name);cursor:pointer;transition:background .2s ease-out}
.dr-r .ic{width:calc(var(--fs,17px)*1.4);height:calc(var(--fs,17px)*1.4);color:var(--e-device-row-icon)}
.dr-r .tx{flex:1 1 4em;min-width:0}
.dr-r .ti{display:block;font-size:var(--fs,17px);line-height:1.3}
.dr-r .me{display:block;font-size:calc(var(--fs,17px)*.8);line-height:1.3;color:var(--e-device-row-meta)}
.dr-r .this{display:inline-flex;align-items:center;margin-inline-end:6px;padding:1px 7px;border-radius:999px;vertical-align:1px;
font:600 calc(var(--fs,17px)*.66)/1.2 var(--ui);background:var(--e-device-row-this-fill);color:var(--e-device-row-this-label)}
.dr-r .st{display:inline-grid;flex:none;font:500 calc(var(--fs,17px)*.8)/1.2 var(--ui);color:var(--e-device-row-state)}
.dr-r .st>span{grid-area:1/1;display:inline-flex;align-items:center;gap:5px;justify-self:end;transition:opacity .2s ease-out}
.dr-r .st svg{width:calc(var(--fs,17px)*1.1);height:calc(var(--fs,17px)*1.1)}
.dr-r .st .ok svg{color:var(--e-device-row-synced)}
.dr-r .st .run svg{color:var(--e-device-row-syncing)}
.dr-r .st .off svg{color:var(--e-device-row-offline)}
.dr-r .st .run{opacity:0}.dr-r .st.go .ok{opacity:0}.dr-r .st.go .run{opacity:1}
.stage:not(.m-reduced):not(.m-eink) .dr-r .st.go .run svg{animation:dr-turn 2.4s linear infinite}
@keyframes dr-turn{to{transform:rotate(360deg)}}
.dr-r .chev{width:16px;height:16px;color:var(--e-device-row-chevron)}
[dir=rtl] .dr-r .chev{transform:scaleX(-1)}
.dr-r + .dr-r::before{content:"";position:absolute;top:0;inset-inline:calc(24px + var(--fs,17px)*1.4) 0;height:1px;background:var(--e-device-row-divider)}
.dr-r.hover,.dr-r.pressed{background:var(--e-device-row-hover)}
.dr-r.hover::before,.dr-r.hover + .dr-r::before,.dr-r.pressed::before,.dr-r.pressed + .dr-r::before{display:none}
.dr-r.focused{outline:2px solid var(--e-device-row-focus);outline-offset:2px;z-index:1}
.dr-r.dis{cursor:default;color:var(--e-device-row-disabled)}
.dr-r.dis .ic,.dr-r.dis .me,.dr-r.dis .st,.dr-r.dis .st svg,.dr-r.dis .chev{color:var(--e-device-row-disabled)}
/* Device details: key and value rows, the fingerprint in groups, Revoke in danger. */
.dr-d{display:flex;gap:12px;justify-content:space-between;align-items:baseline;min-height:var(--rh);padding:10px 12px;position:relative;
font-size:calc(var(--fs,17px)*.88)}
.dr-d + .dr-d::before{content:"";position:absolute;top:0;inset-inline:12px 0;height:1px;background:var(--e-device-row-divider)}
.dr-d .k{color:var(--e-device-row-detail-key)}
.dr-d .v{color:var(--e-device-row-name);text-align:end}
.dr-d .fp{font:500 calc(var(--fs,17px)*.82)/1.4 var(--mono);direction:ltr;unicode-bidi:isolate}
.dr-d.dg{color:var(--e-device-row-danger);font-weight:600;justify-content:flex-start}
/* iPad and iPhone: an inset grouped list, 44 pt rows with 10 pt corners when highlighted. */
.dr.p-apple{--rh:44px;--r-row:10px}
/* Material 3: ListItem, 72 dp two-line rows with 16 dp padding and no dividers; trailing supporting text for the state. */
.dr.p-android{--rh:72px;--r-row:0px}
.dr.p-android .dr-r{padding:8px 16px;gap:16px}
.dr.p-android .dr-r + .dr-r::before{display:none}
/* HarmonyOS: 56 vp rows in a list card with 16 vp corners. */
.dr.p-harmony{--rh:56px;--r-row:12px}
"""

I = {
    # Drawn here (not in design/icons): tablet, phone, laptop, chevron.
    "tablet": '<path d="M5.5 3.5h13a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1h-13a1 1 0 0 1-1-1v-15a1 1 0 0 1 1-1z M11 18h2"/>',
    "phone": '<path d="M8 3.5h8a1 1 0 0 1 1 1v15a1 1 0 0 1-1 1H8a1 1 0 0 1-1-1v-15a1 1 0 0 1 1-1z M11 18h2"/>',
    "laptop": '<path d="M5 6.5h14v9H5z M3 18.5h18"/>',
    "chev": '<path d="M9.5 6l6 6-6 6"/>',
    "synced": '<path d="M7 18.5h10a4 4 0 0 0 .6-8 6 6 0 0 0-11.4 1.6A3.3 3.3 0 0 0 7 18.5z M9.5 14.2l2 2 3.5-3.5"/>',
    "syncing": '<path d="M19 12a7 7 0 0 1-12.2 4.7 M5 12a7 7 0 0 1 12.2-4.7 M17.5 3.5v4h-4 M6.5 20.5v-4h4"/>',
    "offline": '<path d="M7 18.5h10.5 M17.8 10.6A6 6 0 0 0 8.1 7.3 M6.2 12.1A3.3 3.3 0 0 0 7 18.5 M4 4l16 16"/>',
}


def ic(name: str, cls: str = "ic") -> str:
    return f'<svg class="{cls}" viewBox="0 0 24 24" aria-hidden="true">{I[name]}</svg>'


def state_cell(kind: str, rtl: bool, toggle: bool = False) -> str:
    ok = f'<span class="ok">{ic("synced", "")}{tr("Synced", rtl)}</span>'
    run = f'<span class="run">{ic("syncing", "")}{tr("Syncing", rtl)}</span>'
    if kind == "off":
        return f'<span class="st"><span class="off">{ic("offline", "")}{tr("Offline", rtl)}</span></span>'
    if kind == "revoking":
        return f'<span class="st"><span class="off">{tr("Revoking…", rtl)}</span></span>'
    tog = ' data-toggle="go"' if toggle else ""
    return f'<span class="{classes("st", kind == "run" and "go")}"{tog}>{ok}{run}</span>'


VARIANT_STATES = [("rest", "State as icon and words"), ("details", "Device details")]


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    root = classes("dr", f"p-{platform}")
    if state == "details":
        rows = [("Kind", "iPhone 16"), ("Joined", "2 November"), ("Syncs through", "Your own server"),
                ("Waiting for it", "Nothing")]
        body = "".join(f'<div class="dr-d"><span class="k">{tr(k, rtl)}</span><span class="v">{tr(v, rtl)}</span></div>'
                       for k, v in rows)
        body += (f'<div class="dr-d"><span class="k">{tr("Fingerprint", rtl)}</span>'
                 f'<span class="v fp">3F2A 9C10 77B4<br>E1D0 5A6C 0B93</span></div>'
                 f'<div class="dr-d dg" role="button">{tr("Revoke iPhone…", rtl)}</div>')
        return f'<div class="{root}"><div class="dr-h">{tr("iPhone", rtl)}</div>{body}</div>'
    rows = [
        ("tablet", "Sam's iPad", "Synced just now", "ok", True),
        ("phone", "iPhone", "Synced 2 min ago", "run" if state == "syncing" else "ok", False),
        ("laptop", "Mac", "Last seen 3 days ago", "revoking" if state == "disabled" else "off", False),
    ]
    out = []
    for i, (icon, name, meta, kind, this) in enumerate(rows):
        cls = classes("dr-r", state == "hover" and i == 1 and "hover", state == "pressed" and i == 1 and "pressed",
                      state == "focused" and i == 1 and "focused", state == "disabled" and i == 2 and "dis")
        badge = f'<span class="this">{tr("This device", rtl)}</span>' if this else ""
        dis = ' aria-disabled="true"' if "dis" in cls.split() else ""
        out.append(f'<div class="{cls}" role="button"{dis}{" data-press" if i == 1 else ""}>{ic(icon)}<span class="tx">'
                   f'<span class="ti">{tr(name, rtl)}</span><span class="me">{badge}{tr(meta, rtl)}</span></span>'
                   f'{state_cell(kind, rtl, toggle=i == 1)}{ic("chev", "chev")}</div>')
    return f'<div class="{root}"><div class="dr-h">{tr("Devices", rtl)}</div>{"".join(out)}</div>'
