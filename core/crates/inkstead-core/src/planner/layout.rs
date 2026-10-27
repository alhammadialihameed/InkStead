// SPDX-License-Identifier: GPL-3.0-or-later

//! The computed templates of planner pages. Everything is laid out left
//! to right and mirrored at the end for Arabic, so grids, tabs and arrows
//! follow the reading direction.

use super::{Day, Plan, PlanDate, names};
use crate::assets::art::{ArtPath, ArtText, DaySlot, Hotspot, TemplateArt};

const MARGIN: f64 = 36.0;
const TAB_W: f64 = 26.0;
const LINE: &str = "#C9CED6FF";
const FAINT: &str = "#E3E6EBFF";

struct Pen<'a> {
    art: TemplateArt,
    plan: &'a Plan,
    accent: &'static str,
    tint: &'static str,
    locale: &'a str,
}

impl Pen<'_> {
    fn path(&mut self, pts: &[(f64, f64)], color: &str, fill: bool) {
        self.art.paths.push(ArtPath {
            outline: pts.iter().flat_map(|p| [p.0 as f32, p.1 as f32]).collect(),
            color: color.to_owned(),
            fill,
        });
    }

    fn rule(&mut self, x0: f64, y0: f64, x1: f64, y1: f64, color: &str) {
        self.path(&[(x0, y0), (x1, y1)], color, false);
    }

    fn frame(&mut self, x: f64, y: f64, w: f64, h: f64, color: &str) {
        self.path(
            &[(x, y), (x + w, y), (x + w, y + h), (x, y + h), (x, y)],
            color,
            false,
        );
    }

    fn fill(&mut self, x: f64, y: f64, w: f64, h: f64, color: &str) {
        self.path(
            &[(x, y), (x + w, y), (x + w, y + h), (x, y + h)],
            color,
            true,
        );
    }

    fn text(
        &mut self,
        x: f64,
        y: f64,
        size: f64,
        text: impl Into<String>,
        weight: u16,
        align: &str,
    ) {
        self.art.texts.push(ArtText {
            x,
            y,
            size,
            text: text.into(),
            weight,
            align: align.to_owned(),
            rtl: false,
        });
    }

    fn link(&mut self, rect: [f64; 4], page: Option<&str>) {
        if let Some(page) = page {
            self.art.hotspots.push(Hotspot {
                rect,
                page_id: page.to_owned(),
            });
        }
    }

    fn slot(&mut self, day: Day, rect: [f64; 4]) {
        self.art.slots.push(DaySlot {
            date: day.key(),
            rect,
        });
    }

    fn hijri_day(&self, day: Day) -> Option<String> {
        if !self.plan.spec.hijri {
            return None;
        }
        day.hijri().map(|(_, _, d)| d.to_string())
    }

    fn hijri_full(&self, day: Day) -> Option<String> {
        if !self.plan.spec.hijri {
            return None;
        }
        let (y, m, d) = day.hijri()?;
        Some(format!(
            "{d} {} {y} {}",
            names::hijri_month(self.locale, m),
            names::hijri_era(self.locale)
        ))
    }

    /// The page of a month, or the most detailed page that holds its first
    /// covered day; `None` for a month outside the planner.
    fn month_page(&self, y: i32, m: u32) -> Option<&str> {
        let (first, _) = self.plan.month_span(y, m)?;
        self.plan
            .page(&format!("{y:04}-{m:02}"))
            .or_else(|| self.plan.page_for_day(first))
    }

    /// The page header: a title (linked to `up`), a subtitle and arrows to
    /// the previous and next page of the same kind.
    fn header(&mut self, key: &str, x0: f64, x1: f64, title: &str, sub: &str, up: Option<&str>) {
        self.text(x0, MARGIN + 22.0, 22.0, title, 700, "start");
        let w = (title.chars().count() as f64 * 12.0).min(x1 - x0 - 60.0);
        self.link([x0, MARGIN, w, 28.0], up);
        self.text(x0, MARGIN + 40.0, 10.0, sub, 400, "start");
        let prev = self.plan.step(key, -1).map(str::to_owned);
        let next = self.plan.step(key, 1).map(str::to_owned);
        if prev.is_some() {
            self.text(x1 - 34.0, MARGIN + 20.0, 16.0, "<", 600, "center");
            self.link([x1 - 46.0, MARGIN, 24.0, 28.0], prev.as_deref());
        }
        if next.is_some() {
            self.text(x1 - 10.0, MARGIN + 20.0, 16.0, ">", 600, "center");
            self.link([x1 - 22.0, MARGIN, 24.0, 28.0], next.as_deref());
        }
        self.rule(x0, MARGIN + 50.0, x1, MARGIN + 50.0, self.accent);
    }

    /// Edge tabs on the outer edge: the year and the months of it that the
    /// planner covers (all twelve for a calendar year), at the size of
    /// thirteen tabs.
    fn tabs(&mut self, year: i32, active: Option<u32>, w: f64, h: f64) {
        let n = 13.0;
        let gap = 3.0;
        let th = (h - 2.0 * MARGIN - gap * (n - 1.0)) / n;
        let x = w - TAB_W;
        let months = self.plan.months_of(year);
        for i in 0..=months.len() {
            let y = MARGIN + i as f64 * (th + gap);
            let (label, page, on) = if i == 0 {
                (
                    year.to_string(),
                    self.plan.page(&format!("{year:04}")),
                    active.is_none(),
                )
            } else {
                let m = months[i - 1];
                (
                    names::month_tab(self.locale, m),
                    self.month_page(year, m),
                    active == Some(m),
                )
            };
            let page = page.map(str::to_owned);
            let color = if on { self.accent } else { self.tint };
            self.fill(x, y, TAB_W, th, color);
            self.text(
                x + TAB_W / 2.0,
                y + th / 2.0 + 3.0,
                7.5,
                label,
                if on { 700 } else { 500 },
                "center",
            );
            self.link([x, y, TAB_W, th], page.as_deref());
        }
    }
}

