// SPDX-License-Identifier: GPL-3.0-or-later

use std::collections::BTreeSet;
use std::sync::Mutex;

use serde_json::Map;

use super::files::*;
use super::ocr::{self, PageFrame};
use super::raster::{dominant_tilt, rasterize};
use super::*;
use crate::ids::{LayerId, StrokeId};
use crate::ink::{Color, InkPoint, NewStroke, StrokeStyle};

fn stroke_with(tool: Tool, points: Vec<InkPoint>) -> Stroke {
    Stroke {
        id: StrokeId::generate(),
        layer: LayerId::parse("l-main").unwrap(),
        z: "a0".into(),
        style: StrokeStyle::for_pen(tool, Color::rgba(0, 0, 0, 255), 1.5),
        created: 1_761_390_000_000,
        author: "d-test".into(),
        transform: None,
        points,
        extra: Map::new(),
    }
}

/// A zigzag "word" from `x` to `x + w` on the baseline `y`, tilted by
/// `deg`.
fn word_at(x: f64, y: f64, w: f64, deg: f64) -> Vec<Stroke> {
    let (s, c) = deg.to_radians().sin_cos();
    let at = |dx: f64, dy: f64| (x + dx * c - dy * s, y + dx * s + dy * c);
    let mut strokes = Vec::new();
    let mut start = 0.0;
    while start < w {
        let pts = (0..=8)
            .map(|i| {
                let dx = start + f64::from(i) * 1.5;
                let dy = if i % 2 == 0 { 0.0 } else { -12.0 };
                let (px, py) = at(dx, dy);
                InkPoint::new(px, py, i * 8)
            })
            .collect();
        strokes.push(stroke_with(Tool::Ballpoint, pts));
        start += 14.0;
    }
    strokes
}

/// Reads columns of ink in the picture as words, separated by at least
/// `gap` white pixels, and names them from `texts` in order.
struct ColumnEngine {
    texts: Vec<&'static str>,
    gap: u32,
    seen: Mutex<Vec<GrayImage>>,
}

impl ColumnEngine {
    fn new(texts: &[&'static str]) -> Self {
        ColumnEngine {
            texts: texts.to_vec(),
            gap: 24,
            seen: Mutex::new(Vec::new()),
        }
    }
}

impl TextRecognizer for ColumnEngine {
    fn info(&self) -> EngineInfo {
        EngineInfo {
            id: "test-columns".into(),
            version: "1".into(),
            input: InputKind::Image,
        }
    }

    fn languages(&self) -> Vec<String> {
        vec!["nl".into(), "en".into()]
    }

