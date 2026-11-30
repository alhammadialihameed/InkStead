// SPDX-License-Identifier: GPL-3.0-or-later

//! M4 notebook features beyond the canvas: planners and their computed
//! templates, stickers and assets, links on ink pages, whiteboards and
//! the vector PDF export.

use std::path::Path;

use inkstead_core as core;

use crate::ink::{InkNotebook, Rect, invalid, lock, page_id};
use crate::{InkLibrary, InksteadError, LibraryItem, LinkRef, Selection};

/// A filled polygon (`x0, y0, x1, y1, ...` in pt) in `#RRGGBBAA`; `fill`
/// false means a 0.5 pt line along the points instead.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct ArtPath {
    pub outline: Vec<f32>,
    pub color: String,
    pub fill: bool,
}

/// A line of text. `x` is the anchor, `y` the baseline; `align` is
/// `start`, `center` or `end` in the writing direction.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct ArtText {
    pub x: f32,
    pub y: f32,
    pub size: f32,
    pub text: String,
    pub weight: u16,
    pub align: String,
    pub rtl: bool,
}

/// A tap target that opens another page of the notebook.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct Hotspot {
    pub rect: Rect,
    pub page_id: String,
}

/// The box of one day on a planner page, for the calendar layer.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct DaySlot {
    pub date: String,
    pub rect: Rect,
}

/// Vector art drawn under the ink (planner templates) or as a sticker.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct TemplateArt {
    pub paths: Vec<ArtPath>,
    pub texts: Vec<ArtText>,
    pub hotspots: Vec<Hotspot>,
    pub slots: Vec<DaySlot>,
}

fn rect(r: [f64; 4]) -> Rect {
    Rect {
        x: r[0] as f32,
        y: r[1] as f32,
        width: r[2] as f32,
        height: r[3] as f32,
    }
}

