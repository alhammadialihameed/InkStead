// SPDX-License-Identifier: GPL-3.0-or-later

//! Natural-language dates in task text (LRN-02, Q-LRN-5): "tomorrow at 5pm",
//! "morgen om 9 uur", "غداً الساعة 5", "every Monday", "elke week",
//! "كل يوم". The apps show the match and, when the user accepts, replace it
//! with fields. Our own small parser; English, Dutch and Arabic.

use chrono::{Datelike, Duration, Months, NaiveDate, NaiveTime, Weekday};

use crate::templates::local_time;
use crate::text::Utf16Map;

/// A date found in text. `start`/`end` are UTF-16 offsets of the words
/// that said it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct NaturalDate {
    pub start: u32,
    pub end: u32,
    /// `YYYY-MM-DD`.
    pub date: String,
    /// `HH:MM`.
    pub time: Option<String>,
    /// A rule in the Tasks plugin's words (`every week`).
    pub recurrence: Option<String>,
}

#[derive(Clone, Debug)]
struct Word {
    text: String,
    start: usize,
    end: usize,
}

fn arabic_digits(s: &str) -> String {
    s.chars()
        .map(|c| match c {
            '\u{0660}'..='\u{0669}' => char::from(b'0' + (c as u32 - 0x0660) as u8),
            '\u{06F0}'..='\u{06F9}' => char::from(b'0' + (c as u32 - 0x06F0) as u8),
            'أ' | 'إ' | 'آ' => 'ا',
            'ى' => 'ي',
            'ة' => 'ه',
            '\u{064B}'..='\u{0652}' => '\u{0}',
            c => c,
        })
        .filter(|c| *c != '\u{0}')
        .collect()
}

fn words(text: &str) -> Vec<Word> {
    let mut out = Vec::new();
    let mut start = None;
    for (i, c) in text.char_indices() {
        let part = c.is_alphanumeric()
            || matches!(c, ':' | '-' | '/' | '.')
            || ('\u{064B}'..='\u{0652}').contains(&c);
        match (part, start) {
            (true, None) => start = Some(i),
            (false, Some(s)) => {
                out.push((s, i));
                start = None;
            }
            _ => {}
        }
    }
    if let Some(s) = start {
        out.push((s, text.len()));
    }
    out.into_iter()
        .map(|(s, e)| {
            let raw = text[s..e].trim_end_matches(['.', ':']);
            let e = s + raw.len();
            Word {
                text: arabic_digits(&raw.to_lowercase()),
                start: s,
                end: e,
            }
        })
        .filter(|w| !w.text.is_empty())
        .collect()
}

fn weekday_of(w: &str) -> Option<Weekday> {
    let w = w.strip_prefix("ال").unwrap_or(w);
    Some(match w {
        "monday" | "mon" | "maandag" | "اثنين" | "إثنين" => Weekday::Mon,
        "tuesday" | "tue" | "dinsdag" | "ثلاثاء" => Weekday::Tue,
        "wednesday" | "woensdag" | "اربعاء" => Weekday::Wed,
        "thursday" | "thu" | "donderdag" | "خميس" => Weekday::Thu,
        "friday" | "fri" | "vrijdag" | "جمعه" => Weekday::Fri,
        "saturday" | "zaterdag" | "سبت" => Weekday::Sat,
        "sunday" | "zondag" | "احد" => Weekday::Sun,
        _ => return None,
    })
}

fn weekday_name(d: Weekday) -> &'static str {
    match d {
        Weekday::Mon => "Monday",
        Weekday::Tue => "Tuesday",
        Weekday::Wed => "Wednesday",
        Weekday::Thu => "Thursday",
        Weekday::Fri => "Friday",
        Weekday::Sat => "Saturday",
        Weekday::Sun => "Sunday",
    }
}

