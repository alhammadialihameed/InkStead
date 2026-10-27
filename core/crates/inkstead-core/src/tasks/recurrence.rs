// SPDX-License-Identifier: GPL-3.0-or-later

//! Recurrence rules in the Tasks plugin's words (`every week`,
//! `every 2 months on the 15th`, `every Monday, Thursday`,
//! `every weekday`, `... when done`) and the date that comes next.

use chrono::{Datelike, Duration, Months, NaiveDate, Weekday};

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Unit {
    Day,
    Week,
    Month,
    Year,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Rule {
    pub interval: u32,
    pub unit: Unit,
    /// For weekly rules on given days.
    pub weekdays: Vec<Weekday>,
    /// For monthly rules on a day of the month; -1 for the last day.
    pub month_day: Option<i32>,
    /// Counted from the completion date instead of the task's date.
    pub when_done: bool,
}

fn weekday(word: &str) -> Option<Weekday> {
    let w = word.trim().trim_end_matches(',').to_lowercase();
    Some(match w.as_str() {
        "monday" | "mon" => Weekday::Mon,
        "tuesday" | "tue" | "tues" => Weekday::Tue,
        "wednesday" | "wed" => Weekday::Wed,
        "thursday" | "thu" | "thur" | "thurs" => Weekday::Thu,
        "friday" | "fri" => Weekday::Fri,
        "saturday" | "sat" => Weekday::Sat,
        "sunday" | "sun" => Weekday::Sun,
        _ => return None,
    })
}

fn ordinal(word: &str) -> Option<i32> {
    let w = word.trim().to_lowercase();
    if w == "last" {
        return Some(-1);
    }
    let digits: String = w.chars().take_while(char::is_ascii_digit).collect();
    let n: i32 = digits.parse().ok()?;
    (1..=31).contains(&n).then_some(n)
}

/// Reads a rule. `None` when it is not one Inkstead understands.
pub fn parse(text: &str) -> Option<Rule> {
    let mut t = text.trim().to_lowercase();
    let when_done = t.ends_with("when done");
    if when_done {
        t = t.trim_end_matches("when done").trim().to_owned();
    }
    let rest = t.strip_prefix("every")?.trim();
    let words: Vec<&str> = rest
        .split(|c: char| c.is_whitespace() || c == ',')
        .filter(|w| !w.is_empty() && *w != "and")
        .collect();
    if words.is_empty() {
        return None;
    }
    let mut rule = Rule {
        interval: 1,
        unit: Unit::Day,
        weekdays: Vec::new(),
        month_day: None,
        when_done,
    };
    let mut i = 0;
    if let Ok(n) = words[0].parse::<u32>() {
        if n == 0 {
            return None;
        }
        rule.interval = n;
        i = 1;
    } else if words[0] == "other" {
        rule.interval = 2;
        i = 1;
    }
    let unit = *words.get(i)?;
    match unit.trim_end_matches('s') {
        "day" => rule.unit = Unit::Day,
        "week" => rule.unit = Unit::Week,
        "month" => rule.unit = Unit::Month,
        "year" => rule.unit = Unit::Year,
        "weekday" if i == 0 => {
            rule.unit = Unit::Week;
            rule.weekdays = vec![
                Weekday::Mon,
                Weekday::Tue,
                Weekday::Wed,
                Weekday::Thu,
                Weekday::Fri,
            ];
            return (words.len() == 1).then_some(rule);
        }
        "weekend" if i == 0 => {
            rule.unit = Unit::Week;
            rule.weekdays = vec![Weekday::Sat, Weekday::Sun];
            return (words.len() == 1).then_some(rule);
        }
        _ => {
            // every Monday, Thursday
            rule.unit = Unit::Week;
            for w in &words[i..] {
                rule.weekdays.push(weekday(w)?);
            }
            return Some(rule);
        }
    }
    let tail = &words[i + 1..];
    match tail {
        [] => Some(rule),
        ["on", days @ ..] if rule.unit == Unit::Week => {
            for w in days {
                rule.weekdays.push(weekday(w)?);
            }
            (!rule.weekdays.is_empty()).then_some(rule)
        }
        ["on", "the", day] if rule.unit == Unit::Month => {
            rule.month_day = Some(ordinal(day)?);
            Some(rule)
        }
        _ => None,
    }
}

fn add_months(date: NaiveDate, n: u32) -> Option<NaiveDate> {
    date.checked_add_months(Months::new(n))
}

fn day_in_month(year: i32, month: u32, day: i32) -> Option<NaiveDate> {
    let last = NaiveDate::from_ymd_opt(year, month, 1)?
        .checked_add_months(Months::new(1))?
        .pred_opt()?;
    if day < 0 {
        return Some(last);
    }
    NaiveDate::from_ymd_opt(year, month, (day as u32).min(last.day()))
}

impl Rule {
    /// The next date after `from`.
    pub fn next(&self, from: NaiveDate) -> Option<NaiveDate> {
        match self.unit {
            Unit::Day => from.checked_add_signed(Duration::days(i64::from(self.interval))),
            Unit::Week if self.weekdays.is_empty() => {
                from.checked_add_signed(Duration::weeks(i64::from(self.interval)))
            }
            Unit::Week => {
                // The next listed weekday; past the end of the week, jump
                // `interval` weeks from the week's start.
                let mut d = from;
                for _ in 0..7 {
                    d = d.succ_opt()?;
                    if d.weekday() == Weekday::Mon && self.interval > 1 {
                        d = d.checked_add_signed(Duration::weeks(i64::from(self.interval - 1)))?;
                    }
                    if self.weekdays.contains(&d.weekday()) {
                        return Some(d);
                    }
                }
                for _ in 0..7 {
                    if self.weekdays.contains(&d.weekday()) {
                        return Some(d);
                    }
                    d = d.succ_opt()?;
                }
                None
            }
            Unit::Month => match self.month_day {
                None => add_months(from, self.interval),
                Some(day) => {
                    let this = day_in_month(from.year(), from.month(), day)?;
                    if this > from {
                        return Some(this);
                    }
                    let next = add_months(from.with_day(1)?, self.interval)?;
                    day_in_month(next.year(), next.month(), day)
                }
            },
            Unit::Year => add_months(from, 12 * self.interval),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn d(s: &str) -> NaiveDate {
        NaiveDate::parse_from_str(s, "%Y-%m-%d").unwrap()
    }

    #[test]
    fn next_dates() {
        let cases = [
            ("every day", "2026-10-25", "2026-10-26"),
            ("every 3 days", "2026-10-30", "2026-11-02"),
            ("every week", "2026-10-25", "2026-11-01"),
            ("every 2 weeks", "2026-10-25", "2026-11-08"),
            ("every month", "2026-01-31", "2026-02-28"),
            ("every month on the 15th", "2026-10-20", "2026-11-15"),
            ("every month on the 15th", "2026-10-10", "2026-10-15"),
            ("every month on the last", "2026-10-31", "2026-11-30"),
            ("every year", "2028-02-29", "2029-02-28"),
            ("every weekday", "2026-10-23", "2026-10-26"),
            ("every Monday, Thursday", "2026-10-26", "2026-10-29"),
            ("every Monday, Thursday", "2026-10-29", "2026-11-02"),
            ("every week on Sunday", "2026-10-25", "2026-11-01"),
            ("every weekend", "2026-10-24", "2026-10-25"),
            ("every 2 months when done", "2026-10-25", "2026-12-25"),
        ];
        for (rule, from, want) in cases {
            let r = parse(rule).unwrap_or_else(|| panic!("{rule}"));
            assert_eq!(r.next(d(from)), Some(d(want)), "{rule} from {from}");
        }
        assert!(parse("every 2 months when done").unwrap().when_done);
        assert!(parse("sometimes").is_none());
        assert!(parse("every blue moon").is_none());
    }
}
