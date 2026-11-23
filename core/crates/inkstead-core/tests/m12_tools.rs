// SPDX-License-Identifier: GPL-3.0-or-later

//! Core timings of M12's canvas tools (PEN-33, PEN-34, PEN-35), against
//! `docs/perf/budgets.md`: the work behind each pen event or handle drag
//! must stay far below one frame (8.3 ms at 120 Hz), so the app keeps its
//! ink budget. Release numbers are the ones that count
//! (`cargo test --release --test m12_tools -- --nocapture`); a debug build
//! is checked against a bound twenty times looser.

use std::time::{Duration, Instant};

use inkstead_core::shapes::{self, handles};

/// The release bound for work done once per pen event or handle move.
const PER_EVENT: Duration = Duration::from_micros(500);
/// The release bound for work done once when the pen rests (hold to shape,
/// circle to lasso): within the frame after the hold.
const PER_HOLD: Duration = Duration::from_millis(2);

fn bound(release: Duration) -> Duration {
    if cfg!(debug_assertions) {
        release * 20
    } else {
        release
    }
}

/// The median of `runs` timings of `f`.
fn median(runs: usize, mut f: impl FnMut()) -> Duration {
    let mut t: Vec<Duration> = (0..runs)
        .map(|_| {
            let began = Instant::now();
            f();
            began.elapsed()
        })
        .collect();
    t.sort();
    t[t.len() / 2]
}

#[test]
fn shape_handles_and_point_shapes_are_quick() {
    // A rectangle with rounded corners, a wave of 40 periods and a
    // polyline of 500 points: the heaviest of each kind of handle.
    let rect = shapes::panel_shape("rectangle", (100.0, 100.0, 400.0, 300.0))
        .unwrap()
        .params_map()
        .unwrap();
    let mut wave = shapes::panel_shape("sine", (100.0, 100.0, 600.0, 80.0))
        .unwrap()
        .params_map()
        .unwrap();
    wave.insert("periods".into(), 40.into());
    let pts: Vec<(f64, f64)> = (0..500)
        .map(|i| {
            (
                f64::from(i) * 2.0,
                300.0 + 50.0 * (f64::from(i) * 0.3).sin(),
            )
        })
        .collect();
    let line = shapes::point_shape("polyline", &pts, false).unwrap().fit;
    let line = line.params_map().unwrap();
    for (name, m, id) in [
        ("corner", &rect, "c0"),
        ("wave end", &wave, "end"),
        ("point", &line, "p250"),
    ] {
        let t = median(51, || {
            std::hint::black_box(handles::drag(m, id, 160.0, 160.0, true));
        });
        println!("handle drag ({name}): {t:?}");
        assert!(t < bound(PER_EVENT), "{name}: {t:?}");
    }
    // Adding a point to a 500-point polyline (the preview after each tap).
    let t = median(51, || {
        std::hint::black_box(shapes::point_shape("polyline", &pts, false));
    });
    println!("point shape of 500 points: {t:?}");
    assert!(t < bound(PER_EVENT), "{t:?}");
}

#[test]
fn recognizing_a_held_stroke_fits_in_the_frame_after_the_hold() {
    use inkstead_core::{Color, InkPoint, StrokeStyle, Tool};
    let pen = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.4);
    // A hand-drawn heart of 600 samples (about 2.5 s at 240 Hz), the
    // slowest loop to recognize (it is checked against the template).
    let heart: Vec<InkPoint> = (0..600)
        .map(|k| {
            let t = std::f64::consts::TAU * f64::from(k) / 599.0;
            let hx = 16.0 * t.sin().powi(3);
            let hy =
                13.0 * t.cos() - 5.0 * (2.0 * t).cos() - 2.0 * (3.0 * t).cos() - (4.0 * t).cos();
            InkPoint::new(300.0 + hx * 5.0, 300.0 - hy * 5.0, k as u32 * 4)
        })
        .collect();
    let t = median(21, || {
        std::hint::black_box(shapes::recognize::recognize(&pen, &heart, false));
    });
    println!("recognize a heart of 600 samples: {t:?}");
    assert_eq!(
        shapes::recognize::recognize(&pen, &heart, false).map(|f| f.kind),
        Some("heart".into())
    );
    assert!(t < bound(PER_HOLD), "{t:?}");
}

