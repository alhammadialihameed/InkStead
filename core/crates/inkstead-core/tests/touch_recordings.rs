// SPDX-License-Identifier: GPL-3.0-or-later

//! Plays every recorded touch sequence in `tests/fixtures/touch/` through
//! the touch model (ADR 0001) and checks what each touch means. Recordings
//! from devices are added there as they are made
//! (`docs/perf/touch-recordings.md`). A recording marked `known_failure`
//! belongs to an open bug: it must still fail, and the test says when it
//! starts to pass so the mark can go.
//!
//! The time per call is printed with `--nocapture`; in release builds the
//! median must stay under [`MEDIAN_BUDGET`], since every touch on a page
//! waits for this call.

use std::path::{Path, PathBuf};
use std::time::Duration;

use inkstead_core::touch_recording::Recording;

/// The apps call the touch model synchronously for every touch event.
const MEDIAN_BUDGET: Duration = Duration::from_micros(20);

fn recordings() -> Vec<PathBuf> {
    let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/touch");
    let mut files: Vec<PathBuf> = std::fs::read_dir(&dir)
        .unwrap_or_else(|e| panic!("{}: {e}", dir.display()))
        .filter_map(|e| e.ok().map(|e| e.path()))
        .filter(|p| p.extension().is_some_and(|x| x == "json"))
        .collect();
    files.sort();
    files
}

#[test]
fn every_recording_means_what_it_should() {
    let files = recordings();
    assert!(!files.is_empty());
    let mut failures = Vec::new();
    let mut times = Vec::new();
    for path in &files {
        let name = path.file_stem().unwrap().to_string_lossy().into_owned();
        let recording =
            Recording::load(path).unwrap_or_else(|e| panic!("{name}: cannot read it: {e}"));
        assert!(!recording.expect.is_empty(), "{name}: no expectations");
        let played = recording.play();
        times.extend(played.times.iter().copied());
        let result = recording.check(&played.meanings);
        match (result, recording.known_failure) {
            (Ok(()), false) => {}
            (Err(why), true) => println!("{name}: still fails as known ({why})"),
            (Ok(()), true) => failures.push(format!(
                "{name}: passes now; remove `known_failure` and close #{}",
                recording.issue.unwrap_or_default()
            )),
            (Err(why), false) => failures.push(format!("{name}: {why}")),
        }
    }
    times.sort();
    let median = times[times.len() / 2];
    let max = times[times.len() - 1];
    println!(
        "{} recordings, {} touches: median {median:?} per touch, max {max:?}",
        files.len(),
        times.len()
    );
    assert!(failures.is_empty(), "{}", failures.join("\n"));
    if !cfg!(debug_assertions) {
        assert!(
            median <= MEDIAN_BUDGET,
            "median {median:?} per touch, budget {MEDIAN_BUDGET:?}"
        );
    }
}
