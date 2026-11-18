// SPDX-License-Identifier: GPL-3.0-or-later

use std::collections::{BTreeMap, HashMap};
use std::time::Instant;

use super::*;
use crate::ink::Stroke;
use crate::math::MathSettings;
use crate::math::tests_ink::write;
use crate::recognize::layout::stroke_words;
use crate::recognize::{
    EngineInfo, EngineWord, Input, InputKind, RecognizeOptions, Request, TextRecognizer,
    recognize_strokes,
};

fn page(lines: &[&str]) -> LivePage {
    page_with(lines, &MathSettings::default())
}

fn page_with(lines: &[&str], settings: &MathSettings) -> LivePage {
    let lines: Vec<PageLine> = lines.iter().map(|t| PageLine::plain(t)).collect();
    compute(&lines, settings)
}

fn answer(p: &LivePage, line: usize) -> &str {
    &p.line(line).unwrap().answer
}

#[test]
fn declarations_formulas_and_plain_expressions() {
    let p = page(&[
        "Photo exposure",
        "S = 1600",
        "t_1 = 3",
        "n = 2",
        "e = S / (t_1 × n²) =",
        "3/4 + 2^5 =",
        "ISO = 150",
        "ISO × 2 =",
    ]);
    assert!(p.line(0).is_none(), "prose is left alone");
    let s = p.line(1).unwrap();
    assert_eq!(s.name.as_deref(), Some("S"));
    assert!(!s.shows_answer);
    assert_eq!(s.answer, "");
    assert_eq!(s.value, Some(1600.0));
    assert_eq!(answer(&p, 4), "133.3333");
    let e = p.line(4).unwrap();
    assert_eq!(e.name.as_deref(), Some("e"));
    assert_eq!(e.uses, vec!["S", "n", "t_1"]);
    assert_eq!(e.filled, "e = 1600/(3 × 2²) =");
    // The written × stays a sign (#171).
    assert_eq!(e.latex, "e=\\frac{S}{t_{1} \\times n^{2}}=");
    assert_eq!(answer(&p, 5), "32.75");
    assert_eq!(answer(&p, 7), "300");
    assert_eq!(p.line(7).unwrap().uses, vec!["ISO"]);
    assert_eq!(
        p.variable("e").unwrap().value.map(|v| v.round()),
        Some(133.0)
    );
    assert_eq!(p.variables.len(), 5);
}

#[test]
fn formulas_may_use_names_declared_further_down() {
    let p = page(&["a = b + 1 =", "c × 2 =", "b = c × 10", "c = 4"]);
    assert_eq!(answer(&p, 0), "41");
    assert_eq!(answer(&p, 1), "8");
    assert_eq!(p.variable("b").unwrap().value, Some(40.0));
}

#[test]
fn a_missing_name_is_named() {
    let p = page(&["x = 2", "y = x + w", "y × 3 =", "Total ="]);
    let y = p.line(1).unwrap();
    assert_eq!(y.status, LiveStatus::Missing);
    assert_eq!(y.answer, MISSING);
    assert_eq!(y.missing, vec!["w"]);
    let f = p.line(2).unwrap();
    assert_eq!(f.status, LiveStatus::Missing);
    assert_eq!(f.missing, vec!["w"], "missing names carry over");
    assert_eq!(p.line(3).unwrap().missing, vec!["Total"]);
    let p = page(&["a = 2", "b = 3", "ab ="]);
    assert_eq!(answer(&p, 2), "6", "letters next to each other multiply");
    assert_eq!(f.filled, "y × 3 =");
}

#[test]
fn the_lowest_declaration_wins_and_both_are_marked() {
    let p = page(&["p = 7", "p × 2 =", "p = 11"]);
    assert_eq!(answer(&p, 1), "22");
    let first = p.line(0).unwrap();
    let last = p.line(2).unwrap();
    assert!(!first.active);
    assert!(last.active);
    assert_eq!(first.duplicates, vec![2]);
    assert_eq!(last.duplicates, vec![0]);
    assert_eq!(p.variable("p").unwrap().line, 2);
}

