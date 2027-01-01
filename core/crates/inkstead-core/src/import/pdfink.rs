// SPDX-License-Identifier: GPL-3.0-or-later

//! Ink recovered from the PDF exports of other note apps (ORG-19 step 5):
//! Noteful, StarNote and any app that writes handwriting into a PDF as
//! vector paths or as `/Ink` annotations.
//!
//! A page's content stream is interpreted ([`pdflite`] reads the file) and
//! every path is looked at:
//!
//! - a stroked path with curves or many points, or with round caps or
//!   joins, is a pen stroke: its points become the stroke's points and its
//!   line width the stroke's width;
//! - a filled path whose every piece is long and thin (the outline of a
//!   stroke, as most apps draw variable-width ink) becomes a stroke along
//!   the middle of the outline, with the outline's median width;
//! - a small filled round piece is a dot;
//! - `/Ink` annotations become strokes from their ink lists.
//!
//! Outlines with inconsistent widths, compound fills with overlapping
//! bounds and strongly stretched pens stay in the PDF.
//! Straight lines along the page (ruled paper, grids), rectangles, text,
//! pictures and anything inside a form that holds text (a page of an
//! imported document) stay in the PDF. Translucent ink and ink drawn with
//! the Multiply blend mode becomes highlighter.
//!
//! The recovered paths and annotations are taken out of a copy of the PDF
//! (an incremental update, so the rest of the file is untouched), and the
//! import writes that copy as a PDF item with the strokes on its pages, as
//! if they had been written in Inkstead. A file that cannot be read or
//! holds no ink comes in unchanged. The approach is described in
//! `docs/formats/note-app-import.md`.

use std::collections::{BTreeMap, HashMap};

use super::model::{Background, Book, Dot, Line, Sheet};
use super::pdflite::{Dict, Doc, Lexer, Obj, PageInfo, Tok, deflate, incremental_update};
use crate::ink::Tool;

/// Pages read at most.
const MAX_PAGES: usize = 5000;
/// Content bytes per page (after decoding) looked at most.
const MAX_CONTENT: usize = 64 * 1024 * 1024;
/// The most all pages' content may decode to together: 5,000 pages that share one content
/// stream of 63 MB each decoded it again and kept every copy (about 300 GB).
const MAX_DECODED_CONTENT: usize = 1024 * 1024 * 1024;
/// How much recovery decodes: content per page or form looked at, and all decoded content.
#[derive(Clone, Copy)]
struct Limits {
    content: usize,
    decoded: usize,
}

const LIMITS: Limits = Limits {
    content: MAX_CONTENT,
    decoded: MAX_DECODED_CONTENT,
};

/// Paths per page looked at most.
const MAX_PATHS: usize = 50_000;
/// The deepest graphics state stack kept (`q`), and the most operands kept before an operator:
/// a hostile page of 64 MB of `q` or of numbers grew them to gigabytes. Real pages use a few.
const MAX_SAVED_STATES: usize = 256;
const MAX_OPERANDS: usize = 64;
/// Line widths (pt) that can be handwriting.
const MIN_WIDTH: f64 = 0.15;
const MAX_STROKE_WIDTH: f64 = 60.0;
const MAX_OUTLINE_WIDTH: f64 = 30.0;
/// A filled piece this round or rounder is not the outline of a stroke.
const MAX_THINNESS: f64 = 0.3;
/// A round filled piece up to this radius (pt) is a dot.
const MAX_DOT_RADIUS: f64 = 6.0;

/// The key of the cleaned PDF in [`Book::pdfs`].
pub(crate) const PDF_KEY: &str = "pdf";

/// What recovery found.
pub(crate) struct Recovered {
    /// The PDF without the recovered ink and one sheet per page that had
    /// ink, on that PDF.
    pub book: Book,
}

/// Reads `bytes` and recovers its ink, or `None` when the file cannot be
/// read, is encrypted or holds no ink.
pub(crate) fn recover(bytes: Vec<u8>, title: &str) -> Option<Recovered> {
    recover_within(bytes, title, LIMITS)
}

fn recover_within(bytes: Vec<u8>, title: &str, limits: Limits) -> Option<Recovered> {
    let doc = Doc::open(bytes)?;
    if doc.encrypted() {
        return None;
    }
    let pages = doc.pages(MAX_PAGES);
    if pages.is_empty() {
        return None;
    }
    let mut found: Vec<Found> = Vec::new();
    let mut form_uses: HashMap<u32, u32> = HashMap::new();
    let mut page_contents: HashMap<usize, Vec<u8>> = HashMap::new();
    let mut form_contents: HashMap<u32, (Dict, Vec<u8>)> = HashMap::new();
    // All content decoded, pages and forms, counts towards `limits.decoded`, also what is then too
    // big to look at; past it the rest of the file is not read for ink.
    let mut decoded = 0usize;
    for (i, page) in pages.iter().enumerate() {
        let (content, used) = doc.page_content_counted(page);
        decoded = decoded.saturating_add(used);
        if decoded > limits.decoded {
            break;
        }
        if let Some(content) = content
            && content.len() <= limits.content
        {
            let mut run = Run {
                doc: &doc,
                page: i,
                found: &mut found,
                form_uses: &mut form_uses,
                form_contents: &mut form_contents,
                paths: 0,
                limits,
                decoded: &mut decoded,
            };
            run.interpret(&content, &page.resources, identity(), Target::Page(i), 0);
            page_contents.insert(i, content);
            if decoded > limits.decoded {
                break;
            }
        }
        annotations(&doc, page, i, &mut found);
    }
    // A form drawn more than once is a template or a stamp, not ink.
    found.retain(|f| match f.target {
        Target::Form(n) => form_uses.get(&n).copied().unwrap_or(0) == 1,
        _ => true,
    });
    if found.is_empty() {
        return None;
    }

    // Strokes per page, in the order they were drawn.
    let mut sheets: BTreeMap<usize, Vec<Line>> = BTreeMap::new();
    let mut cuts: HashMap<Target, Vec<(usize, usize)>> = HashMap::new();
    let mut drop_annots: HashMap<usize, Vec<usize>> = HashMap::new();
    let mut strokes = 0u32;
    for f in found {
        let page = &pages[f.page];
        let lines: Vec<Line> = f
            .lines
            .into_iter()
            .map(|mut l| {
                for d in &mut l.points {
                    let (x, y) = page.to_visible(d.x, d.y);
                    d.x = x;
                    d.y = y;
                }
                l
            })
            .collect();
        strokes += lines.len() as u32;
        sheets.entry(f.page).or_default().extend(lines);
        match f.target {
            Target::Annot(index) => drop_annots.entry(f.page).or_default().push(index),
            t => cuts.entry(t).or_default().push(f.range),
        }
    }

    // The PDF without them.
    let mut objects: BTreeMap<u32, Obj> = BTreeMap::new();
    let mut next = doc.size();
    let mut touched_pages: BTreeMap<usize, Dict> = BTreeMap::new();
    for (target, ranges) in &cuts {
        match target {
            Target::Page(i) => {
                let content = page_contents.get(i)?;
                let mut stream = Dict::new();
                stream.insert("Filter".into(), Obj::Name("FlateDecode".into()));
                let num = next;
                next += 1;
                objects.insert(num, Obj::Stream(stream, deflate(&cut(content, ranges))));
                let dict = touched_pages
                    .entry(*i)
                    .or_insert_with(|| pages[*i].dict.clone());
                dict.insert("Contents".into(), Obj::Ref((num, 0)));
            }
            Target::Form(num) => {
                let (dict, content) = form_contents.get(num)?;
                let mut dict = dict.clone();
                for key in ["Filter", "DecodeParms", "Length", "DL"] {
                    dict.remove(key);
                }
                dict.insert("Filter".into(), Obj::Name("FlateDecode".into()));
                objects.insert(*num, Obj::Stream(dict, deflate(&cut(content, ranges))));
            }
            Target::Annot(_) => {}
        }
    }
    for (i, indexes) in &drop_annots {
        let dict = touched_pages
            .entry(*i)
            .or_insert_with(|| pages[*i].dict.clone());
        let annots = doc.entry(dict, "Annots");
        let kept: Vec<Obj> = annots
            .as_array()
            .unwrap_or_default()
            .iter()
            .enumerate()
            .filter(|(k, _)| !indexes.contains(k))
            .map(|(_, a)| a.clone())
            .collect();
        dict.insert("Annots".into(), Obj::Array(kept));
    }
    for (i, dict) in touched_pages {
        objects.insert(pages[i].r.0, Obj::Dict(dict));
    }
    let cleaned = incremental_update(&doc, &objects)?;
    // Check that the copy reads back with all its pages.
    let check = Doc::open(cleaned.clone())?;
    if check.pages(MAX_PAGES).len() != pages.len() {
        return None;
    }

    let mut book = Book {
        title: title.to_owned(),
        ..Default::default()
    };
    for (i, lines) in sheets {
        let (width, height) = pages[i].visible_size();
        book.pages.push(Sheet {
            width,
            height,
            background: Background::Pdf {
                key: PDF_KEY.into(),
                page: i as u32,
            },
            strokes: lines,
            ..Default::default()
        });
    }
    book.pdfs.insert(PDF_KEY.into(), cleaned);
    let _ = strokes;
    Some(Recovered { book })
}

