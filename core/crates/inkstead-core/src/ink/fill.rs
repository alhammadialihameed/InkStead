// SPDX-License-Identifier: GPL-3.0-or-later

//! Fill within lines (PEN-32): the highlighter paints a wide band that
//! stays inside the lines on the side where the pen started.
//!
//! How a fill is made, the same way on every platform:
//!
//! 1. The borders near the pen (visible strokes except highlights, the
//!    outlines of objects, and optionally a rendered PDF page) are drawn
//!    into a mask on a grid of square cells (1 pt, larger only for very
//!    big views).
//! 2. Gaps up to the gap setting are closed with thin bridges: from each
//!    end of a line to the nearest other ink (or a far part of the same
//!    line) when the paper between them is at most the gap wide. Lines
//!    keep their thickness and nothing else is closed.
//! 3. A 4-connected flood from the cell under the pen's first point gives
//!    the area on the starting side of the lines.
//! 4. The brush sweep (a disc of the brush width moved along the pen
//!    samples) is intersected with that area.
//! 5. The cells of the result are traced back into closed outlines (outer
//!    rings clockwise in page coordinates, holes the other way), the
//!    stairs are simplified away and the corners rounded once.
//!
//! Only integer cell work and plain IEEE arithmetic is involved, so the
//! same strokes give the same outlines on iPad, Android and HarmonyOS.
//!
//! The finished fill is a page object of type `fill` (see
//! `docs/formats/ink-format.md`): `color`, `opacity`, `paths` (one flat
//! `[x0, y0, x1, y1, ...]` list per ring, page coordinates as drawn) and
//! `bbox`, plus the base fields `x`, `y`, `w`, `h` and `rot` like every
//! object. Moving or scaling the object changes the base fields; the
//! stored paths are mapped from `bbox` to the current box.

use serde_json::{Value, json};

use crate::objects::{self as obj, ObjectJson};

type P = (f64, f64);

/// Points per millimetre.
pub const PT_PER_MM: f64 = 72.0 / 25.4;
/// Default brush width for fill (follows the highlighter width), mm.
pub const DEFAULT_WIDTH_MM: f64 = 12.0;
/// Default gap closing, mm.
pub const DEFAULT_GAP_MM: f64 = 2.0;
/// Largest gap closing the setting allows, mm.
pub const MAX_GAP_MM: f64 = 5.0;
/// Synced setting key of the gap closing, mm (a JSON number).
pub const GAP_KEY: &str = "pen.fillGapMm";
/// Default opacity of a fill.
pub const DEFAULT_OPACITY: f64 = 0.6;

/// Smallest cell, pt.
const MIN_CELL: f64 = 1.0;
/// Most cells along the longer side of the looked-at area.
const MAX_SIDE_CELLS: f64 = 2048.0;

/// Brush width and gap closing, in pt.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct FillSettings {
    /// Brush diameter, pt.
    pub width: f64,
    /// Gaps up to this size count as closed, pt.
    pub gap: f64,
}

impl Default for FillSettings {
    fn default() -> Self {
        FillSettings::from_mm(DEFAULT_WIDTH_MM, DEFAULT_GAP_MM)
    }
}

impl FillSettings {
    /// Settings from millimetres, as the panel shows them. The gap is
    /// clamped to 0..=5 mm and the width to at least 1 mm.
    pub fn from_mm(width_mm: f64, gap_mm: f64) -> Self {
        let width_mm = if width_mm.is_finite() {
            width_mm.max(1.0)
        } else {
            DEFAULT_WIDTH_MM
        };
        let gap_mm = if gap_mm.is_finite() {
            gap_mm.clamp(0.0, MAX_GAP_MM)
        } else {
            DEFAULT_GAP_MM
        };
        FillSettings {
            width: width_mm * PT_PER_MM,
            gap: gap_mm * PT_PER_MM,
        }
    }
}

/// A rendered picture whose dark or opaque pixels count as borders, for
/// example the lines of a PDF page (PEN-32 edge cases). Pixel `(i, j)`
/// covers `[x + i * scale, x + (i + 1) * scale)` horizontally, likewise
/// vertically.
#[derive(Clone, Debug, PartialEq)]
pub struct BorderImage {
    pub x: f64,
    pub y: f64,
    /// pt per pixel.
    pub scale: f64,
    pub width: u32,
    pub height: u32,
    /// One byte per pixel, row by row: 128 and above is a border.
    pub coverage: Vec<u8>,
}

/// Everything that holds paint back.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Borders {
    /// Filled polygons (nonzero rule), one or more rings each.
    pub(crate) shapes: Vec<Vec<Vec<P>>>,
    /// Rings that line ends may bridge to (object outlines).
    pub(crate) targets: Vec<Vec<P>>,
    /// Closed outlines that hold paint by their edge only (objects): paint
    /// can go inside them, but not across.
    pub(crate) edges: Vec<Vec<P>>,
    /// Centerlines of strokes with their half width: their ends bridge
    /// small gaps.
    pub(crate) lines: Vec<(Vec<P>, f64)>,
    pub(crate) images: Vec<BorderImage>,
}

impl Borders {
    pub fn new() -> Self {
        Self::default()
    }

    /// Adds a filled polygon given as one flat `[x0, y0, x1, y1, ...]`
    /// ring, like a stroke outline.
    pub fn add_outline(&mut self, flat: &[f32]) {
        let ring: Vec<P> = flat
            .chunks_exact(2)
            .map(|p| (f64::from(p[0]), f64::from(p[1])))
            .filter(|p| p.0.is_finite() && p.1.is_finite())
            .collect();
        if !ring.is_empty() {
            self.shapes.push(vec![ring]);
        }
    }

