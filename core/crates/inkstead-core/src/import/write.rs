// SPDX-License-Identifier: GPL-3.0-or-later

//! Writes a [`Book`] into the library: paper pages as a notebook, pages on
//! a PDF as that PDF with its ink.

use std::collections::BTreeMap;
use std::sync::Arc;

use serde_json::json;
use yrs::{Map, Out, Transact};

use super::model::{Background, Book, Dot, Issues, Line, Picture, Sheet, TextBox};
use super::{ImportIssue, NotebookFormat, NotebookImport};
use crate::book::PageEntry;
use crate::crdt::origin;
use crate::doc::notebook::{Notebook, insert_page};
use crate::document::{companion, ink_notebook_id, ink_page_id, page_order};
use crate::edit::PageEditor;
use crate::error::{Error, Result};
use crate::ids::{NotebookId, PageId};
use crate::ink::{Color, InkPoint, Orientation, PaperSize, StrokeStyle};
use crate::library::Library;
use crate::tree::LibraryItem;

/// Pressure given to points whose source has none: the base width, for
/// every pen.
const NEUTRAL_PRESSURE: f64 = 0.5;

/// What went onto pages, for the report.
#[derive(Default)]
struct Counts {
    strokes: u32,
    images: u32,
    texts: u32,
}

pub(super) fn write(
    lib: &Library,
    mut book: Book,
    parent: &str,
    format: NotebookFormat,
) -> Result<NotebookImport> {
    if book.pages.is_empty() {
        return Err(Error::InvalidArgument(format!(
            "{:?} has no pages",
            book.title
        )));
    }
    let mut issues = std::mem::take(&mut book.issues);
    let mut counts = Counts::default();
    let mut items = Vec::new();

    // Page numbers (from 1) on paper, and per PDF the pages on it.
    let mut paper = Vec::new();
    let mut on_pdf: BTreeMap<String, Vec<usize>> = BTreeMap::new();
    for (i, sheet) in book.pages.iter().enumerate() {
        match &sheet.background {
            Background::Pdf { key, .. } if book.pdfs.contains_key(key) => {
                on_pdf.entry(key.clone()).or_default().push(i)
            }
            Background::Pdf { .. } => {
                issues.add("missing-attachment", i as u32 + 1);
                paper.push(i);
            }
            _ => paper.push(i),
        }
    }
    if !paper.is_empty() && !on_pdf.is_empty() {
        for pages in on_pdf.values() {
            for &i in pages {
                issues.add("pdf-split", i as u32 + 1);
            }
        }
    }

    if !paper.is_empty() {
        let sheets: Vec<(u32, &Sheet)> = paper
            .iter()
            .map(|&i| (i as u32 + 1, &book.pages[i]))
            .collect();
        items.push(write_notebook(
            lib,
            &book.title,
            parent,
            &sheets,
            &mut counts,
            &mut issues,
        )?);
    }
    let several = on_pdf.len() > 1;
    for (n, (key, pages)) in on_pdf.iter().enumerate() {
        let title = if several {
            format!("{} {}", book.title, n + 1)
        } else {
            book.title.clone()
        };
        let sheets: Vec<(u32, &Sheet)> = pages
            .iter()
            .map(|&i| (i as u32 + 1, &book.pages[i]))
            .collect();
        items.push(write_pdf(
            lib,
            &title,
            &book.pdfs[key],
            parent,
            &sheets,
            &mut counts,
            &mut issues,
        )?);
    }
    lib.index_refresh(&items.iter().map(|i| i.path.as_str()).collect::<Vec<_>>());

    Ok(NotebookImport {
        format: format.as_str().to_owned(),
        title: book.title,
        items,
        pages: book.pages.len() as u32,
        strokes: counts.strokes,
        images: counts.images,
        texts: counts.texts,
        issues: report(&issues),
    })
}

fn report(issues: &Issues) -> Vec<ImportIssue> {
    issues
        .0
        .iter()
        .map(|(code, (count, pages))| {
            let mut pages = pages.clone();
            pages.sort_unstable();
            ImportIssue {
                code: (*code).to_owned(),
                count: *count,
                pages,
            }
        })
        .collect()
}

