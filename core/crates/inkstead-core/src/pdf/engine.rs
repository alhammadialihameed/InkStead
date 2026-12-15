// SPDX-License-Identifier: GPL-3.0-or-later

//! PDFium, loaded at runtime through `pdfium-render`'s raw bindings.
//!
//! PDFium is not thread-safe, so every call goes through one global lock
//! ([`Engine::lock`]). Documents are plain handles that are only touched
//! while that lock is held.
//!
//! Coordinates: PDFium works in PDF user space (origin bottom left, y up,
//! before `/Rotate`). The core and the apps use the visible page: points
//! from the top left of the crop box after `/Rotate`, y down (DOC-02). Each
//! page has an [`Affine`] between the two, taken from `FPDF_PageToDevice`.

// `c_ulong` is 32 bits on some targets (armv7 Android), so the casts
// to u64 are needed there.
#![allow(clippy::unnecessary_cast)]

use std::ffi::c_void;
use std::path::{Path, PathBuf};
use std::pin::Pin;
use std::sync::{Mutex, MutexGuard};

use pdfium_render::prelude::{
    FPDF_ANNOTATION, FPDF_BOOKMARK, FPDF_DOCUMENT, FPDF_FORMFILLINFO, FPDF_FORMHANDLE, FPDF_PAGE,
    FPDF_TEXTPAGE, FPDF_WCHAR, FS_MATRIX, FS_POINTF, FS_RECTF, Pdfium, PdfiumLibraryBindings,
};

#[cfg(test)]
use super::test_library;
use crate::error::{Error, Result};

/// `FPDF_ERR_PASSWORD`.
const ERR_PASSWORD: u64 = 4;
/// `FPDFBitmap_BGRA`.
const BITMAP_BGRA: i32 = 4;
/// Render flags: `FPDF_ANNOT`.
const RENDER_ANNOT: i32 = 1;
/// `FPDF_ANNOT_WIDGET`.
pub(crate) const ANNOT_WIDGET: i32 = 20;
pub(crate) const FIELD_CHECKBOX: i32 = 2;
pub(crate) const FIELD_RADIO: i32 = 3;
pub(crate) const FIELD_TEXT: i32 = 6;
/// `FPDF_FORMFLAG_READONLY`.
const FIELD_READONLY: i32 = 1;

/// Permission bits of `FPDF_GetDocUserPermissions` (PDF 32000-1, table 22).
const PERM_MODIFY: u64 = 1 << 3;
const PERM_COPY: u64 = 1 << 4;
const PERM_ANNOTATE: u64 = 1 << 5;
const PERM_FILL: u64 = 1 << 8;

/// What the document's owner allows (PDF permissions). Inkstead never
/// changes the original, so these only matter for copying text (Q-DOC-6)
/// and for exports (DOC-06).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Permissions {
    pub copy: bool,
    pub modify: bool,
    pub annotate: bool,
    pub fill_forms: bool,
}

/// User space to visible page: `x' = a*x + c*y + e`, `y' = b*x + d*y + f`.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Affine {
    pub a: f64,
    pub b: f64,
    pub c: f64,
    pub d: f64,
    pub e: f64,
    pub f: f64,
}

impl Affine {
    pub fn apply(&self, x: f64, y: f64) -> (f64, f64) {
        (
            self.a * x + self.c * y + self.e,
            self.b * x + self.d * y + self.f,
        )
    }

    pub fn inverse(&self) -> Affine {
        let det = self.a * self.d - self.b * self.c;
        let det = if det.abs() < 1e-12 { 1.0 } else { det };
        let a = self.d / det;
        let b = -self.b / det;
        let c = -self.c / det;
        let d = self.a / det;
        Affine {
            a,
            b,
            c,
            d,
            e: -(a * self.e + c * self.f),
            f: -(b * self.e + d * self.f),
        }
    }

    /// The box around a rectangle given by two corners, mapped.
    pub fn map_box(&self, x0: f64, y0: f64, x1: f64, y1: f64) -> [f64; 4] {
        let pts = [
            self.apply(x0, y0),
            self.apply(x1, y0),
            self.apply(x0, y1),
            self.apply(x1, y1),
        ];
        let mut out = [f64::MAX, f64::MAX, f64::MIN, f64::MIN];
        for (x, y) in pts {
            out[0] = out[0].min(x);
            out[1] = out[1].min(y);
            out[2] = out[2].max(x);
            out[3] = out[3].max(y);
        }
        out
    }
}

