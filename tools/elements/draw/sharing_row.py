# SPDX-License-Identifier: GPL-3.0-or-later
"""Sharing row: a person a library is shared with and their role; and someone asking to join."""

from ._common import classes, esc

AR = {
    "People": "الأشخاص",
    "Sam de Vries": "سام دي فريس",
    "Noor Ali": "نور علي",
    "Jonas Bakker": "يوناس باكر",
    "Mira Kaya": "ميرا كايا",
    "Joined 2 Nov": "انضمت في 2 نوفمبر",
    "Joined 5 Nov": "انضم في 5 نوفمبر",
    "Owner": "المالك",
    "Can edit": "يمكنه التعديل",
    "Can view": "يمكنه العرض",
    "Asking to join": "يطلب الانضمام",
    "Let them in only when their screen shows the same code.": "اسمح بالدخول فقط عندما تُظهر شاشتهم الرمز نفسه.",
    "Let in": "السماح",
    "Decline": "رفض",
    "Role": "الدور",
    "SV": "س", "NA": "ن", "JB": "ي", "MK": "م",
}


def tr(text: str, rtl: bool) -> str:
    return esc(AR.get(text, text) if rtl else text)


CSS = """
.sr{width:100%;max-width:400px;min-width:0;display:grid;gap:4px;font-family:var(--ui)}
.sr svg{fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
.sr-h{padding:10px 12px 4px;font:600 calc(var(--fs,17px)*.76)/1.3 var(--ui);color:var(--e-sharing-row-meta)}
.sr-r{position:relative;display:flex;flex-wrap:wrap;align-items:center;gap:12px;min-height:var(--rh);padding:6px 12px;color:var(--e-sharing-row-name)}
.sr-r + .sr-r::before{content:"";position:absolute;top:0;inset-inline:calc(24px + var(--av)) 0;height:1px;background:var(--e-sharing-row-divider)}
.sr-av{width:var(--av);height:var(--av);border-radius:50%;flex:none;display:grid;place-items:center;
font:700 calc(var(--fs,17px)*.72)/1 var(--ui);background:var(--e-sharing-row-avatar-fill);color:var(--e-sharing-row-avatar-label)}
.sr-r .tx{flex:1 1 4em;min-width:0}
.sr-r .ti{display:block;font-size:var(--fs,17px);line-height:1.3}
.sr-r .me{display:block;font-size:calc(var(--fs,17px)*.8);line-height:1.3;color:var(--e-sharing-row-meta);direction:ltr;text-align:start;unicode-bidi:plaintext}
.sr-own{font:600 calc(var(--fs,17px)*.8)/1 var(--ui);color:var(--e-sharing-row-owner)}
.sr-role{position:relative;display:inline-flex;align-items:center;gap:4px;min-height:var(--ch);padding:0 8px 0 12px;border-radius:var(--r-chip);
font:600 calc(var(--fs,17px)*.8)/1 var(--ui);color:var(--e-sharing-row-role-label);box-shadow:inset 0 0 0 1px var(--e-sharing-row-role-edge);
cursor:pointer;transition:background .15s}
.sr-role svg{width:14px;height:14px}
.sr-role.hover,.sr-role.pressed{background:var(--e-sharing-row-role-hover)}
.sr-role.focused{outline:2px solid var(--e-sharing-row-focus);outline-offset:2px}
.sr-role.dis{color:var(--e-sharing-row-disabled);box-shadow:inset 0 0 0 1px var(--e-sharing-row-disabled);cursor:default}
/* Someone asking to join: a card in the accent container with an accent edge, the code to compare, Let in and Decline. */
.sr-ask{display:grid;gap:8px;padding:12px 14px;border-radius:var(--r-card);background:var(--e-sharing-row-ask-fill);
box-shadow:inset 0 0 0 1.5px var(--e-sharing-row-ask-edge);color:var(--e-sharing-row-ask-text);transition:opacity .3s,transform .3s var(--spring)}
.sr-ask .top{display:flex;align-items:center;gap:10px}
.sr-ask .top b{flex:1;min-width:0;font-size:var(--fs,17px)}
.sr-ask .code{font:600 calc(var(--fs,17px)*1.06)/1 var(--mono);letter-spacing:.06em;direction:ltr;unicode-bidi:isolate}
.sr-ask small{font-size:calc(var(--fs,17px)*.78);line-height:1.35}
.sr-ask .row{display:flex;gap:8px;flex-wrap:wrap}
.sr-b{display:inline-flex;align-items:center;min-height:var(--bh);padding:0 16px;border-radius:999px;font:600 calc(var(--fs,17px)*.8)/1 var(--ui)}
.sr-b.in{background:var(--e-sharing-row-let-in-fill);color:var(--e-sharing-row-let-in-label)}
.sr-b.no{background:var(--e-sharing-row-decline-fill);color:var(--e-sharing-row-decline-label);box-shadow:inset 0 0 0 1px var(--e-sharing-row-decline-edge)}
.sr-ask .sr-av{box-shadow:0 0 0 2px var(--e-sharing-row-ask-fill)}
.sr-ask.gone{opacity:0;transform:scale(.96)}
/* iPad and iPhone: rows in an inset grouped list; the role is a Menu shown as a bordered capsule. */
.sr.p-apple{--rh:52px;--av:32px;--ch:32px;--r-chip:999px;--r-card:14px;--bh:36px}
/* Material 3: 72 dp ListItem rows, 40 dp avatars; the role is an exposed dropdown shown as an assist chip with 8 dp corners. */
.sr.p-android{--rh:72px;--av:40px;--ch:32px;--r-chip:8px;--r-card:16px;--bh:40px}
.sr.p-android .sr-r{padding:8px 16px;gap:16px}
.sr.p-android .sr-r + .sr-r::before{display:none}
/* HarmonyOS: 56 vp rows, 36 vp avatars; the role opens a Menu from a capsule. */
.sr.p-harmony{--rh:56px;--av:36px;--ch:32px;--r-chip:999px;--r-card:16px;--bh:36px}
"""