/// `content` with the byte ranges taken out (each replaced by a space).
fn cut(content: &[u8], ranges: &[(usize, usize)]) -> Vec<u8> {
    let mut ranges: Vec<(usize, usize)> = ranges.to_vec();
    ranges.sort_unstable();
    let mut out = Vec::with_capacity(content.len());
    let mut at = 0;
    for (a, b) in ranges {
        let (a, b) = (a.max(at).min(content.len()), b.min(content.len()));
        if a >= b {
            continue;
        }
        out.extend_from_slice(&content[at..a]);
        out.push(b' ');
        at = b;
    }
    out.extend_from_slice(&content[at..]);
    out
}

/// Where a recovered stroke was in the file.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
enum Target {
    /// The content of page N (from 0), all its streams joined.
    Page(usize),
    /// The form XObject with this object number.
    Form(u32),
    /// Annotation N in the page's `/Annots`.
    Annot(usize),
}

/// One recovered path or annotation.
struct Found {
    page: usize,
    target: Target,
    /// Bytes of the path in its content, from its first operator to its
    /// painting operator.
    range: (usize, usize),
    /// In the page's default user space.
    lines: Vec<Line>,
}

// ------------------------------------------------------------ geometry

type M = [f64; 6];

fn identity() -> M {
    [1.0, 0.0, 0.0, 1.0, 0.0, 0.0]
}

/// `m` then `n`.
fn mul(m: M, n: M) -> M {
    [
        m[0] * n[0] + m[1] * n[2],
        m[0] * n[1] + m[1] * n[3],
        m[2] * n[0] + m[3] * n[2],
        m[2] * n[1] + m[3] * n[3],
        m[4] * n[0] + m[5] * n[2] + n[4],
        m[4] * n[1] + m[5] * n[3] + n[5],
    ]
}

fn apply(m: M, x: f64, y: f64) -> (f64, f64) {
    (m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5])
}

fn pen_scale([a, b, c, d, _, _]: M) -> Option<f64> {
    let area_scale = (a * d - b * c).abs();
    // A round pen cannot represent a strongly stretched or sheared nib.
    // Dividing the sum of squares by the area scale gives r + 1/r,
    // where r is the ratio of the major to minor axis. Allow up to 2:1.
    if a * a + b * b + c * c + d * d > 2.5 * area_scale {
        return None;
    }
    Some(area_scale.sqrt())
}

fn dist(a: (f64, f64), b: (f64, f64)) -> f64 {
    (a.0 - b.0).hypot(a.1 - b.1)
}

// ------------------------------------------------------------- colors

#[derive(Clone, Copy, Debug, PartialEq)]
enum Space {
    Gray,
    Rgb,
    Cmyk,
    /// A pattern, an indexed or a separation color: drawn in black here.
    Other,
}

fn space_of(name: &str, resources: &Dict, doc: &Doc) -> Space {
    match name {
        "DeviceGray" | "G" | "CalGray" => return Space::Gray,
        "DeviceRGB" | "RGB" | "CalRGB" => return Space::Rgb,
        "DeviceCMYK" | "CMYK" => return Space::Cmyk,
        _ => {}
    }
    let spaces = doc.entry(resources, "ColorSpace");
    let Some(spaces) = spaces.as_dict() else {
        return Space::Other;
    };
    match doc.entry(spaces, name) {
        Obj::Name(n) if n != name => space_of(&n, &Dict::new(), doc),
        Obj::Array(a) => match a.first().and_then(Obj::as_name) {
            Some("ICCBased") => {
                let stream = a.get(1).map(|s| doc.resolve(s)).unwrap_or(Obj::Null);
                match stream
                    .as_dict()
                    .and_then(|d| d.get("N"))
                    .and_then(Obj::as_i64)
                {
                    Some(1) => Space::Gray,
                    Some(4) => Space::Cmyk,
                    Some(3) => Space::Rgb,
                    _ => Space::Other,
                }
            }
            Some("CalRGB") => Space::Rgb,
            Some("CalGray") => Space::Gray,
            _ => Space::Other,
        },
        _ => Space::Other,
    }
}

fn to_rgb(space: Space, c: &[f64]) -> [f64; 3] {
    let v = |i: usize| c.get(i).copied().unwrap_or(0.0).clamp(0.0, 1.0);
    match space {
        Space::Gray => [v(0); 3],
        Space::Rgb if c.len() >= 3 => [v(0), v(1), v(2)],
        Space::Cmyk if c.len() >= 4 => {
            let k = 1.0 - v(3);
            [(1.0 - v(0)) * k, (1.0 - v(1)) * k, (1.0 - v(2)) * k]
        }
        _ => [0.0; 3],
    }
}

// ----------------------------------------------------- the interpreter

#[derive(Clone)]
struct State {
    ctm: M,
    width: f64,
    cap: i64,
    join: i64,
    stroke_space: Space,
    fill_space: Space,
    stroke: [f64; 3],
    fill: [f64; 3],
    stroke_alpha: f64,
    fill_alpha: f64,
    multiply: bool,
}

impl State {
    fn new(ctm: M) -> Self {
        State {
            ctm,
            width: 1.0,
            cap: 0,
            join: 0,
            stroke_space: Space::Gray,
            fill_space: Space::Gray,
            stroke: [0.0; 3],
            fill: [0.0; 3],
            stroke_alpha: 1.0,
            fill_alpha: 1.0,
            multiply: false,
        }
    }
}

/// One piece of a path, in default user space.
#[derive(Clone, Debug, Default)]
struct Sub {
    pts: Vec<(f64, f64)>,
    curved: bool,
    closed: bool,
    rect: bool,
}

struct Run<'a, 'd> {
    doc: &'d Doc,
    page: usize,
    found: &'a mut Vec<Found>,
    form_uses: &'a mut HashMap<u32, u32>,
    form_contents: &'a mut HashMap<u32, (Dict, Vec<u8>)>,
    paths: usize,
    limits: Limits,
    /// All content decoded so far, pages and forms (see `recover_within`).
    decoded: &'a mut usize,
}