    fn recognize(&self, input: Input<'_>, _: &Request<'_>) -> Result<Vec<EngineWord>, String> {
        let Input::Image(img) = input else {
            return Err("expected an image".into());
        };
        self.seen.lock().unwrap().push(img.clone());
        let ink = |x: u32, y: u32| img.pixels[(y * img.width + x) as usize] < 128;
        let mut runs: Vec<[u32; 4]> = Vec::new();
        let mut white = u32::MAX;
        for x in 0..img.width {
            let ys: Vec<u32> = (0..img.height).filter(|&y| ink(x, y)).collect();
            if ys.is_empty() {
                white = white.saturating_add(1);
                continue;
            }
            let (y0, y1) = (ys[0], *ys.last().unwrap());
            match runs.last_mut() {
                Some(r) if white < self.gap => {
                    r[2] = x;
                    r[1] = r[1].min(y0);
                    r[3] = r[3].max(y1);
                }
                _ => runs.push([x, y0, x, y1]),
            }
            white = 0;
        }
        Ok(runs
            .iter()
            .zip(&self.texts)
            .map(|(r, t)| EngineWord {
                text: (*t).into(),
                alt: vec![format!("{t}x")],
                conf: 0.876,
                bbox: Some(r.map(f64::from)),
                line: None,
            })
            .collect())
    }
}

/// Returns fixed words without boxes, like ML Kit Digital Ink.
struct InkEngine(Vec<&'static str>);

impl TextRecognizer for InkEngine {
    fn info(&self) -> EngineInfo {
        EngineInfo {
            id: "test-ink".into(),
            version: "2".into(),
            input: InputKind::Ink,
        }
    }

    fn languages(&self) -> Vec<String> {
        vec!["ar".into(), "nl-NL".into()]
    }

    fn recognize(&self, input: Input<'_>, _: &Request<'_>) -> Result<Vec<EngineWord>, String> {
        let Input::Ink(traces) = input else {
            return Err("expected ink".into());
        };
        assert!(traces.iter().all(|t| t.points[0].2 >= 1_761_390_000_000));
        Ok(self
            .0
            .iter()
            .map(|t| EngineWord {
                text: (*t).into(),
                alt: Vec::new(),
                conf: 0.5,
                bbox: None,
                line: None,
            })
            .collect())
    }
}

fn ids(strokes: &[Stroke]) -> Vec<String> {
    let mut v: Vec<String> = strokes.iter().map(|s| s.id.as_str().to_owned()).collect();
    v.sort();
    v
}

#[test]
fn image_engine_words_get_their_strokes() {
    let a = word_at(20.0, 100.0, 60.0, 0.0);
    let b = word_at(140.0, 100.0, 40.0, 0.0);
    let page: Vec<Stroke> = a.iter().chain(&b).cloned().collect();
    let engine = ColumnEngine::new(&["hallo", "wereld"]);
    let file = recognize_strokes(&page, &engine, &RecognizeOptions::default()).unwrap();
    assert_eq!(file.engine, "test-columns");
    assert_eq!(file.plain_text(), "hallo wereld");
    assert_eq!(file.words[0].strokes, ids(&a));
    assert_eq!(file.words[1].strokes, ids(&b));
    assert_eq!(file.words[0].conf, 0.88);
    // The box is the strokes' own box, in page pt.
    assert!(file.words[0].bbox[0] >= 19.0 && file.words[0].bbox[0] <= 21.0);
    assert!(file.words[1].bbox[3] <= 101.0);

    // The picture is black on white at 2 px per pt with the margin.
    let img = engine.seen.lock().unwrap()[0].clone();
    let span = page
        .iter()
        .filter_map(|s| s.bbox())
        .fold(f64::MAX, |m, b| m.min(b[0]));
    assert!(span > 0.0);
    assert!(img.width as f64 >= (160.0 + 2.0 * raster::MARGIN) * raster::SCALE);
    assert_eq!(img.pixels[0], 255);
}

#[test]
fn rasterizing_is_deterministic() {
    let page = word_at(20.0, 100.0, 80.0, 7.0);
    let refs: Vec<&Stroke> = page.iter().collect();
    let one = rasterize(&refs).unwrap().image;
    let two = rasterize(&refs).unwrap().image;
    assert_eq!(one, two);
    assert_eq!(ocr::image_hash(&one), ocr::image_hash(&two));
}

#[test]
fn tilted_writing_is_turned_level() {
    let page: Vec<Stroke> = word_at(20.0, 100.0, 60.0, 12.0)
        .into_iter()
        .chain(word_at(
            20.0 + 120.0 * 12f64.to_radians().cos(),
            100.0 + 120.0 * 12f64.to_radians().sin(),
            60.0,
            12.0,
        ))
        .collect();
    let refs: Vec<&Stroke> = page.iter().collect();
    let tilt = dominant_tilt(&refs).to_degrees();
    assert!((tilt - 12.0).abs() < 3.0, "tilt {tilt}");
    // Level writing and a steep scribble are left alone.
    let level = word_at(20.0, 100.0, 120.0, 0.0);
    assert_eq!(dominant_tilt(&level.iter().collect::<Vec<_>>()), 0.0);

    let engine = ColumnEngine::new(&["een", "twee"]);
    let file = recognize_strokes(&page, &engine, &RecognizeOptions::default()).unwrap();
    assert_eq!(file.plain_text(), "een twee");
    assert_eq!(
        file.words[0].strokes.len() + file.words[1].strokes.len(),
        page.len()
    );
}

#[test]
fn highlighter_and_shapes_are_left_out() {
    let mut page = word_at(20.0, 100.0, 60.0, 0.0);
    let hash = ink_hash(&page.iter().collect::<Vec<_>>());
    page.push(stroke_with(
        Tool::Highlighter,
        (0..20)
            .map(|i| InkPoint::new(10.0 + f64::from(i) * 5.0, 95.0, 0))
            .collect(),
    ));
    let mut shape = stroke_with(
        Tool::Ballpoint,
        vec![InkPoint::new(300.0, 10.0, 0), InkPoint::new(400.0, 80.0, 5)],
    );
    shape
        .extra
        .insert("shape".into(), serde_json::json!({"type": "line"}));
    page.push(shape);

    let engine = ColumnEngine::new(&["woord", "extra"]);
    let file = recognize_strokes(&page, &engine, &RecognizeOptions::default()).unwrap();
    assert_eq!(file.ink_hash, hash);
    assert_eq!(file.plain_text(), "woord");
    assert!(is_current(&file, &page, true));
    assert!(!is_current(&file, &page, false));

    let all = RecognizeOptions {
        ignore_marks: false,
        ..RecognizeOptions::default()
    };
    let file = recognize_strokes(&page, &ColumnEngine::new(&["a", "b"]), &all).unwrap();
    assert_ne!(file.ink_hash, hash);
}

#[test]
fn ink_engine_words_are_paired_with_stroke_groups() {
    let first = word_at(20.0, 100.0, 50.0, 0.0);
    let second = word_at(120.0, 100.0, 50.0, 0.0);
    let page: Vec<Stroke> = first.iter().chain(&second).cloned().collect();

    let file = recognize_strokes(
        &page,
        &InkEngine(vec!["goede", "morgen"]),
        &RecognizeOptions::default(),
    )
    .unwrap();
    assert_eq!(file.plain_text(), "goede morgen");
    assert_eq!(file.words[0].strokes, ids(&first));
    assert_eq!(file.words[1].strokes, ids(&second));

    // Arabic reads right to left: the first word is the right-hand group.
    let file = recognize_strokes(
        &page,
        &InkEngine(vec!["صباح", "الخير"]),
        &RecognizeOptions::default(),
    )
    .unwrap();
    assert_eq!(file.words[0].text, "صباح");
    assert_eq!(file.words[0].strokes, ids(&second));
    assert_eq!(file.plain_text(), "صباح الخير");

    // Counts that do not agree: every word gets the whole box.
    let file = recognize_strokes(
        &page,
        &InkEngine(vec!["een", "twee", "drie"]),
        &RecognizeOptions::default(),
    )
    .unwrap();
    assert_eq!(file.words.len(), 3);
    assert!(
        file.words
            .iter()
            .all(|w| w.strokes.is_empty() && w.bbox[0] < 21.0)
    );
}

/// "Math" on Android: ML Kit reads the strokes as ink, and the core turns
/// its words into a formula.
#[test]
fn ink_engine_reads_a_formula_for_math() {
    use crate::math::MathSettings;
    use crate::math::recognize::recognize_math;

    let page: Vec<Stroke> = [20.0, 70.0, 120.0]
        .iter()
        .flat_map(|x| word_at(*x, 100.0, 30.0, 0.0))
        .collect();
    let engine = InkEngine(vec!["2x+3", "=", "7"]);
    let r = recognize_math(
        &page,
        None,
        Some(&engine),
        &RecognizeOptions::default(),
        &MathSettings::default(),
    )
    .unwrap();
    assert!(r.from_text);
    assert_eq!(r.engine, "test-ink");
    assert_eq!(r.candidates[0].latex, "2x+3=7");
    assert_eq!(r.candidates[0].conf, 0.5);

    // Nothing to read: no readings, so the sheet asks for the formula.
    let r = recognize_math(
        &[],
        None,
        Some(&engine),
        &RecognizeOptions::default(),
        &MathSettings::default(),
    )
    .unwrap();
    assert!(r.candidates.is_empty());
}

#[test]
fn lines_are_read_top_to_bottom() {
    let words = vec![
        EngineWord {
            text: "tweede".into(),
            alt: vec![],
            conf: 1.0,
            bbox: Some([10.0, 60.0, 50.0, 75.0]),
            line: None,
        },
        EngineWord {
            text: "regel".into(),
            alt: vec![],
            conf: 1.0,
            bbox: Some([60.0, 62.0, 90.0, 74.0]),
            line: None,
        },
        EngineWord {
            text: "eerste".into(),
            alt: vec![],
            conf: 1.0,
            bbox: Some([12.0, 20.0, 50.0, 34.0]),
            line: None,
        },
    ];
    let placed = layout::place(words, &[], false);
    let file = TextFile {
        words: placed,
        ..TextFile::new(&ColumnEngine::new(&[]).info(), &[], String::new())
    };
    assert_eq!(file.plain_text(), "eerste\ntweede regel");
    assert_eq!(file.words[2].line, 1);
}

#[test]
fn engine_choice_follows_languages_and_setting() {
    let platform = ColumnEngine::new(&[]);
    let core = InkEngine(vec![]);
    let nl = vec!["nl-BE".to_string()];
    let ar = vec!["ar".to_string()];
    let pick = |p, c, langs: &[String], s| choose_engine(p, c, langs, s).map(|e| e.info().id);
    assert_eq!(
        pick(Some(&platform), Some(&core), &nl, EngineSetting::Automatic).as_deref(),
        Some("test-columns")
    );
    assert_eq!(
        pick(Some(&platform), Some(&core), &ar, EngineSetting::Automatic).as_deref(),
        Some("test-ink")
    );
    assert_eq!(
        pick(Some(&platform), None, &ar, EngineSetting::Automatic).as_deref(),
        Some("test-columns")
    );
    assert_eq!(
        pick(Some(&platform), None, &nl, EngineSetting::CoreOnly),
        None
    );
    assert!(covers(
        &["nl-NL".into(), "EN".into()],
        &["nl".into(), "en-GB".into()]
    ));
}

#[test]
fn formulas_are_spotted() {
    assert!(looks_like_math("x^2 + 3x = 10"));
    assert!(looks_like_math("a/b = 3/4"));
    assert!(!looks_like_math("de celkern = het centrum"));
    assert!(!looks_like_math("2025"));
}

#[test]
fn text_file_round_trips() {
    let dir = tempfile::tempdir().unwrap();
    let page = crate::ids::PageId::generate();
    let path = text_path(dir.path(), &page);
    assert!(path.to_string_lossy().ends_with(".text.json"));
    assert_eq!(read_text(&path).unwrap(), None);

    let mut file = TextFile::new(&ColumnEngine::new(&[]).info(), &["nl".into()], "ab".into());
    file.words.push(Word {
        text: "celkern".into(),
        alt: vec![],
        conf: 0.91,
        bbox: [1.0, 2.0, 3.0, 4.0],
        line: 0,
        strokes: vec![],
    });
    assert!(write_text(&path, &file).unwrap());
    assert!(!write_text(&path, &file).unwrap());
    let json = std::fs::read_to_string(&path).unwrap();
    assert!(json.contains("\"format\": \"inkstead-text/1\"") && json.contains("\"inkHash\""));
    assert!(!json.contains("\"alt\"") && !json.contains("\"strokes\""));
    assert_eq!(read_text(&path).unwrap(), Some(file));

    std::fs::write(&path, r#"{"format": "inkstead-text/2"}"#).unwrap();
    assert_eq!(read_text(&path).unwrap(), None);
}

/// Reads a gray picture whose words are dark blocks; for OCR tests.
struct BlockEngine;

impl TextRecognizer for BlockEngine {
    fn info(&self) -> EngineInfo {
        EngineInfo {
            id: "test-ocr".into(),
            version: "1".into(),
            input: InputKind::Image,
        }
    }

    fn languages(&self) -> Vec<String> {
        vec!["nl".into()]
    }

    fn recognize(&self, _: Input<'_>, req: &Request<'_>) -> Result<Vec<EngineWord>, String> {
        assert!(req.printed);
        Ok(vec![
            EngineWord {
                text: "Inleiding".into(),
                alt: vec![],
                conf: 0.99,
                bbox: Some([100.0, 50.0, 300.0, 80.0]),
                line: Some(0),
            },
            EngineWord {
                text: "tekst".into(),
                alt: vec![],
                conf: 0.9,
                bbox: Some([100.0, 120.0, 200.0, 150.0]),
                line: Some(1),
            },
        ])
    }
}

#[test]
fn ocr_pages_are_stored_in_page_units() {
    let dir = tempfile::tempdir().unwrap();
    let pdf = dir.path().join("Hoofdstuk 3.pdf");
    assert_eq!(ocr_path(&pdf), dir.path().join("Hoofdstuk 3.pdf.ocr.json"));

    let img = GrayImage {
        width: 1000,
        height: 2000,
        pixels: vec![255; 2_000_000],
    };
    let frame = |page| PageFrame {
        page,
        unit: "pt".into(),
        width: 500.0,
        height: 1000.0,
    };
    let langs = vec!["nl".to_string()];
    let p2 = ocr::recognize_file_page(&pdf, &img, &frame(2), &BlockEngine, &langs).unwrap();
    assert_eq!(p2.words[0].bbox, [50.0, 25.0, 150.0, 40.0]);
    assert_eq!(p2.plain_text(), "Inleiding\ntekst");
    ocr::recognize_file_page(&pdf, &img, &frame(0), &BlockEngine, &langs).unwrap();

    let stored = read_ocr(&ocr_path(&pdf)).unwrap().unwrap();
    assert_eq!(
        stored.pages.iter().map(|p| p.page).collect::<Vec<_>>(),
        vec![0, 2]
    );
    assert_eq!(stored.pages[0].engine, None);

    let text_layer: BTreeSet<u32> = [1].into();
    let done = ocr::done_pages(&pdf).unwrap();
    assert_eq!(ocr::plan(6, 3, &text_layer, &done), vec![3, 4, 5]);
    assert_eq!(
        ocr::plan(6, 4, &text_layer, &BTreeSet::new()),
        vec![4, 5, 0, 2, 3]
    );
    assert_eq!(
        ocr::progress(&pdf, 6, &text_layer).unwrap(),
        ocr::Progress { done: 2, total: 5 }
    );

    let bad = GrayImage {
        width: 10,
        height: 10,
        pixels: vec![0; 5],
    };
    assert!(ocr::recognize_image(&bad, &frame(0), &BlockEngine, &langs).is_err());
    assert!(ocr::recognize_image(&img, &frame(0), &InkEngine(vec![]), &langs).is_err());
}

#[test]
fn another_engine_is_noted_per_page() {
    let mut file = OcrFile::new(&BlockEngine.info(), &[]);
    let page = |n| OcrPage {
        page: n,
        unit: "px".into(),
        width: 1.0,
        height: 1.0,
        image_hash: String::new(),
        engine: None,
        engine_version: None,
        words: vec![],
    };
    file.put(page(1), &BlockEngine.info());
    file.put(page(0), &ColumnEngine::new(&[]).info());
    assert_eq!(file.pages[0].engine.as_deref(), Some("test-columns"));
    assert_eq!(file.pages[1].engine, None);
    file.put(page(0), &BlockEngine.info());
    assert_eq!(file.pages.len(), 2);
    assert_eq!(file.pages[0].engine, None);
}

#[test]
fn notebook_pages_are_recognized_once() {
    let dir = tempfile::tempdir().unwrap();
    let lib = crate::Library::open(dir.path()).unwrap();
    let summary = lib.create_notebook("Biologie").unwrap();
    let book = lib
        .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
        .unwrap();
    let id = book.pages()[0].id.clone();
    // An empty page has nothing to recognize.
    assert!(pages_to_recognize(&book, true).unwrap().is_empty());

    let page = book.open_page(&id).unwrap();
    for s in word_at(20.0, 100.0, 60.0, 0.0) {
        page.add_stroke(NewStroke {
            layer: None,
            style: s.style,
            points: s.points,
        })
        .unwrap();
    }
    page.save().unwrap();
    assert_eq!(pages_to_recognize(&book, true).unwrap(), vec![id.clone()]);

    let strokes = book.open_page(&id).unwrap().strokes();
    let engine = ColumnEngine::new(&["celkern"]);
    let file = recognize_page(
        &book.dir(),
        &id,
        &strokes,
        &engine,
        &RecognizeOptions::default(),
    )
    .unwrap();
    assert_eq!(file.plain_text(), "celkern");
    assert!(pages_to_recognize(&book, true).unwrap().is_empty());
    // A current result is not recognized again.
    recognize_page(
        &book.dir(),
        &id,
        &strokes,
        &engine,
        &RecognizeOptions::default(),
    )
    .unwrap();
    assert_eq!(engine.seen.lock().unwrap().len(), 1);
}

#[test]
fn a_corrected_word_survives_a_new_recognition_of_its_ink() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("p-01JBX4Q8RW3KZ5V7N2M4C6T8E0.text.json");
    let word = |text: &str, strokes: &[&str]| Word {
        text: text.into(),
        alt: vec!["nucleus".into()],
        conf: 0.4,
        bbox: [1.0, 2.0, 3.0, 4.0],
        line: 0,
        strokes: strokes.iter().map(|s| (*s).to_owned()).collect(),
    };
    let mut file = TextFile::new(&ColumnEngine::new(&[]).info(), &["en".into()], "ab".into());
    file.words = vec![word("nuclues", &["s-2", "s-1"]), word("cell", &["s-3"])];
    write_text(&path, &file).unwrap();

    let mut stored = read_text(&path).unwrap().unwrap();
    assert!(
        !stored.correct(&["s-9".into()], "x"),
        "no word has that ink"
    );
    assert!(stored.correct(&["s-1".into(), "s-2".into()], "nucleus"));
    write_text(&path, &stored).unwrap();
    assert_eq!(read_text(&path).unwrap().unwrap().words[0].text, "nucleus");

    // A new result for the same ink keeps the correction.
    let mut again = file.clone();
    again.words[1].text = "cells".into();
    write_text(&path, &again).unwrap();
    let back = read_text(&path).unwrap().unwrap();
    assert_eq!(back.words[0].text, "nucleus");
    assert_eq!(back.words[0].conf, 1.0);
    assert_eq!(back.words[1].text, "cells");

    // Taken off again.
    let mut off = back.clone();
    assert!(off.correct(&["s-2".into(), "s-1".into()], ""));
    assert!(off.fixes.is_empty());
}

/// `word_at` strokes written at `created`, 300 ms apart.
fn written_at(x: f64, y: f64, w: f64, created: i64) -> Vec<Stroke> {
    let mut strokes = word_at(x, y, w, 0.0);
    for (i, s) in strokes.iter_mut().enumerate() {
        s.created = created + i as i64 * 300;
    }
    strokes
}

fn pass_sizes(strokes: &[Stroke]) -> Vec<usize> {
    let refs: Vec<&Stroke> = strokes.iter().collect();
    passes::passes(&refs).iter().map(Vec::len).collect()
}

#[test]
fn a_page_without_ink_over_ink_is_read_in_one_pass() {
    let t0 = 1_761_390_000_000;
    // Two lines written a minute apart, and a word added beside the first
    // one later: nothing is written over anything.
    let mut page = written_at(20.0, 100.0, 60.0, t0);
    page.extend(written_at(20.0, 140.0, 60.0, t0 + 60_000));
    page.extend(written_at(100.0, 100.0, 40.0, t0 + 120_000));
    assert_eq!(pass_sizes(&page), vec![page.len()]);
    assert_eq!(pass_sizes(&[]), vec![0]);
    // Ink crossing ink in the same stretch of writing (the bar of a `t`,
    // a word crossed out right away) stays together too.
    let mut crossed = written_at(20.0, 100.0, 60.0, t0);
    crossed.extend(written_at(30.0, 102.0, 40.0, t0 + 1_000));
    assert_eq!(pass_sizes(&crossed), vec![crossed.len()]);
}

#[test]
fn ink_written_later_over_ink_is_a_pass_of_its_own() {
    let t0 = 1_761_390_000_000;
    let under = written_at(20.0, 100.0, 60.0, t0);
    let over = written_at(40.0, 104.0, 60.0, t0 + 60_000);
    let again = written_at(60.0, 106.0, 60.0, t0 + 120_000);
    let page: Vec<Stroke> = under.iter().chain(&over).chain(&again).cloned().collect();
    // Each layer of writing is read on its own, oldest first.
    assert_eq!(
        pass_sizes(&page),
        vec![under.len(), over.len(), again.len()]
    );

    // The engine is asked once per pass, and each pass keeps its lines.
    let engine = ColumnEngine::new(&["a", "b", "c"]);
    let file = recognize_strokes(&page, &engine, &RecognizeOptions::default()).unwrap();
    assert_eq!(engine.seen.lock().unwrap().len(), 3);
    let lines: BTreeSet<u32> = file.words.iter().map(|w| w.line).collect();
    assert_eq!(lines.len(), 3, "{:?}", file.words);
    let under_ids = ids(&under);
    let first = file
        .words
        .iter()
        .find(|w| w.strokes == under_ids)
        .expect("the earlier ink is one word of its own");
    assert_eq!(first.line, 0);
    // The stored hash still covers every stroke.
    assert!(is_current(&file, &page, false));
}