/// The loaded PDFium library.
pub(crate) struct Engine {
    bindings: Box<dyn PdfiumLibraryBindings>,
    lock: Mutex<()>,
}

/// The engine while the global lock is held.
pub(crate) struct Guard<'a> {
    pub(crate) b: &'a dyn PdfiumLibraryBindings,
    _lock: MutexGuard<'a, ()>,
}

static ENGINE: Mutex<Option<&'static Engine>> = Mutex::new(None);
static LIBRARY_PATH: Mutex<Option<PathBuf>> = Mutex::new(None);

/// Tells the core where the PDFium library is (the app bundle on iPad, for
/// example): then it is only loaded from there. Takes effect if PDFium is
/// not loaded yet.
pub fn set_library_path(path: Option<PathBuf>) {
    *LIBRARY_PATH.lock().unwrap_or_else(|e| e.into_inner()) = path;
}

/// Where PDFium is looked for when no path is set depends on this.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Platform {
    Android,
    /// Also iPad apps on a Mac, and Apple's other devices.
    Ios,
    Mac,
    Other,
}

impl Platform {
    fn current() -> Platform {
        if cfg!(target_os = "android") {
            Platform::Android
        } else if cfg!(target_os = "macos") {
            Platform::Mac
        } else if cfg!(target_vendor = "apple") {
            Platform::Ios
        } else {
            Platform::Other
        }
    }
}

/// The path the app set. The core's own tests use `INKSTEAD_PDFIUM` when
/// there is none. Nothing else reads that variable: whoever starts the app
/// could name any library in it.
fn given_path() -> Option<PathBuf> {
    LIBRARY_PATH
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .clone()
        .or_else(test_library)
}

#[cfg(not(test))]
fn test_library() -> Option<PathBuf> {
    None
}

/// The libraries to try, in order: only the `given` one when there is one.
fn candidates(given: Option<PathBuf>, platform: Platform) -> Vec<PathBuf> {
    if let Some(path) = given {
        return vec![path];
    }
    let mut out = Vec::new();
    // By name: the app's own library folder (Android jniLibs), then the
    // system search path. Not on iOS, where the app brings its own.
    if platform != Platform::Ios {
        out.push(PathBuf::from(Pdfium::pdfium_platform_library_name()));
    }
    if matches!(platform, Platform::Ios | Platform::Mac) {
        out.push(PathBuf::from("@rpath/PDFium.framework/PDFium"));
        out.push(PathBuf::from(
            "@executable_path/Frameworks/PDFium.framework/PDFium",
        ));
        out.push(PathBuf::from("@executable_path/Frameworks/libpdfium.dylib"));
    }
    out
}

/// Loads the first of `paths` that is PDFium.
fn bind(paths: &[PathBuf]) -> Result<Box<dyn PdfiumLibraryBindings>> {
    let mut errors = Vec::new();
    for path in paths {
        match Pdfium::bind_to_library(path) {
            Ok(bindings) => return Ok(bindings),
            Err(e) => errors.push(format!("{}: {e}", path.display())),
        }
    }
    Err(Error::InvalidArgument(format!(
        "the PDF engine (PDFium) could not be loaded ({})",
        errors.join("; ")
    )))
}

impl Engine {
    /// The engine, loading PDFium the first time.
    pub(crate) fn get() -> Result<&'static Engine> {
        let mut slot = ENGINE.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(engine) = *slot {
            return Ok(engine);
        }
        let bindings = bind(&candidates(given_path(), Platform::current()))?;
        // SAFETY: called once, before any other PDFium call.
        unsafe { bindings.FPDF_InitLibrary() };
        let engine: &'static Engine = Box::leak(Box::new(Engine {
            bindings,
            lock: Mutex::new(()),
        }));
        *slot = Some(engine);
        Ok(engine)
    }

    pub(crate) fn lock(&self) -> Guard<'_> {
        Guard {
            b: self.bindings.as_ref(),
            _lock: self.lock.lock().unwrap_or_else(|e| e.into_inner()),
        }
    }
}

