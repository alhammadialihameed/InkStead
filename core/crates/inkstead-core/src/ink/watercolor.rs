// SPDX-License-Identifier: GPL-3.0-or-later

//! The watercolor brush (PEN-34, `docs/spec/tools/watercolor.md`).
//!
//! A watercolor stroke is drawn in layers, the same way on every platform
//! and in the PDF:
//!
//! 1. **bleed**: the outline blurred by [`Paint::bleed_pt`] at
//!    [`Paint::bleed_alpha`], under the body, so the paint runs a little
//!    into the paper;
//! 2. **body**: the outline filled once (nonzero) at [`Paint::body_alpha`],
//!    so a stroke never builds up on itself while two strokes that cross
//!    do;
//! 3. **edge**: the outline stroked [`Paint::edge_width_pt`] wide, clipped
//!    to the outline and blurred by half that, at [`Paint::edge_alpha`]:
//!    the darker rim of water drying on paper;
//! 4. **stamps**: soft pools of pigment inside the stroke ([`Paint::stamps`],
//!    seeded by the stroke's id);
//! 5. **texture**: the alpha of the whole stroke multiplied by the paper
//!    tile ([`tile`], [`TILE_CELL_PT`] pt per cell), `1 + strength * (t -
//!    0.5) * 2` with `t` the tile's value, when the texture is on.
//!
//! The core gives the apps the numbers ([`paint`]) and the tile; the apps
//! never invent their own. [`reference_rgba`] draws the layers on the CPU,
//! the reference an app's render is compared with (image diff under 2 %).

use crate::ink::{Brush, StrokeStyle};

/// Wetness when a stroke has none: medium.
pub const DEFAULT_WETNESS: f64 = 0.5;

/// The paper tile's size in cells; it repeats across the page.
pub const TILE_SIZE: usize = 64;

/// One tile cell on the paper, in pt (a tile is 48 pt).
pub const TILE_CELL_PT: f64 = 0.75;

/// At most this many pigment stamps per stroke.
pub const MAX_STAMPS: usize = 160;

/// The steps of the wetness setting in the pen's panel (`f12-m12`
/// "Watercolor: the brush"): Dry, Medium, Wet.
pub const WETNESS_STEPS: [f64; 3] = [0.0, 0.5, 1.0];

/// How wet a watercolor stroke is, 0 (dry) to 1 (very wet), from its
/// brush (`wetness`).
pub fn wetness(brush: &Brush) -> f64 {
    brush
        .extra
        .get("wetness")
        .and_then(serde_json::Value::as_f64)
        .filter(|w| w.is_finite())
        .unwrap_or(DEFAULT_WETNESS)
        .clamp(0.0, 1.0)
}

/// Whether the paper texture is on (`texture`, on unless false).
pub fn texture_on(brush: &Brush) -> bool {
    brush
        .extra
        .get("texture")
        .and_then(serde_json::Value::as_bool)
        .unwrap_or(true)
}

/// The numbers a renderer needs to draw one watercolor stroke.
#[derive(Clone, Debug, PartialEq)]
pub struct Paint {
    /// The color the paint is drawn in, `#RRGGBBAA` (lightened on a dark
    /// page).
    pub color: String,
    pub body_alpha: f64,
    pub edge_alpha: f64,
    pub edge_width_pt: f64,
    pub bleed_pt: f64,
    pub bleed_alpha: f64,
    /// 0 when the texture is off (and in e-ink mode).
    pub texture_strength: f64,
    /// Pigment pools: `x, y, radius, alpha` per stamp, in pt.
    pub stamps: Vec<f32>,
}

/// Where a stroke is drawn: on a light or a dark page, and whether the
/// screen is e-ink.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Surface {
    pub dark_page: bool,
    pub e_ink: bool,
}

