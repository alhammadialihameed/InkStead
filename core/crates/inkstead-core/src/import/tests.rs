// SPDX-License-Identifier: GPL-3.0-or-later

//! Import tests on notebooks built here, byte by byte, in the layouts
//! described in `docs/formats/goodnotes-notability.md`. Real notebooks
//! from other people cannot be part of the repository; see
//! `read_local_samples` for checking against those.

use std::io::Write;
use std::path::{Path, PathBuf};

use plist::Value;
use serde_json::Value as Json;

use super::lz4::write::stored;
use super::notability::write::{Builder, f32_bytes, i32_bytes};
use super::proto::write::{W, delimited};
use super::*;

const PDF: &[u8] = include_bytes!("../../tests/fixtures/documents/text.pdf");
const PNG: &[u8] =
    b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR\0\0\0\x01\0\0\0\x01\x08\x06\0\0\0\x1f\x15\xc4\x89";

fn zip_file(path: &Path, members: &[(&str, Vec<u8>)]) {
    let file = std::fs::File::create(path).unwrap();
    let mut zip = zip::ZipWriter::new(file);
    let opts = zip::write::SimpleFileOptions::default()
        .compression_method(zip::CompressionMethod::Deflated);
    for (name, bytes) in members {
        zip.start_file(*name, opts).unwrap();
        zip.write_all(bytes).unwrap();
    }
    zip.finish().unwrap();
}

/// A `tpl` image body.
#[derive(Default)]
struct T(Vec<u8>);

impl T {
    fn v(mut self, x: u16) -> Self {
        self.0.extend_from_slice(&x.to_le_bytes());
        self
    }
    fn f(mut self, x: f32) -> Self {
        self.0.extend_from_slice(&x.to_bits().to_le_bytes());
        self
    }
    fn vs(mut self, xs: &[u16]) -> Self {
        self.0.extend_from_slice(&(xs.len() as u32).to_le_bytes());
        for x in xs {
            self.0.extend_from_slice(&x.to_le_bytes());
        }
        self
    }
    /// An array of structs of `per` float words each (or of single words).
    fn fs(mut self, per: usize, xs: &[f32]) -> Self {
        self.0
            .extend_from_slice(&((xs.len() / per) as u32).to_le_bytes());
        for x in xs {
            self.0.extend_from_slice(&x.to_bits().to_le_bytes());
        }
        self
    }
    fn tpl(self, format: &str) -> Vec<u8> {
        let mut out = b"tpl\0".to_vec();
        let size = 8 + format.len() + 1 + self.0.len();
        out.extend_from_slice(&(size as u32).to_le_bytes());
        out.extend_from_slice(format.as_bytes());
        out.push(0);
        out.extend(self.0);
        stored(&out)
    }
}

const FLAT: &str = "vuA(v)A(S(uu))A(S(uuuu))vA(f)";
const RIBBON: &str = "vA(v)A(u)A(u)A(v)A(v)A(u)A(u)A(u)A(u)A(v)";

/// A ball pen line from (x0, y) to (x1, y), in canvas units.
fn flat_line(w: f32, x0: f32, x1: f32, y: f32) -> Vec<u8> {
    let mid = (x0 + x1) / 2.0;
    T::default()
        .v(2)
        .f(w)
        .vs(&[0, 1])
        .fs(2, &[x0, y])
        .fs(4, &[mid, y, x1, y])
        .v(1)
        .fs(1, &[])
        .tpl(FLAT)
}

fn ribbon(points: &[[f32; 3]; 3]) -> Vec<u8> {
    let [a, b, c] = points;
    let mut t = T::default()
        .v(2)
        .vs(&[0, 1])
        .fs(1, a)
        .fs(1, &[b[0], b[1], b[2], c[0], c[1], c[2]]);
    for _ in 0..2 {
        t = t.vs(&[]);
    }
    for _ in 0..4 {
        t = t.fs(1, &[]);
    }
    t.vs(&[]).tpl(RIBBON)
}

fn rgba(r: f32, g: f32, b: f32, a: f32) -> W {
    // Components that are 0 are left out, as Goodnotes writes them.
    let mut w = W::default();
    for (n, v) in [(1, r), (2, g), (3, b), (4, a)] {
        if v != 0.0 {
            w = w.float(n, v);
        }
    }
    w
}

fn rect(x: f32, y: f32, w: f32, h: f32) -> W {
    W::default()
        .msg(1, W::default().float(1, x).float(2, y))
        .msg(2, W::default().float(1, w).float(2, h))
}

fn element(id: &str, content: W) -> [Vec<u8>; 2] {
    [W::default().str(1, id).uint(16, 25).0, content.0]
}

/// A thin filled rectangle per ruling line, as the papers Goodnotes ships.
fn lined_paper(w: f64, h: f64) -> Vec<u8> {
    let mut content = format!("1 1 1 scn 0 0 m {w} 0 l {w} {h} l 0 {h} l h f\n");
    let mut y = 40.0;
    while y < h {
        content += &format!("0 {y} m {w} {y} l {w} {} l 0 {} l h f\n", y + 0.5, y + 0.5);
        y += 16.0;
    }
    format!(
        "%PDF-1.4\n4 0 obj << /Length {} >>\nstream\n{content}\nendstream\nendobj\n",
        content.len()
    )
    .into_bytes()
}

const PAPER_NAME: &str = "9FE8F365-9A08-4FDC-9F2B-3B3E3A6F0C11_standard_1_2 - White";

/// Notes layer N of page P is P + 1.
const PAGE_1: &str = "AAAAAAAA-0000-0000-0000-00000000000F";
const NOTES_1: &str = "AAAAAAAA-0000-0000-0000-000000000010";
const PAGE_2: &str = "BBBBBBBB-0000-0000-0000-000000000001";
const NOTES_2: &str = "BBBBBBBB-0000-0000-0000-000000000002";

fn event(entity: &str, kind: u32, body: W) -> Vec<u8> {
    W::default().str(1, entity).msg(kind, body).0
}

fn template(id: &str, attachment: &str, pdf_page: u64, size: (f32, f32), name: &str) -> Vec<u8> {
    event(
        id,
        2,
        W::default()
            .str(2, id)
            .str(4, attachment)
            .uint(5, pdf_page)
            .msg(8, W::default().float(1, size.0).float(2, size.1))
            .str(9, name),
    )
}

fn page(id: &str, template: &str, key: &str) -> Vec<u8> {
    event(
        id,
        54,
        W::default()
            .str(2, id)
            .msg(3, W::default().str(1, template))
            .msg(4, W::default().str(1, key)),
    )
}

