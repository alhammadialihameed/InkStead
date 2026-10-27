// SPDX-License-Identifier: GPL-3.0-or-later

//! Names and words on planner pages in English, Dutch and Arabic. The
//! Gregorian month and weekday names come from the shared table in
//! `crate::datenames`.

use crate::datenames::{self, NameLang};

const HIJRI_EN: [&str; 12] = [
    "Muharram",
    "Safar",
    "Rabi al-Awwal",
    "Rabi al-Thani",
    "Jumada al-Ula",
    "Jumada al-Akhirah",
    "Rajab",
    "Shaban",
    "Ramadan",
    "Shawwal",
    "Dhu al-Qadah",
    "Dhu al-Hijjah",
];
const HIJRI_AR: [&str; 12] = [
    "محرم",
    "صفر",
    "ربيع الأول",
    "ربيع الآخر",
    "جمادى الأولى",
    "جمادى الآخرة",
    "رجب",
    "شعبان",
    "رمضان",
    "شوال",
    "ذو القعدة",
    "ذو الحجة",
];

/// The language of a locale tag: `en`, `nl` or `ar` (English otherwise).
pub fn lang(locale: &str) -> &'static str {
    let l = locale.to_ascii_lowercase();
    if l.starts_with("nl") {
        "nl"
    } else if l.starts_with("ar") {
        "ar"
    } else {
        "en"
    }
}

/// A month name, `month` from 1.
pub fn month(locale: &str, month: u32) -> &'static str {
    datenames::months(NameLang::of(lang(locale)))[(month.clamp(1, 12) - 1) as usize]
}

/// A short month label for edge tabs.
pub fn month_tab(locale: &str, m: u32) -> String {
    match lang(locale) {
        "ar" => m.to_string(),
        _ => month(locale, m).chars().take(3).collect(),
    }
}

/// A weekday name, `weekday` 0 for Monday to 6 for Sunday.
pub fn weekday(locale: &str, weekday: u32) -> &'static str {
    datenames::weekdays(NameLang::of(lang(locale)))[(weekday % 7) as usize]
}

/// A two-letter (Arabic: one-letter) weekday for grids.
pub fn weekday_short(locale: &str, weekday: u32) -> &'static str {
    datenames::weekdays_min(NameLang::of(lang(locale)))[(weekday % 7) as usize]
}

/// A Hijri month name, `month` from 1. Dutch uses the English spelling.
pub fn hijri_month(locale: &str, month: u32) -> &'static str {
    let i = (month.clamp(1, 12) - 1) as usize;
    match lang(locale) {
        "ar" => HIJRI_AR[i],
        _ => HIJRI_EN[i],
    }
}

/// The word "Week".
pub fn week(locale: &str) -> &'static str {
    match lang(locale) {
        "ar" => "الأسبوع",
        _ => "Week",
    }
}

/// Headings on day and week pages.
pub fn notes(locale: &str) -> &'static str {
    match lang(locale) {
        "nl" => "Notities",
        "ar" => "ملاحظات",
        _ => "Notes",
    }
}

pub fn tasks(locale: &str) -> &'static str {
    match lang(locale) {
        "nl" => "Taken",
        "ar" => "المهام",
        _ => "Tasks",
    }
}

/// The Hijri era suffix.
pub fn hijri_era(locale: &str) -> &'static str {
    match lang(locale) {
        "ar" => "هـ",
        _ => "AH",
    }
}