/// True when PDFium can be loaded.
pub fn available() -> bool {
    Engine::get().is_ok()
}

/// Reads a UTF-16LE string from a PDFium "fill this buffer" call that
/// returns its length in bytes (terminator included).
pub(crate) fn read_wide(mut call: impl FnMut(*mut c_void, u64) -> u64) -> String {
    let len = call(std::ptr::null_mut(), 0);
    if len < 2 {
        return String::new();
    }
    let mut buf = vec![0u16; (len as usize).div_ceil(2)];
    call(buf.as_mut_ptr().cast(), len);
    let end = buf.iter().position(|&c| c == 0).unwrap_or(buf.len());
    String::from_utf16_lossy(&buf[..end])
}

/// Same for calls that take an `FPDF_WCHAR` buffer.
pub(crate) fn read_wchar(mut call: impl FnMut(*mut FPDF_WCHAR, u64) -> u64) -> String {
    read_wide(|ptr, len| call(ptr.cast(), len))
}

/// A NUL-terminated UTF-16 string for PDFium.
pub(crate) fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain(std::iter::once(0)).collect()
}

/// An open PDF. Only used while the engine lock is held.
pub(crate) struct RawDoc {
    pub(crate) doc: FPDF_DOCUMENT,
    form: Option<FormEnv>,
}

// SAFETY: the handle is only used while the engine lock is held.
unsafe impl Send for RawDoc {}
unsafe impl Sync for RawDoc {}

struct FormEnv {
    // PDFium keeps a pointer to this struct until the environment is left.
    _info: Pin<Box<FPDF_FORMFILLINFO>>,
    handle: FPDF_FORMHANDLE,
}

fn form_info() -> Pin<Box<FPDF_FORMFILLINFO>> {
    Box::pin(FPDF_FORMFILLINFO {
        version: 2,
        Release: None,
        FFI_Invalidate: None,
        FFI_OutputSelectedRect: None,
        FFI_SetCursor: None,
        FFI_SetTimer: None,
        FFI_KillTimer: None,
        FFI_GetLocalTime: None,
        FFI_OnChange: None,
        FFI_GetPage: None,
        FFI_GetCurrentPage: None,
        FFI_GetRotation: None,
        FFI_ExecuteNamedAction: None,
        FFI_SetTextFieldFocus: None,
        FFI_DoURIAction: None,
        FFI_DoGoToAction: None,
        m_pJsPlatform: std::ptr::null_mut(),
        xfa_disabled: 1,
        FFI_DisplayCaret: None,
        FFI_GetCurrentPageIndex: None,
        FFI_SetCurrentPage: None,
        FFI_GotoURL: None,
        FFI_GetPageViewRect: None,
        FFI_PageEvent: None,
        FFI_PopupMenu: None,
        FFI_OpenFile: None,
        FFI_EmailTo: None,
        FFI_UploadTo: None,
        FFI_GetPlatform: None,
        FFI_GetLanguage: None,
        FFI_DownloadFromURL: None,
        FFI_PostRequestURL: None,
        FFI_PutRequestURL: None,
        FFI_OnFocusChange: None,
        FFI_DoURIActionWithKeyboardModifier: None,
    })
}

/// One loaded page. Closed when dropped.
pub(crate) struct RawPage<'g> {
    g: &'g Guard<'g>,
    pub(crate) page: FPDF_PAGE,
    pub(crate) form: FPDF_FORMHANDLE,
}

impl Drop for RawPage<'_> {
    fn drop(&mut self) {
        // SAFETY: handles from FPDF_LoadPage and the document's form.
        unsafe {
            if !self.form.is_null() {
                self.g.b.FORM_OnBeforeClosePage(self.page, self.form);
            }
            self.g.b.FPDF_ClosePage(self.page);
        }
    }
}

/// A text page. Closed when dropped.
pub(crate) struct RawText<'g> {
    g: &'g Guard<'g>,
    pub(crate) text: FPDF_TEXTPAGE,
}

impl Drop for RawText<'_> {
    fn drop(&mut self) {
        // SAFETY: handle from FPDFText_LoadPage.
        unsafe { self.g.b.FPDFText_ClosePage(self.text) };
    }
}

