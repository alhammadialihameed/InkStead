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
    // Only the recordings; their replays are in `replayed/`.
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

/// The replays the apps repeat through their own touch models
/// (`fixtures/touch/replayed/<name>.json`): every step of every recording
/// as the core plays it the way a page does. Kept current here; after a
/// change to the touch rules run with `TOUCH_REPLAYS=write` to rewrite them.
/// No recording may become a shape or a long press.
#[test]
fn the_replays_for_the_apps_are_current() {
    use inkstead_core::touch_recording::ReplayStep;
    let out = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/touch/replayed");
    let write = std::env::var("TOUCH_REPLAYS").is_ok_and(|v| v == "write");
    let mut stale = Vec::new();
    for path in recordings() {
        let name = path.file_name().unwrap().to_string_lossy().into_owned();
        let recording = Recording::load(&path).unwrap();
        let steps = recording.replay();
        for (n, step) in steps.iter().enumerate() {
            assert_ne!(
                step.shape_hold_in,
                Some(Some(0.0)),
                "{name}: touch {n} would become a shape"
            );
            assert_ne!(
                step.long_press,
                Some(true),
                "{name}: touch {n} became a long press"
            );
        }
        // Everything an app needs in one file: the settings filled in, the
        // touches, and what each one gives.
        let replay = serde_json::json!({
            "about": recording.about,
            "settings": recording.settings,
            "touches": recording.touches,
            "steps": steps,
        });
        let json = serde_json::to_string_pretty(&replay).unwrap() + "\n";
        let file = out.join(&name);
        if write {
            std::fs::create_dir_all(&out).unwrap();
            std::fs::write(&file, &json).unwrap();
        } else {
            let kept: Option<serde_json::Value> = std::fs::read(&file)
                .ok()
                .and_then(|b| serde_json::from_slice(&b).ok());
            let kept_steps: Option<Vec<ReplayStep>> = kept
                .as_ref()
                .and_then(|k| serde_json::from_value(k["steps"].clone()).ok());
            if kept != Some(replay) || kept_steps.as_ref() != Some(&steps) {
                stale.push(name);
            }
        }
    }
    // HarmonyOS's local tests can't read files from the repository: the
    // same replays as ArkTS data.
    let ets = Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../../harmony/entry/src/test/TouchReplays.ets");
    let text = arkts_replays();
    if write {
        std::fs::write(&ets, &text).unwrap();
    } else if std::fs::read_to_string(&ets).ok().as_deref() != Some(text.as_str()) {
        stale.push("harmony/entry/src/test/TouchReplays.ets".into());
    }
    assert!(
        stale.is_empty(),
        "replays out of date (run with TOUCH_REPLAYS=write): {stale:?}"
    );
}

