// SPDX-License-Identifier: GPL-3.0-or-later

//! Reader for Goodnotes 5 and 6 notebooks (`.goodnotes`): a zip of
//! protobuf record streams, with stroke geometry as Apple LZ4 compressed
//! `tpl` images. See `docs/formats/goodnotes-notability.md`.

use std::collections::{HashMap, HashSet};
use std::io::{Read, Seek};

use super::lz4;
use super::model::{Background, Book, Dot, Line, Picture, Sheet, TextBox};
use super::proto::{Msg, delimited};
use crate::ink::Tool;

/// Goodnotes stores page geometry in canvas units of 6/11 pt.
const K: f64 = 6.0 / 11.0;

/// Largest zip member read into memory.
const MAX_MEMBER: u64 = 512 << 20;

pub(super) fn read<R: Read + Seek>(zip: &mut zip::ZipArchive<R>) -> Result<Book, String> {
    let member = |zip: &mut zip::ZipArchive<R>, name: &str| -> Option<Vec<u8>> {
        let mut f = zip.by_name(name).ok()?;
        if f.size() > MAX_MEMBER {
            return None;
        }
        let mut out = Vec::with_capacity(f.size() as usize);
        f.read_to_end(&mut out).ok()?;
        Some(out)
    };
    let notes = member(zip, "index.notes.pb")
        .ok_or("not a Goodnotes notebook: index.notes.pb is missing")?;
    let events = member(zip, "index.events.pb").unwrap_or_default();
    let attachments = member(zip, "index.attachments.pb").unwrap_or_default();

    let mut book = Book::default();

    // Attachment id -> zip member.
    let mut att: HashMap<String, String> = HashMap::new();
    for rec in delimited(&attachments) {
        let m = Msg::parse(rec);
        if let (Some(id), Some(name)) = (m.str(1), m.str(2)) {
            att.insert(id.to_owned(), name.to_owned());
        }
    }

    let ev = Events::read(&events, &mut att);
    if let Some(t) = &ev.title {
        book.title = t.clone();
    }

    // Pages: notes layer N belongs to page N - 1 (as a 128-bit number).
    let mut pages: Vec<(Vec<u8>, String, String)> = Vec::new();
    for rec in delimited(&notes) {
        let m = Msg::parse(rec);
        let Some(n) = m.str(1) else { continue };
        let Some(page) = uuid_minus_one(n) else {
            continue;
        };
        if ev.deleted.contains(&page) {
            continue;
        }
        let key = ev.order.get(&page).cloned().unwrap_or_else(|| vec![0xFF]);
        let file = m.str(2).map(str::to_owned).unwrap_or(format!("notes/{n}"));
        pages.push((key, page, file));
    }
    pages.sort_by(|a, b| a.0.cmp(&b.0));

    let mut pdf_keys: HashMap<String, String> = HashMap::new();
    for (index, (_, page, file)) in pages.iter().enumerate() {
        let number = index as u32 + 1;
        let tmpl = ev.page_template.get(page).and_then(|t| ev.templates.get(t));
        let (w, h) = tmpl
            .map(|t| (t.width, t.height))
            .unwrap_or((1091.347, 1543.465));
        let mut sheet = Sheet {
            width: w * K,
            height: h * K,
            ..Sheet::default()
        };
        if let Some(t) = tmpl {
            sheet.background = background(
                t,
                &att,
                &mut |name| member(zip, name),
                &mut book,
                &mut pdf_keys,
                number,
            );
        }
        let stream = member(zip, file).unwrap_or_default();
        read_page(
            &stream,
            &mut sheet,
            &att,
            &mut |name| member(zip, name),
            &mut book,
            number,
        );
        book.pages.push(sheet);
    }

    let audio = att
        .values()
        .filter(|name| member(zip, name).is_some_and(|b| b.len() > 12 && &b[4..8] == b"ftyp"))
        .count();
    for _ in 0..audio {
        book.issues.add("audio", 0);
    }
    Ok(book)
}

/// What `index.events.pb` says about pages.
#[derive(Default)]
struct Events {
    title: Option<String>,
    templates: HashMap<String, Template>,
    page_template: HashMap<String, String>,
    order: HashMap<String, Vec<u8>>,
    deleted: HashSet<String>,
}

struct Template {
    attachment: Option<String>,
    /// PDF page from 1.
    pdf_page: u32,
    width: f64,
    height: f64,
    name: String,
}