/// A two-page notebook on lined paper: strokes of every kind, a picture,
/// a text box, a shape and an erased element. The pages are listed in
/// the wrong order in `index.notes.pb`, as newer files do.
pub(crate) fn goodnotes_paper(path: &Path) {
    // A4 in canvas units (pt x 11/6).
    let a4 = (1091.347f32, 1543.465f32);
    let paper = lined_paper(595.28, 841.89);
    let events = delimited(&[
        event("D", 30, W::default().msg(2, W::default().str(1, "Biology"))),
        template("T1", "PAPER", 1, a4, PAPER_NAME),
        page(PAGE_1, "T1", "Am"),
        page(PAGE_2, "T1", "Bm"),
    ]);
    let page1: Vec<Vec<u8>> = [
        element(
            "S1",
            W::default().msg(
                7,
                W::default()
                    .str(1, "S1")
                    .bytes(2, &flat_line(4.0, 110.0, 220.0, 330.0))
                    .msg(4, rgba(1.0, 0.0, 0.0, 1.0))
                    .msg(6, W::default().float(1, 11.0).float(2, 0.0)),
            ),
        ),
        element(
            "S2",
            W::default().msg(
                7,
                W::default()
                    .str(1, "S2")
                    .bytes(2, &ribbon(&[[110.0, 440.0, 1.0], [165.0, 440.0, 2.0], [220.0, 440.0, 3.0]]))
                    .uint(3, 1)
                    .msg(4, rgba(0.0, 0.0, 0.0, 1.0)),
            ),
        ),
        element(
            "S3",
            W::default().msg(
                7,
                W::default()
                    .str(1, "S3")
                    .bytes(2, &flat_line(24.0, 110.0, 550.0, 550.0))
                    .msg(4, rgba(1.0, 1.0, 0.0, 0.5))
                    .uint(5, 1),
            ),
        ),
        element("IMG", W::default().msg(1, W::default().msg(2, rect(110.0, 660.0, 220.0, 110.0)).str(4, "PIC"))),
        element(
            "TXT",
            W::default().msg(
                8,
                W::default()
                    .msg(2, rect(100.0, 770.0, 400.0, 60.0))
                    .msg(3, rect(110.0, 780.0, 380.0, 40.0))
                    .bytes(
                        6,
                        br"{\rtf1\ansi{\fonttbl\f0 Helvetica;}{\colortbl;\red255\green255\blue255;\red0\green0\blue200;}\f0\fs44\cf2 Cell *walls*\par}",
                    ),
            ),
        ),
        element(
            "SHAPE",
            W::default().msg(
                7,
                W::default()
                    .str(1, "SHAPE")
                    .bytes(2, &T::default().v(2).f(0.0).vs(&[]).fs(2, &[]).fs(4, &[]).v(1).fs(1, &[]).tpl(FLAT))
                    .msg(4, rgba(0.0, 0.5, 0.0, 1.0))
                    .msg(9, W::default().msg(3, rect(550.0, 990.0, 220.0, 110.0)).float(15, 4.0)),
            ),
        ),
        [
            W::default().str(1, "GONE").uint(3, 1).0,
            W::default()
                .msg(7, W::default().bytes(2, &flat_line(4.0, 0.0, 10.0, 10.0)))
                .0,
        ],
    ]
    .into_iter()
    .flatten()
    .collect();
    let page2: Vec<Vec<u8>> = element(
        "S4",
        W::default().msg(
            7,
            W::default()
                .bytes(2, &flat_line(2.0, 110.0, 330.0, 110.0))
                .msg(4, rgba(0.0, 0.0, 1.0, 1.0)),
        ),
    )
    .into_iter()
    .collect();
    zip_file(
        path,
        &[
            ("schema.pb", W::default().uint(1, 25).0),
            (
                "index.notes.pb",
                delimited(&[
                    W::default()
                        .str(1, NOTES_2)
                        .str(2, &format!("notes/{NOTES_2}"))
                        .0,
                    W::default()
                        .str(1, NOTES_1)
                        .str(2, &format!("notes/{NOTES_1}"))
                        .0,
                ]),
            ),
            (
                "index.attachments.pb",
                delimited(&[
                    W::default().str(1, "PAPER").str(2, "attachments/PAPER").0,
                    W::default().str(1, "PIC").str(2, "attachments/PIC").0,
                ]),
            ),
            ("index.events.pb", events),
            ("attachments/PAPER", paper),
            ("attachments/PIC", PNG.to_vec()),
            (&format!("notes/{NOTES_1}"), delimited(&page1)),
            (&format!("notes/{NOTES_2}"), delimited(&page2)),
        ],
    );
}

/// One page written on page 1 of an imported PDF.
fn goodnotes_pdf(path: &Path) {
    let letter = (612.0f32 * 11.0 / 6.0, 792.0f32 * 11.0 / 6.0);
    let events = delimited(&[
        event("A", 6, W::default().str(1, "DOC").str(2, "STORE")),
        template(
            "T1",
            "DOC",
            1,
            letter,
            "4F8B6F7A-1D22-4D2B-8E5D-0C1A2B3C4D5E",
        ),
        page(PAGE_1, "T1", "Am"),
    ]);
    let ink: Vec<Vec<u8>> = element(
        "S1",
        W::default().msg(
            7,
            W::default().bytes(2, &flat_line(4.0, 110.0, 220.0, 110.0)),
        ),
    )
    .into_iter()
    .collect();
    zip_file(
        path,
        &[
            ("schema.pb", W::default().uint(1, 24).0),
            (
                "index.notes.pb",
                delimited(&[W::default()
                    .str(1, NOTES_1)
                    .str(2, &format!("notes/{NOTES_1}"))
                    .0]),
            ),
            ("index.attachments.pb", Vec::new()),
            ("index.events.pb", events),
            ("attachments/STORE", PDF.to_vec()),
            (&format!("notes/{NOTES_1}"), delimited(&ink)),
        ],
    );
}

/// (tool, color, width, points as x and y in pt and pressure).
type Written = (String, String, f64, Vec<(f64, f64, i64)>);

/// Every stroke of an `.inkj` page.
fn strokes(inkj: &Path) -> Vec<Written> {
    let page: Json = serde_json::from_slice(&std::fs::read(inkj).unwrap()).unwrap();
    page["strokes"]
        .as_array()
        .unwrap()
        .iter()
        .map(|s| {
            let pts: Vec<i64> = s["pts"]
                .as_array()
                .unwrap()
                .iter()
                .map(|v| v.as_i64().unwrap())
                .collect();
            let n = s["layout"].as_array().unwrap().len();
            let mut abs = vec![0i64; n];
            let points = pts
                .chunks(n)
                .map(|c| {
                    for (a, d) in abs.iter_mut().zip(c) {
                        *a += d;
                    }
                    (abs[0] as f64 / 100.0, abs[1] as f64 / 100.0, abs[2])
                })
                .collect();
            (
                s["tool"].as_str().unwrap().to_owned(),
                s["color"].as_str().unwrap().to_owned(),
                s["width"].as_f64().unwrap(),
                points,
            )
        })
        .collect()
}