fn month_of(w: &str) -> Option<u32> {
    let w = w.trim_end_matches('.');
    let names: [(&[&str], u32); 12] = [
        (&["january", "jan", "januari", "يناير", "كانون الثاني"], 1),
        (&["february", "feb", "februari", "فبراير"], 2),
        (&["march", "mar", "maart", "mrt", "مارس"], 3),
        (&["april", "apr", "ابريل"], 4),
        (&["may", "mei", "مايو"], 5),
        (&["june", "jun", "juni", "يونيو"], 6),
        (&["july", "jul", "juli", "يوليو"], 7),
        (&["august", "aug", "augustus", "اغسطس"], 8),
        (&["september", "sep", "sept", "سبتمبر"], 9),
        (&["october", "oct", "oktober", "okt", "اكتوبر"], 10),
        (&["november", "nov", "نوفمبر"], 11),
        (&["december", "dec", "ديسمبر"], 12),
    ];
    names.iter().find(|(n, _)| n.contains(&w)).map(|(_, m)| *m)
}

fn unit_of(w: &str) -> Option<&'static str> {
    Some(match w {
        "day" | "days" | "dag" | "dagen" | "يوم" | "ايام" | "يوما" => "day",
        "week" | "weeks" | "weken" | "اسبوع" | "اسابيع" | "اسبوعا" | "الاسبوع" => {
            "week"
        }
        "month" | "months" | "maand" | "maanden" | "شهر" | "اشهر" | "شهور" | "الشهر" => {
            "month"
        }
        "year" | "years" | "jaar" | "jaren" | "سنه" | "سنوات" | "عام" | "السنه" | "العام" => {
            "year"
        }
        _ => return None,
    })
}

fn number_of(w: &str) -> Option<u32> {
    if let Ok(n) = w.parse::<u32>() {
        return Some(n);
    }
    Some(match w {
        "one" | "a" | "een" | "één" | "واحد" => 1,
        "two" | "twee" | "اثنين" | "يومين" => 2,
        "three" | "drie" | "ثلاثه" => 3,
        "four" | "vier" | "اربعه" => 4,
        "five" | "vijf" | "خمسه" => 5,
        "six" | "zes" | "سته" => 6,
        "seven" | "zeven" | "سبعه" => 7,
        "ten" | "tien" | "عشره" => 10,
        _ => return None,
    })
}

fn add(date: NaiveDate, n: u32, unit: &str) -> Option<NaiveDate> {
    match unit {
        "day" => date.checked_add_signed(Duration::days(i64::from(n))),
        "week" => date.checked_add_signed(Duration::weeks(i64::from(n))),
        "month" => date.checked_add_months(Months::new(n)),
        "year" => date.checked_add_months(Months::new(12 * n)),
        _ => None,
    }
}

fn next_weekday(today: NaiveDate, day: Weekday, skip_this_week: bool) -> NaiveDate {
    let mut d = today + Duration::days(1);
    while d.weekday() != day {
        d += Duration::days(1);
    }
    if skip_this_week
        && (d - today).num_days() < 7
        && today.weekday().num_days_from_monday() < day.num_days_from_monday()
    {
        d += Duration::days(7);
    }
    d
}

