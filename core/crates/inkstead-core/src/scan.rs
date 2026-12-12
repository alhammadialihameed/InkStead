// SPDX-License-Identifier: GPL-3.0-or-later

//! Conservative page detection on small, row-major luminance images.

#[derive(Debug)]
pub struct Page {
    /// Normalized clockwise pairs from top left.
    pub corners: [f32; 8],
    pub sharp: bool,
    /// Fraction across the page, only for a continuous central gutter.
    pub fold: Option<f32>,
}

type Point = (f32, f32);

fn along(a: Point, b: Point, t: f32) -> Point {
    (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
}

pub fn detect(gray: &[u8], w: usize, h: usize, book: bool) -> Option<Page> {
    if !(48..=512).contains(&w) || !(48..=512).contains(&h) || gray.len() != w * h {
        return None;
    }
    let mut border = Vec::with_capacity(2 * (w + h));
    let mut hist = [0usize; 256];
    for (i, &v) in gray.iter().enumerate() {
        hist[v as usize] += 1;
        if i < w || i >= w * (h - 1) || i % w == 0 || i % w == w - 1 {
            border.push(v);
        }
    }
    let mid = border.len() / 2;
    let bg = *border.select_nth_unstable(mid).1 as i32;
    let mut count = 0;
    let white = hist.iter().position(|n| {
        count += n;
        count >= gray.len() * 9 / 10
    })? as i32;
    if white - bg < 16 || white < 100 {
        return None;
    }
    let threshold = (bg + (white - bg) / 3) as u8;
    // Extremes of a bright sheet along the diagonals. Ignore isolated noise.
    // A clipped edge or a second bright object makes the fit ambiguous.
    let mut corners = [(0., 0.); 4];
    let mut best = [i32::MIN; 4];
    for y in 1..h - 1 {
        for x in 1..w - 1 {
            let i = y * w + x;
            if gray[i] < threshold
                || [i - 1, i + 1, i - w, i + w]
                    .iter()
                    .filter(|&&j| gray[j] >= threshold)
                    .count()
                    < 2
            {
                continue;
            }
            if x < 3 || x >= w - 3 || y < 3 || y >= h - 3 {
                return None;
            }
            let (x, y) = (x as i32, y as i32);
            for (k, s) in [-x - y, x - y, x + y, y - x].into_iter().enumerate() {
                if s > best[k] {
                    best[k] = s;
                    corners[k] = (x as f32, y as f32);
                }
            }
        }
    }
    let sample = |(x, y): Point| {
        let x = x.round().clamp(0., (w - 1) as f32) as usize;
        let y = y.round().clamp(0., (h - 1) as f32) as usize;
        gray[y * w + x] as i32
    };
    let mut area = 0.;
    let mut sharp = true;
    for k in 0..4 {
        let a = corners[k];
        let b = corners[(k + 1) % 4];
        let c = corners[(k + 2) % 4];
        let (dx, dy) = (b.0 - a.0, b.1 - a.1);
        let len = dx.hypot(dy);
        if len < w.min(h) as f32 * 0.25
            || dx * (c.1 - b.1) - dy * (c.0 - b.0) < len * (c.0 - b.0).hypot(c.1 - b.1) * 0.55
        {
            return None;
        }
        area += a.0 * b.1 - a.1 * b.0;
        // Require independent evidence along every side. A sharp edge has most
        // of its contrast concentrated within one or two samples.
        let mut supported = 0;
        let mut focused = 0;
        for j in 2..39 {
            let (x, y) = along(a, b, j as f32 / 40.);
            let at = |d: f32| sample((x - d * dy / len, y + d * dx / len));
            let contrast = at(3.) - at(-3.);
            if contrast >= 12 && at(3.) >= threshold as i32 && at(-3.) < threshold as i32 {
                supported += 1;
                if contrast >= 24 && (at(1.) - at(-1.)).max(at(0.) - at(-2.)) * 4 >= contrast * 3 {
                    focused += 1;
                }
            }
        }
        if supported < 30 {
            return None;
        }
        sharp &= focused >= 24;
    }
    if area < (w * h) as f32 * 0.36 {
        return None;
    }
    let [tl, tr, br, bl] = corners;
    // Exclude empty frames with a bright rim and a dark interior.
    let mut paper = 0;
    for row in 1..10 {
        let v = row as f32 / 10.;
        for col in 1..10 {
            let p = along(along(tl, bl, v), along(tr, br, v), col as f32 / 10.);
            if sample(p) >= threshold as i32 {
                paper += 1;
            }
        }
    }
    if paper < 49 {
        return None;
    }
    let fold = if book && (tr.0 - tl.0) > (bl.1 - tl.1) * 1.12 {
        // Both flanks must be light along almost the entire height. Reject
        // multiple competing valleys, broad shadows and broken lines of text.
        let mut candidates = Vec::new();
        for col in 40..=60 {
            let t = col as f32 / 100.;
            let hits = (2..=28)
                .filter(|&row| {
                    let v = row as f32 / 30.;
                    let at = |u| sample(along(along(tl, bl, v), along(tr, br, v), u));
                    at(t - 0.045).min(at(t + 0.045)) - at(t) >= 32
                })
                .count();
            if hits >= 25 {
                candidates.push(col);
            }
        }
        match (candidates.first(), candidates.last()) {
            (Some(a), Some(b)) if b - a <= 5 && candidates.len() == (b - a + 1) as usize => {
                Some((a + b) as f32 / 200.)
            }
            _ => None,
        }
    } else {
        None
    };
    let mut result = [0.; 8];
    for (pair, (x, y)) in result.chunks_exact_mut(2).zip(corners) {
        pair.copy_from_slice(&[x / (w - 1) as f32, y / (h - 1) as f32]);
    }
    Some(Page {
        corners: result,
        sharp,
        fold,
    })
}

/// Stretch the paper and ink tones and boost chroma. The first three bytes
/// can be RGB or BGR. Leave alpha unchanged. Whiteboards clip grey glare sooner.
pub fn colour(pixels: &mut [u8], board: bool) {
    for p in pixels.chunks_exact_mut(4) {
        let mean = (i32::from(p[0]) + i32::from(p[1]) + i32::from(p[2])) / 3;
        for channel in &mut p[..3] {
            let c = i32::from(*channel);
            let value = (c - 16) * 255 / (if board { 178 } else { 218 }) + (c - mean) / 5;
            *channel = value.clamp(0, 255) as u8;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn scene(paper: i32, shadow: i32) -> Vec<u8> {
        (0..240 * 160)
            .map(|i| {
                let (x, y) = (i % 240, i / 240);
                if x >= 20 + y / 10 && x <= 220 - y / 10 && y >= 15 + x / 12 && y <= 145 - x / 20 {
                    (paper - shadow * x / 240) as u8
                } else {
                    90
                }
            })
            .collect()
    }
    #[test]
    fn angled_low_contrast_and_shadow() {
        for (white, shadow) in [(230, 0), (110, 0), (235, 90)] {
            let page = detect(&scene(white, shadow), 240, 160, false).unwrap();
            for (actual, expected) in page
                .corners
                .into_iter()
                .zip([0.09, 0.10, 0.91, 0.21, 0.87, 0.85, 0.14, 0.91])
            {
                assert!((actual - expected).abs() < 0.02);
            }
            assert_eq!(page.sharp, white > 110);
        }
    }
    #[test]
    fn requires_a_complete_page() {
        let mut clipped = scene(230, 0);
        clipped.truncate(240 * 120);
        assert!(detect(&clipped, 240, 120, false).is_none());
        assert!(detect(&[140; 96 * 96], 96, 96, false).is_none());
        assert!(detect(&scene(96, 0), 240, 160, false).is_none());
        assert!(detect(&[], usize::MAX, 160, false).is_none());
        let gradient: Vec<_> = (0..240 * 160).map(|i| (i % 240) as u8).collect();
        assert!(detect(&gradient, 240, 160, false).is_none());
    }
    #[test]
    fn blurred_edges_do_not_arm_capture() {
        let mut data = scene(240, 0);
        for _ in 0..5 {
            let old = data.clone();
            for i in 241..data.len() - 241 {
                data[i] = ([i - 240, i + 240, i - 1, i + 1, i]
                    .iter()
                    .map(|&j| old[j] as usize)
                    .sum::<usize>()
                    / 5) as u8;
            }
        }
        assert!(!detect(&data, 240, 160, false).is_some_and(|p| p.sharp));
    }
    #[test]
    fn only_a_clear_gutter_splits() {
        let mut data = scene(230, 0);
        let fold = |data: &[u8]| detect(data, 240, 160, true).unwrap().fold;
        assert_eq!(fold(&data), None);
        for y in 30..85 {
            data[y * 240 + 116..y * 240 + 125].fill(110);
        }
        assert_eq!(fold(&data), None);
        for y in 85..138 {
            data[y * 240 + 116..y * 240 + 125].fill(110);
        }
        assert!((fold(&data).unwrap() - 0.5).abs() < 0.02);
        assert_eq!(detect(&data, 240, 160, false).unwrap().fold, None);
    }
    #[test]
    fn keeps_colour_and_alpha() {
        let mut px = [12, 120, 240, 255, 200, 200, 200, 255];
        let mut board = px;
        colour(&mut px, false);
        colour(&mut board, true);
        assert_eq!(&px[..4], &[0, 121, 255, 255]);
        assert!(px[4] < board[4]);
        assert_eq!(&board[4..], &[255; 4]);
    }
}
