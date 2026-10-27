// SPDX-License-Identifier: GPL-3.0-or-later

//! Moment.js date formats (MD-11 step 5), our own implementation on
//! chrono, with English, Dutch and Arabic names as Moment's `en`, `nl` and
//! `ar` locales give them. Arabic uses Western digits unless the language
//! is `ar-arab` (or carries `-u-nu-arab`), which gives Eastern Arabic ones.
//!
//! Tokens: `YYYY YY Y M MM MMM MMMM Mo D DD Do DDD DDDD DDDo d do dd ddd dddd
//! e E H HH h hh k kk m mm s ss S SS SSS A a W WW Wo w ww wo gg gggg GG GGGG
//! Q Qo X x Z ZZ`, text in `[ ]` and `\` before one character as literals.

use chrono::{DateTime, Datelike, FixedOffset, NaiveDate, Timelike};

/// The three app languages.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Lang {
    En,
    Nl,
    Ar,
}

/// A language and whether digits are Eastern Arabic.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Locale {
    pub lang: Lang,
    pub arabic_digits: bool,
}

impl Locale {
    /// `en`, `nl`, `ar` and regional forms (`nl-BE`, `ar-IQ`); `ar-arab`
    /// or `-u-nu-arab` for Eastern Arabic digits. Anything else is English.
    pub fn parse(tag: &str) -> Locale {
        let t = tag.trim().to_ascii_lowercase().replace('_', "-");
        let lang = if t.starts_with("nl") {
            Lang::Nl
        } else if t.starts_with("ar") {
            Lang::Ar
        } else {
            Lang::En
        };
        Locale {
            lang,
            arabic_digits: lang == Lang::Ar && (t.contains("-arab") || t.contains("nu-arab")),
        }
    }

