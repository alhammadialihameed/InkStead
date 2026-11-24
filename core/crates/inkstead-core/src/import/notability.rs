// SPDX-License-Identifier: GPL-3.0-or-later

//! Reader for Notability notes (`.note`): a zip with `Session.plist`, a
//! keyed archive (binary property list) that holds the ink as arrays of
//! cubic Bezier curves in one long, vertically scrolling document. See
//! `docs/formats/goodnotes-notability.md`.

use std::collections::HashMap;
use std::io::{Cursor, Read, Seek};

use plist::{Dictionary, Value};

use super::model::{Background, Book, Dot, Line, Picture, Sheet, TextBox};
use crate::ink::Tool;

const MAX_MEMBER: u64 = 512 << 20;

/// The most pages a note becomes.
const MAX_PAGES: usize = 5000;

/// Page width of an export, in pt: Notability lays pages out as US Letter.
const EXPORT_WIDTH: f64 = 612.0;

/// The page width Notability uses when the note does not say.
const DEFAULT_WIDTH: f64 = 565.0;

/// Height of a plain page relative to its width (612 x 803.25 pt).
const PAGE_RATIO: f64 = 1.3125;

pub(super) fn read<R: Read + Seek>(zip: &mut zip::ZipArchive<R>) -> Result<Book, String> {
    let names: Vec<String> = zip
        .file_names()
        .filter_map(|n| n.ok().map(|n| n.into_owned()))
        .collect();
    let session = names
        .iter()
        .filter(|n| n.ends_with("Session.plist") && !n.contains("__MACOSX"))
        .min_by_key(|n| n.len())
        .cloned()
        .ok_or("not a Notability note: Session.plist is missing")?;
    let root = session.trim_end_matches("Session.plist").to_owned();
    let mut member = |name: &str| -> Option<Vec<u8>> {
        let mut f = zip.by_name(name).ok()?;
        if f.size() > MAX_MEMBER {
            return None;
        }
        let mut out = Vec::with_capacity(f.size() as usize);
        f.read_to_end(&mut out).ok()?;
        Some(out)
    };
    let bytes = member(&session).ok_or("Session.plist cannot be read")?;
    let archive = Archive::parse(&bytes).ok_or("Session.plist is not a keyed archive")?;

    let mut book = Book::default();
    if let Some(meta) = member(&format!("{root}metadata.plist")).and_then(|b| Archive::parse(&b))
        && let Some(name) = meta
            .top()
            .and_then(|t| meta.get(t, "noteName"))
            .and_then(|v| meta.string(v))
    {
        book.title = name;
    }
    let audio = names
        .iter()
        .filter(|n| {
            n.starts_with(&format!("{root}Recordings/")) && n.to_lowercase().ends_with(".m4a")
        })
        .count();
    for _ in 0..audio {
        book.issues.add("audio", 0);
    }

    let top = archive.top().ok_or("Session.plist has no root object")?;
    let rich = archive.get(top, "richText").unwrap_or(top);
    let width = archive.page_width(rich);
    let scale = EXPORT_WIDTH / width;
    let plain_height = width * PAGE_RATIO;
    let left = width * 20.0 / 768.0;

    // Page slots from the layout: PDF pages and plain pages, stacked;
    // each with its height in document units and the scale to pt. A PDF
    // page is scaled to the page width, and gets back its own size in pt.
    let mut slots: Vec<(f64, Background, f64)> = Vec::new();
    let mut pdf_sizes: HashMap<String, Option<(f64, f64)>> = HashMap::new();
    for entry in archive.page_layout(top, rich) {
        let number = entry
            .iter()
            .find(|(k, _)| k.contains("PDFPageNumber"))
            .and_then(|(_, v)| archive.int(v));
        let file = entry
            .iter()
            .find(|(k, _)| k.contains("PDFFileName"))
            .and_then(|(_, v)| archive.string(v))
            .or_else(|| {
                entry
                    .iter()
                    .find(|(k, _)| k.contains("PDFFileKey"))
                    .and_then(|(_, v)| archive.get(v, "pdfFileName"))
                    .and_then(|v| archive.string(v))
            });
        match (number, file) {
            (Some(n), Some(file)) if n > 0 && n < i64::from(i32::MAX) => {
                let key = format!("{root}PDFs/{file}");
                if !book.pdfs.contains_key(&key) {
                    match member(&key) {
                        Some(pdf) => {
                            pdf_sizes.insert(key.clone(), media_box(&pdf));
                            book.pdfs.insert(key.clone(), pdf);
                        }
                        None => {
                            slots.push((plain_height, Background::default(), scale));
                            book.issues.add("missing-attachment", slots.len() as u32);
                            continue;
                        }
                    }
                }
                let (h, s) = match pdf_sizes.get(&key).copied().flatten() {
                    Some((pw, ph)) if pw > 0.0 && ph > 0.0 => {
                        ((ph * width / pw).ceil(), pw / width)
                    }
                    _ => (plain_height, scale),
                };
                slots.push((
                    h,
                    Background::Pdf {
                        key,
                        page: (n - 1) as u32,
                    },
                    s,
                ));
            }
            _ => slots.push((plain_height, Background::default(), scale)),
        }
    }

    // Strokes, pictures and text in document coordinates.
    let lines = archive.curves(rich, &mut book);
    let images = archive.media(rich, &root, &mut member, &mut book);

    // Content below the last slot is on plain pages.
    let bottom = lines
        .iter()
        .flat_map(|l| l.points.iter().map(|d| d.y))
        .chain(images.iter().map(|(_, p)| p.y + p.h))
        .filter(|y| y.is_finite())
        .fold(0.0f64, f64::max);
    let mut tops = Vec::with_capacity(slots.len());
    let mut y = 0.0;
    for (h, _, _) in &slots {
        tops.push(y);
        y += h;
    }
    // Pages are added down to the lowest content, up to `MAX_PAGES`: a
    // point far below (from the file) doesn't add pages without end.
    while (y < bottom && slots.len() < MAX_PAGES) || slots.is_empty() {
        tops.push(y);
        slots.push((plain_height, Background::default(), scale));
        y += plain_height;
    }
    let page_of = |y: f64| tops.iter().rposition(|t| y >= *t).unwrap_or(0);

    for (h, bg, s) in &slots {
        book.pages.push(Sheet {
            width: width * s,
            height: h * s,
            background: bg.clone(),
            ..Sheet::default()
        });
    }
    let to_page = |x: f64, y: f64, p: usize| {
        let s = slots[p].2;
        ((x + left) * s, (y - tops[p]) * s)
    };
    for mut line in lines {
        let Some(first) = line.points.first() else {
            continue;
        };
        let p = page_of(first.y);
        for d in &mut line.points {
            (d.x, d.y) = to_page(d.x, d.y, p);
        }
        line.width *= slots[p].2;
        book.pages[p].strokes.push(line);
    }
    for (kind, mut pic) in images {
        let p = page_of(pic.y);
        let s = slots[p].2;
        (pic.x, pic.y) = to_page(pic.x, pic.y, p);
        pic.w *= s;
        pic.h *= s;
        match kind {
            Media::Image => book.pages[p].images.push(pic),
            Media::Text(text, size) => book.pages[p].texts.push(TextBox {
                text,
                x: pic.x,
                y: pic.y,
                w: pic.w,
                size: size.map(|z| z * s),
                rgba: None,
            }),
        }
    }
    // Text typed straight on the page flows from the top of page 1.
    if let Some(text) = archive
        .get(rich, "attributedString")
        .and_then(|a| archive.get(a, "stringKey"))
        .and_then(|v| archive.string(v))
        .filter(|t| !t.trim().is_empty())
    {
        book.pages[0].texts.push(TextBox {
            text,
            x: left * slots[0].2,
            y: 20.0,
            w: (width - 2.0 * left) * slots[0].2,
            size: None,
            rgba: None,
        });
    }
    Ok(book)
}

