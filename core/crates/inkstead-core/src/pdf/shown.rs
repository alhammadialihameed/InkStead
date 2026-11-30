// SPDX-License-Identifier: GPL-3.0-or-later

//! What a notebook's PDF may say beyond what it shows: the recognized words
//! behind the ink, and the addresses of its links. A person can't see
//! either on the page, so when in doubt they are left out.

use std::collections::{BTreeMap, HashSet};

use serde_json::Value;

use super::Box4;
use super::notebook::{edges, inside_spans, rgba};
use crate::edit::PageEditor;
use crate::ids::PageId;
use crate::ink::svg::Drawable;
use crate::ink::{Stroke, Tool};
use crate::objects::{self, CanvasObject, ObjectKind};
use crate::recognize::files::{TextFile, Word, is_current};

/// How far ink may be over the edge of the page, pt: rounding.
const EDGE: f64 = 1.0;
/// Ink this opaque, or more, hides what is under it.
const OPAQUE: f64 = 0.5;
/// How much a color must differ from the white paper to be seen.
const SEEN: f64 = 0.15;

/// The words of `file` that a reader of the page can see: hidden text is
/// written for these only. A word is left out unless all of this is sure:
///
/// - `file` still describes the page's ink, so nothing of it was erased,
///   moved or added since it was recognized.
/// - Every one of its strokes is known, and in `order`: the strokes and
///   objects this export draws, from bottom to top. So none is on a hidden
///   or unchosen layer. A word without strokes is never sure.
/// - Its strokes are where the word is, on the page (`size`; `None` for a
///   whiteboard, whose page is made to fit), and in a color that shows on
///   white paper.
/// - Nothing that is drawn after its lowest stroke covers it: no tape,
///   filled shape or object over any of it, and no other ink over much of
///   it or scribbled through it.
pub(super) fn shown_words(
    file: &TextFile,
    ed: &PageEditor,
    order: &[Drawable<'_>],
    size: Option<(f64, f64)>,
) -> Vec<Word> {
    let all: Vec<Stroke> = ed
        .strokes()
        .iter()
        .filter_map(|v| ed.stroke(&v.id).cloned())
        .collect();
    // With or without highlights, shapes and tape: whichever the words
    // were read with.
    if !is_current(file, &all, true) && !is_current(file, &all, false) {
        return Vec::new();
    }
    let drawn: BTreeMap<&str, usize> = order
        .iter()
        .enumerate()
        .filter_map(|(i, d)| match d {
            Drawable::Stroke(v) => Some((v.id.as_str(), i)),
            Drawable::Object(_) => None,
        })
        .collect();
    file.words
        .iter()
        .filter(|w| is_shown(w, ed, order, &drawn, size))
        .cloned()
        .collect()
}

fn is_shown(
    word: &Word,
    ed: &PageEditor,
    order: &[Drawable<'_>],
    drawn: &BTreeMap<&str, usize>,
    size: Option<(f64, f64)>,
) -> bool {
    if word.strokes.is_empty() || !is_area(&word.bbox) {
        return false;
    }
    let own: HashSet<&str> = word.strokes.iter().map(String::as_str).collect();
    let mut lowest = usize::MAX;
    let mut ink: Option<Box4> = None;
    let mut points = Vec::new();
    for id in &own {
        let Some(&at) = drawn.get(id) else {
            return false;
        };
        let Drawable::Stroke(view) = &order[at] else {
            return false;
        };
        let Some(stroke) = ed.stroke(&view.id) else {
            return false;
        };
        let seen = shows_on_white(view.style.color.as_str(), view.opacity);
        if view.style.tool == Tool::Tape || !seen || !view.bbox.iter().all(|v| v.is_finite()) {
            return false;
        }
        lowest = lowest.min(at);
        ink = Some(ink.map_or(view.bbox, |b| union(&b, &view.bbox)));
        points.extend(centerline(stroke));
    }
    let Some(ink) = ink else { return false };
    // The place of the word and of its ink: they belong together.
    if points.is_empty() || !overlap(&word.bbox, &ink) {
        return false;
    }
    let area = union(&word.bbox, &ink);
    if size.is_some_and(|size| !on_page(&area, size)) {
        return false;
    }

    let mut covered = vec![false; points.len()];
    let mut through = 0.0;
    for above in &order[lowest + 1..] {
        match above {
            Drawable::Stroke(v) if own.contains(v.id.as_str()) => {}
            Drawable::Stroke(v) => {
                if !overlap(&area, &v.bbox) {
                    continue;
                }
                if v.style.tool == Tool::Tape || v.fill_color.is_some() {
                    return false;
                }
                if rgba(v.style.color.as_str()).3 * v.opacity < OPAQUE {
                    continue;
                }
                cover(&v.outline, &points, &mut covered);
                let Some(stroke) = ed.stroke(&v.id) else {
                    return false;
                };
                through += length_in(&centerline(stroke), &word.bbox);
            }
            // Its line and arrowheads, not the box around them.
            Drawable::Object(o) if o.kind == ObjectKind::Connector => {
                cover(&o.path, &points, &mut covered);
            }
            // A frame is only an outline around things.
            Drawable::Object(o) if o.kind == ObjectKind::Frame => {}
            Drawable::Object(o) => match object_box(o) {
                Some(b) if !overlap(&area, &b) => {}
                _ => return false,
            },
        }
    }
    // Other words touch it here and there, and a line under or through it
    // leaves it readable. Ink over a tenth of it doesn't, nor do lines in
    // it three times as long as the word.
    let hidden = covered.iter().filter(|c| **c).count();
    let side = (word.bbox[2] - word.bbox[0]).max(word.bbox[3] - word.bbox[1]);
    hidden * 10 < points.len() && through < side * 3.0
}

/// Whether a recognized word of a scanned page of `size` is on the page and
/// can still be read under `strokes`, the ink its export draws over it. The
/// word is part of the picture, so its place is all there is to go by: no
/// tape over any of it, and no other ink over a quarter of its box or
/// scribbled through it.
#[cfg(feature = "pdfium")]
pub(crate) fn shown_under(
    word: &Box4,
    size: (f64, f64),
    strokes: &[super::export::ExportStroke],
) -> bool {
    if !is_area(word) || !on_page(word, size) {
        return false;
    }
    let (w, h) = (word[2] - word[0], word[3] - word[1]);
    let points: Vec<(f64, f64)> = (0..200)
        .map(|i| {
            let (col, row) = (f64::from(i % 20), f64::from(i / 20));
            (
                word[0] + w * (col + 0.5) / 20.0,
                word[1] + h * (row + 0.5) / 10.0,
            )
        })
        .collect();
    let mut covered = vec![false; points.len()];
    let mut through = 0.0;
    for s in strokes {
        if s.tape {
            let xy: Vec<(f64, f64)> = s
                .outline
                .chunks_exact(2)
                .map(|p| (f64::from(p[0]), f64::from(p[1])))
                .collect();
            if crate::edit::points_bbox(&xy).is_none_or(|b| overlap(word, &b)) {
                return false;
            }
        } else if !s.multiply && f64::from(s.color.3) / 255.0 >= OPAQUE {
            cover(&s.outline, &points, &mut covered);
            through += length_in(&s.centerline, word);
        }
    }
    let hidden = covered.iter().filter(|c| **c).count();
    hidden * 4 < points.len() && through < w.max(h) * 3.0
}

fn on_page(b: &Box4, (w, h): (f64, f64)) -> bool {
    b[0] >= -EDGE && b[1] >= -EDGE && b[2] <= w + EDGE && b[3] <= h + EDGE
}

fn is_area(b: &Box4) -> bool {
    b.iter().all(|v| v.is_finite()) && b[2] > b[0] && b[3] > b[1]
}

fn union(a: &Box4, b: &Box4) -> Box4 {
    [
        a[0].min(b[0]),
        a[1].min(b[1]),
        a[2].max(b[2]),
        a[3].max(b[3]),
    ]
}

/// Whether two boxes share some area or an edge. A box with a value that is
/// no number overlaps everything.
fn overlap(a: &Box4, b: &Box4) -> bool {
    !(a[2] < b[0] || b[2] < a[0] || a[3] < b[1] || b[3] < a[1])
}

/// Whether a color, with an opacity on top of its own, can be seen on the
/// white paper every PDF page has: white ink of a dark page can't.
fn shows_on_white(color: &str, opacity: f64) -> bool {
    let (r, g, b, a) = rgba(color);
    let strength = a * opacity;
    [r, g, b].iter().any(|c| strength * (1.0 - c) >= SEEN)
}

/// Where the pen went, in page points.
fn centerline(stroke: &Stroke) -> Vec<(f64, f64)> {
    stroke
        .points
        .iter()
        .map(|p| {
            let (x, y) = (f64::from(p.x) / 100.0, f64::from(p.y) / 100.0);
            match &stroke.transform {
                Some(m) => (m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]),
                None => (x, y),
            }
        })
        .collect()
}

/// Marks the points inside an outline, by the rule it is filled with.
fn cover(outline: &[f32], points: &[(f64, f64)], covered: &mut [bool]) {
    let edges = edges(outline);
    for ((x, y), covered) in points.iter().zip(covered) {
        *covered |= inside_spans(&edges, *y)
            .iter()
            .any(|(from, to)| (*from..=*to).contains(x));
    }
}

/// How much of a line is in a box: the steps with their middle in it.
fn length_in(line: &[(f64, f64)], area: &Box4) -> f64 {
    line.windows(2)
        .filter(|s| {
            let (x, y) = ((s[0].0 + s[1].0) / 2.0, (s[0].1 + s[1].1) / 2.0);
            (area[0]..=area[2]).contains(&x) && (area[1]..=area[3]).contains(&y)
        })
        .map(|s| (s[1].0 - s[0].0).hypot(s[1].1 - s[0].1))
        .sum()
}

/// The box an object is drawn in, or around every turn of it. A sticky note
/// is exported open (PAG-26). `None` when that can't be read.
fn object_box(o: &CanvasObject) -> Option<Box4> {
    let Ok(Value::Object(m)) = serde_json::from_str::<Value>(&o.json) else {
        return None;
    };
    let (x, y, w, h) = match o.kind {
        ObjectKind::Sticky => objects::sticky::open_rect(&m),
        _ if o.h < 0.0 => objects::rect_of(&m),
        _ => (o.x, o.y, o.w, o.h),
    };
    if o.rot == 0.0 {
        return Some([x, y, x + w, y + h]);
    }
    let (cx, cy, r) = (x + w / 2.0, y + h / 2.0, w.hypot(h) / 2.0);
    Some([cx - r, cy - r, cx + r, cy + r])
}

// Links.

/// Where a link in the PDF goes.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) enum PdfLink {
    /// A web or mail address.
    Web(String),
    /// A page of this export.
    Page(PageId),
}

