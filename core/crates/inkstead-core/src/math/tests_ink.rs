// SPDX-License-Identifier: GPL-3.0-or-later

//! Handwriting-like formulas for the math model's tests: each glyph is a
//! few pen strokes in a 10 × 20 pt box, drawn with the ballpoint.

use serde_json::Map;

use crate::ids::{LayerId, StrokeId};
use crate::ink::{Color, InkPoint, Stroke, StrokeStyle, Tool};

type Path = Vec<(f64, f64)>;

fn arc(cx: f64, cy: f64, rx: f64, ry: f64, from_deg: f64, to_deg: f64) -> Path {
    let n = 24;
    (0..=n)
        .map(|i| {
            let a = (from_deg + (to_deg - from_deg) * f64::from(i) / f64::from(n)).to_radians();
            (cx + rx * a.cos(), cy + ry * a.sin())
        })
        .collect()
}

fn line(points: &[(f64, f64)]) -> Path {
    points.to_vec()
}

/// The strokes of one glyph in its 10 × 20 box (y down).
fn glyph(c: char) -> Vec<Path> {
    match c {
        '0' => vec![arc(5.0, 10.0, 5.0, 10.0, 270.0, 630.0)],
        '1' => vec![line(&[(2.0, 4.0), (5.5, 0.0), (5.5, 20.0)])],
        '2' => {
            let mut p = arc(5.0, 5.5, 5.0, 5.5, 190.0, 400.0);
            p.extend([(0.0, 20.0), (10.0, 20.0)]);
            vec![p]
        }
        '3' => {
            let mut p = arc(5.0, 5.0, 4.5, 5.0, 200.0, 450.0);
            p.extend(arc(5.0, 15.0, 5.0, 5.0, 270.0, 520.0));
            vec![p]
        }
        '4' => vec![line(&[(7.0, 20.0), (7.0, 0.0), (0.0, 13.0), (10.0, 13.0)])],
        '5' => {
            let mut p = line(&[(9.5, 0.0), (1.0, 0.0), (0.5, 9.0)]);
            p.extend(arc(4.5, 14.0, 5.5, 6.0, 235.0, 495.0));
            vec![p]
        }
        '+' => vec![
            line(&[(0.0, 10.0), (10.0, 10.0)]),
            line(&[(5.0, 5.0), (5.0, 15.0)]),
        ],
        '-' => vec![line(&[(0.0, 10.0), (10.0, 10.0)])],
        '=' => vec![
            line(&[(0.0, 7.5), (10.0, 7.5)]),
            line(&[(0.0, 13.0), (10.0, 13.0)]),
        ],
        'x' => vec![
            line(&[(0.0, 7.0), (10.0, 20.0)]),
            line(&[(10.0, 7.0), (0.0, 20.0)]),
        ],
        _ => Vec::new(),
    }
}

fn stroke(path: &[(f64, f64)]) -> Stroke {
    Stroke {
        id: StrokeId::generate(),
        layer: LayerId::parse("l-main").unwrap(),
        z: "a0".into(),
        style: StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.8),
        created: 1_761_390_000_000,
        author: "d-test".into(),
        transform: None,
        points: path
            .iter()
            .enumerate()
            .map(|(i, (x, y))| InkPoint::new(*x, *y, i as u32 * 8))
            .collect(),
        extra: Map::new(),
    }
}

/// `text` written on one line from (x, y), `scale` times the glyph box.
pub(crate) fn write(text: &str, x: f64, y: f64, scale: f64) -> Vec<Stroke> {
    let mut out = Vec::new();
    for (i, c) in text.chars().enumerate() {
        let ox = x + i as f64 * 15.0 * scale;
        for p in glyph(c) {
            let moved: Path = p
                .iter()
                .map(|(px, py)| (ox + px * scale, y + py * scale))
                .collect();
            out.push(stroke(&moved));
        }
    }
    out
}

/// The test formulas by name.
pub fn samples() -> Vec<(&'static str, Vec<Stroke>)> {
    let mut frac = write("3", 105.0, 100.0, 1.0);
    frac.push(stroke(&[(98.0, 126.0), (122.0, 126.0)]));
    frac.extend(write("4", 105.0, 132.0, 1.0));
    vec![
        ("sum", write("1+2=3", 100.0, 100.0, 1.0)),
        ("linear", write("2x+5=4", 100.0, 100.0, 1.0)),
        ("fraction", frac),
    ]
}

/// What the model should read for each sample, after tidying.
pub fn expected(name: &str) -> &'static str {
    match name {
        "sum" => "1+2=3",
        "linear" => "2x+5=4",
        "fraction" => "\\frac{3}{4}",
        _ => "",
    }
}