    /// Adds a filled polygon of one or more rings, like an object's
    /// outline. Line ends nearby bridge to its edge.
    pub fn add_rings(&mut self, rings: Vec<Vec<P>>) {
        let rings: Vec<Vec<P>> = rings.into_iter().filter(|r| !r.is_empty()).collect();
        if !rings.is_empty() {
            self.targets
                .extend(rings.iter().filter(|r| r.len() >= 2).cloned());
            self.shapes.push(rings);
        }
    }

    /// Adds a closed outline that holds paint by its edge only, like a text
    /// box, an image or a sticker (PEN-32): a fill started inside stays
    /// inside, one started outside goes around.
    pub fn add_edge(&mut self, ring: Vec<P>) {
        let ring: Vec<P> = ring
            .into_iter()
            .filter(|p| p.0.is_finite() && p.1.is_finite())
            .collect();
        if ring.len() >= 2 {
            self.targets.push(ring.clone());
            self.edges.push(ring);
        }
    }

    /// Adds the centerline of a stroke (with half its width, pt), whose
    /// ends close gaps. The stroke's outline goes in with
    /// [`Borders::add_outline`].
    pub fn add_line(&mut self, centerline: &[P], half_width: f64) {
        let line: Vec<P> = centerline
            .iter()
            .copied()
            .filter(|p| p.0.is_finite() && p.1.is_finite())
            .collect();
        if !line.is_empty() {
            self.lines.push((
                line,
                if half_width.is_finite() {
                    half_width.max(0.0)
                } else {
                    0.0
                },
            ));
        }
    }

    pub fn add_image(&mut self, image: BorderImage) {
        if image.scale > 0.0
            && image.scale.is_finite()
            && image.coverage.len() >= image.width as usize * image.height as usize
        {
            self.images.push(image);
        }
    }

    pub fn is_empty(&self) -> bool {
        self.shapes.is_empty()
            && self.images.is_empty()
            && self.lines.is_empty()
            && self.edges.is_empty()
    }
}

/// The square cells a fill is worked out on.
#[derive(Clone, Copy, Debug, PartialEq)]
struct Grid {
    x0: f64,
    y0: f64,
    cell: f64,
    w: usize,
    h: usize,
}

impl Grid {
    fn new(region: [f64; 4]) -> Option<Grid> {
        let (rw, rh) = (region[2] - region[0], region[3] - region[1]);
        if !(rw.is_finite() && rh.is_finite() && rw > 0.0 && rh > 0.0) {
            return None;
        }
        let cell = MIN_CELL.max(rw.max(rh) / MAX_SIDE_CELLS);
        Some(Grid {
            x0: region[0],
            y0: region[1],
            cell,
            w: ((rw / cell).ceil() as usize).max(1),
            h: ((rh / cell).ceil() as usize).max(1),
        })
    }

    fn len(&self) -> usize {
        self.w * self.h
    }

    fn idx(&self, i: usize, j: usize) -> usize {
        j * self.w + i
    }

    /// The cell holding `p`, which may lie outside the grid.
    fn cell_of(&self, p: P) -> (i64, i64) {
        (
            ((p.0 - self.x0) / self.cell).floor() as i64,
            ((p.1 - self.y0) / self.cell).floor() as i64,
        )
    }

    fn inside(&self, i: i64, j: i64) -> bool {
        i >= 0 && j >= 0 && (i as usize) < self.w && (j as usize) < self.h
    }

    fn center(&self, i: usize, j: usize) -> P {
        (
            self.x0 + (i as f64 + 0.5) * self.cell,
            self.y0 + (j as f64 + 0.5) * self.cell,
        )
    }

    fn corner(&self, vi: usize, vj: usize) -> P {
        (
            self.x0 + vi as f64 * self.cell,
            self.y0 + vj as f64 * self.cell,
        )
    }
}

/// Fills the cells whose centers lie inside the rings (nonzero rule).
fn fill_rings(grid: &Grid, rings: &[Vec<P>], mask: &mut [bool]) {
    let mut bbox: Option<[f64; 4]> = None;
    for p in rings.iter().flatten() {
        let b = bbox.get_or_insert([p.0, p.1, p.0, p.1]);
        b[0] = b[0].min(p.0);
        b[1] = b[1].min(p.1);
        b[2] = b[2].max(p.0);
        b[3] = b[3].max(p.1);
    }
    let Some(b) = bbox else { return };
    let j_from = (((b[1] - grid.y0) / grid.cell - 0.5).ceil().max(0.0)) as usize;
    let j_to_f = ((b[3] - grid.y0) / grid.cell - 0.5).floor();
    if j_to_f < 0.0 {
        return;
    }
    let j_to = (j_to_f as usize).min(grid.h.saturating_sub(1));
    let mut xs: Vec<(f64, i32)> = Vec::new();
    for j in j_from..=j_to {
        if j >= grid.h {
            break;
        }
        let y = grid.y0 + (j as f64 + 0.5) * grid.cell;
        xs.clear();
        for ring in rings {
            let n = ring.len();
            if n < 3 {
                continue;
            }
            for k in 0..n {
                let a = ring[k];
                let c = ring[(k + 1) % n];
                if (a.1 <= y && y < c.1) || (c.1 <= y && y < a.1) {
                    let x = a.0 + (y - a.1) * (c.0 - a.0) / (c.1 - a.1);
                    xs.push((x, if a.1 < c.1 { 1 } else { -1 }));
                }
            }
        }
        xs.sort_by(|p, q| p.0.total_cmp(&q.0).then(p.1.cmp(&q.1)));
        // Fill the spans where the winding number is not zero.
        let mut wind = 0;
        let mut start = 0.0;
        for &(x, d) in &xs {
            let before = wind;
            wind += d;
            if before == 0 && wind != 0 {
                start = x;
            } else if before != 0 && wind == 0 {
                let i0 = ((start - grid.x0) / grid.cell - 0.5).ceil().max(0.0);
                let i1 = ((x - grid.x0) / grid.cell - 0.5).ceil().min(grid.w as f64);
                if i1 > i0 {
                    let row = j * grid.w;
                    for i in i0 as usize..i1 as usize {
                        mask[row + i] = true;
                    }
                }
            }
        }
    }
}