#[test]
fn loops_name_the_lines_that_depend_on_each_other() {
    let p = page(&[
        "a = b + 1",
        "b = a + 1",
        "c = c + 1",
        "a × 2 =",
        "d = 5",
        "d =",
    ]);
    for l in [0, 1] {
        let line = p.line(l).unwrap();
        assert_eq!(line.status, LiveStatus::Loop);
        assert_eq!(line.answer, LOOP);
        assert_eq!(line.loop_lines, vec![0, 1]);
    }
    assert_eq!(
        p.line(2).unwrap().loop_lines,
        vec![2],
        "a name using itself"
    );
    let uses = p.line(3).unwrap();
    assert_eq!(uses.status, LiveStatus::Loop);
    assert_eq!(uses.loop_lines, vec![0, 1]);
    assert_eq!(answer(&p, 5), "5");
}

#[test]
fn division_by_zero_is_undefined() {
    let p = page(&["z = 0", "5 / z =", "q = 1 / z", "q + 1 ="]);
    assert_eq!(p.line(1).unwrap().status, LiveStatus::Undefined);
    assert_eq!(answer(&p, 1), UNDEFINED);
    assert_eq!(answer(&p, 3), UNDEFINED);
}

#[test]
fn unreadable_formulas_ask() {
    let p = page(&["3 + * =", "∫x ="]);
    assert_eq!(p.line(0).unwrap().status, LiveStatus::Syntax);
    assert_eq!(answer(&p, 0), MISSING);
    assert!(!p.line(0).unwrap().detail.is_empty());
    assert_eq!(p.line(1).unwrap().status, LiveStatus::Syntax);
}

#[test]
fn eastern_arabic_digits_and_separators() {
    let arabic = MathSettings {
        separator: '\u{066B}',
        ..MathSettings::default()
    };
    let p = page_with(&["x = ١٦٠٠", "y = ٢٫٥", "x / y =", "y / 2 ="], &arabic);
    assert_eq!(answer(&p, 2), "640");
    assert_eq!(answer(&p, 3), "1٫25");
    assert_eq!(p.line(3).unwrap().filled, "2٫5/2 =");
    let comma = MathSettings {
        separator: ',',
        decimals: 2,
        ..MathSettings::default()
    };
    let p = page_with(&["r = 2,5", "r × 3 =", "r / 3 ="], &comma);
    assert_eq!(answer(&p, 1), "7,5");
    assert_eq!(answer(&p, 2), "0,83");
    assert_eq!(p.line(2).unwrap().filled, "2,5/3 =");
}

#[test]
fn units_after_a_number_are_ignored() {
    let p = page(&[
        "w = 1600 mm",
        "h = 30°",
        "n = 2",
        "k = 3 n",
        "w / 2 =",
        "k =",
    ]);
    assert_eq!(answer(&p, 4), "800");
    assert_eq!(p.variable("h").unwrap().value, Some(30.0));
    assert_eq!(
        answer(&p, 5),
        "6",
        "a declared name after a number is a product"
    );
}

#[test]
fn names_with_subscripts_and_greek_letters() {
    assert_eq!(read_name("t_1").as_deref(), Some("t_1"));
    assert_eq!(read_name("t_{12}").as_deref(), Some("t_12"));
    assert_eq!(read_name("t₁").as_deref(), Some("t_1"));
    assert_eq!(read_name("t1").as_deref(), Some("t_1"));
    assert_eq!(read_name("t_12").as_deref(), Some("t_12"));
    assert_eq!(read_name("ISO").as_deref(), Some("ISO"));
    assert_eq!(read_name("θ").as_deref(), Some("theta"));
    assert_eq!(read_name("sin"), None);
    assert_eq!(read_name("pi"), None);
    assert_eq!(read_name("3x"), None);
    let p = page(&["t1 = 3", "t₂ = 4", "t1 + t_2 =", "θ = 90", "sin θ ="]);
    assert_eq!(answer(&p, 2), "7");
    let deg = MathSettings {
        degrees: true,
        ..MathSettings::default()
    };
    let p = page_with(&["θ = 90", "sin θ ="], &deg);
    assert_eq!(answer(&p, 1), "1");
}