fn objects(inkj: &Path) -> Vec<Json> {
    let page: Json = serde_json::from_slice(&std::fs::read(inkj).unwrap()).unwrap();
    page["objects"].as_array().unwrap().clone()
}

fn page_files(lib_root: &Path, item: &str) -> Vec<(PathBuf, Json)> {
    let dir = lib_root.join(item);
    let book: Json =
        serde_json::from_slice(&std::fs::read(dir.join("book.json")).unwrap()).unwrap();
    book["pages"]
        .as_array()
        .unwrap()
        .iter()
        .map(|p| {
            (
                dir.join(format!("{}.inkj", p["id"].as_str().unwrap())),
                p.clone(),
            )
        })
        .collect()
}

fn near(a: f64, b: f64) -> bool {
    (a - b).abs() < 0.02
}

#[test]
fn goodnotes_paper_pages_become_a_notebook_with_vector_ink() {
    let dir = tempfile::tempdir().unwrap();
    let src = dir.path().join("Biology.goodnotes");
    goodnotes_paper(&src);
    let root = dir.path().join("lib");
    let lib = Library::open(&root).unwrap();
    let r = lib.import_notebook(&src.to_string_lossy(), "").unwrap();

    assert_eq!(r.format, "goodnotes");
    assert_eq!(r.title, "Biology");
    assert_eq!(r.items.len(), 1);
    assert_eq!(r.items[0].path, "Biology.ink");
    assert_eq!((r.pages, r.strokes, r.images, r.texts), (2, 5, 1, 1));
    let codes: Vec<(&str, u32, Vec<u32>)> = r
        .issues
        .iter()
        .map(|i| (i.code.as_str(), i.count, i.pages.clone()))
        .collect();
    assert_eq!(codes, vec![("shape-as-ink", 1, vec![1])]);

    let pages = page_files(&root, "Biology.ink");
    assert_eq!(pages.len(), 2);
    // Page order comes from the events, not from index.notes.pb.
    let (p1, entry) = &pages[0];
    assert_eq!(entry["size"], "A4");
    assert_eq!(entry["template"], "lined");

    let s = strokes(p1);
    // Ball pen: canvas (110 + 11 offset, 330) x 6/11, width W / 2.
    let (tool, color, width, pts) = &s[0];
    assert_eq!((tool.as_str(), color.as_str()), ("ballpoint", "#FF0000FF"));
    assert!(near(*width, 2.0));
    assert!(near(pts[0].0, 66.0) && near(pts[0].1, 180.0));
    assert!(near(pts.last().unwrap().0, 126.0));
    assert!(pts.iter().all(|p| p.2 == 500));
    // Fountain pen: per-point widths as pressure around the mean width.
    let (tool, _, width, pts) = &s[1];
    assert_eq!(tool, "fountain");
    assert!(near(*width, 2.0 * 2.0 * 6.0 / 11.0));
    assert_eq!(pts.len(), 3);
    assert!(pts[0].2 < pts[1].2 && pts[1].2 < pts[2].2);
    assert!(near(pts[2].0, 120.0) && near(pts[2].1, 240.0));
    // Highlighter keeps its alpha.
    assert_eq!(
        (s[2].0.as_str(), s[2].1.as_str()),
        ("highlighter", "#FFFF0080")
    );
    // The rectangle shape as a closed line around it.
    let (tool, color, width, pts) = &s[3];
    assert_eq!((tool.as_str(), color.as_str()), ("ballpoint", "#008000FF"));
    assert!(near(*width, 2.0));
    assert_eq!(pts.len(), 5);
    assert!(near(pts[0].0, 240.0) && near(pts[0].1, 510.0));

    let objs = objects(p1);
    let image = objs.iter().find(|o| o["type"] == "image").unwrap();
    assert!(near(image["x"].as_f64().unwrap(), 60.0));
    assert!(near(image["w"].as_f64().unwrap(), 120.0));
    let src_path = root
        .join("Biology.ink")
        .join(image["src"].as_str().unwrap());
    assert_eq!(std::fs::read(src_path).unwrap(), PNG);
    let text = objs.iter().find(|o| o["type"] == "text").unwrap();
    assert_eq!(text["md"], "Cell \\*walls\\*");
    assert!(near(text["style"]["size"].as_f64().unwrap(), 12.0));
    assert_eq!(text["style"]["color"], "#0000C8FF");

    let s2 = strokes(&pages[1].0);
    assert_eq!(s2.len(), 1);
    assert_eq!(s2[0].1, "#0000FFFF");
}

#[test]
fn goodnotes_pages_on_a_pdf_become_that_pdf_with_ink() {
    let dir = tempfile::tempdir().unwrap();
    let src = dir.path().join("Reading.goodnotes");
    goodnotes_pdf(&src);
    let root = dir.path().join("lib");
    let lib = Library::open(&root).unwrap();
    let r = lib.import_notebook(&src.to_string_lossy(), "").unwrap();
    assert_eq!(r.items.len(), 1);
    assert_eq!(r.items[0].path, "Reading.pdf");
    assert_eq!(std::fs::read(root.join("Reading.pdf")).unwrap(), PDF);
    assert!(r.issues.is_empty(), "{:?}", r.issues);
    let pages = page_files(&root, "Reading.pdf.ink");
    assert_eq!(pages.len(), 1);
    assert_eq!(pages[0].1["pdf-page"], 1);
    let s = strokes(&pages[0].0);
    assert_eq!(s.len(), 1);
    // Goodnotes declares Letter. PDFium can see that text.pdf is A4,
    // so the importer scales each axis to fit the actual page.
    let (x, y) = if crate::pdf::pdf_engine_available() {
        (60.0 * 595.28 / 612.0, 60.0 * 841.89 / 792.0)
    } else {
        (60.0, 60.0)
    };
    assert!(near(s[0].3[0].0, x) && near(s[0].3[0].1, y));
}