enum Media {
    Image,
    Text(String, Option<f64>),
}

/// The first page's `/MediaBox` of a PDF, when it can be found in plain
/// bytes.
pub(super) fn media_box(pdf: &[u8]) -> Option<(f64, f64)> {
    let at = pdf.windows(9).position(|w| w == b"/MediaBox")?;
    let rest = &pdf[at + 9..pdf.len().min(at + 120)];
    let text = String::from_utf8_lossy(rest);
    let inner = text.split_once('[')?.1.split_once(']')?.0;
    let n: Vec<f64> = inner
        .split_ascii_whitespace()
        .filter_map(|t| t.parse().ok())
        .collect();
    match n[..] {
        [x0, y0, x1, y1] => Some(((x1 - x0).abs(), (y1 - y0).abs())),
        _ => None,
    }
}

/// `"{x, y}"`, `"{w, h}"` and `"{{x, y}, {w, h}}"` as numbers.
fn numbers(s: &str) -> Vec<f64> {
    s.split(|c: char| !(c.is_ascii_digit() || c == '.' || c == '-' || c == 'e' || c == 'E'))
        .filter_map(|t| t.parse().ok())
        .collect()
}

fn f32s(b: &[u8]) -> Vec<f64> {
    b.chunks_exact(4)
        .map(|c| f64::from(f32::from_le_bytes([c[0], c[1], c[2], c[3]])))
        .collect()
}