impl Run<'_, '_> {
    fn interpret(&mut self, content: &[u8], resources: &Dict, ctm: M, target: Target, depth: u32) {
        if depth > 8 {
            return;
        }
        let mut gs = State::new(ctm);
        let mut stack: Vec<State> = Vec::new();
        let mut operands: Vec<Obj> = Vec::new();
        let mut op_start: Option<usize> = None;
        let mut path: Vec<Sub> = Vec::new();
        let mut path_start = 0usize;
        let mut current = (0.0, 0.0);
        let mut clip = false;
        let mut in_text = false;
        let mut too_deep = 0usize;
        let mut lx = Lexer::new(content, 0);
        loop {
            lx.skip_white();
            let start = lx.pos;
            let Some(tok) = lx.token() else { break };
            let op = match tok {
                Tok::Word(w) => w,
                Tok::ArrayStart | Tok::DictStart => {
                    lx.pos = start;
                    match lx.object() {
                        Some(o) => {
                            op_start.get_or_insert(start);
                            if operands.len() >= MAX_OPERANDS {
                                operands.remove(0);
                            }
                            operands.push(o);
                        }
                        None => break,
                    }
                    continue;
                }
                Tok::Obj(o) => {
                    op_start.get_or_insert(start);
                    if operands.len() >= MAX_OPERANDS {
                        operands.remove(0);
                    }
                    operands.push(o);
                    continue;
                }
                Tok::ArrayEnd | Tok::DictEnd => continue,
            };
            let first = op_start.take().unwrap_or(start);
            let nums: Vec<f64> = operands.iter().filter_map(Obj::as_f64).collect();
            let n = |i: usize| nums.get(i).copied().unwrap_or(0.0);
            let begin_path = |path: &Vec<Sub>, path_start: &mut usize| {
                if path.is_empty() {
                    *path_start = first;
                }
            };
            match op.as_str() {
                // Past the deepest kept state a `q` is counted, so its `Q` matches it.
                "q" if stack.len() < MAX_SAVED_STATES => stack.push(gs.clone()),
                "q" => too_deep += 1,
                "Q" if too_deep > 0 => too_deep -= 1,
                "Q" => {
                    if let Some(s) = stack.pop() {
                        gs = s;
                    }
                }
                "cm" if nums.len() == 6 => {
                    gs.ctm = mul([n(0), n(1), n(2), n(3), n(4), n(5)], gs.ctm);
                }
                "w" => gs.width = n(0),
                "J" => gs.cap = n(0) as i64,
                "j" => gs.join = n(0) as i64,
                "gs" => {
                    if let Some(name) = operands.first().and_then(Obj::as_name) {
                        self.ext_state(name, resources, &mut gs);
                    }
                }
                "G" => {
                    gs.stroke_space = Space::Gray;
                    gs.stroke = to_rgb(Space::Gray, &nums);
                }
                "g" => {
                    gs.fill_space = Space::Gray;
                    gs.fill = to_rgb(Space::Gray, &nums);
                }
                "RG" => {
                    gs.stroke_space = Space::Rgb;
                    gs.stroke = to_rgb(Space::Rgb, &nums);
                }
                "rg" => {
                    gs.fill_space = Space::Rgb;
                    gs.fill = to_rgb(Space::Rgb, &nums);
                }
                "K" => {
                    gs.stroke_space = Space::Cmyk;
                    gs.stroke = to_rgb(Space::Cmyk, &nums);
                }
                "k" => {
                    gs.fill_space = Space::Cmyk;
                    gs.fill = to_rgb(Space::Cmyk, &nums);
                }
                "CS" | "cs" => {
                    let space = operands
                        .first()
                        .and_then(Obj::as_name)
                        .map(|s| space_of(s, resources, self.doc))
                        .unwrap_or(Space::Other);
                    let black = to_rgb(
                        space,
                        &[0.0, 0.0, 0.0, 1.0][..if space == Space::Cmyk { 4 } else { 3 }],
                    );
                    let black = if space == Space::Gray {
                        [0.0; 3]
                    } else {
                        black
                    };
                    if op == "CS" {
                        gs.stroke_space = space;
                        gs.stroke = black;
                    } else {
                        gs.fill_space = space;
                        gs.fill = black;
                    }
                }
                "SC" | "SCN" => gs.stroke = to_rgb(gs.stroke_space, &nums),
                "sc" | "scn" => gs.fill = to_rgb(gs.fill_space, &nums),
                "BT" => in_text = true,
                "ET" => in_text = false,
                "BI" => {
                    // Skip the inline image up to "EI".
                    let mut at = lx.pos;
                    let mut id = None;
                    while at + 2 <= content.len() {
                        if &content[at..at + 2] == b"ID"
                            && (at + 2 == content.len() || is_space(content[at + 2]))
                            && at > 0
                            && is_space(content[at - 1])
                        {
                            id = Some(at + 3);
                            break;
                        }
                        at += 1;
                    }
                    let Some(mut at) = id else { break };
                    while at + 2 <= content.len() {
                        if &content[at..at + 2] == b"EI"
                            && is_space(content[at - 1])
                            && (at + 2 == content.len() || is_space(content[at + 2]))
                        {
                            break;
                        }
                        at += 1;
                    }
                    lx.pos = (at + 2).min(content.len());
                }
                "m" if nums.len() >= 2 => {
                    begin_path(&path, &mut path_start);
                    let p = apply(gs.ctm, n(0), n(1));
                    current = p;
                    path.push(Sub {
                        pts: vec![p],
                        ..Default::default()
                    });
                }
                "l" if nums.len() >= 2 => {
                    begin_path(&path, &mut path_start);
                    let p = apply(gs.ctm, n(0), n(1));
                    if path.is_empty() {
                        path.push(Sub {
                            pts: vec![current],
                            ..Default::default()
                        });
                    }
                    if let Some(s) = path.last_mut() {
                        s.pts.push(p);
                    }
                    current = p;
                }
                "c" | "v" | "y" => {
                    begin_path(&path, &mut path_start);
                    let (c1, c2, end) = match (op.as_str(), nums.len()) {
                        ("c", 6..) => ((n(0), n(1)), (n(2), n(3)), (n(4), n(5))),
                        ("v", 4..) => ((f64::NAN, 0.0), (n(0), n(1)), (n(2), n(3))),
                        ("y", 4..) => ((n(0), n(1)), (n(2), n(3)), (n(2), n(3))),
                        _ => {
                            operands.clear();
                            continue;
                        }
                    };
                    let c1 = if c1.0.is_nan() {
                        current
                    } else {
                        apply(gs.ctm, c1.0, c1.1)
                    };
                    let c2 = apply(gs.ctm, c2.0, c2.1);
                    let end = apply(gs.ctm, end.0, end.1);
                    if path.is_empty() {
                        path.push(Sub {
                            pts: vec![current],
                            ..Default::default()
                        });
                    }
                    if let Some(s) = path.last_mut() {
                        bezier(&mut s.pts, current, c1, c2, end);
                        s.curved = true;
                    }
                    current = end;
                }
                "h" => {
                    if let Some(s) = path.last_mut() {
                        s.closed = true;
                        if let Some(&f) = s.pts.first() {
                            current = f;
                        }
                    }
                }
                "re" if nums.len() >= 4 => {
                    begin_path(&path, &mut path_start);
                    let (x, y, w, h) = (n(0), n(1), n(2), n(3));
                    let pts = vec![
                        apply(gs.ctm, x, y),
                        apply(gs.ctm, x + w, y),
                        apply(gs.ctm, x + w, y + h),
                        apply(gs.ctm, x, y + h),
                    ];
                    current = pts[0];
                    path.push(Sub {
                        pts,
                        closed: true,
                        rect: true,
                        ..Default::default()
                    });
                }
                "W" | "W*" => clip = true,
                "S" | "s" | "f" | "F" | "f*" | "B" | "B*" | "b" | "b*" | "n" => {
                    if (op == "s" || op.starts_with('b'))
                        && let Some(s) = path.last_mut()
                    {
                        s.closed = true;
                    }
                    let subs = std::mem::take(&mut path);
                    let range = (path_start, lx.pos);
                    let was_clip = std::mem::replace(&mut clip, false);
                    if !was_clip && !in_text && self.paths < MAX_PATHS && !subs.is_empty() {
                        self.paths += 1;
                        let lines = match op.as_str() {
                            "S" | "s" => stroked(&subs, &gs),
                            "f" | "F" | "f*" => filled(&subs, &gs),
                            _ => None,
                        };
                        if let Some(lines) = lines {
                            self.found.push(Found {
                                page: self.page,
                                target,
                                range,
                                lines,
                            });
                        }
                    }
                }
                "Do" => {
                    if let Some(name) = operands.first().and_then(Obj::as_name) {
                        self.form(name, resources, gs.ctm, depth);
                    }
                }
                _ => {}
            }
            operands.clear();
        }
    }