#[test]
fn a_file_that_cannot_be_read_writes_nothing() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path().join("lib");
    let lib = Library::open(&root).unwrap();
    let bad = dir.path().join("Broken.goodnotes");
    std::fs::write(&bad, b"not a zip").unwrap();
    assert!(lib.import_notebook(&bad.to_string_lossy(), "").is_err());
    let empty = dir.path().join("Empty.note");
    zip_file(&empty, &[("readme.txt", b"hello".to_vec())]);
    assert!(lib.import_notebook(&empty.to_string_lossy(), "").is_err());
    let other = dir.path().join("notes.txt");
    std::fs::write(&other, b"x").unwrap();
    assert!(matches!(
        lib.import_notebook(&other.to_string_lossy(), ""),
        Err(Error::InvalidArgument(_))
    ));
    let names: Vec<String> = std::fs::read_dir(&root)
        .unwrap()
        .filter_map(|e| e.ok())
        .map(|e| e.file_name().to_string_lossy().into_owned())
        .filter(|n| !n.starts_with('.'))
        .collect();
    assert!(names.is_empty(), "{names:?}");
}

#[test]
fn file_names_pick_the_reader() {
    assert_eq!(
        NotebookFormat::of_name("A.GoodNotes"),
        Some(NotebookFormat::Goodnotes)
    );
    assert_eq!(
        NotebookFormat::of_name("b.note"),
        Some(NotebookFormat::Notability)
    );
    assert!(!is_notebook_file("c.notes"));
    assert_eq!(goodnotes::uuid_before(NOTES_1).as_deref(), Some(PAGE_1));
    assert_eq!(
        goodnotes::uuid_before("abcdef00-0000-0000-0000-000000000000").as_deref(),
        Some("abcdeeff-ffff-ffff-ffff-ffffffffffff")
    );
}

/// A Notability note: page 1 plain, page 2 on a PDF, a pen stroke whose
/// width changes, a highlighter stroke on page 2, a picture and a text
/// box.
fn notability_note(path: &Path) {
    notability_note_with(path, "{300, 200}");
}

/// The test note with its picture at `origin`.
fn notability_note_with(path: &Path, origin: &str) {
    let mut b = Builder::new();
    let pen: Vec<f32> = vec![100.0, 100.0, 130.0, 90.0, 170.0, 110.0, 200.0, 100.0];
    let marker: Vec<f32> = vec![100.0, 900.0, 300.0, 900.0];
    // A dot (one point) and a straight piece: n = 1 + 3k.
    let marker = [&marker[..2], &[150.0, 900.0, 250.0, 900.0], &marker[2..]].concat();
    let points = [pen, marker].concat();
    let hash = b.dict(vec![
        ("curvespoints", f32_bytes(&points)),
        ("curvesnumpoints", i32_bytes(&[4, 4])),
        ("curveswidth", f32_bytes(&[2.0, 12.0])),
        (
            "curvescolors",
            Value::Data(vec![0x20, 0x40, 0x80, 0xFF, 0xFF, 0xF0, 0x00, 0x6B]),
        ),
        ("curvesfractionalwidths", f32_bytes(&[0.5, 1.5, 1.0, 1.0])),
        ("curvesstyles", Value::Data(vec![3, 4])),
    ]);
    let overlay = b.dict(vec![("SpatialHash", hash)]);
    let reflow = b.dict(vec![("pageWidthInDocumentCoordsKey", Value::Real(612.0))]);
    let plain = b.dict(vec![(
        "kPageLayoutPDFPageNumberKey",
        Value::Integer(0x7fff_ffff.into()),
    )]);
    let file = b.add(Value::String("1A2B.pdf".into()));
    let on_pdf = b.dict(vec![
        ("kPageLayoutPDFPageNumberKey", Value::Integer(1.into())),
        ("kPageLayoutPDFFileNameKey", file),
    ]);
    let layout = b.array(vec![plain, on_pdf]);
    let image_class = b.dict(vec![(
        "$classname",
        Value::String("ImageMediaObject".into()),
    )]);
    let rel = b.dict(vec![(
        "relativePath",
        Value::String("Images/Image .png".into()),
    )]);
    let bg = b.dict(vec![("kImageObjectSnapshotKey", rel)]);
    let figure = b.dict(vec![("FigureBackgroundObjectKey", bg)]);
    let image = b.dict(vec![
        ("$class", image_class),
        ("documentOrigin", Value::String(origin.into())),
        ("unscaledContentSize", Value::String("{120, 80}".into())),
        ("figure", figure),
    ]);
    let text_class = b.dict(vec![(
        "$classname",
        Value::String("TextBlockMediaObject".into()),
    )]);
    let attributed = b.dict(vec![(
        "stringKey",
        Value::String("Lab 3: titration".into()),
    )]);
    let store = b.dict(vec![("attributedString", attributed)]);
    let text = b.dict(vec![
        ("$class", text_class),
        ("documentOrigin", Value::String("{50, 400}".into())),
        ("unscaledContentSize", Value::String("{300, 40}".into())),
        ("textStore", store),
    ]);
    let media = b.array(vec![image, text]);
    let rich = b.dict(vec![
        ("Handwriting Overlay", overlay),
        ("reflowState", reflow),
        ("pageLayoutArray", layout),
        ("mediaObjects", media),
    ]);
    let root = b.dict(vec![("richText", rich)]);
    let session = b.finish(root);

    let mut m = Builder::new();
    let meta_root = m.dict(vec![("noteName", Value::String("Chemistry".into()))]);
    let metadata = m.finish(meta_root);

    zip_file(
        path,
        &[
            ("Chem/Session.plist", session),
            ("Chem/metadata.plist", metadata),
            ("Chem/Images/Image .png", PNG.to_vec()),
            ("Chem/PDFs/1A2B.pdf", PDF.to_vec()),
            ("Chem/Recordings/Recording 1.m4a", b"....ftypM4A ".to_vec()),
        ],
    );
}

/// A curve with no points (a count of 0 or below in `curvesnumpoints`) was read at its first
/// anchor and panicked; it is skipped and the curves after it come through.
#[test]
fn a_notability_curve_of_no_points_is_skipped() {
    for empty in [0, -7] {
        let dir = tempfile::tempdir().unwrap();
        let src = dir.path().join("empty.note");
        let mut b = Builder::new();
        let pen: Vec<f32> = vec![100.0, 100.0, 130.0, 90.0, 170.0, 110.0, 200.0, 100.0];
        let hash = b.dict(vec![
            ("curvespoints", f32_bytes(&pen)),
            ("curvesnumpoints", i32_bytes(&[empty, 4])),
            ("curveswidth", f32_bytes(&[2.0, 2.0])),
            (
                "curvescolors",
                Value::Data(vec![0, 0, 0, 0xFF, 0x20, 0x40, 0x80, 0xFF]),
            ),
            ("curvesstyles", Value::Data(vec![3, 3])),
        ]);
        let overlay = b.dict(vec![("SpatialHash", hash)]);
        let reflow = b.dict(vec![("pageWidthInDocumentCoordsKey", Value::Real(612.0))]);
        let rich = b.dict(vec![
            ("Handwriting Overlay", overlay),
            ("reflowState", reflow),
        ]);
        let root = b.dict(vec![("richText", rich)]);
        let session = b.finish(root);
        let mut m = Builder::new();
        let meta_root = m.dict(vec![("noteName", Value::String("Empty".into()))]);
        let metadata = m.finish(meta_root);
        zip_file(
            &src,
            &[
                ("Empty/Session.plist", session),
                ("Empty/metadata.plist", metadata),
            ],
        );
        let book = read(&src, NotebookFormat::Notability).unwrap();
        let strokes: Vec<_> = book.pages.iter().flat_map(|p| p.strokes.iter()).collect();
        assert_eq!(strokes.len(), 1, "{empty}: the pen stroke after it is kept");
        assert_eq!(strokes[0].rgba, [0x20, 0x40, 0x80, 0xFF]);
    }
}