/// Marks every cell the segment `a`-`b` passes through, so a line thinner
/// than a cell still closes.
fn mark_segment(grid: &Grid, mask: &mut [bool], a: P, b: P) {
    let ax = (a.0 - grid.x0) / grid.cell;
    let ay = (a.1 - grid.y0) / grid.cell;
    let bx = (b.0 - grid.x0) / grid.cell;
    let by = (b.1 - grid.y0) / grid.cell;
    if !(ax.is_finite() && ay.is_finite() && bx.is_finite() && by.is_finite()) {
        return;
    }
    // Skip segments far outside the grid.
    let (w, h) = (grid.w as f64, grid.h as f64);
    if (ax < -1.0 && bx < -1.0)
        || (ay < -1.0 && by < -1.0)
        || (ax > w + 1.0 && bx > w + 1.0)
        || (ay > h + 1.0 && by > h + 1.0)
    {
        return;
    }
    let mut i = ax.floor() as i64;
    let mut j = ay.floor() as i64;
    let ie = bx.floor() as i64;
    let je = by.floor() as i64;
    let (dx, dy) = (bx - ax, by - ay);
    let si: i64 = if dx > 0.0 { 1 } else { -1 };
    let sj: i64 = if dy > 0.0 { 1 } else { -1 };
    let tdx = if dx != 0.0 {
        (1.0 / dx).abs()
    } else {
        f64::INFINITY
    };
    let tdy = if dy != 0.0 {
        (1.0 / dy).abs()
    } else {
        f64::INFINITY
    };
    let mut tmx = if dx > 0.0 {
        (i as f64 + 1.0 - ax) / dx
    } else if dx < 0.0 {
        (i as f64 - ax) / dx
    } else {
        f64::INFINITY
    };
    let mut tmy = if dy > 0.0 {
        (j as f64 + 1.0 - ay) / dy
    } else if dy < 0.0 {
        (j as f64 - ay) / dy
    } else {
        f64::INFINITY
    };
    let steps = (ie - i).abs() + (je - j).abs();
    let mut set = |i: i64, j: i64| {
        if grid.inside(i, j) {
            mask[grid.idx(i as usize, j as usize)] = true;
        }
    };
    set(i, j);
    for _ in 0..steps.min(1 << 20) {
        if tmx < tmy {
            i += si;
            tmx += tdx;
        } else {
            j += sj;
            tmy += tdy;
        }
        set(i, j);
    }
}

/// The border mask of `borders` on `grid`, before gap closing.
fn border_mask(grid: &Grid, borders: &Borders) -> Vec<bool> {
    let mut mask = vec![false; grid.len()];
    let gb = [
        grid.x0 - grid.cell,
        grid.y0 - grid.cell,
        grid.x0 + (grid.w as f64 + 1.0) * grid.cell,
        grid.y0 + (grid.h as f64 + 1.0) * grid.cell,
    ];
    for rings in &borders.shapes {
        let mut b = [
            f64::INFINITY,
            f64::INFINITY,
            f64::NEG_INFINITY,
            f64::NEG_INFINITY,
        ];
        for p in rings.iter().flatten() {
            b = [b[0].min(p.0), b[1].min(p.1), b[2].max(p.0), b[3].max(p.1)];
        }
        if b[2] < gb[0] || b[0] > gb[2] || b[3] < gb[1] || b[1] > gb[3] {
            continue;
        }
        fill_rings(grid, rings, &mut mask);
        for ring in rings {
            let n = ring.len();
            if n == 1 {
                mark_segment(grid, &mut mask, ring[0], ring[0]);
            }
            for k in 0..n {
                if n >= 2 {
                    mark_segment(grid, &mut mask, ring[k], ring[(k + 1) % n]);
                }
            }
        }
    }
    for ring in &borders.edges {
        let n = ring.len();
        for k in 0..n {
            mark_segment(grid, &mut mask, ring[k], ring[(k + 1) % n]);
        }
    }
    for img in &borders.images {
        for j in 0..grid.h {
            for i in 0..grid.w {
                let (cx, cy) = grid.center(i, j);
                let px = ((cx - img.x) / img.scale).floor();
                let py = ((cy - img.y) / img.scale).floor();
                if px >= 0.0 && py >= 0.0 && px < f64::from(img.width) && py < f64::from(img.height)
                {
                    let k = py as usize * img.width as usize + px as usize;
                    if img.coverage[k] >= 128 {
                        mask[grid.idx(i, j)] = true;
                    }
                }
            }
        }
    }
    mask
}