    fn ext_state(&self, name: &str, resources: &Dict, gs: &mut State) {
        let states = self.doc.entry(resources, "ExtGState");
        let Some(state) = states.as_dict().map(|d| self.doc.entry(d, name)) else {
            return;
        };
        let Some(state) = state.as_dict() else { return };
        if let Some(v) = self.doc.entry(state, "CA").as_f64() {
            gs.stroke_alpha = v.clamp(0.0, 1.0);
        }
        if let Some(v) = self.doc.entry(state, "ca").as_f64() {
            gs.fill_alpha = v.clamp(0.0, 1.0);
        }
        if let Some(v) = self.doc.entry(state, "LW").as_f64() {
            gs.width = v;
        }
        if let Some(v) = self.doc.entry(state, "LC").as_i64() {
            gs.cap = v;
        }
        if let Some(v) = self.doc.entry(state, "LJ").as_i64() {
            gs.join = v;
        }
        match self.doc.entry(state, "BM") {
            Obj::Name(n) => gs.multiply = n == "Multiply" || n == "Darken",
            Obj::Array(a) => {
                gs.multiply = a
                    .first()
                    .and_then(Obj::as_name)
                    .is_some_and(|n| n == "Multiply" || n == "Darken")
            }
            _ => {}
        }
    }

    fn form(&mut self, name: &str, resources: &Dict, ctm: M, depth: u32) {
        let xobjects = self.doc.entry(resources, "XObject");
        let Some(Obj::Ref((num, _))) = xobjects.as_dict().and_then(|d| d.get(name)).cloned() else {
            return;
        };
        // Counted before the object is read: `get` copies the whole stream, and a page that
        // places one big form millions of times copied it each time.
        let uses = self.form_uses.entry(num).or_default();
        *uses += 1;
        if *uses > 1 {
            return;
        }
        let Obj::Stream(dict, raw) = self.doc.get(num) else {
            return;
        };
        if dict.get("Subtype").and_then(Obj::as_name) != Some("Form") {
            return;
        }
        if *self.decoded > self.limits.decoded {
            return;
        }
        let Some(content) = super::pdflite::decode(&dict, &raw, self.doc) else {
            return;
        };
        // A form counts towards the budget of all decoded content, as a page does (#542).
        *self.decoded = self.decoded.saturating_add(content.len());
        if *self.decoded > self.limits.decoded
            || content.len() > self.limits.content
            || has_text(&content)
        {
            // A page of a document placed on the page: its drawings are
            // not ink.
            return;
        }
        let matrix = match self.doc.entry(&dict, "Matrix") {
            Obj::Array(a) if a.len() == 6 => {
                let v: Vec<f64> = a.iter().filter_map(Obj::as_f64).collect();
                if v.len() == 6 {
                    [v[0], v[1], v[2], v[3], v[4], v[5]]
                } else {
                    identity()
                }
            }
            _ => identity(),
        };
        let own = self.doc.entry(&dict, "Resources");
        let res = own.as_dict().cloned().unwrap_or_else(|| resources.clone());
        self.interpret(
            &content,
            &res,
            mul(matrix, ctm),
            Target::Form(num),
            depth + 1,
        );
        // Kept once, not copied: the cleaned PDF is written from it.
        self.form_contents.insert(num, (dict, content));
    }
}

fn is_space(b: u8) -> bool {
    matches!(b, 0 | 9 | 10 | 12 | 13 | 32)
}

/// True when a content stream shows text.
fn has_text(content: &[u8]) -> bool {
    let mut lx = Lexer::new(content, 0);
    let mut n = 0;
    while let Some(t) = lx.token() {
        n += 1;
        if n > 2_000_000 {
            return false;
        }
        if let Tok::Word(w) = t
            && matches!(w.as_str(), "Tj" | "TJ" | "'" | "\"")
        {
            return true;
        }
    }
    false
}

/// Adds a cubic Bézier from `p0` to `p3`, flattened.
fn bezier(
    out: &mut Vec<(f64, f64)>,
    p0: (f64, f64),
    p1: (f64, f64),
    p2: (f64, f64),
    p3: (f64, f64),
) {
    let len = dist(p0, p1) + dist(p1, p2) + dist(p2, p3);
    let steps = (len / 2.0).ceil().clamp(2.0, 16.0) as usize;
    for i in 1..=steps {
        let t = i as f64 / steps as f64;
        let u = 1.0 - t;
        let x =
            u * u * u * p0.0 + 3.0 * u * u * t * p1.0 + 3.0 * u * t * t * p2.0 + t * t * t * p3.0;
        let y =
            u * u * u * p0.1 + 3.0 * u * u * t * p1.1 + 3.0 * u * t * t * p2.1 + t * t * t * p3.1;
        out.push((x, y));
    }
}

fn rgba(rgb: [f64; 3], alpha: f64) -> [u8; 4] {
    let c = |v: f64| (v.clamp(0.0, 1.0) * 255.0).round() as u8;
    [c(rgb[0]), c(rgb[1]), c(rgb[2]), c(alpha)]
}

fn tool_for(alpha: f64, multiply: bool) -> Tool {
    if alpha < 0.95 || multiply {
        Tool::Highlighter
    } else {
        Tool::Ballpoint
    }
}

/// A straight piece along the page: a line of ruled or squared paper.
fn axis_line(sub: &Sub) -> bool {
    if sub.curved || sub.pts.len() > 5 {
        return false;
    }
    sub.pts.windows(2).all(|w| {
        let (dx, dy) = ((w[1].0 - w[0].0).abs(), (w[1].1 - w[0].1).abs());
        dx < 0.5 || dy < 0.5
    })
}

/// Strokes for a stroked path, or `None` when it is not handwriting.
fn stroked(subs: &[Sub], gs: &State) -> Option<Vec<Line>> {
    let width = if gs.width <= 0.0 {
        0.5
    } else {
        gs.width * pen_scale(gs.ctm)?
    };
    if !(MIN_WIDTH..=MAX_STROKE_WIDTH).contains(&width) {
        return None;
    }
    let round = gs.cap == 1 || gs.join == 1;
    let mut lines = Vec::new();
    for sub in subs {
        if sub.rect || sub.pts.len() < 2 || axis_line(sub) {
            return None;
        }
        if !(sub.curved || sub.pts.len() >= 6 || round) {
            return None;
        }
        let mut pts = sub.pts.clone();
        if sub.closed && pts.first() != pts.last() {
            pts.push(pts[0]);
        }
        lines.push(Line {
            tool: tool_for(gs.stroke_alpha, gs.multiply),
            rgba: rgba(gs.stroke, gs.stroke_alpha),
            width,
            points: pts.iter().map(|&(x, y)| Dot::new(x, y)).collect(),
        });
    }
    (!lines.is_empty()).then_some(lines)
}

