// SPDX-License-Identifier: GPL-3.0-or-later

//! Planners (PAG-22, LRN-15): a notebook generated from a [`PlannerSpec`],
//! with a page per year, month, week and day. Each page carries its
//! `plannerDate` (`2027`, `2027-03`, `2027-W11` or `2027-03-15`) and draws
//! a template computed here ([`Notebook::template_art`]): grids, headings,
//! edge tabs and the tap targets that link the pages. The links are never
//! stored; they follow from the dates, so they survive any page move.
//!
//! Weeks are ISO weeks, labeled by the ISO week of the week's fourth day,
//! so a week that starts on Sunday or Saturday still gets one stable key.
//! Hijri dates (Umm al-Qura) come from ICU.

mod layout;
pub mod names;

use std::collections::HashMap;
use std::sync::Arc;

use icu_calendar::Date;
use icu_calendar::cal::Hijri;
use serde_json::{Value, json};
use yrs::{Map, Out, Transact};

use crate::assets::art::TemplateArt;
use crate::book::PageEntry;
use crate::crdt::origin;
use crate::doc::notebook::{Notebook, insert_page};
use crate::doc::page::Page;
use crate::edit::PageEditor;
use crate::error::{Error, Result};
use crate::ids::PageId;
use crate::ink::{Orientation, PaperSize};
use crate::library::Library;

/// The most days one planner covers.
pub const MAX_DAYS: i64 = 3 * 366;

/// What the planner builder asks for.
#[derive(Clone, Debug, PartialEq)]
pub struct PlannerSpec {
    pub title: String,
    /// First and last day: `2027`, `2027-03` or `2027-03-15`.
    pub from: String,
    pub to: String,
    /// Page kinds to make: any of `year`, `month`, `week`, `day`.
    pub pages: Vec<String>,
    /// `monday`, `sunday` or `saturday`.
    pub week_start: String,
    /// `en`, `nl` or `ar` (other tags fall back to English).
    pub locale: String,
    /// Hijri dates next to the Gregorian ones.
    pub hijri: bool,
    /// `classic`, `warm` or `mono`.
    pub style: String,
    /// `A4`, `A5` or `Letter`.
    pub paper: String,
    /// Week pages: `rows` (seven bands) or `columns` (two columns).
    pub week_layout: String,
}

impl Default for PlannerSpec {
    fn default() -> Self {
        PlannerSpec {
            title: "Planner".into(),
            from: String::new(),
            to: String::new(),
            pages: ["year", "month", "week", "day"].map(String::from).to_vec(),
            week_start: "monday".into(),
            locale: "en".into(),
            hijri: false,
            style: "classic".into(),
            paper: "A4".into(),
            week_layout: "rows".into(),
        }
    }
}

impl PlannerSpec {
    fn to_json(&self) -> Value {
        json!({
            "from": self.from, "to": self.to, "pages": self.pages,
            "weekStart": self.week_start, "locale": self.locale, "hijri": self.hijri,
            "style": self.style, "paper": self.paper, "weekLayout": self.week_layout,
        })
    }