/// Lightens a color for a dark page (PEN-34 edge cases, like ink on dark
/// paper, PAG-23): mixed 45 % towards white, so the paint stays visible.
pub fn paint_color(color: &str, dark_page: bool) -> String {
    if !dark_page {
        return color.to_owned();
    }
    let hex = color.trim_start_matches('#');
    let byte = |i: usize| u8::from_str_radix(hex.get(i..i + 2).unwrap_or("00"), 16).unwrap_or(0);
    let mix = |v: u8| -> u8 { (f64::from(v) + (255.0 - f64::from(v)) * 0.45).round() as u8 };
    let a = if hex.len() >= 8 { byte(6) } else { 255 };
    format!(
        "#{:02X}{:02X}{:02X}{:02X}",
        mix(byte(0)),
        mix(byte(2)),
        mix(byte(4)),
        a
    )
}

/// The paint of a watercolor stroke with style `style`, id `id` and
/// filled outline `outline` (`x0, y0, ...` pt, as the core gives it).
pub fn paint(style: &StrokeStyle, id: &str, outline: &[f32], surface: Surface) -> Paint {
    let w = wetness(&style.brush);
    let width = style.width.max(0.5);
    let color = paint_color(style.color.as_str(), surface.dark_page);
    let extra = style.opacity.unwrap_or(1.0).clamp(0.0, 1.0);
    if surface.e_ink {
        // A flat tint: no edge, bleed, pools or texture.
        return Paint {
            color,
            body_alpha: 0.45 * extra,
            edge_alpha: 0.0,
            edge_width_pt: 0.0,
            bleed_pt: 0.0,
            bleed_alpha: 0.0,
            texture_strength: 0.0,
            stamps: Vec::new(),
        };
    }
    Paint {
        color,
        // Wetter paint is paler, runs further and dries with a darker rim.
        body_alpha: (0.42 - 0.12 * w) * extra,
        edge_alpha: (0.16 + 0.20 * w) * extra,
        edge_width_pt: width * (0.10 + 0.08 * w),
        bleed_pt: width * (0.04 + 0.16 * w),
        bleed_alpha: (0.10 + 0.10 * w) * extra,
        texture_strength: if texture_on(&style.brush) { 0.35 } else { 0.0 },
        stamps: stamps(id, outline, width, w, extra),
    }
}

/// FNV-1a over a string, as [`super::grain::seed_of`].
fn seed(id: &str) -> u32 {
    super::grain::seed_of(id)
}

/// lowbias32, as the pencil grain.
fn mix(mut x: u32) -> u32 {
    x ^= x >> 16;
    x = x.wrapping_mul(0x7feb_352d);
    x ^= x >> 15;
    x = x.wrapping_mul(0x846c_a68b);
    x ^= x >> 16;
    x
}

fn unit(h: u32) -> f64 {
    f64::from(h >> 8) / 16_777_215.0
}

/// Pigment pools inside the outline: about one per width² of area, at
/// spots picked by the stroke's id, so the same stroke has the same pools
/// everywhere.
fn stamps(id: &str, outline: &[f32], width: f64, wet: f64, extra: f64) -> Vec<f32> {
    let poly: Vec<(f64, f64)> = outline
        .chunks_exact(2)
        .map(|c| (f64::from(c[0]), f64::from(c[1])))
        .filter(|p| p.0.is_finite() && p.1.is_finite())
        .collect();
    if poly.len() < 3 {
        return Vec::new();
    }
    let bbox = poly
        .iter()
        .fold([f64::MAX, f64::MAX, f64::MIN, f64::MIN], |b, p| {
            [b[0].min(p.0), b[1].min(p.1), b[2].max(p.0), b[3].max(p.1)]
        });
    let area = (0..poly.len())
        .map(|i| {
            let (a, b) = (poly[i], poly[(i + 1) % poly.len()]);
            a.0 * b.1 - b.0 * a.1
        })
        .sum::<f64>()
        .abs()
        / 2.0;
    let want = ((area / (width * width)).round() as usize).clamp(1, MAX_STAMPS);
    let s = seed(id);
    let mut out = Vec::with_capacity(want * 4);
    let mut i: u32 = 0;
    // Up to four tries per stamp to land inside the outline.
    while out.len() < want * 4 && (i as usize) < want * 4 {
        let hx = mix(s ^ mix(i.wrapping_mul(0x9e37_79b9)));
        let hy = mix(hx ^ 0x5bd1_e995);
        let hr = mix(hy ^ 0x2545_f491);
        let ha = mix(hr ^ 0x68e3_1da4);
        i += 1;
        let p = (
            bbox[0] + unit(hx) * (bbox[2] - bbox[0]),
            bbox[1] + unit(hy) * (bbox[3] - bbox[1]),
        );
        if !super::geometry::point_in_polygon(p, &poly) {
            continue;
        }
        let r = width * (0.15 + 0.25 * unit(hr));
        let a = (0.03 + 0.05 * unit(ha)) * (0.6 + 0.8 * wet) * extra;
        out.extend([p.0 as f32, p.1 as f32, r as f32, a as f32]);
    }
    out
}