/// A time word: `17:00`, `5pm`, `5`, `9.30` (after "at", "om", "الساعة"),
/// `9u`, `9u30`, `9h` (Dutch and French style: the letter marks a time),
/// `9` before "uur".
///
/// A bare hour from 1 to 6 (no minutes, no am/pm, no morning or evening
/// word) is in the afternoon: "om 5 uur" and "الساعة 5" are 17:00, as
/// people say them; nobody sets a task for 5 at night by saying "at 5".
/// It also looks one word further, past "uur" ("om 7 uur 's avonds").
/// The number is how many words after `w` were used for the part of the
/// day.
fn time_with_part(
    w: &str,
    next: Option<&str>,
    after: Option<&str>,
    explicit: bool,
) -> Option<(NaiveTime, usize)> {
    let w = w.trim();
    let part = |x: Option<&str>| -> (bool, bool) {
        (
            matches!(
                x,
                Some(
                    "pm" | "مساء"
                        | "مساءا"
                        | "'s avonds"
                        | "avond"
                        | "avonds"
                        | "middags"
                        | "namiddag"
                )
            ),
            matches!(
                x,
                Some("am" | "صباحا" | "صباح" | "ochtend" | "ochtends" | "morgens")
            ),
        )
    };
    let (body, pm, am) = if let Some(b) = w.strip_suffix("pm") {
        (b, true, false)
    } else if let Some(b) = w.strip_suffix("am") {
        (b, false, true)
    } else {
        (w, false, false)
    };
    let (mut next_pm, mut next_am) = part(next);
    let mut used = usize::from(next_pm || next_am);
    if next == Some("uur") && !(next_pm || next_am) {
        (next_pm, next_am) = part(after);
        if next_pm || next_am {
            used = 2;
        }
    }
    // `9u`, `9h`: the letter alone makes it a time.
    let marked = body.len() > 1
        && body.ends_with(['u', 'h'])
        && body[..body.len() - 1].chars().all(|c| c.is_ascii_digit());
    let body = if marked {
        &body[..body.len() - 1]
    } else {
        body
    };
    let explicit = explicit || marked || matches!(next, Some("uur"));
    let (h, m, minutes) = match body.split_once([':', '.', 'h', 'u']) {
        Some((h, m)) => (h.parse::<u32>().ok()?, m.parse::<u32>().ok()?, true),
        None => {
            if !(explicit || pm || am) {
                return None;
            }
            (body.parse::<u32>().ok()?, 0, false)
        }
    };
    if !(explicit || pm || am || body.contains(':')) {
        return None;
    }
    let mut h = h;
    if (pm || next_pm) && h < 12 {
        h += 12;
    }
    if (am || next_am) && h == 12 {
        h = 0;
    }
    if !(pm || am || next_pm || next_am || minutes) && (1..=6).contains(&h) {
        h += 12;
    }
    Some((NaiveTime::from_hms_opt(h, m, 0)?, used))
}