/// A built-in paper size when the page is one (either way round).
fn paper_size(w: f64, h: f64) -> Option<(PaperSize, Orientation)> {
    for size in [PaperSize::A4, PaperSize::A5, PaperSize::Letter] {
        let (pw, ph) = size.dimensions(Orientation::Portrait);
        let near = |a: f64, b: f64| (a - b).abs() < 1.0;
        if near(w, pw) && near(h, ph) {
            return Some((size, Orientation::Portrait));
        }
        if near(w, ph) && near(h, pw) {
            return Some((size, Orientation::Landscape));
        }
    }
    None
}

fn page_entry(id: PageId, order: String, sheet: &Sheet, template: &str) -> PageEntry {
    let mut extra = serde_json::Map::new();
    let (size, orientation) = match paper_size(sheet.width, sheet.height) {
        Some((s, o)) => (s.as_str().to_owned(), o),
        None => {
            extra.insert("width".into(), json!(sheet.width));
            extra.insert("height".into(), json!(sheet.height));
            ("custom".to_owned(), Orientation::Portrait)
        }
    };
    PageEntry {
        id,
        order,
        size,
        orientation,
        template: Some(template.to_owned()),
        bookmark: None,
        deleted_at: None,
        extra,
    }
}

fn template_of(sheet: &Sheet) -> &'static str {
    match sheet.background {
        Background::Template(t) => t,
        _ => "blank",
    }
}

fn write_notebook(
    lib: &Library,
    title: &str,
    parent: &str,
    sheets: &[(u32, &Sheet)],
    counts: &mut Counts,
    issues: &mut Issues,
) -> Result<LibraryItem> {
    let item = lib.create_notebook_in(parent, title)?;
    let id = item
        .notebook_id
        .as_deref()
        .and_then(|i| NotebookId::parse(i).ok())
        .ok_or_else(|| Error::NotFound(format!("notebook {}", item.path)))?;
    let shared = lib.open_notebook_shared(&id)?;
    let nb = shared.lock().unwrap_or_else(|e| e.into_inner());
    let first = nb
        .pages()
        .into_iter()
        .next()
        .ok_or_else(|| Error::NotFound(format!("the first page of {}", item.path)))?;

    let mut ids = Vec::with_capacity(sheets.len());
    let mut entries = Vec::with_capacity(sheets.len());
    let mut last = first.order.clone();
    for (n, (_, sheet)) in sheets.iter().enumerate() {
        let template = template_of(sheet);
        let (id, order) = if n == 0 {
            (first.id.clone(), first.order.clone())
        } else {
            let order = crate::order::key_after(Some(&last))
                .map_err(|e| Error::InvalidArgument(e.to_string()))?;
            (PageId::generate(), order)
        };
        last = order.clone();
        if n == 0 {
            let editor = nb.open_editor(&id)?;
            let mut ed = editor.lock().unwrap_or_else(|e| e.into_inner());
            ed.page().set_size(Some(sheet.width), Some(sheet.height));
            ed.set_template(template);
            ed.save()?;
        } else {
            let page = nb.create_owned_page(&id, Some(sheet.width), Some(sheet.height))?;
            PageEditor::new(page, template, false).save()?;
        }
        entries.push(page_entry(id.clone(), order, sheet, template));
        ids.push(id);
    }
    {
        let mut txn = nb.state.doc.transact_mut_with(origin::LOCAL_UI);
        // The first entry replaces the new notebook's own first page.
        if let Some(Out::YMap(_)) = nb.pages.get(&txn, first.id.as_str()) {
            nb.pages.remove(&mut txn, first.id.as_str());
        }
        for e in &entries {
            insert_page(&nb.pages, &mut txn, e);
        }
    }
    nb.save()?;

    for (id, (number, sheet)) in ids.iter().zip(sheets) {
        let editor = nb.open_editor(id)?;
        let mut ed = editor.lock().unwrap_or_else(|e| e.into_inner());
        if let Background::Image { bytes } = &sheet.background {
            let full = Picture {
                bytes: bytes.clone(),
                x: 0.0,
                y: 0.0,
                w: sheet.width,
                h: sheet.height,
                rot: 0.0,
            };
            add_picture(&nb, &mut ed, &full, true, *number, counts, issues)?;
        }
        fill(&nb, &mut ed, sheet, (1.0, 1.0), *number, counts, issues)?;
        ed.save()?;
    }
    nb.save()?;
    drop(nb);
    lib.imported_notebook(&item.path)?;
    lib.item(&item.path)
}