#[test]
fn a_notability_picture_far_below_ends_the_pages() {
    for origin in ["{300, 1e999}", "{300, 3e38}", "{300, nan}"] {
        let dir = tempfile::tempdir().unwrap();
        let src = dir.path().join("far.note");
        notability_note_with(&src, origin);
        let (tx, rx) = std::sync::mpsc::channel();
        std::thread::spawn(move || {
            let _ = tx.send(read(&src, NotebookFormat::Notability).map(|b| b.pages.len()));
        });
        let pages = rx
            .recv_timeout(std::time::Duration::from_secs(10))
            .unwrap_or_else(|_| panic!("{origin}: the pages never end"));
        assert!(pages.is_ok_and(|n| n <= 5000), "{origin}");
    }
}

#[test]
fn notability_note_is_split_into_its_pages() {
    let dir = tempfile::tempdir().unwrap();
    let src = dir.path().join("chem.note");
    notability_note(&src);
    let book = read(&src, NotebookFormat::Notability).unwrap();
    assert_eq!(book.title, "Chemistry");
    assert_eq!(book.pages.len(), 2);
    let left = 612.0 * 20.0 / 768.0;

    let p1 = &book.pages[0];
    assert!(near(p1.width, 612.0) && near(p1.height, 803.25));
    assert_eq!(p1.strokes.len(), 1);
    let pen = &p1.strokes[0];
    assert_eq!(pen.tool, crate::ink::Tool::Fountain);
    assert_eq!(pen.rgba, [0x20, 0x40, 0x80, 0xFF]);
    assert!(near(pen.points[0].x, 100.0 + left) && near(pen.points[0].y, 100.0));
    let last = pen.points.last().unwrap();
    assert!(near(last.x, 200.0 + left) && near(last.y, 100.0));
    // Width 0.5x at the start, 1.5x at the end, as fountain pressure.
    assert!(near(pen.points[0].pressure.unwrap(), (0.5 - 0.4) / 1.2));
    assert!(near(last.pressure.unwrap(), (1.5 - 0.4) / 1.2));
    assert_eq!(p1.images.len(), 1);
    assert!(near(p1.images[0].x, 300.0 + left) && near(p1.images[0].w, 120.0));
    assert_eq!(p1.texts[0].text, "Lab 3: titration");

    // The PDF page, scaled from the page width to its own size.
    let p2 = &book.pages[1];
    assert!(matches!(
        &p2.background,
        model::Background::Pdf { page: 0, .. }
    ));
    let (pw, ph) = notability::media_box(PDF).unwrap();
    assert!(near(p2.width, pw));
    assert!(near(p2.height, (ph * 612.0 / pw).ceil() * pw / 612.0));
    let marker = &p2.strokes[0];
    assert_eq!(marker.tool, crate::ink::Tool::Highlighter);
    assert_eq!(marker.rgba[3], 0x6B);
    assert!(near(marker.points[0].y, (900.0 - 803.25) * pw / 612.0));
    assert!(marker.points.iter().all(|d| d.pressure.is_none()));
    assert_eq!(book.issues.0.get("audio").map(|e| e.0), Some(1));

    // Written: the plain page as a notebook, the PDF page as the PDF.
    let root = dir.path().join("lib");
    let lib = Library::open(&root).unwrap();
    let r = lib.import_notebook(&src.to_string_lossy(), "").unwrap();
    let paths: Vec<&str> = r.items.iter().map(|i| i.path.as_str()).collect();
    assert_eq!(paths, vec!["Chemistry.ink", "Chemistry.pdf"]);
    assert_eq!(
        r.issues
            .iter()
            .find(|i| i.code == "pdf-split")
            .map(|i| i.pages.clone()),
        Some(vec![2])
    );
    let ink = page_files(&root, "Chemistry.pdf.ink");
    assert_eq!(strokes(&ink[0].0)[0].0, "highlighter");
}

/// Reads every `.goodnotes` and `.note` file in the folder named by
/// `INKSTEAD_IMPORT_SAMPLES` and prints what was found; with
/// `INKSTEAD_IMPORT_OUT` set, also imports them into the library there.
/// For checking the readers against real notebooks that cannot be part of
/// the repository: `cargo test -p inkstead-core read_local_samples --
/// --ignored --nocapture`.
#[test]
#[ignore = "local samples: needs INKSTEAD_IMPORT_SAMPLES (files not in the repository)"]
fn read_local_samples() {
    let Ok(dir) = std::env::var("INKSTEAD_IMPORT_SAMPLES") else {
        return;
    };
    let mut files: Vec<_> = std::fs::read_dir(&dir)
        .unwrap()
        .filter_map(|e| e.ok().map(|e| e.path()))
        .collect();
    files.sort();
    for path in files {
        let name = path.file_name().unwrap().to_string_lossy().into_owned();
        let Some(format) = NotebookFormat::of_name(&name) else {
            continue;
        };
        match read(&path, format) {
            Ok(book) => {
                println!(
                    "{name}: {:?}, {} pages, {} pdfs, issues {:?}",
                    book.title,
                    book.pages.len(),
                    book.pdfs.len(),
                    book.issues.0
                );
                for (i, p) in book.pages.iter().enumerate() {
                    let bg = match &p.background {
                        model::Background::Pdf { key, page } => format!("pdf {key} p{page}"),
                        model::Background::Template(t) => (*t).to_owned(),
                        model::Background::Image { .. } => "image".to_owned(),
                    };
                    let pts: usize = p.strokes.iter().map(|s| s.points.len()).sum();
                    println!(
                        "  {}: {:.1}x{:.1} {bg} strokes {} ({pts} pts) images {} texts {}",
                        i + 1,
                        p.width,
                        p.height,
                        p.strokes.len(),
                        p.images.len(),
                        p.texts.len()
                    );
                }
            }
            Err(e) => println!("{name}: ERROR {e}"),
        }
        if let Ok(out) = std::env::var("INKSTEAD_IMPORT_OUT") {
            let lib = Library::open(&out).unwrap();
            let r = lib.import_notebook(&path.to_string_lossy(), "").unwrap();
            println!(
                "  -> {:?}",
                r.items.iter().map(|i| &i.path).collect::<Vec<_>>()
            );
        }
    }
}