/// Finds a date (and time and recurrence) in `text`.
pub fn parse_natural_date(text: &str, lang: &str, now_ms: i64) -> Option<NaturalDate> {
    let _ = lang;
    let today = local_time(now_ms).date_naive();
    let ws = words(text);
    let mut date: Option<(NaiveDate, usize, usize)> = None;
    let mut time: Option<(NaiveTime, usize, usize)> = None;
    let mut recurrence: Option<(String, usize, usize)> = None;
    let get = |i: usize| ws.get(i).map(|w| w.text.as_str());
    let mut i = 0;
    while i < ws.len() {
        let w = ws[i].text.as_str();
        let (s, e) = (ws[i].start, ws[i].end);
        // Recurrence: every/elke/iedere/كل ...
        if recurrence.is_none() {
            let simple = match w {
                "daily" | "dagelijks" | "يوميا" => Some("every day"),
                "weekly" | "wekelijks" | "اسبوعيا" => Some("every week"),
                "monthly" | "maandelijks" | "شهريا" => Some("every month"),
                "yearly" | "annually" | "jaarlijks" | "سنويا" => Some("every year"),
                _ => None,
            };
            if let Some(rule) = simple {
                recurrence = Some((rule.to_owned(), s, e));
                i += 1;
                continue;
            }
            if matches!(w, "every" | "elke" | "iedere" | "elk" | "ieder" | "كل") {
                let mut j = i + 1;
                let mut n = 1;
                if let Some(k) = get(j)
                    .and_then(number_of)
                    .filter(|_| get(j + 1).and_then(unit_of).is_some())
                {
                    n = k;
                    j += 1;
                }
                if matches!(get(j), Some("other" | "andere")) {
                    n = 2;
                    j += 1;
                }
                let rule = if let Some(u) = get(j).and_then(unit_of) {
                    j += 1;
                    if n == 1 {
                        Some(format!("every {u}"))
                    } else {
                        Some(format!("every {n} {u}s"))
                    }
                } else if matches!(get(j), Some("weekday" | "werkdag" | "يوم عمل")) {
                    j += 1;
                    Some("every weekday".to_owned())
                } else if let Some(d) = get(j).and_then(weekday_of) {
                    let mut days = vec![d];
                    j += 1;
                    while let Some(more) = get(j)
                        .filter(|w| matches!(*w, "and" | "en" | "و"))
                        .and_then(|_| get(j + 1))
                        .and_then(weekday_of)
                    {
                        days.push(more);
                        j += 2;
                    }
                    let names: Vec<&str> = days.iter().map(|d| weekday_name(*d)).collect();
                    Some(format!("every {}", names.join(", ")))
                } else {
                    None
                };
                if let Some(rule) = rule {
                    recurrence = Some((rule, s, ws[j - 1].end));
                    i = j;
                    continue;
                }
            }
        }
        // Time: at 5pm, om 17:00, الساعة 5, 17:00, 5pm.
        if time.is_none() {
            let lead = matches!(w, "at" | "om" | "الساعه" | "ساعه" | "@");
            let (k, explicit) = if lead { (i + 1, true) } else { (i, false) };
            // "'s" of "'s avonds" is a word of its own; look past it.
            let after = if get(k + 2) == Some("s") {
                k + 3
            } else {
                k + 2
            };
            if let Some(tw) = get(k)
                && let Some((t, used)) = time_with_part(tw, get(k + 1), get(after), explicit)
            {
                let mut end = ws[k].end;
                let mut j = k + 1;
                if used == 2 {
                    end = ws[after].end;
                    j = after + 1;
                } else if matches!(get(k + 1), Some("uur")) || used == 1 {
                    end = ws[k + 1].end;
                    j = k + 2;
                }
                time = Some((t, s, end));
                i = j;
                continue;
            }
        }
        if date.is_none() {
            let mut found: Option<(NaiveDate, usize)> = None;
            match w {
                "today" | "vandaag" | "اليوم" => found = Some((today, i)),
                "tomorrow" | "morgen" | "غدا" | "بكره" => {
                    found = Some((today + Duration::days(1), i))
                }
                "yesterday" | "gisteren" | "امس" | "البارحه" => {
                    found = Some((today - Duration::days(1), i))
                }
                "overmorgen" => found = Some((today + Duration::days(2), i)),
                "tonight" | "vanavond" | "الليله" => found = Some((today, i)),
                _ => {}
            }
            if found.is_none()
                && w == "day"
                && get(i + 1) == Some("after")
                && get(i + 2) == Some("tomorrow")
            {
                found = Some((today + Duration::days(2), i + 2));
            }
            if found.is_none()
                && w == "the"
                && get(i + 1) == Some("day")
                && get(i + 2) == Some("after")
                && get(i + 3) == Some("tomorrow")
            {
                found = Some((today + Duration::days(2), i + 3));
            }
            if found.is_none() && w == "بعد" && get(i + 1) == Some("غد") {
                found = Some((today + Duration::days(2), i + 1));
            }
            // next week / volgende week / الأسبوع القادم
            if found.is_none() && matches!(w, "next" | "volgende" | "volgend" | "komende") {
                if let Some(u) = get(i + 1).and_then(unit_of) {
                    let d = match u {
                        "week" => next_weekday(today, Weekday::Mon, false),
                        _ => add(today, 1, u).unwrap_or(today),
                    };
                    found = Some((d, i + 1));
                } else if let Some(d) = get(i + 1).and_then(weekday_of) {
                    found = Some((next_weekday(today, d, true), i + 1));
                }
            }
            if found.is_none()
                && let Some(u) = unit_of(w)
                && matches!(get(i + 1), Some("القادم" | "المقبل" | "القادمه"))
            {
                let d = match u {
                    "week" => next_weekday(today, Weekday::Mon, false),
                    _ => add(today, 1, u).unwrap_or(today),
                };
                found = Some((d, i + 1));
            }
            // in 3 days / over 3 dagen / بعد 3 أيام / binnen 2 weken
            if found.is_none() && matches!(w, "in" | "over" | "binnen" | "بعد" | "خلال") {
                if let Some(n) = get(i + 1).and_then(number_of)
                    && let Some(u) = get(i + 2).and_then(unit_of)
                {
                    found = add(today, n, u).map(|d| (d, i + 2));
                } else if let Some(u) = get(i + 1).and_then(unit_of) {
                    // بعد أسبوع, in a week (Arabic leaves out the 1).
                    found = add(today, 1, u).map(|d| (d, i + 1));
                } else if get(i + 1) == Some("يومين") {
                    found = Some((today + Duration::days(2), i + 1));
                }
            }
            // A weekday: monday, on friday, op vrijdag, يوم الجمعة.
            if found.is_none()
                && let Some(d) = weekday_of(w)
            {
                let prev = i.checked_sub(1).and_then(get);
                if prev != Some("every") {
                    found = Some((next_weekday(today, d, false), i));
                }
            }
            // ISO and numeric dates.
            if found.is_none() {
                if let Ok(d) = NaiveDate::parse_from_str(w, "%Y-%m-%d") {
                    found = Some((d, i));
                } else if let Some((a, b)) = w.split_once(['/', '-'])
                    && let (Ok(day), Ok(month)) = (a.parse::<u32>(), b.parse::<u32>())
                    && !b.contains(['/', '-'])
                {
                    // Day first (en-GB, nl, ar).
                    if let Some(d) = NaiveDate::from_ymd_opt(today.year(), month, day) {
                        let d = if d < today {
                            NaiveDate::from_ymd_opt(today.year() + 1, month, day).unwrap_or(d)
                        } else {
                            d
                        };
                        found = Some((d, i));
                    }
                }
            }
            // 25 October [2027] / October 25 / 25 okt
            if found.is_none()
                && let Ok(day) = w.parse::<u32>()
                && let Some(m) = get(i + 1).and_then(month_of)
            {
                let (year, last) = match get(i + 2)
                    .and_then(|y| y.parse::<i32>().ok())
                    .filter(|y| *y > 1900)
                {
                    Some(y) => (Some(y), i + 2),
                    None => (None, i + 1),
                };
                found = resolve_day(today, year, m, day).map(|d| (d, last));
            }
            if found.is_none()
                && let Some(m) = month_of(w)
                && let Some(day) = get(i + 1).and_then(|d| {
                    d.trim_end_matches(|c: char| c.is_alphabetic() || c == ',')
                        .parse::<u32>()
                        .ok()
                })
            {
                let (year, last) = match get(i + 2)
                    .and_then(|y| y.parse::<i32>().ok())
                    .filter(|y| *y > 1900)
                {
                    Some(y) => (Some(y), i + 2),
                    None => (None, i + 1),
                };
                found = resolve_day(today, year, m, day).map(|d| (d, last));
            }
            if let Some((d, last)) = found {
                // A leading "on", "op", "يوم" joins the match.
                let mut first = i;
                if i > 0
                    && matches!(
                        ws[i - 1].text.as_str(),
                        "on" | "op" | "يوم" | "by" | "voor" | "before"
                    )
                {
                    first = i - 1;
                }
                date = Some((d, ws[first].start, ws[last].end));
                i = last + 1;
                continue;
            }
        }
        i += 1;
    }
    if date.is_none() && time.is_none() && recurrence.is_none() {
        return None;
    }
    let date_value = match (&date, &recurrence) {
        (Some((d, _, _)), _) => *d,
        (None, Some((rule, _, _))) => super::recurrence::parse(rule)
            .and_then(|r| {
                if r.weekdays.is_empty() {
                    Some(today)
                } else {
                    r.next(today - Duration::days(1))
                }
            })
            .unwrap_or(today),
        (None, None) => today,
    };
    let mut ranges: Vec<(usize, usize)> = Vec::new();
    if let Some((_, s, e)) = date {
        ranges.push((s, e));
    }
    if let Some((_, s, e)) = time {
        ranges.push((s, e));
    }
    if let Some((_, s, e)) = &recurrence {
        ranges.push((*s, *e));
    }
    let start = ranges.iter().map(|r| r.0).min()?;
    let end = ranges.iter().map(|r| r.1).max()?;
    let map = Utf16Map::new(text);
    Some(NaturalDate {
        start: map.at(start),
        end: map.at(end),
        date: date_value.format("%Y-%m-%d").to_string(),
        time: time.map(|(t, _, _)| t.format("%H:%M").to_string()),
        recurrence: recurrence.map(|(r, _, _)| r),
    })
}

