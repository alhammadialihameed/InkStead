// SPDX-License-Identifier: GPL-3.0-or-later

//! What a notebook's PDF may say beyond what it shows: the recognized words
//! behind the ink, and the addresses of its links. A person can't see
//! either on the page, so when in doubt they are left out.

use std::collections::HashMap;

use serde_json::Value;

use super::Box4;
use super::notebook::{edges, rgba};
use crate::assets::art::TemplateArt;
use crate::edit::{PageEditor, StrokeView, points_bbox};
use crate::ids::PageId;
use crate::ink::svg::Drawable;
use crate::ink::{Stroke, Tool};
use crate::objects::{self, CanvasObject, ObjectKind};
use crate::recognize::files::{TextFile, Word, is_current};
use crate::recognize::recognizable;

/// How far ink may be over the edge of the page, pt: rounding.
const EDGE: f64 = 1.0;
/// How much of something must still show through what is drawn over it.
const THROUGH: f64 = 0.5;
/// How much a color must differ from what is under it to be seen.
const SEEN: f64 = 0.15;
/// Ink this close to other ink, pt, is scribbled over when most of it is.
/// For large writing it is a tenth of its size, up to [`NEAR_MAX`].
const NEAR: f64 = 0.75;
const NEAR_MAX: f64 = 8.0;

type Point = (f64, f64);
type Rgb = [f64; 3];

const WHITE: Rgb = [1.0; 3];

/// An area in one color; `None` when its color isn't known.
struct Area {
    edges: Vec<(f64, f64, f64, f64)>,
    color: Option<Rgb>,
    alpha: f64,
}

impl Area {
    fn new(outline: &[f32], color: &str, opacity: f64) -> Area {
        let (r, g, b, a) = rgba(color);
        Area {
            edges: edges(outline),
            color: Some([r, g, b]),
            alpha: a * opacity,
        }
    }

    /// A box with something in it that can look like anything.
    fn unknown([x0, y0, x1, y1]: Box4) -> Area {
        Area {
            edges: vec![
                (x0, y0, x1, y0),
                (x1, y0, x1, y1),
                (x1, y1, x0, y1),
                (x0, y1, x0, y0),
            ],
            color: None,
            alpha: 1.0,
        }
    }

    /// By the nonzero rule, as it is filled.
    fn has(&self, (x, y): Point) -> bool {
        let mut winding = 0;
        for &(x0, y0, x1, y1) in &self.edges {
            let (low, high) = (y0.min(y1), y0.max(y1));
            if y >= low && y < high && x0 + (y - y0) / (y1 - y0) * (x1 - x0) <= x {
                winding += if y1 > y0 { 1 } else { -1 };
            }
        }
        winding != 0
    }
}

/// Something the export draws.
struct Drawn<'a> {
    /// Of the stroke or object; empty in the template.
    id: &'a str,
    stroke: Option<&'a StrokeView>,
    bbox: Box4,
    areas: Vec<Area>,
    /// Nothing may be under any part of its box: tape, filled shapes, and
    /// objects that can look like anything.
    covers: bool,
    /// Where the pen went, when it can make what is under it unreadable.
    line: Vec<Point>,
}

/// What a reader of one page of an export sees.
pub(super) struct ShownPage<'a> {
    ed: &'a PageEditor,
    /// From bottom to top. `None` when something on it can't be read: then
    /// nothing is sure.
    drawn: Option<Vec<Drawn<'a>>>,
    /// `None` for a whiteboard, whose page is made to fit.
    size: Option<(f64, f64)>,
}

