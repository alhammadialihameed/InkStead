// SPDX-License-Identifier: GPL-3.0-or-later

//! M9: folder colors and symbols, notebook covers and pinned items.
//!
//! All four are keys of the item's manifest entry (`color`, `symbol`,
//! `cover`, `pinned`), so they sync like a rename, follow the item when it
//! moves or is renamed, and leave the files on disk alone. An older core
//! keeps the keys it does not know. In a shared library everyone sees the
//! same colors, covers and pins; a reader's change stays on their device,
//! like every other change of theirs.
//!
//! A cover is the notebook's first page, one of the built-in covers drawn
//! here, or a picture stored as an asset of the notebook
//! (`Name.ink/assets/<hash>.<ext>`), so it travels and is encrypted with
//! the notebook. An encrypted notebook shows no cover at all.

use crate::book::BookFile;
use crate::crdt::origin;
use crate::doc::notebook::BOOK_FILE;
use crate::error::{Error, Result};
use crate::library::{ChangeKind, Library};
use crate::paths;
use crate::tree::{ItemKind, LibraryItem};

/// Folder colors, as palette names. The apps draw each with the matching
/// color of their theme, light or dark.
pub const FOLDER_COLORS: [&str; 10] = [
    "red", "orange", "yellow", "green", "teal", "blue", "purple", "pink", "brown", "gray",
];

/// Folder symbols. The apps map each to an icon of their platform.
pub const FOLDER_SYMBOLS: [&str; 12] = [
    "star",
    "heart",
    "book",
    "briefcase",
    "school",
    "science",
    "lightbulb",
    "music",
    "home",
    "globe",
    "calendar",
    "pencil",
];

/// The cover value for the notebook's first page.
pub const COVER_PAGE: &str = "page";
/// Prefix of a built-in cover value: `builtin:<id>`.
pub const COVER_BUILTIN: &str = "builtin:";
/// Prefix of a picture cover value: `image:assets/<hash>.<ext>`.
pub const COVER_IMAGE: &str = "image:";

/// Picture types a cover can be.
const IMAGE_EXTS: [&str; 3] = ["png", "jpg", "webp"];
/// The largest cover picture, bytes. The apps scale pictures down first.
pub const MAX_COVER_IMAGE: usize = 8 * 1024 * 1024;

/// Width and height of a built-in cover, in SVG units (3:4, like a tile).
const COVER_W: f32 = 300.0;
const COVER_H: f32 = 400.0;

/// One built-in cover.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BuiltinCover {
    pub id: String,
    /// English name; the apps translate it.
    pub name: String,
    /// Its main color, `#RRGGBB`, for places too small for the picture.
    pub color: String,
}

#[derive(Clone, Copy)]
enum Pattern {
    Linen,
    Dots,
    Stripes,
    Grid,
    Waves,
    Sun,
    Blocks,
    Marble,
    Kraft,
}

/// id, name, color, pattern, light (dark marks on it).
const BUILTIN: [(&str, &str, &str, Pattern, bool); 12] = [
    ("navy-linen", "Navy linen", "#1F3A5F", Pattern::Linen, false),
    (
        "forest-linen",
        "Forest linen",
        "#2F5D46",
        Pattern::Linen,
        false,
    ),
    ("coral-dots", "Coral dots", "#E06A55", Pattern::Dots, false),
    ("sand-dots", "Sand dots", "#D8C3A0", Pattern::Dots, true),
    (
        "ocean-stripes",
        "Ocean stripes",
        "#2A6FA8",
        Pattern::Stripes,
        false,
    ),
    (
        "plum-stripes",
        "Plum stripes",
        "#6B3F69",
        Pattern::Stripes,
        false,
    ),
    ("slate-grid", "Slate grid", "#4A5560", Pattern::Grid, false),
    ("teal-waves", "Teal waves", "#2C8C88", Pattern::Waves, false),
    ("amber-sun", "Amber sun", "#E3A33B", Pattern::Sun, true),
    (
        "mint-blocks",
        "Mint blocks",
        "#8CC7AE",
        Pattern::Blocks,
        true,
    ),
    (
        "ink-marble",
        "Ink marble",
        "#22252B",
        Pattern::Marble,
        false,
    ),
    ("kraft", "Kraft", "#B88A5A", Pattern::Kraft, true),
];