/// The replays as an ArkTS module: per recording its settings, the touches
/// column by column, and per touch what the core gives. Not asked: -1 for
/// the yes/no answers, -2 for hold to shape (-1 there: nothing can).
fn arkts_replays() -> String {
    use std::fmt::Write as _;
    let camel = |s: &str| {
        let mut out = String::new();
        let mut up = false;
        for c in s.chars() {
            if c == '_' {
                up = true;
            } else if up {
                out.extend(c.to_uppercase());
                up = false;
            } else {
                out.push(c);
            }
        }
        out
    };
    let name = |v: serde_json::Value| v.as_str().unwrap().to_owned();
    let num = |v: f64| {
        if v.fract() == 0.0 {
            format!("{v:.0}")
        } else {
            format!("{v}")
        }
    };
    let mut out = String::from(
        "// SPDX-License-Identifier: GPL-3.0-or-later\n\n\
         // Generated by core/crates/inkstead-core/tests/touch_recordings.rs from the recorded touches\n\
         // (core/crates/inkstead-core/tests/fixtures/touch/) and what the core gives for each; do not edit.\n\
         // TOUCH_REPLAYS=write cargo test -p inkstead-core --test touch_recordings rewrites it.\n\n\
         export class TouchReplay {\n  name: string = '';\n  fingerDrawing: boolean = false;\n  \
         palmRadiusPt: number = 40;\n  undoTap: boolean = true;\n  redoTap: boolean = true;\n  \
         readMode: boolean = false;\n  holdToShape: string = 'short';\n  whiteboard: boolean = false;\n  \
         ids: number[] = [];\n  pointers: string[] = [];\n  phases: string[] = [];\n  xs: number[] = [];\n  \
         ys: number[] = [];\n  radii: number[] = [];\n  times: number[] = [];\n  onObject: boolean[] = [];\n  \
         meanings: string[] = [];\n  longPress: number[] = [];\n  scrollBlocked: number[] = [];\n  \
         shapeHoldIn: number[] = [];\n}\n\n\
         /** A radius of -1: none reported. */\n\
         export function touchReplays(): TouchReplay[] {\n  const all: TouchReplay[] = [];\n",
    );
    for path in recordings() {
        let file = path.file_stem().unwrap().to_string_lossy().into_owned();
        let r = Recording::load(&path).unwrap();
        let steps = r.replay();
        let s = serde_json::to_value(r.settings).unwrap();
        let col = |f: &dyn Fn(&inkstead_core::touch_recording::RecordedTouch) -> String| {
            r.touches.iter().map(f).collect::<Vec<_>>().join(", ")
        };
        let _ = write!(
            out,
            "  {{\n    const r = new TouchReplay();\n    r.name = '{file}';\n"
        );
        let _ = writeln!(
            out,
            "    r.fingerDrawing = {};\n    r.palmRadiusPt = {};\n    r.undoTap = {};\n    r.redoTap = {};\n    \
             r.readMode = {};\n    r.holdToShape = '{}';\n    r.whiteboard = {};",
            s["finger_drawing"],
            num(s["palm_radius_pt"].as_f64().unwrap()),
            s["undo_tap"],
            s["redo_tap"],
            s["read_mode"],
            name(s["hold_to_shape"].clone()),
            s["whiteboard"],
        );
        let _ = writeln!(out, "    r.ids = [{}];", col(&|t| t.0.to_string()));
        let _ = writeln!(
            out,
            "    r.pointers = [{}];",
            col(&|t| format!("'{}'", name(serde_json::to_value(t.1).unwrap())))
        );
        let _ = writeln!(
            out,
            "    r.phases = [{}];",
            col(&|t| format!("'{}'", name(serde_json::to_value(t.2).unwrap())))
        );
        let _ = writeln!(out, "    r.xs = [{}];", col(&|t| num(t.3)));
        let _ = writeln!(out, "    r.ys = [{}];", col(&|t| num(t.4)));
        let _ = writeln!(
            out,
            "    r.radii = [{}];",
            col(&|t| t.5.map_or("-1".into(), num))
        );
        let _ = writeln!(out, "    r.times = [{}];", col(&|t| num(t.6)));
        let _ = writeln!(out, "    r.onObject = [{}];", col(&|t| t.7.to_string()));
        let yes_no = |v: Option<bool>| match v {
            None => "-1".to_owned(),
            Some(b) => u8::from(b).to_string(),
        };
        let list = |f: &dyn Fn(&inkstead_core::touch_recording::ReplayStep) -> String| {
            steps.iter().map(f).collect::<Vec<_>>().join(", ")
        };
        let _ = writeln!(
            out,
            "    r.meanings = [{}];",
            list(&|s| format!(
                "'{}'",
                camel(&name(serde_json::to_value(s.meaning).unwrap()))
            ))
        );
        let _ = writeln!(
            out,
            "    r.longPress = [{}];",
            list(&|s| yes_no(s.long_press))
        );
        let _ = writeln!(
            out,
            "    r.scrollBlocked = [{}];",
            list(&|s| yes_no(s.scroll_blocked))
        );
        let _ = writeln!(
            out,
            "    r.shapeHoldIn = [{}];",
            list(&|s| match s.shape_hold_in {
                None => "-2".to_owned(),
                Some(None) => "-1".to_owned(),
                Some(Some(v)) => num(v),
            })
        );
        out.push_str("    all.push(r);\n  }\n");
    }
    out.push_str("  return all;\n}\n");
    out
}
