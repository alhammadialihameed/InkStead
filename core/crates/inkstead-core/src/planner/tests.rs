// SPDX-License-Identifier: GPL-3.0-or-later

use std::collections::HashMap;

use super::*;
use crate::{Library, NotebookId, OpenOptions};

fn spec(from: &str, to: &str) -> PlannerSpec {
    PlannerSpec {
        title: "Planner 2027".into(),
        from: from.into(),
        to: to.into(),
        ..PlannerSpec::default()
    }
}

#[test]
fn days_and_weeks() {
    for n in -800_000..800_000i64 {
        let (y, m, d) = Day(n).ymd();
        assert_eq!(Day::from_ymd(y, m, d), Day(n));
    }
    assert_eq!(Day::from_ymd(1970, 1, 1), Day(0));
    assert_eq!(Day::from_ymd(2027, 3, 15).weekday(), 0);
    assert_eq!(Day::from_ymd(2027, 3, 15).week_key(0), "2027-W11");
    // 1 January 2027 is a Friday, in the last ISO week of 2026.
    assert_eq!(Day::from_ymd(2027, 1, 1).week_key(0), "2026-W53");
    // A Sunday start: the week of Sunday 14 March holds Wednesday 17.
    assert_eq!(Day::from_ymd(2027, 3, 14).week_key(6), "2027-W11");
    for ws in [0, 5, 6] {
        for n in 0..800 {
            let day = Day::from_ymd(2026, 6, 1).add(n);
            let key = day.week_key(ws);
            assert_eq!(
                PlanDate::parse(&key, ws),
                Some(PlanDate::Week(day.week_start(ws)))
            );
        }
    }
    assert_eq!(PlanDate::parse("2027", 0), Some(PlanDate::Year(2027)));
    assert_eq!(
        PlanDate::parse("2027-03", 0),
        Some(PlanDate::Month(2027, 3))
    );
    assert_eq!(PlanDate::parse("2027-02-30", 0), None);
}

#[test]
fn a_year_has_its_pages_in_order() {
    let dates = spec("2027", "2027").page_dates().unwrap();
    assert_eq!(dates.len(), 1 + 12 + 53 + 365);
    assert_eq!(&dates[..4], ["2027", "2027-01", "2026-W53", "2027-01-01"]);
    assert_eq!(dates.last().unwrap(), "2027-12-31");
    let only_months = PlannerSpec {
        pages: vec!["month".into()],
        ..spec("2027-03", "2027-05")
    };
    assert_eq!(
        only_months.page_dates().unwrap(),
        ["2027-03", "2027-04", "2027-05"]
    );
    assert!(spec("2027", "2026").page_dates().is_err());
    assert!(spec("2027", "2031").page_dates().is_err());
    assert!(spec("someday", "2027").page_dates().is_err());
}

#[test]
fn hijri_dates_follow_icu_for_2027() {
    let from = Day::from_ymd(2027, 1, 1);
    let mut prev = from.add(-1).hijri().unwrap();
    for n in 0..365 {
        let day = from.add(n);
        let (y, m, d) = day.ymd();
        let iso = icu_calendar::Date::try_new_iso(y, m as u8, d as u8).unwrap();
        let h = iso.to_calendar(icu_calendar::cal::Hijri::new_umm_al_qura());
        let want = (
            h.year().extended_year(),
            u32::from(h.month().ordinal),
            u32::from(h.day_of_month().0),
        );
        let got = day.hijri().unwrap();
        assert_eq!(got, want, "{}", day.key());
        // Days run on: the next day, or the first of the next month.
        let next_month = if prev.1 == 12 {
            (prev.0 + 1, 1)
        } else {
            (prev.0, prev.1 + 1)
        };
        assert!(
            (got.0, got.1, got.2) == (prev.0, prev.1, prev.2 + 1)
                || (got.0, got.1, got.2) == (next_month.0, next_month.1, 1),
            "{} after {prev:?}: {got:?}",
            day.key()
        );
        assert!(prev.2 <= 30);
        prev = got;
    }
    // Ramadan 1448 starts in February 2027 by Umm al-Qura.
    let ramadan = (0..60)
        .map(|n| Day::from_ymd(2027, 1, 15).add(n))
        .find(|d| d.hijri().is_some_and(|h| h.1 == 9 && h.2 == 1))
        .unwrap();
    assert_eq!(ramadan.ymd().1, 2, "{}", ramadan.key());
}

