// SPDX-License-Identifier: GPL-3.0-or-later

//! Month and day names for planners in English, Dutch and Arabic. Arabic
//! uses the Levantine and Iraqi Gregorian month names (كانون الثاني, شباط,
//! ...), the names the planner's first users read every day.

const MONTHS_EN: [&str; 12] = [
    "January",
    "February",
    "March",
    "April",
    "May",
    "June",
    "July",
    "August",
    "September",
    "October",
    "November",
    "December",
];
const MONTHS_NL: [&str; 12] = [
    "januari",
    "februari",
    "maart",
    "april",
    "mei",
    "juni",
    "juli",
    "augustus",
    "september",
    "oktober",
    "november",
    "december",
];
const MONTHS_AR: [&str; 12] = [
    "كانون الثاني",
    "شباط",
    "آذار",
    "نيسان",
    "أيار",
    "حزيران",
    "تموز",
    "آب",
    "أيلول",
    "تشرين الأول",
    "تشرين الثاني",
    "كانون الأول",
];

/// Monday first.
const DAYS_EN: [&str; 7] = [
    "Monday",
    "Tuesday",
    "Wednesday",
    "Thursday",
    "Friday",
    "Saturday",
    "Sunday",
];
const DAYS_NL: [&str; 7] = [
    "maandag",
    "dinsdag",
    "woensdag",
    "donderdag",
    "vrijdag",
    "zaterdag",
    "zondag",
];
const DAYS_AR: [&str; 7] = [
    "الاثنين",
    "الثلاثاء",
    "الأربعاء",
    "الخميس",
    "الجمعة",
    "السبت",
    "الأحد",
];
const SHORT_EN: [&str; 7] = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"];
const SHORT_NL: [&str; 7] = ["ma", "di", "wo", "do", "vr", "za", "zo"];
const SHORT_AR: [&str; 7] = ["ن", "ث", "ر", "خ", "ج", "س", "ح"];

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
    let i = (month.clamp(1, 12) - 1) as usize;
    match lang(locale) {
        "nl" => MONTHS_NL[i],
        "ar" => MONTHS_AR[i],
        _ => MONTHS_EN[i],
    }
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
    let i = (weekday % 7) as usize;
    match lang(locale) {
        "nl" => DAYS_NL[i],
        "ar" => DAYS_AR[i],
        _ => DAYS_EN[i],
    }
}

/// A two-letter (Arabic: one-letter) weekday for grids.
pub fn weekday_short(locale: &str, weekday: u32) -> &'static str {
    let i = (weekday % 7) as usize;
    match lang(locale) {
        "nl" => SHORT_NL[i],
        "ar" => SHORT_AR[i],
        _ => SHORT_EN[i],
    }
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