/// A character on a page with its box in visible page points
/// (`[x0, y0, x1, y1]`), `None` for characters PDFium generated (line
/// breaks) or without a box.
#[derive(Clone, Debug)]
pub(crate) struct PageChar {
    pub ch: char,
    pub bbox: Option<[f64; 4]>,
    /// PDFium inserted it (a line break or a space between words).
    #[allow(dead_code)]
    pub generated: bool,
}

/// An outline entry: title, depth (0 = top) and the page index.
pub(crate) struct RawOutline {
    pub title: String,
    pub level: u8,
    pub page: Option<u32>,
}

/// A form field widget as PDFium reports it, in visible page points.
pub(crate) struct RawField {
    pub name: String,
    pub kind: i32,
    pub rect: [f64; 4],
    pub value: String,
    pub export_value: String,
    pub checked: bool,
    pub read_only: bool,
}

impl RawDoc {
    pub(crate) fn open(g: &Guard<'_>, path: &Path, password: Option<&str>) -> Result<RawDoc> {
        let Some(path_str) = path.to_str() else {
            return Err(Error::InvalidArgument(format!(
                "{} is not a valid UTF-8 path",
                path.display()
            )));
        };
        // SAFETY: plain PDFium calls with valid arguments.
        let doc = unsafe { g.b.FPDF_LoadDocument(path_str, password) };
        if doc.is_null() {
            let code = unsafe { g.b.FPDF_GetLastError() } as u64;
            return Err(match code {
                ERR_PASSWORD if password.is_some() => Error::PdfPasswordIncorrect,
                ERR_PASSWORD => Error::PdfPasswordRequired,
                2 => Error::NotFound(path.display().to_string()),
                _ => Error::Format {
                    path: path.to_owned(),
                    message: "this file is damaged or is not a PDF".into(),
                },
            });
        }
        Ok(RawDoc { doc, form: None })
    }

    pub(crate) fn close(mut self, g: &Guard<'_>) {
        self.close_in(g);
    }

    fn close_in(&mut self, g: &Guard<'_>) {
        // SAFETY: handles created by this struct.
        unsafe {
            if let Some(form) = self.form.take() {
                g.b.FPDFDOC_ExitFormFillEnvironment(form.handle);
            }
            if !self.doc.is_null() {
                g.b.FPDF_CloseDocument(self.doc);
                self.doc = std::ptr::null_mut();
            }
        }
    }

    /// The form environment, set up on first use. Null when the PDF has no
    /// form.
    pub(crate) fn form(&mut self, g: &Guard<'_>) -> FPDF_FORMHANDLE {
        if self.form.is_none() {
            let mut info = form_info();
            // SAFETY: `info` is pinned and lives as long as the environment.
            let handle = unsafe {
                g.b.FPDFDOC_InitFormFillEnvironment(
                    self.doc,
                    std::ptr::from_mut(Pin::as_mut(&mut info).get_mut()),
                )
            };
            self.form = Some(FormEnv {
                _info: info,
                handle,
            });
        }
        self.form
            .as_ref()
            .map_or(std::ptr::null_mut(), |f| f.handle)
    }

    pub(crate) fn page_count(&self, g: &Guard<'_>) -> u32 {
        // SAFETY: valid document handle.
        unsafe { g.b.FPDF_GetPageCount(self.doc) }.max(0) as u32
    }