fn i32s(b: &[u8]) -> Vec<i64> {
    b.chunks_exact(4)
        .map(|c| i64::from(i32::from_le_bytes([c[0], c[1], c[2], c[3]])))
        .collect()
}

/// A keyed archive (`NSKeyedArchiver`): objects that refer to each other
/// by index.
struct Archive {
    objects: Vec<Value>,
    top: Dictionary,
}

impl Archive {
    fn parse(bytes: &[u8]) -> Option<Self> {
        let value = Value::from_reader(Cursor::new(bytes)).ok()?;
        let dict = value.into_dictionary()?;
        let objects = dict.get("$objects")?.as_array()?.clone();
        let top = dict.get("$top")?.as_dictionary()?.clone();
        Some(Archive { objects, top })
    }

    fn top(&self) -> Option<&Value> {
        let v = self.top.get("$0").or(self.top.get("root"))?;
        Some(self.deref(v))
    }

    /// Follows references until a value that is not one.
    fn deref<'a>(&'a self, mut v: &'a Value) -> &'a Value {
        for _ in 0..8 {
            match v {
                Value::Uid(u) => match self.objects.get(u.get() as usize) {
                    Some(o) => v = o,
                    None => break,
                },
                _ => break,
            }
        }
        v
    }

    fn get<'a>(&'a self, obj: &'a Value, key: &str) -> Option<&'a Value> {
        let v = self.deref(self.deref(obj).as_dictionary()?.get(key)?);
        (v.as_string() != Some("$null")).then_some(v)
    }

    fn class(&self, obj: &Value) -> Option<String> {
        let c = self.get(obj, "$class")?;
        self.get(c, "$classname")?.as_string().map(str::to_owned)
    }

    fn string(&self, v: &Value) -> Option<String> {
        let v = self.deref(v);
        if let Some(s) = v.as_string() {
            return (s != "$null").then(|| s.to_owned());
        }
        if let Some(s) = self.get(v, "NS.string").and_then(|s| s.as_string()) {
            return Some(s.to_owned());
        }
        self.get(v, "NS.bytes")
            .and_then(Value::as_data)
            .map(|b| String::from_utf8_lossy(b).into_owned())
    }

    fn data<'a>(&'a self, v: &'a Value) -> Option<&'a [u8]> {
        let v = self.deref(v);
        v.as_data()
            .or_else(|| self.get(v, "NS.data").and_then(Value::as_data))
    }

    fn int(&self, v: &Value) -> Option<i64> {
        let v = self.deref(v);
        v.as_signed_integer()
            .or_else(|| {
                v.as_unsigned_integer()
                    .map(|u| i64::try_from(u).unwrap_or(i64::MAX))
            })
            .or_else(|| v.as_real().map(|r| r as i64))
    }

    fn real(&self, v: &Value) -> Option<f64> {
        let v = self.deref(v);
        v.as_real().or_else(|| self.int(v).map(|i| i as f64))
    }