/// Writes `Demo.goodnotes` and `Demo.note` into the folder named by
/// `INKSTEAD_IMPORT_DEMO`: notebooks drawn here, for trying the import in
/// the apps without anyone else's files. `cargo test -p inkstead-core
/// write_demo_notebooks -- --ignored`.
#[test]
#[ignore = "a tool, not a check: writes the demo notebooks to INKSTEAD_IMPORT_DEMO"]
fn write_demo_notebooks() {
    let Ok(dir) = std::env::var("INKSTEAD_IMPORT_DEMO") else {
        return;
    };
    let dir = PathBuf::from(dir);
    std::fs::create_dir_all(&dir).unwrap();
    demo::goodnotes(&dir.join("Demo.goodnotes"));
    demo::notability(&dir.join("Demo.note"));
}

mod demo {
    //! Handwriting-like loops, a diagram, a highlight, typed text and a
    //! picture, in both formats.

    use std::f32::consts::{PI, TAU};
    use std::io::Write as _;
    use std::path::Path;

    use plist::Value;

    use super::*;

    /// A line of cursive-looking loops: words of loops along a baseline,
    /// with a width that follows the speed, in pt.
    fn writing(x0: f32, y: f32, words: &[usize], seed: u32) -> Vec<Vec<(f32, f32, f32)>> {
        let mut out = Vec::new();
        let mut x = x0;
        for (n, &letters) in words.iter().enumerate() {
            let mut word = Vec::new();
            let steps = letters * 12;
            for i in 0..=steps {
                let t = i as f32 / 12.0 * TAU;
                let wobble = ((seed as f32 + n as f32 * 1.7 + t * 0.21).sin()) * 0.25;
                let px = x + t * 1.7 - 3.6 * t.sin();
                let py = y - 5.5 * (1.0 - t.cos()) * (1.0 + wobble);
                let speed = (1.7 - 3.6 * t.cos()).abs();
                word.push((px, py, 0.6 + 0.3 * (1.0 - (speed / 5.3).min(1.0))));
            }
            x += letters as f32 * TAU * 1.7 + 12.0;
            out.push(word);
        }
        out
    }

    fn ellipse(cx: f32, cy: f32, a: f32, b: f32) -> Vec<(f32, f32)> {
        (0..=48)
            .map(|i| {
                let t = i as f32 / 48.0 * TAU;
                (cx + a * t.cos(), cy + b * t.sin())
            })
            .collect()
    }

    fn arrow(x0: f32, y0: f32, x1: f32, y1: f32) -> Vec<Vec<(f32, f32)>> {
        let a = (y1 - y0).atan2(x1 - x0);
        let head = |d: f32| (x1 - 8.0 * (a + d).cos(), y1 - 8.0 * (a + d).sin());
        vec![
            vec![(x0, y0), (x1, y1)],
            vec![head(PI / 7.0), (x1, y1), head(-PI / 7.0)],
        ]
    }

    /// A small PNG: a soft green cell with a dark nucleus.
    fn picture() -> Vec<u8> {
        let (w, h) = (120u32, 90u32);
        let mut raw = Vec::new();
        for y in 0..h {
            raw.push(0);
            for x in 0..w {
                let (dx, dy) = ((x as f32 - 60.0) / 52.0, (y as f32 - 45.0) / 38.0);
                let r = (dx * dx + dy * dy).sqrt();
                let (nx, ny) = ((x as f32 - 70.0) / 14.0, (y as f32 - 40.0) / 12.0);
                let px = if nx * nx + ny * ny < 1.0 {
                    [90, 60, 140, 255]
                } else if r < 1.0 {
                    [(150.0 + 60.0 * r) as u8, 210, (150.0 + 40.0 * r) as u8, 255]
                } else {
                    [235, 240, 245, 255]
                };
                raw.extend_from_slice(&px);
            }
        }
        let mut z = flate2::write::ZlibEncoder::new(Vec::new(), flate2::Compression::default());
        z.write_all(&raw).unwrap();
        let idat = z.finish().unwrap();
        let mut ihdr = Vec::new();
        ihdr.extend_from_slice(&w.to_be_bytes());
        ihdr.extend_from_slice(&h.to_be_bytes());
        ihdr.extend_from_slice(&[8, 6, 0, 0, 0]);
        let mut out = b"\x89PNG\r\n\x1a\n".to_vec();
        for (kind, data) in [(&b"IHDR"[..], ihdr), (b"IDAT", idat), (b"IEND", Vec::new())] {
            out.extend_from_slice(&(data.len() as u32).to_be_bytes());
            let mut chunk = kind.to_vec();
            chunk.extend_from_slice(&data);
            out.extend_from_slice(&chunk);
            out.extend_from_slice(&crc32(&chunk).to_be_bytes());
        }
        out
    }

    fn crc32(data: &[u8]) -> u32 {
        let mut c = 0xFFFF_FFFFu32;
        for &b in data {
            c ^= u32::from(b);
            for _ in 0..8 {
                c = if c & 1 != 0 {
                    0xEDB8_8320 ^ (c >> 1)
                } else {
                    c >> 1
                };
            }
        }
        !c
    }

    // --- Goodnotes ---

    /// pt to canvas units.
    const C: f32 = 11.0 / 6.0;

    fn gn_flat(w_pt: f32, pts: &[(f32, f32)]) -> Vec<u8> {
        let mut flags = vec![0u16];
        let mut segs = Vec::new();
        for pair in pts.windows(2) {
            let (a, b) = (pair[0], pair[1]);
            flags.push(1);
            segs.extend([
                (a.0 + b.0) / 2.0 * C,
                (a.1 + b.1) / 2.0 * C,
                b.0 * C,
                b.1 * C,
            ]);
        }
        T::default()
            .v(2)
            .f(w_pt * 2.0)
            .vs(&flags)
            .fs(2, &[pts[0].0 * C, pts[0].1 * C])
            .fs(4, &segs)
            .v(1)
            .fs(1, &[])
            .tpl(FLAT)
    }

