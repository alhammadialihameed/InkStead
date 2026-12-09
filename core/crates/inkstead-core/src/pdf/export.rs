// SPDX-License-Identifier: GPL-3.0-or-later

//! PDF export (DOC-06): a new file with the ink, the highlights and the
//! form values, flattened into the page content or as annotations. The
//! original is only read.

use std::ffi::c_void;
use std::path::Path;

use pdfium_render::prelude::{FPDF_FILEWRITE, FPDF_PAGE, FS_POINTF, FS_QUADPOINTSF, FS_RECTF};

use super::engine::{Affine, Engine, FIELD_CHECKBOX, FIELD_RADIO, FIELD_TEXT, Guard, RawDoc, wide};
use crate::error::{Error, IoContext, Result};

/// `FPDF_ANNOT_*` subtypes used here.
const ANNOT_TEXT: i32 = 1;
const ANNOT_HIGHLIGHT: i32 = 9;
const ANNOT_UNDERLINE: i32 = 10;
const ANNOT_STRIKEOUT: i32 = 12;
const ANNOT_INK: i32 = 15;
/// `FPDF_ANNOT_FLAG_PRINT`.
const FLAG_PRINT: i32 = 4;
/// `FPDF_FILLMODE_WINDING`.
const FILL_WINDING: i32 = 2;
/// `FLAT_PRINT`.
const FLATTEN_PRINT: i32 = 1;
/// Save flags.
const SAVE_NO_INCREMENTAL: u32 = 2;
const SAVE_REMOVE_SECURITY: u32 = 4;

/// An RGBA color, 0 to 255.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Rgba(pub u8, pub u8, pub u8, pub u8);

