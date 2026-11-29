// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;

/// A line as a thin filled rectangle, like a stroke outline.
fn line(a: P, b: P, w: f64) -> Vec<P> {
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let len = dx.hypot(dy).max(1e-9);
    let (nx, ny) = (-dy / len * w / 2.0, dx / len * w / 2.0);
    vec![
        (a.0 + nx, a.1 + ny),
        (b.0 + nx, b.1 + ny),
        (b.0 - nx, b.1 - ny),
        (a.0 - nx, a.1 - ny),
    ]
}

/// A polyline drawn as segments, each a thin rectangle.
fn polyline(borders: &mut Borders, pts: &[P], w: f64) {
    for s in pts.windows(2) {
        let r = line(s[0], s[1], w);
        borders.add_outline(
            &r.iter()
                .flat_map(|p| [p.0 as f32, p.1 as f32])
                .collect::<Vec<f32>>(),
        );
    }
    borders.add_line(pts, w / 2.0);
}

/// A square box from (x0, y0) to (x1, y1), with an optional gap of `gap`
/// pt in the middle of the right side.
fn boxed(x0: f64, y0: f64, x1: f64, y1: f64, gap: f64) -> Borders {
    let mut b = Borders::new();
    let my = (y0 + y1) / 2.0;
    polyline(
        &mut b,
        &[
            (x1, my + gap / 2.0),
            (x1, y1),
            (x0, y1),
            (x0, y0),
            (x1, y0),
            (x1, my - gap / 2.0),
        ],
        1.0,
    );
    b
}

const PAGE: [f64; 4] = [0.0, 0.0, 600.0, 800.0];

fn paint(borders: &Borders, start: P, path: &[P], settings: FillSettings) -> Vec<Vec<P>> {
    let mut s = FillSession::new(borders, start, &settings, PAGE);
    s.add_points(&[start]);
    s.add_points(path);
    s.outline()
}

fn bbox(rings: &[Vec<P>]) -> [f64; 4] {
    rings_bbox(rings).expect("something painted")
}

/// A sweep from inside the box out through the right side and beyond.
fn sweep_out() -> Vec<P> {
    (0..=60).map(|k| (150.0 + k as f64 * 5.0, 200.0)).collect()
}

#[test]
fn stays_inside_a_closed_box() {
    let b = boxed(100.0, 100.0, 300.0, 300.0, 0.0);
    let rings = paint(&b, (150.0, 200.0), &sweep_out(), FillSettings::default());
    let bb = bbox(&rings);
    assert!(bb[2] <= 301.5, "leaked out to x = {}", bb[2]);
    assert!(bb[0] >= 140.0 - 18.0);
    // Reaches the line on the right, under the ink.
    assert!(bb[2] >= 298.5, "stops short at x = {}", bb[2]);
    // The band is the brush width tall.
    let h = bb[3] - bb[1];
    assert!(
        (h - FillSettings::default().width).abs() < 2.5,
        "height {h}"
    );
}

#[test]
fn closes_gaps_up_to_two_mm() {
    let gap = 2.0 * PT_PER_MM;
    let b = boxed(100.0, 100.0, 300.0, 300.0, gap);
    let rings = paint(&b, (150.0, 200.0), &sweep_out(), FillSettings::default());
    assert!(bbox(&rings)[2] <= 301.5, "leaked through a 2 mm gap");
}

#[test]
fn a_wider_gap_than_the_setting_lets_paint_through() {
    let gap = 4.0 * PT_PER_MM;
    let b = boxed(100.0, 100.0, 300.0, 300.0, gap);
    let rings = paint(&b, (150.0, 200.0), &sweep_out(), FillSettings::default());
    assert!(
        bbox(&rings)[2] > 320.0,
        "a 4 mm gap should not hold with a 2 mm setting"
    );
    // With the gap setting raised to 5 mm it holds again.
    let rings = paint(
        &b,
        (150.0, 200.0),
        &sweep_out(),
        FillSettings::from_mm(12.0, 5.0),
    );
    assert!(bbox(&rings)[2] <= 301.5);
}

#[test]
fn zero_gap_still_holds_a_closed_thin_line() {
    let mut b = Borders::new();
    // A diagonal hairline diamond: thin lines must not leak diagonally.
    polyline(
        &mut b,
        &[
            (200.0, 100.0),
            (300.0, 200.0),
            (200.0, 300.0),
            (100.0, 200.0),
            (200.0, 100.0),
        ],
        0.2,
    );
    let path: Vec<P> = (0..=60)
        .map(|k| (180.0 + k as f64 * 4.0, 200.0 + k as f64 * 0.5))
        .collect();
    let rings = paint(&b, (180.0, 200.0), &path, FillSettings::from_mm(12.0, 0.0));
    for p in rings.iter().flatten() {
        let d = (p.0 - 200.0).abs() + (p.1 - 200.0).abs();
        assert!(d <= 102.5, "leaked to {p:?}");
    }
}