    pub fn months(&self) -> [&'static str; 12] {
        match self.lang {
            Lang::En => [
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
            Lang::Nl => [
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
            Lang::Ar => [
                "يناير",
                "فبراير",
                "مارس",
                "أبريل",
                "مايو",
                "يونيو",
                "يوليو",
                "أغسطس",
                "سبتمبر",
                "أكتوبر",
                "نوفمبر",
                "ديسمبر",
            ],
        }
    }

    pub fn months_short(&self) -> [&'static str; 12] {
        match self.lang {
            Lang::En => [
                "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
            ],
            Lang::Nl => [
                "jan.", "feb.", "mrt.", "apr.", "mei", "jun.", "jul.", "aug.", "sep.", "okt.",
                "nov.", "dec.",
            ],
            Lang::Ar => self.months(),
        }
    }

    /// Sunday first.
    pub fn weekdays(&self) -> [&'static str; 7] {
        match self.lang {
            Lang::En => [
                "Sunday",
                "Monday",
                "Tuesday",
                "Wednesday",
                "Thursday",
                "Friday",
                "Saturday",
            ],
            Lang::Nl => [
                "zondag",
                "maandag",
                "dinsdag",
                "woensdag",
                "donderdag",
                "vrijdag",
                "zaterdag",
            ],
            Lang::Ar => [
                "الأحد",
                "الإثنين",
                "الثلاثاء",
                "الأربعاء",
                "الخميس",
                "الجمعة",
                "السبت",
            ],
        }
    }

    pub fn weekdays_short(&self) -> [&'static str; 7] {
        match self.lang {
            Lang::En => ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"],
            Lang::Nl => ["zo.", "ma.", "di.", "wo.", "do.", "vr.", "za."],
            Lang::Ar => ["أحد", "إثنين", "ثلاثاء", "أربعاء", "خميس", "جمعة", "سبت"],
        }
    }

    pub fn weekdays_min(&self) -> [&'static str; 7] {
        match self.lang {
            Lang::En => ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"],
            Lang::Nl => ["zo", "ma", "di", "wo", "do", "vr", "za"],
            Lang::Ar => ["ح", "ن", "ث", "ر", "خ", "ج", "س"],
        }
    }

    /// Moment's `dow` and `doy`: the first day of the week (0 Sunday) and
    /// the day of January that is always in week 1 (`7 + dow - doy`).
    fn week_rule(&self) -> (i64, i64) {
        match self.lang {
            Lang::En => (0, 6),
            Lang::Nl => (1, 4),
            Lang::Ar => (6, 12),
        }
    }

    /// The first day of the week, 0 for Sunday.
    pub fn first_weekday(&self) -> u32 {
        self.week_rule().0 as u32
    }

    fn meridiem(&self, hour: u32, upper: bool) -> &'static str {
        match self.lang {
            Lang::Ar => {
                if hour < 12 {
                    "ص"
                } else {
                    "م"
                }
            }
            _ => match (hour < 12, upper) {
                (true, true) => "AM",
                (true, false) => "am",
                (false, true) => "PM",
                (false, false) => "pm",
            },
        }
    }

    fn ordinal(&self, n: i64, token: char) -> String {
        match self.lang {
            Lang::En => {
                let suffix = match (n % 100, n % 10) {
                    (11..=13, _) => "th",
                    (_, 1) => "st",
                    (_, 2) => "nd",
                    (_, 3) => "rd",
                    _ => "th",
                };
                format!("{n}{suffix}")
            }
            Lang::Nl => {
                let _ = token;
                let suffix = if n == 1 || n == 8 || n >= 20 {
                    "ste"
                } else {
                    "de"
                };
                format!("{n}{suffix}")
            }
            Lang::Ar => n.to_string(),
        }
    }

    fn digits(&self, s: String) -> String {
        if !self.arabic_digits {
            return s;
        }
        s.chars()
            .map(|c| match c.to_digit(10) {
                Some(d) => char::from_u32(0x0660 + d).unwrap_or(c),
                None => c,
            })
            .collect()
    }
}

fn days_in_year(year: i32) -> i64 {
    if NaiveDate::from_ymd_opt(year, 2, 29).is_some() {
        366
    } else {
        365
    }
}

/// Moment's `firstWeekOffset`.
fn first_week_offset(year: i32, dow: i64, doy: i64) -> i64 {
    let fwd = 7 + dow - doy;
    let day = NaiveDate::from_ymd_opt(year, 1, 1)
        .and_then(|d| d.checked_add_signed(chrono::Duration::days(fwd - 1)))
        .map_or(0, |d| d.weekday().num_days_from_sunday() as i64);
    let fwdlw = (7 + day - dow).rem_euclid(7);
    -fwdlw + fwd - 1
}

fn weeks_in_year(year: i32, dow: i64, doy: i64) -> i64 {
    let a = first_week_offset(year, dow, doy);
    let b = first_week_offset(year + 1, dow, doy);
    (days_in_year(year) - a + b) / 7
}

/// Moment's `weekOfYear`: (week, week year).
pub fn week_of_year(date: NaiveDate, dow: i64, doy: i64) -> (i64, i32) {
    let year = date.year();
    let offset = first_week_offset(year, dow, doy);
    let week = (date.ordinal() as i64 - offset - 1).div_euclid(7) + 1;
    if week < 1 {
        (week + weeks_in_year(year - 1, dow, doy), year - 1)
    } else if week > weeks_in_year(year, dow, doy) {
        (week - weeks_in_year(year, dow, doy), year + 1)
    } else {
        (week, year)
    }
}

/// Splits a format into tokens; literals come back with `true`.
fn tokens(format: &str) -> Vec<(String, bool)> {
    const TOKENS: &[&str] = &[
        "YYYYYY", "YYYYY", "YYYY", "GGGG", "gggg", "DDDD", "dddd", "MMMM", "DDDo", "SSS", "YY",
        "GG", "gg", "MMM", "DDD", "ddd", "MM", "Mo", "DD", "Do", "dd", "do", "HH", "hh", "kk",
        "mm", "ss", "SS", "WW", "Wo", "ww", "wo", "Qo", "ZZ", "A", "a", "M", "D", "d", "e", "E",
        "H", "h", "k", "m", "s", "S", "W", "w", "Q", "X", "x", "Y", "Z",
    ];
    let mut out = Vec::new();
    let mut rest = format;
    while !rest.is_empty() {
        if let Some(inner) = rest.strip_prefix('[')
            && let Some(end) = inner.find(']')
        {
            out.push((inner[..end].to_owned(), true));
            rest = &inner[end + 1..];
            continue;
        }
        if let Some(after) = rest.strip_prefix('\\') {
            let mut chars = after.chars();
            if let Some(c) = chars.next() {
                out.push((c.to_string(), true));
                rest = chars.as_str();
                continue;
            }
        }
        if let Some(t) = TOKENS.iter().find(|t| rest.starts_with(**t)) {
            out.push(((*t).to_owned(), false));
            rest = &rest[t.len()..];
            continue;
        }
        let c = rest.chars().next().unwrap_or(' ');
        out.push((c.to_string(), true));
        rest = &rest[c.len_utf8()..];
    }
    out
}

/// Formats a date and time with a Moment format.
pub fn format(pattern: &str, dt: &DateTime<FixedOffset>, locale: Locale) -> String {
    let date = dt.date_naive();
    let (dow, doy) = locale.week_rule();
    let mut out = String::new();
    for (token, literal) in tokens(pattern) {
        if literal {
            out.push_str(&token);
            continue;
        }
        let num = |s: String| locale.digits(s);
        let wd = dt.weekday().num_days_from_sunday() as i64;
        let piece = match token.as_str() {
            "YYYYYY" => num(format!("{:+07}", dt.year())),
            "YYYYY" => num(format!("{:05}", dt.year())),
            "YYYY" => num(format!("{:04}", dt.year())),
            "YY" => num(format!("{:02}", dt.year().rem_euclid(100))),
            "Y" => num(dt.year().to_string()),
            "M" => num(dt.month().to_string()),
            "MM" => num(format!("{:02}", dt.month())),
            "Mo" => num(locale.ordinal(dt.month() as i64, 'M')),
            "MMM" => locale.months_short()[dt.month0() as usize].to_owned(),
            "MMMM" => locale.months()[dt.month0() as usize].to_owned(),
            "D" => num(dt.day().to_string()),
            "DD" => num(format!("{:02}", dt.day())),
            "Do" => num(locale.ordinal(dt.day() as i64, 'D')),
            "DDD" => num(dt.ordinal().to_string()),
            "DDDD" => num(format!("{:03}", dt.ordinal())),
            "DDDo" => num(locale.ordinal(dt.ordinal() as i64, 'D')),
            "d" => num(wd.to_string()),
            "do" => num(locale.ordinal(wd, 'd')),
            "dd" => locale.weekdays_min()[wd as usize].to_owned(),
            "ddd" => locale.weekdays_short()[wd as usize].to_owned(),
            "dddd" => locale.weekdays()[wd as usize].to_owned(),
            "e" => num(((wd - dow).rem_euclid(7)).to_string()),
            "E" => num(dt.weekday().number_from_monday().to_string()),
            "H" => num(dt.hour().to_string()),
            "HH" => num(format!("{:02}", dt.hour())),
            "h" | "hh" => {
                let h = match dt.hour() % 12 {
                    0 => 12,
                    h => h,
                };
                num(if token == "hh" {
                    format!("{h:02}")
                } else {
                    h.to_string()
                })
            }
            "k" => num(match dt.hour() {
                0 => 24,
                h => h,
            }
            .to_string()),
            "kk" => num(format!(
                "{:02}",
                match dt.hour() {
                    0 => 24,
                    h => h,
                }
            )),
            "m" => num(dt.minute().to_string()),
            "mm" => num(format!("{:02}", dt.minute())),
            "s" => num(dt.second().to_string()),
            "ss" => num(format!("{:02}", dt.second())),
            "S" => num((dt.timestamp_subsec_millis() / 100).to_string()),
            "SS" => num(format!("{:02}", dt.timestamp_subsec_millis() / 10)),
            "SSS" => num(format!("{:03}", dt.timestamp_subsec_millis())),
            "A" => locale.meridiem(dt.hour(), true).to_owned(),
            "a" => locale.meridiem(dt.hour(), false).to_owned(),
            "W" => num(dt.iso_week().week().to_string()),
            "WW" => num(format!("{:02}", dt.iso_week().week())),
            "Wo" => num(locale.ordinal(dt.iso_week().week() as i64, 'W')),
            "GG" => num(format!("{:02}", dt.iso_week().year().rem_euclid(100))),
            "GGGG" => num(format!("{:04}", dt.iso_week().year())),
            "w" => num(week_of_year(date, dow, doy).0.to_string()),
            "ww" => num(format!("{:02}", week_of_year(date, dow, doy).0)),
            "wo" => num(locale.ordinal(week_of_year(date, dow, doy).0, 'w')),
            "gg" => num(format!(
                "{:02}",
                week_of_year(date, dow, doy).1.rem_euclid(100)
            )),
            "gggg" => num(format!("{:04}", week_of_year(date, dow, doy).1)),
            "Q" => num(dt.month0().div_euclid(3).saturating_add(1).to_string()),
            "Qo" => num(locale.ordinal(i64::from(dt.month0() / 3 + 1), 'Q')),
            "X" => num(dt.timestamp().to_string()),
            "x" => num(dt.timestamp_millis().to_string()),
            "Z" | "ZZ" => {
                let secs = dt.offset().local_minus_utc();
                let sign = if secs < 0 { '-' } else { '+' };
                let secs = secs.abs();
                let (h, m) = (secs / 3600, (secs % 3600) / 60);
                num(if token == "Z" {
                    format!("{sign}{h:02}:{m:02}")
                } else {
                    format!("{sign}{h:02}{m:02}")
                })
            }
            other => other.to_owned(),
        };
        out.push_str(&piece);
    }
    out
}

/// Reads a date back from text written with `pattern` (for daily note
/// names). Only the date tokens count; the text must match whole.
pub fn parse_date(text: &str, pattern: &str, locale: Locale) -> Option<NaiveDate> {
    let mut year: Option<i32> = None;
    let mut month: Option<u32> = None;
    let mut day: Option<u32> = None;
    let mut ordinal: Option<u32> = None;
    let mut rest = text;
    let take_digits = |s: &str, min: usize, max: usize| -> Option<(i64, usize)> {
        let n = s.bytes().take(max).take_while(u8::is_ascii_digit).count();
        if n < min {
            return None;
        }
        Some((s[..n].parse().ok()?, n))
    };
    for (token, literal) in tokens(pattern) {
        if literal {
            rest = rest.strip_prefix(token.as_str())?;
            continue;
        }
        match token.as_str() {
            "YYYY" | "GGGG" | "gggg" => {
                let (v, n) = take_digits(rest, 4, 4)?;
                year = Some(v as i32);
                rest = &rest[n..];
            }
            "YY" | "GG" | "gg" => {
                let (v, n) = take_digits(rest, 2, 2)?;
                year = Some(2000 + v as i32);
                rest = &rest[n..];
            }
            "MM" | "M" => {
                let (v, n) = take_digits(rest, if token == "MM" { 2 } else { 1 }, 2)?;
                month = Some(v as u32);
                rest = &rest[n..];
            }
            "DD" | "D" => {
                let (v, n) = take_digits(rest, if token == "DD" { 2 } else { 1 }, 2)?;
                day = Some(v as u32);
                rest = &rest[n..];
            }
            "Do" => {
                let (v, n) = take_digits(rest, 1, 2)?;
                day = Some(v as u32);
                rest = &rest[n..];
                rest = rest.trim_start_matches(|c: char| c.is_alphabetic());
            }
            "DDDD" | "DDD" => {
                let (v, n) = take_digits(rest, if token == "DDDD" { 3 } else { 1 }, 3)?;
                ordinal = Some(v as u32);
                rest = &rest[n..];
            }
            "MMMM" | "MMM" => {
                let names = if token == "MMMM" {
                    locale.months()
                } else {
                    locale.months_short()
                };
                let (i, name) = names
                    .iter()
                    .enumerate()
                    .filter(|(_, n)| {
                        rest.get(..n.len())
                            .is_some_and(|p| p.to_lowercase() == n.to_lowercase())
                    })
                    .max_by_key(|(_, n)| n.len())?;
                month = Some(i as u32 + 1);
                rest = &rest[name.len()..];
            }
            "dddd" | "ddd" | "dd" => {
                let names = match token.as_str() {
                    "dddd" => locale.weekdays(),
                    "ddd" => locale.weekdays_short(),
                    _ => locale.weekdays_min(),
                };
                let name = names
                    .iter()
                    .filter(|n| {
                        rest.get(..n.len())
                            .is_some_and(|p| p.to_lowercase() == n.to_lowercase())
                    })
                    .max_by_key(|n| n.len())?;
                rest = &rest[name.len()..];
            }
            "d" | "E" | "e" | "Q" | "W" | "WW" | "w" | "ww" => {
                let (_, n) = take_digits(rest, 1, 2)?;
                rest = &rest[n..];
            }
            _ => return None,
        }
    }
    if !rest.is_empty() {
        return None;
    }
    let year = year?;
    match (month, day, ordinal) {
        (Some(m), Some(d), _) => NaiveDate::from_ymd_opt(year, m, d),
        (None, None, Some(o)) => NaiveDate::from_yo_opt(year, o),
        (Some(m), None, None) => NaiveDate::from_ymd_opt(year, m, 1),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::TimeZone;

    fn at(y: i32, mo: u32, d: u32, h: u32, mi: u32, s: u32) -> DateTime<FixedOffset> {
        FixedOffset::east_opt(3600)
            .unwrap()
            .with_ymd_and_hms(y, mo, d, h, mi, s)
            .unwrap()
    }

    fn f(p: &str, lang: &str) -> String {
        // Sunday 25 October 2026, 14:32:07.
        format(p, &at(2026, 10, 25, 14, 32, 7), Locale::parse(lang))
    }

    #[test]
    fn every_token_in_three_languages() {
        let cases: &[(&str, [&str; 3])] = &[
            ("YYYY", ["2026", "2026", "2026"]),
            ("YY", ["26", "26", "26"]),
            ("M", ["10", "10", "10"]),
            ("MM", ["10", "10", "10"]),
            ("MMM", ["Oct", "okt.", "أكتوبر"]),
            ("MMMM", ["October", "oktober", "أكتوبر"]),
            ("D", ["25", "25", "25"]),
            ("DD", ["25", "25", "25"]),
            ("Do", ["25th", "25ste", "25"]),
            ("d", ["0", "0", "0"]),
            ("dd", ["Su", "zo", "ح"]),
            ("ddd", ["Sun", "zo.", "أحد"]),
            ("dddd", ["Sunday", "zondag", "الأحد"]),
            ("H", ["14", "14", "14"]),
            ("HH", ["14", "14", "14"]),
            ("h", ["2", "2", "2"]),
            ("hh", ["02", "02", "02"]),
            ("m", ["32", "32", "32"]),
            ("mm", ["32", "32", "32"]),
            ("s", ["7", "7", "7"]),
            ("ss", ["07", "07", "07"]),
            ("A", ["PM", "PM", "م"]),
            ("a", ["pm", "pm", "م"]),
            ("W", ["43", "43", "43"]),
            ("WW", ["43", "43", "43"]),
            ("gggg", ["2026", "2026", "2026"]),
            ("w", ["44", "43", "44"]),
            ("Q", ["4", "4", "4"]),
            ("X", ["1792935127", "1792935127", "1792935127"]),
            ("[week] W", ["week 43", "week 43", "week 43"]),
            ("DDD", ["298", "298", "298"]),
            ("E", ["7", "7", "7"]),
            ("e", ["0", "6", "1"]),
            ("GGGG", ["2026", "2026", "2026"]),
            ("ZZ", ["+0100", "+0100", "+0100"]),
        ];
        for (token, expect) in cases {
            for (lang, want) in ["en", "nl", "ar"].iter().zip(expect) {
                assert_eq!(f(token, lang), *want, "{token} in {lang}");
            }
        }
    }

    #[test]
    fn longer_formats_and_digits() {
        assert_eq!(f("dddd D MMMM YYYY", "en"), "Sunday 25 October 2026");
        assert_eq!(f("dddd D MMMM YYYY", "nl"), "zondag 25 oktober 2026");
        assert_eq!(f("dddd D MMMM YYYY", "ar"), "الأحد 25 أكتوبر 2026");
        assert_eq!(f("YYYY-MM-DD", "ar-arab"), "٢٠٢٦-١٠-٢٥");
        assert_eq!(f("HH:mm", "en"), "14:32");
        assert_eq!(f("\\[YYYY\\]", "en"), "[2026]");
        assert_eq!(f("[Today is] dddd", "en"), "Today is Sunday");
        let morning = format("h A", &at(2026, 1, 1, 0, 5, 0), Locale::parse("en"));
        assert_eq!(morning, "12 AM");
        // 1 January 2027 is in ISO week 53 of 2026.
        let new_year = format(
            "GGGG-[W]WW gggg",
            &at(2027, 1, 1, 9, 0, 0),
            Locale::parse("nl"),
        );
        assert_eq!(new_year, "2026-W53 2026");
        assert_eq!(f("Do", "en").as_str(), "25th");
        for (n, want) in [
            (1, "1st"),
            (2, "2nd"),
            (3, "3rd"),
            (11, "11th"),
            (22, "22nd"),
        ] {
            let d = format("Do", &at(2026, 3, n, 0, 0, 0), Locale::parse("en"));
            assert_eq!(d, want);
        }
        let nl1 = format("Do", &at(2026, 3, 2, 0, 0, 0), Locale::parse("nl"));
        assert_eq!(nl1, "2de");
    }

    #[test]
    fn dates_read_back() {
        let l = Locale::parse("en");
        let d = NaiveDate::from_ymd_opt(2026, 10, 25).unwrap();
        for p in [
            "YYYY-MM-DD",
            "YYYY/MM/YYYY-MM-DD",
            "DD-MM-YYYY",
            "YYYY-MM-DD dddd",
            "D MMMM YYYY",
            "YYYYMMDD",
        ] {
            let text = format(p, &at(2026, 10, 25, 0, 0, 0), l);
            assert_eq!(parse_date(&text, p, l), Some(d), "{p}: {text}");
        }
        assert_eq!(parse_date("2026-10-25x", "YYYY-MM-DD", l), None);
        assert_eq!(
            parse_date("25 oktober 2026", "D MMMM YYYY", Locale::parse("nl")),
            Some(d)
        );
    }
}
