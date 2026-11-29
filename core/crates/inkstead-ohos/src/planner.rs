// SPDX-License-Identifier: GPL-3.0-or-later

//! M4 notebook features beyond the canvas: planners and their computed
//! templates, stickers and assets, links on ink pages, whiteboards and
//! the vector PDF export.

// The file mirrors the UniFFI version line by line; conversions that are
// needed there (f32 to f64, Result types) are no-ops here.
#![allow(
    clippy::needless_question_mark,
    clippy::useless_conversion,
    clippy::map_identity,
    clippy::redundant_field_names
)]

use std::path::Path;

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;
use napi_ohos::bindgen_prelude::Buffer;

use crate::Js;

use crate::ink::{InkNotebook, Rect, invalid, lock, page_id};
use crate::{InkLibrary, LibraryItem, LinkRef, Selection};

/// A filled polygon (`x0, y0, x1, y1, ...` in pt) in `#RRGGBBAA`; `fill`
/// false means a 0.5 pt line along the points instead.
#[napi(object)]
pub struct ArtPath {
    pub outline: Vec<f64>,
    pub color: String,
    pub fill: bool,
}

/// A line of text. `x` is the anchor, `y` the baseline; `align` is
/// `start`, `center` or `end` in the writing direction.
#[napi(object)]
pub struct ArtText {
    pub x: f64,
    pub y: f64,
    pub size: f64,
    pub text: String,
    pub weight: u32,
    pub align: String,
    pub rtl: bool,
}

/// A tap target that opens another page of the notebook.
#[napi(object)]
pub struct Hotspot {
    pub rect: Rect,
    pub page_id: String,
}

/// The box of one day on a planner page, for the calendar layer.
#[napi(object)]
pub struct DaySlot {
    pub date: String,
    pub rect: Rect,
}

/// Vector art drawn under the ink (planner templates) or as a sticker.
#[napi(object)]
pub struct TemplateArt {
    pub paths: Vec<ArtPath>,
    pub texts: Vec<ArtText>,
    pub hotspots: Vec<Hotspot>,
    pub slots: Vec<DaySlot>,
}

fn rect(r: [f64; 4]) -> Rect {
    Rect {
        x: r[0],
        y: r[1],
        width: r[2],
        height: r[3],
    }
}

impl From<core::assets::art::TemplateArt> for TemplateArt {
    fn from(a: core::assets::art::TemplateArt) -> Self {
        TemplateArt {
            paths: a
                .paths
                .into_iter()
                .map(|p| ArtPath {
                    outline: p.outline.into_iter().map(f64::from).collect(),
                    color: p.color,
                    fill: p.fill,
                })
                .collect(),
            texts: a
                .texts
                .into_iter()
                .map(|t| ArtText {
                    x: t.x,
                    y: t.y,
                    size: t.size,
                    text: t.text,
                    weight: u32::from(t.weight),
                    align: t.align,
                    rtl: t.rtl,
                })
                .collect(),
            hotspots: a
                .hotspots
                .into_iter()
                .map(|h| Hotspot {
                    rect: rect(h.rect),
                    page_id: h.page_id,
                })
                .collect(),
            slots: a
                .slots
                .into_iter()
                .map(|s| DaySlot {
                    date: s.date,
                    rect: rect(s.rect),
                })
                .collect(),
        }
    }
}

/// What the planner builder asks for. `from`/`to`: `2027`, `2027-03` or
/// `2027-03-15`; `pages`: any of `year`, `month`, `week`, `day`;
/// `weekStart`: `monday`, `sunday` or `saturday`; `locale`: `en`, `nl` or
/// `ar`; `style`: `classic`, `warm` or `mono`; `paper`: `A4`, `A5` or
/// `Letter`; `weekLayout`: `rows` or `columns`.
#[napi(object)]
pub struct PlannerSpec {
    pub title: String,
    pub from: String,
    pub to: String,
    pub pages: Vec<String>,
    pub week_start: String,
    pub locale: String,
    pub hijri: bool,
    pub style: String,
    pub paper: String,
    pub week_layout: String,
}