#[test]
fn prose_with_an_equals_sign_is_not_math() {
    let p = page(&["Mood = good", "Plan = later", "x = y", "y = 2", "x + 1 ="]);
    assert!(p.line(0).is_none());
    assert!(p.line(1).is_none());
    assert_eq!(answer(&p, 4), "3", "a name pointing at a name counts");
}

#[test]
fn kept_answers_are_not_written_again() {
    let p = page(&["x = 2 + 3 = 5", "x × 2 =", "2 + 2 = 4"]);
    assert_eq!(p.line(0).unwrap().answer, "");
    assert_eq!(p.variable("x").unwrap().value, Some(5.0));
    assert_eq!(answer(&p, 1), "10");
    assert!(p.line(2).is_none());
}

#[test]
fn a_declared_e_is_a_variable_not_the_constant() {
    let p = page(&["e = 2", "e × 3 =", "f = ln(2.718281828459045) ="]);
    assert_eq!(answer(&p, 1), "6");
    let p = page(&["e ="]);
    assert_eq!(
        answer(&p, 0),
        "2.7183",
        "without a declaration e is Euler's number"
    );
}

#[test]
fn a_changed_value_reports_the_name_and_the_answers() {
    let before = page(&["p = 7", "p × 2 =", "p + 1 =", "q = p × 3", "q =", "5 + 5 ="]);
    let after = page(&[
        "p = 11",
        "p × 2 =",
        "p + 1 =",
        "q = p × 3",
        "q =",
        "5 + 5 =",
    ]);
    let change = diff(&before, &after);
    assert_eq!(change.changed, vec!["p"]);
    assert_eq!(change.updated, vec![1, 2, 4]);
    assert!(diff(&after, &after).is_empty());
}

#[test]
fn reading_order_comes_from_the_recognized_lines() {
    use crate::recognize::files::{TextFile, Word};
    let word = |text: &str, x: f64, y: f64, line: u32, stroke: &str| Word {
        text: text.into(),
        alt: Vec::new(),
        conf: 0.9,
        bbox: [x, y, x + 10.0 * text.chars().count() as f64, y + 20.0],
        line,
        strokes: vec![stroke.into()],
    };
    let mut file = TextFile {
        format: crate::recognize::files::TEXT_FORMAT.into(),
        engine: "test".into(),
        engine_version: "1".into(),
        lang: vec!["en".into()],
        ink_hash: String::new(),
        // A right-to-left recognizer may list a line's words from the
        // right: the formula still reads left to right.
        words: vec![
            word("7", 60.0, 10.0, 0, "s_3"),
            word("=", 40.0, 10.0, 0, "s_2"),
            word("p", 20.0, 10.0, 0, "s_1"),
            word("p×2", 20.0, 50.0, 1, "s_4"),
            word("=", 60.0, 50.0, 1, "s_5"),
        ],
        fixes: Vec::new(),
    };
    let p = compute(&lines_from_text(&file), &MathSettings::default());
    assert_eq!(p.line(0).unwrap().text, "p = 7");
    assert_eq!(answer(&p, 1), "14");
    let span = p.line(0).unwrap().name_span.clone().unwrap();
    assert_eq!(span.strokes, vec!["s_1"]);
    assert_eq!(span.bbox, [20.0, 10.0, 30.0, 30.0]);
    let f = p.line(1).unwrap();
    assert_eq!(f.answer_at, [75.0, 50.0]);
    assert_eq!(f.strokes, vec!["s_4", "s_5"]);
    // A correction by stroke id is read: 7 was meant as 1.
    assert!(file.correct(&["s_3".into()], "1"));
    file.words[0].text = "7".into();
    let p = compute(&lines_from_text(&file), &MathSettings::default());
    assert_eq!(answer(&p, 1), "2");
}

