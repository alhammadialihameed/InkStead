// SPDX-License-Identifier: GPL-3.0-or-later

//! calendar.txt (LRN-14): one line per day, `2026-10-25 w43 Sun ...`, as
//! made by `date "+%F w%V %a"`. Items on a day are separated by commas;
//! an item can hold a time (`10:00`, `10-12`, `9:30-11`), a place
//! (`@library`), projects (`+thesis`) and tags (`#exam`).

use chrono::{Datelike, Duration, NaiveDate, Weekday};

use super::todotxt::{TxtSpan, lines, newline_of};
use crate::text::Utf16Map;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CalendarItem {
    pub text: String,
    pub start: Option<String>,
    pub end: Option<String>,
    pub place: Option<String>,
    pub projects: Vec<String>,
    pub tags: Vec<String>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CalendarDay {
    /// `YYYY-MM-DD`.
    pub date: String,
    /// `w43`.
    pub week: String,
    /// `Sun`.
    pub weekday: String,
    /// Line index in the file; for a day without a line, where it would go.
    pub line: u32,
    pub items: Vec<CalendarItem>,
    /// The Hijri date (Umm al-Qura), `1448-05-04`, when asked for.
    pub hijri: Option<String>,
}

const WEEKDAYS: [&str; 7] = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];

/// The prefix `date "+%F w%V %a"` prints.
pub fn prefix(date: NaiveDate) -> String {
    format!(
        "{} w{:02} {}",
        date.format("%Y-%m-%d"),
        date.iso_week().week(),
        WEEKDAYS[date.weekday().num_days_from_monday() as usize]
    )
}

/// The date a line starts with.
pub fn line_date(line: &str) -> Option<NaiveDate> {
    let line = line.trim_start_matches('\u{FEFF}');
    let d = NaiveDate::parse_from_str(line.get(..10)?, "%Y-%m-%d").ok()?;
    (line.len() == 10 || line.as_bytes()[10] == b' ').then_some(d)
}

/// The text after the date, week and weekday.
pub fn content(line: &str) -> &str {
    let line = line.trim_start_matches('\u{FEFF}');
    if line_date(line).is_none() {
        return line;
    }
    let mut rest = line[10..].trim_start();
    if let Some(r) = rest.strip_prefix('w')
        && r.len() >= 2
        && r.as_bytes()[..2].iter().all(u8::is_ascii_digit)
        && (r.len() == 2 || r.as_bytes()[2] == b' ')
    {
        rest = r[2..].trim_start();
    }
    if let Some(day) = WEEKDAYS
        .iter()
        .find(|d| rest.starts_with(**d) && (rest.len() == 3 || rest.as_bytes()[3] == b' '))
    {
        rest = rest[day.len()..].trim_start();
    }
    rest
}

fn time_token(w: &str) -> Option<(String, Option<String>)> {
    let one = |s: &str| -> Option<String> {
        let (h, m) = match s.split_once([':', '.']) {
            Some((h, m)) => (h.parse::<u32>().ok()?, m.parse::<u32>().ok()?),
            None => (s.parse::<u32>().ok()?, 0),
        };
        (h < 24 && m < 60 && !s.is_empty() && s.len() <= 5).then(|| format!("{h:02}:{m:02}"))
    };
    match w.split_once('-') {
        Some((a, b)) => Some((one(a)?, Some(one(b)?))),
        None => {
            // A bare number is a time only with a colon.
            if w.contains(':') {
                Some((one(w)?, None))
            } else {
                None
            }
        }
    }
}

/// The items of a day's text.
pub fn items(text: &str) -> Vec<CalendarItem> {
    text.split(',')
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(|s| {
            let mut item = CalendarItem {
                text: s.to_owned(),
                start: None,
                end: None,
                place: None,
                projects: Vec::new(),
                tags: Vec::new(),
            };
            for w in s.split_whitespace() {
                if item.start.is_none()
                    && let Some((a, b)) = time_token(w)
                {
                    item.start = Some(a);
                    item.end = b;
                } else if let Some(p) = w.strip_prefix('@').filter(|p| !p.is_empty()) {
                    item.place.get_or_insert_with(|| p.to_owned());
                } else if let Some(p) = w.strip_prefix('+').filter(|p| !p.is_empty()) {
                    item.projects.push(p.to_owned());
                } else if let Some(t) = w.strip_prefix('#').filter(|t| !t.is_empty()) {
                    item.tags.push(t.to_owned());
                }
            }
            item
        })
        .collect()
}

