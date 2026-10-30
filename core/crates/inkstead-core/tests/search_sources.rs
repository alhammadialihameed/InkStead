// SPDX-License-Identifier: GPL-3.0-or-later

//! M5 search (AUD-14): handwriting, scans and transcripts found through
//! the index, with their places, read from fixture files of the formats in
//! `docs/formats/recognition-format.md` and AUD-08 (`.vtt`).

use std::fs;
use std::path::Path;

use inkstead_core::Library;
use inkstead_core::index::everywhere::SourceHit;
use inkstead_core::index::sources::HitSource;

const BOOK: &str = include_str!("fixtures/book.json");
const PAGE: &str = include_str!("fixtures/example.inkj");
const PAGE1: &str = "p-01JBX4Q8RW3KZ5V7N2M4C6T8E0";
const PAGE2: &str = "p-01JBX4QB6M1T9V3C5X7Z2N4P6R";
const REC: &str = "r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E";

fn write(root: &Path, rel: &str, text: &str) {
    let path = root.join(rel);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(path, text).unwrap();
}

/// Writes a recognition result dated later than its page, as it is when
/// the page was recognized after the last stroke.
fn write_result(root: &Path, rel: &str, text: &str) {
    write(root, rel, text);
    let file = fs::File::options()
        .write(true)
        .open(root.join(rel))
        .unwrap();
    file.set_modified(std::time::SystemTime::now() + std::time::Duration::from_secs(3600))
        .unwrap();
}

fn word(text: &str, alt: &[&str], x: f64) -> String {
    let alt: Vec<String> = alt.iter().map(|a| format!("\"{a}\"")).collect();
    format!(
        r#"{{ "text": "{text}", "alt": [{}], "conf": 0.9, "bbox": [{x}, 100.0, {}, 120.0], "line": 0 }}"#,
        alt.join(", "),
        x + 40.0
    )
}

fn text_json(words: &[String]) -> String {
    format!(
        r#"{{ "format": "inkstead-text/1", "engine": "apple-vision", "engineVersion": "3",
  "lang": ["en"], "inkHash": "not-the-ink", "words": [{}] }}"#,
        words.join(", ")
    )
}

const LECTURE_VTT: &str = "WEBVTT

NOTE inkstead engine=local model=small-q5_1 lang=auto created=2026-10-25T10:02:11Z

00:16:44.000 --> 00:16:48.500
<v Teacher><00:16:44.000>Critical <00:16:44.600>damping <00:16:45.100>is <00:16:45.300>the <00:16:45.500>fastest <00:16:46.000>return.
";

const VOICE_VTT: &str = "WEBVTT

00:00:08.000 --> 00:00:12.000
Measure the damping with the slow motion camera.
";

/// A library with a handwritten notebook (one page recognized, one not),
/// a recording in it, a photo with OCR, a voice note and a typed note.
fn library() -> (tempfile::TempDir, Library) {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(root, "School/Physics.ink/book.json", BOOK);
    write(root, &format!("School/Physics.ink/{PAGE1}.inkj"), PAGE);
    write(root, &format!("School/Physics.ink/{PAGE2}.inkj"), PAGE);
    write_result(
        root,
        &format!("School/Physics.ink/{PAGE1}.text.json"),
        &text_json(&[
            word("Three", &[], 10.0),
            word("cases", &[], 60.0),
            word("of", &[], 110.0),
            word("damping", &[], 160.0),
            word("celkern", &[], 210.0),
            word("nuclues", &["nucleus"], 260.0),
            word("مَدْرَسَة", &[], 310.0),
        ]),
    );
    write(
        root,
        &format!("School/Physics.ink/audio/{REC}.vtt"),
        LECTURE_VTT,
    );
    write(root, "Daily/Whiteboard.jpg", "not really a picture");
    write(
        root,
        "Daily/Whiteboard.jpg.ocr.json",
        r#"{ "format": "inkstead-ocr/1", "engine": "apple-vision", "engineVersion": "3", "lang": ["en"],
  "pages": [ { "page": 0, "unit": "px", "width": 800, "height": 600, "imageHash": "00",
    "words": [ { "text": "light", "conf": 0.95, "bbox": [10, 10, 60, 30], "line": 0 },
               { "text": "damping", "conf": 0.95, "bbox": [70, 10, 160, 30], "line": 0 } ] } ] }"#,
    );
    write(
        root,
        "Voice notes/audio/2026-10-25 091402.m4a",
        "not really audio",
    );
    write(root, "Voice notes/audio/2026-10-25 091402.vtt", VOICE_VTT);
    write(
        root,
        "Lab.md",
        "# Lab 2\n\nAir damping is small for short runs.\n",
    );
    let lib = Library::open(root).unwrap();
    lib.reindex().unwrap();
    (dir, lib)
}

