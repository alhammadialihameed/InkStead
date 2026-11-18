// SPDX-License-Identifier: GPL-3.0-or-later

//! The pencil's grain (PEN-07, pencil T3 in `docs/spec/tools/pencil.md`).
//!
//! The grain is seeded with the stroke's id, so a page synced to another
//! device or platform shows the same texture. It sits on the paper: a cell
//! of [`CELL_PT`] pt keeps its value when the page is zoomed or the stroke
//! is drawn again. The apps draw it in their shaders (Metal, AGSL,
//! HarmonyOS) with these same integer steps; [`grain_at`] is the
//! reference they are checked against, and the PDF export draws the same
//! cells as a vector pattern.

use crate::ids::StrokeId;

/// The size of one grain cell on the paper, in pt: about the tooth of
/// drawing paper.
pub const CELL_PT: f64 = 0.5;

/// FNV-1a over the id's bytes: the same on every platform and easy to
/// write in a shader's setup code.
pub fn grain_seed(id: &StrokeId) -> u32 {
    seed_of(id.as_str())
}

/// [`grain_seed`] for an id as text, as the apps hold it.
pub fn seed_of(id: &str) -> u32 {
    let mut h: u32 = 0x811c_9dc5;
    for b in id.bytes() {
        h ^= u32::from(b);
        h = h.wrapping_mul(0x0100_0193);
    }
    h
}

/// A 32-bit integer mix (lowbias32): every input bit changes about half of
/// the output bits.
fn mix(mut x: u32) -> u32 {
    x ^= x >> 16;
    x = x.wrapping_mul(0x7feb_352d);
    x ^= x >> 15;
    x = x.wrapping_mul(0x846c_a68b);
    x ^= x >> 16;
    x
}

/// How much graphite the paper takes in the cell at `(x, y)` pt for a
/// stroke seeded with `seed`: 0 (the paper's tooth stays white) to 1 (full
/// graphite). The apps multiply the pencil's opacity by it.
pub fn grain_at(seed: u32, x_pt: f64, y_pt: f64) -> f32 {
    // Cells are counted from the page's corner; the casts wrap negative
    // cells (a stroke past the top or left edge) the same way everywhere.
    let cx = (x_pt / CELL_PT).floor() as i64 as u32;
    let cy = (y_pt / CELL_PT).floor() as i64 as u32;
    let h = mix(seed ^ mix(cx.wrapping_mul(0x27d4_eb2d) ^ mix(cy.wrapping_add(0x1656_67b1))));
    // The top 24 bits, as a float in 0..=1 without rounding.
    (h >> 8) as f32 / 16_777_215.0
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cells(seed: u32) -> Vec<f32> {
        (0..40)
            .flat_map(|j| (0..40).map(move |i| (i, j)))
            .map(|(i, j)| {
                grain_at(
                    seed,
                    100.0 + f64::from(i) * CELL_PT,
                    200.0 + f64::from(j) * CELL_PT,
                )
            })
            .collect()
    }

    #[test]
    fn the_grain_seed_comes_from_the_stroke_id() {
        let id = StrokeId::parse("s-01K9ZQ2V6Y3W4X5Z6A7B8C9D0E").unwrap();
        let other = StrokeId::parse("s-01K9ZQ2V6Y3W4X5Z6A7B8C9D0F").unwrap();
        // The same id twice gives the same grain, cell for cell.
        assert_eq!(grain_seed(&id), grain_seed(&id.clone()));
        assert_eq!(cells(grain_seed(&id)), cells(grain_seed(&id)));
        // Another id on the same points gives another grain.
        assert_ne!(grain_seed(&id), grain_seed(&other));
        let (a, b) = (cells(grain_seed(&id)), cells(grain_seed(&other)));
        let differ = a
            .iter()
            .zip(&b)
            .filter(|(x, y)| (*x - *y).abs() > 0.01)
            .count();
        assert!(
            differ * 10 > a.len() * 9,
            "{differ} of {} cells differ",
            a.len()
        );
    }

    #[test]
    fn the_grain_sits_on_the_paper() {
        let seed = seed_of("s-test");
        // Anywhere inside one cell is the same value; the next cell is not
        // tied to it.
        assert_eq!(grain_at(seed, 10.0, 20.0), grain_at(seed, 10.49, 20.49));
        let values = cells(seed);
        assert!(values.iter().all(|v| (0.0..=1.0).contains(v)));
        let mean = values.iter().sum::<f32>() / values.len() as f32;
        assert!((0.45..0.55).contains(&mean), "mean {mean}");
        // Pages are drawn left of and above their corner too (a stroke
        // past the edge): those cells have a grain as well.
        let left = grain_at(seed, -0.25, -0.25);
        assert!((0.0..=1.0).contains(&left));
        assert_ne!(left, grain_at(seed, 0.25, 0.25));
    }

    #[test]
    fn shaders_can_check_themselves_against_these_values() {
        // Fixed reference values: a shader port of `grain_seed` and
        // `grain_at` must give exactly these.
        assert_eq!(seed_of(""), 0x811c_9dc5);
        assert_eq!(seed_of("s-test"), REFERENCE_SEED);
        let got: Vec<u32> = [(0.0, 0.0), (0.5, 0.0), (0.0, 0.5), (123.4, 567.8)]
            .iter()
            .map(|&(x, y)| (grain_at(REFERENCE_SEED, x, y) * 16_777_215.0).round() as u32)
            .collect();
        assert_eq!(got, REFERENCE_CELLS);
    }

    const REFERENCE_SEED: u32 = 0xf529_8b5d;
    const REFERENCE_CELLS: [u32; 4] = [4_058_969, 7_832_548, 12_091_307, 5_114_111];
}