/// One stroke in visible page points.
pub(crate) struct ExportStroke {
    pub id: String,
    /// Closed outline polygon, `x0, y0, x1, y1, ...`.
    pub outline: Vec<f32>,
    /// The pen's path (for `/InkList`).
    pub centerline: Vec<(f64, f64)>,
    pub width: f64,
    pub color: Rgba,
    /// Highlighter strokes multiply with the page.
    pub multiply: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum MarkKind {
    Highlight,
    Underline,
    Strikeout,
}

/// One text highlight in visible page points.
pub(crate) struct ExportMark {
    pub id: String,
    pub kind: MarkKind,
    pub rects: Vec<[f64; 4]>,
    pub color: Rgba,
    pub note: String,
}

#[derive(Default)]
pub(crate) struct ExportPage {
    pub strokes: Vec<ExportStroke>,
    pub marks: Vec<ExportMark>,
    /// The extra margin (DOC-05, "enlarge page"), in visible page space.
    pub margin: Margin,
}

/// An extra margin around the visible page, in points, and the paper drawn
/// in it (`lines`, `grid`, `dots` or `blank`).
#[derive(Clone, Debug, Default, PartialEq)]
pub(crate) struct Margin {
    pub left: f64,
    pub right: f64,
    pub top: f64,
    pub bottom: f64,
    pub paper: String,
}

impl Margin {
    pub(crate) fn is_empty(&self) -> bool {
        self.left <= 0.0 && self.right <= 0.0 && self.top <= 0.0 && self.bottom <= 0.0
    }
}

pub(crate) struct ExportInput {
    /// Per page index.
    pub pages: std::collections::BTreeMap<u32, ExportPage>,
    /// Form values by fully qualified field name: text, `true`/`false` for
    /// checkboxes, the export value for radio buttons.
    pub form: std::collections::BTreeMap<String, String>,
    pub flatten: bool,
}

impl ExportInput {
    fn has_notes(&self) -> bool {
        !self.form.is_empty()
            || self
                .pages
                .values()
                .any(|p| !p.strokes.is_empty() || !p.marks.is_empty() || !p.margin.is_empty())
    }
}

/// Writes `dest` from `source` with everything in `input`.
pub(crate) fn export(
    source: &Path,
    password: Option<&str>,
    dest: &Path,
    input: &ExportInput,
) -> Result<()> {
    let engine = Engine::get()?;
    let g = engine.lock();
    let mut doc = RawDoc::open(&g, source, password)?;
    let bytes = (|| -> Result<Vec<u8>> {
        let perms = doc.permissions(&g);
        if input.has_notes() && !(perms.modify || perms.annotate) {
            return Err(Error::InvalidArgument(
                "the owner of this PDF does not allow changes, so it cannot be exported with notes; \
                 export the notes as Markdown instead"
                    .into(),
            ));
        }
        // SAFETY: valid document handle.
        let encrypted = unsafe { g.b.FPDF_GetSecurityHandlerRevision(doc.doc) } >= 0;
        let count = doc.page_count(&g);
        let form = if input.form.is_empty() {
            std::ptr::null_mut()
        } else {
            doc.form(&g)
        };
        for index in 0..count {
            let page_notes = input.pages.get(&index);
            let page = doc.load_page(&g, index, form)?;
            let mut touched_form = false;
            if !form.is_null() {
                touched_form = fill_fields(&page, &input.form);
            }
            if let Some(notes) = page_notes {
                // Visible points to user space, taken before the boxes grow:
                // user space itself does not move, so ink keeps its place.
                let inv = page.to_visible().inverse();
                let (w, h) = page.visible_size();
                if !notes.margin.is_empty() {
                    enlarge(&g, page.page, &inv, w, h, &notes.margin);
                    draw_paper(&g, page.page, &inv, w, h, &notes.margin);
                    if !input.flatten {
                        generate(&g, page.page)?;
                    }
                }
                if input.flatten {
                    draw_flat(&g, page.page, &inv, notes)?;
                } else {
                    add_annotations(&g, page.page, &inv, notes);
                }
            }
            if input.flatten && (touched_form || page_notes.is_some()) {
                // SAFETY: valid page handle; the page is closed right after.
                unsafe { g.b.FPDFPage_Flatten(page.page, FLATTEN_PRINT) };
            }
            drop(page);
        }
        if !form.is_null() {
            // SAFETY: valid form handle.
            unsafe { g.b.FORM_ForceToKillFocus(form) };
        }
        let flags = if encrypted {
            SAVE_REMOVE_SECURITY
        } else {
            SAVE_NO_INCREMENTAL
        };
        save(&g, &doc, flags)
    })();
    doc.close(&g);
    drop(g);
    let bytes = bytes?;
    if let Some(parent) = dest.parent() {
        std::fs::create_dir_all(parent).at(parent)?;
    }
    crate::util::write_atomic(dest, &bytes)
}

/// The document as bytes.
pub(crate) fn save(g: &Guard<'_>, doc: &RawDoc, flags: u32) -> Result<Vec<u8>> {
    #[repr(C)]
    struct Writer {
        base: FPDF_FILEWRITE,
        out: Vec<u8>,
    }
    unsafe extern "C" fn write_block(
        this: *mut FPDF_FILEWRITE,
        data: *const c_void,
        size: std::os::raw::c_ulong,
    ) -> std::os::raw::c_int {
        // SAFETY: `this` is the first field of a live `Writer` (repr(C)),
        // and PDFium passes `size` readable bytes at `data`.
        unsafe {
            let writer = &mut *this.cast::<Writer>();
            let bytes = std::slice::from_raw_parts(data.cast::<u8>(), size as usize);
            writer.out.extend_from_slice(bytes);
        }
        1
    }
    let mut writer = Box::new(Writer {
        base: FPDF_FILEWRITE {
            version: 1,
            WriteBlock: Some(write_block),
        },
        out: Vec::new(),
    });
    // SAFETY: the writer outlives the call.
    let ok = unsafe {
        g.b.FPDF_SaveAsCopy(doc.doc, std::ptr::from_mut(&mut writer.base), flags as _)
    };
    if ok == 0 {
        return Err(Error::InvalidArgument(
            "PDFium could not save the PDF".into(),
        ));
    }
    Ok(std::mem::take(&mut writer.out))
}

/// Sets the form values on one page. True when something was set.
fn fill_fields(
    page: &super::engine::RawPage<'_>,
    values: &std::collections::BTreeMap<String, String>,
) -> bool {
    let g = page.guard();
    let b = g.b;
    let mut touched = false;
    for field in page.fields() {
        let Some(value) = values.get(&field.name) else {
            continue;
        };
        if field.read_only {
            continue;
        }
        let Some((annot, (x, y))) = page.field_at(field.rect) else {
            continue;
        };
        // SAFETY: form, page and annotation handles of this document.
        unsafe {
            match field.kind {
                FIELD_TEXT => {
                    if &field.value != value {
                        b.FORM_SetFocusedAnnot(page.form, annot);
                        b.FORM_SelectAllText(page.form, page.page);
                        let text = wide(value);
                        b.FORM_ReplaceSelection(page.form, page.page, text.as_ptr());
                        b.FORM_ForceToKillFocus(page.form);
                        touched = true;
                    }
                }
                FIELD_CHECKBOX => {
                    let want = value == "true";
                    if want != field.checked {
                        b.FORM_OnLButtonDown(page.form, page.page, 0, x, y);
                        b.FORM_OnLButtonUp(page.form, page.page, 0, x, y);
                        b.FORM_ForceToKillFocus(page.form);
                        touched = true;
                    }
                }
                FIELD_RADIO if *value == field.export_value && !field.checked => {
                    b.FORM_OnLButtonDown(page.form, page.page, 0, x, y);
                    b.FORM_OnLButtonUp(page.form, page.page, 0, x, y);
                    b.FORM_ForceToKillFocus(page.form);
                    touched = true;
                }
                _ => {}
            }
            b.FPDFPage_CloseAnnot(annot);
        }
        touched |= !field.value.is_empty() || !value.is_empty();
    }
    touched
}

/// Grows the media and crop boxes so the visible page gains the margin on
/// each side. The margin is in visible space (after `/Rotate`): the visible
/// rectangle `-left..w+right` by `-top..h+bottom` is mapped to user space,
/// where `/Rotate` 90, 180 or 270 turns it into an upright box on whichever
/// sides those are in the PDF's own coordinates.
fn enlarge(g: &Guard<'_>, page: FPDF_PAGE, inv: &Affine, w: f64, h: f64, m: &Margin) {
    let want = inv.map_box(
        -m.left.max(0.0),
        -m.top.max(0.0),
        w + m.right.max(0.0),
        h + m.bottom.max(0.0),
    );
    let union = |b: [f32; 4]| -> [f32; 4] {
        [
            b[0].min(want[0] as f32),
            b[1].min(want[1] as f32),
            b[2].max(want[2] as f32),
            b[3].max(want[3] as f32),
        ]
    };
    // SAFETY: valid page handle and out pointers.
    unsafe {
        let (mut l, mut bt, mut r, mut t) = (0f32, 0f32, 0f32, 0f32);
        let media = (g
            .b
            .FPDFPage_GetMediaBox(page, &mut l, &mut bt, &mut r, &mut t)
            != 0)
            .then_some([l.min(r), bt.min(t), l.max(r), bt.max(t)]);
        let crop = (g
            .b
            .FPDFPage_GetCropBox(page, &mut l, &mut bt, &mut r, &mut t)
            != 0)
            .then_some([l.min(r), bt.min(t), l.max(r), bt.max(t)]);
        // The crop box (or the media box when there is none) is what shows.
        let Some(shown) = crop.or(media) else { return };
        let new_crop = union(shown);
        let new_media = match media {
            Some(mb) => {
                let mb = union(mb);
                [
                    mb[0].min(new_crop[0]),
                    mb[1].min(new_crop[1]),
                    mb[2].max(new_crop[2]),
                    mb[3].max(new_crop[3]),
                ]
            }
            None => new_crop,
        };
        g.b.FPDFPage_SetMediaBox(page, new_media[0], new_media[1], new_media[2], new_media[3]);
        if crop.is_some() {
            g.b.FPDFPage_SetCropBox(page, new_crop[0], new_crop[1], new_crop[2], new_crop[3]);
        }
    }
}

/// The margin's strips in visible space: left and right over the full new
/// height, top and bottom over the page width.
fn margin_strips(w: f64, h: f64, m: &Margin) -> Vec<[f64; 4]> {
    let (l, r, t, b) = (
        m.left.max(0.0),
        m.right.max(0.0),
        m.top.max(0.0),
        m.bottom.max(0.0),
    );
    let mut out = Vec::new();
    if l > 0.0 {
        out.push([-l, -t, 0.0, h + b]);
    }
    if r > 0.0 {
        out.push([w, -t, w + r, h + b]);
    }
    if t > 0.0 {
        out.push([0.0, -t, w, 0.0]);
    }
    if b > 0.0 {
        out.push([0.0, h, w, h + b]);
    }
    out
}

/// Draws the margin's paper (DOC-05: lines by default) as page content
/// under everything else, with the template geometry of `template.rs`.
/// Ruled lines are counted from the top of the visible page, so they line
/// up across a top margin too.
fn draw_paper(g: &Guard<'_>, page: FPDF_PAGE, inv: &Affine, w: f64, h: f64, m: &Margin) {
    use crate::template::{DOT_DIAMETER, GRID_SPACING, LINE_SPACING, LINE_TOP, LINE_WIDTH};
    let kind = match m.paper.as_str() {
        "lines" | "lined" | "" => "lines",
        "grid" => "grid",
        "dots" | "dotted" => "dots",
        _ => return,
    };
    let top = -m.top.max(0.0);
    let b = g.b;
    // Light theme `template-line`, #BCD0E2.
    let (cr, cg, cb) = (0xBCu32, 0xD0u32, 0xE2u32);
    for strip in margin_strips(w, h, m) {
        let [x0, y0, x1, y1] = strip;
        let mut segments: Vec<[(f64, f64); 2]> = Vec::new();
        let mut dots: Vec<(f64, f64)> = Vec::new();
        // Positions `origin + k * step` strictly inside `lo..hi`.
        let grid = |origin: f64, step: f64, lo: f64, hi: f64| -> Vec<f64> {
            let k0 = ((lo - origin) / step).floor() as i64;
            (k0..)
                .map(|k| origin + step * k as f64)
                .skip_while(|v| *v <= lo + 1e-6)
                .take_while(|v| *v < hi - 1e-6)
                .collect()
        };
        match kind {
            "lines" => {
                for y in grid(
                    top + LINE_TOP,
                    LINE_SPACING,
                    y0.max(top + LINE_TOP - 1e-3),
                    y1,
                ) {
                    segments.push([(x0, y), (x1, y)]);
                }
            }
            "grid" => {
                for y in grid(top, GRID_SPACING, y0, y1) {
                    segments.push([(x0, y), (x1, y)]);
                }
                for x in grid(0.0, GRID_SPACING, x0, x1) {
                    segments.push([(x, y0), (x, y1)]);
                }
            }
            _ => {
                for y in grid(top, GRID_SPACING, y0, y1) {
                    for x in grid(0.0, GRID_SPACING, x0, x1) {
                        dots.push((x, y));
                    }
                }
            }
        }
        // SAFETY: new page objects are inserted into (and owned by) the page.
        unsafe {
            if !segments.is_empty() {
                let p = inv.apply(segments[0][0].0, segments[0][0].1);
                let path = b.FPDFPageObj_CreateNewPath(p.0 as f32, p.1 as f32);
                for (i, [a, z]) in segments.iter().enumerate() {
                    if i > 0 {
                        let a = inv.apply(a.0, a.1);
                        b.FPDFPath_MoveTo(path, a.0 as f32, a.1 as f32);
                    }
                    let z = inv.apply(z.0, z.1);
                    b.FPDFPath_LineTo(path, z.0 as f32, z.1 as f32);
                }
                b.FPDFPageObj_SetStrokeColor(path, cr, cg, cb, 255);
                b.FPDFPageObj_SetStrokeWidth(path, LINE_WIDTH as f32);
                b.FPDFPath_SetDrawMode(path, 0, 1);
                b.FPDFPage_InsertObject(page, path);
            }
            if !dots.is_empty() {
                let r = DOT_DIAMETER / 2.0;
                let p = inv.apply(dots[0].0 - r, dots[0].1 - r);
                let path = b.FPDFPageObj_CreateNewPath(p.0 as f32, p.1 as f32);
                for (i, (x, y)) in dots.iter().enumerate() {
                    let corners = [
                        (x - r, y - r),
                        (x + r, y - r),
                        (x + r, y + r),
                        (x - r, y + r),
                    ];
                    for (j, (cx, cy)) in corners.iter().enumerate() {
                        let q = inv.apply(*cx, *cy);
                        if j == 0 && i > 0 {
                            b.FPDFPath_MoveTo(path, q.0 as f32, q.1 as f32);
                        } else if j > 0 {
                            b.FPDFPath_LineTo(path, q.0 as f32, q.1 as f32);
                        }
                    }
                    b.FPDFPath_Close(path);
                }
                b.FPDFPageObj_SetFillColor(path, cr, cg, cb, 255);
                b.FPDFPath_SetDrawMode(path, FILL_WINDING, 0);
                b.FPDFPage_InsertObject(page, path);
            }
        }
    }
}

fn generate(g: &Guard<'_>, page: FPDF_PAGE) -> Result<()> {
    // SAFETY: valid page handle.
    if unsafe { g.b.FPDFPage_GenerateContent(page) } == 0 {
        return Err(Error::InvalidArgument(
            "PDFium could not write the page content".into(),
        ));
    }
    Ok(())
}

fn draw_flat(g: &Guard<'_>, page: FPDF_PAGE, inv: &Affine, notes: &ExportPage) -> Result<()> {
    let b = g.b;
    // SAFETY: new page objects are inserted into (and owned by) the page.
    unsafe {
        for mark in &notes.marks {
            for r in &mark.rects {
                let (x0, y0, x1, y1) = match mark.kind {
                    MarkKind::Highlight => (r[0], r[1], r[2], r[3]),
                    MarkKind::Underline => (r[0], r[3] - 1.2, r[2], r[3]),
                    MarkKind::Strikeout => {
                        let mid = (r[1] + r[3]) / 2.0;
                        (r[0], mid - 0.6, r[2], mid + 0.6)
                    }
                };
                let corners = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)];
                let p0 = inv.apply(corners[0].0, corners[0].1);
                let path = b.FPDFPageObj_CreateNewPath(p0.0 as f32, p0.1 as f32);
                for (x, y) in &corners[1..] {
                    let p = inv.apply(*x, *y);
                    b.FPDFPath_LineTo(path, p.0 as f32, p.1 as f32);
                }
                b.FPDFPath_Close(path);
                let Rgba(r, gg, bb, a) = mark.color;
                let alpha = if mark.kind == MarkKind::Highlight {
                    a
                } else {
                    255
                };
                b.FPDFPageObj_SetFillColor(path, r.into(), gg.into(), bb.into(), alpha.into());
                b.FPDFPath_SetDrawMode(path, FILL_WINDING, 0);
                if mark.kind == MarkKind::Highlight {
                    b.FPDFPageObj_SetBlendMode(path, "Multiply");
                }
                b.FPDFPage_InsertObject(page, path);
            }
        }
        for stroke in &notes.strokes {
            let pts: Vec<(f64, f64)> = stroke
                .outline
                .chunks_exact(2)
                .map(|p| inv.apply(f64::from(p[0]), f64::from(p[1])))
                .collect();
            let Some(first) = pts.first() else { continue };
            let path = b.FPDFPageObj_CreateNewPath(first.0 as f32, first.1 as f32);
            for p in &pts[1..] {
                b.FPDFPath_LineTo(path, p.0 as f32, p.1 as f32);
            }
            b.FPDFPath_Close(path);
            let Rgba(r, gg, bb, a) = stroke.color;
            b.FPDFPageObj_SetFillColor(path, r.into(), gg.into(), bb.into(), a.into());
            b.FPDFPath_SetDrawMode(path, FILL_WINDING, 0);
            if stroke.multiply {
                b.FPDFPageObj_SetBlendMode(path, "Multiply");
            }
            b.FPDFPage_InsertObject(page, path);
        }
        if b.FPDFPage_GenerateContent(page) == 0 {
            return Err(Error::InvalidArgument(
                "PDFium could not write the page content".into(),
            ));
        }
    }
    Ok(())
}