#[test]
fn starting_outside_paints_around_shapes() {
    let b = boxed(100.0, 100.0, 300.0, 300.0, 0.0);
    // Start left of the box and sweep right through it.
    let path: Vec<P> = (0..=80).map(|k| (40.0 + k as f64 * 5.0, 200.0)).collect();
    let rings = paint(&b, (40.0, 200.0), &path, FillSettings::default());
    assert!(!rings.is_empty());
    for ring in &rings {
        for p in ring {
            assert!(
                !(p.0 > 102.0 && p.0 < 298.0 && p.1 > 102.0 && p.1 < 298.0),
                "painted inside at {p:?}"
            );
        }
    }
    // Paint on both sides of the box.
    let bb = bbox(&rings);
    assert!(bb[0] < 60.0 && bb[2] > 400.0);
}

#[test]
fn a_shape_inside_becomes_a_hole() {
    let mut b = boxed(100.0, 100.0, 400.0, 400.0, 0.0);
    // A small closed square in the middle.
    polyline(
        &mut b,
        &[
            (240.0, 240.0),
            (260.0, 240.0),
            (260.0, 260.0),
            (240.0, 260.0),
            (240.0, 240.0),
        ],
        1.0,
    );
    let path: Vec<P> = (0..=40).map(|k| (150.0 + k as f64 * 5.0, 250.0)).collect();
    let mut s = FillSession::new(&b, (150.0, 250.0), &FillSettings::from_mm(20.0, 2.0), PAGE);
    s.add_points(&path);
    let rings = s.outline();
    // The middle of the small square is not painted, around it is.
    assert!(!rings_contain(&rings, (250.0, 250.0)));
    assert!(rings_contain(&rings, (200.0, 250.0)));
    assert!(rings_contain(&rings, (300.0, 250.0)));
    // Outer rings clockwise, holes the other way.
    assert!(rings.iter().any(|r| ring_area(r) > 0.0));
}

#[test]
fn starting_on_a_line_takes_the_nearest_free_side() {
    let b = boxed(100.0, 100.0, 300.0, 300.0, 0.0);
    let s = FillSession::new(&b, (100.0, 200.0), &FillSettings::default(), PAGE);
    assert!(s.can_paint());
}

#[test]
fn layers_of_points_build_up_and_add_points_is_incremental() {
    let b = boxed(100.0, 100.0, 300.0, 300.0, 0.0);
    let path = sweep_out();
    let mut one = FillSession::new(&b, (150.0, 200.0), &FillSettings::default(), PAGE);
    one.add_points(&[(150.0, 200.0)]);
    one.add_points(&path);
    let mut many = FillSession::new(&b, (150.0, 200.0), &FillSettings::default(), PAGE);
    many.add_points(&[(150.0, 200.0)]);
    for chunk in path.chunks(3) {
        many.add_points(chunk);
        assert!(!many.outline().is_empty());
    }
    assert_eq!(one.outline(), many.outline());
}

/// A deterministic pseudo-random sequence (same on every platform).
struct Lcg(u64);
impl Lcg {
    fn next(&mut self) -> f64 {
        self.0 = self
            .0
            .wrapping_mul(6364136223846793005)
            .wrapping_add(1442695040888963407);
        ((self.0 >> 11) as f64) / ((1u64 << 53) as f64)
    }
}