impl Events {
    fn read(buf: &[u8], att: &mut HashMap<String, String>) -> Self {
        let mut ev = Events::default();
        for rec in delimited(buf) {
            let m = Msg::parse(rec);
            // Two fields: the entity, then the body under the event type.
            let Some(&(kind, body)) = m.fields.get(1) else {
                continue;
            };
            let Some(body) = body.as_bytes().map(Msg::parse) else {
                continue;
            };
            let str_of = |n| body.str(n).map(str::to_owned);
            match kind {
                // Attachment added: its storage id.
                6 => {
                    if let (Some(id), Some(store)) = (body.str(1), body.str(2)) {
                        att.entry(id.to_owned())
                            .or_insert(format!("attachments/{store}"));
                    }
                }
                // Template (the paper of a page).
                2 => {
                    let Some(id) = str_of(2) else { continue };
                    let size = body.msg(8).unwrap_or_default();
                    ev.templates.insert(
                        id,
                        Template {
                            attachment: str_of(4),
                            pdf_page: body.u64(5).unwrap_or(1).clamp(1, u64::from(u32::MAX)) as u32,
                            width: size.f64(1).filter(|v| *v > 1.0).unwrap_or(1091.347),
                            height: size.f64(2).filter(|v| *v > 1.0).unwrap_or(1543.465),
                            name: str_of(9).unwrap_or_default(),
                        },
                    );
                }
                // Page created, or bound to another template.
                54 | 3 => {
                    let Some(page) = str_of(2) else { continue };
                    if let Some(t) = body.msg(3).and_then(|t| t.str(1).map(str::to_owned)) {
                        ev.page_template.insert(page.clone(), t);
                    }
                    if kind == 54
                        && let Some(k) = body.msg(4).and_then(|k| k.bytes(1).map(<[u8]>::to_vec))
                    {
                        ev.order.insert(page, k);
                    }
                }
                55 => {
                    if let (Some(page), Some(k)) = (
                        str_of(2),
                        body.msg(3).and_then(|k| k.bytes(1).map(<[u8]>::to_vec)),
                    ) {
                        ev.order.insert(page, k);
                    }
                }
                56 => {
                    if let Some(page) = str_of(2) {
                        ev.deleted.insert(page);
                    }
                }
                30 | 31 => {
                    if let Some(t) = body.msg(2).and_then(|t| t.str(1).map(str::to_owned)) {
                        ev.title = Some(t);
                    }
                }
                _ => {}
            }
        }
        ev
    }
}

/// `N - 1` for a UUID written as 32 hex digits with dashes, in the same
/// layout and case.
fn uuid_minus_one(s: &str) -> Option<String> {
    let hex: String = s.chars().filter(|c| *c != '-').collect();
    if hex.len() != 32 {
        return None;
    }
    let n = u128::from_str_radix(&hex, 16).ok()?.wrapping_sub(1);
    let digits = format!("{n:032X}");
    let lower = s.chars().any(|c| c.is_ascii_lowercase());
    let mut out = String::with_capacity(s.len());
    let mut d = digits.chars();
    for c in s.chars() {
        if c == '-' {
            out.push('-');
        } else {
            let x = d.next()?;
            out.push(if lower { x.to_ascii_lowercase() } else { x });
        }
    }
    Some(out)
}

/// The paper of a page. Goodnotes draws every page on a PDF; the papers
/// of its own catalogue become an Inkstead template, other PDFs stay
/// PDFs.
fn background(
    t: &Template,
    att: &HashMap<String, String>,
    member: &mut dyn FnMut(&str) -> Option<Vec<u8>>,
    book: &mut Book,
    pdf_keys: &mut HashMap<String, String>,
    number: u32,
) -> Background {
    let Some(id) = &t.attachment else {
        return Background::Template("blank");
    };
    let name = att.get(id).cloned().unwrap_or(format!("attachments/{id}"));
    if is_catalogue_paper(&t.name) {
        // Ruling and color come from the paper's own PDF; Inkstead's
        // templates have their own spacing and no paper colors.
        let paper = member(&name)
            .map(|pdf| super::paper::classify(&pdf, t.width * K, t.height * K))
            .unwrap_or(super::paper::Paper {
                template: "blank",
                white: true,
            });
        if !paper.white {
            book.issues.add("template", number);
        }
        return Background::Template(paper.template);
    }
    if let Some(key) = pdf_keys.get(&name) {
        return Background::Pdf {
            key: key.clone(),
            page: t.pdf_page - 1,
        };
    }
    match member(&name) {
        Some(bytes) if bytes.starts_with(b"%PDF-") => {
            book.pdfs.insert(name.clone(), bytes);
            pdf_keys.insert(name.clone(), name.clone());
            Background::Pdf {
                key: name,
                page: t.pdf_page - 1,
            }
        }
        Some(bytes) if crate::assets::sniff_ext(&bytes).is_some_and(|e| e != "inkj") => {
            Background::Image { bytes }
        }
        _ => {
            book.issues.add("missing-attachment", number);
            Background::Template("blank")
        }
    }
}

/// `<UUID>_<style>_<n>_<n> - <Color>`, the papers Goodnotes ships.
fn is_catalogue_paper(name: &str) -> bool {
    let Some((id, rest)) = name.split_once('_') else {
        return false;
    };
    id.len() == 36 && id.chars().all(|c| c.is_ascii_hexdigit() || c == '-') && rest.contains(" - ")
}