    /// An `NSArray`: `NS.objects`, or `NS.object.0`, `NS.object.1`, ...
    fn array<'a>(&'a self, v: &'a Value) -> Vec<&'a Value> {
        let v = self.deref(v);
        if let Some(a) = v.as_array() {
            return a.iter().map(|x| self.deref(x)).collect();
        }
        if let Some(a) = self.get(v, "NS.objects").and_then(Value::as_array) {
            return a.iter().map(|x| self.deref(x)).collect();
        }
        let mut out = Vec::new();
        while let Some(x) = self.get(v, &format!("NS.object.{}", out.len())) {
            out.push(x);
        }
        out
    }

    /// An `NSDictionary` as (key, value) pairs.
    fn dict<'a>(&'a self, v: &'a Value) -> Vec<(String, &'a Value)> {
        let v = self.deref(v);
        if let (Some(keys), Some(vals)) = (
            self.get(v, "NS.keys").and_then(Value::as_array),
            self.get(v, "NS.objects").and_then(Value::as_array),
        ) {
            return keys
                .iter()
                .zip(vals)
                .filter_map(|(k, x)| Some((self.string(k)?, self.deref(x))))
                .collect();
        }
        let mut out = Vec::new();
        let mut i = 0;
        while let Some(k) = self.get(v, &format!("NS.key.{i}")) {
            if let (Some(k), Some(x)) = (self.string(k), self.get(v, &format!("NS.object.{i}"))) {
                out.push((k, x));
            }
            i += 1;
        }
        if out.is_empty()
            && let Some(d) = v.as_dictionary()
        {
            return d
                .iter()
                .filter(|(k, _)| !k.starts_with('$'))
                .map(|(k, x)| (k.clone(), self.deref(x)))
                .collect();
        }
        out
    }

    fn page_width(&self, rich: &Value) -> f64 {
        let from_reflow = self
            .get(rich, "reflowState")
            .and_then(|r| self.get(r, "pageWidthInDocumentCoordsKey"))
            .and_then(|v| self.real(v));
        let locked = || {
            self.objects.iter().find_map(|o| {
                let s = o.as_string()?;
                s.strip_prefix("lockedWidth:")?
                    .split(':')
                    .next()?
                    .parse::<f64>()
                    .ok()
            })
        };
        from_reflow
            .or_else(locked)
            .filter(|w| w.is_finite() && *w > 50.0)
            .unwrap_or(DEFAULT_WIDTH)
    }

    fn page_layout<'a>(&'a self, top: &'a Value, rich: &'a Value) -> Vec<Vec<(String, &'a Value)>> {
        let list = self.get(rich, "pageLayoutArray").or_else(|| {
            self.get(top, "NBNoteTakingSessionDocumentPaperLayoutModelKey")
                .and_then(|m| self.get(m, "pageLayoutArray"))
        });
        list.map(|l| self.array(l).into_iter().map(|e| self.dict(e)).collect())
            .unwrap_or_default()
    }

    /// Every stroke, in document coordinates.
    fn curves(&self, rich: &Value, book: &mut Book) -> Vec<Line> {
        let Some(hash) = self
            .get(rich, "Handwriting Overlay")
            .and_then(|o| self.get(o, "SpatialHash"))
        else {
            return Vec::new();
        };
        let bytes = |k: &str| {
            self.get(hash, k)
                .and_then(|v| self.data(v))
                .unwrap_or_default()
        };
        let points = f32s(bytes("curvespoints"));
        let counts = i32s(bytes("curvesnumpoints"));
        let widths = f32s(bytes("curveswidth"));
        let colors = bytes("curvescolors");
        let fractions = f32s(bytes("curvesfractionalwidths"));
        let styles = bytes("curvesstyles");
        if self
            .get(hash, "groupsArrays")
            .is_some_and(|g| !self.array(g).is_empty())
        {
            book.issues.add("unknown-element", 0);
        }
        if self
            .get(hash, "shapes")
            .and_then(|v| self.data(v))
            .is_some_and(|d| !d.is_empty())
        {
            book.issues.add("shape-as-ink", 0);
        }
        let mut out = Vec::with_capacity(counts.len());
        let (mut p, mut f) = (0usize, 0usize);
        for (i, &n) in counts.iter().enumerate() {
            let n = n.max(0) as usize;
            let k = n.saturating_sub(1) / 3;
            let Some(pts) = points.get(p * 2..(p + n) * 2) else {
                break;
            };
            let frac = fractions.get(f..f + k + 1).unwrap_or(&[]);
            p += n;
            f += k + 1;
            // A curve of no points (a damaged or hostile file) has no first anchor.
            if pts.is_empty() {
                continue;
            }
            let rgba = colors
                .get(i * 4..i * 4 + 4)
                .map(|c| [c[0], c[1], c[2], c[3]])
                .unwrap_or([0, 0, 0, 255]);
            let style = styles
                .get(i)
                .copied()
                .unwrap_or(if rgba[3] < 255 { 4 } else { 3 });
            let varies = frac.iter().any(|w| (w - 1.0).abs() > 0.02);
            let tool = match style {
                4 => Tool::Highlighter,
                5 => Tool::Pencil,
                _ if varies => Tool::Fountain,
                _ => Tool::Ballpoint,
            };
            let anchor = |j: usize| (pts[j * 2], pts[j * 2 + 1]);
            // The width multiplier at each anchor becomes the pressure
            // under the fountain pen's formula (0.4 to 1.6 times).
            let pressure = |a: usize, t: f64| {
                let w0 = frac.get(a).copied().unwrap_or(1.0);
                let w1 = frac.get(a + 1).copied().unwrap_or(w0);
                let w = w0 + (w1 - w0) * t;
                Some(((w - 0.4) / 1.2).clamp(0.0, 1.0))
            };
            let mut dots = vec![{
                let (x, y) = anchor(0);
                Dot {
                    x,
                    y,
                    pressure: pressure(0, 0.0),
                }
            }];
            for s in 0..k {
                let (p0, c1, c2, p1) = (
                    anchor(3 * s),
                    anchor(3 * s + 1),
                    anchor(3 * s + 2),
                    anchor(3 * s + 3),
                );
                let len = (c1.0 - p0.0).hypot(c1.1 - p0.1)
                    + (c2.0 - c1.0).hypot(c2.1 - c1.1)
                    + (p1.0 - c2.0).hypot(p1.1 - c2.1);
                let steps = ((len / 1.5).ceil() as usize).clamp(1, 64);
                for j in 1..=steps {
                    let t = j as f64 / steps as f64;
                    let u = 1.0 - t;
                    let x = u * u * u * p0.0
                        + 3.0 * u * u * t * c1.0
                        + 3.0 * u * t * t * c2.0
                        + t * t * t * p1.0;
                    let y = u * u * u * p0.1
                        + 3.0 * u * u * t * c1.1
                        + 3.0 * u * t * t * c2.1
                        + t * t * t * p1.1;
                    dots.push(Dot {
                        x,
                        y,
                        pressure: pressure(s, t),
                    });
                }
            }
            if !matches!(tool, Tool::Fountain) {
                for d in &mut dots {
                    d.pressure = None;
                }
            }
            out.push(Line {
                tool,
                rgba,
                width: widths
                    .get(i)
                    .copied()
                    .filter(|w| w.is_finite() && *w > 0.0)
                    .unwrap_or(1.0),
                points: dots,
            });
        }
        out
    }

    /// Pictures and text boxes, as boxes in document coordinates.
    fn media(
        &self,
        rich: &Value,
        root: &str,
        member: &mut dyn FnMut(&str) -> Option<Vec<u8>>,
        book: &mut Book,
    ) -> Vec<(Media, Picture)> {
        let Some(list) = self.get(rich, "mediaObjects") else {
            return Vec::new();
        };
        let mut out = Vec::new();
        for obj in self.array(list) {
            let class = self.class(obj).unwrap_or_default();
            let origin = self
                .get(obj, "documentOrigin")
                .and_then(|v| self.string(v))
                .map(|s| numbers(&s))
                .unwrap_or_default();
            let size = self
                .get(obj, "unscaledContentSize")
                .and_then(|v| self.string(v))
                .map(|s| numbers(&s))
                .unwrap_or_default();
            let (Some(&x), Some(&y)) = (origin.first(), origin.get(1)) else {
                book.issues.add("unknown-element", 0);
                continue;
            };
            let (w, h) = (
                size.first().copied().unwrap_or(100.0),
                size.get(1).copied().unwrap_or(100.0),
            );
            let rot = self
                .get(obj, "rotationDegrees")
                .and_then(|v| self.real(v))
                .map(f64::to_degrees)
                .unwrap_or(0.0);
            let boxed = |bytes: Vec<u8>| Picture {
                bytes,
                x,
                y,
                w,
                h,
                rot,
            };
            if class.ends_with("ImageMediaObject") {
                let path = self
                    .get(obj, "figure")
                    .and_then(|f| self.get(f, "FigureBackgroundObjectKey"))
                    .and_then(|b| self.get(b, "kImageObjectSnapshotKey"))
                    .and_then(|s| self.get(s, "relativePath"))
                    .and_then(|v| self.string(v));
                match path.and_then(|p| member(&format!("{root}{p}"))) {
                    Some(bytes) => out.push((Media::Image, boxed(bytes))),
                    None => book.issues.add("missing-attachment", 0),
                }
            } else if class.ends_with("TextBlockMediaObject") {
                let store = self.get(obj, "textStore");
                let attributed = store.and_then(|s| self.get(s, "attributedString"));
                let text = attributed
                    .and_then(|a| self.get(a, "stringKey"))
                    .and_then(|v| self.string(v))
                    .unwrap_or_default();
                let size = attributed
                    .and_then(|a| self.get(a, "subRangesKey"))
                    .and_then(|r| self.array(r).into_iter().next())
                    .and_then(|r| self.get(r, "subRangeFontKey"))
                    .and_then(|f| self.get(f, "NSFontSizeAttribute"))
                    .and_then(|v| self.real(v));
                if !text.trim().is_empty() {
                    out.push((Media::Text(text, size), boxed(Vec::new())));
                }
            } else {
                book.issues.add("unknown-element", 0);
            }
        }
        out
    }
}