    pub(crate) fn load_page<'g>(
        &self,
        g: &'g Guard<'g>,
        page: u32,
        form: FPDF_FORMHANDLE,
    ) -> Result<RawPage<'g>> {
        // SAFETY: valid document handle.
        let handle = unsafe { g.b.FPDF_LoadPage(self.doc, page as i32) };
        if handle.is_null() {
            return Err(Error::NotFound(format!("page {page}")));
        }
        if !form.is_null() {
            // SAFETY: page and form of this document.
            unsafe { g.b.FORM_OnAfterLoadPage(handle, form) };
        }
        Ok(RawPage {
            g,
            page: handle,
            form,
        })
    }

    pub(crate) fn permissions(&self, g: &Guard<'_>) -> Permissions {
        // SAFETY: valid document handle.
        let (perm, revision) = unsafe {
            (
                // Shared readers must never inherit an owner session's extra rights.
                g.b.FPDF_GetDocUserPermissions(self.doc) as u64,
                g.b.FPDF_GetSecurityHandlerRevision(self.doc),
            )
        };
        if revision < 0 {
            return Permissions {
                copy: true,
                modify: true,
                annotate: true,
                fill_forms: true,
            };
        }
        // Revision 2 has no separate fill-forms bit: annotating covers it.
        let fill = if revision >= 3 {
            perm & PERM_FILL != 0
        } else {
            perm & PERM_ANNOTATE != 0
        };
        Permissions {
            copy: perm & PERM_COPY != 0,
            modify: perm & PERM_MODIFY != 0,
            annotate: perm & PERM_ANNOTATE != 0,
            fill_forms: fill,
        }
    }

    pub(crate) fn meta(&self, g: &Guard<'_>, tag: &str) -> String {
        read_wide(|buf, len| {
            // SAFETY: buffer of `len` bytes or null with 0.
            unsafe { g.b.FPDF_GetMetaText(self.doc, tag, buf, len as _) as u64 }
        })
    }

    /// `/ViewerPreferences /Direction /R2L`.
    pub(crate) fn is_rtl(&self, g: &Guard<'_>) -> bool {
        let mut buf = [0u8; 16];
        // SAFETY: buffer of 16 bytes.
        let len = unsafe {
            g.b.FPDF_VIEWERREF_GetName(self.doc, "Direction", buf.as_mut_ptr().cast(), 16)
        } as usize;
        len > 1 && &buf[..len.min(16) - 1] == b"R2L"
    }

    pub(crate) fn page_label(&self, g: &Guard<'_>, page: u32) -> String {
        read_wide(|buf, len| {
            // SAFETY: buffer of `len` bytes or null with 0.
            unsafe { g.b.FPDF_GetPageLabel(self.doc, page as i32, buf, len as _) as u64 }
        })
    }

    pub(crate) fn outline(&self, g: &Guard<'_>, limit: usize) -> Vec<RawOutline> {
        let mut out = Vec::new();
        let mut seen = std::collections::HashSet::new();
        self.outline_level(g, std::ptr::null_mut(), 0, limit, &mut seen, &mut out);
        out
    }

    fn outline_level(
        &self,
        g: &Guard<'_>,
        parent: FPDF_BOOKMARK,
        level: u8,
        limit: usize,
        seen: &mut std::collections::HashSet<usize>,
        out: &mut Vec<RawOutline>,
    ) {
        if level > 32 {
            return;
        }
        // SAFETY: bookmark handles come from PDFium for this document.
        let mut child = unsafe { g.b.FPDFBookmark_GetFirstChild(self.doc, parent) };
        while !child.is_null() && out.len() < limit {
            // Damaged outlines can loop.
            if !seen.insert(child as usize) {
                break;
            }
            let title = read_wide(|buf, len| unsafe {
                g.b.FPDFBookmark_GetTitle(child, buf, len as _) as u64
            });
            let mut dest = unsafe { g.b.FPDFBookmark_GetDest(self.doc, child) };
            if dest.is_null() {
                let action = unsafe { g.b.FPDFBookmark_GetAction(child) };
                if !action.is_null() {
                    // PDFACTION_GOTO is 1.
                    let kind = unsafe { g.b.FPDFAction_GetType(action) };
                    if kind == 1 {
                        dest = unsafe { g.b.FPDFAction_GetDest(self.doc, action) };
                    }
                }
            }
            let page = if dest.is_null() {
                None
            } else {
                let index = unsafe { g.b.FPDFDest_GetDestPageIndex(self.doc, dest) };
                (index >= 0).then_some(index as u32)
            };
            out.push(RawOutline {
                title: title.trim().to_owned(),
                level,
                page,
            });
            self.outline_level(g, child, level.saturating_add(1), limit, seen, out);
            child = unsafe { g.b.FPDFBookmark_GetNextSibling(self.doc, child) };
        }
    }
}

impl Drop for RawDoc {
    fn drop(&mut self) {
        if self.doc.is_null() {
            return;
        }
        if let Ok(engine) = Engine::get() {
            let g = engine.lock();
            self.close_in(&g);
        }
    }
}