/// The template of the page with `plannerDate` `key`.
pub(super) fn art(plan: &Plan, key: &str, w: f64, h: f64) -> Option<TemplateArt> {
    let ws = plan.spec.week_start_day();
    let date = PlanDate::parse(key, ws)?;
    let (accent, tint) = match plan.spec.style.as_str() {
        "warm" => ("#A8552BFF", "#F6EBE2FF"),
        "mono" => ("#444444FF", "#EEEEEEFF"),
        _ => ("#2F5D8AFF", "#E6EEF6FF"),
    };
    let locale = names::lang(&plan.spec.locale);
    let mut pen = Pen {
        art: TemplateArt::default(),
        plan,
        accent,
        tint,
        locale,
    };
    let x0 = MARGIN;
    let x1 = w - MARGIN - TAB_W + 10.0;
    let top = MARGIN + 62.0;
    let bottom = h - MARGIN;
    match date {
        PlanDate::Year(y) => {
            pen.tabs(y, None, w, h);
            year(&mut pen, key, y, [x0, top, x1 - x0, bottom - top]);
        }
        PlanDate::Month(y, m) => {
            pen.tabs(y, Some(m), w, h);
            month(&mut pen, key, y, m, ws, [x0, top, x1 - x0, bottom - top]);
        }
        PlanDate::Week(start) => {
            let (y, m, _) = start.add(3).ymd();
            pen.tabs(y, Some(m), w, h);
            week(&mut pen, key, start, [x0, top, x1 - x0, bottom - top]);
        }
        PlanDate::Day(day) => {
            let (y, m, _) = day.ymd();
            pen.tabs(y, Some(m), w, h);
            day_page(&mut pen, key, day, ws, [x0, top, x1 - x0, bottom - top]);
        }
    }
    let mut art = pen.art;
    if locale == "ar" {
        mirror(&mut art, w);
    }
    Some(art)
}