/// The paper tile: [`TILE_SIZE`]² values 0 to 255, row by row, the same
/// bytes on every platform. Soft value noise on an 8 × 8 lattice plus a
/// fine grain, both wrapping at the tile's edge so it repeats without a
/// seam. Made here, so it is ours to ship (no outside image).
pub fn tile() -> Vec<u8> {
    const LATTICE: usize = 8;
    let step = TILE_SIZE / LATTICE;
    let lattice = |i: usize, j: usize| -> f64 {
        let (i, j) = ((i % LATTICE) as u32, (j % LATTICE) as u32);
        unit(mix(0x1f3a_5c7e
            ^ mix(
                i.wrapping_mul(0x27d4_eb2d) ^ mix(j.wrapping_add(0x1656_67b1))
            )))
    };
    let smooth = |t: f64| t * t * (3.0 - 2.0 * t);
    let mut out = Vec::with_capacity(TILE_SIZE * TILE_SIZE);
    for y in 0..TILE_SIZE {
        for x in 0..TILE_SIZE {
            let (ci, cj) = (x / step, y / step);
            let (fx, fy) = (
                smooth((x % step) as f64 / step as f64),
                smooth((y % step) as f64 / step as f64),
            );
            let top = lattice(ci, cj) * (1.0 - fx) + lattice(ci + 1, cj) * fx;
            let bottom = lattice(ci, cj + 1) * (1.0 - fx) + lattice(ci + 1, cj + 1) * fx;
            let soft = top * (1.0 - fy) + bottom * fy;
            let fine = unit(mix(
                0x7a1c_e3b5 ^ mix((x as u32) ^ mix(y as u32 ^ 0x3c6e_f372))
            ));
            let v = 0.65 * soft + 0.35 * fine;
            out.push((v * 255.0).round().clamp(0.0, 255.0) as u8);
        }
    }
    out
}

/// The tile's value (0 to 1) under the page point `(x, y)` pt.
pub fn tile_at(tile: &[u8], x_pt: f64, y_pt: f64) -> f64 {
    let n = TILE_SIZE as i64;
    let cx = ((x_pt / TILE_CELL_PT).floor() as i64).rem_euclid(n) as usize;
    let cy = ((y_pt / TILE_CELL_PT).floor() as i64).rem_euclid(n) as usize;
    f64::from(tile.get(cy * TILE_SIZE + cx).copied().unwrap_or(128)) / 255.0
}

/// How the texture changes the paint's alpha at a tile value `t`.
pub fn texture_factor(strength: f64, t: f64) -> f64 {
    (1.0 + strength * (t - 0.5) * 2.0).max(0.0)
}

// The reference render.

/// An alpha mask over an image of `w` × `h` pixels.
struct Mask {
    w: usize,
    h: usize,
    a: Vec<f32>,
}

impl Mask {
    fn new(w: usize, h: usize) -> Self {
        Mask {
            w,
            h,
            a: vec![0.0; w * h],
        }
    }