impl<'g> RawPage<'g> {
    /// The visible size in points.
    pub(crate) fn size(&self) -> (f64, f64) {
        // SAFETY: valid page handle.
        unsafe {
            (
                f64::from(self.g.b.FPDF_GetPageWidthF(self.page)),
                f64::from(self.g.b.FPDF_GetPageHeightF(self.page)),
            )
        }
    }

    /// The visible size. On a loaded page PDFium's width and height already
    /// follow `/Rotate`, like its display matrix (used for `to_visible` and
    /// rendering).
    pub(crate) fn visible_size(&self) -> (f64, f64) {
        self.size()
    }

    /// User space to visible page points.
    pub(crate) fn to_visible(&self) -> Affine {
        let (w, h) = self.size();
        // Device units of 1/100 pt keep the integer rounding small.
        let (sx, sy) = ((w * 100.0).round().max(1.0), (h * 100.0).round().max(1.0));
        let dev = |x: f64, y: f64| -> (f64, f64) {
            let (mut dx, mut dy) = (0i32, 0i32);
            // SAFETY: valid page handle and out pointers.
            unsafe {
                self.g.b.FPDF_PageToDevice(
                    self.page, 0, 0, sx as i32, sy as i32, 0, x, y, &mut dx, &mut dy,
                );
            }
            (f64::from(dx) * w / sx, f64::from(dy) * h / sy)
        };
        let o = dev(0.0, 0.0);
        let px = dev(1000.0, 0.0);
        let py = dev(0.0, 1000.0);
        Affine {
            a: (px.0 - o.0) / 1000.0,
            b: (px.1 - o.1) / 1000.0,
            c: (py.0 - o.0) / 1000.0,
            d: (py.1 - o.1) / 1000.0,
            e: o.0,
            f: o.1,
        }
    }