fn write_pdf(
    lib: &Library,
    title: &str,
    bytes: &[u8],
    parent: &str,
    sheets: &[(u32, &Sheet)],
    counts: &mut Counts,
    issues: &mut Issues,
) -> Result<LibraryItem> {
    let name = format!("{}.pdf", crate::util::safe_file_stem(title));
    let item = lib.import_bytes(&name, bytes, parent)?;
    let item_id = lib
        .item_id(&item.path)
        .ok_or_else(|| Error::NotFound(format!("document {}", item.path)))?;
    let companions = lib.new_import_companions(&item.path);
    // The ink pages are written the way a document writes them, without
    // the PDF engine, which HarmonyOS does not have. When the engine is
    // there it gives the real page size.
    let doc = lib.open_document(&item.path).ok();
    let abs = crate::paths::fs_path(lib.root(), &item.path);
    let nb = Notebook::open_or_create_with_id(
        Arc::clone(lib.log()),
        companion(&abs, ".ink"),
        ink_notebook_id(&item_id),
        title,
    )?;
    let mut used = std::collections::HashSet::new();
    for (number, sheet) in sheets {
        let Background::Pdf { page, .. } = sheet.background else {
            continue;
        };
        if !used.insert(page) {
            issues.add("pdf-page-repeated", *number);
        }
        let (w, h) = doc
            .as_ref()
            .and_then(|d| d.page_size(page).ok())
            .unwrap_or((sheet.width, sheet.height));
        let scale = (w / sheet.width.max(1.0), h / sheet.height.max(1.0));
        let id = ink_page_id(&item_id, page);
        let mut extra = serde_json::Map::new();
        extra.insert("pdf-page".into(), json!(page + 1));
        nb.ensure_page(&id, &page_order(page), w, h, extra)?;
        nb.save()?;
        let editor = nb.open_editor(&id)?;
        let mut ed = editor.lock().unwrap_or_else(|e| e.into_inner());
        fill(&nb, &mut ed, sheet, scale, *number, counts, issues)?;
        ed.save()?;
    }
    nb.save()?;
    drop(nb);
    if let Some(doc) = doc {
        // Writes File.pdf.md with the ink pages.
        doc.save()?;
    }
    lib.record_import_companions(companions)?;
    lib.item(&item.path)
}

/// Puts strokes, pictures and text of `sheet` on the page, scaled by
/// `scale` (PDF pages whose real size differs from the source's).
fn fill(
    nb: &Notebook,
    ed: &mut PageEditor,
    sheet: &Sheet,
    scale: (f64, f64),
    number: u32,
    counts: &mut Counts,
    issues: &mut Issues,
) -> Result<()> {
    let (sx, sy) = scale;
    for pic in &sheet.images {
        let scaled = Picture {
            x: pic.x * sx,
            y: pic.y * sy,
            w: pic.w * sx,
            h: pic.h * sy,
            ..pic.clone()
        };
        add_picture(nb, ed, &scaled, false, number, counts, issues)?;
    }
    let width_scale = (sx * sy).sqrt();
    for line in &sheet.strokes {
        if let Some((style, points)) = stroke(line, scale, width_scale) {
            ed.add_stroke(style, points)?;
            counts.strokes += 1;
        }
    }
    for text in &sheet.texts {
        add_text(ed, text, scale)?;
        counts.texts += 1;
    }
    Ok(())
}

fn stroke(
    line: &Line,
    (sx, sy): (f64, f64),
    width_scale: f64,
) -> Option<(StrokeStyle, Vec<InkPoint>)> {
    let points: Vec<InkPoint> = line
        .points
        .iter()
        .filter(|d| d.x.is_finite() && d.y.is_finite())
        .map(|&Dot { x, y, pressure }| {
            InkPoint::new(x * sx, y * sy, 0).with_pressure(pressure.unwrap_or(NEUTRAL_PRESSURE))
        })
        .collect();
    if points.is_empty() {
        return None;
    }
    let [r, g, b, a] = line.rgba;
    let width = line.width * width_scale;
    let width = if width.is_finite() && width > 0.0 {
        width
    } else {
        1.0
    };
    // Smoothing 0 and no taper: the points already are the line as drawn.
    let style = StrokeStyle::new(line.tool.clone(), Color::rgba(r, g, b, a), width);
    Some((style, points))
}