#[cfg(test)]
pub(super) mod write {
    //! Builds small `.note` files for the tests, in the layout the reader
    //! expects.

    use plist::{Dictionary, Uid, Value};

    /// Objects of a keyed archive under construction.
    pub struct Builder {
        pub objects: Vec<Value>,
    }

    impl Builder {
        pub fn new() -> Self {
            Builder {
                objects: vec![Value::String("$null".into())],
            }
        }

        pub fn add(&mut self, v: Value) -> Value {
            self.objects.push(v);
            Value::Uid(Uid::new(self.objects.len() as u64 - 1))
        }

        pub fn dict(&mut self, pairs: Vec<(&str, Value)>) -> Value {
            let d: Dictionary = pairs.into_iter().map(|(k, v)| (k.to_owned(), v)).collect();
            self.add(Value::Dictionary(d))
        }

        pub fn array(&mut self, items: Vec<Value>) -> Value {
            let d: Dictionary = [("NS.objects".to_owned(), Value::Array(items))]
                .into_iter()
                .collect();
            self.add(Value::Dictionary(d))
        }

        pub fn finish(self, root: Value) -> Vec<u8> {
            let top: Dictionary = [("root".to_owned(), root)].into_iter().collect();
            let d: Dictionary = [
                (
                    "$archiver".to_owned(),
                    Value::String("NSKeyedArchiver".into()),
                ),
                ("$version".to_owned(), Value::Integer(100_000.into())),
                ("$top".to_owned(), Value::Dictionary(top)),
                ("$objects".to_owned(), Value::Array(self.objects)),
            ]
            .into_iter()
            .collect();
            let mut out = Vec::new();
            Value::Dictionary(d).to_writer_binary(&mut out).unwrap();
            out
        }
    }

    pub fn f32_bytes(v: &[f32]) -> Value {
        Value::Data(v.iter().flat_map(|f| f.to_le_bytes()).collect())
    }

    pub fn i32_bytes(v: &[i32]) -> Value {
        Value::Data(v.iter().flat_map(|f| f.to_le_bytes()).collect())
    }
}