/// Where the link of an object may go in an export of `pages`: to the web or
/// a mail address, or to one of those pages. `None` for all else. Any other
/// target names a note, a notebook or a file, and one with another scheme
/// (`file:`, `javascript:`, `inkstead:`) could do more than open a page.
pub(super) fn pdf_link(target: &str, pages: &[PageId]) -> Option<PdfLink> {
    if let Some(address) = web_address(target) {
        return Some(PdfLink::Web(address.to_owned()));
    }
    // `#page=p-...`, `Biology#page=p-...` or `[[Biology.ink#p-...|here]]`. A
    // page's id is its own in every notebook, so it's the only part used.
    let inside = target.trim();
    let inside = inside
        .strip_prefix("[[")
        .and_then(|t| t.strip_suffix("]]"))
        .unwrap_or(inside);
    let inside = inside.split('|').next().unwrap_or_default();
    let (_, anchor) = inside.rsplit_once('#')?;
    let id = crate::inklinks::anchor_page_id(anchor.trim())?;
    pages
        .iter()
        .find(|p| p.as_str() == id)
        .cloned()
        .map(PdfLink::Page)
}

/// `target` when it is a web or mail address (`http:`, `https:` or
/// `mailto:`, in any case) with something behind the scheme, and without
/// spaces, control characters or invisible ones that change how it reads.
pub(super) fn web_address(target: &str) -> Option<&str> {
    let address = target.trim_matches(' ');
    let scheme = ["http://", "https://", "mailto:"].into_iter().find(|s| {
        address
            .get(..s.len())
            .is_some_and(|start| start.eq_ignore_ascii_case(s))
    })?;
    let unsafe_char = |c: char| {
        c.is_control()
            || c.is_whitespace()
            || matches!(c, '\u{200B}'..='\u{200F}' | '\u{202A}'..='\u{202E}'
                | '\u{2060}'..='\u{206F}' | '\u{FEFF}')
    };
    (address.len() > scheme.len() && !address.contains(unsafe_char)).then_some(address)
}