/// AUD-21 "Done when": with 50 formulas on a page, every dependent answer
/// is updated within 50 ms of a new value being read.
#[test]
fn fifty_formulas_recompute_within_50_ms() {
    let mut lines: Vec<String> = vec!["p = 7".into()];
    for i in 0..50 {
        let prev = if i == 0 {
            "p".to_owned()
        } else {
            format!("v_{}", i - 1)
        };
        lines.push(format!("v_{i} = {prev} × 1.01 + p / {} =", i + 1));
    }
    let before = page(&lines.iter().map(String::as_str).collect::<Vec<_>>());
    lines[0] = "p = 11".into();
    let refs: Vec<&str> = lines.iter().map(String::as_str).collect();
    let start = Instant::now();
    let after = page(&refs);
    let change = diff(&before, &after);
    let took = start.elapsed();
    assert_eq!(change.changed, vec!["p"]);
    assert_eq!(change.updated.len(), 50);
    assert!(after.lines.iter().all(|l| l.status == LiveStatus::Ok));
    assert!(took.as_millis() < 50, "took {took:?}");
}

#[test]
fn answers_go_into_the_svg() {
    let mut line = PageLine::plain("2 + 3 =");
    line.words[0].bbox = [10.0, 20.0, 60.0, 40.0];
    let mut missing = PageLine::plain("w + 1 =");
    missing.words[0].bbox = [10.0, 60.0, 60.0, 80.0];
    let p = compute(&[line, missing], &MathSettings::default());
    let svg = answers_svg(&p);
    assert!(svg.contains(">5</text>"), "{svg}");
    assert!(
        svg.contains("fill=\"#7d4f00\" direction=\"ltr\">?</text>"),
        "{svg}"
    );
    let page_svg = with_overlay("<svg>\n</svg>\n".into(), &svg);
    assert!(page_svg.ends_with("</g>\n</svg>\n"));
    assert_eq!(with_overlay("<svg/>".into(), ""), "<svg/>");
}

mod notebook {
    use super::super::page::KEY;
    use super::*;
    use crate::library::Library;
    use crate::recognize::files::{self, TextFile, Word};

    fn book() -> (tempfile::TempDir, Library, crate::Notebook) {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Math").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        (dir, lib, book)
    }

    fn write_lines(book: &crate::Notebook, page: &crate::PageId, lines: &[&str]) {
        let words = lines
            .iter()
            .enumerate()
            .map(|(i, t)| Word {
                text: (*t).into(),
                alt: Vec::new(),
                conf: 0.9,
                bbox: [10.0, 30.0 * i as f64, 110.0, 30.0 * i as f64 + 20.0],
                line: i as u32,
                strokes: vec![format!("s_{i}")],
            })
            .collect();
        let file = TextFile {
            format: files::TEXT_FORMAT.into(),
            engine: "test".into(),
            engine_version: "1".into(),
            lang: vec!["en".into()],
            ink_hash: String::new(),
            words,
            fixes: Vec::new(),
        };
        files::write_text(&files::text_path(&book.dir(), page), &file).unwrap();
    }

    #[test]
    fn page_and_notebook_setting() {
        let (_dir, _lib, book) = book();
        let first = book.pages()[0].id.clone();
        let second = book
            .add_page(crate::PaperSize::A4, crate::Orientation::Portrait)
            .unwrap();
        assert_eq!(book.live_math_mode(&first), LiveMathMode::Off);

        book.set_live_math_mode(&first, LiveMathMode::Page).unwrap();
        assert_eq!(book.live_math_mode(&first), LiveMathMode::Page);
        assert_eq!(book.live_math_mode(&second), LiveMathMode::Off);
        let json = std::fs::read_to_string(book.dir().join("book.json")).unwrap();
        assert!(json.contains(&format!("\"{KEY}\": true")), "{json}");

        book.set_live_math_mode(&second, LiveMathMode::Notebook)
            .unwrap();
        assert!(book.live_math_notebook());
        assert_eq!(book.live_math_mode(&second), LiveMathMode::Notebook);
        assert_eq!(
            book.live_math_mode(&first),
            LiveMathMode::Page,
            "own value wins"
        );

        // Off on a page that follows the notebook turns the notebook off.
        book.set_live_math_mode(&second, LiveMathMode::Off).unwrap();
        assert!(!book.live_math_notebook());
        assert_eq!(book.live_math_mode(&first), LiveMathMode::Page);

        // Off on a page of its own while the notebook is on: only that page.
        book.set_live_math_mode(&second, LiveMathMode::Notebook)
            .unwrap();
        book.set_live_math_mode(&first, LiveMathMode::Off).unwrap();
        assert_eq!(book.live_math_page(&first), Some(false));
        assert_eq!(book.live_math_mode(&first), LiveMathMode::Off);
        assert_eq!(book.live_math_mode(&second), LiveMathMode::Notebook);

        // Variables stay per page, also with the notebook switch on.
        write_lines(&book, &first, &["p = 7", "p × 2 ="]);
        write_lines(&book, &second, &["p × 2 ="]);
        book.set_live_math_mode(&first, LiveMathMode::Notebook)
            .unwrap();
        let s = MathSettings::default();
        let a = book.live_math(&first, &s).unwrap();
        let b = book.live_math(&second, &s).unwrap();
        assert!(a.on && b.on);
        assert_eq!(a.page.line(1).unwrap().answer, "14");
        assert_eq!(b.page.line(0).unwrap().answer, MISSING);
    }