impl From<PlannerSpec> for core::planner::PlannerSpec {
    fn from(s: PlannerSpec) -> Self {
        core::planner::PlannerSpec {
            title: s.title,
            from: s.from,
            to: s.to,
            pages: s.pages,
            week_start: s.week_start,
            locale: s.locale,
            hijri: s.hijri,
            style: s.style,
            paper: s.paper,
            week_layout: s.week_layout,
        }
    }
}

/// Where an ink link goes. `kind`: `page`, `note`, `document`, `web` or
/// `missing`; `page` is a document page from 0.
#[napi(object)]
pub struct LinkTarget {
    pub kind: String,
    pub path: String,
    pub page_id: Option<String>,
    pub heading: Option<String>,
    pub page: Option<u32>,
    pub url: Option<String>,
}

impl From<core::inklinks::LinkTarget> for LinkTarget {
    fn from(t: core::inklinks::LinkTarget) -> Self {
        LinkTarget {
            kind: t.kind,
            path: t.path,
            page_id: t.page_id,
            heading: t.heading,
            page: t.page,
            url: t.url,
        }
    }
}

#[napi(object)]
pub struct StickerPack {
    pub id: String,
    pub name: String,
    pub builtin: bool,
    pub hidden: bool,
}

impl From<core::stickers::StickerPack> for StickerPack {
    fn from(p: core::stickers::StickerPack) -> Self {
        StickerPack {
            id: p.id,
            name: p.name,
            builtin: p.builtin,
            hidden: p.hidden,
        }
    }
}

/// `kind`: `ink`, `svg` or `png`; `path` is the sticker's file.
#[napi(object)]
pub struct Sticker {
    pub id: String,
    pub name: String,
    pub keywords: Vec<String>,
    pub kind: String,
    pub path: String,
}

impl From<core::stickers::Sticker> for Sticker {
    fn from(s: core::stickers::Sticker) -> Self {
        Sticker {
            id: s.id,
            name: s.name,
            keywords: s.keywords,
            kind: s.kind,
            path: s.path,
        }
    }
}

/// A notebook's PDF export, every choice of the export sheet (flows 2 and 13).
#[napi(object)]
pub struct PdfExportOptions {
    pub page_ids: Vec<String>,
    pub layer_ids: Vec<String>,
    pub tape: bool,
    pub template: bool,
    pub bookmarks: bool,
    pub links: bool,
    pub recognized_text: bool,
}

impl PdfExportOptions {
    fn into_core(self) -> Result<core::pdf::notebook::PdfOptions> {
        Ok(core::pdf::notebook::PdfOptions {
            pages: self
                .page_ids
                .iter()
                .map(|p| page_id(p))
                .collect::<Result<Vec<_>>>()?,
            layers: self
                .layer_ids
                .iter()
                .map(|l| core::LayerId::parse(l).map_err(invalid))
                .collect::<Result<Vec<_>>>()?,
            tape: self.tape,
            template: self.template,
            bookmarks: self.bookmarks,
            links: self.links,
            recognized_text: self.recognized_text,
        })
    }
}

/// A notebook's image export: one PNG per chosen page; `dpi` 0 means 300.
#[napi(object)]
pub struct ImageExportOptions {
    pub page_ids: Vec<String>,
    pub layer_ids: Vec<String>,
    pub tape: bool,
    pub template: bool,
    pub dpi: u32,
}

impl ImageExportOptions {
    fn into_core(self) -> Result<core::pdf::notebook::ImageOptions> {
        Ok(core::pdf::notebook::ImageOptions {
            pages: self
                .page_ids
                .iter()
                .map(|p| page_id(p))
                .collect::<Result<Vec<_>>>()?,
            layers: self
                .layer_ids
                .iter()
                .map(|l| core::LayerId::parse(l).map_err(invalid))
                .collect::<Result<Vec<_>>>()?,
            tape: self.tape,
            template: self.template,
            dpi: self.dpi,
        })
    }
}