    pub(crate) fn text(&self) -> Result<RawText<'g>> {
        // SAFETY: valid page handle.
        let text = unsafe { self.g.b.FPDFText_LoadPage(self.page) };
        if text.is_null() {
            return Err(Error::InvalidArgument(
                "PDFium could not read the page text".into(),
            ));
        }
        Ok(RawText { g: self.g, text })
    }

    /// Every character with its box in visible points.
    pub(crate) fn chars(&self) -> Result<Vec<PageChar>> {
        let xf = self.to_visible();
        let text = self.text()?;
        let b = self.g.b;
        // SAFETY: valid text page handle; indexes below the count.
        let count = unsafe { b.FPDFText_CountChars(text.text) }.max(0);
        let mut out = Vec::with_capacity(count as usize);
        let mut pending_high: Option<u32> = None;
        for i in 0..count {
            let code = unsafe { b.FPDFText_GetUnicode(text.text, i) };
            let generated = unsafe { b.FPDFText_IsGenerated(text.text, i) } == 1;
            let ch = if (0xD800..0xDC00).contains(&code) {
                pending_high = Some(code);
                continue;
            } else if (0xDC00..0xE000).contains(&code) {
                match pending_high.take() {
                    Some(high) => {
                        char::from_u32(0x10000 + ((high - 0xD800) << 10) + (code - 0xDC00))
                    }
                    None => None,
                }
            } else {
                char::from_u32(code)
            };
            let Some(ch) = ch else { continue };
            let mut r = FS_RECTF {
                left: 0.0,
                top: 0.0,
                right: 0.0,
                bottom: 0.0,
            };
            let has_box = !generated
                && unsafe { b.FPDFText_GetLooseCharBox(text.text, i, &mut r) } != 0
                && (r.right - r.left).abs() > 0.0;
            let bbox = has_box.then(|| {
                xf.map_box(
                    f64::from(r.left),
                    f64::from(r.bottom),
                    f64::from(r.right),
                    f64::from(r.top),
                )
            });
            out.push(PageChar {
                ch,
                bbox,
                generated,
            });
        }
        Ok(out)
    }

    /// The page's form field widgets.
    pub(crate) fn fields(&self) -> Vec<RawField> {
        if self.form.is_null() {
            return Vec::new();
        }
        let b = self.g.b;
        let xf = self.to_visible();
        let mut out = Vec::new();
        // SAFETY: page and form handles of this document; annotations are
        // closed after use.
        let count = unsafe { b.FPDFPage_GetAnnotCount(self.page) };
        for i in 0..count {
            let annot = unsafe { b.FPDFPage_GetAnnot(self.page, i) };
            if annot.is_null() {
                continue;
            }
            if unsafe { b.FPDFAnnot_GetSubtype(annot) } == ANNOT_WIDGET {
                let kind = unsafe { b.FPDFAnnot_GetFormFieldType(self.form, annot) };
                if matches!(kind, FIELD_CHECKBOX | FIELD_RADIO | FIELD_TEXT) {
                    out.push(self.field(annot, kind, &xf));
                }
            }
            unsafe { b.FPDFPage_CloseAnnot(annot) };
        }
        out
    }

    fn field(&self, annot: FPDF_ANNOTATION, kind: i32, xf: &Affine) -> RawField {
        let b = self.g.b;
        let form = self.form;
        // SAFETY: valid annotation and form handles; buffers sized by
        // PDFium's first call.
        let name = read_wchar(|buf, len| unsafe {
            b.FPDFAnnot_GetFormFieldName(form, annot, buf, len as _) as u64
        });
        let value = read_wchar(|buf, len| unsafe {
            b.FPDFAnnot_GetFormFieldValue(form, annot, buf, len as _) as u64
        });
        let export_value = read_wchar(|buf, len| unsafe {
            b.FPDFAnnot_GetFormFieldExportValue(form, annot, buf, len as _) as u64
        });
        let checked = unsafe { b.FPDFAnnot_IsChecked(form, annot) } != 0;
        let flags = unsafe { b.FPDFAnnot_GetFormFieldFlags(form, annot) };
        let mut r = FS_RECTF {
            left: 0.0,
            top: 0.0,
            right: 0.0,
            bottom: 0.0,
        };
        unsafe { b.FPDFAnnot_GetRect(annot, &mut r) };
        RawField {
            name,
            kind,
            rect: xf.map_box(
                f64::from(r.left),
                f64::from(r.bottom),
                f64::from(r.right),
                f64::from(r.top),
            ),
            value,
            export_value,
            checked,
            read_only: flags & FIELD_READONLY != 0,
        }
    }

    /// Renders the part `clip` (visible points) at `scale` pixels per
    /// point. Returns RGBA pixels, width and height.
    pub(crate) fn render(&self, scale: f64, clip: [f64; 4]) -> Result<(Vec<u8>, u32, u32)> {
        let b = self.g.b;
        let width = ((clip[2] - clip[0]) * scale).round().max(1.0) as i32;
        let height = ((clip[3] - clip[1]) * scale).round().max(1.0) as i32;
        if i64::from(width) * i64::from(height) > 80_000_000 {
            return Err(Error::InvalidArgument(
                "the image would be too large; use a smaller scale or a tile".into(),
            ));
        }
        // SAFETY: bitmap created and destroyed here; the buffer is read
        // while it lives.
        unsafe {
            let bitmap = b.FPDFBitmap_CreateEx(width, height, BITMAP_BGRA, std::ptr::null_mut(), 0);
            if bitmap.is_null() {
                return Err(Error::InvalidArgument(
                    "PDFium could not allocate the image".into(),
                ));
            }
            b.FPDFBitmap_FillRect(bitmap, 0, 0, width, height, 0xFFFF_FFFF);
            let m = FS_MATRIX {
                a: scale as f32,
                b: 0.0,
                c: 0.0,
                d: scale as f32,
                e: (-clip[0] * scale) as f32,
                f: (-clip[1] * scale) as f32,
            };
            let rect = FS_RECTF {
                left: 0.0,
                top: 0.0,
                right: width as f32,
                bottom: height as f32,
            };
            b.FPDF_RenderPageBitmapWithMatrix(bitmap, self.page, &m, &rect, RENDER_ANNOT);
            if !self.form.is_null() {
                let (w, h) = self.size();
                b.FPDF_FFLDraw(
                    self.form,
                    bitmap,
                    self.page,
                    (-clip[0] * scale).round() as i32,
                    (-clip[1] * scale).round() as i32,
                    (w * scale).round() as i32,
                    (h * scale).round() as i32,
                    0,
                    RENDER_ANNOT,
                );
            }
            let stride = b.FPDFBitmap_GetStride(bitmap) as usize;
            let buf = b.FPDFBitmap_GetBuffer(bitmap) as *const u8;
            let mut rgba = Vec::with_capacity(width as usize * height as usize * 4);
            for y in 0..height as usize {
                let row = std::slice::from_raw_parts(buf.add(y * stride), width as usize * 4);
                for px in row.chunks_exact(4) {
                    rgba.extend_from_slice(&[px[2], px[1], px[0], 255]);
                }
            }
            b.FPDFBitmap_Destroy(bitmap);
            Ok((rgba, width as u32, height as u32))
        }
    }

    /// The widget of field `name` at the center of `rect` (visible points),
    /// if PDFium finds one there.
    pub(crate) fn field_at(&self, rect: [f64; 4]) -> Option<(FPDF_ANNOTATION, (f64, f64))> {
        if self.form.is_null() {
            return None;
        }
        let inv = self.to_visible().inverse();
        let (x, y) = inv.apply((rect[0] + rect[2]) / 2.0, (rect[1] + rect[3]) / 2.0);
        let point = FS_POINTF {
            x: x as f32,
            y: y as f32,
        };
        // SAFETY: valid form and page handles.
        let annot = unsafe {
            self.g
                .b
                .FPDFAnnot_GetFormFieldAtPoint(self.form, self.page, &point)
        };
        (!annot.is_null()).then_some((annot, (x, y)))
    }

    pub(crate) fn guard(&self) -> &'g Guard<'g> {
        self.g
    }
}