/// Thin bridges that close gaps up to `gap` (pt of paper between ink):
/// from every end of a line to the nearest ink of another line, of an
/// object outline, or of a part of the same line far enough along it.
fn bridges(borders: &Borders, area: [f64; 4], gap: f64) -> Vec<(P, P)> {
    if gap <= 0.0 || borders.lines.is_empty() {
        return Vec::new();
    }
    // Segments: (owner, arc length at the start, a, b, half width).
    // Owner `usize::MAX` is an object outline.
    struct Seg {
        owner: usize,
        s0: f64,
        a: P,
        b: P,
        hw: f64,
    }
    let max_hw = borders.lines.iter().map(|l| l.1).fold(0.0, f64::max);
    let reach = gap + 2.0 * max_hw + 1.0;
    let near_area = |p: P| {
        p.0 >= area[0] - reach
            && p.1 >= area[1] - reach
            && p.0 <= area[2] + reach
            && p.1 <= area[3] + reach
    };
    let mut segs: Vec<Seg> = Vec::new();
    for (k, (line, hw)) in borders.lines.iter().enumerate() {
        let mut s0 = 0.0;
        for w in line.windows(2) {
            let len = (w[1].0 - w[0].0).hypot(w[1].1 - w[0].1);
            if near_area(w[0]) || near_area(w[1]) {
                segs.push(Seg {
                    owner: k,
                    s0,
                    a: w[0],
                    b: w[1],
                    hw: *hw,
                });
            }
            s0 += len;
        }
        if line.len() == 1 && near_area(line[0]) {
            segs.push(Seg {
                owner: k,
                s0: 0.0,
                a: line[0],
                b: line[0],
                hw: *hw,
            });
        }
    }
    for ring in &borders.targets {
        let n = ring.len();
        for i in 0..n {
            let (a, b) = (ring[i], ring[(i + 1) % n]);
            if near_area(a) || near_area(b) {
                segs.push(Seg {
                    owner: usize::MAX,
                    s0: 0.0,
                    a,
                    b,
                    hw: 0.0,
                });
            }
        }
    }
    // A bucket grid over the segments.
    let bucket = reach.max(8.0);
    let key = |p: P| ((p.0 / bucket).floor() as i64, (p.1 / bucket).floor() as i64);
    let mut buckets: std::collections::HashMap<(i64, i64), Vec<usize>> =
        std::collections::HashMap::new();
    for (i, sg) in segs.iter().enumerate() {
        let lo = key((sg.a.0.min(sg.b.0), sg.a.1.min(sg.b.1)));
        let hi = key((sg.a.0.max(sg.b.0), sg.a.1.max(sg.b.1)));
        for bj in lo.1..=hi.1 {
            for bi in lo.0..=hi.0 {
                buckets.entry((bi, bj)).or_default().push(i);
            }
        }
    }
    let mut out = Vec::new();
    for (k, (line, hw)) in borders.lines.iter().enumerate() {
        let total: f64 = line
            .windows(2)
            .map(|w| (w[1].0 - w[0].0).hypot(w[1].1 - w[0].1))
            .sum();
        // The same line only counts this far along from the end.
        let skip = 2.0 * gap + 4.0 * hw + 2.0;
        let ends: &[(P, f64)] = &[(line[0], 0.0), (*line.last().unwrap_or(&line[0]), total)];
        for &(e, at) in ends.iter().take(if line.len() > 1 { 2 } else { 1 }) {
            if !near_area(e) {
                continue;
            }
            let (ci, cj) = key(e);
            let mut best: Option<(f64, usize, P)> = None;
            for bj in cj - 1..=cj + 1 {
                for bi in ci - 1..=ci + 1 {
                    let Some(list) = buckets.get(&(bi, bj)) else {
                        continue;
                    };
                    for &i in list {
                        let sg = &segs[i];
                        let q = closest_on_segment(e, sg.a, sg.b);
                        let d = (q.0 - e.0).hypot(q.1 - e.1);
                        if d - hw - sg.hw > gap {
                            continue;
                        }
                        if sg.owner == k {
                            let along = sg.s0 + (q.0 - sg.a.0).hypot(q.1 - sg.a.1);
                            if (along - at).abs() < skip.max(d * 3.0) {
                                continue;
                            }
                        }
                        let better = match best {
                            None => true,
                            Some((bd, bi2, _)) => d < bd || (d == bd && i < bi2),
                        };
                        if better {
                            best = Some((d, i, q));
                        }
                    }
                }
            }
            if let Some((_, _, q)) = best {
                out.push((e, q));
            }
        }
    }
    out
}

fn closest_on_segment(p: P, a: P, b: P) -> P {
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let l2 = dx * dx + dy * dy;
    if l2 == 0.0 {
        return a;
    }
    let t = (((p.0 - a.0) * dx + (p.1 - a.1) * dy) / l2).clamp(0.0, 1.0);
    (a.0 + t * dx, a.1 + t * dy)
}

/// The free area connected to `start` (4-connected), or an empty mask when
/// the start is on a line and no free cell is near.
fn flood(grid: &Grid, blocked: &[bool], start: P, search: usize) -> Vec<bool> {
    let mut region = vec![false; grid.len()];
    let (si, sj) = grid.cell_of(start);
    // The pen may start on a line: take the nearest free cell in a small
    // square ring search, rows first, so every platform picks the same.
    let mut seed = None;
    'search: for r in 0..=search as i64 {
        for dj in -r..=r {
            for di in -r..=r {
                if di.abs() != r && dj.abs() != r {
                    continue;
                }
                let (i, j) = (si + di, sj + dj);
                if grid.inside(i, j) && !blocked[grid.idx(i as usize, j as usize)] {
                    seed = Some(grid.idx(i as usize, j as usize));
                    break 'search;
                }
            }
        }
    }
    let Some(seed) = seed else { return region };
    let mut queue = vec![seed];
    region[seed] = true;
    while let Some(k) = queue.pop() {
        let (i, j) = (k % grid.w, k / grid.w);
        let mut visit = |n: usize| {
            if !region[n] && !blocked[n] {
                region[n] = true;
                queue.push(n);
            }
        };
        if i > 0 {
            visit(k - 1);
        }
        if i + 1 < grid.w {
            visit(k + 1);
        }
        if j > 0 {
            visit(k - grid.w);
        }
        if j + 1 < grid.h {
            visit(k + grid.w);
        }
    }
    // Reach one cell under the lines, so no paper shows between the paint
    // and the ink.
    let mut under = Vec::new();
    for k in 0..region.len() {
        if region[k] || !blocked[k] {
            continue;
        }
        let (i, j) = (k % grid.w, k / grid.w);
        let near = (i > 0 && region[k - 1])
            || (i + 1 < grid.w && region[k + 1])
            || (j > 0 && region[k - grid.w])
            || (j + 1 < grid.h && region[k + grid.w]);
        if near {
            under.push(k);
        }
    }
    for k in under {
        region[k] = true;
    }
    region
}