impl From<core::assets::art::TemplateArt> for TemplateArt {
    fn from(a: core::assets::art::TemplateArt) -> Self {
        TemplateArt {
            paths: a
                .paths
                .into_iter()
                .map(|p| ArtPath {
                    outline: p.outline,
                    color: p.color,
                    fill: p.fill,
                })
                .collect(),
            texts: a
                .texts
                .into_iter()
                .map(|t| ArtText {
                    x: t.x as f32,
                    y: t.y as f32,
                    size: t.size as f32,
                    text: t.text,
                    weight: t.weight,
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
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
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
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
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

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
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
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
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

/// A notebook's PDF export, every choice of the export sheet (flows 2 and 13). Empty `page_ids`:
/// every page; empty `layer_ids`: the layers visible on each page.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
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
    fn into_core(self) -> Result<core::pdf::notebook::PdfOptions, InksteadError> {
        Ok(core::pdf::notebook::PdfOptions {
            pages: self
                .page_ids
                .iter()
                .map(|p| page_id(p))
                .collect::<Result<Vec<_>, _>>()?,
            layers: self
                .layer_ids
                .iter()
                .map(|l| core::LayerId::parse(l).map_err(invalid))
                .collect::<Result<Vec<_>, _>>()?,
            tape: self.tape,
            template: self.template,
            bookmarks: self.bookmarks,
            links: self.links,
            recognized_text: self.recognized_text,
        })
    }
}

/// A notebook's image export: one PNG per chosen page. `dpi` 0 means 300.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct ImageExportOptions {
    pub page_ids: Vec<String>,
    pub layer_ids: Vec<String>,
    pub tape: bool,
    pub template: bool,
    pub dpi: u32,
}

impl ImageExportOptions {
    fn into_core(self) -> Result<core::pdf::notebook::ImageOptions, InksteadError> {
        Ok(core::pdf::notebook::ImageOptions {
            pages: self
                .page_ids
                .iter()
                .map(|p| page_id(p))
                .collect::<Result<Vec<_>, _>>()?,
            layers: self
                .layer_ids
                .iter()
                .map(|l| core::LayerId::parse(l).map_err(invalid))
                .collect::<Result<Vec<_>, _>>()?,
            tape: self.tape,
            template: self.template,
            dpi: self.dpi,
        })
    }
}

#[uniffi::export]
impl InkNotebook {
    /// Stores a picture or sticker file once and returns its `src`
    /// (`assets/<hash>.<ext>`) for an image or sticker object.
    pub fn add_asset(&self, bytes: Vec<u8>, ext: String) -> Result<String, InksteadError> {
        Ok(lock(&self.inner).add_asset(&bytes, &ext)?)
    }

    /// The file of an asset `src`; it may still be on its way by sync.
    pub fn asset_path(&self, src: String) -> Result<String, InksteadError> {
        Ok(lock(&self.inner)
            .asset_path(&src)?
            .to_string_lossy()
            .into_owned())
    }

    /// Vector art of an ink or SVG asset in its own size; `None` for
    /// pictures and files that are not here yet.
    pub fn asset_art(&self, src: String) -> Option<TemplateArt> {
        lock(&self.inner).asset_art(&src).map(Into::into)
    }

    /// Writes a vector PDF, without links or hidden text. Empty `page_ids`
    /// exports every page; empty `layer_ids` the layers visible on each page.
    pub fn export_pdf(
        &self,
        dest: String,
        page_ids: Vec<String>,
        layer_ids: Vec<String>,
        tape: bool,
    ) -> Result<(), InksteadError> {
        let pages = page_ids
            .iter()
            .map(|p| page_id(p))
            .collect::<Result<Vec<_>, _>>()?;
        let layers = layer_ids
            .iter()
            .map(|l| core::LayerId::parse(l).map_err(invalid))
            .collect::<Result<Vec<_>, _>>()?;
        let opts = core::pdf::notebook::PdfOptions::plain(pages, layers, tape);
        Ok(lock(&self.inner).export_pdf(Path::new(&dest), &opts)?)
    }

    /// [`export_pdf`](Self::export_pdf) with every option of the export sheet: the page template,
    /// bookmarks, links (web and mail addresses and pages of this export only) and an invisible
    /// text layer (the recognized handwriting that can be seen in this export only).
    pub fn export_pdf_with(
        &self,
        dest: String,
        options: PdfExportOptions,
    ) -> Result<(), InksteadError> {
        let opts = options.into_core()?;
        Ok(lock(&self.inner).export_pdf(Path::new(&dest), &opts)?)
    }

    /// One PNG per chosen page into `dest_dir` ("Title 1.png", …); returns the files.
    pub fn export_pngs(
        &self,
        dest_dir: String,
        options: ImageExportOptions,
    ) -> Result<Vec<String>, InksteadError> {
        let opts = options.into_core()?;
        let files = lock(&self.inner).export_pngs(Path::new(&dest_dir), &opts)?;
        Ok(files
            .into_iter()
            .map(|f| f.to_string_lossy().into_owned())
            .collect())
    }

    /// The size in bytes of the PDF these options write (written to memory only).
    pub fn estimate_pdf_size(&self, options: PdfExportOptions) -> Result<u64, InksteadError> {
        let opts = options.into_core()?;
        Ok(lock(&self.inner).estimate_pdf_size(&opts)?)
    }

    /// The size of an image export, from its first page times the page count.
    pub fn estimate_png_size(&self, options: ImageExportOptions) -> Result<u64, InksteadError> {
        let opts = options.into_core()?;
        Ok(lock(&self.inner).estimate_png_size(&opts)?)
    }

    /// Copies a sticker into the notebook's assets and returns its `src`
    /// for a `sticker` object.
    pub fn place_sticker(
        &self,
        pack_id: String,
        sticker_id: String,
    ) -> Result<String, InksteadError> {
        Ok(lock(&self.inner).place_sticker(&pack_id, &sticker_id)?)
    }

    /// The page of a planner for a date (`2027-03-15`, `2027-W11`,
    /// `2027-03`, `2027`): its own page or the closest page that holds it.
    pub fn planner_page(&self, date: String) -> Option<String> {
        lock(&self.inner).planner_page(&date)
    }

    /// The computed template of a planner page; `None` for pages that
    /// draw a built-in template by name.
    pub fn template_art(&self, page_id: String) -> Option<TemplateArt> {
        let id = core::PageId::parse(&page_id).ok()?;
        lock(&self.inner).template_art(&id).map(Into::into)
    }
}

#[uniffi::export]
impl InkLibrary {
    /// Resolves a link written on a page of the notebook at `from_path`.
    pub fn resolve_ink_link(
        &self,
        target: String,
        from_path: String,
    ) -> Result<LinkTarget, InksteadError> {
        Ok(self.inner.resolve_ink_link(&target, &from_path)?.into())
    }

    /// Notes and ink pages that link to one page of a notebook.
    pub fn page_backlinks(
        &self,
        notebook_path: String,
        page_id: String,
    ) -> Result<Vec<LinkRef>, InksteadError> {
        Ok(self
            .inner
            .page_backlinks(&notebook_path, &page_id)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    /// Creates a notebook whose first page is an endless whiteboard.
    pub fn create_whiteboard(
        &self,
        parent: String,
        title: String,
    ) -> Result<LibraryItem, InksteadError> {
        Ok(self.inner.create_whiteboard(&parent, &title)?.into())
    }

    /// Creates a planner notebook.
    pub fn create_planner(
        &self,
        parent: String,
        spec: PlannerSpec,
    ) -> Result<LibraryItem, InksteadError> {
        Ok(self.inner.create_planner(&parent, &spec.into())?.into())
    }

    /// Every sticker pack: built-in ones first, hidden ones included.
    pub fn sticker_packs(&self) -> Vec<StickerPack> {
        self.inner
            .sticker_packs()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Stickers of a pack (empty `pack_id`: all packs) whose name or
    /// keywords match `query` in `lang`.
    pub fn stickers(
        &self,
        pack_id: String,
        query: String,
        lang: String,
    ) -> Result<Vec<Sticker>, InksteadError> {
        Ok(self
            .inner
            .stickers(&pack_id, &query, &lang)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    pub fn set_pack_hidden(&self, pack_id: String, hidden: bool) -> Result<(), InksteadError> {
        Ok(self.inner.set_pack_hidden(&pack_id, hidden)?)
    }

    /// Writes a pack as a zip file.
    pub fn export_pack(&self, pack_id: String, dest: String) -> Result<(), InksteadError> {
        Ok(self.inner.export_pack(&pack_id, Path::new(&dest))?)
    }

    pub fn import_pack(&self, zip: String) -> Result<StickerPack, InksteadError> {
        Ok(self.inner.import_pack(Path::new(&zip))?.into())
    }

    /// Makes an ink sticker of a selection on a page.
    pub fn sticker_from_selection(
        &self,
        notebook_id: String,
        page_id: String,
        sel: Selection,
        name: String,
        pack_id: String,
    ) -> Result<Sticker, InksteadError> {
        let notebook = core::NotebookId::parse(&notebook_id).map_err(invalid)?;
        let page = self::page_id(&page_id)?;
        Ok(self
            .inner
            .sticker_from_selection(&notebook, &page, &sel.to_core(), &name, &pack_id)?
            .into())
    }

    /// Makes a sticker of a PNG picture.
    pub fn sticker_from_image(
        &self,
        png: Vec<u8>,
        name: String,
        pack_id: String,
    ) -> Result<Sticker, InksteadError> {
        Ok(self.inner.sticker_from_image(&png, &name, &pack_id)?.into())
    }

    /// Vector art of an ink or SVG sticker, scaled to fit `size` pt.
    pub fn sticker_art(
        &self,
        pack_id: String,
        sticker_id: String,
        size: f32,
    ) -> Result<TemplateArt, InksteadError> {
        Ok(self
            .inner
            .sticker_art(&pack_id, &sticker_id, f64::from(size))?
            .into())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::open_library;

    /// The old call and every option, as the apps use them: no private name or path in the file.
    #[test]
    fn pdf_exports_have_links_only_when_asked_and_never_private_ones() {
        let dir = tempfile::tempdir().unwrap();
        let lib = open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let book = lib
            .open_notebook(lib.create_notebook("Links".into()).unwrap().id)
            .unwrap();
        let first = book.pages()[0].id.clone();
        let second = book.add_page(1, "blank".into()).unwrap().id;
        let page = book.open_page(first.clone()).unwrap();
        let targets = [
            "HTTPS://example.org/a".to_owned(),
            format!("[[School/Therapy.ink#page={second}]]"),
            "[[School/Therapy]]".to_owned(),
            "file:///Users/me/Therapy.pdf".to_owned(),
            "JavaScript:app.alert('Therapy')".to_owned(),
            "https://example.org/\nTherapy".to_owned(),
        ];
        for (i, target) in targets.iter().enumerate() {
            // A Rust string in quotes is JSON here: only \n is escaped, the same way.
            page.add_object(format!(
                r#"{{"type":"link","x":50,"y":{},"w":200,"h":30,"link":{target:?}}}"#,
                50 + i * 50
            ))
            .unwrap();
        }
        page.save().unwrap();

        let dest = dir.path().join("out.pdf").to_string_lossy().into_owned();
        let read = || {
            let pdf = std::fs::read(&dest).unwrap();
            let text = String::from_utf8_lossy(&pdf).into_owned();
            for private in ["Therapy", "School", "Users", "file:", "Script:"] {
                assert!(!text.contains(private), "{private}");
            }
            let count = |what: &str| text.matches(what).count();
            (count("/Subtype /Link"), count("/URI ("), count("/Dest ["))
        };
        let options = |page_ids: &[&String], links: bool| PdfExportOptions {
            page_ids: page_ids.iter().map(|p| (*p).clone()).collect(),
            layer_ids: Vec::new(),
            tape: true,
            template: true,
            bookmarks: true,
            links,
            recognized_text: true,
        };

        book.export_pdf(dest.clone(), Vec::new(), Vec::new(), true)
            .unwrap();
        assert_eq!(read(), (0, 0, 0), "the old call");
        book.export_pdf_with(dest.clone(), options(&[], false))
            .unwrap();
        assert_eq!(read(), (0, 0, 0), "links off");
        book.export_pdf_with(dest.clone(), options(&[], true))
            .unwrap();
        assert_eq!(read(), (2, 1, 1), "links on");
        book.export_pdf_with(dest.clone(), options(&[&first], true))
            .unwrap();
        assert_eq!(read(), (1, 1, 0), "without the linked page");
    }

    #[test]
    fn every_pdf_option_reaches_the_core() {
        let page = core::PageId::generate().to_string();
        let options = |on: [bool; 5]| PdfExportOptions {
            page_ids: vec![page.clone()],
            layer_ids: vec!["l-main".into()],
            tape: on[0],
            template: on[1],
            bookmarks: on[2],
            links: on[3],
            recognized_text: on[4],
        };
        for i in 0..5 {
            let mut on = [false; 5];
            on[i] = true;
            let o = options(on).into_core().unwrap();
            let got = [o.tape, o.template, o.bookmarks, o.links, o.recognized_text];
            assert_eq!(got, on);
            assert_eq!(o.pages[0].as_str(), page);
            assert_eq!(o.layers, [core::LayerId::main()]);
        }
        let mut wrong = options([false; 5]);
        wrong.page_ids = vec!["../page".into()];
        assert!(wrong.into_core().is_err());
    }
}