#[test]
fn a_watercolor_strokes_paint_is_made_within_the_frame_after_pen_up() {
    use inkstead_core::ink::{geometry, watercolor};
    use inkstead_core::{Color, InkPoint, StrokeStyle, Tool};
    let mut style = StrokeStyle::for_pen(Tool::Watercolor, Color::rgba(40, 110, 200, 255), 24.0);
    style.brush.extra.insert("wetness".into(), 1.0.into());
    // A long wash: 2,000 samples back and forth across a page.
    let points: Vec<InkPoint> = (0..2000)
        .map(|i| {
            let t = f64::from(i) / 2000.0;
            let x = 60.0 + 400.0 * (t * 12.0 * std::f64::consts::PI).sin().abs();
            InkPoint::new(x, 80.0 + 600.0 * t, i as u32 * 4).with_pressure(0.6)
        })
        .collect();
    let outline = geometry::outline(&style, &points, None);
    let t = median(21, || {
        std::hint::black_box(watercolor::paint(
            &style,
            "s-01K9ZQ2V6Y3W4X5Z6A7B8C9D0E",
            &outline,
            watercolor::Surface::default(),
        ));
    });
    println!("watercolor paint of a 2,000-sample wash: {t:?}");
    assert!(t < bound(PER_HOLD), "{t:?}");
    // The paper tile is made once per app run.
    let t = median(11, || {
        std::hint::black_box(watercolor::tile());
    });
    println!("paper tile: {t:?}");
    assert!(t < bound(PER_HOLD), "{t:?}");
}

#[test]
fn circle_to_lasso_decides_within_the_frame_after_the_hold_on_a_full_page() {
    use inkstead_core::edit::select::SelectKinds;
    use inkstead_core::{Color, InkPoint, Library, NotebookId, StrokeStyle, Tool};
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let summary = lib.create_notebook("Full page").unwrap();
    let book = lib
        .open_notebook(&NotebookId::parse(&summary.id).unwrap())
        .unwrap();
    let page = book.pages()[0].id.clone();
    let editor = book.open_editor(&page).unwrap();
    let mut ed = editor.lock().unwrap();
    let pen = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.4);
    // A full page of handwriting: 40 lines of 50 words.
    for line in 0..40 {
        for w in 0..50 {
            let (x, y) = (20.0 + 11.0 * f64::from(w), 30.0 + 19.0 * f64::from(line));
            let pts: Vec<InkPoint> = (0..=12)
                .map(|i| {
                    let t = f64::from(i) / 12.0;
                    InkPoint::new(x + 9.0 * t, y - 3.0 * (t * 9.0).sin(), i as u32 * 8)
                })
                .collect();
            ed.add_stroke(pen.clone(), pts).unwrap();
        }
    }
    // A loop around a paragraph in the middle, 240 samples.
    let lp: Vec<(f64, f64)> = (0..240)
        .map(|k| {
            let a = std::f64::consts::TAU * f64::from(k) / 236.0;
            (300.0 + 120.0 * a.cos(), 400.0 + 80.0 * a.sin())
        })
        .collect();
    let picked = ed
        .circle_to_lasso(&Tool::Ballpoint, false, &lp, true, SelectKinds::default())
        .unwrap();
    assert!(picked.strokes.len() > 50, "{}", picked.strokes.len());
    let t = median(21, || {
        std::hint::black_box(ed.circle_to_lasso(
            &Tool::Ballpoint,
            false,
            &lp,
            true,
            SelectKinds::default(),
        ));
    });
    println!("circle to lasso on a page of 2,000 strokes: {t:?}");
    assert!(t < bound(PER_HOLD), "{t:?}");
}
