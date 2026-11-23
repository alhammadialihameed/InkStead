// SPDX-License-Identifier: GPL-3.0-or-later

//! Wet ink per touch event (#190): the work the app does for each touch
//! event while the pen writes must not grow with the length of the stroke.
//!
//! A recorded-like handwriting stroke of 2,000 samples (about 8 s of an
//! Apple Pencil at 240 Hz) is fed event by event, two samples per event
//! plus two predicted ones, as the iPad does at 120 Hz. The test compares
//! the time per event near the start of the stroke with the time per event
//! near its end. Run with `--nocapture` to see the numbers.

use std::time::{Duration, Instant};

use inkstead_core::ink::geometry;
use inkstead_core::ink::wet::WetOutline;
use inkstead_core::{Color, InkPoint, StrokeStyle, Tool};

/// Samples per touch event (240 Hz pencil, 120 Hz display).
const PER_EVENT: usize = 2;
/// Predicted samples per event.
const PREDICTED: usize = 2;

/// Cursive-like handwriting: loops moving right, lines wrapping down,
/// pressure and tilt changing, 4 ms between samples.
fn handwriting(n: usize) -> Vec<InkPoint> {
    (0..n)
        .map(|i| {
            let t = i as f64 * 0.09;
            let line = (i / 700) as f64;
            let x = 40.0 + (i % 700) as f64 * 0.7 + 6.0 * t.cos();
            let y = 80.0 + line * 40.0 + 9.0 * t.sin() + 2.0 * (t * 0.37).sin();
            InkPoint::new(x, y, i as u32 * 4)
                .with_pressure(0.45 + 0.25 * (t * 0.5).sin())
                .with_altitude(55.0 + 10.0 * (t * 0.2).cos())
                .with_azimuth(40.0 + 20.0 * (t * 0.1).sin())
        })
        .collect()
}

/// The points the pen is predicted to reach next: the last motion repeated.
fn predicted(points: &[InkPoint]) -> Vec<InkPoint> {
    let n = points.len();
    if n < 2 {
        return Vec::new();
    }
    let (a, b) = (points[n - 2], points[n - 1]);
    (1..=PREDICTED as i32)
        .map(|k| InkPoint {
            x: b.x + k * (b.x - a.x),
            y: b.y + k * (b.y - a.y),
            t: b.t + k * (b.t - a.t),
            ..b
        })
        .collect()
}

fn styles() -> Vec<StrokeStyle> {
    let black = Color::rgba(26, 26, 26, 255);
    vec![
        StrokeStyle::for_pen(Tool::Ballpoint, black.clone(), 1.4),
        StrokeStyle::for_pen(Tool::Fountain, black, 1.6),
        StrokeStyle::for_pen(Tool::Highlighter, Color::rgba(255, 225, 77, 255), 12.0),
        // PEN-34: the watercolor's wet ink is its plain outline too.
        StrokeStyle::for_pen(Tool::Watercolor, Color::rgba(40, 110, 200, 255), 14.0),
    ]
}

/// What the app does per event: gets the whole stroke so far, the new
/// points and the predicted ones.
type Event<'a> = Box<dyn FnMut(&[InkPoint], &[InkPoint], &[InkPoint]) + 'a>;

/// The median time of each event over `runs` runs of the whole stroke,
/// with the stroke length at that event. `start` begins a stroke.
fn per_event<'a>(
    points: &[InkPoint],
    runs: usize,
    mut start: impl FnMut() -> Event<'a>,
) -> Vec<(usize, Duration)> {
    let mut times: Vec<(usize, Vec<Duration>)> = Vec::new();
    for run in 0..runs {
        let mut event = start();
        let mut end = 0;
        let mut k = 0;
        while end < points.len() {
            let start = end;
            end = (end + PER_EVENT).min(points.len());
            let guess = predicted(&points[..end]);
            let began = Instant::now();
            event(&points[..end], &points[start..end], &guess);
            let took = began.elapsed();
            if run == 0 {
                times.push((end, Vec::new()));
            }
            times[k].1.push(took);
            k += 1;
        }
    }
    times
        .into_iter()
        .map(|(len, mut t)| {
            t.sort();
            (len, t[t.len() / 2])
        })
        .collect()
}

fn median_between(times: &[(usize, Duration)], from: usize, to: usize) -> Duration {
    let mut t: Vec<Duration> = times
        .iter()
        .filter(|(len, _)| (from..to).contains(len))
        .map(|&(_, d)| d)
        .collect();
    t.sort();
    t[t.len() / 2]
}

/// The old way: the whole stroke so far plus the predicted points through
/// the outline on every event.
fn full_outline(style: &StrokeStyle) -> Event<'_> {
    Box::new(move |all, _new, guess| {
        let mut points = all.to_vec();
        points.extend_from_slice(guess);
        std::hint::black_box(geometry::outline(style, &points, None));
    })
}

/// Wet ink: only the new points and the predicted ones.
fn wet_outline(style: &StrokeStyle) -> Event<'_> {
    let mut wet = WetOutline::new(style);
    Box::new(move |_all, new, guess| {
        std::hint::black_box(wet.add(new, guess));
    })
}

fn report(name: &str, style: &StrokeStyle, times: &[(usize, Duration)]) -> f64 {
    let early = median_between(times, 150, 250);
    let late = median_between(times, 1900, 2000);
    let growth = late.as_secs_f64() / early.as_secs_f64();
    println!(
        "{name} {:?}: {early:?} per event at 200 samples, {late:?} at 2000 ({growth:.1}x)",
        style.tool
    );
    growth
}

#[test]
#[ignore = "measurement of the old per-event path; run with --ignored --nocapture"]
fn full_outline_per_event_grows_with_the_stroke() {
    let points = handwriting(2000);
    for style in styles() {
        report(
            "full outline",
            &style,
            &per_event(&points, 5, || full_outline(&style)),
        );
    }
}

#[test]
fn wet_outline_per_event_stays_flat() {
    let points = handwriting(2000);
    for style in styles() {
        // Timing on a busy machine is noisy: the old way grows about 9x
        // over this stroke, so 3x still tells the two apart.
        let growth = report(
            "wet outline",
            &style,
            &per_event(&points, 7, || wet_outline(&style)),
        );
        assert!(
            growth < 3.0,
            "{:?}: work per event grows {growth:.1}x from 200 to 2000 samples",
            style.tool
        );
    }
}