fn add_picture(
    nb: &Notebook,
    ed: &mut PageEditor,
    pic: &Picture,
    background: bool,
    number: u32,
    counts: &mut Counts,
    issues: &mut Issues,
) -> Result<()> {
    let Some(ext) = crate::assets::sniff_ext(&pic.bytes).filter(|e| *e != "inkj") else {
        issues.add("image-format", number);
        return Ok(());
    };
    let src = match nb.add_asset(&pic.bytes, ext) {
        Ok(src) => src,
        Err(Error::Locked) => return Err(Error::Locked),
        Err(_) => {
            issues.add("image-format", number);
            return Ok(());
        }
    };
    let mut obj = json!({
        "type": "image",
        "src": src,
        "x": pic.x,
        "y": pic.y,
        "w": pic.w.max(1.0),
        "h": pic.h.max(1.0),
    });
    if pic.rot != 0.0 {
        obj["rot"] = json!(pic.rot);
    }
    if background {
        obj["locked"] = json!(true);
    }
    ed.add_object(&obj.to_string())?;
    counts.images += 1;
    Ok(())
}

fn add_text(ed: &mut PageEditor, text: &TextBox, (sx, sy): (f64, f64)) -> Result<()> {
    let mut style = serde_json::Map::new();
    if let Some(size) = text.size.filter(|s| s.is_finite() && *s > 0.0) {
        style.insert("size".into(), json!(size * sy));
    }
    if let Some([r, g, b, a]) = text.rgba {
        style.insert("color".into(), json!(Color::rgba(r, g, b, a).as_str()));
    }
    let mut obj = json!({
        "type": "text",
        "x": text.x * sx,
        "y": text.y * sy,
        "w": (text.w * sx).max(20.0),
        "md": escape_md(&text.text),
    });
    if !style.is_empty() {
        obj["style"] = serde_json::Value::Object(style);
    }
    ed.add_object(&obj.to_string())?;
    Ok(())
}

/// Plain text as Markdown that shows the same characters.
fn escape_md(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    for line in text.lines() {
        if !out.is_empty() {
            out.push('\n');
        }
        let trimmed = line.trim_start();
        let indent = &line[..line.len() - trimmed.len()];
        out.push_str(indent);
        // A line that would start a heading, list or quote.
        if trimmed.starts_with(['#', '>', '-', '+']) {
            out.push('\\');
        }
        let digits = trimmed.len()
            - trimmed
                .trim_start_matches(|c: char| c.is_ascii_digit())
                .len();
        let numbered = digits > 0 && trimmed[digits..].starts_with(['.', ')']);
        for (i, c) in trimmed.char_indices() {
            if matches!(c, '\\' | '*' | '_' | '`' | '[' | ']' | '~' | '$' | '<')
                || (numbered && i == digits)
            {
                out.push('\\');
            }
            out.push(c);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn markdown_characters_are_escaped() {
        assert_eq!(escape_md("a*b_c"), "a\\*b\\_c");
        assert_eq!(escape_md("# not a heading"), "\\# not a heading");
        assert_eq!(escape_md("1. item\nplain 2. x"), "1\\. item\nplain 2. x");
    }

    #[test]
    fn page_sizes_match_built_in_paper() {
        assert_eq!(
            paper_size(842.0, 595.0),
            Some((PaperSize::A4, Orientation::Landscape))
        );
        assert_eq!(
            paper_size(612.0, 792.0),
            Some((PaperSize::Letter, Orientation::Portrait))
        );
        assert_eq!(paper_size(700.0, 900.0), None);
    }

    #[test]
    fn an_import_picture_waits_for_a_mark_protected_notebook() {
        let root = tempfile::tempdir().unwrap();
        let lib = Library::open(root.path()).unwrap();
        let item = lib.create_notebook_in("", "Import").unwrap();
        let id = NotebookId::parse(&item.notebook_id.unwrap()).unwrap();
        let book = lib.open_notebook(&id).unwrap();
        let page = book.pages()[0].id.clone();
        let editor = book.open_editor(&page).unwrap();
        let mut editor = editor.lock().unwrap();
        let picture = Picture {
            bytes: b"\x89PNG\r\n\x1a\nprivate imported picture".to_vec(),
            x: 0.0,
            y: 0.0,
            w: 1.0,
            h: 1.0,
            rot: 0.0,
        };

        crate::vault::marks::mark_sealed(lib.log(), &[id.as_str()]).unwrap();
        let mut counts = Counts::default();
        let mut issues = Issues::default();
        assert!(matches!(
            add_picture(
                &book,
                &mut editor,
                &picture,
                false,
                1,
                &mut counts,
                &mut issues
            ),
            Err(Error::Locked)
        ));
        assert!(!book.dir().join("assets").exists());
    }
}