/// Reads the (metadata, content) record pairs of one page. The stream
/// holds the current state, in drawing order.
fn read_page(
    buf: &[u8],
    sheet: &mut Sheet,
    att: &HashMap<String, String>,
    member: &mut dyn FnMut(&str) -> Option<Vec<u8>>,
    book: &mut Book,
    number: u32,
) {
    let records = delimited(buf);
    for pair in records.chunks(2) {
        let [meta, content] = pair else { break };
        let meta = Msg::parse(meta);
        if meta.u64(3) == Some(1) {
            continue;
        }
        let content = Msg::parse(content);
        let Some(&(kind, value)) = content.fields.first() else {
            continue;
        };
        let Some(body) = value.as_bytes().map(Msg::parse) else {
            continue;
        };
        if body.u64(14) == Some(1) {
            continue;
        }
        match kind {
            7 => stroke(&body, sheet, book, number),
            1 => image(&body, &meta, sheet, att, member, book, number),
            8 => rtf_text(&body, sheet, book, number),
            21 => text35(&body, sheet, book, number),
            9 => book.issues.add("shape-fill", number),
            _ => book.issues.add("unknown-element", number),
        }
    }
}

fn rgba_of(m: Option<Msg<'_>>) -> [u8; 4] {
    let Some(m) = m else { return [0, 0, 0, 255] };
    let c = |n| (m.f64(n).unwrap_or(0.0).clamp(0.0, 1.0) * 255.0).round() as u8;
    // A component that is 0 is left out; a color without any is black.
    if m.fields.is_empty() {
        return [0, 0, 0, 255];
    }
    [c(1), c(2), c(3), c(4)]
}

fn offset_of(m: &Msg<'_>) -> (f64, f64) {
    m.msg(6)
        .map(|o| (o.f64(1).unwrap_or(0.0), o.f64(2).unwrap_or(0.0)))
        .unwrap_or((0.0, 0.0))
}

fn stroke(m: &Msg<'_>, sheet: &mut Sheet, book: &mut Book, number: u32) {
    let rgba = rgba_of(m.msg(4));
    let highlighter = m.u64(5) == Some(1);
    let off = offset_of(m);
    if let Some(shape) = m.msg(9).filter(|s| !s.fields.is_empty()) {
        let width = shape.f64(15).unwrap_or(2.0) / 2.0;
        for path in shape_paths(&shape) {
            let points = path
                .into_iter()
                .map(|(x, y)| Dot::new((x + off.0) * K, (y + off.1) * K))
                .collect();
            sheet.strokes.push(Line {
                tool: if highlighter {
                    Tool::Highlighter
                } else {
                    Tool::Ballpoint
                },
                rgba,
                width: width.max(0.1),
                points,
            });
        }
        book.issues.add("shape-as-ink", number);
        return;
    }
    let Some(geometry) = m.bytes(2) else { return };
    let Some(paths) = lz4::decode(geometry)
        .and_then(|(raw, _)| tpl::parse(&raw))
        .and_then(|t| tpl::paths(&t))
    else {
        book.issues.add("unreadable-stroke", number);
        return;
    };
    for path in paths {
        let tool = match path.kind {
            _ if highlighter => Tool::Highlighter,
            tpl::Kind::Flat => Tool::Ballpoint,
            tpl::Kind::Ribbon => Tool::Fountain,
            tpl::Kind::Pencil => Tool::Pencil,
        };
        let (width, points) = match path.widths {
            // Per-point widths: the mean is the base width and each point's
            // width becomes its pressure under the fountain pen's formula
            // (0.4 to 1.6 times the base).
            Some(r) => {
                let diam: Vec<f64> = r.iter().map(|r| 2.0 * r * K).collect();
                let base = diam.iter().sum::<f64>() / diam.len().max(1) as f64;
                let base = if base > 0.0 { base } else { 1.0 };
                let points: Vec<Dot> = path
                    .points
                    .iter()
                    .zip(&diam)
                    .map(|(&(x, y), d)| Dot {
                        x: (x + off.0) * K,
                        y: (y + off.1) * K,
                        pressure: Some(((d / base - 0.4) / 1.2).clamp(0.0, 1.0)),
                    })
                    .collect();
                (base, points)
            }
            None => (
                path.width / 2.0,
                path.points
                    .iter()
                    .map(|&(x, y)| Dot::new((x + off.0) * K, (y + off.1) * K))
                    .collect(),
            ),
        };
        if points.is_empty() {
            continue;
        }
        sheet.strokes.push(Line {
            tool,
            rgba,
            width: width.max(0.1),
            points,
        });
    }
}