/// A sketchy closed shape around `c`: a wobbly loop of `n` points with
/// up to `gaps` breaks of at most 2 mm, as the visual test set describes.
fn sketch(rng: &mut Lcg, c: P, r: f64, gaps: usize) -> (Vec<Vec<P>>, f64) {
    let n = 48;
    let lobes = 2.0 + (rng.next() * 4.0).floor();
    let wobble = 0.08 + rng.next() * 0.15;
    let phase = rng.next() * std::f64::consts::TAU;
    let mut pts: Vec<P> = (0..n)
        .map(|k| {
            let t = k as f64 / n as f64 * std::f64::consts::TAU;
            let rr = r * (1.0 + wobble * (lobes * t + phase).sin() + 0.03 * (rng.next() - 0.5));
            (c.0 + rr * t.cos(), c.1 + rr * t.sin())
        })
        .collect();
    pts.push(pts[0]);
    let max_r = r * (1.0 + wobble + 0.02);
    // Cut the closed line into pieces with gaps.
    let mut pieces = Vec::new();
    let mut breaks: Vec<usize> = (0..gaps)
        .map(|_| 1 + (rng.next() * (n as f64 - 2.0)) as usize)
        .collect();
    breaks.sort_unstable();
    breaks.dedup();
    let mut from = 0;
    for &k in &breaks {
        let a = pts[k];
        let b = pts[k + 1];
        let len = (b.0 - a.0).hypot(b.1 - a.1);
        let gap = (0.5 + rng.next() * 1.5) * PT_PER_MM; // 0.5 to 2 mm
        let t = ((len - gap) / 2.0 / len).max(0.0);
        let end = (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t);
        let start = (b.0 - (b.0 - a.0) * t, b.1 - (b.1 - a.1) * t);
        let mut piece: Vec<P> = pts[from..=k].to_vec();
        piece.push(end);
        pieces.push(piece);
        pts[k] = start;
        from = k;
    }
    pieces.push(pts[from..].to_vec());
    (pieces, max_r)
}

#[test]
fn fifty_sketchy_shapes_never_leak() {
    let mut rng = Lcg(20261108);
    for shape in 0..50 {
        let c = (300.0, 400.0);
        let r = 60.0 + rng.next() * 120.0;
        let (pieces, max_r) = sketch(&mut rng, c, r, 1 + shape % 4);
        let mut b = Borders::new();
        for p in &pieces {
            polyline(&mut b, p, 0.8 + rng.next() * 1.5);
        }
        // Scribble back and forth across the whole shape and beyond.
        let mut path = Vec::new();
        for row in 0..12 {
            let y = c.1 - max_r * 1.4 + row as f64 * max_r * 2.8 / 11.0;
            let (xa, xb) = (c.0 - max_r * 1.5, c.0 + max_r * 1.5);
            for k in 0..=30 {
                let t = k as f64 / 30.0;
                let x = if row % 2 == 0 {
                    xa + (xb - xa) * t
                } else {
                    xb - (xb - xa) * t
                };
                path.push((x, y));
            }
        }
        let rings = paint(&b, c, &path, FillSettings::default());
        assert!(!rings.is_empty(), "shape {shape}: nothing painted");
        for p in rings.iter().flatten() {
            let d = (p.0 - c.0).hypot(p.1 - c.1);
            assert!(
                d <= max_r + 2.5,
                "shape {shape} leaked to {p:?} (radius {max_r})"
            );
        }
    }
}

/// The outline comparison between platforms: the same strokes must give
/// exactly these outlines on iPad, Android and HarmonyOS (the core runs
/// this test on each target's toolchain in CI). Coordinates are compared
/// at 0.01 pt, as stored.
#[test]
fn same_outline_on_every_platform() {
    let mut rng = Lcg(7);
    let (pieces, _) = sketch(&mut rng, (300.0, 400.0), 120.0, 3);
    let mut b = Borders::new();
    for p in &pieces {
        polyline(&mut b, p, 1.2);
    }
    let path: Vec<P> = (0..=50)
        .map(|k| {
            let t = k as f64 / 50.0;
            (200.0 + 220.0 * t, 380.0 + 40.0 * (t * 9.0).sin())
        })
        .collect();
    let rings = paint(&b, (200.0, 380.0), &path, FillSettings::default());
    let mut h: u64 = 0xcbf2_9ce4_8422_2325;
    let mut count = 0;
    for p in rings.iter().flatten() {
        for v in [p.0, p.1] {
            let q = (v * 100.0).round() as i64;
            for byte in q.to_le_bytes() {
                h ^= u64::from(byte);
                h = h.wrapping_mul(0x0100_0000_01b3);
            }
            count += 1;
        }
    }
    assert!(count > 20);
    assert_eq!(
        h, GOLDEN_OUTLINE_HASH,
        "fill outline changed: {count} values, hash {h:#x}"
    );
}

const GOLDEN_OUTLINE_HASH: u64 = 368189346947285307;