    #[test]
    fn open_page_reports_changes_and_svg_holds_answers() {
        let (_dir, _lib, book) = book();
        let page = book.pages()[0].id.clone();
        let editor = book.open_editor(&page).unwrap();
        write_lines(&book, &page, &["p = 7", "p × 2 =", "p + 1 ="]);
        let s = MathSettings::default();
        let off = book.live_math(&page, &s).unwrap();
        assert!(!off.on);
        assert!(off.page.lines.is_empty());

        book.set_live_math_mode(&page, LiveMathMode::Page).unwrap();
        let first = book.live_math(&page, &s).unwrap();
        assert_eq!(first.page.line(1).unwrap().answer, "14");
        let svg = book.page_svg(&page).unwrap();
        assert!(svg.contains(">14</text>"), "{svg}");

        // p = 7 rewritten as p = 11 (a correction by stroke id).
        let path = files::text_path(&book.dir(), &page);
        let mut file = files::read_text(&path).unwrap().unwrap();
        assert!(file.correct(&["s_0".into()], "p = 11"));
        files::write_text(&path, &file).unwrap();
        let next = book.live_math(&page, &s).unwrap();
        assert_eq!(next.change.changed, vec!["p"]);
        assert_eq!(next.change.updated, vec![1, 2]);
        assert!(editor.lock().unwrap().svg().contains(">22</text>"));

        // Answers are never strokes; turning it off takes them out of the SVG.
        assert!(editor.lock().unwrap().strokes().is_empty());
        book.set_live_math_mode(&page, LiveMathMode::Off).unwrap();
        assert!(!editor.lock().unwrap().svg().contains("<text"));
    }
}

/// #171: on a page that declares x, "a x b" multiplies by x; elsewhere a
/// spaced x between two numbers is the times sign.
#[test]
fn a_declared_x_stays_the_variable() {
    let p = page(&["x = 2", "a = 3", "b = 5", "a x b ="]);
    assert_eq!(answer(&p, 3), "30");
    let q = page(&["3 x 4 ="]);
    assert_eq!(answer(&q, 0), "12");
}

/// Words as the text recognizer gives them for handwriting: each with a
/// box, a stroke and its line.
fn handwritten(words: &[(&str, f64, u32)]) -> Vec<PageLine> {
    use crate::recognize::files::{TextFile, Word};
    let file = TextFile {
        format: crate::recognize::files::TEXT_FORMAT.into(),
        engine: "test".into(),
        engine_version: "1".into(),
        lang: vec!["nl".into()],
        ink_hash: String::new(),
        words: words
            .iter()
            .enumerate()
            .map(|(i, (text, x, line))| Word {
                text: (*text).into(),
                alt: Vec::new(),
                conf: 0.9,
                bbox: [
                    *x,
                    f64::from(*line) * 40.0,
                    x + 12.0 * text.chars().count() as f64,
                    f64::from(*line) * 40.0 + 20.0,
                ],
                line: *line,
                strokes: vec![format!("s_{i}")],
            })
            .collect(),
        fixes: Vec::new(),
    };
    lines_from_text(&file)
}