/// Outlines of an automatic shape, in canvas units.
fn shape_paths(shape: &Msg<'_>) -> Vec<Vec<(f64, f64)>> {
    let pt = |m: Option<Msg<'_>>| m.map(|p| (p.f64(1).unwrap_or(0.0), p.f64(2).unwrap_or(0.0)));
    let mut out = Vec::new();
    let line: Vec<(f64, f64)> = shape
        .all(1)
        .filter_map(|v| pt(v.as_bytes().map(Msg::parse)))
        .collect();
    if !line.is_empty() {
        out.push(line);
    }
    if let Some(q) = shape.msg(2)
        && let (Some(p0), Some(c), Some(p1)) = (pt(q.msg(1)), pt(q.msg(2)), pt(q.msg(3)))
    {
        let mut path = vec![p0];
        quad(&mut path, p0, c, p1);
        out.push(path);
    }
    if let Some(r) = shape.msg(3)
        && let (Some((cx, cy)), Some((w, h))) = (pt(r.msg(1)), pt(r.msg(2)))
    {
        let (x0, y0, x1, y1) = (cx - w / 2.0, cy - h / 2.0, cx + w / 2.0, cy + h / 2.0);
        out.push(vec![(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)]);
    }
    if let Some(e) = shape.msg(4)
        && let (Some((cx, cy)), Some((a, b))) = (pt(e.msg(1)), pt(e.msg(2)))
    {
        let th = e.f64(3).unwrap_or(0.0);
        let n = 64;
        out.push(
            (0..=n)
                .map(|i| {
                    let t = std::f64::consts::TAU * f64::from(i) / f64::from(n);
                    (
                        cx + a * t.cos() * th.cos() - b * t.sin() * th.sin(),
                        cy + a * t.cos() * th.sin() + b * t.sin() * th.cos(),
                    )
                })
                .collect(),
        );
    }
    out
}

/// Appends points along a quadratic Bezier from `p0` (already in `path`)
/// to `p1`, about one every 2 canvas units.
fn quad(path: &mut Vec<(f64, f64)>, p0: (f64, f64), c: (f64, f64), p1: (f64, f64)) {
    let len = (c.0 - p0.0).hypot(c.1 - p0.1) + (p1.0 - c.0).hypot(p1.1 - c.1);
    let n = ((len / 2.0).ceil() as usize).clamp(1, 64);
    for i in 1..=n {
        let t = i as f64 / n as f64;
        let u = 1.0 - t;
        path.push((
            u * u * p0.0 + 2.0 * u * t * c.0 + t * t * p1.0,
            u * u * p0.1 + 2.0 * u * t * c.1 + t * t * p1.1,
        ));
    }
}

fn rect_of(m: Option<Msg<'_>>) -> Option<(f64, f64, f64, f64)> {
    let m = m?;
    let o = m.msg(1).unwrap_or_default();
    let s = m.msg(2)?;
    let r = (
        o.f64(1).unwrap_or(0.0),
        o.f64(2).unwrap_or(0.0),
        s.f64(1)?,
        s.f64(2)?,
    );
    (r.0.is_finite() && r.1.is_finite() && r.2.is_finite() && r.3.is_finite()).then_some(r)
}

fn image(
    m: &Msg<'_>,
    meta: &Msg<'_>,
    sheet: &mut Sheet,
    att: &HashMap<String, String>,
    member: &mut dyn FnMut(&str) -> Option<Vec<u8>>,
    book: &mut Book,
    number: u32,
) {
    let Some((x, y, w, h)) = rect_of(m.msg(2)) else {
        book.issues.add("unknown-element", number);
        return;
    };
    let Some(id) = m.str(4).or(meta.str(4)) else {
        book.issues.add("missing-attachment", number);
        return;
    };
    let name = att.get(id).cloned().unwrap_or(format!("attachments/{id}"));
    let Some(bytes) = member(&name) else {
        book.issues.add("missing-attachment", number);
        return;
    };
    sheet.images.push(Picture {
        bytes,
        x: x * K,
        y: y * K,
        w: w * K,
        h: h * K,
        rot: 0.0,
    });
}

fn rtf_text(m: &Msg<'_>, sheet: &mut Sheet, book: &mut Book, number: u32) {
    let Some(rtf) = m.bytes(6) else { return };
    let frame = rect_of(m.msg(3)).or(rect_of(m.msg(2)));
    let Some((x, y, w, _)) = frame else { return };
    let parsed = rtf::parse(rtf);
    if parsed.styled {
        book.issues.add("text-style", number);
    }
    if parsed.text.trim().is_empty() {
        return;
    }
    sheet.texts.push(TextBox {
        text: parsed.text,
        x: x * K,
        y: y * K,
        w: w * K,
        size: parsed.half_points.map(|n| f64::from(n) / 2.0 * K),
        rgba: parsed.rgba,
    });
}