fn segment_distance(p: P, a: P, b: P) -> f64 {
    crate::ink::geometry::point_segment_distance(p, a, b)
}

/// Marks the cells whose centers lie within `r` of the segment `a`-`b`.
/// Returns the touched cell box `[i0, j0, i1, j1]` (inclusive) or `None`.
fn mark_capsule(grid: &Grid, mask: &mut [bool], a: P, b: P, r: f64) -> Option<[usize; 4]> {
    let lo = (a.0.min(b.0) - r, a.1.min(b.1) - r);
    let hi = (a.0.max(b.0) + r, a.1.max(b.1) + r);
    let i0 = (((lo.0 - grid.x0) / grid.cell - 0.5).ceil()).max(0.0);
    let j0 = (((lo.1 - grid.y0) / grid.cell - 0.5).ceil()).max(0.0);
    let i1 = (((hi.0 - grid.x0) / grid.cell - 0.5).floor()).min(grid.w as f64 - 1.0);
    let j1 = (((hi.1 - grid.y0) / grid.cell - 0.5).floor()).min(grid.h as f64 - 1.0);
    if !(i0 <= i1 && j0 <= j1) {
        return None;
    }
    let (i0, j0, i1, j1) = (i0 as usize, j0 as usize, i1 as usize, j1 as usize);
    for j in j0..=j1 {
        for i in i0..=i1 {
            if segment_distance(grid.center(i, j), a, b) <= r {
                mask[grid.idx(i, j)] = true;
            }
        }
    }
    Some([i0, j0, i1, j1])
}

/// Traces the boundary of the `true` cells inside the cell box `cb`
/// (inclusive) into closed rings of grid corners. Outer rings run
/// clockwise on screen (y down), holes the other way. Diagonal neighbours
/// stay apart, matching the 4-connected flood.
fn trace(grid: &Grid, cells: &dyn Fn(usize, usize) -> bool, cb: [usize; 4]) -> Vec<Vec<P>> {
    let [ci0, cj0, ci1, cj1] = cb;
    let vw = ci1 - ci0 + 2;
    let vh = cj1 - cj0 + 2;
    let vid = |vi: usize, vj: usize| (vj - cj0) * vw + (vi - ci0);
    let at = |i: i64, j: i64| -> bool {
        i >= ci0 as i64
            && j >= cj0 as i64
            && i <= ci1 as i64
            && j <= cj1 as i64
            && cells(i as usize, j as usize)
    };
    // Directed edges, inside on the right when walking.
    let mut edges: Vec<(usize, usize, i8, i8)> = Vec::new(); // (from vertex, to vertex, dx, dy)
    for j in cj0..=cj1 {
        for i in ci0..=ci1 {
            if !cells(i, j) {
                continue;
            }
            let (ii, jj) = (i as i64, j as i64);
            if !at(ii, jj - 1) {
                edges.push((vid(i, j), vid(i + 1, j), 1, 0));
            }
            if !at(ii + 1, jj) {
                edges.push((vid(i + 1, j), vid(i + 1, j + 1), 0, 1));
            }
            if !at(ii, jj + 1) {
                edges.push((vid(i + 1, j + 1), vid(i, j + 1), -1, 0));
            }
            if !at(ii - 1, jj) {
                edges.push((vid(i, j + 1), vid(i, j), 0, -1));
            }
        }
    }
    let none = u32::MAX;
    let mut out = vec![[none, none]; vw * vh];
    for (k, e) in edges.iter().enumerate() {
        let slot = &mut out[e.0];
        if slot[0] == none {
            slot[0] = k as u32;
        } else {
            slot[1] = k as u32;
        }
    }
    let mut used = vec![false; edges.len()];
    let mut rings = Vec::new();
    for first in 0..edges.len() {
        if used[first] {
            continue;
        }
        let mut ring_v: Vec<usize> = Vec::new();
        let mut k = first;
        loop {
            used[k] = true;
            let (from, to, dx, dy) = edges[k];
            ring_v.push(from);
            let slot = out[to];
            let next = if slot[1] == none {
                slot[0]
            } else {
                // A saddle: turn right, toward the inside, so cells that
                // only touch at a corner stay separate rings.
                let right = (-dy, dx);
                let a = slot[0] as usize;
                if (edges[a].2, edges[a].3) == right {
                    slot[0]
                } else {
                    slot[1]
                }
            };
            if next == none || used[next as usize] {
                break;
            }
            k = next as usize;
        }
        // Keep only the corners.
        let n = ring_v.len();
        if n < 4 {
            continue;
        }
        let pos = |v: usize| (v % vw + ci0, v / vw + cj0);
        let mut ring = Vec::with_capacity(n / 2);
        for m in 0..n {
            let p = pos(ring_v[(m + n - 1) % n]);
            let c = pos(ring_v[m]);
            let q = pos(ring_v[(m + 1) % n]);
            let d1 = (c.0 as i64 - p.0 as i64, c.1 as i64 - p.1 as i64);
            let d2 = (q.0 as i64 - c.0 as i64, q.1 as i64 - c.1 as i64);
            if d1 != d2 {
                ring.push(grid.corner(c.0, c.1));
            }
        }
        if ring.len() >= 3 {
            rings.push(ring);
        }
    }
    rings
}