/// Every built-in cover, in the order the picker shows them.
pub fn builtin_covers() -> Vec<BuiltinCover> {
    BUILTIN
        .iter()
        .map(|(id, name, color, _, _)| BuiltinCover {
            id: (*id).to_owned(),
            name: (*name).to_owned(),
            color: (*color).to_owned(),
        })
        .collect()
}

/// A built-in cover as SVG, 300 × 400 units.
pub fn builtin_cover_svg(id: &str) -> Option<String> {
    let (_, _, color, pattern, light) = BUILTIN.iter().find(|c| c.0 == id)?;
    let mark = if *light { "#000000" } else { "#FFFFFF" };
    let marks = pattern_svg(*pattern, mark);
    Some(format!(
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{w}\" height=\"{h}\" viewBox=\"0 0 {w} {h}\">\
         <rect width=\"{w}\" height=\"{h}\" fill=\"{color}\"/>{marks}\
         <rect width=\"22\" height=\"{h}\" fill=\"#000000\" fill-opacity=\"0.16\"/>\
         <rect x=\"22\" width=\"2\" height=\"{h}\" fill=\"#FFFFFF\" fill-opacity=\"0.14\"/></svg>",
        w = COVER_W,
        h = COVER_H,
    ))
}

/// A built-in cover as PNG, `width_px` wide (64 to 2048). Empty for an
/// unknown id.
pub fn builtin_cover_png(id: &str, width_px: u32) -> Vec<u8> {
    match builtin_cover_svg(id) {
        Some(svg) => crate::render::svg_to_png(&svg, scale_for(width_px, COVER_W)),
        None => Vec::new(),
    }
}

fn scale_for(width_px: u32, width: f32) -> f32 {
    width_px.clamp(64, 2048) as f32 / width.max(1.0)
}

fn pattern_svg(pattern: Pattern, mark: &str) -> String {
    let mut s = String::new();
    match pattern {
        Pattern::Linen => {
            s.push_str(&format!(
                "<defs><pattern id=\"p\" width=\"6\" height=\"6\" patternUnits=\"userSpaceOnUse\">\
                 <path d=\"M0 3H6M3 0V6\" stroke=\"{mark}\" stroke-opacity=\"0.10\" stroke-width=\"1\"/>\
                 </pattern></defs><rect width=\"300\" height=\"400\" fill=\"url(#p)\"/>"
            ));
        }
        Pattern::Dots => {
            s.push_str(&format!(
                "<defs><pattern id=\"p\" width=\"20\" height=\"20\" patternUnits=\"userSpaceOnUse\">\
                 <circle cx=\"10\" cy=\"10\" r=\"2.2\" fill=\"{mark}\" fill-opacity=\"0.30\"/>\
                 </pattern></defs><rect width=\"300\" height=\"400\" fill=\"url(#p)\"/>"
            ));
        }
        Pattern::Stripes => {
            s.push_str(&format!(
                "<defs><pattern id=\"p\" width=\"24\" height=\"24\" patternUnits=\"userSpaceOnUse\" \
                 patternTransform=\"rotate(45)\"><rect width=\"10\" height=\"24\" fill=\"{mark}\" \
                 fill-opacity=\"0.13\"/></pattern></defs><rect width=\"300\" height=\"400\" fill=\"url(#p)\"/>"
            ));
        }
        Pattern::Grid => {
            s.push_str(&format!(
                "<defs><pattern id=\"p\" width=\"25\" height=\"25\" patternUnits=\"userSpaceOnUse\">\
                 <path d=\"M25 0V25H0\" fill=\"none\" stroke=\"{mark}\" stroke-opacity=\"0.16\" stroke-width=\"1\"/>\
                 </pattern></defs><rect width=\"300\" height=\"400\" fill=\"url(#p)\"/>"
            ));
        }
        Pattern::Waves => {
            for y in (30..400).step_by(34) {
                s.push_str(&format!(
                    "<path d=\"M0 {y}q37.5 -14 75 0t75 0t75 0t75 0\" fill=\"none\" stroke=\"{mark}\" \
                     stroke-opacity=\"0.22\" stroke-width=\"3\"/>"
                ));
            }
        }
        Pattern::Sun => {
            for r in (60..=420).step_by(48) {
                s.push_str(&format!(
                    "<circle cx=\"300\" cy=\"400\" r=\"{r}\" fill=\"none\" stroke=\"{mark}\" \
                     stroke-opacity=\"0.14\" stroke-width=\"12\"/>"
                ));
            }
        }
        Pattern::Blocks => {
            let blocks = [
                (40, 40, 110, 80, 0.10),
                (170, 40, 90, 150, 0.18),
                (40, 140, 110, 120, 0.22),
                (170, 210, 90, 70, 0.08),
                (40, 280, 70, 80, 0.14),
                (130, 300, 130, 60, 0.20),
            ];
            for (x, y, w, h, o) in blocks {
                s.push_str(&format!(
                    "<rect x=\"{x}\" y=\"{y}\" width=\"{w}\" height=\"{h}\" rx=\"6\" fill=\"{mark}\" fill-opacity=\"{o}\"/>"
                ));
            }
        }
        Pattern::Marble => {
            let veins = [
                "M0 60C80 90 120 20 200 70S300 40 300 40",
                "M0 170C60 140 140 220 210 170S290 150 300 160",
                "M0 260C90 300 150 230 220 280S280 300 300 290",
                "M0 350C70 330 160 390 300 340",
            ];
            for d in veins {
                s.push_str(&format!(
                    "<path d=\"{d}\" fill=\"none\" stroke=\"{mark}\" stroke-opacity=\"0.18\" stroke-width=\"2\"/>"
                ));
            }
        }
        Pattern::Kraft => {
            // Fixed speckles, so every device draws the same cover.
            let mut seed: u32 = 7;
            for _ in 0..140 {
                seed = seed.wrapping_mul(1_103_515_245).wrapping_add(12_345);
                let x = (seed >> 8) % 300;
                seed = seed.wrapping_mul(1_103_515_245).wrapping_add(12_345);
                let y = (seed >> 8) % 400;
                s.push_str(&format!(
                    "<circle cx=\"{x}\" cy=\"{y}\" r=\"1.2\" fill=\"{mark}\" fill-opacity=\"0.12\"/>"
                ));
            }
            s.push_str(
                "<rect x=\"70\" y=\"70\" width=\"190\" height=\"86\" rx=\"8\" fill=\"#FFFFFF\" fill-opacity=\"0.85\"/>\
                 <path d=\"M92 100H238M92 126H200\" stroke=\"#000000\" stroke-opacity=\"0.22\" stroke-width=\"3\"/>",
            );
        }
    }
    s
}