#[cfg(test)]
mod tests {
    use std::sync::{Arc, Mutex};

    use super::*;
    use crate::Library;
    use crate::doc::notebook::Notebook;
    use crate::ids::LayerId;
    use crate::ink::{Color, InkPoint, StrokeStyle};
    use crate::pdf::notebook::PdfOptions;
    use crate::pdf::notebook::tests::contents;
    use crate::recognize::files::{ink_hash, text_path, write_text};
    use crate::recognize::{EngineInfo, InputKind};

    const WORD: Box4 = [100.0, 190.0, 200.0, 210.0];

    struct Setup {
        _dir: tempfile::TempDir,
        _lib: Library,
        book: Arc<Mutex<Notebook>>,
        page: PageId,
        /// Kept open, as in the app: closing it ends its undo history.
        editor: Arc<Mutex<PageEditor>>,
    }

    impl Setup {
        fn new() -> Setup {
            let dir = tempfile::tempdir().unwrap();
            let lib = Library::open(dir.path()).unwrap();
            let summary = lib.create_notebook("Private name").unwrap();
            let id = crate::NotebookId::parse(&summary.id).unwrap();
            let book = lib.open_notebook_shared(&id).unwrap();
            let (page, editor) = {
                let book = book.lock().unwrap();
                let page = book.pages()[0].id.clone();
                let editor = book.open_editor(&page).unwrap();
                (page, editor)
            };
            Setup {
                _dir: dir,
                _lib: lib,
                book,
                page,
                editor,
            }
        }