/// Text of the newer builds: runs in an Apple LZ4 protobuf blob.
fn text35(m: &Msg<'_>, sheet: &mut Sheet, book: &mut Book, number: u32) {
    let transform = m.msg(20).unwrap_or_default();
    let origin = transform.msg(1).unwrap_or_default();
    let (ox, oy) = (origin.f64(1).unwrap_or(0.0), origin.f64(2).unwrap_or(0.0));
    let scale = transform
        .f64(3)
        .filter(|s| s.is_finite() && *s > 0.0)
        .unwrap_or(1.0);
    if transform.f64(2).is_some_and(|r| r.abs() > 0.01) {
        book.issues.add("text-style", number);
    }
    let content = m.msg(32).unwrap_or_default();
    let inset = content.msg(10).and_then(|i| i.f64(1)).unwrap_or(10.0);
    let width = m
        .msg(21)
        .and_then(|s| s.msg(2))
        .and_then(|s| s.f64(1))
        .filter(|w| w.is_finite())
        .or_else(|| {
            content
                .msg(2)
                .and_then(|s| s.f64(1))
                .map(|w| w + 2.0 * inset)
        })
        .unwrap_or(200.0);
    let default_style = content.msg(5).and_then(|s| s.msg(1)).unwrap_or_default();
    let blob = content.msg(1).and_then(|c| c.bytes(2));
    let Some((raw, _)) = blob.and_then(lz4::decode) else {
        book.issues.add("unknown-element", number);
        return;
    };
    let runs = Msg::parse(&raw);
    let mut text = String::new();
    let mut size = None;
    let mut rgba = None;
    let mut styles = HashSet::new();
    for run in runs.all(1).filter_map(|v| v.as_bytes().map(Msg::parse)) {
        text.push_str(run.str(1).unwrap_or_default());
        let style = run.msg(2).unwrap_or_default();
        let s = style
            .f64(40)
            .filter(|s| *s > 0.0)
            .or(default_style.f64(40))
            .unwrap_or(24.0);
        let c = rgba_of(style.msg(3).or(default_style.msg(3)));
        size.get_or_insert(s);
        rgba.get_or_insert(c);
        styles.insert((s.to_bits(), c, style.str(30).map(str::to_owned)));
    }
    if styles.len() > 1 {
        book.issues.add("text-style", number);
    }
    if text.trim().is_empty() {
        return;
    }
    sheet.texts.push(TextBox {
        text,
        x: (ox + inset) * K,
        y: (oy + inset) * K,
        w: (width - 2.0 * inset).max(20.0) * scale * K,
        size: size.map(|s| s * K * scale),
        rgba,
    });
}

mod tpl {
    //! Troy Hanson's `tpl` images, as Goodnotes writes stroke geometry.

    /// One top-level value: a number, or an array flattened to its
    /// numbers.
    #[derive(Clone, Debug, PartialEq)]
    pub enum Val {
        Num(u64),
        Arr(Vec<u64>),
    }

    pub struct Tpl {
        pub format: String,
        pub vals: Vec<Val>,
    }

    fn size_of(c: u8) -> Option<usize> {
        match c {
            b'c' => Some(1),
            b'v' | b'j' => Some(2),
            b'u' | b'i' => Some(4),
            b'U' | b'I' | b'f' => Some(8),
            _ => None,
        }
    }

    fn read_num(buf: &[u8], pos: &mut usize, size: usize) -> Option<u64> {
        let b = buf.get(*pos..*pos + size)?;
        *pos += size;
        let mut v = [0u8; 8];
        v[..size].copy_from_slice(b);
        Some(u64::from_le_bytes(v))
    }

    /// Element size of `S(...)` or a single type code.
    fn element(fmt: &[u8]) -> Option<usize> {
        if let Some(inner) = fmt.strip_prefix(b"S(").and_then(|f| f.strip_suffix(b")")) {
            inner.iter().map(|&c| size_of(c)).sum()
        } else if fmt.len() == 1 {
            size_of(fmt[0])
        } else {
            None
        }
    }

    pub fn parse(buf: &[u8]) -> Option<Tpl> {
        if buf.get(..3)? != b"tpl" || buf.get(3)? & 1 != 0 {
            return None;
        }
        let nul = buf.get(8..)?.iter().position(|&b| b == 0)? + 8;
        let format = std::str::from_utf8(&buf[8..nul]).ok()?.to_owned();
        let f = format.as_bytes();
        let mut pos = nul + 1;
        let mut vals = Vec::new();
        let mut i = 0;
        while i < f.len() {
            if f[i] == b'A' {
                // A(...) with balanced parentheses.
                let start = i + 2;
                let mut depth = 1;
                let mut j = start;
                while depth > 0 {
                    match *f.get(j)? {
                        b'(' => depth += 1,
                        b')' => depth -= 1,
                        _ => {}
                    }
                    j += 1;
                }
                let inner = &f[start..j - 1];
                let count = read_num(buf, &mut pos, 4)? as usize;
                let codes: Vec<u8> =
                    match inner.strip_prefix(b"S(").and_then(|x| x.strip_suffix(b")")) {
                        Some(s) => s.to_vec(),
                        None => inner.to_vec(),
                    };
                let elem = element(inner)?;
                if count.checked_mul(elem)? > buf.len().saturating_sub(pos) {
                    return None;
                }
                let mut out = Vec::with_capacity(count * codes.len());
                for _ in 0..count {
                    for &c in &codes {
                        out.push(read_num(buf, &mut pos, size_of(c)?)?);
                    }
                }
                vals.push(Val::Arr(out));
                i = j;
            } else {
                vals.push(Val::Num(read_num(buf, &mut pos, size_of(f[i])?)?));
                i += 1;
            }
        }
        Some(Tpl { format, vals })
    }