CHEV = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 9.5l6 6 6-6"/></svg>'

VARIANT_STATES = [("rest", "Person with role chip"), ("request", "Join request")]


def person(ini: str, name: str, meta: str, end: str, rtl: bool) -> str:
    return (f'<div class="sr-r"><span class="sr-av" aria-hidden="true">{tr(ini, rtl)}</span><span class="tx">'
            f'<span class="ti">{tr(name, rtl)}</span><span class="me">{tr(meta, rtl)}</span></span>{end}</div>')


def role(label: str, state: str, rtl: bool, mine: bool) -> str:
    cls = classes("sr-role", mine and state == "hover" and "hover", mine and state == "pressed" and "pressed",
                  mine and state == "focused" and "focused", state == "disabled" and "dis")
    dis = ' aria-disabled="true"' if state == "disabled" else ""
    return (f'<span class="{cls}" role="button" aria-haspopup="menu" aria-label="{tr("Role", rtl)}, {tr(label, rtl)}"{dis}'
            f'{" data-press" if mine else ""}>{tr(label, rtl)}{CHEV}</span>')


def draw(state: str, platform: str = "apple", rtl: bool = False) -> str:
    root = classes("sr", f"p-{platform}")
    ask = ""
    if state == "request":
        ask = (f'<div class="sr-h">{tr("Asking to join", rtl)}</div><div class="sr-ask" data-toggle="gone">'
               f'<div class="top"><span class="sr-av" aria-hidden="true">{tr("MK", rtl)}</span><b>{tr("Mira Kaya", rtl)}</b>'
               f'<span class="code">482 913</span></div>'
               f'<small>{tr("Let them in only when their screen shows the same code.", rtl)}</small>'
               f'<div class="row"><span class="sr-b in" role="button">{tr("Let in", rtl)}</span>'
               f'<span class="sr-b no" role="button">{tr("Decline", rtl)}</span></div></div>')
    rows = (person("SV", "Sam de Vries", "sam@example.com", f'<span class="sr-own">{tr("Owner", rtl)}</span>', rtl)
            + person("NA", "Noor Ali", "Joined 2 Nov", role("Can edit", state, rtl, True), rtl)
            + person("JB", "Jonas Bakker", "Joined 5 Nov", role("Can view", state, rtl, False), rtl))
    return f'<div class="{root}">{ask}<div class="sr-h">{tr("People", rtl)}</div>{rows}</div>'