        fn edit<T>(&self, change: impl FnOnce(&mut PageEditor) -> T) -> T {
            let mut ed = self.editor.lock().unwrap();
            let result = change(&mut ed);
            ed.save().unwrap();
            result
        }

        /// A line from one point through others, 1 pt a step.
        fn line(&self, style: StrokeStyle, through: &[(f64, f64)]) -> String {
            let mut points = Vec::new();
            for ends in through.windows(2) {
                let ((x0, y0), (x1, y1)) = (ends[0], ends[1]);
                let steps = (x1 - x0).hypot(y1 - y0).ceil().max(1.0) as u32;
                for i in 0..=steps {
                    let t = f64::from(i) / f64::from(steps);
                    let at = points.len() as u32 * 4;
                    points.push(
                        InkPoint::new(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, at)
                            .with_pressure(0.5),
                    );
                }
            }
            self.edit(|ed| ed.add_stroke(style, points).unwrap().id.to_string())
        }

        /// The ink of the word: up and down between its top and bottom,
        /// as letters go.
        fn ink(&self) -> String {
            self.line(pen("#1A1A1AFF", 2.0), &wave())
        }

        fn object(&self, json: &str) {
            self.edit(|ed| ed.add_object(json).unwrap());
        }

        /// Stores a word as just recognized from the page's ink, read with
        /// or without its highlights, shapes and tape.
        fn recognized_as(&self, strokes: &[&str], bbox: Box4, ignore_marks: bool) {
            let book = self.book.lock().unwrap();
            let ed = self.editor.lock().unwrap();
            let views = ed.strokes();
            let read: Vec<&Stroke> = views
                .iter()
                .filter_map(|v| ed.stroke(&v.id))
                .filter(|s| crate::recognize::recognizable(s, ignore_marks))
                .collect();
            let engine = EngineInfo {
                id: "test".into(),
                version: "1".into(),
                input: InputKind::Image,
            };
            let mut file = TextFile::new(&engine, &["en".into()], ink_hash(&read));
            file.words.push(Word {
                text: "answer".into(),
                alt: Vec::new(),
                conf: 0.9,
                bbox,
                line: 0,
                strokes: strokes.iter().map(|s| (*s).to_owned()).collect(),
            });
            write_text(&text_path(&book.dir(), &self.page), &file).unwrap();
        }

        fn recognized(&self, strokes: &[&str]) {
            self.recognized_as(strokes, WORD, true);
        }

        fn pdf(&self, options: PdfOptions) -> Vec<u8> {
            self.book.lock().unwrap().pdf_bytes(&options).unwrap()
        }

        /// How many words the PDF has as hidden text (render mode 3).
        fn hidden(&self, options: PdfOptions) -> usize {
            contents(&self.pdf(options))
                .join("\n")
                .matches("3 Tr")
                .count()
        }

        /// Whether the word is in a searchable PDF with the tape.
        fn written(&self) -> bool {
            match self.hidden(searchable()) {
                0 => false,
                1 => true,
                n => panic!("{n} words"),
            }
        }
    }

    fn searchable() -> PdfOptions {
        PdfOptions {
            recognized_text: true,
            tape: true,
            ..Default::default()
        }
    }

    fn style(tool: Tool, color: &str, width: f64) -> StrokeStyle {
        StrokeStyle::for_pen(tool, Color::parse(color).unwrap(), width)
    }

    fn pen(color: &str, width: f64) -> StrokeStyle {
        style(Tool::Ballpoint, color, width)
    }

    fn wave() -> Vec<(f64, f64)> {
        (0..=20)
            .map(|i| {
                let y = if i % 2 == 0 { 191.0 } else { 209.0 };
                (100.0 + f64::from(i) * 5.0, y)
            })
            .collect()
    }