    #[derive(Clone, Copy, Debug, PartialEq)]
    pub enum Kind {
        Flat,
        Ribbon,
        Pencil,
    }

    /// One sub-path, in canvas units.
    #[derive(Debug)]
    pub struct Path {
        pub kind: Kind,
        /// Flat and pencil strokes: the `W` word (twice the width in pt).
        pub width: f64,
        pub points: Vec<(f64, f64)>,
        /// Ribbon strokes: the half width at each point.
        pub widths: Option<Vec<f64>>,
    }

    fn f(v: u64) -> f64 {
        f64::from(f32::from_bits(v as u32))
    }

    fn arr(t: &Tpl, i: usize) -> &[u64] {
        match t.vals.get(i) {
            Some(Val::Arr(a)) => a,
            _ => &[],
        }
    }

    fn num(t: &Tpl, i: usize) -> f64 {
        match t.vals.get(i) {
            Some(Val::Num(n)) => f(*n),
            _ => 0.0,
        }
    }

    const FLAT: &str = "vuA(v)A(S(uu))A(S(uuuu))vA(f)";
    const FLAT_SHORT: &str = "vuA(v)A(S(uu))A(S(uuuu))";
    const RIBBON: &str = "vA(v)A(u)A(u)A(v)A(v)A(u)A(u)A(u)A(u)A(v)";
    const RIBBON_W: &str = "vuA(v)A(u)A(u)A(v)A(v)A(u)A(u)A(u)A(u)A(v)";
    const PENCIL: &str = "vuA(v)A(S(uuuuu))A(S(uuuuuuuuuuu))A(S(uu))A(v)A(S(uu))A(S(uuuu))A(u)";

    /// The sub-paths of a stroke. `None` for a layout this reader does not
    /// know.
    pub fn paths(t: &Tpl) -> Option<Vec<Path>> {
        match t.format.as_str() {
            FLAT | FLAT_SHORT => Some(flat(t, Kind::Flat)),
            PENCIL => Some(flat(t, Kind::Pencil)),
            RIBBON => Some(ribbon(t, 0, false)),
            RIBBON_W => Some(ribbon(t, 1, true)),
            _ => None,
        }
    }

    /// Flat and pencil strokes: flag 0 starts a sub-path at the next start
    /// point; flag 1 adds the next segment. A flat segment is a quadratic
    /// Bezier `(control, end)`; a pencil segment holds two points of the
    /// line (after a seed word).
    fn flat(t: &Tpl, kind: Kind) -> Vec<Path> {
        let (start_len, seg_len) = if kind == Kind::Pencil {
            (5, 11)
        } else {
            (2, 4)
        };
        let width = num(t, 1);
        let flags = arr(t, 2);
        let starts = arr(t, 3);
        let segs = arr(t, 4);
        let (mut si, mut gi) = (0, 0);
        let mut out: Vec<Path> = Vec::new();
        for &flag in flags {
            match flag {
                0 => {
                    let Some(s) = starts.get(si * start_len..(si + 1) * start_len) else {
                        break;
                    };
                    si += 1;
                    out.push(Path {
                        kind,
                        width,
                        points: vec![(f(s[0]), f(s[1]))],
                        widths: None,
                    });
                }
                1 => {
                    let Some(g) = segs.get(gi * seg_len..(gi + 1) * seg_len) else {
                        break;
                    };
                    gi += 1;
                    let Some(path) = out.last_mut() else { continue };
                    let last = *path.points.last().unwrap_or(&(0.0, 0.0));
                    if kind == Kind::Pencil {
                        path.points.push((f(g[1]), f(g[2])));
                        path.points.push((f(g[6]), f(g[7])));
                    } else {
                        super::quad(
                            &mut path.points,
                            last,
                            (f(g[0]), f(g[1])),
                            (f(g[2]), f(g[3])),
                        );
                    }
                }
                _ => {}
            }
        }
        out
    }