/// Checks a cover value the apps may set with [`Library::set_notebook_cover`].
fn valid_cover(cover: &str) -> bool {
    cover == COVER_PAGE
        || cover
            .strip_prefix(COVER_BUILTIN)
            .is_some_and(|id| BUILTIN.iter().any(|c| c.0 == id))
}

/// The width of an SVG in CSS pixels, as the renderer sizes it: from
/// `width` (page previews are in `pt`) or the `viewBox`.
fn svg_width(svg: &str) -> Option<f32> {
    let doc = roxmltree::Document::parse(svg).ok()?;
    let root = doc.root_element();
    if let Some(w) = root.attribute("width") {
        let w = w.trim();
        let (number, per) = if let Some(n) = w.strip_suffix("pt") {
            (n, 4.0 / 3.0)
        } else if let Some(n) = w.strip_suffix("mm") {
            (n, 96.0 / 25.4)
        } else {
            (w.strip_suffix("px").unwrap_or(w), 1.0)
        };
        if let Ok(n) = number.trim().parse::<f32>() {
            return Some(n * per);
        }
    }
    root.attribute("viewBox")?
        .split_whitespace()
        .nth(2)?
        .parse()
        .ok()
}

impl Library {
    /// Fills an item's looks from its manifest entry: color and symbol for
    /// folders, the cover for notebooks, the pin for every kind.
    pub(crate) fn fill_looks(&self, item: &mut LibraryItem) {
        let tree = self.tree();
        let Some(entry) = tree.id_at(&item.path).and_then(|id| tree.entry(id)) else {
            return;
        };
        let looks = &entry.looks;
        if item.kind == ItemKind::Folder {
            item.color = looks.color.clone();
            item.symbol = looks.symbol.clone();
        }
        if item.kind == ItemKind::Notebook {
            item.cover = looks.cover.clone();
        }
        item.pinned = looks.pinned.is_some();
    }