/// Strokes for a filled path whose every piece is a stroke's outline or
/// a dot, or `None`.
fn filled(subs: &[Sub], gs: &State) -> Option<Vec<Line>> {
    let mut bounds = rstar::RTree::new();
    let mut lines = Vec::new();
    for sub in subs {
        if sub.rect {
            return None;
        }
        let line = outline_to_line(&sub.pts)?;
        // The fill rule acts on all contours together. Where their bounds
        // overlap, a would-be dot or stroke could instead be a hole.
        if subs.len() > 1 {
            let area = rstar::AABB::from_points(&sub.pts);
            if bounds
                .locate_in_envelope_intersecting(area)
                .next()
                .is_some()
            {
                return None;
            }
            bounds.insert(rstar::primitives::Rectangle::from_aabb(area));
        }
        lines.push(Line {
            tool: tool_for(gs.fill_alpha, gs.multiply),
            rgba: rgba(gs.fill, gs.fill_alpha),
            ..line
        });
    }
    (!lines.is_empty()).then_some(lines)
}

/// The stroke whose outline is `pts` (a closed polygon): along the middle
/// between its two sides, from one end cap to the other.
fn outline_to_line(pts: &[(f64, f64)]) -> Option<Line> {
    let mut pts: Vec<(f64, f64)> = pts.to_vec();
    pts.dedup_by(|a, b| dist(*a, *b) < 1e-6);
    if pts.len() > 2 && dist(pts[0], pts[pts.len() - 1]) < 1e-6 {
        pts.pop();
    }
    let n = pts.len();
    if n < 8 {
        return None;
    }
    let area2: f64 = (0..n)
        .map(|i| {
            let (a, b) = (pts[i], pts[(i + 1) % n]);
            a.0 * b.1 - b.0 * a.1
        })
        .sum();
    let area = area2.abs() / 2.0;
    let perimeter: f64 = (0..n).map(|i| dist(pts[i], pts[(i + 1) % n])).sum();
    if area <= 0.0 || perimeter <= 0.0 {
        return None;
    }
    let thinness = 4.0 * std::f64::consts::PI * area / (perimeter * perimeter);
    let avg_width = 2.0 * area / perimeter;
    let blank = |width: f64, points: Vec<Dot>| Line {
        tool: Tool::Ballpoint,
        rgba: [0, 0, 0, 255],
        width,
        points,
    };
    if thinness > MAX_THINNESS {
        // A dot: small and round.
        let radius = (area / std::f64::consts::PI).sqrt();
        if thinness < 0.75 || radius > MAX_DOT_RADIUS || radius * 2.0 < MIN_WIDTH {
            return None;
        }
        let (cx, cy) = pts
            .iter()
            .fold((0.0, 0.0), |acc, p| (acc.0 + p.0, acc.1 + p.1));
        let c = (cx / n as f64, cy / n as f64);
        return Some(blank(
            radius * 2.0,
            vec![Dot::new(c.0, c.1), Dot::new(c.0 + 0.01, c.1)],
        ));
    }
    if !(MIN_WIDTH..=MAX_OUTLINE_WIDTH).contains(&avg_width) {
        return None;
    }

    // Arc length at each vertex.
    let mut at = vec![0.0; n];
    for i in 1..n {
        at[i] = at[i - 1] + dist(pts[i - 1], pts[i]);
    }
    // Turning per vertex, positive in the outline's own direction.
    let sign = if area2 >= 0.0 { 1.0 } else { -1.0 };
    let turn: Vec<f64> = (0..n)
        .map(|i| {
            let (p, c, q) = (pts[(i + n - 1) % n], pts[i], pts[(i + 1) % n]);
            let a1 = (c.1 - p.1).atan2(c.0 - p.0);
            let a2 = (q.1 - c.1).atan2(q.0 - c.0);
            let mut d = a2 - a1;
            while d > std::f64::consts::PI {
                d -= 2.0 * std::f64::consts::PI;
            }
            while d < -std::f64::consts::PI {
                d += 2.0 * std::f64::consts::PI;
            }
            d * sign
        })
        .collect();
    // An end cap turns by half a circle within about one width.
    let half = avg_width.max(0.5);
    let arc = |i: usize, j: usize| {
        let d = (at[i] - at[j]).abs();
        d.min(perimeter - d)
    };
    let window: Vec<f64> = (0..n)
        .map(|i| (0..n).filter(|&j| arc(i, j) <= half).map(|j| turn[j]).sum())
        .collect();
    let first = (0..n).max_by(|&a, &b| window[a].total_cmp(&window[b]))?;
    let second = (0..n)
        .filter(|&j| arc(first, j) >= perimeter * 0.2)
        .max_by(|&a, &b| window[a].total_cmp(&window[b]))?;
    let (a, b) = (first.min(second), first.max(second));
    // The two sides from cap to cap; the second walked backwards.
    let side1: Vec<(f64, f64)> = pts[a..=b].to_vec();
    let mut side2: Vec<(f64, f64)> = pts[b..].iter().chain(pts[..=a].iter()).copied().collect();
    side2.reverse();
    let len1 = polyline_len(&side1);
    let len2 = polyline_len(&side2);
    if len1 <= 0.0 || len2 <= 0.0 || len1.max(len2) / len1.min(len2) > 3.0 {
        return None;
    }
    let samples = ((len1.max(len2) / (avg_width * 0.75).max(0.5)).ceil() as usize).clamp(2, 400);
    let s1 = resample(&side1, samples);
    let s2 = resample(&side2, samples);
    let mut mids: Vec<((f64, f64), f64)> = s1
        .iter()
        .zip(&s2)
        .map(|(p, q)| (((p.0 + q.0) / 2.0, (p.1 + q.1) / 2.0), dist(*p, *q)))
        .collect();
    let mut widths: Vec<f64> = mids.iter().map(|m| m.1).collect();
    widths.sort_by(f64::total_cmp);
    let median = widths[widths.len() / 2];
    // A bad cap can pair points across a loop instead of across the ink.
    // Allow taper and some drift around bends, but reject both a swollen
    // median and a local jump that the rest of a long stroke can hide.
    if !(MIN_WIDTH..=MAX_OUTLINE_WIDTH).contains(&median)
        || median > 1.5 * avg_width
        || *widths.last()? > 3.0 * avg_width
    {
        return None;
    }
    // The caps narrow to a point; the stroke ends where they begin.
    while mids.len() > 2 && mids[0].1 < median * 0.5 {
        mids.remove(0);
    }
    while mids.len() > 2 && mids[mids.len() - 1].1 < median * 0.5 {
        mids.pop();
    }
    Some(blank(
        median,
        mids.iter().map(|((x, y), _)| Dot::new(*x, *y)).collect(),
    ))
}

fn polyline_len(pts: &[(f64, f64)]) -> f64 {
    pts.windows(2).map(|w| dist(w[0], w[1])).sum()
}

/// `count` points evenly spaced along `pts`.
fn resample(pts: &[(f64, f64)], count: usize) -> Vec<(f64, f64)> {
    let total = polyline_len(pts);
    let mut out = Vec::with_capacity(count);
    let mut seg = 0;
    let mut walked = 0.0;
    for k in 0..count {
        let target = total * k as f64 / (count - 1).max(1) as f64;
        while seg + 1 < pts.len() - 1 && walked + dist(pts[seg], pts[seg + 1]) < target {
            walked += dist(pts[seg], pts[seg + 1]);
            seg += 1;
        }
        let d = dist(pts[seg], pts[seg + 1]).max(1e-12);
        let t = ((target - walked) / d).clamp(0.0, 1.0);
        let (p, q) = (pts[seg], pts[seg + 1]);
        out.push((p.0 + (q.0 - p.0) * t, p.1 + (q.1 - p.1) * t));
    }
    out
}