    #[test]
    fn a_word_is_hidden_text_only_when_asked() {
        let s = Setup::new();
        let ink = s.ink();
        s.recognized(&[&ink]);
        assert!(s.written());
        assert_eq!(s.hidden(PdfOptions::default()), 0);
        // Read with the highlights, shapes and tape.
        s.line(
            style(Tool::Highlighter, "#FFE066FF", 10.0),
            &[(50.0, 500.0), (90.0, 500.0)],
        );
        s.recognized_as(&[&ink], WORD, false);
        assert!(s.written());
    }

    #[test]
    fn a_word_needs_all_its_strokes_where_it_is() {
        let s = Setup::new();
        let ink = s.ink();
        s.recognized(&[]);
        assert!(!s.written(), "no strokes");
        s.recognized(&["s-unknown"]);
        assert!(!s.written(), "an unknown stroke");
        s.recognized(&[&ink, "s-unknown"]);
        assert!(!s.written(), "one of two unknown");
        s.recognized_as(&[&ink], [100.0, 490.0, 200.0, 510.0], true);
        assert!(!s.written(), "somewhere else on the page");
        s.recognized_as(&[&ink], [100.0, 200.0, 100.0, 200.0], true);
        assert!(!s.written(), "without a size");
        s.recognized(&[&ink, &ink]);
        assert!(s.written(), "named twice");
    }

    #[test]
    fn erased_or_changed_ink_is_never_hidden_text() {
        let s = Setup::new();
        let ink = s.ink();
        s.recognized(&[&ink]);
        s.edit(|ed| ed.erase_strokes_at(&[(150.0, 200.0)], 5.0));
        assert!(!s.written(), "erased");
        s.edit(|ed| ed.undo());
        assert!(s.written(), "and back");
        s.edit(|ed| ed.erase_partial(&[(120.0, 190.0), (120.0, 210.0)], 5.0));
        assert!(!s.written(), "partly erased");
        s.edit(|ed| ed.undo());
        // More ink after the words were read: they may be out of date.
        s.line(pen("#1A1A1AFF", 2.0), &[(100.0, 400.0), (200.0, 400.0)]);
        assert!(!s.written(), "more ink");
    }

    #[test]
    fn ink_on_a_hidden_or_unchosen_layer_is_never_hidden_text() {
        let s = Setup::new();
        let top = s.book.lock().unwrap().add_layer("Answers", None).unwrap();
        let layer = LayerId::parse(&top.id).unwrap();
        s.edit(|ed| ed.set_active_layer(layer.clone()));
        let ink = s.ink();
        s.recognized(&[&ink]);
        assert!(s.written());
        let of = |layer: LayerId| PdfOptions {
            layers: vec![layer],
            ..searchable()
        };
        assert_eq!(s.hidden(of(LayerId::main())), 0, "not chosen");
        assert_eq!(s.hidden(of(layer.clone())), 1, "chosen");
        let hide = |hidden| {
            let book = s.book.lock().unwrap();
            book.set_layer_hidden_on(&top.id, &s.page, hidden).unwrap();
        };
        hide(true);
        assert!(!s.written(), "hidden");
        assert_eq!(s.hidden(of(layer.clone())), 1, "hidden, but chosen");
        hide(false);
        assert!(s.written(), "shown again");
        s.book.lock().unwrap().delete_layer(&top.id).unwrap();
        assert!(!s.written(), "deleted");
        assert_eq!(s.hidden(of(layer)), 0, "deleted, but chosen");
    }

    #[test]
    fn a_word_under_tape_is_never_hidden_text() {
        let tape = || style(Tool::Tape, "#FFD166FF", 30.0);
        let s = Setup::new();
        // Tape under the ink, and tape beside it, cover nothing.
        s.line(tape(), &[(100.0, 200.0), (200.0, 200.0)]);
        let ink = s.ink();
        s.line(tape(), &[(100.0, 400.0), (200.0, 400.0)]);
        s.recognized(&[&ink]);
        assert!(s.written());
        // Over it, all of it or only an end: in an export with the tape.
        let over = s.line(tape(), &[(195.0, 200.0), (260.0, 200.0)]);
        assert!(!s.written(), "over its end");
        // A piece of tape is no word itself.
        s.recognized_as(&[&over], [195.0, 190.0, 260.0, 210.0], false);
        assert!(!s.written(), "the tape's own words");
        s.recognized(&[&ink]);
        let no_tape = || PdfOptions {
            tape: false,
            ..searchable()
        };
        assert_eq!(s.hidden(no_tape()), 1, "the export has no tape");
        s.line(tape(), &[(90.0, 200.0), (210.0, 200.0)]);
        assert!(!s.written(), "over all of it");
        // Also when the words were read with the tape.
        s.recognized_as(&[&ink], WORD, false);
        assert!(!s.written(), "read with the tape");
    }

