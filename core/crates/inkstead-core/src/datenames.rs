// SPDX-License-Identifier: GPL-3.0-or-later

//! Month and weekday names in English, Dutch and Arabic: the one table that
//! planners (`planner::names`) and the date formats of templates
//! (`templates::format`) both read.
//!
//! Arabic uses the Iraqi and Levantine Gregorian month names (كانون الثاني,
//! شباط, ...), as Moment's `ar-iq` locale does; they are the names the app's
//! Arabic readers see in their own calendars.

/// The languages of the tables, in the order of their rows.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum NameLang {
    En = 0,
    Nl = 1,
    Ar = 2,
}

impl NameLang {
    /// `nl...` is Dutch, `ar...` Arabic, anything else English.
    pub fn of(tag: &str) -> NameLang {
        let t = tag.trim().to_ascii_lowercase();
        if t.starts_with("nl") {
            NameLang::Nl
        } else if t.starts_with("ar") {
            NameLang::Ar
        } else {
            NameLang::En
        }
    }
}

const MONTHS: [[&str; 12]; 3] = [
    [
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
    ],
    [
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
    ],
    [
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
    ],
];

/// Monday first.
const WEEKDAYS: [[&str; 7]; 3] = [
    [
        "Monday",
        "Tuesday",
        "Wednesday",
        "Thursday",
        "Friday",
        "Saturday",
        "Sunday",
    ],
    [
        "maandag",
        "dinsdag",
        "woensdag",
        "donderdag",
        "vrijdag",
        "zaterdag",
        "zondag",
    ],
    [
        "الاثنين",
        "الثلاثاء",
        "الأربعاء",
        "الخميس",
        "الجمعة",
        "السبت",
        "الأحد",
    ],
];

/// Two letters (Arabic: one), Monday first, for calendar grids.
const WEEKDAYS_MIN: [[&str; 7]; 3] = [
    ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"],
    ["ma", "di", "wo", "do", "vr", "za", "zo"],
    ["ن", "ث", "ر", "خ", "ج", "س", "ح"],
];

/// The twelve month names, January first.
pub fn months(lang: NameLang) -> [&'static str; 12] {
    MONTHS[lang as usize]
}

/// The seven weekday names, Monday first.
pub fn weekdays(lang: NameLang) -> [&'static str; 7] {
    WEEKDAYS[lang as usize]
}

/// The shortest weekday labels, Monday first.
pub fn weekdays_min(lang: NameLang) -> [&'static str; 7] {
    WEEKDAYS_MIN[lang as usize]
}

/// A Monday-first week turned to start on Sunday.
pub fn sunday_first(days: [&'static str; 7]) -> [&'static str; 7] {
    [
        days[6], days[0], days[1], days[2], days[3], days[4], days[5],
    ]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tags_pick_the_row() {
        assert_eq!(months(NameLang::of("nl-BE"))[2], "maart");
        assert_eq!(months(NameLang::of("ar-IQ"))[1], "شباط");
        assert_eq!(months(NameLang::of("de"))[0], "January");
        assert_eq!(sunday_first(weekdays(NameLang::En))[0], "Sunday");
        assert_eq!(sunday_first(weekdays_min(NameLang::Ar))[1], "ن");
    }
}