/// The Hijri (Umm al-Qura) date.
pub fn hijri(date: NaiveDate) -> Option<String> {
    use icu_calendar::Date;
    use icu_calendar::cal::Hijri;
    let iso = Date::try_new_iso(date.year(), date.month() as u8, date.day() as u8).ok()?;
    let h = iso.to_calendar(Hijri::new_umm_al_qura());
    Some(format!(
        "{:04}-{:02}-{:02}",
        h.year().extended_year(),
        h.month().ordinal,
        h.day_of_month().0
    ))
}

/// Days from `from` to `to` (inclusive), with what the file says.
pub fn days(text: &str, from: NaiveDate, to: NaiveDate, with_hijri: bool) -> Vec<CalendarDay> {
    let ranges = lines(text);
    let mut by_date: Vec<(NaiveDate, usize, &str)> = Vec::new();
    for (i, r) in ranges.iter().enumerate() {
        let line = &text[r.clone()];
        if let Some(d) = line_date(line) {
            by_date.push((d, i, content(line)));
        }
    }
    let mut out = Vec::new();
    let mut d = from;
    while d <= to {
        let mut entries = by_date.iter().filter(|(x, _, _)| *x == d);
        let (line, items_) = match entries.next() {
            Some((_, i, c)) => {
                let mut all = items(c);
                for (_, _, more) in entries {
                    all.extend(items(more));
                }
                (*i as u32, all)
            }
            None => {
                let at = by_date
                    .iter()
                    .filter(|(x, _, _)| *x < d)
                    .map(|(_, i, _)| i + 1)
                    .max()
                    .unwrap_or(0);
                (at as u32, Vec::new())
            }
        };
        out.push(CalendarDay {
            date: d.format("%Y-%m-%d").to_string(),
            week: format!("w{:02}", d.iso_week().week()),
            weekday: WEEKDAYS[d.weekday().num_days_from_monday() as usize].to_owned(),
            line,
            items: items_,
            hijri: if with_hijri { hijri(d) } else { None },
        });
        d += Duration::days(1);
    }
    out
}

/// Adds `item` to the day's line (after a comma), making the line in date
/// order when there is none.
pub fn add(text: &str, date: NaiveDate, item: &str) -> String {
    let nl = newline_of(text);
    let ranges = lines(text);
    let item = item.trim();
    if let Some(r) = ranges
        .iter()
        .find(|r| line_date(&text[(*r).clone()]) == Some(date))
    {
        let line = &text[r.clone()];
        let sep = if content(line).trim().is_empty() {
            if line.ends_with(' ') { "" } else { " " }
        } else {
            ", "
        };
        let mut out = text.to_owned();
        out.insert_str(r.end, &format!("{sep}{item}"));
        return out;
    }
    // Before the first later day, or at the end.
    let new_line = format!("{} {item}", prefix(date));
    let at = ranges
        .iter()
        .find(|r| line_date(&text[(*r).clone()]).is_some_and(|d| d > date))
        .map(|r| r.start);
    match at {
        Some(pos) => {
            let mut out = text.to_owned();
            out.insert_str(pos, &format!("{new_line}{nl}"));
            out
        }
        None => super::todotxt::append_line(text, &new_line),
    }
}

/// Adds a line for every day of `year` that has none, keeping the other
/// lines; days come out in order.
pub fn generate_year(text: &str, year: i32) -> String {
    let Some(first) = NaiveDate::from_ymd_opt(year, 1, 1) else {
        return text.to_owned();
    };
    let nl = newline_of(text);
    let ranges = lines(text);
    let mut existing: Vec<(NaiveDate, String)> = Vec::new();
    let mut other: Vec<String> = Vec::new();
    for r in &ranges {
        let line = &text[r.clone()];
        match line_date(line) {
            Some(d) => existing.push((d, line.trim_start_matches('\u{FEFF}').to_owned())),
            None if !line.trim().is_empty() => {
                other.push(line.trim_start_matches('\u{FEFF}').to_owned())
            }
            None => {}
        }
    }
    let mut d = first;
    while d.year() == year {
        if !existing.iter().any(|(x, _)| *x == d) {
            existing.push((d, prefix(d)));
        }
        d += Duration::days(1);
    }
    existing.sort_by_key(|a| a.0);
    let mut out = String::new();
    if text.starts_with('\u{FEFF}') {
        out.push('\u{FEFF}');
    }
    for line in other {
        out.push_str(&line);
        out.push_str(nl);
    }
    for (_, line) in existing {
        out.push_str(&line);
        out.push_str(nl);
    }
    out
}