#[napi]
impl InkNotebook {
    #[napi]
    /// Stores a picture or sticker file once and returns its `src`
    /// (`assets/<hash>.<ext>`) for an image or sticker object.
    pub fn add_asset(&self, bytes: Buffer, ext: String) -> Result<String> {
        Ok(lock(&self.inner).add_asset(&bytes, &ext).js()?)
    }

    #[napi]
    /// The file of an asset `src`; it may still be on its way by sync.
    pub fn asset_path(&self, src: String) -> Result<String> {
        Ok(lock(&self.inner)
            .asset_path(&src)
            .js()?
            .to_string_lossy()
            .into_owned())
    }

    #[napi]
    /// Vector art of an ink or SVG asset in its own size; `None` for
    /// pictures and files that are not here yet.
    pub fn asset_art(&self, src: String) -> Option<TemplateArt> {
        lock(&self.inner).asset_art(&src).map(Into::into)
    }

    #[napi]
    /// Writes a vector PDF. Empty `page_ids` exports every page; empty
    /// `layer_ids` the layers visible on each page.
    pub fn export_pdf(
        &self,
        dest: String,
        page_ids: Vec<String>,
        layer_ids: Vec<String>,
        tape: bool,
    ) -> Result<()> {
        let pages = page_ids
            .iter()
            .map(|p| page_id(p))
            .collect::<Result<Vec<_>>>()?;
        let layers = layer_ids
            .iter()
            .map(|l| core::LayerId::parse(l).map_err(invalid))
            .collect::<Result<Vec<_>>>()?;
        let opts = core::pdf::notebook::PdfOptions {
            pages,
            layers,
            tape,
            ..Default::default()
        };
        Ok(lock(&self.inner).export_pdf(Path::new(&dest), &opts).js()?)
    }

    #[napi]
    /// exportPdf with every option of the export sheet.
    pub fn export_pdf_with(&self, dest: String, options: PdfExportOptions) -> Result<()> {
        let opts = options.into_core()?;
        Ok(lock(&self.inner).export_pdf(Path::new(&dest), &opts).js()?)
    }

    #[napi]
    /// One PNG per chosen page into `dest_dir`; returns the files.
    pub fn export_pngs(
        &self,
        dest_dir: String,
        options: ImageExportOptions,
    ) -> Result<Vec<String>> {
        let opts = options.into_core()?;
        let files = lock(&self.inner)
            .export_pngs(Path::new(&dest_dir), &opts)
            .js()?;
        Ok(files
            .into_iter()
            .map(|f| f.to_string_lossy().into_owned())
            .collect())
    }

    #[napi]
    /// The size in bytes of the PDF these options write.
    pub fn estimate_pdf_size(&self, options: PdfExportOptions) -> Result<f64> {
        let opts = options.into_core()?;
        Ok(lock(&self.inner).estimate_pdf_size(&opts).js()? as f64)
    }

    #[napi]
    /// The size of an image export, from its first page.
    pub fn estimate_png_size(&self, options: ImageExportOptions) -> Result<f64> {
        let opts = options.into_core()?;
        Ok(lock(&self.inner).estimate_png_size(&opts).js()? as f64)
    }

    #[napi]
    /// Copies a sticker into the notebook's assets and returns its `src`
    /// for a `sticker` object.
    pub fn place_sticker(&self, pack_id: String, sticker_id: String) -> Result<String> {
        Ok(lock(&self.inner)
            .place_sticker(&pack_id, &sticker_id)
            .js()?)
    }

    #[napi]
    /// The page of a planner for a date (`2027-03-15`, `2027-W11`,
    /// `2027-03`, `2027`): its own page or the closest page that holds it.
    pub fn planner_page(&self, date: String) -> Option<String> {
        lock(&self.inner).planner_page(&date)
    }