#[test]
fn object_round_trip_move_and_scale() {
    let b = boxed(100.0, 100.0, 300.0, 300.0, 0.0);
    let rings = paint(&b, (150.0, 200.0), &sweep_out(), FillSettings::default());
    let mut o = fill_object(&rings, "#F2B8A8", 0.6).unwrap();
    assert_eq!(o["type"], "fill");
    let before = rings_of(&o);
    // Move by 10, 20 like the lasso does.
    crate::objects::transform(&mut o, &[1.0, 0.0, 0.0, 1.0, 10.0, 20.0]);
    let after = rings_of(&o);
    for (p, q) in before.iter().flatten().zip(after.iter().flatten()) {
        assert!((q.0 - p.0 - 10.0).abs() < 0.05 && (q.1 - p.1 - 20.0).abs() < 0.05);
    }
    // Scale twice as wide around the origin.
    crate::objects::transform(&mut o, &[2.0, 0.0, 0.0, 1.0, 0.0, 0.0]);
    let wide = bbox(&rings_of(&o));
    let orig = bbox(&before);
    assert!(((wide[2] - wide[0]) - 2.0 * (orig[2] - orig[0])).abs() < 0.2);
    let (rgb, op) = paint_of(&o);
    assert_eq!(rgb, "#F2B8A8");
    assert!((op - 0.6).abs() < 1e-9);
    let flat = view_path(&o);
    assert_eq!(rings_from_flat(&flat).len(), rings_of(&o).len());
}

#[test]
fn precise_eraser_cuts_a_fill() {
    let ring = vec![(0.0, 0.0), (200.0, 0.0), (200.0, 40.0), (0.0, 40.0)];
    let rings = vec![ring];
    // A vertical eraser stroke through the middle splits the band in two.
    let left = cut(&rings, &[(100.0, -10.0), (100.0, 50.0)], 5.0).unwrap();
    assert_eq!(left.len(), 2);
    assert!(rings_contain(&left, (50.0, 20.0)));
    assert!(!rings_contain(&left, (100.0, 20.0)));
    // An eraser far away leaves it alone.
    assert!(cut(&rings, &[(500.0, 500.0)], 5.0).is_none());
    // Rubbing out everything leaves nothing.
    let all: Vec<P> = (0..=20)
        .flat_map(|k| [(k as f64 * 10.0, -5.0), (k as f64 * 10.0, 45.0)])
        .collect();
    assert!(cut(&rings, &all, 12.0).unwrap().is_empty());
}

#[test]
fn eraser_hit_test() {
    let rings = vec![vec![(0.0, 0.0), (100.0, 0.0), (100.0, 100.0), (0.0, 100.0)]];
    assert!(hit(&rings, &[(50.0, 50.0)], 1.0));
    assert!(hit(&rings, &[(105.0, 50.0)], 6.0));
    assert!(!hit(&rings, &[(120.0, 50.0)], 6.0));
    assert!(hit(&rings, &[(-20.0, 50.0), (120.0, 50.0)], 1.0));
}

#[test]
fn pdf_lines_count_as_borders() {
    // A rendered page with one dark vertical line at x = 250.
    let (w, h) = (600u32, 800u32);
    let mut coverage = vec![0u8; (w * h) as usize];
    for y in 0..h {
        for x in 249..251 {
            coverage[(y * w + x) as usize] = 255;
        }
    }
    let mut b = Borders::new();
    b.add_image(BorderImage {
        x: 0.0,
        y: 0.0,
        scale: 1.0,
        width: w,
        height: h,
        coverage,
    });
    let path: Vec<P> = (0..=40).map(|k| (150.0 + k as f64 * 5.0, 200.0)).collect();
    let rings = paint(&b, (150.0, 200.0), &path, FillSettings::default());
    assert!(bbox(&rings)[2] <= 251.5);
}

/// Wet fill speed on a page with 2,000 strokes. Run with
/// `cargo test --release -p inkstead-core fill::tests::wet_fill_speed -- --ignored --nocapture`.
#[test]
#[ignore = "release timing: run with --release -- --ignored --nocapture"]
fn wet_fill_speed() {
    let mut rng = Lcg(99);
    let mut b = Borders::new();
    for _ in 0..2000 {
        let a = (rng.next() * 560.0 + 20.0, rng.next() * 760.0 + 20.0);
        let pts: Vec<P> = (0..20)
            .map(|k| (a.0 + k as f64 * 1.5, a.1 + (k as f64 * 0.7).sin() * 4.0))
            .collect();
        polyline(&mut b, &pts, 1.0);
    }
    let t0 = std::time::Instant::now();
    let mut s = FillSession::new(&b, (300.0, 400.0), &FillSettings::default(), PAGE);
    let start = t0.elapsed();
    let mut worst = std::time::Duration::ZERO;
    for k in 0..120 {
        let t = std::time::Instant::now();
        s.add_points(&[(300.0 + (k as f64 * 0.2).sin() * 150.0, 400.0 + k as f64)]);
        let _ = s.outline();
        worst = worst.max(t.elapsed());
    }
    println!("pen-down {start:?}, worst frame {worst:?}");
    assert!(worst < std::time::Duration::from_millis(16));
}