    /// Ribbon strokes: points with a half width each. Flag 0 starts a
    /// sub-path with `(x, y, r)`, flag 1 adds two points; the marker form
    /// uses flags 4 `(x, y, r, 0)` and 5 `(x, y, r, x, y, r, 0, 0, 0.1)`.
    fn ribbon(t: &Tpl, shift: usize, swapped: bool) -> Vec<Path> {
        let flags = arr(t, 1 + shift);
        let starts = arr(t, 2 + shift);
        let panels = arr(t, 3 + shift);
        let (mut si, mut pi) = (0, 0);
        let mut out: Vec<Path> = Vec::new();
        for &flag in flags {
            let (take_s, take_p) = match flag {
                0 => (3, 0),
                1 => (0, 6),
                4 => (4, 0),
                5 => (0, 9),
                _ => continue,
            };
            if take_s > 0 {
                let Some(s) = starts.get(si..si + take_s) else {
                    break;
                };
                si += take_s;
                out.push(Path {
                    kind: Kind::Ribbon,
                    width: 0.0,
                    points: vec![(f(s[0]), f(s[1]))],
                    widths: Some(vec![f(s[2])]),
                });
            } else {
                let Some(p) = panels.get(pi..pi + take_p) else {
                    break;
                };
                pi += take_p;
                let Some(path) = out.last_mut() else { continue };
                let pts = if swapped {
                    [(f(p[0]), f(p[1]), f(p[4])), (f(p[2]), f(p[3]), f(p[5]))]
                } else {
                    [(f(p[0]), f(p[1]), f(p[2])), (f(p[3]), f(p[4]), f(p[5]))]
                };
                for (x, y, r) in pts {
                    path.points.push((x, y));
                    if let Some(w) = path.widths.as_mut() {
                        w.push(r);
                    }
                }
            }
        }
        out
    }
}

mod rtf {
    //! Just enough RTF for the text boxes Goodnotes writes (Cocoa RTF):
    //! the text, the first font size and color, and whether there is
    //! other formatting.

    pub struct Parsed {
        pub text: String,
        pub half_points: Option<u32>,
        pub rgba: Option<[u8; 4]>,
        pub styled: bool,
    }

    /// Groups whose text is not part of the document.
    const SKIP: &[&str] = &[
        "fonttbl",
        "colortbl",
        "stylesheet",
        "info",
        "expandedcolortbl",
        "listtable",
        "listoverridetable",
        "pict",
        "header",
        "footer",
    ];

    pub fn parse(rtf: &[u8]) -> Parsed {
        let mut out = Parsed {
            text: String::new(),
            half_points: None,
            rgba: None,
            styled: false,
        };
        // Entry 0 is the first one in the table ("auto" in Cocoa RTF).
        let mut colors: Vec<[u8; 4]> = Vec::new();
        let mut cur = [0u8, 0, 0, 255];
        let mut in_colortbl = false;
        // Depth at which a skipped group started.
        let mut skip_at: Option<usize> = None;
        let mut depth = 0usize;
        let mut uc = 1usize;
        let mut pending_skip = 0usize;
        let mut i = 0;
        let s = rtf;
        while i < s.len() {
            let c = s[i];
            match c {
                b'{' => {
                    depth += 1;
                    i += 1;
                    if s.get(i..i + 2) == Some(b"\\*") && skip_at.is_none() {
                        skip_at = Some(depth);
                    }
                }
                b'}' => {
                    if in_colortbl && skip_at == Some(depth) {
                        in_colortbl = false;
                    }
                    if skip_at == Some(depth) {
                        skip_at = None;
                    }
                    depth = depth.saturating_sub(1);
                    i += 1;
                }
                b'\\' => {
                    i += 1;
                    let Some(&n) = s.get(i) else { break };
                    if n.is_ascii_alphabetic() {
                        let start = i;
                        while i < s.len() && s[i].is_ascii_alphabetic() {
                            i += 1;
                        }
                        let word = std::str::from_utf8(&s[start..i]).unwrap_or("");
                        let num_start = i;
                        if i < s.len() && (s[i] == b'-' || s[i].is_ascii_digit()) {
                            i += 1;
                            while i < s.len() && s[i].is_ascii_digit() {
                                i += 1;
                            }
                        }
                        let arg: Option<i64> = std::str::from_utf8(&s[num_start..i])
                            .ok()
                            .and_then(|a| a.parse().ok());
                        if i < s.len() && s[i] == b' ' {
                            i += 1;
                        }
                        if SKIP.contains(&word) && skip_at.is_none() {
                            skip_at = Some(depth);
                            in_colortbl = word == "colortbl";
                            continue;
                        }
                        if in_colortbl {
                            match word {
                                "red" => cur[0] = arg.unwrap_or(0).clamp(0, 255) as u8,
                                "green" => cur[1] = arg.unwrap_or(0).clamp(0, 255) as u8,
                                "blue" => cur[2] = arg.unwrap_or(0).clamp(0, 255) as u8,
                                _ => {}
                            }
                            continue;
                        }
                        if skip_at.is_some() {
                            continue;
                        }
                        match word {
                            "par" | "line" => out.text.push('\n'),
                            "tab" => out.text.push('\t'),
                            "uc" => uc = arg.unwrap_or(1).max(0) as usize,
                            "u" => {
                                let v = arg.unwrap_or(0);
                                let v = if v < 0 { v + 65536 } else { v } as u32;
                                if let Some(ch) = char::from_u32(v) {
                                    out.text.push(ch);
                                }
                                pending_skip = uc;
                            }
                            "fs" => {
                                if out.half_points.is_none() {
                                    out.half_points = arg.map(|a| a.max(1) as u32);
                                } else if arg.map(|a| a.max(1) as u32) != out.half_points {
                                    out.styled = true;
                                }
                            }
                            "cf" => {
                                let c = colors.get(arg.unwrap_or(0).max(0) as usize).copied();
                                if out.rgba.is_none() {
                                    out.rgba = c;
                                } else if c != out.rgba {
                                    out.styled = true;
                                }
                            }
                            "b" | "i" | "ul" | "strike" if arg != Some(0) => out.styled = true,
                            _ => {}
                        }
                    } else if n == b'\'' {
                        let hex = s
                            .get(i + 1..i + 3)
                            .and_then(|h| std::str::from_utf8(h).ok());
                        i += 3;
                        if pending_skip > 0 {
                            pending_skip -= 1;
                            continue;
                        }
                        if skip_at.is_none()
                            && let Some(b) = hex.and_then(|h| u8::from_str_radix(h, 16).ok())
                        {
                            out.text.push(cp1252(b));
                        }
                    } else {
                        // Escaped symbol: \\ \{ \} and \~ (no-break space).
                        i += 1;
                        if skip_at.is_none() {
                            match n {
                                b'~' => out.text.push('\u{a0}'),
                                b'\n' | b'\r' => out.text.push('\n'),
                                b'\\' | b'{' | b'}' => out.text.push(n as char),
                                _ => {}
                            }
                        }
                    }
                }
                b'\r' | b'\n' => i += 1,
                b';' if in_colortbl => {
                    colors.push(cur);
                    cur = [0, 0, 0, 255];
                    i += 1;
                }
                _ => {
                    // Plain text, UTF-8 or ASCII.
                    let start = i;
                    while i < s.len() && !matches!(s[i], b'{' | b'}' | b'\\' | b'\r' | b'\n') {
                        i += 1;
                    }
                    if in_colortbl || skip_at.is_some() {
                        // Semicolons in the color table end an entry.
                        if in_colortbl {
                            for _ in s[start..i].iter().filter(|&&b| b == b';') {
                                colors.push(cur);
                                cur = [0, 0, 0, 255];
                            }
                        }
                        continue;
                    }
                    let mut chunk = &s[start..i];
                    while pending_skip > 0 && !chunk.is_empty() {
                        chunk = &chunk[1..];
                        pending_skip -= 1;
                    }
                    out.text.push_str(&String::from_utf8_lossy(chunk));
                }
            }
        }
        let trimmed = out.text.trim_end_matches('\n').to_owned();
        out.text = trimmed;
        out
    }

