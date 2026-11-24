# SPDX-License-Identifier: GPL-3.0-or-later
"""Small helpers shared by the drawings."""

import html

esc = html.escape

ARABIC = {
    "Show streak": "إظهار سلسلة الأيام",
    "On the Study screen": "على شاشة الدراسة",
    "Import PDF": "استيراد PDF",
    "Choose folder": "اختيار مجلد",
    "Delete": "حذف",
    "Cancel": "إلغاء",
    "More": "المزيد",
}


def t(text: str, rtl: bool) -> str:
    """The Arabic string when the stage is right-to-left, else the English one."""
    return esc(ARABIC.get(text, text) if rtl else text)


def classes(*names) -> str:
    return " ".join(n for n in names if n)