fn year(pen: &mut Pen, key: &str, y: i32, [x, top, w, h]: [f64; 4]) {
    let sub = if pen.plan.spec.hijri {
        let a = Day::from_ymd(y, 1, 1).hijri().map(|h| h.0);
        let b = Day::from_ymd(y, 12, 31).hijri().map(|h| h.0);
        match (a, b) {
            (Some(a), Some(b)) => format!("{a} – {b} {}", names::hijri_era(pen.locale)),
            _ => String::new(),
        }
    } else {
        String::new()
    };
    pen.header(key, x, x + w, &y.to_string(), &sub, None);
    let ws = pen.plan.spec.week_start_day();
    let (cw, ch) = (w / 3.0, h / 4.0);
    // Only the months the planner covers, from the first cell on.
    for (i, m) in pen.plan.months_of(y).into_iter().enumerate() {
        let i = i as f64;
        let (cx, cy) = (x + (i % 3.0) * cw + 4.0, top + (i / 3.0).floor() * ch);
        let gw = cw - 14.0;
        pen.text(
            cx,
            cy + 12.0,
            10.0,
            names::month(pen.locale, m),
            600,
            "start",
        );
        let page = pen.month_page(y, m).map(str::to_owned);
        pen.link([cx, cy, gw, 16.0], page.as_deref());
        let col = gw / 7.0;
        for d in 0..7u32 {
            let label = names::weekday_short(pen.locale, (ws + d) % 7);
            pen.text(
                cx + col * (f64::from(d) + 0.5),
                cy + 26.0,
                6.0,
                label,
                500,
                "center",
            );
        }
        let row = (ch - 40.0) / 6.0;
        let first = Day::from_ymd(y, m, 1);
        let lead = (first.weekday() + 7 - ws) % 7;
        for n in 0..Day::days_in_month(y, m) {
            let day = first.add(i64::from(n));
            let slot = lead + n;
            let (c, r) = (f64::from(slot % 7), f64::from(slot / 7));
            let (dx, dy) = (cx + c * col, cy + 30.0 + r * row);
            pen.text(
                dx + col / 2.0,
                dy + row * 0.7,
                7.0,
                (n + 1).to_string(),
                400,
                "center",
            );
            let page = pen.plan.page_for_day(day).map(str::to_owned);
            if pen.plan.page(key) != page.as_deref() {
                pen.link([dx, dy, col, row], page.as_deref());
            }
        }
    }
}

fn month(pen: &mut Pen, key: &str, y: i32, m: u32, ws: u32, [x, top, w, h]: [f64; 4]) {
    let first = Day::from_ymd(y, m, 1);
    let days = Day::days_in_month(y, m);
    let last = first.add(i64::from(days) - 1);
    let sub = match (pen.plan.spec.hijri, first.hijri(), last.hijri()) {
        (true, Some(a), Some(b)) => {
            let era = names::hijri_era(pen.locale);
            if a.1 == b.1 {
                format!("{} {} {era}", names::hijri_month(pen.locale, a.1), a.0)
            } else if a.0 == b.0 {
                format!(
                    "{} – {} {} {era}",
                    names::hijri_month(pen.locale, a.1),
                    names::hijri_month(pen.locale, b.1),
                    a.0
                )
            } else {
                format!(
                    "{} {} – {} {} {era}",
                    names::hijri_month(pen.locale, a.1),
                    a.0,
                    names::hijri_month(pen.locale, b.1),
                    b.0
                )
            }
        }
        _ => String::new(),
    };
    let up = pen.plan.page(&format!("{y:04}")).map(str::to_owned);
    let title = format!("{} {y}", names::month(pen.locale, m));
    pen.header(key, x, x + w, &title, &sub, up.as_deref());
    let weeks_col = pen.plan.spec.wants("week");
    let wn = if weeks_col { 22.0 } else { 0.0 };
    let gx = x + wn;
    let col = (w - wn) / 7.0;
    for d in 0..7u32 {
        let label = names::weekday(pen.locale, (ws + d) % 7);
        let label: String = if col < 70.0 && pen.locale != "ar" {
            label.chars().take(3).collect()
        } else {
            label.to_owned()
        };
        pen.text(
            gx + col * (f64::from(d) + 0.5),
            top + 10.0,
            8.5,
            label,
            600,
            "center",
        );
    }
    let lead = (first.weekday() + 7 - ws) % 7;
    let rows = (lead + days).div_ceil(7);
    let gy = top + 16.0;
    let row = (h - 16.0) / f64::from(rows);
    for r in 0..rows {
        let ry = gy + f64::from(r) * row;
        if weeks_col {
            let start = first.add(i64::from(r * 7) - i64::from(lead));
            let wk = start.week_key(ws);
            let n = wk
                .rsplit('W')
                .next()
                .unwrap_or("")
                .trim_start_matches('0')
                .to_owned();
            pen.fill(x, ry, wn - 4.0, row, pen.tint);
            pen.text(x + (wn - 4.0) / 2.0, ry + 14.0, 8.0, n, 600, "center");
            let page = pen.plan.page(&wk).map(str::to_owned);
            pen.link([x, ry, wn - 4.0, row], page.as_deref());
        }
        for c in 0..7u32 {
            let slot = r * 7 + c;
            let cx = gx + f64::from(c) * col;
            pen.frame(cx, ry, col, row, LINE);
            if slot < lead || slot >= lead + days {
                continue;
            }
            let day = first.add(i64::from(slot - lead));
            pen.text(
                cx + 5.0,
                ry + 14.0,
                10.0,
                (slot - lead + 1).to_string(),
                600,
                "start",
            );
            if let Some(hd) = pen.hijri_day(day) {
                pen.text(cx + col - 5.0, ry + 13.0, 7.0, hd, 400, "end");
            }
            let page = pen.plan.page(&day.key()).map(str::to_owned);
            pen.link([cx, ry, col, row], page.as_deref());
            pen.slot(day, [cx, ry, col, row]);
        }
    }
}