/// Signed area (positive for clockwise on screen, y down).
pub fn ring_area(ring: &[P]) -> f64 {
    let n = ring.len();
    let mut a = 0.0;
    for k in 0..n {
        let p = ring[k];
        let q = ring[(k + 1) % n];
        a += p.0 * q.1 - q.0 * p.1;
    }
    a / 2.0
}

fn douglas_peucker(points: &[P], tol: f64, out: &mut Vec<P>) {
    // `points` includes both ends; `out` gets all but the last.
    if points.len() < 3 {
        out.push(points[0]);
        return;
    }
    let (a, b) = (points[0], points[points.len() - 1]);
    let mut far = 0;
    let mut far_d = -1.0;
    for (k, &p) in points.iter().enumerate().take(points.len() - 1).skip(1) {
        let d = segment_distance(p, a, b);
        if d > far_d {
            far_d = d;
            far = k;
        }
    }
    if far_d <= tol {
        out.push(a);
    } else {
        douglas_peucker(&points[..=far], tol, out);
        douglas_peucker(&points[far..], tol, out);
    }
}

/// Removes the stairs of a traced ring and rounds its corners once.
fn smooth(ring: &[P], cell: f64) -> Vec<P> {
    let n = ring.len();
    if n < 3 {
        return ring.to_vec();
    }
    // Split at the point farthest from the first one.
    let mut far = 0;
    let mut far_d = -1.0;
    for (k, p) in ring.iter().enumerate() {
        let d = (p.0 - ring[0].0).hypot(p.1 - ring[0].1);
        if d > far_d {
            far_d = d;
            far = k;
        }
    }
    let tol = 0.75 * cell;
    let mut simple = Vec::new();
    if far == 0 {
        return ring.to_vec();
    }
    douglas_peucker(&ring[..=far], tol, &mut simple);
    let mut back: Vec<P> = ring[far..].to_vec();
    back.push(ring[0]);
    douglas_peucker(&back, tol, &mut simple);
    if simple.len() < 3 {
        return ring.to_vec();
    }
    // One round of corner cutting (Chaikin).
    let m = simple.len();
    let mut out = Vec::with_capacity(m * 2);
    for k in 0..m {
        let p = simple[k];
        let q = simple[(k + 1) % m];
        out.push((0.75 * p.0 + 0.25 * q.0, 0.75 * p.1 + 0.25 * q.1));
        out.push((0.25 * p.0 + 0.75 * q.0, 0.25 * p.1 + 0.75 * q.1));
    }
    out
}

/// Traces, simplifies and drops specks smaller than two cells.
fn outlines(grid: &Grid, cells: &dyn Fn(usize, usize) -> bool, cb: [usize; 4]) -> Vec<Vec<P>> {
    trace(grid, cells, cb)
        .into_iter()
        .filter(|r| ring_area(r).abs() >= 2.0 * grid.cell * grid.cell)
        .map(|r| smooth(&r, grid.cell))
        .collect()
}

/// A fill being drawn: the area on the starting side of the lines is
/// worked out once at pen-down; every new pen sample only adds to the
/// brush sweep.
#[derive(Clone, Debug)]
pub struct FillSession {
    grid: Option<Grid>,
    region: Vec<bool>,
    sweep: Vec<bool>,
    /// Touched cells, `[i0, j0, i1, j1]`.
    swept: Option<[usize; 4]>,
    radius: f64,
    last: Option<P>,
}

impl FillSession {
    /// Starts a fill at `start` (the pen's first point). `area` is the part
    /// of the page looked at: the visible view plus a margin.
    pub fn new(borders: &Borders, start: P, settings: &FillSettings, area: [f64; 4]) -> Self {
        let radius = settings.width.max(PT_PER_MM) / 2.0;
        let Some(grid) = Grid::new(area) else {
            return FillSession {
                grid: None,
                region: Vec::new(),
                sweep: Vec::new(),
                swept: None,
                radius,
                last: None,
            };
        };
        let mut blocked = border_mask(&grid, borders);
        for (a, b) in bridges(borders, area, settings.gap.max(0.0)) {
            mark_segment(&grid, &mut blocked, a, b);
        }
        let search = ((2.0 * PT_PER_MM / grid.cell).ceil() as usize + 2).min(64);
        let region = flood(&grid, &blocked, start, search);
        FillSession {
            grid: Some(grid),
            sweep: vec![false; grid.len()],
            region,
            swept: None,
            radius,
            last: None,
        }
    }

    /// Adds pen samples (page coordinates, in order).
    pub fn add_points(&mut self, points: &[P]) {
        let Some(grid) = self.grid else { return };
        for &p in points {
            if !(p.0.is_finite() && p.1.is_finite()) {
                continue;
            }
            let a = self.last.unwrap_or(p);
            if let Some(b) = mark_capsule(&grid, &mut self.sweep, a, p, self.radius) {
                self.swept = Some(match self.swept {
                    None => b,
                    Some(s) => [
                        s[0].min(b[0]),
                        s[1].min(b[1]),
                        s[2].max(b[2]),
                        s[3].max(b[3]),
                    ],
                });
            }
            self.last = Some(p);
        }
    }