    #[test]
    fn a_word_under_an_object_is_never_hidden_text() {
        let over = [
            (
                "a text box",
                r#"{"type":"text","x":150,"y":195,"w":100,"h":40,"md":"a"}"#,
            ),
            ("a sticky note", r#"{"type":"sticky","x":150,"y":150}"#),
            (
                "a folded one",
                r#"{"type":"sticky","x":90,"y":120,"folded":true}"#,
            ),
            // Upright it is beside the word, turned it lies over it.
            (
                "a turned link",
                r#"{"type":"link","x":210,"y":100,"w":20,"h":200,"rot":90}"#,
            ),
            (
                "an unknown object",
                r#"{"type":"later","x":90,"y":190,"w":20,"h":20}"#,
            ),
        ];
        for (what, json) in over {
            let s = Setup::new();
            let ink = s.ink();
            s.recognized(&[&ink]);
            s.object(json);
            assert!(!s.written(), "under {what}");
        }
        // A filled shape is a stroke, with its color inside the line.
        let s = Setup::new();
        let ink = s.ink();
        s.recognized(&[&ink]);
        let shape = crate::shapes::panel_shape("rectangle", (80.0, 170.0, 150.0, 60.0)).unwrap();
        let filled = |fill: Option<&str>| crate::edit::pen::PenExtras {
            fill: fill.map(str::to_owned),
            ..Default::default()
        };
        s.edit(|ed| {
            ed.add_shape(pen("#000000FF", 1.0), &filled(None), &shape)
                .unwrap()
        });
        assert!(s.written(), "in a shape without a fill");
        let fill = filled(Some("#FF0000FF"));
        s.edit(|ed| ed.add_shape(pen("#000000FF", 1.0), &fill, &shape).unwrap());
        assert!(!s.written(), "under a filled shape");
        // Beside it, under it, or only around it.
        let s = Setup::new();
        s.object(r#"{"type":"text","x":150,"y":195,"w":100,"h":40,"md":"a"}"#);
        let ink = s.ink();
        s.object(r#"{"type":"text","x":100,"y":500,"w":100,"h":40,"md":"a"}"#);
        s.object(r#"{"type":"frame","x":50,"y":150,"w":300,"h":200,"title":"A"}"#);
        s.recognized(&[&ink]);
        assert!(s.written());
    }

    #[test]
    fn a_word_under_other_ink_is_hidden_text_only_when_it_can_be_read() {
        let black = "#000000FF";
        // Thin, just beside the word's own line: it covers none of it.
        let scribble: Vec<(f64, f64)> = wave().iter().map(|(x, y)| (x + 1.3, *y)).collect();
        let across = [(95.0, 203.0), (205.0, 203.0)];
        let ends = [(95.0, 200.0), (205.0, 200.0)];
        let cases: [(&str, StrokeStyle, &[(f64, f64)], bool); 7] = [
            (
                "a line under it",
                pen(black, 1.0),
                &[(95.0, 212.0), (205.0, 212.0)],
                true,
            ),
            ("a line through it", pen(black, 0.5), &across, true),
            (
                "a letter over its end",
                pen(black, 2.0),
                &[(199.0, 180.0), (199.0, 220.0)],
                true,
            ),
            (
                "a highlight",
                style(Tool::Highlighter, "#FFE06666", 20.0),
                &ends,
                true,
            ),
            ("thick ink", pen(black, 25.0), &ends, false),
            ("thick white ink", pen("#FFFFFFFF", 25.0), &ends, false),
            ("a scribble", pen(black, 0.2), &scribble, false),
        ];
        for (what, style, through, written) in cases {
            let s = Setup::new();
            let ink = s.ink();
            s.line(style, through);
            // Read after the other ink was there, so it is up to date.
            s.recognized(&[&ink]);
            assert_eq!(s.written(), written, "{what}");
        }
    }

    #[test]
    fn ink_nobody_can_see_is_never_hidden_text() {
        for (what, color, written) in [
            ("white", "#FFFFFFFF", false),
            ("almost white", "#F8F8F8FF", false),
            ("without opacity", "#1A1A1A00", false),
            ("light yellow", "#FFF3A0FF", true),
            ("gray", "#808080FF", true),
        ] {
            let s = Setup::new();
            let ink = s.line(pen(color, 2.0), &[(100.0, 200.0), (200.0, 200.0)]);
            s.recognized(&[&ink]);
            assert_eq!(s.written(), written, "{what}");
        }
        // Partly off the page.
        let s = Setup::new();
        let ink = s.line(pen("#1A1A1AFF", 2.0), &[(-40.0, 200.0), (60.0, 200.0)]);
        s.recognized_as(&[&ink], [-40.0, 190.0, 60.0, 210.0], true);
        assert!(!s.written(), "off the page");
    }

    #[cfg(feature = "pdfium")]
    #[test]
    fn a_word_of_a_scan_is_hidden_text_only_when_it_can_be_read() {
        use crate::pdf::export::{ExportStroke, Rgba};
        let size = (300.0, 400.0);
        // A bar over part of the word's box, with its middle as its line.
        let bar = |[x0, y0, x1, y1]: Box4| ExportStroke {
            id: "s".into(),
            outline: [x0, y0, x1, y0, x1, y1, x0, y1].map(|v| v as f32).to_vec(),
            centerline: vec![(x0, (y0 + y1) / 2.0), (x1, (y0 + y1) / 2.0)],
            width: y1 - y0,
            color: Rgba(0, 0, 0, 255),
            multiply: false,
            tape: false,
        };
        let all = || bar([90.0, 180.0, 210.0, 220.0]);
        let shown = |s: ExportStroke| shown_under(&WORD, size, &[s]);
        assert!(shown_under(&WORD, size, &[]));
        assert!(!shown(all()), "under ink");
        let end = [195.0, 180.0, 260.0, 220.0];
        assert!(shown(bar(end)), "ink over its end");
        let tape = |area: Box4| ExportStroke {
            tape: true,
            color: Rgba(255, 209, 102, 20),
            ..bar(area)
        };
        assert!(!shown(tape(end)), "tape over its end");
        assert!(shown(tape([100.0, 300.0, 200.0, 330.0])), "tape elsewhere");
        assert!(shown(bar([90.0, 206.0, 210.0, 207.0])), "a line under it");
        let marker = ExportStroke {
            multiply: true,
            ..all()
        };
        assert!(shown(marker), "a highlight");
        let faint = ExportStroke {
            color: Rgba(0, 0, 0, 60),
            ..all()
        };
        assert!(shown(faint), "faint ink");
        // Beside the box as filled, all through it as drawn.
        let scribble = ExportStroke {
            centerline: (0..=100)
                .map(|i| (100.0 + f64::from(i), if i % 2 == 0 { 192.0 } else { 208.0 }))
                .collect(),
            ..bar([90.0, 230.0, 210.0, 231.0])
        };
        assert!(!shown(scribble), "a scribble");
        assert!(!shown_under(&[250.0, 190.0, 320.0, 210.0], size, &[]));
        assert!(!shown_under(&[f64::NAN, 190.0, 200.0, 210.0], size, &[]));
    }

    #[test]
    fn only_web_and_mail_addresses_are_kept() {
        for (target, address) in [
            (
                "https://inkstead.org/a?b=c#d",
                "https://inkstead.org/a?b=c#d",
            ),
            ("http://example.org", "http://example.org"),
            ("HTTPS://Example.org/Path", "HTTPS://Example.org/Path"),
            (
                "  MailTo:someone@example.org ",
                "MailTo:someone@example.org",
            ),
            ("https://example.org/é", "https://example.org/é"),
        ] {
            assert_eq!(web_address(target), Some(address), "{target:?}");
        }
        for target in [
            "",
            "#",
            "https://",
            "mailto:",
            "https:/example.org",
            "example.org",
            "www.example.org",
            "é",
            "file:///Users/me/Therapy.pdf",
            "javascript:alert(1)",
            "JAVASCRIPT:alert(1)//https://example.org",
            "java\tscript:alert(1)",
            "data:text/html,x",
            "smb://server/Therapy",
            "ftp://example.org",
            "inkstead://open?path=School/Therapy.md",
            "https://example.org/a\nb",
            "https://example.org/a b",
            "https://example.org\0",
            "\nhttps://example.org",
            "\u{1b}https://example.org",
            "https://example.org/\u{7f}",
            "https://example.org/\u{85}",
            "https://example.org/\u{202E}gro.elpmaxe",
            "https://exam\u{200B}ple.org",
            "School/Therapy.md#Monday",
            "[[https://example.org]]",
        ] {
            assert_eq!(web_address(target), None, "{target:?}");
            assert_eq!(pdf_link(target, &[]), None, "{target:?}");
        }
    }

    #[test]
    fn an_internal_link_is_only_kept_to_a_page_of_the_export() {
        let (here, gone) = (PageId::generate(), PageId::generate());
        let pages = [PageId::generate(), here.clone()];
        for target in [
            format!("#page={here}"),
            format!("#{here}"),
            format!("Biology#page={here}"),
            format!("[[School/Therapy.ink#page={here}]]"),
            format!(" [[School/Therapy.ink#{here}|Monday]] "),
        ] {
            let page = Some(PdfLink::Page(here.clone()));
            assert_eq!(pdf_link(&target, &pages), page, "{target}");
        }
        for target in [
            format!("#page={gone}"),
            format!("[[School/Therapy.ink#{gone}]]"),
            format!("inkstead://open?path=School/Therapy.ink&page={here}"),
            here.to_string(),
            "Therapy".into(),
            "[[School/Therapy]]".into(),
            "Paper.pdf#page=12".into(),
            "#page=".into(),
            "#page=p-nothing".into(),
        ] {
            assert_eq!(pdf_link(&target, &pages), None, "{target}");
        }
    }

    fn link(y: u32, target: &str) -> String {
        serde_json::json!({
            "type": "link", "x": 50, "y": y, "w": 200, "h": 30, "link": target,
        })
        .to_string()
    }

    /// In the file itself: nothing in it names anything private.
    #[test]
    fn a_pdf_has_no_private_names_paths_or_other_schemes() {
        let s = Setup::new();
        let second = {
            let book = s.book.lock().unwrap();
            book.insert_page(1, "blank").unwrap().id
        };
        let targets = [
            "https://example.org/a(b)".to_owned(),
            "MAILTO:someone@example.org".to_owned(),
            format!("[[School/Therapy.ink#page={second}|Monday]]"),
            "[[School/Therapy]]".to_owned(),
            "file:///Users/me/Therapy.pdf".to_owned(),
            "javascript:app.alert('Therapy')".to_owned(),
            "inkstead://open?path=School/Therapy.md".to_owned(),
            "https://example.org/\nTherapy".to_owned(),
        ];
        for (y, target) in (50u32..).step_by(50).zip(&targets) {
            s.object(&link(y, target));
        }
        let with = |pages: Vec<PageId>| {
            s.pdf(PdfOptions {
                pages,
                links: true,
                ..Default::default()
            })
        };
        let names = |pdf: &[u8]| {
            let text = format!(
                "{}\n{}",
                String::from_utf8_lossy(pdf),
                contents(pdf).join("\n")
            );
            for private in [
                "Therapy",
                "School",
                "Monday",
                "Users",
                "file:",
                "script:",
                "inkstead:",
            ] {
                assert!(!text.contains(private), "{private}");
            }
            let count = |what: &str| text.matches(what).count();
            (count("/Subtype /Link"), count("/URI ("), count("/Dest ["))
        };
        // Two addresses, and the page link while that page is there.
        let both = with(Vec::new());
        assert_eq!(names(&both), (3, 2, 1));
        let raw = String::from_utf8_lossy(&both).into_owned();
        assert!(raw.contains("(https://example.org/a\\(b\\))"));
        assert!(raw.contains("(MAILTO:someone@example.org)"));
        assert_eq!(names(&with(vec![s.page.clone()])), (2, 2, 0));
        assert_eq!(names(&with(vec![second.clone()])), (0, 0, 0));
        // It goes to the second page: the object after /Kids' first.
        let kids = raw.split("/Kids [").nth(1).unwrap();
        let page = kids.split(" 0 R").nth(1).unwrap().trim();
        assert!(raw.contains(&format!("/Dest [{page} 0 R ")), "{page}");

        // The old export, and any other without the option: no links, as
        // before there was one.
        assert_eq!(names(&s.pdf(PdfOptions::default())), (0, 0, 0));
        let plain = PdfOptions::plain(Vec::new(), Vec::new(), true);
        assert_eq!(names(&s.pdf(plain)), (0, 0, 0));
    }

    /// A link without a title shows its address, so only a web address.
    #[test]
    fn a_link_without_a_title_doesnt_show_a_private_target() {
        let shows_text = |target: &str, title: Option<&str>| {
            let s = Setup::new();
            let mut object: Value = serde_json::from_str(&link(50, target)).unwrap();
            if let Some(title) = title {
                object["title"] = title.into();
            }
            s.object(&object.to_string());
            let pdf = s.pdf(PdfOptions::default());
            contents(&pdf).join("\n").contains("BT /F1")
        };
        assert!(shows_text("https://example.org", None));
        assert!(!shows_text("[[School/Therapy]]", None));
        assert!(!shows_text("file:///Users/me/Therapy.pdf", None));
        // Its own title is on the page, so in the PDF.
        assert!(shows_text("[[School/Therapy]]", Some("Monday")));
    }
}