/// Encodes RGBA pixels as PNG.
pub(crate) fn png(rgba: &[u8], width: u32, height: u32) -> Result<Vec<u8>> {
    let mut out = Vec::new();
    {
        let mut enc = png::Encoder::new(&mut out, width, height);
        enc.set_color(png::ColorType::Rgba);
        enc.set_depth(png::BitDepth::Eight);
        enc.set_compression(png::Compression::Fast);
        let mut writer = enc
            .write_header()
            .map_err(|e| Error::InvalidArgument(format!("PNG: {e}")))?;
        writer
            .write_image_data(rgba)
            .map_err(|e| Error::InvalidArgument(format!("PNG: {e}")))?;
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_given_library_is_the_only_one_tried() {
        let given = PathBuf::from("/app/Frameworks/PDFium.framework/PDFium");
        for platform in [
            Platform::Android,
            Platform::Ios,
            Platform::Mac,
            Platform::Other,
        ] {
            let paths = candidates(Some(given.clone()), platform);
            assert_eq!(paths, std::slice::from_ref(&given), "{platform:?}");
        }
        // When it can't be loaded, the error names it.
        let dir = tempfile::tempdir().unwrap();
        for (name, content) in [("missing", None), ("no-library", Some("text"))] {
            let path = dir.path().join(name);
            if let Some(content) = content {
                std::fs::write(&path, content).unwrap();
            }
            let paths = candidates(Some(path.clone()), Platform::current());
            let error = bind(&paths).err().unwrap().to_string();
            let start = "the PDF engine (PDFium) could not be loaded (";
            assert!(error.contains(start), "{error}");
            assert!(error.contains(path.to_str().unwrap()), "{error}");
        }
    }

    #[test]
    fn without_one_each_platform_tries_its_own() {
        let name = PathBuf::from(Pdfium::pdfium_platform_library_name());
        let bundle = [
            "@rpath/PDFium.framework/PDFium",
            "@executable_path/Frameworks/PDFium.framework/PDFium",
            "@executable_path/Frameworks/libpdfium.dylib",
        ]
        .map(PathBuf::from);
        assert_eq!(
            candidates(None, Platform::Android),
            std::slice::from_ref(&name)
        );
        assert_eq!(
            candidates(None, Platform::Other),
            std::slice::from_ref(&name)
        );
        assert_eq!(candidates(None, Platform::Ios), bundle);
        let mac = candidates(None, Platform::Mac);
        assert_eq!((&mac[0], &mac[1..]), (&name, &bundle[..]));
    }
}