    /// The fill so far as closed rings in page coordinates (outer rings
    /// clockwise on screen, holes the other way). Empty when nothing is
    /// painted.
    pub fn outline(&self) -> Vec<Vec<P>> {
        let (Some(grid), Some(cb)) = (self.grid, self.swept) else {
            return Vec::new();
        };
        let cells = |i: usize, j: usize| {
            let k = grid.idx(i, j);
            self.sweep[k] && self.region[k]
        };
        outlines(&grid, &cells, cb)
    }

    /// Whether the pen started in a place it can paint.
    pub fn can_paint(&self) -> bool {
        self.region.iter().any(|&r| r)
    }
}

/// Rings as the flat list the apps draw: `[x0, y0, x1, y1, ...]` per ring,
/// rings separated by one `NaN, NaN` pair. Fill with the nonzero rule.
pub fn flat_rings(rings: &[Vec<P>]) -> Vec<f32> {
    let mut out = Vec::new();
    for (k, ring) in rings.iter().enumerate() {
        if k > 0 {
            out.push(f32::NAN);
            out.push(f32::NAN);
        }
        for p in ring {
            out.push(p.0 as f32);
            out.push(p.1 as f32);
        }
    }
    out
}

/// Splits a flat list from [`flat_rings`] back into rings.
pub fn rings_from_flat(flat: &[f32]) -> Vec<Vec<P>> {
    let mut rings = Vec::new();
    let mut ring = Vec::new();
    for p in flat.chunks_exact(2) {
        if p[0].is_nan() || p[1].is_nan() {
            if !ring.is_empty() {
                rings.push(std::mem::take(&mut ring));
            }
        } else {
            ring.push((f64::from(p[0]), f64::from(p[1])));
        }
    }
    if !ring.is_empty() {
        rings.push(ring);
    }
    rings
}

fn rings_bbox(rings: &[Vec<P>]) -> Option<[f64; 4]> {
    let mut b: Option<[f64; 4]> = None;
    for p in rings.iter().flatten() {
        let v = b.get_or_insert([p.0, p.1, p.0, p.1]);
        *v = [v[0].min(p.0), v[1].min(p.1), v[2].max(p.0), v[3].max(p.1)];
    }
    b
}

/// The JSON of a new fill object (without `id`, `layer` and `z`, which the
/// page adds). `None` when there is nothing to fill.
pub fn fill_object(rings: &[Vec<P>], color: &str, opacity: f64) -> Option<ObjectJson> {
    let rings: Vec<&Vec<P>> = rings.iter().filter(|r| r.len() >= 3).collect();
    if rings.is_empty() {
        return None;
    }
    let owned: Vec<Vec<P>> = rings.iter().map(|r| r.to_vec()).collect();
    let b = rings_bbox(&owned)?;
    let paths: Vec<Value> = owned
        .iter()
        .map(|r| {
            Value::Array(
                r.iter()
                    .flat_map(|p| [obj::num(p.0), obj::num(p.1)])
                    .collect(),
            )
        })
        .collect();
    let bbox = [
        obj::num(b[0]),
        obj::num(b[1]),
        obj::num(b[2]),
        obj::num(b[3]),
    ];
    let opacity = if opacity.is_finite() {
        opacity.clamp(0.0, 1.0)
    } else {
        DEFAULT_OPACITY
    };
    let mut o = ObjectJson::new();
    o.insert("type".into(), json!("fill"));
    o.insert("color".into(), json!(color));
    o.insert("opacity".into(), obj::num(opacity));
    o.insert("paths".into(), Value::Array(paths));
    o.insert("bbox".into(), Value::Array(bbox.to_vec()));
    // The box starts as the stored bbox, read back the way it is stored.
    let rb = stored_bbox(&o).unwrap_or(b);
    o.insert("x".into(), obj::num(rb[0]));
    o.insert("y".into(), obj::num(rb[1]));
    o.insert("w".into(), obj::num(rb[2] - rb[0]));
    o.insert("h".into(), obj::num(rb[3] - rb[1]));
    Some(o)
}

fn stored_bbox(o: &ObjectJson) -> Option<[f64; 4]> {
    let a = o.get("bbox")?.as_array()?;
    if a.len() != 4 {
        return None;
    }
    let v: Vec<f64> = a.iter().filter_map(Value::as_f64).collect();
    (v.len() == 4 && v.iter().all(|x| x.is_finite())).then(|| [v[0], v[1], v[2], v[3]])
}

/// The stored rings, as drawn.
fn stored_rings(o: &ObjectJson) -> Vec<Vec<P>> {
    let Some(paths) = o.get("paths").and_then(Value::as_array) else {
        return Vec::new();
    };
    paths
        .iter()
        .filter_map(Value::as_array)
        .map(|a| {
            let v: Vec<f64> = a.iter().filter_map(Value::as_f64).collect();
            v.chunks_exact(2)
                .map(|p| (p[0], p[1]))
                .filter(|p| p.0.is_finite() && p.1.is_finite())
                .collect::<Vec<P>>()
        })
        .filter(|r| r.len() >= 3)
        .collect()
}

/// The rings of a fill object where it is now: the stored paths mapped
/// from `bbox` to the object's box, then turned by `rot` around its
/// center.
pub fn rings_of(o: &ObjectJson) -> Vec<Vec<P>> {
    let rings = stored_rings(o);
    let Some(b) = stored_bbox(o).or_else(|| rings_bbox(&rings)) else {
        return rings;
    };
    let (x, y, w, h) = obj::rect_of(o);
    let (bw, bh) = (b[2] - b[0], b[3] - b[1]);
    let sx = if bw > 0.0 { w / bw } else { 1.0 };
    let sy = if bh > 0.0 { h / bh } else { 1.0 };
    let rot = obj::rotation(o).to_radians();
    let (s, c) = rot.sin_cos();
    let center = (x + w / 2.0, y + h / 2.0);
    let turned = rot != 0.0;
    rings
        .into_iter()
        .map(|r| {
            r.into_iter()
                .map(|p| {
                    let q = (x + (p.0 - b[0]) * sx, y + (p.1 - b[1]) * sy);
                    if turned {
                        let (dx, dy) = (q.0 - center.0, q.1 - center.1);
                        (center.0 + dx * c - dy * s, center.1 + dx * s + dy * c)
                    } else {
                        q
                    }
                })
                .collect()
        })
        .collect()
}