/// #172: sums written side by side on one baseline come back from the
/// recognizer as one line; each gets its own answer, next to its own `=`.
#[test]
fn sums_side_by_side_each_get_an_answer() {
    let lines = handwritten(&[
        ("2+2=", 0.0, 0),
        ("6+6=", 0.0, 1),
        ("6+6=", 120.0, 1),
        ("1+1=", 240.0, 1),
    ]);
    let p = compute(&lines, &MathSettings::default());
    let answers: Vec<&str> = p.answers().map(|l| l.answer.as_str()).collect();
    assert_eq!(answers, vec!["4", "12", "12", "2"], "{:?}", p.lines);
    // Each answer sits after its own sum.
    let at: Vec<f64> = p.answers().map(|l| l.answer_at[0]).collect();
    assert!(
        at[1] < 120.0 && at[2] > 120.0 && at[2] < 240.0 && at[3] > 240.0,
        "{at:?}"
    );
    // A declaration with spaces stays one line.
    let decl = handwritten(&[
        ("S", 0.0, 0),
        ("=", 20.0, 0),
        ("1600", 40.0, 0),
        ("S", 0.0, 1),
        ("=", 20.0, 1),
    ]);
    let p = compute(&decl, &MathSettings::default());
    assert_eq!(answer(&p, 1), "1600");
    // Prose with two `=` stays prose: no answers.
    let prose = handwritten(&[
        ("a", 0.0, 0),
        ("=", 20.0, 0),
        ("b", 40.0, 0),
        ("=", 60.0, 0),
        ("c", 80.0, 0),
    ]);
    assert_eq!(
        compute(&prose, &MathSettings::default()).answers().count(),
        0
    );
}

/// #172: "2x2=" and, in a language that writes a decimal comma, a dot
/// between two handwritten digits (the raised times dot) both multiply.
#[test]
fn handwritten_times_signs() {
    let comma = MathSettings {
        separator: ',',
        ..MathSettings::default()
    };
    let p = compute(
        &handwritten(&[("2x2=", 0.0, 0), ("2.2=", 0.0, 1), ("2,5+1=", 0.0, 2)]),
        &comma,
    );
    let answers: Vec<&str> = p.answers().map(|l| l.answer.as_str()).collect();
    assert_eq!(answers, vec!["4", "4", "3,5"]);
    // Typed, or with a decimal point, a point between digits stays a decimal point.
    let p = page_with(&["2.2 ="], &comma);
    assert_eq!(answer(&p, 0), "2,2");
    let p = compute(&handwritten(&[("2.2=", 0.0, 0)]), &MathSettings::default());
    assert_eq!(answer(&p, 0), "2.2");
}

/// An ink engine that reads like a real one: it finds words by where the
/// strokes are, and reads each word's glyphs left to right. Ink written on
/// top of other ink becomes one word that mixes both.
struct OverlapReader {
    /// The glyph (number, character) each stroke belongs to, by its first
    /// point in 1/100 pt.
    glyphs: HashMap<(i64, i64), (usize, char)>,
}

fn point_key(x: f64, y: f64) -> (i64, i64) {
    ((x * 100.0).round() as i64, (y * 100.0).round() as i64)
}

impl OverlapReader {
    fn new(glyphs: &[(char, Vec<Stroke>)]) -> Self {
        let mut map = HashMap::new();
        for (n, (c, strokes)) in glyphs.iter().enumerate() {
            for s in strokes {
                map.insert(point_key(s.points[0].x_pt(), s.points[0].y_pt()), (n, *c));
            }
        }
        OverlapReader { glyphs: map }
    }
}

impl TextRecognizer for OverlapReader {
    fn info(&self) -> EngineInfo {
        EngineInfo {
            id: "test-overlap".into(),
            version: "1".into(),
            input: InputKind::Ink,
        }
    }

    fn languages(&self) -> Vec<String> {
        vec!["en".into()]
    }

