// SPDX-License-Identifier: GPL-3.0-or-later

//! Tells which Inkstead template comes closest to a paper PDF of another
//! app: lines, a grid, dots or nothing, read from the drawing commands of
//! its content streams. The papers Goodnotes ships draw rulings as thin
//! filled rectangles and dots as small circles.

use std::io::Read;

/// What a paper PDF looks like.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Paper {
    pub template: &'static str,
    /// The paper is white (or the color could not be read).
    pub white: bool,
}

/// Content streams of a PDF, inflated when they are compressed.
fn streams(pdf: &[u8]) -> Vec<Vec<u8>> {
    let mut out = Vec::new();
    let mut pos = 0;
    while let Some(i) = find(&pdf[pos..], b"stream") {
        let mut start = pos + i + 6;
        // Not the end of "endstream".
        if pdf[..pos + i].ends_with(b"end") {
            pos = start;
            continue;
        }
        if pdf.get(start) == Some(&b'\r') {
            start += 1;
        }
        if pdf.get(start) == Some(&b'\n') {
            start += 1;
        }
        let Some(len) = find(&pdf[start..], b"endstream") else {
            break;
        };
        let raw = &pdf[start..start + len];
        let mut inflated = Vec::new();
        let mut z = flate2::read::ZlibDecoder::new(raw).take(16 << 20);
        if z.read_to_end(&mut inflated).is_ok() && !inflated.is_empty() {
            out.push(inflated);
        } else {
            out.push(raw.to_vec());
        }
        pos = start + len + 9;
    }
    out
}

fn find(hay: &[u8], needle: &[u8]) -> Option<usize> {
    hay.windows(needle.len()).position(|w| w == needle)
}

pub fn classify(pdf: &[u8], width: f64, height: f64) -> Paper {
    let (mut horizontal, mut vertical, mut curves, mut small) = (0u32, 0u32, 0u32, 0u32);
    let mut white = None;
    for stream in streams(pdf) {
        let text = String::from_utf8_lossy(&stream);
        let mut nums: Vec<f64> = Vec::new();
        let mut path: Vec<(f64, f64)> = Vec::new();
        let mut fill = None;
        for tok in text.split_ascii_whitespace() {
            if let Ok(n) = tok.parse::<f64>() {
                nums.push(n);
                continue;
            }
            match tok {
                "m" | "l" if nums.len() >= 2 => {
                    let n = nums.len();
                    path.push((nums[n - 2], nums[n - 1]));
                }
                "c" => curves += 1,
                "re" if nums.len() >= 4 => {
                    let n = nums.len();
                    let (x, y, w, h) = (nums[n - 4], nums[n - 3], nums[n - 2], nums[n - 1]);
                    path.extend([(x, y), (x + w, y + h)]);
                }
                "scn" | "sc" | "rg" | "g" => fill = Some(nums.clone()),
                "f" | "f*" | "S" | "B" | "b" | "s" => {
                    if path.len() >= 2 {
                        let (x0, x1) = minmax(path.iter().map(|p| p.0));
                        let (y0, y1) = minmax(path.iter().map(|p| p.1));
                        let (w, h) = (x1 - x0, y1 - y0);
                        if w >= width * 0.9 && h >= height * 0.9 {
                            // The sheet itself: its color is the paper's.
                            if white.is_none() {
                                white = fill
                                    .as_ref()
                                    .map(|c: &Vec<f64>| c.iter().all(|v| *v >= 0.97));
                            }
                        } else if h <= 2.0 && w >= width * 0.5 {
                            horizontal += 1;
                        } else if w <= 2.0 && h >= height * 0.5 {
                            vertical += 1;
                        } else if w <= 4.0 && h <= 4.0 {
                            small += 1;
                        }
                    }
                    path.clear();
                }
                "n" => path.clear(),
                _ => {}
            }
            nums.clear();
        }
    }
    let template = if horizontal >= 3 && vertical >= 3 {
        "grid"
    } else if horizontal >= 3 {
        "lined"
    } else if small >= 20 || curves >= 80 {
        "dotted"
    } else {
        "blank"
    };
    Paper {
        template,
        white: white.unwrap_or(true),
    }
}

fn minmax(it: impl Iterator<Item = f64>) -> (f64, f64) {
    it.fold((f64::INFINITY, f64::NEG_INFINITY), |(a, b), v| {
        (a.min(v), b.max(v))
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn pdf(content: &str) -> Vec<u8> {
        format!(
            "%PDF-1.4\n1 0 obj << /Length {} >>\nstream\n{content}\nendstream\nendobj\n",
            content.len()
        )
        .into_bytes()
    }

    fn rows(n: usize, vertical: bool) -> String {
        (0..n)
            .map(|i| {
                let p = 20.0 + 16.0 * i as f64;
                if vertical {
                    format!("{p} 0 m {} 0 l {} 500 l {p} 500 l h f\n", p + 0.5, p + 0.5)
                } else {
                    format!("0 {p} m 400 {p} l 400 {} l 0 {} l h f\n", p + 0.5, p + 0.5)
                }
            })
            .collect()
    }

    #[test]
    fn recognises_lines_grid_and_dots() {
        let sheet = "1 1 1 scn 0 0 m 400 0 l 400 500 l 0 500 l h f\n";
        let lined = pdf(&format!("{sheet}{}", rows(10, false)));
        assert_eq!(
            classify(&lined, 400.0, 500.0),
            Paper {
                template: "lined",
                white: true
            }
        );
        let grid = pdf(&format!("{sheet}{}{}", rows(10, false), rows(10, true)));
        assert_eq!(classify(&grid, 400.0, 500.0).template, "grid");
        let dots: String = (0..30)
            .map(|i| format!("{} 10 1 1 re f\n", i * 10))
            .collect();
        assert_eq!(classify(&pdf(&dots), 400.0, 500.0).template, "dotted");
        let yellow = pdf("1 0.95 0.6 scn 0 0 400 500 re f");
        assert_eq!(
            classify(&yellow, 400.0, 500.0),
            Paper {
                template: "blank",
                white: false
            }
        );
    }
}