fn planner(spec: &PlannerSpec) -> (tempfile::TempDir, std::sync::Arc<Library>, Notebook) {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open_shared(dir.path(), OpenOptions::default()).unwrap();
    let item = lib.create_planner("", spec).unwrap();
    let book = lib
        .open_notebook(&NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap())
        .unwrap();
    (dir, lib, book)
}

/// Every hotspot opens a page of this notebook, and a hotspot over a day
/// box opens that day's page.
fn check_links(book: &Notebook) -> usize {
    let dates: HashMap<String, String> = book
        .page_summaries()
        .into_iter()
        .filter_map(|p| Some((p.id.to_string(), p.planner_date?)))
        .collect();
    let mut links = 0;
    for page in book.pages() {
        let art = book.template_art(&page.id).unwrap();
        assert!(!art.paths.is_empty() && !art.texts.is_empty());
        for h in &art.hotspots {
            let target = dates
                .get(&h.page_id)
                .expect("a hotspot opens a page of the planner");
            links += 1;
            for s in &art.slots {
                let inside = h.rect[0] >= s.rect[0] - 0.01
                    && h.rect[1] >= s.rect[1] - 20.01
                    && h.rect[0] + h.rect[2] <= s.rect[0] + s.rect[2] + 0.01
                    && h.rect[1] + h.rect[3] <= s.rect[1] + s.rect[3] + 0.01;
                if inside && target.len() == 10 {
                    assert_eq!(target, &s.date);
                }
            }
        }
    }
    links
}

#[test]
fn a_quarter_links_up_and_down() {
    let (_dir, _lib, book) = planner(&spec("2027-01", "2027-03"));
    let pages = book.page_summaries();
    let dates = spec("2027-01", "2027-03").page_dates().unwrap();
    assert_eq!(pages.len(), dates.len());
    let got: Vec<String> = pages
        .iter()
        .map(|p| p.planner_date.clone().unwrap())
        .collect();
    assert_eq!(got, dates);
    assert!(check_links(&book) > 500);

    let day = book.planner_page("2027-03-15").unwrap();
    let summary = book.page_summary(&PageId::parse(&day).unwrap()).unwrap();
    assert_eq!(summary.planner_date.as_deref(), Some("2027-03-15"));
    assert_eq!(summary.template, "blank");
    // The March page links each day box to its day page.
    let march = PageId::parse(&book.planner_page("2027-03").unwrap()).unwrap();
    let art = book.template_art(&march).unwrap();
    let slot = art.slots.iter().find(|s| s.date == "2027-03-15").unwrap();
    let hit = art.hotspots.iter().find(|h| h.rect == slot.rect).unwrap();
    assert_eq!(hit.page_id, day);
    // Outside the planner: nothing; a week opens its own page.
    assert_eq!(book.planner_page("2028-01-01"), None);
    assert!(book.planner_page("2027-W11").is_some());
    assert_eq!(book.planner_spec().unwrap().from, "2027-01");
}