    /// The outline filled with the nonzero rule, 4 × 4 samples per pixel.
    fn fill(w: usize, h: usize, poly: &[(f64, f64)]) -> Self {
        let mut m = Mask::new(w, h);
        const SS: usize = 4;
        for y in 0..h {
            for sy in 0..SS {
                let py = y as f64 + (sy as f64 + 0.5) / SS as f64;
                // Crossings of this scanline with winding directions.
                let mut xs: Vec<(f64, i32)> = Vec::new();
                for i in 0..poly.len() {
                    let (a, b) = (poly[i], poly[(i + 1) % poly.len()]);
                    if (a.1 <= py) != (b.1 <= py) {
                        let t = (py - a.1) / (b.1 - a.1);
                        xs.push((a.0 + t * (b.0 - a.0), if b.1 > a.1 { 1 } else { -1 }));
                    }
                }
                xs.sort_by(|p, q| p.0.total_cmp(&q.0));
                let mut wind = 0;
                for k in 0..xs.len() {
                    wind += xs[k].1;
                    if wind != 0 && k + 1 < xs.len() {
                        let (x0, x1) = (xs[k].0, xs[k + 1].0);
                        for x in 0..w {
                            for sx in 0..SS {
                                let px = x as f64 + (sx as f64 + 0.5) / SS as f64;
                                if px >= x0 && px < x1 {
                                    m.a[y * w + x] += 1.0 / (SS * SS) as f32;
                                }
                            }
                        }
                    }
                }
            }
        }
        m
    }

    /// Three box blurs of radius about `sigma`: close to a Gaussian.
    fn blur(&mut self, sigma: f64) {
        if sigma < 0.5 {
            return;
        }
        let r = ((sigma * 3f64.sqrt()).round() as usize).max(1);
        for _ in 0..3 {
            self.box_pass(r, true);
            self.box_pass(r, false);
        }
    }

    fn box_pass(&mut self, r: usize, horizontal: bool) {
        let (outer, inner) = if horizontal {
            (self.h, self.w)
        } else {
            (self.w, self.h)
        };
        let at = |o: usize, i: usize| {
            if horizontal {
                o * self.w + i
            } else {
                i * self.w + o
            }
        };
        let mut out = vec![0.0f32; self.a.len()];
        let n = (2 * r + 1) as f32;
        for o in 0..outer {
            let mut sum = 0.0f32;
            for i in 0..=r.min(inner - 1) {
                sum += self.a[at(o, i)];
            }
            for i in 0..inner {
                out[at(o, i)] = sum / n;
                if i + r + 1 < inner {
                    sum += self.a[at(o, i + r + 1)];
                }
                if i >= r {
                    sum -= self.a[at(o, i - r)];
                }
            }
        }
        self.a = out;
    }
}

/// Distance from `p` to the polygon's edge.
fn edge_distance(p: (f64, f64), poly: &[(f64, f64)]) -> f64 {
    (0..poly.len())
        .map(|i| super::geometry::point_segment_distance(p, poly[i], poly[(i + 1) % poly.len()]))
        .fold(f64::MAX, f64::min)
}