/// The flat outline the apps draw for a fill object (see [`flat_rings`]).
pub fn view_path(o: &ObjectJson) -> Vec<f32> {
    flat_rings(&rings_of(o))
}

/// [`view_path`] of an object given as JSON text; empty when it isn't an
/// object.
pub fn view_path_json(json: &str) -> Vec<f32> {
    match serde_json::from_str::<Value>(json) {
        Ok(Value::Object(o)) => view_path(&o),
        _ => Vec::new(),
    }
}

/// `#RRGGBB` and the effective opacity (color alpha times `opacity`).
pub fn paint_of(o: &ObjectJson) -> (String, f64) {
    let color = o.get("color").and_then(Value::as_str).unwrap_or("#FFD84D");
    let rgb = color
        .get(..7)
        .filter(|c| c.starts_with('#'))
        .unwrap_or("#FFD84D");
    let alpha = color
        .get(7..9)
        .and_then(|a| u8::from_str_radix(a, 16).ok())
        .map_or(1.0, |a| f64::from(a) / 255.0);
    let opacity = o
        .get("opacity")
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite())
        .unwrap_or(DEFAULT_OPACITY)
        .clamp(0.0, 1.0);
    (rgb.to_owned(), alpha * opacity)
}

/// Whether `p` lies inside the rings (nonzero rule).
pub fn rings_contain(rings: &[Vec<P>], p: P) -> bool {
    let mut wind = 0i32;
    for ring in rings {
        let n = ring.len();
        for k in 0..n {
            let a = ring[k];
            let b = ring[(k + 1) % n];
            if a.1 <= p.1 {
                if b.1 > p.1 && cross(a, b, p) > 0.0 {
                    wind += 1;
                }
            } else if b.1 <= p.1 && cross(a, b, p) < 0.0 {
                wind -= 1;
            }
        }
    }
    wind != 0
}

fn cross(a: P, b: P, p: P) -> f64 {
    (b.0 - a.0) * (p.1 - a.1) - (p.0 - a.0) * (b.1 - a.1)
}

/// Whether an eraser along `path` with radius `r` touches the fill.
pub fn hit(rings: &[Vec<P>], path: &[P], r: f64) -> bool {
    if path.iter().any(|&p| rings_contain(rings, p)) {
        return true;
    }
    for ring in rings {
        let n = ring.len();
        for k in 0..n {
            let (a, b) = (ring[k], ring[(k + 1) % n]);
            for w in path.windows(2) {
                if seg_seg_distance(a, b, w[0], w[1]) <= r {
                    return true;
                }
            }
            if path.len() == 1 && segment_distance(path[0], a, b) <= r {
                return true;
            }
        }
    }
    false
}

fn seg_seg_distance(a: P, b: P, c: P, d: P) -> f64 {
    let s1 = cross(a, b, c);
    let s2 = cross(a, b, d);
    let s3 = cross(c, d, a);
    let s4 = cross(c, d, b);
    if ((s1 > 0.0 && s2 < 0.0) || (s1 < 0.0 && s2 > 0.0))
        && ((s3 > 0.0 && s4 < 0.0) || (s3 < 0.0 && s4 > 0.0))
    {
        return 0.0;
    }
    segment_distance(a, c, d)
        .min(segment_distance(b, c, d))
        .min(segment_distance(c, a, b))
        .min(segment_distance(d, a, b))
}

/// Cuts a precise eraser motion out of a fill. Returns the rings left
/// (empty when the eraser took everything), or `None` when the eraser
/// missed the fill.
pub fn cut(rings: &[Vec<P>], path: &[P], r: f64) -> Option<Vec<Vec<P>>> {
    if path.is_empty() || !hit(rings, path, r) {
        return None;
    }
    let b = rings_bbox(rings)?;
    let grid = Grid::new([b[0] - 1.0, b[1] - 1.0, b[2] + 1.0, b[3] + 1.0])?;
    // Finer cells for small fills keep the edge where it was.
    let cell = (grid
        .cell
        .min(((b[2] - b[0]).max(b[3] - b[1]) / 512.0).max(0.25)))
    .max(0.25);
    let grid = Grid {
        cell,
        w: (((b[2] - b[0]) + 2.0) / cell).ceil() as usize,
        h: (((b[3] - b[1]) + 2.0) / cell).ceil() as usize,
        ..grid
    };
    let mut inside = vec![false; grid.len()];
    fill_rings(&grid, rings, &mut inside);
    let mut erased = vec![false; grid.len()];
    let mut prev = path[0];
    for &p in path {
        mark_capsule(&grid, &mut erased, prev, p, r);
        prev = p;
    }
    let cells = |i: usize, j: usize| {
        let k = grid.idx(i, j);
        inside[k] && !erased[k]
    };
    if !(0..grid.len()).any(|k| inside[k] && !erased[k]) {
        return Some(Vec::new());
    }
    Some(outlines(&grid, &cells, [0, 0, grid.w - 1, grid.h - 1]))
}

#[cfg(test)]
mod tests;