    fn gn_ribbon(pts: &[(f32, f32, f32)]) -> Vec<u8> {
        let mut flags = vec![0u16];
        let mut panels = Vec::new();
        for pair in pts[1..].chunks_exact(2) {
            flags.push(1);
            for p in pair {
                panels.extend([p.0 * C, p.1 * C, p.2 * C]);
            }
        }
        let p0 = pts[0];
        let mut t = T::default()
            .v(2)
            .vs(&flags)
            .fs(1, &[p0.0 * C, p0.1 * C, p0.2 * C])
            .fs(1, &panels);
        for _ in 0..2 {
            t = t.vs(&[]);
        }
        for _ in 0..4 {
            t = t.fs(1, &[]);
        }
        t.vs(&[]).tpl(RIBBON)
    }

    struct Page {
        elements: Vec<Vec<u8>>,
        n: usize,
    }

    impl Page {
        fn new() -> Self {
            Page {
                elements: Vec::new(),
                n: 0,
            }
        }
        fn add(&mut self, content: W) {
            self.n += 1;
            self.elements
                .extend(element(&format!("E{}", self.n), content));
        }
        fn stroke(&mut self, geometry: Vec<u8>, color: W, extra: impl FnOnce(W) -> W) {
            self.add(W::default().msg(7, extra(W::default().bytes(2, &geometry).msg(4, color))));
        }
    }

    pub fn goodnotes(path: &Path) {
        let a4 = (595.28 * C, 841.89 * C);
        let ink = || rgba(0.08, 0.2, 0.45, 1.0);
        let mut p1 = Page::new();
        p1.add(W::default().msg(
            8,
            W::default()
                .msg(2, rect(60.0 * C, 40.0 * C, 400.0 * C, 50.0 * C))
                .msg(3, rect(70.0 * C, 50.0 * C, 380.0 * C, 30.0 * C))
                .bytes(6, br"{\rtf1\ansi{\fonttbl\f0 Helvetica;}{\colortbl;\red20\green40\blue90;}\f0\fs88\cf1 Cell biology\par}"),
        ));
        for (row, words) in [[5, 3, 6, 2], [4, 7, 3, 2], [6, 2, 5, 4]]
            .iter()
            .enumerate()
        {
            for word in writing(72.0, 152.0 + 32.0 * row as f32, words, row as u32) {
                p1.stroke(gn_ribbon(&word), ink(), |w| w.uint(3, 1));
            }
        }
        p1.stroke(
            gn_flat(12.0, &[(70.0, 178.0), (300.0, 178.0)]),
            rgba(1.0, 0.85, 0.1, 0.5),
            |w| w.uint(5, 1),
        );
        p1.stroke(
            gn_flat(1.6, &ellipse(220.0, 420.0, 130.0, 90.0)),
            rgba(0.15, 0.55, 0.25, 1.0),
            |w| w,
        );
        p1.stroke(
            gn_flat(1.4, &ellipse(250.0, 400.0, 34.0, 26.0)),
            rgba(0.45, 0.25, 0.6, 1.0),
            |w| w,
        );
        for (x, y) in [(150.0, 430.0), (190.0, 470.0), (290.0, 455.0)] {
            p1.stroke(
                gn_flat(1.2, &ellipse(x, y, 12.0, 6.0)),
                rgba(0.85, 0.35, 0.2, 1.0),
                |w| w,
            );
        }
        for line in arrow(380.0, 330.0, 280.0, 392.0)
            .into_iter()
            .chain(arrow(380.0, 520.0, 300.0, 458.0))
        {
            p1.stroke(gn_flat(1.2, &line), ink(), |w| w);
        }
        for (i, words) in [[5], [6]].iter().enumerate() {
            for word in writing(388.0, 334.0 + 190.0 * i as f32, words, 7 + i as u32) {
                p1.stroke(gn_ribbon(&word), ink(), |w| w.uint(3, 1));
            }
        }
        p1.add(
            W::default().msg(
                1,
                W::default()
                    .msg(2, rect(380.0 * C, 600.0 * C, 160.0 * C, 120.0 * C))
                    .str(4, "PIC"),
            ),
        );
        for word in writing(72.0, 640.0, &[4, 6], 3) {
            p1.stroke(gn_ribbon(&word), rgba(0.75, 0.1, 0.15, 1.0), |w| {
                w.uint(3, 1)
            });
        }

        let mut p2 = Page::new();
        let center = (297.0, 420.0);
        p2.stroke(
            gn_flat(2.0, &ellipse(center.0, center.1, 80.0, 44.0)),
            rgba(0.75, 0.1, 0.15, 1.0),
            |w| w,
        );
        for word in writing(center.0 - 50.0, center.1 + 6.0, &[4], 11) {
            p2.stroke(gn_ribbon(&word), ink(), |w| w.uint(3, 1));
        }
        for (k, (x, y)) in [
            (120.0, 220.0),
            (470.0, 230.0),
            (130.0, 640.0),
            (470.0, 630.0),
        ]
        .into_iter()
        .enumerate()
        {
            // From the edge of the middle ellipse to the edge of this one.
            let a = (y - center.1).atan2(x - center.0);
            let from = (center.0 + 80.0 * a.cos(), center.1 + 44.0 * a.sin());
            let to = (x - 62.0 * a.cos(), y - 32.0 * a.sin());
            p2.stroke(gn_flat(1.4, &[from, to]), rgba(0.4, 0.4, 0.45, 1.0), |w| w);
            p2.stroke(
                gn_flat(1.6, &ellipse(x, y, 62.0, 32.0)),
                rgba(0.15, 0.45, 0.75, 1.0),
                |w| w,
            );
            for word in writing(x - 34.0, y + 6.0, &[2 + k % 2], 20 + k as u32) {
                p2.stroke(gn_ribbon(&word), ink(), |w| w.uint(3, 1));
            }
        }

        let events = delimited(&[
            event(
                "D",
                30,
                W::default().msg(2, W::default().str(1, "Biology demo")),
            ),
            template("T1", "PAPER", 1, a4, PAPER_NAME),
            template(
                "T2",
                "PLAIN",
                1,
                a4,
                "9FE8F365-9A08-4FDC-9F2B-3B3E3A6F0C12_standard_1_7 - White",
            ),
            page(PAGE_1, "T1", "Am"),
            page(PAGE_2, "T2", "Bm"),
        ]);
        let plain =
            b"%PDF-1.4\n4 0 obj << /Length 40 >>\nstream\n1 1 1 scn 0 0 595.28 841.89 re f\nendstream\nendobj\n"
                .to_vec();
        zip_file(
            path,
            &[
                ("schema.pb", W::default().uint(1, 25).0),
                (
                    "index.notes.pb",
                    delimited(&[
                        W::default()
                            .str(1, NOTES_1)
                            .str(2, &format!("notes/{NOTES_1}"))
                            .0,
                        W::default()
                            .str(1, NOTES_2)
                            .str(2, &format!("notes/{NOTES_2}"))
                            .0,
                    ]),
                ),
                (
                    "index.attachments.pb",
                    delimited(&[
                        W::default().str(1, "PAPER").str(2, "attachments/PAPER").0,
                        W::default().str(1, "PLAIN").str(2, "attachments/PLAIN").0,
                        W::default().str(1, "PIC").str(2, "attachments/PIC").0,
                    ]),
                ),
                ("index.events.pb", events),
                ("attachments/PAPER", lined_paper(595.28, 841.89)),
                ("attachments/PLAIN", plain),
                ("attachments/PIC", picture()),
                (&format!("notes/{NOTES_1}"), delimited(&p1.elements)),
                (&format!("notes/{NOTES_2}"), delimited(&p2.elements)),
            ],
        );
    }