/// The reference render (PEN-34 "Done when"): one watercolor stroke drawn
/// on white paper as RGBA bytes, `scale` pixels per pt, the image's top
/// left corner at the page point `origin`. Each app's render of the same
/// stroke must differ from it in under 2 % of the pixels.
pub fn reference_rgba(
    paint: &Paint,
    outline: &[f32],
    origin: (f64, f64),
    w: usize,
    h: usize,
    scale: f64,
) -> Vec<u8> {
    let poly: Vec<(f64, f64)> = outline
        .chunks_exact(2)
        .map(|c| {
            (
                (f64::from(c[0]) - origin.0) * scale,
                (f64::from(c[1]) - origin.1) * scale,
            )
        })
        .collect();
    let mut alpha = vec![0.0f64; w * h];
    if poly.len() >= 3 {
        let body = Mask::fill(w, h, &poly);
        let mut bleed = Mask::fill(w, h, &poly);
        bleed.blur(paint.bleed_pt * scale);
        // The edge: the band within edge_width/2 of the edge, inside, softened.
        let mut edge = Mask::new(w, h);
        let half = paint.edge_width_pt * scale / 2.0;
        if half > 0.0 {
            for y in 0..h {
                for x in 0..w {
                    if body.a[y * w + x] > 0.0 {
                        let d = edge_distance((x as f64 + 0.5, y as f64 + 0.5), &poly);
                        if d <= half * 2.0 {
                            edge.a[y * w + x] = body.a[y * w + x];
                        }
                    }
                }
            }
            edge.blur(half);
            for i in 0..edge.a.len() {
                edge.a[i] *= body.a[i];
            }
        }
        let mut stamps = Mask::new(w, h);
        for s in paint.stamps.chunks_exact(4) {
            let (cx, cy) = (
                (f64::from(s[0]) - origin.0) * scale,
                (f64::from(s[1]) - origin.1) * scale,
            );
            let r = f64::from(s[2]) * scale;
            let (x0, x1) = (
                ((cx - r).floor().max(0.0)) as usize,
                ((cx + r).ceil() as usize).min(w),
            );
            let (y0, y1) = (
                ((cy - r).floor().max(0.0)) as usize,
                ((cy + r).ceil() as usize).min(h),
            );
            for y in y0..y1 {
                for x in x0..x1 {
                    let d = (x as f64 + 0.5 - cx).hypot(y as f64 + 0.5 - cy);
                    if d <= r {
                        // Soft pools: full in the middle, nothing at the rim.
                        let k = 1.0 - d / r;
                        let a = f64::from(s[3]) * k;
                        let i = y * w + x;
                        stamps.a[i] = 1.0 - (1.0 - stamps.a[i]) * (1.0 - a as f32);
                    }
                }
            }
        }
        let tile = (paint.texture_strength > 0.0).then(tile);
        for y in 0..h {
            for x in 0..w {
                let i = y * w + x;
                let b = f64::from(body.a[i]);
                // Bleed only shows outside the body.
                let mut a = f64::from(bleed.a[i]) * paint.bleed_alpha * (1.0 - b);
                a = 1.0 - (1.0 - a) * (1.0 - b * paint.body_alpha);
                a = 1.0 - (1.0 - a) * (1.0 - f64::from(edge.a[i]) * paint.edge_alpha);
                a = 1.0 - (1.0 - a) * (1.0 - f64::from(stamps.a[i]) * b);
                if let Some(t) = &tile {
                    let page = (
                        origin.0 + (x as f64 + 0.5) / scale,
                        origin.1 + (y as f64 + 0.5) / scale,
                    );
                    a *= texture_factor(paint.texture_strength, tile_at(t, page.0, page.1));
                }
                alpha[i] = a.clamp(0.0, 1.0);
            }
        }
    }
    let hex = paint.color.trim_start_matches('#');
    let byte = |i: usize| {
        f64::from(u8::from_str_radix(hex.get(i..i + 2).unwrap_or("00"), 16).unwrap_or(0))
    };
    let (r, g, b) = (byte(0), byte(2), byte(4));
    let ca = if hex.len() >= 8 { byte(6) / 255.0 } else { 1.0 };
    let mut out = Vec::with_capacity(w * h * 4);
    for a in alpha {
        let a = a * ca;
        for c in [r, g, b] {
            out.push((255.0 * (1.0 - a) + c * a).round() as u8);
        }
        out.push(255);
    }
    out
}