/// Sorts the day lines by date and joins lines of the same day; other
/// lines stay at the top in their order.
pub fn sort_merge(text: &str) -> String {
    let nl = newline_of(text);
    let mut days: Vec<(NaiveDate, String, Vec<String>)> = Vec::new();
    let mut other: Vec<String> = Vec::new();
    for r in lines(text) {
        let line = text[r].trim_start_matches('\u{FEFF}');
        match line_date(line) {
            Some(d) => {
                let c = content(line).trim().to_owned();
                match days.iter_mut().find(|(x, _, _)| *x == d) {
                    Some((_, _, parts)) => {
                        if !c.is_empty() {
                            parts.push(c);
                        }
                    }
                    None => days.push((d, prefix(d), if c.is_empty() { vec![] } else { vec![c] })),
                }
            }
            None if !line.trim().is_empty() => other.push(line.to_owned()),
            None => {}
        }
    }
    days.sort_by_key(|a| a.0);
    let mut out = String::new();
    if text.starts_with('\u{FEFF}') {
        out.push('\u{FEFF}');
    }
    for line in other {
        out.push_str(&line);
        out.push_str(nl);
    }
    for (_, p, parts) in days {
        out.push_str(&p);
        if !parts.is_empty() {
            out.push(' ');
            out.push_str(&parts.join(", "));
        }
        out.push_str(nl);
    }
    out
}