    fn set_look(&self, rel: &str, key: &str, value: Option<&str>) -> Result<LibraryItem> {
        let id = self
            .item_id(rel)
            .ok_or_else(|| Error::NotFound(format!("item {rel}")))?;
        {
            let _guard = self.lock_tree();
            if self.manifest.set_look(&id, key, value, origin::LOCAL_UI) {
                self.commit_manifest()?;
            }
        }
        self.notify(ChangeKind::Tree, Some(rel.to_owned()));
        self.item(rel)
    }

    fn item_of_kind(&self, path: &str, kind: ItemKind, what: &str) -> Result<LibraryItem> {
        let item = self.item(path)?;
        if item.kind != kind || item.path.is_empty() {
            return Err(Error::InvalidArgument(format!(
                "{:?} is not {what}",
                item.path
            )));
        }
        Ok(item)
    }

    /// Sets a folder's color (one of [`FOLDER_COLORS`]), or removes it.
    pub fn set_folder_color(&self, path: &str, color: Option<&str>) -> Result<LibraryItem> {
        let item = self.item_of_kind(path, ItemKind::Folder, "a folder")?;
        let color = color.map(str::trim).filter(|c| !c.is_empty());
        if let Some(c) = color
            && !FOLDER_COLORS.contains(&c)
        {
            return Err(Error::InvalidArgument(format!(
                "{c:?} is not a folder color"
            )));
        }
        self.set_look(&item.path, "color", color)
    }

    /// Sets a folder's symbol (one of [`FOLDER_SYMBOLS`]), or removes it.
    pub fn set_folder_symbol(&self, path: &str, symbol: Option<&str>) -> Result<LibraryItem> {
        let item = self.item_of_kind(path, ItemKind::Folder, "a folder")?;
        let symbol = symbol.map(str::trim).filter(|s| !s.is_empty());
        if let Some(s) = symbol
            && !FOLDER_SYMBOLS.contains(&s)
        {
            return Err(Error::InvalidArgument(format!(
                "{s:?} is not a folder symbol"
            )));
        }
        self.set_look(&item.path, "symbol", symbol)
    }

    /// Pins an item to the top of its folder and to the home screen, or
    /// unpins it. Pinning a pinned item keeps its place.
    pub fn set_pinned(&self, path: &str, pinned: bool) -> Result<LibraryItem> {
        let item = self.item(path)?;
        if item.path.is_empty() {
            return Err(Error::InvalidArgument("the library can't be pinned".into()));
        }
        if item.pinned == pinned {
            return Ok(item);
        }
        let stamp = pinned.then(|| self.hlc.now());
        self.set_look(&item.path, "pinned", stamp.as_deref())
    }

    /// The pinned items of the library that are not in the trash, in the
    /// order they were pinned.
    pub fn pinned_items(&self) -> Result<Vec<LibraryItem>> {
        let tree = self.tree();
        let mut pins: Vec<(&str, &str)> = tree
            .paths
            .iter()
            .filter_map(|(id, path)| {
                let entry = tree.entry(id)?;
                if entry.trashed_at.is_some() {
                    return None;
                }
                Some((entry.looks.pinned.as_deref()?, path.as_str()))
            })
            .collect();
        pins.sort();
        Ok(pins
            .into_iter()
            .filter_map(|(_, path)| self.item(path).ok())
            .collect())
    }

    /// Sets a notebook's cover: [`COVER_PAGE`] (its first page),
    /// `builtin:<id>` (see [`builtin_covers`]), or `None` for the default.
    /// A picture is set with [`Library::set_notebook_cover_image`]. An
    /// encrypted notebook keeps the plain cover.
    pub fn set_notebook_cover(&self, path: &str, cover: Option<&str>) -> Result<LibraryItem> {
        let item = self.cover_target(path)?;
        let cover = cover.map(str::trim).filter(|c| !c.is_empty());
        if let Some(c) = cover
            && !valid_cover(c)
        {
            return Err(Error::InvalidArgument(format!("{c:?} is not a cover")));
        }
        self.set_look(&item.path, "cover", cover)
    }