#[test]
fn month_only_planners_fall_back_to_the_month() {
    let spec = PlannerSpec {
        pages: vec!["month".into()],
        locale: "ar".into(),
        hijri: true,
        week_start: "saturday".into(),
        ..spec("2027-01", "2027-02")
    };
    let (_dir, _lib, book) = planner(&spec);
    assert_eq!(book.page_summaries().len(), 2);
    let feb = book.planner_page("2027-02").unwrap();
    assert_eq!(book.planner_page("2027-02-11").unwrap(), feb);
    let art = book.template_art(&PageId::parse(&feb).unwrap()).unwrap();
    assert!(art.texts.iter().all(|t| t.rtl));
    assert!(art.texts.iter().any(|t| t.text.contains("شباط")));
    assert!(art.texts.iter().any(|t| t.text.contains("رمضان")));
    // Saturday is the first column, on the right.
    let sat = art.texts.iter().find(|t| t.text == "السبت").unwrap();
    let fri = art.texts.iter().find(|t| t.text == "الجمعة").unwrap();
    assert!(sat.x > fri.x);
    check_links(&book);
    // The PDF export draws the computed template.
    let pdf = book
        .pdf_bytes(&crate::pdf::notebook::PdfOptions::default())
        .unwrap();
    assert!(pdf.starts_with(b"%PDF"));
}

#[test]
#[ignore = "release timing: cargo test --release -- --ignored planner"]
fn a_year_planner_builds_fast() {
    let started = std::time::Instant::now();
    let (_dir, _lib, book) = planner(&PlannerSpec {
        hijri: true,
        ..spec("2027", "2027")
    });
    let built = started.elapsed();
    assert_eq!(book.page_summaries().len(), 431);
    eprintln!("431 planner pages in {built:?}");
    assert!(built.as_secs_f64() < 5.0, "{built:?}");
    let started = std::time::Instant::now();
    let links = check_links(&book);
    eprintln!("{links} hotspots checked in {:?}", started.elapsed());
}

#[test]
fn a_school_year_shows_only_its_months() {
    // October 2026 to September 2027: 2026 has no January to September.
    let (_dir, _lib, book) = planner(&spec("2026-10", "2027-09"));
    check_links(&book);
    let art_of = |date: &str| {
        let id = book.planner_page(date).unwrap();
        (
            id.clone(),
            book.template_art(&PageId::parse(&id).unwrap()).unwrap(),
        )
    };
    let has = |art: &TemplateArt, text: &str| art.texts.iter().any(|t| t.text == text);

    let (year_id, year) = art_of("2026");
    for m in 1..=9 {
        assert!(
            !has(&year, names::month("en", m)),
            "month {m} on the 2026 page"
        );
        assert!(!has(&year, &names::month_tab("en", m)), "tab {m} on 2026");
    }
    for m in 10..=12 {
        assert!(has(&year, names::month("en", m)));
        assert!(has(&year, &names::month_tab("en", m)));
    }
    // Only the year tab leads back to the page itself (before, every
    // uncovered month did), and the month names open their months.
    assert_eq!(
        year.hotspots
            .iter()
            .filter(|h| h.page_id == year_id)
            .count(),
        1
    );
    let october = book.planner_page("2026-10").unwrap();
    assert!(year.hotspots.iter().any(|h| h.page_id == october));
    // The first month sits in the first cell of the grid.
    let oct = year
        .texts
        .iter()
        .find(|t| t.text == names::month("en", 10))
        .unwrap();
    assert!(oct.y < 200.0, "{oct:?}");

    // A 2027 page has tabs for January to September only.
    let (_, march) = art_of("2027-03");
    for m in 1..=9 {
        assert!(has(&march, &names::month_tab("en", m)));
    }
    for m in 10..=12 {
        assert!(!has(&march, &names::month_tab("en", m)), "tab {m} on 2027");
    }
    // A calendar year still has all twelve.
    let (_dir2, _lib2, full) = planner(&spec("2027-01", "2027-01"));
    let id = full.planner_page("2027").unwrap();
    let art = full.template_art(&PageId::parse(&id).unwrap()).unwrap();
    assert!(has(&art, &names::month_tab("en", 1)));
    assert!(!has(&art, &names::month_tab("en", 2)));
}