fn week(pen: &mut Pen, key: &str, start: Day, [x, top, w, h]: [f64; 4]) {
    let end = start.add(6);
    let (sy, sm, sd) = start.ymd();
    let (ey, em, ed) = end.ymd();
    let sub = if sm == em {
        format!("{sd} – {ed} {} {ey}", names::month(pen.locale, em))
    } else if sy == ey {
        format!(
            "{sd} {} – {ed} {} {ey}",
            names::month(pen.locale, sm),
            names::month(pen.locale, em)
        )
    } else {
        format!(
            "{sd} {} {sy} – {ed} {} {ey}",
            names::month(pen.locale, sm),
            names::month(pen.locale, em)
        )
    };
    let n = key.rsplit('W').next().unwrap_or("").trim_start_matches('0');
    let title = format!("{} {n}", names::week(pen.locale));
    let (my, mm, _) = start.add(3).ymd();
    let up = pen.month_page(my, mm).map(str::to_owned);
    pen.header(key, x, x + w, &title, &sub, up.as_deref());
    let columns = pen.plan.spec.week_layout == "columns";
    let boxes: Vec<[f64; 4]> = if columns {
        let (cw, rh) = ((w - 8.0) / 2.0, (h - 8.0 * 3.0) / 4.0);
        (0..8)
            .map(|i| {
                let (c, r) = (f64::from(i % 2), f64::from(i / 2));
                [x + c * (cw + 8.0), top + r * (rh + 8.0), cw, rh]
            })
            .collect()
    } else {
        let rh = h / 7.0;
        (0..7)
            .map(|i| [x, top + f64::from(i) * rh, w, rh])
            .collect()
    };
    for (i, b) in boxes.iter().enumerate() {
        let [bx, by, bw, bh] = *b;
        pen.frame(bx, by, bw, bh, LINE);
        if i == 7 {
            pen.text(
                bx + 6.0,
                by + 15.0,
                10.0,
                names::notes(pen.locale),
                600,
                "start",
            );
            continue;
        }
        let day = start.add(i as i64);
        let (_, _, d) = day.ymd();
        let label = format!("{} {d}", names::weekday(pen.locale, day.weekday()));
        pen.fill(bx, by, bw, 20.0, pen.tint);
        pen.text(bx + 6.0, by + 14.0, 10.0, label, 600, "start");
        if let Some(hd) = pen.hijri_full(day) {
            pen.text(bx + bw - 6.0, by + 14.0, 7.5, hd, 400, "end");
        }
        let mut ly = by + 20.0 + 18.0;
        while ly < by + bh - 4.0 {
            pen.rule(bx + 6.0, ly, bx + bw - 6.0, ly, FAINT);
            ly += 18.0;
        }
        let page = pen.plan.page(&day.key()).map(str::to_owned);
        pen.link([bx, by, bw, 20.0], page.as_deref());
        pen.slot(day, [bx, by + 20.0, bw, bh - 20.0]);
    }
}