    /// Makes a picture (PNG, JPEG or WebP, at most [`MAX_COVER_IMAGE`]
    /// bytes) a notebook's cover. It is stored as an asset of the notebook,
    /// so it syncs with it.
    pub fn set_notebook_cover_image(
        &self,
        path: &str,
        bytes: &[u8],
        ext: &str,
    ) -> Result<LibraryItem> {
        let item = self.cover_target(path)?;
        let ext = match ext.trim_start_matches('.').to_ascii_lowercase().as_str() {
            "" => crate::assets::sniff_ext(bytes).unwrap_or("").to_owned(),
            "jpeg" => "jpg".to_owned(),
            e => e.to_owned(),
        };
        if !IMAGE_EXTS.contains(&ext.as_str()) {
            return Err(Error::InvalidArgument(format!(
                "a cover is a PNG, JPEG or WebP picture, not {ext:?}"
            )));
        }
        if bytes.is_empty() || bytes.len() > MAX_COVER_IMAGE {
            return Err(Error::InvalidArgument(format!(
                "a cover picture must be 1 byte to {MAX_COVER_IMAGE} bytes"
            )));
        }
        let src = {
            let notebook = self.notebook_at(&item.path)?;
            let notebook = notebook.lock().unwrap_or_else(|e| e.into_inner());
            notebook.add_asset(bytes, &ext)?
        };
        self.set_look(&item.path, "cover", Some(&format!("{COVER_IMAGE}{src}")))
    }

    fn cover_target(&self, path: &str) -> Result<LibraryItem> {
        let item = self.item_of_kind(path, ItemKind::Notebook, "a notebook")?;
        if item.encrypted {
            return Err(Error::InvalidArgument(
                "an encrypted notebook keeps its plain cover".into(),
            ));
        }
        Ok(item)
    }

    /// A notebook's cover as an encoded picture: PNG for its first page
    /// and the built-in covers (`width_px` wide, 64 to 2048), the stored
    /// file (PNG, JPEG or WebP) for a picture. `None` for the default
    /// cover, for an encrypted notebook, and while the page or picture has
    /// not arrived yet; the apps then draw the plain cover color.
    pub fn notebook_cover(&self, path: &str, width_px: u32) -> Option<Vec<u8>> {
        let item = self.item(path).ok()?;
        if item.kind != ItemKind::Notebook || item.encrypted {
            return None;
        }
        let cover = item.cover?;
        let dir = paths::fs_path(self.root(), &item.path);
        let bytes = if cover == COVER_PAGE {
            let book = crate::vault::files::read(&dir.join(BOOK_FILE)).ok()?;
            let book = BookFile::parse(&book, &dir.join(BOOK_FILE)).ok()?;
            let mut pages: Vec<_> = book
                .pages
                .into_iter()
                .filter(|p| p.deleted_at.is_none())
                .collect();
            pages.sort_by(|a, b| a.order.cmp(&b.order).then_with(|| a.id.cmp(&b.id)));
            let first = pages.first()?;
            let svg = crate::vault::files::read(&dir.join(format!("{}.svg", first.id))).ok()?;
            let svg = String::from_utf8(svg).ok()?;
            let scale = scale_for(width_px, svg_width(&svg)?);
            crate::render::svg_to_png_in(&svg, scale, Some(&dir))
        } else if let Some(id) = cover.strip_prefix(COVER_BUILTIN) {
            builtin_cover_png(id, width_px)
        } else {
            let src = cover.strip_prefix(COVER_IMAGE)?;
            if !crate::assets::is_asset_src(src) {
                return None;
            }
            crate::vault::files::read(&dir.join(src)).ok()?
        };
        (!bytes.is_empty()).then_some(bytes)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_builtin_cover_draws() {
        let covers = builtin_covers();
        assert_eq!(covers.len(), 12);
        for c in &covers {
            let png = builtin_cover_png(&c.id, 120);
            assert!(png.starts_with(b"\x89PNG"), "{}", c.id);
            assert!(c.color.starts_with('#') && c.color.len() == 7);
        }
        assert!(builtin_cover_png("nope", 120).is_empty());
        // Drawn the same each time, so devices agree.
        assert_eq!(builtin_cover_svg("kraft"), builtin_cover_svg("kraft"));
    }

    #[test]
    fn cover_values() {
        assert!(valid_cover("page"));
        assert!(valid_cover("builtin:teal-waves"));
        assert!(!valid_cover("builtin:nope"));
        assert!(!valid_cover("image:assets/0123456789abcdef.png"));
        assert_eq!(svg_width("<svg width=\"300\" height=\"10\"/>"), Some(300.0));
        assert_eq!(
            svg_width("<svg width=\"300pt\" height=\"10\"/>"),
            Some(400.0)
        );
        assert_eq!(svg_width("<svg viewBox=\"0 0 300 400\"/>"), Some(300.0));
    }
}