fn by_source(hits: &[SourceHit], source: HitSource) -> Vec<&SourceHit> {
    hits.iter().filter(|h| h.source == source).collect()
}

#[test]
fn finds_handwriting_scans_and_spoken_words() {
    let (_dir, lib) = library();
    let r = lib.search_all("damping", 50).unwrap();
    assert_eq!(r.pending_pages, 1, "page 2 has ink and no recognized text");

    let hand = by_source(&r.hits, HitSource::Handwriting);
    assert_eq!(hand.len(), 1);
    assert_eq!(hand[0].path, "School/Physics.ink");
    assert_eq!(hand[0].page, Some(0));
    assert_eq!(hand[0].page_id.as_deref(), Some(PAGE1));
    assert_eq!(hand[0].boxes, [[160.0, 100.0, 200.0, 120.0]]);
    assert!(hand[0].snippet.contains("\u{2}damping\u{3}"));
    assert!(!hand[0].likely);

    let spoken = by_source(&r.hits, HitSource::Transcript);
    assert_eq!(spoken.len(), 2);
    let lecture = spoken
        .iter()
        .find(|h| h.path == "School/Physics.ink")
        .unwrap();
    assert_eq!(lecture.target.as_deref(), Some(REC));
    assert_eq!(lecture.at_ms, Some(1_004_600));
    assert_eq!(lecture.end_ms, Some(1_008_500));
    assert_eq!(lecture.speaker.as_deref(), Some("Teacher"));
    let voice = spoken
        .iter()
        .find(|h| h.path == "Voice notes/audio/2026-10-25 091402.m4a")
        .unwrap();
    assert_eq!(voice.at_ms, Some(8_000));
    assert_eq!(voice.target, None);

    let scan = by_source(&r.hits, HitSource::Scan);
    assert_eq!(scan.len(), 1);
    assert_eq!(scan[0].path, "Daily/Whiteboard.jpg");
    assert_eq!(scan[0].page, None);
    assert_eq!(scan[0].boxes, [[70.0, 10.0, 160.0, 30.0]]);

    let text = by_source(&r.hits, HitSource::Text);
    assert_eq!(text.len(), 1);
    assert_eq!(text[0].path, "Lab.md");
    assert_eq!(text[0].line, 2);

    // The transcript next to the audio is not a hit of its own.
    assert!(r.hits.iter().all(|h| !h.path.ends_with(".vtt")));
}