fn fmt(v: f64) -> String {
    let s = format!("{v:.2}");
    let s = s.trim_end_matches('0').trim_end_matches('.');
    if s == "-0" { "0".into() } else { s.to_owned() }
}

fn user_rect(inv: &Affine, r: [f64; 4]) -> FS_RECTF {
    let b = inv.map_box(r[0], r[1], r[2], r[3]);
    FS_RECTF {
        left: b[0] as f32,
        bottom: b[1] as f32,
        right: b[2] as f32,
        top: b[3] as f32,
    }
}

fn add_annotations(g: &Guard<'_>, page: FPDF_PAGE, inv: &Affine, notes: &ExportPage) {
    let b = g.b;
    // SAFETY: annotations are created on this page and closed after use.
    unsafe {
        for stroke in &notes.strokes {
            let outline: Vec<(f64, f64)> = stroke
                .outline
                .chunks_exact(2)
                .map(|p| inv.apply(f64::from(p[0]), f64::from(p[1])))
                .collect();
            if outline.len() < 3 {
                continue;
            }
            let (mut x0, mut y0, mut x1, mut y1) = (f64::MAX, f64::MAX, f64::MIN, f64::MIN);
            for (x, y) in &outline {
                x0 = x0.min(*x);
                y0 = y0.min(*y);
                x1 = x1.max(*x);
                y1 = y1.max(*y);
            }
            let annot = b.FPDFPage_CreateAnnot(page, ANNOT_INK);
            if annot.is_null() {
                continue;
            }
            let rect = FS_RECTF {
                left: x0 as f32,
                bottom: y0 as f32,
                right: x1 as f32,
                top: y1 as f32,
            };
            b.FPDFAnnot_SetRect(annot, &rect);
            let line: Vec<FS_POINTF> = stroke
                .centerline
                .iter()
                .map(|(x, y)| {
                    let p = inv.apply(*x, *y);
                    FS_POINTF {
                        x: p.0 as f32,
                        y: p.1 as f32,
                    }
                })
                .collect();
            if !line.is_empty() {
                b.FPDFAnnot_AddInkStroke(annot, line.as_ptr(), line.len() as _);
            }
            let Rgba(r, gg, bb, a) = stroke.color;
            b.FPDFAnnot_SetColor(annot, 0, r.into(), gg.into(), bb.into(), a.into());
            b.FPDFAnnot_SetBorder(annot, 0.0, 0.0, stroke.width as f32);
            b.FPDFAnnot_SetFlags(annot, FLAG_PRINT);
            let nm = wide(&stroke.id);
            b.FPDFAnnot_SetStringValue(annot, "NM", nm.as_ptr());
            // Our own appearance: the filled outline, so pressure shows.
            let mut ap = String::from("q ");
            if a < 255 {
                ap.push_str("/GS0 gs ");
            }
            ap.push_str(&format!(
                "{} {} {} rg ",
                fmt(f64::from(r) / 255.0),
                fmt(f64::from(gg) / 255.0),
                fmt(f64::from(bb) / 255.0)
            ));
            for (i, (x, y)) in outline.iter().enumerate() {
                ap.push_str(&format!(
                    "{} {} {} ",
                    fmt(*x),
                    fmt(*y),
                    if i == 0 { "m" } else { "l" }
                ));
            }
            ap.push_str("h f Q");
            if a == 255 {
                let ap = wide(&ap);
                b.FPDFAnnot_SetAP(annot, 0, ap.as_ptr());
            }
            b.FPDFPage_CloseAnnot(annot);
        }
        for mark in &notes.marks {
            let subtype = match mark.kind {
                MarkKind::Highlight => ANNOT_HIGHLIGHT,
                MarkKind::Underline => ANNOT_UNDERLINE,
                MarkKind::Strikeout => ANNOT_STRIKEOUT,
            };
            let annot = b.FPDFPage_CreateAnnot(page, subtype);
            if annot.is_null() {
                continue;
            }
            let (mut x0, mut y0, mut x1, mut y1) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
            for r in &mark.rects {
                let ur = user_rect(inv, *r);
                x0 = x0.min(ur.left);
                y0 = y0.min(ur.bottom);
                x1 = x1.max(ur.right);
                y1 = y1.max(ur.top);
                // Quad points: top left, top right, bottom left, bottom
                // right of the visible rectangle.
                let tl = inv.apply(r[0], r[1]);
                let tr = inv.apply(r[2], r[1]);
                let bl = inv.apply(r[0], r[3]);
                let br = inv.apply(r[2], r[3]);
                let quad = FS_QUADPOINTSF {
                    x1: tl.0 as f32,
                    y1: tl.1 as f32,
                    x2: tr.0 as f32,
                    y2: tr.1 as f32,
                    x3: bl.0 as f32,
                    y3: bl.1 as f32,
                    x4: br.0 as f32,
                    y4: br.1 as f32,
                };
                b.FPDFAnnot_AppendAttachmentPoints(annot, &quad);
            }
            let rect = FS_RECTF {
                left: x0,
                bottom: y0,
                right: x1,
                top: y1,
            };
            b.FPDFAnnot_SetRect(annot, &rect);
            let Rgba(r, gg, bb, a) = mark.color;
            b.FPDFAnnot_SetColor(annot, 0, r.into(), gg.into(), bb.into(), a.into());
            b.FPDFAnnot_SetFlags(annot, FLAG_PRINT);
            let nm = wide(&mark.id);
            b.FPDFAnnot_SetStringValue(annot, "NM", nm.as_ptr());
            if !mark.note.is_empty() {
                let contents = wide(&mark.note);
                b.FPDFAnnot_SetStringValue(annot, "Contents", contents.as_ptr());
            }
            b.FPDFPage_CloseAnnot(annot);
            if !mark.note.is_empty() && x0 < x1 {
                let note = b.FPDFPage_CreateAnnot(page, ANNOT_TEXT);
                if !note.is_null() {
                    let rect = FS_RECTF {
                        left: x0 - 22.0,
                        bottom: y1 - 20.0,
                        right: x0 - 2.0,
                        top: y1,
                    };
                    b.FPDFAnnot_SetRect(note, &rect);
                    b.FPDFAnnot_SetColor(note, 0, r.into(), gg.into(), bb.into(), 255);
                    let nm = wide(&format!("{}-note", mark.id));
                    b.FPDFAnnot_SetStringValue(note, "NM", nm.as_ptr());
                    let contents = wide(&mark.note);
                    b.FPDFAnnot_SetStringValue(note, "Contents", contents.as_ptr());
                    b.FPDFAnnot_SetFlags(note, FLAG_PRINT);
                    b.FPDFPage_CloseAnnot(note);
                }
            }
        }
    }
}
