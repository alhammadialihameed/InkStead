// SPDX-License-Identifier: GPL-3.0-or-later

//! Run with cargo run --release -p inkstead-ffi --example live_tables.
//! Include the owned input copy, record conversion and drop, excluding the platform wire codec.
use std::hint::black_box;
use std::time::Instant;

fn main() {
    let mut text = String::new();
    for i in 0..10 {
        for j in 0..97 {
            text.push_str(&format!(
                "Trial {i}.{j} — We measured the pressure again after ten minutes.\n\n"
            ));
        }
        text.push_str("| Run | Pressure | Notes |\n| :-- | --: | :--: |\n| 1 | 25 | جيد |\n| 2 | 28 | 🌿 |\n| 3 | 30 | stable |\n\n");
    }
    assert_eq!(text.lines().count(), 2000);
    let mut samples = Vec::new();
    for n in 0..220 {
        text.replace_range(6..7, if n % 2 == 0 { "A" } else { "B" });
        let start = Instant::now();
        let tables = inkstead_ffi::markdown_tables(black_box(text.clone()));
        assert_eq!(tables.len(), 10);
        assert!(tables.iter().all(|t| t.safe_to_draw));
        drop(black_box(tables));
        if n >= 20 {
            samples.push(start.elapsed());
        }
    }
    samples.sort_unstable();
    println!(
        "{} bytes, 2000 lines, 10 tables, 200 calls: median {:?}, p95 {:?}",
        text.len(),
        samples[100],
        samples[189]
    );
}