/// `/Ink` annotations of a page.
fn annotations(doc: &Doc, page: &PageInfo, index: usize, found: &mut Vec<Found>) {
    let annots = doc.entry(&page.dict, "Annots");
    for (k, a) in annots.as_array().unwrap_or_default().iter().enumerate() {
        let a = doc.resolve(a);
        let Some(d) = a.as_dict() else { continue };
        if d.get("Subtype").and_then(Obj::as_name) != Some("Ink") {
            continue;
        }
        // Hidden (bit 2) or not shown on screen (bit 6).
        let flags = doc.entry(d, "F").as_i64().unwrap_or(0);
        if flags & 2 != 0 || flags & 32 != 0 {
            continue;
        }
        let width = doc
            .entry(d, "BS")
            .as_dict()
            .and_then(|bs| doc.entry(bs, "W").as_f64())
            .or_else(|| {
                doc.entry(d, "Border")
                    .as_array()
                    .and_then(|b| b.get(2))
                    .and_then(Obj::as_f64)
            })
            .unwrap_or(1.0);
        let color: Vec<f64> = doc
            .entry(d, "C")
            .as_array()
            .unwrap_or_default()
            .iter()
            .filter_map(Obj::as_f64)
            .collect();
        let rgb = match color.len() {
            1 => to_rgb(Space::Gray, &color),
            3 => to_rgb(Space::Rgb, &color),
            4 => to_rgb(Space::Cmyk, &color),
            _ => [0.0; 3],
        };
        let alpha = doc.entry(d, "CA").as_f64().unwrap_or(1.0).clamp(0.0, 1.0);
        let mut lines = Vec::new();
        for list in doc.entry(d, "InkList").as_array().unwrap_or_default() {
            let nums: Vec<f64> = doc
                .resolve(list)
                .as_array()
                .unwrap_or_default()
                .iter()
                .filter_map(|v| doc.resolve(v).as_f64())
                .collect();
            if nums.len() < 2 {
                continue;
            }
            let mut points: Vec<Dot> = nums
                .chunks(2)
                .filter(|c| c.len() == 2)
                .map(|c| Dot::new(c[0], c[1]))
                .collect();
            if points.len() == 1 {
                let p = points[0];
                points.push(Dot::new(p.x + 0.01, p.y));
            }
            lines.push(Line {
                tool: tool_for(alpha, false),
                rgba: rgba(rgb, alpha),
                width: width.clamp(MIN_WIDTH, MAX_STROKE_WIDTH),
                points,
            });
        }
        if !lines.is_empty() {
            found.push(Found {
                page: index,
                target: Target::Annot(k),
                range: (0, 0),
                lines,
            });
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A one-page PDF (600 × 800) with `content` and optional annotation.
    fn pdf(content: &str, annot: Option<&str>) -> Vec<u8> {
        super::super::pdflite::tests_support::build_pdf(&[content], annot)
    }

    #[test]
    fn damaged_pdfs_never_panic() {
        // A page with ink in a form XObject and an Ink annotation: the
        // reader, the filters, the page tree and the interpreter all run.
        let valid = pdf(
            "q 0 0 1 RG 3 w 1 J 100 100 m 150 140 200 100 250 140 c S Q /F1 Do",
            Some("<< /Type /Annot /Subtype /Ink /InkList [[10 10 20 20 30 10]] /C [1 0 0] >>"),
        );
        let mut opened = 0;
        for input in crate::fuzz::inputs(&valid, 4000) {
            opened += usize::from(Doc::open(input.clone()).is_some());
            let _ = recover(input, "Fuzz");
        }
        // Most damaged copies still open, so the deeper readers run too.
        assert!(opened > 1500, "{opened}");
    }

    /// A page that places one big form XObject hundreds of thousands of times: the form was
    /// read (its whole stream copied) before the "used before" check, every time, which hung.
    #[test]
    fn a_form_placed_very_many_times_is_read_once() {
        let form_body = format!("q Q\n{}", "%".repeat(8 << 20));
        let content = "/F1 Do\n".repeat(300_000);
        let objs = [
            "<< /Type /Catalog /Pages 2 0 R >>".to_owned(),
            "<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 600 800] >>".to_owned(),
            "<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Resources << /XObject << /F1 5 0 R >> >> >>"
                .to_owned(),
            format!("<< /Length {} >>\nstream\n{content}\nendstream", content.len()),
            format!(
                "<< /Type /XObject /Subtype /Form /BBox [0 0 10 10] /Length {} >>\nstream\n{form_body}\nendstream",
                form_body.len()
            ),
        ];
        let mut out = b"%PDF-1.4\n".to_vec();
        let mut offsets = Vec::new();
        for (i, o) in objs.iter().enumerate() {
            offsets.push(out.len());
            out.extend_from_slice(format!("{} 0 obj\n{o}\nendobj\n", i + 1).as_bytes());
        }
        let xref = out.len();
        out.extend_from_slice(
            format!("xref\n0 {}\n0000000000 65535 f\r\n", objs.len() + 1).as_bytes(),
        );
        for o in offsets {
            out.extend_from_slice(format!("{o:010} 00000 n\r\n").as_bytes());
        }
        out.extend_from_slice(
            format!(
                "trailer\n<< /Size {} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n",
                objs.len() + 1
            )
            .as_bytes(),
        );
        let (tx, rx) = std::sync::mpsc::channel();
        std::thread::spawn(move || {
            let _ = tx.send(recover(out, "Forms").is_some());
        });
        rx.recv_timeout(std::time::Duration::from_secs(10))
            .expect("the page never ends: the form is read again for every placement");
    }

    /// A page whose content and form XObject are Flate streams, with the form in the page's
    /// resources: the seed above has neither, so the fuzzing never reached `form()`, the
    /// filters or their limits.
    fn pdf_with_a_packed_form() -> Vec<u8> {
        let page = deflate(b"q 1 0 0 RG 3 w 1 J 100 100 m 150 140 200 100 250 140 c S Q /F1 Do");
        let form = deflate(b"0 0 1 RG 2 w 1 J 300 300 m 340 360 380 300 420 360 c S");
        let mut objs: Vec<Vec<u8>> = vec![
            b"<< /Type /Catalog /Pages 2 0 R >>".to_vec(),
            b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 600 800] >>".to_vec(),
            b"<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Resources << /XObject << /F1 5 0 R >> >> >>"
                .to_vec(),
        ];
        let mut stream = |dict: String, data: &[u8]| {
            let mut o = format!("{dict}\nstream\n").into_bytes();
            o.extend_from_slice(data);
            o.extend_from_slice(b"\nendstream");
            objs.push(o);
        };
        stream(
            format!("<< /Filter /FlateDecode /Length {} >>", page.len()),
            &page,
        );
        stream(
            format!(
                "<< /Type /XObject /Subtype /Form /BBox [0 0 600 800] /Filter /FlateDecode /Length {} >>",
                form.len()
            ),
            &form,
        );
        let mut out = b"%PDF-1.4\n".to_vec();
        let mut offsets = Vec::new();
        for (i, o) in objs.iter().enumerate() {
            offsets.push(out.len());
            out.extend_from_slice(format!("{} 0 obj\n", i + 1).as_bytes());
            out.extend_from_slice(o);
            out.extend_from_slice(b"\nendobj\n");
        }
        let xref = out.len();
        out.extend_from_slice(
            format!("xref\n0 {}\n0000000000 65535 f\r\n", objs.len() + 1).as_bytes(),
        );
        for o in offsets {
            out.extend_from_slice(format!("{o:010} 00000 n\r\n").as_bytes());
        }
        out.extend_from_slice(
            format!(
                "trailer\n<< /Size {} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n",
                objs.len() + 1
            )
            .as_bytes(),
        );
        out
    }

    #[test]
    fn damaged_pdfs_with_packed_forms_never_panic() {
        let valid = pdf_with_a_packed_form();
        // The seed itself reaches the form: its ink is found.
        assert!(recover(valid.clone(), "Seed").is_some());
        let mut opened = 0;
        for input in crate::fuzz::inputs(&valid, 3000) {
            opened += usize::from(Doc::open(input.clone()).is_some());
            let _ = recover(input, "Fuzz");
        }
        assert!(opened > 1000, "{opened}");
    }

    fn page_content(bytes: &[u8], page: usize) -> String {
        let doc = Doc::open(bytes.to_vec()).unwrap();
        let pages = doc.pages(10);
        String::from_utf8_lossy(&doc.page_content(&pages[page]).unwrap()).into_owned()
    }

    #[test]
    fn stroked_curves_become_strokes_and_leave_the_page() {
        let content = "0.9 0.9 0.9 RG 0.5 w 0 700 m 600 700 l S \
                       1 0 0 RG 2 w 1 J 100 100 m 120 140 140 140 160 100 c S \
                       BT /F1 12 Tf 10 10 Td (Hi) Tj ET";
        let r = recover(pdf(content, None), "Notes").unwrap();
        assert_eq!(r.book.pages[0].strokes.len(), 1);
        let sheet = &r.book.pages[0];
        assert_eq!((sheet.width, sheet.height), (600.0, 800.0));
        let line = &sheet.strokes[0];
        assert_eq!(line.rgba, [255, 0, 0, 255]);
        assert_eq!(line.width, 2.0);
        // y down from the top of the page.
        assert!((line.points[0].y - 700.0).abs() < 1e-9);
        let rest = page_content(&r.book.pdfs[PDF_KEY], 0);
        assert!(rest.contains("600 700 l S"), "the ruled line stays: {rest}");
        assert!(rest.contains("(Hi) Tj"), "text stays");
        assert!(!rest.contains("160 100 c"), "the ink is gone: {rest}");
    }

    /// One page per entry of `pages`: (the page's content, the content of a form XObject it
    /// places as /F1, if any).
    fn pdf_with_forms(pages: &[(String, Option<String>)]) -> Vec<u8> {
        let n = pages.len();
        let mut objs: Vec<String> = vec!["<< /Type /Catalog /Pages 2 0 R >>".into()];
        let kids: Vec<String> = (0..n).map(|i| format!("{} 0 R", 3 + 3 * i)).collect();
        objs.push(format!(
            "<< /Type /Pages /Kids [{}] /Count {n} /MediaBox [0 0 600 800] >>",
            kids.join(" ")
        ));
        for (i, (content, form)) in pages.iter().enumerate() {
            let (stream, form_num) = (4 + 3 * i, 5 + 3 * i);
            objs.push(format!(
                "<< /Type /Page /Parent 2 0 R /Contents {stream} 0 R \
                 /Resources << /XObject << /F1 {form_num} 0 R >> >> >>"
            ));
            objs.push(format!(
                "<< /Length {} >>\nstream\n{content}\nendstream",
                content.len()
            ));
            let body = form.clone().unwrap_or_default();
            objs.push(format!(
                "<< /Type /XObject /Subtype /Form /BBox [0 0 600 800] /Length {} >>\nstream\n{body}\nendstream",
                body.len()
            ));
        }
        // With a cross-reference table: recovery writes the cleaned PDF as an incremental update.
        super::super::pdflite::tests_support::with_xref(&objs)
    }

    const INK: &str = "1 0 0 RG 2 w 1 J 100 100 m 120 140 140 140 160 100 c S";
    const DOT: &str = "105 100 m 104 103 l 100 105 l 96 103 l 95 100 l 96 97 l 100 95 l 104 97 l h";

    /// Forms count towards the budget of all decoded content: each page placing its own big form
    /// decoded it and kept it, uncounted (#542 review).
    #[test]
    fn forms_count_towards_the_decoded_budget() {
        let form = format!("{INK}{}", " ".repeat(2000));
        let pages: Vec<(String, Option<String>)> = (0..20)
            .map(|_| ("/F1 Do".to_owned(), Some(form.clone())))
            .collect();
        let bytes = pdf_with_forms(&pages);
        let all = recover_within(
            bytes.clone(),
            "Forms",
            Limits {
                content: 1 << 20,
                decoded: 1 << 30,
            },
        )
        .map_or(0, |r| r.book.pages.len());
        assert_eq!(all, 20, "every page has its own form of ink");
        let few = recover_within(
            bytes,
            "Forms",
            Limits {
                content: 1 << 20,
                decoded: 5 * 2100,
            },
        )
        .map_or(0, |r| r.book.pages.len());
        assert!(
            few > 0 && few < 20,
            "the budget stops the forms: {few} of 20 pages read"
        );
    }

    /// Pages too big to look at count towards the budget too: they were decoded, and then left
    /// out of the count (#542 review).
    #[test]
    fn oversize_pages_count_towards_the_decoded_budget() {
        let mut pages: Vec<(String, Option<String>)> =
            (0..20).map(|_| (" ".repeat(300), None)).collect();
        pages.push((INK.to_owned(), None));
        let bytes = pdf_with_forms(&pages);
        assert!(
            recover_within(
                bytes.clone(),
                "Big",
                Limits {
                    content: 200,
                    decoded: 1 << 30
                }
            )
            .is_some(),
            "the last page has ink"
        );
        assert!(
            recover_within(
                bytes,
                "Big",
                Limits {
                    content: 200,
                    decoded: 1000
                }
            )
            .is_none(),
            "20 pages of 300 bytes are past a budget of 1,000 before the last page"
        );
    }

    #[test]
    fn a_page_without_ink_gives_nothing() {
        let content = "0 0 1 RG 1 w 50 50 m 550 50 l S 10 10 100 100 re f";
        assert!(recover(pdf(content, None), "Plain").is_none());
    }

    fn ribbon(steps: i32, edge: impl Fn(f64, f64) -> (f64, f64)) -> String {
        // Walk one edge of a 1.5 pt pen stroke, then the other in reverse.
        let mut path = String::new();
        for offset in [0.75, -0.75] {
            for i in 0..=steps {
                let k = if offset > 0.0 { i } else { steps - i };
                let angle = std::f64::consts::TAU * f64::from(k) / f64::from(steps);
                let (x, y) = edge(angle, offset);
                let op = if path.is_empty() { "m" } else { "l" };
                path.push_str(&format!("{:.3} {:.3} {op} ", x + 200.0, y + 400.0));
            }
        }
        path.push_str("h f");
        path
    }

    fn check_figure_eight(start: f64) {
        let path = ribbon(64, |t, offset| {
            // Offset the figure eight along its unit normal.
            let t = t + start;
            let dx = 12.0 * t.cos();
            let dy = 30.0 * (2.0 * t).cos();
            let r = offset / dx.hypot(dy);
            (12.0 * t.sin() - dy * r, 15.0 * (2.0 * t).sin() + dx * r)
        });
        let r = recover(pdf(&format!("{path} {INK}"), None), "Loop").unwrap();
        let strokes = &r.book.pages[0].strokes;
        assert_eq!(strokes.len(), 1, "first width {}", strokes[0].width);
        assert!(page_content(&r.book.pdfs[PDF_KEY], 0).contains(&path));
    }

    #[test]
    fn a_figure_eight_is_not_replaced_by_a_wide_stroke() {
        check_figure_eight(0.0);
        // A smaller but persistent error can inflate the median without a large peak.
        check_figure_eight(3.0 * std::f64::consts::FRAC_PI_8);
    }

    #[test]
    fn a_local_mismatch_can_hide_behind_a_plausible_median() {
        // Starting at a bend instead of the crossing moves the guessed caps.
        check_figure_eight(std::f64::consts::FRAC_PI_4);
    }

    #[test]
    fn a_stretched_pen_stays_in_the_pdf() {
        // The horizontal line is 1 pt thick, even though its length scales by 100.
        let path = "100 0 0 1 0 0 cm 1 w 1 J 1 30 m 2 30 3 30 4 30 c S";
        assert!(recover(pdf(path, None), "Stretch").is_none());
    }

    #[test]
    fn a_dot_and_a_tapered_stroke_can_share_a_fill() {
        let taper =
            "150 100 m 151 99 l 201 98 l 251 97 l 254 100 l 251 103 l 201 102 l 151 101 l h";
        let r = recover(pdf(&format!("{DOT} {taper} f"), None), "Pen").unwrap();
        let strokes = &r.book.pages[0].strokes;
        assert_eq!(strokes.len(), 2);
        assert!((strokes[0].width - 10.0).abs() < 1.0);
        assert!((strokes[1].width - 4.0).abs() < 0.5);
    }

    #[test]
    fn a_recoverable_loop_keeps_its_thin_ribbon_and_open_center() {
        let path = ribbon(48, |t, offset| {
            let radius = 12.0 + offset;
            (radius * t.cos(), radius * t.sin())
        });
        let r = recover(pdf(&path, None), "Loop").unwrap();
        let line = &r.book.pages[0].strokes[0];
        assert!((line.width - 1.5).abs() < 0.3, "width {}", line.width);
        for p in &line.points {
            assert!(((p.x - 200.0).hypot(p.y - 400.0) - 12.0).abs() < 1.0);
        }
    }

    #[test]
    fn a_compound_fill_keeps_its_hole() {
        // Both contours are small enough to be mistaken for dots.
        let inner = "103 100 m 102 98 l 100 97 l 98 98 l 97 100 l 98 102 l 100 103 l 102 102 l h";
        for fill in ["f", "f*"] {
            let path = format!("{DOT} {inner} {fill}");
            let r = recover(pdf(&format!("{path} {INK}"), None), "Hole").unwrap();
            assert_eq!(r.book.pages[0].strokes.len(), 1);
            assert!(page_content(&r.book.pdfs[PDF_KEY], 0).contains(&path));
        }
    }

    #[test]
    fn filled_outlines_become_strokes_along_their_middle() {
        // A horizontal stroke 200 pt long and 4 pt wide with round ends.
        let mut path = String::from("0 0 0.5 rg 100 400 m ");
        for k in 0..=20 {
            path.push_str(&format!("{} 398 l ", 100 + k * 10));
        }
        for k in 0..=6 {
            let a = -std::f64::consts::FRAC_PI_2 + std::f64::consts::PI * k as f64 / 6.0;
            path.push_str(&format!(
                "{:.3} {:.3} l ",
                300.0 + 2.0 * a.cos(),
                400.0 + 2.0 * a.sin()
            ));
        }
        for k in (0..=20).rev() {
            path.push_str(&format!("{} 402 l ", 100 + k * 10));
        }
        for k in 0..=6 {
            let a = std::f64::consts::FRAC_PI_2 + std::f64::consts::PI * k as f64 / 6.0;
            path.push_str(&format!(
                "{:.3} {:.3} l ",
                100.0 + 2.0 * a.cos(),
                400.0 + 2.0 * a.sin()
            ));
        }
        path.push_str("h f");
        let r = recover(pdf(&path, None), "Outline").unwrap();
        let line = &r.book.pages[0].strokes[0];
        assert!((line.width - 4.0).abs() < 0.6, "width {}", line.width);
        let ys: Vec<f64> = line.points.iter().map(|d| d.y).collect();
        assert!(ys.iter().all(|y| (y - 400.0).abs() < 1.0), "{ys:?}");
        let xs: Vec<f64> = line.points.iter().map(|d| d.x).collect();
        let (lo, hi) = (
            xs.iter().cloned().fold(f64::MAX, f64::min),
            xs.iter().cloned().fold(f64::MIN, f64::max),
        );
        assert!(lo < 106.0 && hi > 294.0, "{lo} {hi}");
        assert_eq!(line.rgba, [0, 0, 128, 255]);
    }

    #[test]
    fn ink_annotations_are_taken_out_of_the_page() {
        let annot = "<< /Type /Annot /Subtype /Ink /Rect [0 0 600 800] \
                     /InkList [[10 10 20 30 40 30]] /BS << /W 3 >> /C [0 1 0] /CA 0.4 >>";
        let r = recover(pdf("", Some(annot)), "Annotated").unwrap();
        let line = &r.book.pages[0].strokes[0];
        assert_eq!(line.width, 3.0);
        assert!(matches!(line.tool, Tool::Highlighter));
        assert_eq!(line.points[0].y, 790.0);
        let doc = Doc::open(r.book.pdfs[PDF_KEY].clone()).unwrap();
        let page = &doc.pages(1)[0];
        assert!(
            doc.entry(&page.dict, "Annots")
                .as_array()
                .unwrap()
                .is_empty()
        );
    }

    #[test]
    fn transforms_and_rotation_are_applied() {
        // Drawn at half size, moved 100 right.
        let content = "q 0.5 0 0 0.5 100 0 cm 4 w 1 j 0 0 m 10 10 l 20 0 l 30 10 l S Q";
        let r = recover(pdf(content, None), "T").unwrap();
        let line = &r.book.pages[0].strokes[0];
        assert_eq!(line.width, 2.0);
        assert_eq!((line.points[1].x, line.points[1].y), (105.0, 795.0));

        let page = PageInfo {
            r: (1, 0),
            dict: Dict::new(),
            resources: Default::default(),
            bbox: [0.0, 0.0, 600.0, 800.0],
            rotate: 90,
        };
        assert_eq!(page.visible_size(), (800.0, 600.0));
        assert_eq!(page.to_visible(0.0, 0.0), (0.0, 0.0));
        assert_eq!(page.to_visible(600.0, 0.0), (0.0, 600.0));
    }

    #[test]
    fn an_inkstead_export_comes_back_as_ink() {
        // A notebook exported by Inkstead draws each stroke as its filled
        // outline; recovery turns those back into strokes.
        use crate::ink::{Color, InkPoint, StrokeStyle};
        let tmp = tempfile::tempdir().unwrap();
        let lib = crate::Library::open(tmp.path()).unwrap();
        let summary = lib.create_notebook("Round trip").unwrap();
        let nb = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        {
            let page = nb.open_page(&nb.pages()[0].id).unwrap();
            let mut ed = crate::edit::PageEditor::new(page, "blank", false);
            let points: Vec<InkPoint> = (0..40)
                .map(|i| {
                    let t = f64::from(i) / 39.0;
                    InkPoint::new(100.0 + 200.0 * t, 300.0 + 40.0 * (t * 6.0).sin(), i * 8)
                        .with_pressure(0.5)
                })
                .collect();
            ed.add_stroke(
                StrokeStyle::new(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 3.0),
                points,
            )
            .unwrap();
            ed.save().unwrap();
        }
        let bytes = nb.pdf_bytes(&Default::default()).unwrap();
        let r = recover(bytes, "Round trip").expect("ink found");
        assert_eq!(r.book.pages[0].strokes.len(), 1);
        let line = &r.book.pages[0].strokes[0];
        assert!((line.width - 3.0).abs() < 1.0, "width {}", line.width);
        // The outline does not say which end came first.
        let xs: Vec<f64> = line.points.iter().map(|d| d.x).collect();
        let lo = xs.iter().copied().fold(f64::MAX, f64::min);
        let hi = xs.iter().copied().fold(f64::MIN, f64::max);
        assert!(
            (lo - 100.0).abs() < 4.0 && (hi - 300.0).abs() < 4.0,
            "{lo} {hi}"
        );
    }
}