    fn recognize(&self, input: Input<'_>, _: &Request<'_>) -> Result<Vec<EngineWord>, String> {
        let Input::Ink(traces) = input else {
            return Err("expected ink".into());
        };
        let boxes: Vec<[f64; 4]> = traces
            .iter()
            .map(|t| {
                t.points
                    .iter()
                    .fold([f64::MAX, f64::MAX, f64::MIN, f64::MIN], |b, &(x, y, _)| {
                        // The ink as seen, 1 pt around the points.
                        [
                            b[0].min(x - 1.0),
                            b[1].min(y - 1.0),
                            b[2].max(x + 1.0),
                            b[3].max(y + 1.0),
                        ]
                    })
            })
            .collect();
        Ok(stroke_words(&boxes, false)
            .into_iter()
            .map(|word| {
                // Each glyph once, at the left edge of its strokes.
                let mut glyphs: BTreeMap<usize, (f64, char)> = BTreeMap::new();
                for i in word {
                    let (x, y, _) = traces[i].points[0];
                    let (n, c) = self.glyphs[&point_key(x, y)];
                    let left = glyphs.get(&n).map_or(f64::MAX, |g| g.0).min(boxes[i][0]);
                    glyphs.insert(n, (left, c));
                }
                let mut ordered: Vec<(f64, char)> = glyphs.into_values().collect();
                ordered.sort_by(|a, b| a.0.total_cmp(&b.0));
                EngineWord {
                    text: ordered.into_iter().map(|g| g.1).collect(),
                    alt: Vec::new(),
                    conf: 0.9,
                    bbox: None,
                    line: None,
                }
            })
            .collect())
    }
}

/// `text` written from (x, y) at `created`, one entry per glyph. A `w` is
/// a scribble: part of a drawing.
fn written(text: &str, x: f64, y: f64, created: i64) -> Vec<(char, Vec<Stroke>)> {
    text.chars()
        .enumerate()
        .map(|(i, c)| {
            let gx = x + i as f64 * 15.0;
            let mut strokes = if c == 'w' {
                write("x", gx, y, 1.0)
                    .into_iter()
                    .chain(write("-", gx, y - 5.0, 1.0))
                    .collect()
            } else {
                write(&c.to_string(), gx, y, 1.0)
            };
            for (k, s) in strokes.iter_mut().enumerate() {
                s.created = created + i as i64 * 400 + k as i64 * 150;
            }
            (c, strokes)
        })
        .collect()
}

fn read_live(glyphs: &[(char, Vec<Stroke>)]) -> LivePage {
    let strokes: Vec<Stroke> = glyphs.iter().flat_map(|g| g.1.clone()).collect();
    let engine = OverlapReader::new(glyphs);
    let file = recognize_strokes(&strokes, &engine, &RecognizeOptions::default()).unwrap();
    compute(&lines_from_text(&file), &MathSettings::default())
}

#[test]
fn a_sum_written_over_a_drawing_is_read_on_its_own() {
    // T7 (#248): a drawing first, then a minute later `12+30=` written
    // partly over it.
    let t0 = 1_761_390_000_000;
    let mut page = written("wwwww", 100.0, 100.0, t0);
    page.extend(written("12+30=", 130.0, 104.0, t0 + 60_000));
    let live = read_live(&page);
    let sums: Vec<&LiveLine> = live.answers().collect();
    assert_eq!(sums.len(), 1, "{live:?}");
    assert_eq!(sums[0].answer, "42");
}

#[test]
fn a_sum_written_beside_earlier_ink_stays_on_its_line() {
    // Writing next to earlier ink is not written over it: `2+3` and,
    // later, `=` after it still read as one line.
    let t0 = 1_761_390_000_000;
    let mut page = written("2+3", 100.0, 100.0, t0);
    page.extend(written("=", 145.0, 100.0, t0 + 60_000));
    let live = read_live(&page);
    let sums: Vec<&LiveLine> = live.answers().collect();
    assert_eq!(sums.len(), 1, "{live:?}");
    assert_eq!(sums[0].answer, "5");
}