    // --- Notability ---

    pub fn notability(path: &Path) {
        // Document units with a page width of 612: one unit is one pt.
        let mut points: Vec<f32> = Vec::new();
        let mut counts = Vec::new();
        let mut widths = Vec::new();
        let mut colors = Vec::new();
        let mut fractions: Vec<f32> = Vec::new();
        let mut styles = Vec::new();
        let left = 612.0 * 20.0 / 768.0;
        let mut curve = |pts: &[(f32, f32, f32)], width: f32, color: [u8; 4], style: u8| {
            // Straight cubic pieces between the points: n = 1 + 3k.
            let first = pts[0];
            points.extend([first.0 - left, first.1]);
            fractions.push(first.2);
            for pair in pts.windows(2) {
                let (a, b) = (pair[0], pair[1]);
                for t in [1.0 / 3.0, 2.0 / 3.0] {
                    points.extend([a.0 + (b.0 - a.0) * t - left, a.1 + (b.1 - a.1) * t]);
                }
                points.extend([b.0 - left, b.1]);
                fractions.push(b.2);
            }
            counts.push(1 + 3 * (pts.len() as i32 - 1));
            widths.push(width);
            colors.extend(color);
            styles.push(style);
        };
        let ink = [24, 60, 120, 255];
        for (row, words) in [[4, 6, 2], [5, 3, 5], [3, 5, 4]].iter().enumerate() {
            for word in writing(72.0, 120.0 + 32.0 * row as f32, words, 40 + row as u32) {
                let w: Vec<(f32, f32, f32)> = word.iter().map(|p| (p.0, p.1, p.2 / 0.7)).collect();
                curve(&w, 1.4, ink, 3);
            }
        }
        let flat = |pts: Vec<(f32, f32)>| {
            pts.into_iter()
                .map(|(x, y)| (x, y, 1.0))
                .collect::<Vec<_>>()
        };
        curve(
            &flat(vec![(68.0, 146.0), (330.0, 146.0)]),
            14.0,
            [255, 230, 0, 0x6b],
            4,
        );
        curve(
            &flat(ellipse(306.0, 420.0, 150.0, 80.0)),
            2.0,
            [200, 40, 60, 255],
            3,
        );
        for (x, y) in [(230.0, 410.0), (300.0, 440.0), (380.0, 405.0)] {
            curve(&flat(ellipse(x, y, 30.0, 18.0)), 1.5, [40, 120, 70, 255], 3);
        }
        for word in writing(170.0, 560.0, &[6, 4], 50) {
            let w: Vec<(f32, f32, f32)> = word.iter().map(|p| (p.0, p.1, p.2 / 0.7)).collect();
            curve(&w, 1.4, [200, 40, 60, 255], 3);
        }
        // Second page: lines under the first page's bottom (803.25).
        for (row, words) in [[6, 3, 4], [4, 4, 5]].iter().enumerate() {
            for word in writing(72.0, 900.0 + 32.0 * row as f32, words, 60 + row as u32) {
                let w: Vec<(f32, f32, f32)> = word.iter().map(|p| (p.0, p.1, p.2 / 0.7)).collect();
                curve(&w, 1.4, ink, 3);
            }
        }

        let mut b = Builder::new();
        let hash = b.dict(vec![
            ("curvespoints", f32_bytes(&points)),
            ("curvesnumpoints", i32_bytes(&counts)),
            ("curveswidth", f32_bytes(&widths)),
            ("curvescolors", Value::Data(colors)),
            ("curvesfractionalwidths", f32_bytes(&fractions)),
            ("curvesstyles", Value::Data(styles)),
        ]);
        let overlay = b.dict(vec![("SpatialHash", hash)]);
        let reflow = b.dict(vec![("pageWidthInDocumentCoordsKey", Value::Real(612.0))]);
        let image_class = b.dict(vec![(
            "$classname",
            Value::String("ImageMediaObject".into()),
        )]);
        let rel = b.dict(vec![(
            "relativePath",
            Value::String("Images/Image .png".into()),
        )]);
        let bg = b.dict(vec![("kImageObjectSnapshotKey", rel)]);
        let figure = b.dict(vec![("FigureBackgroundObjectKey", bg)]);
        let image = b.dict(vec![
            ("$class", image_class),
            (
                "documentOrigin",
                Value::String(format!("{{{}, 600}}", 400.0 - left)),
            ),
            ("unscaledContentSize", Value::String("{150, 112}".into())),
            ("figure", figure),
        ]);
        let text_class = b.dict(vec![(
            "$classname",
            Value::String("TextBlockMediaObject".into()),
        )]);
        let attributed = b.dict(vec![("stringKey", Value::String("Plant cells".into()))]);
        let store = b.dict(vec![("attributedString", attributed)]);
        let text = b.dict(vec![
            ("$class", text_class),
            (
                "documentOrigin",
                Value::String(format!("{{{}, 50}}", 72.0 - left)),
            ),
            ("unscaledContentSize", Value::String("{300, 40}".into())),
            ("textStore", store),
        ]);
        let media = b.array(vec![image, text]);
        let rich = b.dict(vec![
            ("Handwriting Overlay", overlay),
            ("reflowState", reflow),
            ("mediaObjects", media),
        ]);
        let root = b.dict(vec![("richText", rich)]);
        let session = b.finish(root);
        let mut m = Builder::new();
        let meta_root = m.dict(vec![("noteName", Value::String("Plant cells demo".into()))]);
        let metadata = m.finish(meta_root);
        zip_file(
            path,
            &[
                ("Plants/Session.plist", session),
                ("Plants/metadata.plist", metadata),
                ("Plants/Images/Image .png", picture()),
            ],
        );
    }
}