#[test]
fn filters_by_source_and_excludes() {
    let (_dir, lib) = library();
    let only = |q: &str| {
        let hits = lib.search_all(q, 50).unwrap().hits;
        let mut s: Vec<HitSource> = hits.iter().map(|h| h.source).collect();
        s.sort();
        s
    };
    assert_eq!(
        only("damping in:audio"),
        [HitSource::Transcript, HitSource::Transcript]
    );
    assert_eq!(only("in:handwriting damping"), [HitSource::Handwriting]);
    assert_eq!(only("damping in:scan"), [HitSource::Scan]);
    assert_eq!(only("damping in:text"), [HitSource::Text]);
    let hits = lib.search_all("damping -camera in:audio", 50).unwrap().hits;
    assert_eq!(hits.len(), 1);
    assert_eq!(hits[0].path, "School/Physics.ink");
    // A notebook's name is a title hit.
    let hits = lib.search_all("biology", 50).unwrap().hits;
    assert!(
        hits.iter()
            .any(|h| h.source == HitSource::Title && h.path == "School/Physics.ink")
    );
    // The settings turn sources off; in: still asks for one.
    lib.set_setting("search.transcripts", "false").unwrap();
    assert!(!only("damping").contains(&HitSource::Transcript));
    assert!(only("damping in:audio").contains(&HitSource::Transcript));
}

#[test]
fn allows_for_recognition_errors_and_partial_words() {
    let (_dir, lib) = library();
    let hits = lib.search_all("nucleus", 50).unwrap().hits;
    assert_eq!(hits.len(), 1);
    assert!(hits[0].likely, "found through the engine's other reading");
    assert_eq!(hits[0].boxes, [[260.0, 100.0, 300.0, 120.0]]);
    assert!(hits[0].snippet.contains("\u{2}nuclues\u{3}"));

    let hits = lib.search_all("kern", 50).unwrap().hits;
    assert_eq!(hits.len(), 1);
    assert!(hits[0].likely);
    assert!(hits[0].snippet.contains("\u{2}celkern\u{3}"));

    // Arabic: harakat do not matter, and teh marbuta matches heh.
    for q in ["مدرسة", "مدرسه", "مَدْرَسَة"] {
        let hits = lib.search_all(q, 50).unwrap().hits;
        assert_eq!(hits.len(), 1, "{q}");
        assert_eq!(hits[0].source, HitSource::Handwriting);
    }

    lib.set_setting("search.alternatives", "false").unwrap();
    assert!(lib.search_all("nucleus", 50).unwrap().hits.is_empty());
}

#[test]
fn keeps_up_with_new_files_and_rebuilds_the_same() {
    let (dir, lib) = library();
    let root = dir.path();
    // Recognizing page 2 and calling the hook.
    let rel = format!("School/Physics.ink/{PAGE2}.text.json");
    write_result(root, &rel, &text_json(&[word("pendulum", &[], 10.0)]));
    lib.refresh_search_sources(&rel);
    let r = lib.search_all("pendulum", 50).unwrap();
    assert_eq!(r.hits.len(), 1);
    assert_eq!(r.hits[0].page, Some(1));
    assert_eq!(r.pending_pages, 0);

    // A transcript written without the hook is found by the next reindex.
    write(
        root,
        "School/Physics.ink/audio/r_01JBA0000000000000000000000.vtt",
        "WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nResonance frequency\n",
    );
    lib.reindex().unwrap();
    let hits = lib.search_all("resonance", 50).unwrap().hits;
    assert_eq!(hits.len(), 1);
    assert_eq!(
        hits[0].target.as_deref(),
        Some("r_01JBA0000000000000000000000")
    );

    // Search this book: only the notebook's hits.
    let r = lib.search_in("School/Physics.ink", "damping", 50).unwrap();
    assert_eq!(r.hits.len(), 2);
    assert!(r.hits.iter().all(|h| h.path == "School/Physics.ink"));

    // A new index built from the same files finds the same.
    let queries = ["damping", "nucleus", "kern", "pendulum", "resonance"];
    let before: Vec<_> = queries
        .iter()
        .map(|q| lib.search_all(q, 50).unwrap())
        .collect();
    drop(lib);
    let fresh = Library::open(root).unwrap();
    fresh.reindex().unwrap();
    for (q, old) in queries.iter().zip(before) {
        assert_eq!(fresh.search_all(q, 50).unwrap(), old, "{q}");
    }
}