fn resolve_day(today: NaiveDate, year: Option<i32>, month: u32, day: u32) -> Option<NaiveDate> {
    match year {
        Some(y) => NaiveDate::from_ymd_opt(y, month, day),
        None => {
            let d = NaiveDate::from_ymd_opt(today.year(), month, day)?;
            if d < today {
                NaiveDate::from_ymd_opt(today.year() + 1, month, day)
            } else {
                Some(d)
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::TimeZone;

    /// Sunday 25 October 2026, 14:32 local.
    fn now() -> i64 {
        chrono::Local
            .with_ymd_and_hms(2026, 10, 25, 14, 32, 0)
            .single()
            .unwrap()
            .timestamp_millis()
    }

    fn check(
        text: &str,
        lang: &str,
        date: &str,
        time: Option<&str>,
        rec: Option<&str>,
        phrase: &str,
    ) {
        let r = parse_natural_date(text, lang, now()).unwrap_or_else(|| panic!("{text}"));
        assert_eq!(r.date, date, "{text}");
        assert_eq!(r.time.as_deref(), time, "{text}");
        assert_eq!(r.recurrence.as_deref(), rec, "{text}");
        let units: Vec<u16> = text.encode_utf16().collect();
        let got = String::from_utf16(&units[r.start as usize..r.end as usize]).unwrap();
        assert_eq!(got, phrase, "{text}");
    }

    #[test]
    fn english() {
        check(
            "Call mum tomorrow at 5pm",
            "en",
            "2026-10-26",
            Some("17:00"),
            None,
            "tomorrow at 5pm",
        );
        check(
            "Pay rent on Friday",
            "en",
            "2026-10-30",
            None,
            None,
            "on Friday",
        );
        check(
            "Review next week",
            "en",
            "2026-10-26",
            None,
            None,
            "next week",
        );
        check(
            "Exam in 3 days",
            "en",
            "2026-10-28",
            None,
            None,
            "in 3 days",
        );
        check(
            "Water plants every Monday and Thursday",
            "en",
            "2026-10-26",
            None,
            Some("every Monday, Thursday"),
            "every Monday and Thursday",
        );
        check(
            "Standup every weekday at 9:30",
            "en",
            "2026-10-26",
            Some("09:30"),
            Some("every weekday"),
            "every weekday at 9:30",
        );
        check(
            "Gym every 2 weeks",
            "en",
            "2026-10-25",
            None,
            Some("every 2 weeks"),
            "every 2 weeks",
        );
        check(
            "Trip on 3 November",
            "en",
            "2026-11-03",
            None,
            None,
            "on 3 November",
        );
        check(
            "Party December 31",
            "en",
            "2026-12-31",
            None,
            None,
            "December 31",
        );
        check(
            "Due 2027-01-15",
            "en",
            "2027-01-15",
            None,
            None,
            "2027-01-15",
        );
        check(
            "Meeting today 14:00",
            "en",
            "2026-10-25",
            Some("14:00"),
            None,
            "today 14:00",
        );
        check(
            "Renew yearly",
            "en",
            "2026-10-25",
            None,
            Some("every year"),
            "yearly",
        );
        check(
            "Report next Tuesday",
            "en",
            "2026-10-27",
            None,
            None,
            "next Tuesday",
        );
        check("Call at 5", "en", "2026-10-25", Some("17:00"), None, "at 5");
        check(
            "Run at 6am",
            "en",
            "2026-10-25",
            Some("06:00"),
            None,
            "at 6am",
        );
        check(
            "Train at 5:30",
            "en",
            "2026-10-25",
            Some("05:30"),
            None,
            "at 5:30",
        );
        check(
            "Lunch at 12",
            "en",
            "2026-10-25",
            Some("12:00"),
            None,
            "at 12",
        );
        assert!(parse_natural_date("Nothing here", "en", now()).is_none());
    }

    #[test]
    fn dutch() {
        check(
            "Bel mama morgen om 17:00",
            "nl",
            "2026-10-26",
            Some("17:00"),
            None,
            "morgen om 17:00",
        );
        check(
            "Huur betalen op vrijdag",
            "nl",
            "2026-10-30",
            None,
            None,
            "op vrijdag",
        );
        check(
            "Toets over 2 weken",
            "nl",
            "2026-11-08",
            None,
            None,
            "over 2 weken",
        );
        check(
            "Planten water geven elke maandag",
            "nl",
            "2026-10-26",
            None,
            Some("every Monday"),
            "elke maandag",
        );
        check(
            "Overleg overmorgen om 9 uur",
            "nl",
            "2026-10-27",
            Some("09:00"),
            None,
            "overmorgen om 9 uur",
        );
        check(
            "Verjaardag 12 maart",
            "nl",
            "2027-03-12",
            None,
            None,
            "12 maart",
        );
        check(
            "Sporten volgende week",
            "nl",
            "2026-10-26",
            None,
            None,
            "volgende week",
        );
        // Belgian and short forms (M6 follow-up): the time is kept.
        check(
            "Tandarts morgen 9u",
            "nl",
            "2026-10-26",
            Some("09:00"),
            None,
            "morgen 9u",
        );
        check(
            "Les morgen om 9u30",
            "nl",
            "2026-10-26",
            Some("09:30"),
            None,
            "morgen om 9u30",
        );
        check(
            "Bellen morgen 10 uur",
            "nl",
            "2026-10-26",
            Some("10:00"),
            None,
            "morgen 10 uur",
        );
        // A bare hour from 1 to 6 is in the afternoon.
        check(
            "Sport vrijdag om 5 uur",
            "nl",
            "2026-10-30",
            Some("17:00"),
            None,
            "vrijdag om 5 uur",
        );
        check(
            "Opstaan morgen om 5 uur 's ochtends",
            "nl",
            "2026-10-26",
            Some("05:00"),
            None,
            "morgen om 5 uur 's ochtends",
        );
        check(
            "Film vrijdag om 8 uur 's avonds",
            "nl",
            "2026-10-30",
            Some("20:00"),
            None,
            "vrijdag om 8 uur 's avonds",
        );
        check(
            "Afval elke week",
            "nl",
            "2026-10-25",
            None,
            Some("every week"),
            "elke week",
        );
    }

    #[test]
    fn arabic() {
        check(
            "اتصل بأمي غداً الساعة 5",
            "ar",
            "2026-10-26",
            Some("17:00"),
            None,
            "غداً الساعة 5",
        );
        check(
            "ادفع الإيجار يوم الجمعة",
            "ar",
            "2026-10-30",
            None,
            None,
            "يوم الجمعة",
        );
        check(
            "امتحان بعد ٣ أيام",
            "ar",
            "2026-10-28",
            None,
            None,
            "بعد ٣ أيام",
        );
        check(
            "مراجعة كل يوم",
            "ar",
            "2026-10-25",
            None,
            Some("every day"),
            "كل يوم",
        );
        check(
            "اجتماع الأسبوع القادم",
            "ar",
            "2026-10-26",
            None,
            None,
            "الأسبوع القادم",
        );
        check(
            "رياضة كل اثنين",
            "ar",
            "2026-10-26",
            None,
            Some("every Monday"),
            "كل اثنين",
        );
        check("درس بعد غد", "ar", "2026-10-27", None, None, "بعد غد");
        check(
            "موعد غداً الساعة ٩",
            "ar",
            "2026-10-26",
            Some("09:00"),
            None,
            "غداً الساعة ٩",
        );
        check(
            "رياضة غداً الساعة 5 صباحاً",
            "ar",
            "2026-10-26",
            Some("05:00"),
            None,
            "غداً الساعة 5 صباحاً",
        );
        check(
            "تقرير اليوم الساعة 14:30",
            "ar",
            "2026-10-25",
            Some("14:30"),
            None,
            "اليوم الساعة 14:30",
        );
    }
}