fn day_page(pen: &mut Pen, key: &str, day: Day, ws: u32, [x, top, w, h]: [f64; 4]) {
    let (y, m, d) = day.ymd();
    let mut sub = format!("{d} {} {y}", names::month(pen.locale, m));
    if let Some(hd) = pen.hijri_full(day) {
        sub = format!("{sub}  ·  {hd}");
    }
    let title = names::weekday(pen.locale, day.weekday());
    let week_key = day.week_key(ws);
    let up = pen
        .plan
        .page(&week_key)
        .or_else(|| pen.month_page(y, m))
        .map(str::to_owned);
    pen.header(key, x, x + w, title, &sub, up.as_deref());
    // The date line opens the month; the week number opens the week.
    let month = pen.month_page(y, m).map(str::to_owned);
    pen.link([x, MARGIN + 30.0, 140.0, 14.0], month.as_deref());
    if let Some(page) = pen.plan.page(&week_key).map(str::to_owned) {
        let n = week_key
            .rsplit('W')
            .next()
            .unwrap_or("")
            .trim_start_matches('0');
        let label = format!("{} {n}", names::week(pen.locale));
        pen.text(x + w - 60.0, MARGIN + 40.0, 9.0, label, 600, "end");
        pen.link([x + w - 120.0, MARGIN + 30.0, 64.0, 14.0], Some(&page));
    }
    // Schedule on the start side, tasks and notes on the end side.
    let split = x + w * 0.58;
    let hours = 15;
    let row = h / f64::from(hours);
    for i in 0..hours {
        let ry = top + f64::from(i) * row;
        pen.text(x, ry + 10.0, 8.0, format!("{:02}:00", 7 + i), 500, "start");
        pen.rule(x + 34.0, ry, split - 10.0, ry, LINE);
        pen.rule(
            x + 34.0,
            ry + row / 2.0,
            split - 10.0,
            ry + row / 2.0,
            FAINT,
        );
    }
    pen.rule(x + 34.0, top + h, split - 10.0, top + h, LINE);
    pen.slot(day, [x + 34.0, top, split - 10.0 - x - 34.0, h]);
    let ex = split + 6.0;
    let ew = x + w - ex;
    pen.text(ex, top + 10.0, 10.0, names::tasks(pen.locale), 600, "start");
    let mut ty = top + 20.0;
    for _ in 0..10 {
        pen.frame(ex, ty + 6.0, 9.0, 9.0, LINE);
        pen.rule(ex + 14.0, ty + 18.0, ex + ew, ty + 18.0, FAINT);
        ty += 20.0;
    }
    ty += 14.0;
    pen.text(ex, ty, 10.0, names::notes(pen.locale), 600, "start");
    ty += 18.0;
    while ty < top + h {
        pen.rule(ex, ty, ex + ew, ty, FAINT);
        ty += 18.0;
    }
}

/// Mirrors the art for a right-to-left page of width `w`.
fn mirror(art: &mut TemplateArt, w: f64) {
    for p in &mut art.paths {
        for v in p.outline.iter_mut().step_by(2) {
            *v = (w - f64::from(*v)) as f32;
        }
    }
    for t in &mut art.texts {
        t.x = w - t.x;
        t.rtl = true;
        // Arrows point the way the pages go.
        if t.text == "<" {
            t.text = ">".into();
        } else if t.text == ">" {
            t.text = "<".into();
        }
    }
    for h in &mut art.hotspots {
        h.rect[0] = w - h.rect[0] - h.rect[2];
    }
    for s in &mut art.slots {
        s.rect[0] = w - s.rect[0] - s.rect[2];
    }
}