impl<'a> ShownPage<'a> {
    /// `order` is what the export draws, from bottom to top, over `art`:
    /// the art of the template, when that is drawn.
    pub(super) fn new(
        ed: &'a PageEditor,
        order: &[Drawable<'a>],
        art: Option<&TemplateArt>,
        size: Option<(f64, f64)>,
    ) -> Self {
        let drawn = drawn(ed, order, art);
        ShownPage { ed, drawn, size }
    }

    /// The words of `file` to write as hidden text: all of them or none.
    ///
    /// A word's own strokes don't prove where its text came from. The
    /// engine reads all the ink of the page, also on hidden and deleted
    /// layers and under tape. Which strokes make up which word is worked
    /// out afterwards, from boxes or only from the order, and can be wrong
    /// anywhere on the page ([`crate::recognize::layout::place`]). A
    /// correction goes by the same strokes. So the words are only written
    /// when **every** stroke that was read is seen in this export:
    ///
    /// - The result is up to date, so nothing that was read was erased or
    ///   moved, and nothing was added.
    /// - Each stroke is drawn, so it isn't on a hidden, deleted or unchosen
    ///   layer, and it is on the page.
    /// - Its color shows on what is under it. An object under it can look
    ///   like anything, so it doesn't.
    /// - Nothing over any of it covers: tape, a filled shape or an object.
    ///   Nor is much of it under other ink, or scribbled over.
    pub(super) fn words(&self, file: &TextFile) -> Vec<Word> {
        let Some(drawn) = &self.drawn else {
            return Vec::new();
        };
        let all: Vec<Stroke> = self
            .ed
            .strokes()
            .iter()
            .filter_map(|v| self.ed.stroke(&v.id).cloned())
            .collect();
        // Read with its highlights, shapes and tape, or without. When it
        // can be both, they were read too. Those that weren't read can
        // still cover ink: they are in `drawn`.
        let Some(ignore_marks) = [false, true]
            .into_iter()
            .find(|ignore| is_current(file, &all, *ignore))
        else {
            return Vec::new();
        };
        let at: HashMap<&str, usize> = drawn
            .iter()
            .enumerate()
            .filter(|(_, d)| d.stroke.is_some())
            .map(|(i, d)| (d.id, i))
            .collect();
        let mut read: HashMap<&str, Box4> = HashMap::new();
        for stroke in all.iter().filter(|s| recognizable(s, ignore_marks)) {
            let Some(&i) = at.get(stroke.id.as_str()) else {
                return Vec::new();
            };
            if !self.sees_stroke(drawn, i, stroke) {
                return Vec::new();
            }
            read.insert(stroke.id.as_str(), drawn[i].bbox);
        }
        let placed = |w: &&Word| {
            let ink = w.strokes.iter().map(|id| read.get(id.as_str()).copied());
            let ink: Option<Vec<Box4>> = ink.collect();
            is_area(&w.bbox)
                && self.on_page(&w.bbox)
                && ink
                    .and_then(|ink| ink.into_iter().reduce(union))
                    .is_some_and(|ink| overlap(&w.bbox, &ink))
        };
        file.words.iter().filter(placed).cloned().collect()
    }

    /// Whether the link of object `id`, in `area`, can be seen: the same
    /// rule, for its place on the page.
    pub(super) fn sees_link(&self, id: &str, area: &Box4) -> bool {
        let Some(drawn) = &self.drawn else {
            return false;
        };
        let mut objects = drawn.iter().enumerate().filter(|(_, d)| d.stroke.is_none());
        let Some((i, link)) = objects.find(|(_, d)| !d.id.is_empty() && d.id == id) else {
            return false;
        };
        // Where it is drawn and where it can be clicked: a turned one is
        // clicked where it was.
        let whole = union(*area, link.bbox);
        is_area(area) && self.on_page(area) && is_open(&drawn[i + 1..], &whole, &grid(area))
    }

    fn sees_stroke(&self, drawn: &[Drawn<'_>], i: usize, stroke: &Stroke) -> bool {
        let Some(view) = drawn[i].stroke else {
            return false;
        };
        let points = steps(&centerline(stroke));
        if points.is_empty() || !self.on_page(&view.bbox) {
            return false;
        }
        let (r, g, b, a) = rgba(view.style.color.as_str());
        let (ink, strength) = ([r, g, b], a * view.opacity);
        let under: Vec<&Drawn<'_>> = drawn[..i]
            .iter()
            .filter(|d| overlap(&view.bbox, &d.bbox))
            .collect();
        let seen = |p: &&Point| {
            color_at(&under, **p).is_some_and(|under| {
                ink.iter()
                    .zip(under)
                    .any(|(ink, under)| strength * (ink - under).abs() >= SEEN)
            })
        };
        // Lines of one color cross, so not all of it has to stand out.
        points.iter().filter(seen).count() * 2 > points.len()
            && is_open(&drawn[i + 1..], &view.bbox, &points)
            && !is_scribbled(&drawn[i + 1..], &view.bbox, &points)
    }

    fn on_page(&self, b: &Box4) -> bool {
        b.iter().all(|v| v.is_finite()) && self.size.is_none_or(|size| is_on_page(b, size))
    }
}

/// Whether the recognized words of a scanned page of `size` may be hidden
/// text in an export that draws `strokes` over it: all of them or none, as
/// in a notebook. Their text is part of the picture and their places are
/// the engine's, which can be a little off. So there is no tape on the page
/// at all, every word is on it, and no other ink covers a quarter of any
/// word's box or is scribbled over it.
#[cfg(feature = "pdfium")]
pub(crate) fn sees_scan(
    words: &[Box4],
    size: (f64, f64),
    strokes: &[super::export::ExportStroke],
) -> bool {
    if strokes.iter().any(|s| s.tape) {
        return false;
    }
    let ink = strokes.iter().filter(|s| !s.multiply);
    let drawn: Vec<Drawn<'_>> = ink
        .filter_map(|s| {
            let alpha = f64::from(s.color.3) / 255.0;
            let opaque = alpha >= THROUGH;
            Some(Drawn {
                id: "",
                stroke: None,
                bbox: bbox_of(&s.outline)?,
                areas: vec![Area {
                    edges: edges(&s.outline),
                    color: None,
                    alpha,
                }],
                covers: false,
                line: if opaque {
                    s.centerline.clone()
                } else {
                    Vec::new()
                },
            })
        })
        .collect();
    words.iter().all(|word| {
        is_area(word) && is_on_page(word, size) && {
            let points = grid(word);
            is_open(&drawn, word, &points) && !is_scribbled(&drawn, word, &points)
        }
    })
}

fn drawn<'a>(
    ed: &PageEditor,
    order: &[Drawable<'a>],
    art: Option<&TemplateArt>,
) -> Option<Vec<Drawn<'a>>> {
    let mut out = Vec::new();
    // Only what is filled in the template: its lines are thin.
    for path in art.into_iter().flat_map(|a| &a.paths).filter(|p| p.fill) {
        out.extend(bbox_of(&path.outline).map(|bbox| Drawn {
            id: "",
            stroke: None,
            bbox,
            areas: vec![Area::new(&path.outline, &path.color, 1.0)],
            covers: false,
            line: Vec::new(),
        }));
    }
    for d in order {
        match *d {
            Drawable::Stroke(v) => out.push(drawn_stroke(ed, v)),
            Drawable::Object(o) => out.extend(drawn_object(o)?),
        }
    }
    Some(out)
}

fn drawn_stroke<'a>(ed: &PageEditor, v: &'a StrokeView) -> Drawn<'a> {
    let mut areas = Vec::new();
    if let Some(fill) = &v.fill_color {
        areas.push(Area::new(&v.fill_outline, fill, 1.0));
    }
    areas.push(Area::new(&v.outline, v.style.color.as_str(), v.opacity));
    let opaque = rgba(v.style.color.as_str()).3 * v.opacity >= THROUGH;
    let line = ed.stroke(&v.id).filter(|_| opaque).map(centerline);
    Drawn {
        id: v.id.as_str(),
        stroke: Some(v),
        bbox: v.bbox,
        areas,
        covers: v.style.tool == Tool::Tape || v.fill_color.is_some(),
        line: line.unwrap_or_default(),
    }
}