    fn cp1252(b: u8) -> char {
        const HIGH: [u16; 32] = [
            0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160,
            0x2039, 0x0152, 0x8D, 0x017D, 0x8F, 0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022,
            0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178,
        ];
        match b {
            0x80..=0x9F => char::from_u32(u32::from(HIGH[usize::from(b - 0x80)])).unwrap_or('?'),
            _ => char::from(b),
        }
    }

    #[cfg(test)]
    mod tests {
        use super::*;

        #[test]
        fn reads_cocoa_rtf() {
            let rtf = br"{\rtf1\ansi\ansicpg1252\cocoartf2761
{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;\red200\green10\blue20;}
{\*\expandedcolortbl;;\csgenericrgb\c78431\c3922\c7843;}
\pard\f0\fs48 \cf2 Caf\'e9 \u8364?5\
second line}";
            let p = parse(rtf);
            assert_eq!(p.text, "Caf\u{e9} \u{20ac}5\nsecond line");
            assert_eq!(p.half_points, Some(48));
            assert_eq!(p.rgba, Some([200, 10, 20, 255]));
            assert!(!p.styled);
        }

        #[test]
        fn notices_bold_text() {
            let p = parse(br"{\rtf1 plain \b bold\b0}");
            assert_eq!(p.text, "plain bold");
            assert!(p.styled);
        }
    }
}

#[cfg(test)]
pub(super) fn uuid_before(s: &str) -> Option<String> {
    uuid_minus_one(s)
}

#[cfg(test)]
mod tpl_tests {
    use super::tpl;

    #[test]
    fn damaged_tpl_never_panics() {
        let mut valid = b"tpl\0\0\0\0\0A(f)i\0".to_vec();
        valid.extend_from_slice(&[0; 32]);
        for input in crate::fuzz::inputs(&valid, 3000) {
            let _ = tpl::parse(&input);
        }
    }

    #[test]
    fn a_header_too_short_for_its_format_is_refused() {
        assert!(tpl::parse(b"tpl\0").is_none());
        assert!(tpl::parse(b"tpl\0abcd").is_none());
    }
}
