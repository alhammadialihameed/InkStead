// SPDX-License-Identifier: GPL-3.0-or-later

//! Draws strokes black on white for image engines, so every platform feeds
//! its engine the same picture.

use resvg::tiny_skia::{FillRule, Paint, PathBuilder, Pixmap, Transform};

use super::GrayImage;
use crate::ink::Stroke;
use crate::ink::geometry::outline;

/// Pixels per pt.
pub const SCALE: f64 = 2.0;
/// White space around the strokes, in pt.
pub const MARGIN: f64 = 16.0;
const MAX_PIXELS: f64 = 16_000_000.0;
/// Tilts smaller than this are left alone; larger ones are not writing
/// that is merely slanted.
const MIN_TILT: f64 = 3.0;
const MAX_TILT: f64 = 30.0;
/// The writing must be this many times longer than high before its
/// direction means anything.
const MIN_ELONGATION: f64 = 3.0;

/// A drawing of strokes and how to get from its pixels back to the page.
pub struct Raster {
    pub image: GrayImage,
    /// Pixels per pt.
    pub scale: f64,
    /// Radians the strokes were turned by, around `pivot`.
    pub angle: f64,
    pivot: (f64, f64),
    /// Top left of the image in turned page coordinates, pt.
    origin: (f64, f64),
}

fn rotate((x, y): (f64, f64), (px, py): (f64, f64), angle: f64) -> (f64, f64) {
    let (s, c) = angle.sin_cos();
    let (dx, dy) = (x - px, y - py);
    (px + dx * c - dy * s, py + dx * s + dy * c)
}

impl Raster {
    /// Maps a box in image pixels to a box in pt on the page.
    pub fn page_box(&self, b: [f64; 4]) -> [f64; 4] {
        let corners = [(b[0], b[1]), (b[2], b[1]), (b[0], b[3]), (b[2], b[3])];
        let mut out = [f64::MAX, f64::MAX, f64::MIN, f64::MIN];
        for (x, y) in corners {
            let turned = (
                self.origin.0 + x / self.scale,
                self.origin.1 + y / self.scale,
            );
            let (px, py) = rotate(turned, self.pivot, -self.angle);
            out[0] = out[0].min(px);
            out[1] = out[1].min(py);
            out[2] = out[2].max(px);
            out[3] = out[3].max(py);
        }
        out
    }
}

fn page_points(stroke: &Stroke) -> impl Iterator<Item = (f64, f64)> + '_ {
    stroke.points.iter().map(|p| {
        let (x, y) = (p.x_pt(), p.y_pt());
        match stroke.transform {
            Some([a, b, c, d, e, f]) => (a * x + c * y + e, b * x + d * y + f),
            None => (x, y),
        }
    })
}

/// The angle in radians by which the writing is tilted from level, or 0
/// when it is level enough, too steep or too short to tell.
pub fn dominant_tilt(strokes: &[&Stroke]) -> f64 {
    let pts: Vec<(f64, f64)> = strokes.iter().flat_map(|s| page_points(s)).collect();
    if pts.len() < 2 {
        return 0.0;
    }
    let n = pts.len() as f64;
    let (mx, my) = pts
        .iter()
        .fold((0.0, 0.0), |(ax, ay), (x, y)| (ax + x, ay + y));
    let (mx, my) = (mx / n, my / n);
    let (mut cxx, mut cyy, mut cxy) = (0.0, 0.0, 0.0);
    for (x, y) in &pts {
        let (dx, dy) = (x - mx, y - my);
        cxx += dx * dx;
        cyy += dy * dy;
        cxy += dx * dy;
    }
    let angle = 0.5 * (2.0 * cxy).atan2(cxx - cyy);
    // Spread along and across the main axis.
    let tr = cxx + cyy;
    let det = cxx * cyy - cxy * cxy;
    let disc = (tr * tr / 4.0 - det).max(0.0).sqrt();
    let (l1, l2) = (tr / 2.0 + disc, (tr / 2.0 - disc).max(1e-9));
    let degrees = angle.to_degrees().abs();
    if (l1 / l2).sqrt() < MIN_ELONGATION || !(MIN_TILT..=MAX_TILT).contains(&degrees) {
        return 0.0;
    }
    angle
}

/// Draws `strokes` black on white at [`SCALE`], turned level when the
/// writing is tilted. `None` without anything to draw.
pub fn rasterize(strokes: &[&Stroke]) -> Option<Raster> {
    let tilt = dominant_tilt(strokes);
    let mut outlines: Vec<Vec<(f64, f64)>> = Vec::with_capacity(strokes.len());
    let mut sum = (0.0, 0.0, 0usize);
    for s in strokes {
        let flat = outline(&s.style, &s.points, s.transform.as_ref());
        let poly: Vec<(f64, f64)> = flat
            .chunks_exact(2)
            .map(|p| (f64::from(p[0]), f64::from(p[1])))
            .collect();
        for p in &poly {
            sum = (sum.0 + p.0, sum.1 + p.1, sum.2 + 1);
        }
        if poly.len() >= 3 {
            outlines.push(poly);
        }
    }
    if outlines.is_empty() {
        return None;
    }
    let pivot = (sum.0 / sum.2 as f64, sum.1 / sum.2 as f64);
    let angle = -tilt;
    if angle != 0.0 {
        for poly in &mut outlines {
            for p in poly.iter_mut() {
                *p = rotate(*p, pivot, angle);
            }
        }
    }
    let mut b = [f64::MAX, f64::MAX, f64::MIN, f64::MIN];
    for p in outlines.iter().flatten() {
        b = [b[0].min(p.0), b[1].min(p.1), b[2].max(p.0), b[3].max(p.1)];
    }
    let origin = (b[0] - MARGIN, b[1] - MARGIN);
    let (w_pt, h_pt) = (b[2] - b[0] + 2.0 * MARGIN, b[3] - b[1] + 2.0 * MARGIN);
    let mut scale = SCALE;
    if w_pt * h_pt * scale * scale > MAX_PIXELS {
        scale = (MAX_PIXELS / (w_pt * h_pt)).sqrt();
    }
    let (w, h) = ((w_pt * scale).ceil() as u32, (h_pt * scale).ceil() as u32);
    let mut pixmap = Pixmap::new(w.max(1), h.max(1))?;
    pixmap.fill(resvg::tiny_skia::Color::WHITE);
    let mut paint = Paint::default();
    paint.set_color_rgba8(0, 0, 0, 255);
    paint.anti_alias = true;
    for poly in &outlines {
        let mut pb = PathBuilder::new();
        let at = |p: &(f64, f64)| {
            (
                ((p.0 - origin.0) * scale) as f32,
                ((p.1 - origin.1) * scale) as f32,
            )
        };
        let (x0, y0) = at(&poly[0]);
        pb.move_to(x0, y0);
        for p in &poly[1..] {
            let (x, y) = at(p);
            pb.line_to(x, y);
        }
        pb.close();
        if let Some(path) = pb.finish() {
            pixmap.fill_path(
                &path,
                &paint,
                FillRule::Winding,
                Transform::identity(),
                None,
            );
        }
    }
    // Black on opaque white: every channel holds the same gray.
    let pixels = pixmap.data().chunks_exact(4).map(|px| px[0]).collect();
    Some(Raster {
        image: GrayImage {
            width: pixmap.width(),
            height: pixmap.height(),
            pixels,
        },
        scale,
        angle,
        pivot,
        origin,
    })
}