/// `Some(None)` draws nothing that matters here; `None` can't be read.
fn drawn_object(o: &CanvasObject) -> Option<Option<Drawn<'_>>> {
    let drawn = |bbox, areas, covers| Drawn {
        id: &o.id,
        stroke: None,
        bbox,
        areas,
        covers,
        line: Vec::new(),
    };
    let bbox = object_box(o)?;
    match o.kind {
        // Only an outline around things.
        ObjectKind::Frame => Some(None),
        // Its line and arrowheads, not the box around them. Its label is
        // only letters.
        ObjectKind::Connector => Some(bbox_of(&o.path).map(|bbox| {
            let mut area = Area::new(&o.path, "", 1.0);
            area.color = None;
            drawn(bbox, vec![area], false)
        })),
        ObjectKind::Fill => {
            let m = serde_json::from_str(&o.json).ok()?;
            let (color, opacity) = crate::ink::fill::paint_of(&m);
            Some(bbox_of(&o.path).map(|bbox| {
                let area = Area::new(&o.path, &color, opacity);
                drawn(bbox, vec![area], false)
            }))
        }
        _ => Some(Some(drawn(bbox, vec![Area::unknown(bbox)], true))),
    }
}

/// The color at a point of what is drawn there, over white paper; `None`
/// when it isn't known.
fn color_at(under: &[&Drawn<'_>], p: Point) -> Option<Rgb> {
    let mut color = Some(WHITE);
    for area in under.iter().flat_map(|d| &d.areas).filter(|a| a.has(p)) {
        color = match (area.color, color) {
            (Some(new), _) if area.alpha >= 1.0 => Some(new),
            (Some(new), Some(old)) => Some(std::array::from_fn(|i| {
                old[i] + (new[i] - old[i]) * area.alpha
            })),
            _ => None,
        };
    }
    color
}

/// Whether nothing in `above` covers `area`, or a quarter of the `points`
/// in it. Things that can be seen through cover them together.
fn is_open(above: &[Drawn<'_>], area: &Box4, points: &[Point]) -> bool {
    let above: Vec<&Drawn<'_>> = above.iter().filter(|d| overlap(area, &d.bbox)).collect();
    if above.iter().any(|d| d.covers) {
        return false;
    }
    let is_hidden = |p: &&Point| {
        let areas = above.iter().flat_map(|d| &d.areas);
        let through: f64 = areas
            .filter(|a| a.has(**p))
            .map(|a| 1.0 - a.alpha.clamp(0.0, 1.0))
            .product();
        through < THROUGH
    };
    !points.is_empty() && points.iter().filter(is_hidden).count() * 4 < points.len()
}

/// Whether most of `points`, the ink in `area`, is right beside or under
/// lines that were drawn over it.
fn is_scribbled(above: &[Drawn<'_>], area: &Box4, points: &[Point]) -> bool {
    let smaller = (area[2] - area[0]).min(area[3] - area[1]);
    let near = (smaller / 10.0).clamp(NEAR, NEAR_MAX);
    let around = [
        area[0] - near,
        area[1] - near,
        area[2] + near,
        area[3] + near,
    ];
    let lines: Vec<&[Point]> = above
        .iter()
        .filter(|d| !d.line.is_empty() && overlap(&around, &d.bbox))
        .map(|d| &d.line[..])
        .collect();
    let is_near = |p: &&Point| lines.iter().any(|l| distance(l, **p) <= near);
    points.iter().filter(is_near).count() * 5 >= points.len() * 3
}

/// From a point to the closest part of a line.
fn distance(line: &[Point], (x, y): Point) -> f64 {
    let to = |(ax, ay): Point, (bx, by): Point| {
        let (dx, dy) = (bx - ax, by - ay);
        let length = dx * dx + dy * dy;
        let t = if length > 0.0 {
            (((x - ax) * dx + (y - ay) * dy) / length).clamp(0.0, 1.0)
        } else {
            0.0
        };
        (ax + dx * t - x).hypot(ay + dy * t - y)
    };
    match line {
        [only] => to(*only, *only),
        _ => line
            .windows(2)
            .map(|s| to(s[0], s[1]))
            .fold(f64::INFINITY, f64::min),
    }
}

fn is_on_page(b: &Box4, (w, h): (f64, f64)) -> bool {
    b[0] >= -EDGE && b[1] >= -EDGE && b[2] <= w + EDGE && b[3] <= h + EDGE
}

fn is_area(b: &Box4) -> bool {
    b.iter().all(|v| v.is_finite()) && b[2] > b[0] && b[3] > b[1]
}

fn union(a: Box4, b: Box4) -> Box4 {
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

/// The box around an outline (a `NaN, NaN` pair starts its next ring).
fn bbox_of(outline: &[f32]) -> Option<Box4> {
    let points: Vec<Point> = outline
        .chunks_exact(2)
        .filter(|p| p.iter().all(|v| v.is_finite()))
        .map(|p| (f64::from(p[0]), f64::from(p[1])))
        .collect();
    points_bbox(&points)
}

/// Points all over a box.
fn grid(b: &Box4) -> Vec<Point> {
    let (w, h) = (b[2] - b[0], b[3] - b[1]);
    (0..200)
        .map(|i| {
            let (col, row) = (f64::from(i % 20), f64::from(i / 20));
            (b[0] + w * (col + 0.5) / 20.0, b[1] + h * (row + 0.5) / 10.0)
        })
        .collect()
}

/// Where the pen went, in page points.
fn centerline(stroke: &Stroke) -> Vec<Point> {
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

/// Points along a line at most 1 pt apart, so that a straight line with two
/// points counts by its length too.
fn steps(line: &[Point]) -> Vec<Point> {
    let mut out: Vec<Point> = line.first().copied().into_iter().collect();
    for s in line.windows(2) {
        let (from, to) = (s[0], s[1]);
        let n = (to.0 - from.0).hypot(to.1 - from.1).ceil().clamp(1.0, 1e4) as u32;
        out.extend((1..=n).map(|i| {
            let t = f64::from(i) / f64::from(n);
            (from.0 + (to.0 - from.0) * t, from.1 + (to.1 - from.1) * t)
        }));
    }
    out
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

/// Where the link of an object may go in an export of `pages` of the
/// notebook called `book` (its folder, without `.ink`): to the web or a mail
/// address, or to one of those pages. `None` for all else. Any other
/// target names a note, a notebook or a file, and one with another scheme
/// (`file:`, `javascript:`, `inkstead:`) could do more than open a page.
pub(super) fn pdf_link(target: &str, book: &str, pages: &[PageId]) -> Option<PdfLink> {
    if let Some(address) = web_address(target) {
        return Some(PdfLink::Web(address.to_owned()));
    }
    // `#page=p-...`, `Biology#page=p-...` or `[[Biology.ink#p-...|here]]`. A
    // notebook folder that was copied outside Inkstead can have the same
    // page ids, so the notebook counts too.
    let inside = target.trim();
    let inside = inside
        .strip_prefix("[[")
        .and_then(|t| t.strip_suffix("]]"))
        .unwrap_or(inside);
    let inside = inside.split('|').next().unwrap_or_default();
    let (notebook, anchor) = inside.rsplit_once('#')?;
    let name = notebook.trim().rsplit('/').next().unwrap_or_default();
    let name = name.strip_suffix(".ink").unwrap_or(name);
    if !name.is_empty() && name != book {
        return None;
    }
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
    use crate::recognize::{
        EngineInfo, EngineWord, Input, InputKind, RecognizeOptions, Request, TextRecognizer,
        recognize_strokes,
    };

    const WORD: Box4 = [100.0, 190.0, 200.0, 210.0];

    struct Setup {
        _dir: Arc<tempfile::TempDir>,
        _lib: Arc<Library>,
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
                _dir: Arc::new(dir),
                _lib: Arc::new(lib),
                book,
                page,
                editor,
            }
        }

        /// A new page of the same notebook.
        fn another_page(&self) -> Setup {
            let (page, editor) = {
                let book = self.book.lock().unwrap();
                let page = book.insert_page(1, "blank").unwrap().id;
                let editor = book.open_editor(&page).unwrap();
                (page, editor)
            };
            Setup {
                _dir: Arc::clone(&self._dir),
                _lib: Arc::clone(&self._lib),
                book: Arc::clone(&self.book),
                page,
                editor,
            }
        }

        /// A filled shape of 120 by 40 pt, from 10 pt left of and above `at`.
        fn filled(&self, (x, y): Point, color: &str) {
            let area = (x - 10.0, y - 10.0, 120.0, 40.0);
            let shape = crate::shapes::panel_shape("rectangle", area).unwrap();
            let fill = crate::edit::pen::PenExtras {
                fill: Some(color.to_owned()),
                ..Default::default()
            };
            self.edit(|ed| ed.add_shape(pen(color, 1.0), &fill, &shape).unwrap());
        }

        /// Reads the page as the apps do, and stores the result.
        fn read_by(&self, engine: &FakeEngine, ignore_marks: bool) -> TextFile {
            let strokes: Vec<Stroke> = {
                let ed = self.editor.lock().unwrap();
                let views = ed.strokes();
                views
                    .iter()
                    .filter_map(|v| ed.stroke(&v.id).cloned())
                    .collect()
            };
            let options = RecognizeOptions {
                ignore_marks,
                ..Default::default()
            };
            let file = recognize_strokes(&strokes, engine, &options).unwrap();
            self.store(&file);
            file
        }

        fn store(&self, file: &TextFile) {
            let dir = self.book.lock().unwrap().dir();
            write_text(&text_path(&dir, &self.page), file).unwrap();
        }

        fn new_layer(&self) -> LayerId {
            let layer = self.book.lock().unwrap().add_layer("Answers", None);
            LayerId::parse(&layer.unwrap().id).unwrap()
        }

        /// Draws on a new layer above the others.
        fn on_layer(&self, at: &[Point]) -> (String, LayerId) {
            let layer = self.new_layer();
            self.edit(|ed| ed.set_active_layer(layer.clone()));
            let id = self.line(pen("#1A1A1AFF", 2.0), at);
            self.edit(|ed| ed.set_active_layer(LayerId::main()));
            (id, layer)
        }

        /// The words of the hidden text, read back as a PDF reader does.
        fn texts(&self, options: PdfOptions) -> Vec<String> {
            hidden_words(&self.pdf(options))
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

    /// The words in render mode 3: their glyphs through the font's
    /// ToUnicode map, since the letters themselves aren't in the file.
    fn hidden_words(pdf: &[u8]) -> Vec<String> {
        let streams = contents(pdf).join("\n");
        let mut letters = HashMap::new();
        for line in streams.lines() {
            let pair = line.strip_prefix('<').and_then(|l| l.strip_suffix('>'));
            if let Some((glyph, hex)) = pair.and_then(|l| l.split_once("> <")) {
                let units: Vec<u16> = (0..hex.len() / 4)
                    .filter_map(|i| u16::from_str_radix(hex.get(i * 4..i * 4 + 4)?, 16).ok())
                    .collect();
                letters.insert(glyph.to_owned(), String::from_utf16_lossy(&units));
            }
        }
        let words = streams.split("3 Tr ").skip(1);
        words
            .map(|word| {
                let glyphs = word.split("\nET").next().unwrap().split('<').skip(1);
                glyphs
                    .map(|g| letters[g.split('>').next().unwrap()].as_str())
                    .collect()
            })
            .collect()
    }

    /// Finds these words, whatever is written: in a picture each in the
    /// first part of its width, or in ink without boxes, in this order.
    struct FakeEngine {
        input: InputKind,
        words: &'static [(&'static str, f64)],
    }

    impl TextRecognizer for FakeEngine {
        fn info(&self) -> EngineInfo {
            EngineInfo {
                id: "fake".into(),
                version: "1".into(),
                input: self.input,
            }
        }

        fn languages(&self) -> Vec<String> {
            vec!["en".into()]
        }

        fn recognize(&self, input: Input<'_>, _: &Request<'_>) -> Result<Vec<EngineWord>, String> {
            let bbox = |part: f64| match input {
                Input::Image(i) => Some([0.0, 0.0, f64::from(i.width) * part, f64::from(i.height)]),
                Input::Ink(_) => None,
            };
            let words = self.words.iter().map(|(text, part)| EngineWord {
                text: (*text).into(),
                alt: Vec::new(),
                conf: 0.9,
                bbox: bbox(*part),
                line: None,
            });
            Ok(words.collect())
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
        // An object under it can look like anything.
        let s = Setup::new();
        s.object(r#"{"type":"text","x":90,"y":180,"w":200,"h":40,"md":"a"}"#);
        let ink = s.ink();
        s.recognized(&[&ink]);
        assert!(!s.written(), "over an object");
        // Beside it, or only around it.
        let s = Setup::new();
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
        let across = [(50.0, 203.0), (250.0, 203.0)];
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

    /// Draws a line along these points that a reader of the export with
    /// these options can't see.
    type Hide = fn(&Setup, &[Point]) -> (String, PdfOptions);

    const HIDDEN: [(&str, Hide); 10] = [
        ("on a hidden layer", |s, at| {
            let (id, layer) = s.on_layer(at);
            let book = s.book.lock().unwrap();
            book.set_layer_hidden_on(layer.as_str(), &s.page, true)
                .unwrap();
            (id, searchable())
        }),
        ("on a deleted layer", |s, at| {
            let (id, layer) = s.on_layer(at);
            let book = s.book.lock().unwrap();
            book.delete_layer(layer.as_str()).unwrap();
            (id, searchable())
        }),
        ("on an unchosen layer", |s, at| {
            let (id, _) = s.on_layer(at);
            let options = PdfOptions {
                layers: vec![LayerId::main()],
                ..searchable()
            };
            (id, options)
        }),
        ("under tape", |s, at| {
            let id = s.line(pen("#1A1A1AFF", 2.0), at);
            s.line(style(Tool::Tape, "#FFD166FF", 30.0), at);
            (id, searchable())
        }),
        ("under an object", |s, at| {
            let id = s.line(pen("#1A1A1AFF", 2.0), at);
            let (x, y) = at[0];
            s.object(&format!(
                r#"{{"type":"text","x":{x},"y":{y},"w":50,"h":30,"md":"a"}}"#
            ));
            (id, searchable())
        }),
        ("under a filled shape", |s, at| {
            let id = s.line(pen("#1A1A1AFF", 2.0), at);
            s.filled(at[0], "#FF0000FF");
            (id, searchable())
        }),
        ("on a shape of its color", |s, at| {
            s.filled(at[0], "#1A1A1AFF");
            let end = (at[0].0 + 60.0, at[0].1);
            (s.line(pen("#1A1A1AFF", 2.0), &[at[0], end]), searchable())
        }),
        ("in white", |s, at| {
            (s.line(pen("#FFFFFFFF", 2.0), at), searchable())
        }),
        ("without opacity", |s, at| {
            (s.line(pen("#1A1A1A00", 2.0), at), searchable())
        }),
        ("off the page", |s, at| {
            let below: Vec<Point> = at.iter().map(|(x, y)| (*x, y + 2000.0)).collect();
            (s.line(pen("#1A1A1AFF", 2.0), &below), searchable())
        }),
    ];

    /// An engine reads the whole picture. A long stroke that isn't seen is
    /// in no word, but can have changed the text of one that is.
    #[test]
    fn hidden_ink_in_the_picture_never_becomes_text() {
        let far = [(150.0, 300.0), (580.0, 306.0)];
        let engine = FakeEngine {
            input: InputKind::Image,
            words: &[("secret", 0.25)],
        };
        let read = |s: &Setup, ink: &str, hidden: &str| {
            for ignore_marks in [true, false] {
                let file = s.read_by(&engine, ignore_marks);
                assert_eq!(file.words.len(), 1);
                // The word goes by the ink that is seen, and only that.
                assert!(file.words[0].strokes.contains(&ink.to_owned()));
                assert!(!file.words[0].strokes.contains(&hidden.to_owned()));
            }
        };
        // When all of it is seen, the word is there.
        let s = Setup::new();
        let ink = s.ink();
        let long = s.line(pen("#1A1A1AFF", 2.0), &far);
        read(&s, &ink, &long);
        assert_eq!(s.texts(searchable()), ["secret"]);
        for (how, hide) in HIDDEN {
            // Too short for this: all of it has to be on the shape.
            if how == "on a shape of its color" {
                continue;
            }
            let s = Setup::new();
            let ink = s.ink();
            let (hidden, options) = hide(&s, &far);
            read(&s, &ink, &hidden);
            assert!(s.texts(options).is_empty(), "{how}");
        }
    }

    /// Without boxes, words go to groups of strokes by their order. Then a
    /// hidden answer can go with ink that is seen, on another line.
    #[test]
    fn hidden_ink_never_becomes_text_of_ink_that_is_seen() {
        let below = [(100.0, 500.0), (160.0, 506.0)];
        let engine = FakeEngine {
            input: InputKind::Ink,
            words: &[("secret", 0.0), ("shown", 0.0)],
        };
        let read = |s: &Setup, ink: &str| {
            let file = s.read_by(&engine, true);
            assert_eq!(file.words.len(), 2);
            let secret = file.words.iter().find(|w| w.text == "secret").unwrap();
            assert_eq!(secret.strokes, [ink], "not the wrong match");
            file
        };
        let s = Setup::new();
        let ink = s.ink();
        s.line(pen("#1A1A1AFF", 2.0), &below);
        read(&s, &ink);
        assert_eq!(s.texts(searchable()), ["secret", "shown"]);
        for (how, hide) in HIDDEN {
            let s = Setup::new();
            let ink = s.ink();
            let (_, options) = hide(&s, &below);
            let mut file = read(&s, &ink);
            assert!(s.texts(options.clone()).is_empty(), "{how}");
            // A correction goes by the same strokes.
            assert!(file.correct(&[ink], "corrected"));
            s.store(&file);
            assert!(s.texts(options).is_empty(), "{how}, corrected");
        }
    }

    #[test]
    fn marks_count_only_when_they_were_read() {
        let engine = FakeEngine {
            input: InputKind::Ink,
            words: &[("word", 0.0)],
        };
        let s = Setup::new();
        s.ink();
        // Without marks, both ways of reading give the same result.
        assert_eq!(
            s.read_by(&engine, true).ink_hash,
            s.read_by(&engine, false).ink_hash
        );
        assert_eq!(s.texts(searchable()), ["word"]);
        // A mark that isn't seen.
        let layer = s.new_layer();
        s.edit(|ed| ed.set_active_layer(layer.clone()));
        let marker = style(Tool::Highlighter, "#FFE066FF", 10.0);
        s.line(marker, &[(100.0, 195.0), (200.0, 205.0)]);
        let book = s.book.lock().unwrap();
        book.set_layer_hidden_on(layer.as_str(), &s.page, true)
            .unwrap();
        drop(book);
        s.read_by(&engine, true);
        assert_eq!(s.texts(searchable()), ["word"]);
        s.read_by(&engine, false);
        assert!(s.texts(searchable()).is_empty(), "read with the mark");
        // One that wasn't read can still cover what was.
        let s = Setup::new();
        s.ink();
        let tape = style(Tool::Tape, "#FFD166FF", 30.0);
        s.line(tape, &[(195.0, 200.0), (260.0, 200.0)]);
        s.read_by(&engine, true);
        assert!(s.texts(searchable()).is_empty(), "under tape");
    }

    #[test]
    fn each_page_is_decided_on_its_own() {
        let engine = |words| FakeEngine {
            input: InputKind::Ink,
            words,
        };
        let first = Setup::new();
        let second = first.another_page();
        first.ink();
        second.ink();
        first.line(pen("#FFFFFFFF", 2.0), &[(100.0, 500.0), (160.0, 500.0)]);
        first.read_by(&engine(&[("secret", 0.0), ("other", 0.0)]), true);
        second.read_by(&engine(&[("shown", 0.0)]), true);
        assert_eq!(first.texts(searchable()), ["shown"]);
        // And the other way around, with its page alone.
        let alone = |page: &PageId| PdfOptions {
            pages: vec![page.clone()],
            ..searchable()
        };
        assert!(first.texts(alone(&first.page)).is_empty());
        assert_eq!(first.texts(alone(&second.page)), ["shown"]);
    }

    /// What is under the ink counts by its color, and what is over it by
    /// how much still shows through all of it.
    #[test]
    fn ink_is_compared_with_what_is_under_and_over_it() {
        for (under, written) in [("#1A1A1AFF", false), ("#FFF3A0FF", true)] {
            let s = Setup::new();
            s.filled((95.0, 180.0), under);
            let ink = s.ink();
            s.recognized(&[&ink]);
            assert_eq!(s.written(), written, "on {under}");
        }
        // One thin layer lets most of it through, three together don't.
        for (layers, written) in [(1, true), (3, false)] {
            let s = Setup::new();
            let ink = s.ink();
            for _ in 0..layers {
                let gray = pen("#80808059", 25.0);
                s.line(gray, &[(50.0, 200.0), (250.0, 200.0)]);
            }
            s.recognized(&[&ink]);
            assert_eq!(s.written(), written, "{layers} over it");
        }
    }

    #[test]
    fn a_link_that_cant_be_seen_is_no_link() {
        let links = |s: &Setup| {
            let options = PdfOptions {
                links: true,
                tape: true,
                ..Default::default()
            };
            let pdf = String::from_utf8_lossy(&s.pdf(options)).into_owned();
            assert_eq!(pdf.contains("example.org"), pdf.contains("/Subtype /Link"));
            pdf.contains("/Subtype /Link")
        };
        let tape = || style(Tool::Tape, "#FFD166FF", 30.0);
        let address = "https://example.org/answer";
        let s = Setup::new();
        s.line(tape(), &[(50.0, 100.0), (250.0, 100.0)]);
        s.object(&link(90, address));
        s.line(tape(), &[(50.0, 300.0), (250.0, 300.0)]);
        assert!(links(&s), "only over and beside tape");
        s.line(tape(), &[(240.0, 100.0), (300.0, 100.0)]);
        assert!(!links(&s), "under tape");

        let s = Setup::new();
        s.object(&link(90, address));
        s.object(r#"{"type":"text","x":200,"y":100,"w":100,"h":40,"md":"a"}"#);
        assert!(!links(&s), "under an object");
        let s = Setup::new();
        s.object(&link(90, address));
        s.line(pen("#000000FF", 40.0), &[(40.0, 105.0), (260.0, 105.0)]);
        assert!(!links(&s), "under ink");
        let s = Setup::new();
        s.object(&link(4000, address));
        assert!(!links(&s), "off the page");
    }

    #[cfg(feature = "pdfium")]
    #[test]
    fn a_scan_has_hidden_text_only_when_all_of_it_can_be_read() {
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
        // Another word of the page, far from the ink.
        let words = [[20.0, 350.0, 60.0, 370.0], WORD];
        let shown = |s: ExportStroke| sees_scan(&words, size, &[s]);
        assert!(sees_scan(&words, size, &[]));
        assert!(sees_scan(&[], size, &[]));
        assert!(!shown(all()), "under ink");
        let end = [195.0, 180.0, 260.0, 220.0];
        assert!(shown(bar(end)), "ink over its end");
        let tape = |area: Box4| ExportStroke {
            tape: true,
            color: Rgba(255, 209, 102, 20),
            ..bar(area)
        };
        assert!(!shown(tape(end)), "tape over its end");
        assert!(!shown(tape([100.0, 300.0, 200.0, 330.0])), "tape elsewhere");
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
        // Thin at the edge of the box as filled, all through it as drawn.
        let scribble = ExportStroke {
            centerline: (0..=100)
                .map(|i| (100.0 + f64::from(i), if i % 2 == 0 { 192.0 } else { 208.0 }))
                .collect(),
            ..bar([90.0, 209.5, 210.0, 210.0])
        };
        assert!(!shown(scribble), "a scribble");
        let off = [250.0, 190.0, 320.0, 210.0];
        assert!(!sees_scan(&[WORD, off], size, &[]));
        let no_box = [f64::NAN, 190.0, 200.0, 210.0];
        assert!(!sees_scan(&[WORD, no_box], size, &[]));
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
            assert_eq!(pdf_link(target, "Biology", &[]), None, "{target:?}");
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
            format!("Biology.ink#{here}"),
            format!("[[School/Biology.ink#page={here}]]"),
            format!(" [[School/Biology#{here}|Monday]] "),
        ] {
            let page = Some(PdfLink::Page(here.clone()));
            assert_eq!(pdf_link(&target, "Biology", &pages), page, "{target}");
        }
        for target in [
            format!("#page={gone}"),
            format!("[[School/Biology.ink#{gone}]]"),
            // Another notebook, also with the same page in a copy of it.
            format!("[[School/Therapy.ink#{here}]]"),
            format!("Biology 2#page={here}"),
            format!("Biology.ink/Therapy#{here}"),
            format!("inkstead://open?path=School/Therapy.ink&page={here}"),
            here.to_string(),
            "Therapy".into(),
            "[[School/Therapy]]".into(),
            "Paper.pdf#page=12".into(),
            "#page=".into(),
            "#page=p-nothing".into(),
        ] {
            assert_eq!(pdf_link(&target, "Biology", &pages), None, "{target}");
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
            format!("#page={second}"),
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