/// Highlighting for calendar.txt; `today` is `YYYY-MM-DD`.
pub fn calendar_spans(text: &str, today: &str) -> Vec<TxtSpan> {
    let today = NaiveDate::parse_from_str(today, "%Y-%m-%d").ok();
    let map = Utf16Map::new(text);
    let mut out = Vec::new();
    let mut push = |s: usize, e: usize, kind: &str| {
        out.push(TxtSpan {
            start: map.at(s),
            end: map.at(e),
            kind: kind.to_owned(),
            level: 0,
        });
    };
    for r in lines(text) {
        let mut base = r.start;
        let mut line = &text[r];
        if line.starts_with('\u{FEFF}') {
            base += 3;
            line = &line[3..];
        }
        let Some(d) = line_date(line) else {
            continue;
        };
        let kind = match today {
            Some(t) if d == t => "today",
            Some(t) if d < t => "past",
            _ => "date",
        };
        push(base, base + 10, kind);
        if matches!(d.weekday(), Weekday::Sat | Weekday::Sun) {
            push(base, base + line.len(), "weekend");
        }
        let body = content(line);
        let body_start = base + (line.len() - body.len());
        // Week token.
        if let Some(w) = line[10..].trim_start().strip_prefix('w')
            && w.len() >= 2
            && w.as_bytes()[..2].iter().all(u8::is_ascii_digit)
        {
            let s = base + line.len() - line[10..].trim_start().len();
            push(s, s + 3, "week");
        }
        let mut off = 0;
        for w in body.split(' ') {
            let s = body_start + off;
            off += w.len() + 1;
            let token = w.trim_end_matches(',');
            let e = s + token.len();
            if token.is_empty() {
                continue;
            }
            if time_token(token).is_some() {
                push(s, e, "time");
            } else if token.starts_with('@') && token.len() > 1 {
                push(s, e, "place");
            } else if token.starts_with('+') && token.len() > 1 {
                push(s, e, "project");
            } else if token.starts_with('#') && token.len() > 1 {
                push(s, e, "tag");
            }
        }
    }
    out.sort_by(|a, b| a.start.cmp(&b.start).then(b.end.cmp(&a.end)));
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn d(s: &str) -> NaiveDate {
        NaiveDate::parse_from_str(s, "%Y-%m-%d").unwrap()
    }

    /// `for i in $(seq 0 364); do date -d "2026-01-01 +$i days" "+%F w%V %a"; done`
    /// (GNU date, C locale), checked at the year's edges and a few days
    /// between.
    #[test]
    fn year_generation_matches_date() {
        let text = generate_year("", 2026);
        let lines: Vec<&str> = text.lines().collect();
        assert_eq!(lines.len(), 365);
        assert_eq!(lines[0], "2026-01-01 w01 Thu");
        assert_eq!(lines[3], "2026-01-04 w01 Sun");
        assert_eq!(lines[4], "2026-01-05 w02 Mon");
        assert_eq!(lines[297], "2026-10-25 w43 Sun");
        assert_eq!(lines[364], "2026-12-31 w53 Thu");
        let y27 = generate_year("", 2027);
        assert!(y27.starts_with(
            "2027-01-01 w53 Fri\n2027-01-02 w53 Sat\n2027-01-03 w53 Sun\n2027-01-04 w01 Mon\n"
        ));
        let y28 = generate_year("", 2028);
        assert_eq!(y28.lines().count(), 366);
        assert!(y28.contains("\n2028-02-29 w09 Tue\n"));
        assert!(y28.ends_with("2028-12-31 w52 Sun\n"));
        // Existing lines stay as written.
        let kept = generate_year("2026-10-25 w43 Sun 10-12 lecture @B1, dentist\n", 2026);
        assert!(
            kept.contains("\n2026-10-25 w43 Sun 10-12 lecture @B1, dentist\n2026-10-26 w44 Mon\n")
        );
        assert_eq!(kept.lines().count(), 365);
    }

    #[test]
    fn days_items_and_edits() {
        let text = "My calendar\r\n2026-10-25 w43 Sun 10-12 lecture @B1 +bio #exam, 14:30 dentist\r\n2026-10-27 w44 Tue\r\n";
        let ds = days(text, d("2026-10-25"), d("2026-10-27"), true);
        assert_eq!(ds.len(), 3);
        assert_eq!(ds[0].items.len(), 2);
        let first = &ds[0].items[0];
        assert_eq!(
            (first.start.as_deref(), first.end.as_deref()),
            (Some("10:00"), Some("12:00"))
        );
        assert_eq!(first.place.as_deref(), Some("B1"));
        assert_eq!(first.projects, ["bio"]);
        assert_eq!(first.tags, ["exam"]);
        assert_eq!(ds[0].items[1].start.as_deref(), Some("14:30"));
        assert_eq!(ds[0].line, 1);
        assert_eq!(ds[1].line, 2);
        assert!(ds[1].items.is_empty());
        assert_eq!(ds[0].hijri.as_deref(), Some("1448-05-14"));
        let added = add(text, d("2026-10-27"), "exam");
        assert!(added.contains("2026-10-27 w44 Tue exam\r\n"));
        let added = add(&added, d("2026-10-27"), "party");
        assert!(added.contains("2026-10-27 w44 Tue exam, party\r\n"));
        let added = add(&added, d("2026-10-26"), "gym");
        assert!(added.contains("dentist\r\n2026-10-26 w44 Mon gym\r\n2026-10-27"));
        let added = add(&added, d("2026-12-01"), "end");
        assert!(added.ends_with("2026-12-01 w49 Tue end\r\n"));
        let messy =
            "\u{FEFF}2026-10-27 w44 Tue b\n2026-10-25 w43 Sun a\nnote\n2026-10-27 w44 Tue c\n";
        assert_eq!(
            sort_merge(messy),
            "\u{FEFF}note\n2026-10-25 w43 Sun a\n2026-10-27 w44 Tue b, c\n"
        );
        let spans = calendar_spans(text, "2026-10-25");
        let kinds: Vec<&str> = spans.iter().map(|s| s.kind.as_str()).collect();
        assert!(
            kinds.starts_with(&[
                "weekend", "today", "week", "time", "place", "project", "tag", "time"
            ]),
            "{kinds:?}"
        );
        assert!(kinds.contains(&"date"));
    }

    #[test]
    #[ignore = "timing: run with --release -- --ignored"]
    fn ten_years_open_on_today() {
        let mut text = String::new();
        for y in 2020..2030 {
            text = generate_year(&text, y);
        }
        let text = text.replace(" Mon\n", " Mon 09:00-10:00 lecture @hall +course #week\n");
        let start = std::time::Instant::now();
        let today = d("2026-10-25");
        let week = days(
            &text,
            today - Duration::days(3),
            today + Duration::days(31),
            true,
        );
        let spans = calendar_spans(&text, "2026-10-25");
        let ms = start.elapsed().as_secs_f64() * 1000.0;
        eprintln!("calendar.txt 10 years, today's month: {ms:.1} ms");
        assert_eq!(week.len(), 35);
        assert!(spans.len() > 3650);
        assert!(ms < 300.0, "{ms} ms");
    }
}