    #[napi]
    /// The computed template of a planner page; `None` for pages that
    /// draw a built-in template by name.
    pub fn template_art(&self, page_id: String) -> Option<TemplateArt> {
        let id = core::PageId::parse(&page_id).ok()?;
        lock(&self.inner).template_art(&id).map(Into::into)
    }
}

#[napi]
impl InkLibrary {
    #[napi]
    /// Resolves a link written on a page of the notebook at `from_path`.
    pub fn resolve_ink_link(&self, target: String, from_path: String) -> Result<LinkTarget> {
        Ok(self
            .inner
            .resolve_ink_link(&target, &from_path)
            .js()?
            .into())
    }

    #[napi]
    /// Notes and ink pages that link to one page of a notebook.
    pub fn page_backlinks(&self, notebook_path: String, page_id: String) -> Result<Vec<LinkRef>> {
        Ok(self
            .inner
            .page_backlinks(&notebook_path, &page_id)
            .js()?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    #[napi]
    /// Creates a notebook whose first page is an endless whiteboard.
    pub fn create_whiteboard(&self, parent: String, title: String) -> Result<LibraryItem> {
        Ok(self.inner.create_whiteboard(&parent, &title).js()?.into())
    }

    #[napi]
    /// Creates a planner notebook.
    pub fn create_planner(&self, parent: String, spec: PlannerSpec) -> Result<LibraryItem> {
        Ok(self
            .inner
            .create_planner(&parent, &spec.into())
            .js()?
            .into())
    }

    #[napi]
    /// Every sticker pack: built-in ones first, hidden ones included.
    pub fn sticker_packs(&self) -> Vec<StickerPack> {
        self.inner
            .sticker_packs()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    #[napi]
    /// Stickers of a pack (empty `pack_id`: all packs) whose name or
    /// keywords match `query` in `lang`.
    pub fn stickers(&self, pack_id: String, query: String, lang: String) -> Result<Vec<Sticker>> {
        Ok(self
            .inner
            .stickers(&pack_id, &query, &lang)
            .js()?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    #[napi]
    pub fn set_pack_hidden(&self, pack_id: String, hidden: bool) -> Result<()> {
        Ok(self.inner.set_pack_hidden(&pack_id, hidden).js()?)
    }

    #[napi]
    /// Writes a pack as a zip file.
    pub fn export_pack(&self, pack_id: String, dest: String) -> Result<()> {
        Ok(self.inner.export_pack(&pack_id, Path::new(&dest)).js()?)
    }

    #[napi]
    pub fn import_pack(&self, zip: String) -> Result<StickerPack> {
        Ok(self.inner.import_pack(Path::new(&zip)).js()?.into())
    }

    #[napi]
    /// Makes an ink sticker of a selection on a page.
    pub fn sticker_from_selection(
        &self,
        notebook_id: String,
        page_id: String,
        sel: Selection,
        name: String,
        pack_id: String,
    ) -> Result<Sticker> {
        let notebook = core::NotebookId::parse(&notebook_id)
            .map_err(invalid)
            .js()?;
        let page = self::page_id(&page_id).js()?;
        Ok(self
            .inner
            .sticker_from_selection(&notebook, &page, &sel.to_core(), &name, &pack_id)
            .js()?
            .into())
    }

    #[napi]
    /// Makes a sticker of a PNG picture.
    pub fn sticker_from_image(
        &self,
        png: Buffer,
        name: String,
        pack_id: String,
    ) -> Result<Sticker> {
        Ok(self
            .inner
            .sticker_from_image(&png, &name, &pack_id)
            .js()?
            .into())
    }

    #[napi]
    /// Vector art of an ink or SVG sticker, scaled to fit `size` pt.
    pub fn sticker_art(
        &self,
        pack_id: String,
        sticker_id: String,
        size: f64,
    ) -> Result<TemplateArt> {
        Ok(self
            .inner
            .sticker_art(&pack_id, &sticker_id, size)
            .js()?
            .into())
    }
}