    fn from_json(v: &Value) -> PlannerSpec {
        let s = |k: &str, d: &str| v.get(k).and_then(Value::as_str).unwrap_or(d).to_owned();
        let d = PlannerSpec::default();
        PlannerSpec {
            title: String::new(),
            from: s("from", ""),
            to: s("to", ""),
            pages: v
                .get("pages")
                .and_then(Value::as_array)
                .map(|a| {
                    a.iter()
                        .filter_map(Value::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or(d.pages),
            week_start: s("weekStart", &d.week_start),
            locale: s("locale", &d.locale),
            hijri: v.get("hijri").and_then(Value::as_bool).unwrap_or(false),
            style: s("style", &d.style),
            paper: s("paper", &d.paper),
            week_layout: s("weekLayout", &d.week_layout),
        }
    }

    /// 0 for Monday to 6 for Sunday.
    pub(crate) fn week_start_day(&self) -> u32 {
        match self.week_start.to_ascii_lowercase().as_str() {
            "sunday" => 6,
            "saturday" => 5,
            _ => 0,
        }
    }

    fn wants(&self, kind: &str) -> bool {
        self.pages.iter().any(|p| p.eq_ignore_ascii_case(kind))
    }

    pub(crate) fn range(&self) -> Result<(Day, Day)> {
        let from = Day::parse_bound(&self.from, false)?;
        let to = Day::parse_bound(&self.to, true)?;
        if to.0 < from.0 || to.0 - from.0 >= MAX_DAYS {
            return Err(Error::InvalidArgument(format!(
                "a planner runs from 1 to {MAX_DAYS} days ({} to {})",
                self.from, self.to
            )));
        }
        Ok((from, to))
    }

    /// The `plannerDate` of every page, in page order.
    pub fn page_dates(&self) -> Result<Vec<String>> {
        let (from, to) = self.range()?;
        if !["year", "month", "week", "day"]
            .iter()
            .any(|k| self.wants(k))
        {
            return Err(Error::InvalidArgument(
                "a planner needs at least one page kind".into(),
            ));
        }
        let ws = self.week_start_day();
        let mut out = Vec::new();
        let (mut year, mut month, mut week) = (None, None, None);
        for n in from.0..=to.0 {
            let day = Day(n);
            let (y, m, _) = day.ymd();
            if self.wants("year") && year != Some(y) {
                out.push(format!("{y:04}"));
            }
            year = Some(y);
            if self.wants("month") && month != Some((y, m)) {
                out.push(format!("{y:04}-{m:02}"));
            }
            month = Some((y, m));
            let wk = day.week_key(ws);
            if self.wants("week") && week.as_ref() != Some(&wk) {
                out.push(wk.clone());
            }
            week = Some(wk);
            if self.wants("day") {
                out.push(day.key());
            }
        }
        Ok(out)
    }
}

/// A day, counted from 1970-01-01.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub(crate) struct Day(pub i64);

impl Day {
    pub fn from_ymd(y: i32, m: u32, d: u32) -> Day {
        // Days from the civil calendar, after Howard Hinnant.
        let y = i64::from(y) - i64::from(m <= 2);
        let era = y.div_euclid(400);
        let yoe = y - era * 400;
        let mp = (i64::from(m) + 9) % 12;
        let doy = (153 * mp + 2) / 5 + i64::from(d) - 1;
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
        Day(era * 146_097 + doe - 719_468)
    }

    pub fn ymd(self) -> (i32, u32, u32) {
        let z = self.0 + 719_468;
        let era = z.div_euclid(146_097);
        let doe = z - era * 146_097;
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
        let mp = (5 * doy + 2) / 153;
        let d = (doy - (153 * mp + 2) / 5 + 1) as u32;
        let m = if mp < 10 { mp + 3 } else { mp - 9 } as u32;
        let y = yoe + era * 400 + i64::from(m <= 2);
        (y as i32, m, d)
    }

    /// 0 for Monday to 6 for Sunday.
    pub fn weekday(self) -> u32 {
        (self.0 + 3).rem_euclid(7) as u32
    }

    pub fn add(self, n: i64) -> Day {
        Day(self.0 + n)
    }

    pub fn key(self) -> String {
        let (y, m, d) = self.ymd();
        format!("{y:04}-{m:02}-{d:02}")
    }

    pub fn days_in_month(y: i32, m: u32) -> u32 {
        let next = if m == 12 {
            Day::from_ymd(y + 1, 1, 1)
        } else {
            Day::from_ymd(y, m + 1, 1)
        };
        (next.0 - Day::from_ymd(y, m, 1).0) as u32
    }

    /// The first day of the week (by `ws`) that holds this day.
    pub fn week_start(self, ws: u32) -> Day {
        self.add(-i64::from((self.weekday() + 7 - ws) % 7))
    }

    fn iso(self) -> Option<Date<icu_calendar::Iso>> {
        let (y, m, d) = self.ymd();
        Date::try_new_iso(y, m as u8, d as u8).ok()
    }

    /// The ISO week `(year, number)` of this day.
    pub fn iso_week(self) -> (i32, u32) {
        self.iso()
            .map(|d| {
                let w = d.week_of_year();
                (w.iso_year, u32::from(w.week_number))
            })
            .unwrap_or((self.ymd().0, 1))
    }

    /// `YYYY-Www` of the week (by `ws`) that holds this day.
    pub fn week_key(self, ws: u32) -> String {
        let (y, w) = self.week_start(ws).add(3).iso_week();
        format!("{y:04}-W{w:02}")
    }

    /// The Umm al-Qura date `(year, month, day)`.
    pub fn hijri(self) -> Option<(i32, u32, u32)> {
        let h = self.iso()?.to_calendar(Hijri::new_umm_al_qura());
        Some((
            h.year().extended_year(),
            u32::from(h.month().ordinal),
            u32::from(h.day_of_month().0),
        ))
    }

    fn parse(s: &str) -> Option<Day> {
        let mut it = s.trim().split('-');
        let y: i32 = it.next()?.parse().ok()?;
        let m: u32 = it.next()?.parse().ok()?;
        let d: u32 = it.next()?.parse().ok()?;
        if it.next().is_some() || !(1..=12).contains(&m) || d < 1 || d > Day::days_in_month(y, m) {
            return None;
        }
        Some(Day::from_ymd(y, m, d))
    }

    /// `2027`, `2027-03` or `2027-03-15`; a year or month bound means its
    /// first day (`end` false) or last day (`end` true).
    fn parse_bound(s: &str, end: bool) -> Result<Day> {
        let bad =
            || Error::InvalidArgument(format!("{s:?} is not a date (2027, 2027-03 or 2027-03-15)"));
        let parts: Vec<&str> = s.trim().split('-').collect();
        let y: i32 = parts
            .first()
            .and_then(|p| p.parse().ok())
            .filter(|y| (1900..=2200).contains(y))
            .ok_or_else(bad)?;
        match parts.len() {
            1 => Ok(if end {
                Day::from_ymd(y, 12, 31)
            } else {
                Day::from_ymd(y, 1, 1)
            }),
            2 => {
                let m: u32 = parts[1]
                    .parse()
                    .ok()
                    .filter(|m| (1..=12).contains(m))
                    .ok_or_else(bad)?;
                Ok(if end {
                    Day::from_ymd(y, m, Day::days_in_month(y, m))
                } else {
                    Day::from_ymd(y, m, 1)
                })
            }
            _ => Day::parse(s).ok_or_else(bad),
        }
    }
}

/// A parsed `plannerDate`.
#[derive(Clone, Debug, PartialEq)]
pub(crate) enum PlanDate {
    Year(i32),
    Month(i32, u32),
    /// The first day of the week.
    Week(Day),
    Day(Day),
}

impl PlanDate {
    pub fn parse(key: &str, ws: u32) -> Option<PlanDate> {
        let key = key.trim();
        if let Some((y, w)) = key.split_once("-W") {
            let y: i32 = y.parse().ok()?;
            let w: i64 = w.parse().ok()?;
            let jan4 = Day::from_ymd(y, 1, 4);
            let monday = jan4.add(-i64::from(jan4.weekday()) + 7 * (w - 1));
            let mut k = i64::from(ws);
            if k > 3 {
                k -= 7;
            }
            return Some(PlanDate::Week(monday.add(k)));
        }
        let parts: Vec<&str> = key.split('-').collect();
        match parts.len() {
            1 => key.parse().ok().map(PlanDate::Year),
            2 => {
                let m: u32 = parts[1].parse().ok()?;
                let y: i32 = parts[0].parse().ok()?;
                (1..=12).contains(&m).then_some(PlanDate::Month(y, m))
            }
            3 => Day::parse(key).map(PlanDate::Day),
            _ => None,
        }
    }
}

/// The pages of a planner by `plannerDate`, with the spec.
pub(crate) struct Plan {
    pub spec: PlannerSpec,
    pub pages: HashMap<String, String>,
    /// Page dates in page order, for previous and next.
    pub order: Vec<String>,
}

impl Plan {
    pub fn page(&self, key: &str) -> Option<&str> {
        self.pages.get(key).map(String::as_str)
    }

    /// The most detailed page that holds a day: day, week, month, year.
    pub fn page_for_day(&self, day: Day) -> Option<&str> {
        let (y, m, _) = day.ymd();
        self.page(&day.key())
            .or_else(|| self.page(&day.week_key(self.spec.week_start_day())))
            .or_else(|| self.page(&format!("{y:04}-{m:02}")))
            .or_else(|| self.page(&format!("{y:04}")))
    }

    /// The planner's first and last day, if its spec reads.
    pub fn range(&self) -> Option<(Day, Day)> {
        self.spec.range().ok()
    }

    /// The days of month `m` of year `y` that the planner covers, as
    /// `(first, last)`; `None` when the month lies outside it. A planner
    /// that starts in October has no January to September of that year.
    pub fn month_span(&self, y: i32, m: u32) -> Option<(Day, Day)> {
        let first = Day::from_ymd(y, m, 1);
        let last = first.add(i64::from(Day::days_in_month(y, m)) - 1);
        match self.range() {
            Some((from, to)) if first > to || last < from => None,
            Some((from, to)) => Some((first.max(from), last.min(to))),
            None => Some((first, last)),
        }
    }

    /// The months of year `y` the planner covers, from 1 to 12.
    pub fn months_of(&self, y: i32) -> Vec<u32> {
        (1..=12)
            .filter(|m| self.month_span(y, *m).is_some())
            .collect()
    }

    /// The page `by` steps away among pages of the same kind.
    pub fn step(&self, key: &str, by: i64) -> Option<&str> {
        let kind = |k: &str| match PlanDate::parse(k, 0) {
            Some(PlanDate::Year(_)) => 0,
            Some(PlanDate::Month(..)) => 1,
            Some(PlanDate::Week(_)) => 2,
            _ => 3,
        };
        let want = kind(key);
        let same: Vec<&String> = self.order.iter().filter(|k| kind(k) == want).collect();
        let at = same.iter().position(|k| *k == key)? as i64 + by;
        if at < 0 {
            return None;
        }
        same.get(at as usize).and_then(|k| self.page(k))
    }
}

impl Notebook {
    /// The planner spec of this notebook, if it is a planner.
    pub fn planner_spec(&self) -> Option<PlannerSpec> {
        self.to_book()
            .extra
            .get("planner")
            .map(PlannerSpec::from_json)
    }

    pub(crate) fn plan(&self) -> Option<Plan> {
        let book = self.to_book();
        let spec = PlannerSpec::from_json(book.extra.get("planner")?);
        let mut live: Vec<&PageEntry> = book
            .pages
            .iter()
            .filter(|p| p.deleted_at.is_none())
            .collect();
        live.sort_by(|a, b| a.order.cmp(&b.order));
        let mut pages = HashMap::new();
        let mut order = Vec::new();
        for p in live {
            if let Some(date) = p.extra.get("plannerDate").and_then(Value::as_str) {
                pages
                    .entry(date.to_owned())
                    .or_insert_with(|| p.id.to_string());
                order.push(date.to_owned());
            }
        }
        Some(Plan { spec, pages, order })
    }

    /// The page for a date (`2027-03-15`, or a week, month or year key):
    /// its own page, or the most detailed page that holds it.
    pub fn planner_page(&self, date: &str) -> Option<String> {
        let plan = self.plan()?;
        if let Some(id) = plan.page(date.trim()) {
            return Some(id.to_owned());
        }
        match PlanDate::parse(date, plan.spec.week_start_day())? {
            PlanDate::Day(d) => plan.page_for_day(d).map(str::to_owned),
            PlanDate::Week(d) => {
                let (y, m, _) = d.ymd();
                plan.page(&format!("{y:04}-{m:02}"))
                    .or_else(|| plan.page(&format!("{y:04}")))
                    .map(str::to_owned)
            }
            PlanDate::Month(y, _) => plan.page(&format!("{y:04}")).map(str::to_owned),
            PlanDate::Year(_) => None,
        }
    }

    /// The computed template of a page (planner pages); `None` for pages
    /// that draw a built-in template by name.
    pub fn template_art(&self, page: &PageId) -> Option<TemplateArt> {
        let plan = self.plan()?;
        let key = self
            .pages()
            .into_iter()
            .find(|p| &p.id == page)?
            .extra
            .get("plannerDate")?
            .as_str()?
            .to_owned();
        let summary = self.page_summary(page).ok()?;
        layout::art(&plan, &key, summary.width, summary.height)
    }

    /// Fills a new notebook (one empty page) with the planner's pages.
    fn build_planner(&self, spec: &PlannerSpec, dates: &[String]) -> Result<()> {
        let size = PaperSize::from_name(&spec.paper).unwrap_or(PaperSize::A4);
        let (width, height) = size.dimensions(Orientation::Portrait);
        let first = self
            .pages()
            .into_iter()
            .next()
            .ok_or_else(|| Error::NotFound("the first page of the new planner".into()))?;
        {
            let editor = self.open_editor(&first.id)?;
            let mut ed = editor.lock().unwrap_or_else(|e| e.into_inner());
            ed.page().set_size(Some(width), Some(height));
            ed.set_template("blank");
            ed.save()?;
        }
        let rtl = names::lang(&spec.locale) == "ar";
        let mut entries = Vec::with_capacity(dates.len());
        let mut last = first.order.clone();
        for date in dates.iter().skip(1) {
            let id = PageId::generate();
            let page = Page::create(
                Arc::clone(&self.log),
                id.clone(),
                self.page_file(&id),
                Some(width),
                Some(height),
            )?;
            PageEditor::new(page, "blank", rtl).save()?;
            let order = crate::order::key_after(Some(&last))
                .map_err(|e| Error::InvalidArgument(e.to_string()))?;
            last = order.clone();
            let mut extra = serde_json::Map::new();
            extra.insert("plannerDate".into(), json!(date));
            entries.push(PageEntry {
                id,
                order,
                size: size.as_str().to_owned(),
                orientation: Orientation::Portrait,
                template: Some("blank".into()),
                bookmark: None,
                deleted_at: None,
                extra,
            });
        }
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            if let Some(Out::YMap(m)) = self.pages.get(&txn, first.id.as_str()) {
                m.insert(&mut txn, "size", crate::doc::any_string(size.as_str()));
                m.insert(&mut txn, "template", crate::doc::any_string("blank"));
                if let Some(date) = dates.first() {
                    m.insert(&mut txn, "plannerDate", crate::doc::any_string(date));
                }
            }
            for e in &entries {
                insert_page(&self.pages, &mut txn, e);
            }
            self.meta.insert(
                &mut txn,
                "planner",
                crate::util::json_to_any(&spec.to_json()),
            );
        }
        self.save()
    }
}

impl Library {
    /// Creates a planner notebook in `parent` (PAG-22).
    pub fn create_planner(&self, parent: &str, spec: &PlannerSpec) -> Result<crate::LibraryItem> {
        let dates = spec.page_dates()?;
        let title = if spec.title.trim().is_empty() {
            "Planner"
        } else {
            spec.title.as_str()
        };
        let item = self.create_notebook_in(parent, title)?;
        let id = item
            .notebook_id
            .as_deref()
            .and_then(|i| crate::NotebookId::parse(i).ok())
            .ok_or_else(|| Error::NotFound(format!("notebook {}", item.path)))?;
        let book = self.open_notebook_shared(&id)?;
        book.lock()
            .unwrap_or_else(|e| e.into_inner())
            .build_planner(spec, &dates)?;
        self.item(&item.path)
    }
}

#[cfg(test)]
mod tests;