/// The share of pixels (0 to 1) whose color differs by more than
/// `tolerance` (0 to 255, per channel) between two RGBA images of the
/// same size: the PEN-34 image diff.
pub fn image_diff(a: &[u8], b: &[u8], tolerance: u8) -> f64 {
    if a.len() != b.len() || a.is_empty() {
        return 1.0;
    }
    let differ = a
        .chunks_exact(4)
        .zip(b.chunks_exact(4))
        .filter(|(p, q)| {
            p.iter()
                .zip(q.iter())
                .any(|(x, y)| x.abs_diff(*y) > tolerance)
        })
        .count();
    differ as f64 / (a.len() / 4) as f64
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ink::{Color, InkPoint, Tool, geometry};

    fn style(wet: f64, texture: bool) -> StrokeStyle {
        let mut s = StrokeStyle::for_pen(Tool::Watercolor, Color::rgba(40, 110, 200, 255), 24.0);
        s.brush.extra.insert("wetness".into(), wet.into());
        s.brush.extra.insert("texture".into(), texture.into());
        s
    }

    fn line(y: f64) -> Vec<InkPoint> {
        (0..=60)
            .map(|i| InkPoint::new(20.0 + f64::from(i) * 2.0, y, i as u32 * 8).with_pressure(0.5))
            .collect()
    }

    fn outline(s: &StrokeStyle, y: f64) -> Vec<f32> {
        geometry::outline(s, &line(y), None)
    }

    #[test]
    fn wetter_paint_is_paler_runs_further_and_has_a_darker_rim() {
        let o = outline(&style(0.0, true), 50.0);
        let dry = paint(&style(0.0, true), "s-a", &o, Surface::default());
        let wet = paint(&style(1.0, true), "s-a", &o, Surface::default());
        assert!(wet.body_alpha < dry.body_alpha);
        assert!(wet.bleed_pt > dry.bleed_pt);
        assert!(wet.edge_alpha > dry.edge_alpha);
        assert_eq!(dry.texture_strength, 0.35);
        assert_eq!(
            paint(&style(0.5, false), "s-a", &o, Surface::default()).texture_strength,
            0.0
        );
        // Missing settings read as medium, texture on.
        let plain = StrokeStyle::for_pen(Tool::Watercolor, Color::rgba(0, 0, 0, 255), 10.0);
        assert_eq!(wetness(&plain.brush), DEFAULT_WETNESS);
        assert!(texture_on(&plain.brush));
    }

    #[test]
    fn e_ink_and_dark_pages() {
        let s = style(0.8, true);
        let o = outline(&s, 50.0);
        let e = paint(
            &s,
            "s-a",
            &o,
            Surface {
                dark_page: false,
                e_ink: true,
            },
        );
        assert_eq!(
            (e.edge_alpha, e.bleed_pt, e.texture_strength, e.stamps.len()),
            (0.0, 0.0, 0.0, 0)
        );
        let dark = paint(
            &s,
            "s-a",
            &o,
            Surface {
                dark_page: true,
                e_ink: false,
            },
        );
        assert_eq!(dark.color, "#89AFE1FF");
        assert_eq!(paint_color("#000000", true), "#737373FF");
    }

    #[test]
    fn the_same_stroke_has_the_same_pools_everywhere() {
        let s = style(0.5, true);
        let o = outline(&s, 50.0);
        let a = paint(&s, "s-01K9ZQ2V6Y3W4X5Z6A7B8C9D0E", &o, Surface::default());
        let b = paint(&s, "s-01K9ZQ2V6Y3W4X5Z6A7B8C9D0E", &o, Surface::default());
        let c = paint(&s, "s-01K9ZQ2V6Y3W4X5Z6A7B8C9D0F", &o, Surface::default());
        assert_eq!(a.stamps, b.stamps);
        assert_ne!(a.stamps, c.stamps);
        assert!(!a.stamps.is_empty() && a.stamps.len().is_multiple_of(4));
        let poly: Vec<(f64, f64)> = o
            .chunks_exact(2)
            .map(|c| (f64::from(c[0]), f64::from(c[1])))
            .collect();
        for st in a.stamps.chunks_exact(4) {
            assert!(geometry::point_in_polygon(
                (f64::from(st[0]), f64::from(st[1])),
                &poly
            ));
        }
    }

    #[test]
    fn the_tile_repeats_without_a_seam_and_has_fixed_values() {
        let t = tile();
        assert_eq!(t.len(), TILE_SIZE * TILE_SIZE);
        assert_eq!(t, tile());
        let mean = t.iter().map(|v| f64::from(*v)).sum::<f64>() / t.len() as f64;
        assert!((100.0..156.0).contains(&mean), "mean {mean}");
        // Wraps: one tile further on is the same cell.
        let span = TILE_SIZE as f64 * TILE_CELL_PT;
        assert_eq!(
            tile_at(&t, 10.0, 20.0),
            tile_at(&t, 10.0 + span, 20.0 - span)
        );
        // Neighbours across the seam differ no more than inside the tile.
        let jump = |a: usize, b: usize| i32::from(t[a]).abs_diff(i32::from(t[b]));
        let seam = (0..TILE_SIZE)
            .map(|y| jump(y * TILE_SIZE + TILE_SIZE - 1, y * TILE_SIZE))
            .max()
            .unwrap();
        let inside = (0..TILE_SIZE)
            .map(|y| jump(y * TILE_SIZE + 30, y * TILE_SIZE + 31))
            .max()
            .unwrap();
        assert!(seam <= inside.max(110), "seam {seam}, inside {inside}");
        // Fixed reference values: the apps get the tile from the core, and
        // these pin it so a change to the formula is noticed.
        assert_eq!([t[0], t[1], t[64], t[4095], t[2080]], REFERENCE_TILE);
    }

    const REFERENCE_TILE: [u8; 5] = [123, 117, 78, 81, 46];

    #[test]
    fn the_reference_render_shows_the_layers() {
        let s = style(0.5, false);
        let o = outline(&s, 50.0);
        let p = paint(&s, "s-a", &o, Surface::default());
        let (w, h) = (180, 100);
        let img = reference_rgba(&p, &o, (0.0, 0.0), w, h, 1.0);
        let px = |x: usize, y: usize| img[(y * w + x) * 4];
        // Paper outside, see-through paint inside, the rim darker than the
        // middle (lower red in a blue paint).
        assert_eq!(px(90, 5), 255);
        let middle = px(90, 50);
        let rim = px(90, 50 - (24.0 * 0.95 / 2.0) as usize + 1);
        assert!(middle < 250, "middle {middle}");
        assert!(rim < middle, "rim {rim} middle {middle}");
        // The bleed shows just outside the outline.
        let outside = px(90, 50 + 14);
        assert!(outside < 255, "{outside}");
    }

    #[test]
    fn two_strokes_build_up_where_they_cross_one_never_on_itself() {
        let s = style(0.5, false);
        let a = outline(&s, 50.0);
        let p = paint(&s, "s-a", &a, Surface::default());
        let (w, h) = (180, 100);
        let one = reference_rgba(&p, &a, (0.0, 0.0), w, h, 1.0);
        // A stroke that crosses itself: a loop over the same spot.
        let loop_pts: Vec<InkPoint> = (0..=120)
            .map(|i| {
                let t = f64::from(i) / 120.0 * std::f64::consts::TAU * 1.5;
                InkPoint::new(90.0 + 30.0 * t.cos(), 50.0 + 30.0 * t.sin(), i as u32 * 8)
                    .with_pressure(0.5)
            })
            .collect();
        let lo = geometry::outline(&s, &loop_pts, None);
        let lp = paint(&s, "s-b", &lo, Surface::default());
        let looped = reference_rgba(
            &Paint {
                stamps: Vec::new(),
                edge_alpha: 0.0,
                ..lp.clone()
            },
            &lo,
            (0.0, 0.0),
            w,
            h,
            1.0,
        );
        // The loop goes round one and a half times: its bottom half (90, 80)
        // is painted twice, its top (90, 20) once, and both look the same.
        let at = |img: &[u8], x: usize, y: usize| img[(y * w + x) * 4];
        assert!(at(&looped, 90, 80).abs_diff(at(&looped, 90, 20)) <= 2);
        assert!(at(&looped, 90, 80) < 250);
        // A second stroke over the first: darker where they cross.
        let both: Vec<u8> = one
            .chunks_exact(4)
            .zip(reference_rgba(&p, &a, (0.0, 0.0), w, h, 1.0).chunks_exact(4))
            .flat_map(|(x, y)| {
                // Multiply the two layers' paint over the paper.
                (0..4).map(move |k| ((u16::from(x[k]) * u16::from(y[k])) / 255) as u8)
            })
            .collect();
        assert!(at(&both, 90, 50) < at(&one, 90, 50));
    }

    #[test]
    fn image_diff_counts_differing_pixels() {
        let a = vec![255u8; 400];
        let mut b = a.clone();
        b[0] = 200;
        assert_eq!(image_diff(&a, &b, 8), 0.01);
        assert_eq!(image_diff(&a, &a, 0), 0.0);
        assert_eq!(image_diff(&a, &b[..8], 0), 1.0);
    }
}
