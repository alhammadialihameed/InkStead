// SPDX-License-Identifier: GPL-3.0-or-later

//! Stickers (PAG-18): two built-in packs embedded in the core (the
//! Inkstead pack, CC0, and 300 Twemoji 15.0.0 graphics, CC BY 4.0) and
//! custom packs in `.inkstead/stickers/<pack-id>/stickers.json`:
//!
//! ```json
//! { "version": 1, "id": "sp-...", "name": "Biology",
//!   "stickers": [ { "id": "st-...", "name": "Cell", "keywords": ["mitosis"], "file": "st-....inkj" } ] }
//! ```
//!
//! A sticker file is an `.inkj` fragment (from a lasso selection), an SVG
//! or a PNG. Placing a sticker copies its file into the notebook's assets
//! (deduplicated), and a `sticker` object points at it. Which packs are
//! hidden is a synced setting (`stickers.hidden`).
//!
//! Built-in sticker files are written to a cache folder the first time a
//! pack is listed, so the apps can read them like any other file.

pub mod builtin;

use std::collections::HashSet;
use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use crate::assets::art::{TemplateArt, art_of_inkj, art_of_svg};
use crate::doc::notebook::Notebook;
use crate::error::{Error, IoContext, Result};
use crate::library::{INKSTEAD_DIR, Library};

/// Id of the built-in Inkstead pack.
pub const INKSTEAD_PACK: &str = "inkstead";
/// Id of the built-in Twemoji pack.
pub const TWEMOJI_PACK: &str = "twemoji";
/// Shown in About and in the pack.
pub const TWEMOJI_ATTRIBUTION: &str = include_str!("TWEMOJI-LICENSE.txt");
const TWEMOJI_ZIP: &[u8] = include_bytes!("twemoji.zip");
/// The synced setting with the ids of hidden packs.
pub const HIDDEN_SETTING: &str = "stickers.hidden";
const PACK_FILE: &str = "stickers.json";
/// The largest pack zip accepted on import.
const MAX_ZIP: u64 = 64 * 1024 * 1024;
/// The most one sticker of an imported pack may unpack to; a zip can
/// inflate far beyond its own size.
const MAX_STICKER: u64 = 16 * 1024 * 1024;
/// The most an imported pack's `stickers.json` may unpack to.
const MAX_PACK_JSON: u64 = 4 * 1024 * 1024;

#[derive(Clone, Debug, PartialEq)]
pub struct StickerPack {
    pub id: String,
    pub name: String,
    pub builtin: bool,
    pub hidden: bool,
}

/// A sticker. `kind`: `ink` (an `.inkj` fragment), `svg` or `png`;
/// `path` is its file.
#[derive(Clone, Debug, PartialEq)]
pub struct Sticker {
    pub id: String,
    pub name: String,
    pub keywords: Vec<String>,
    pub kind: String,
    pub path: String,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
struct PackFile {
    #[serde(default = "one")]
    version: u32,
    id: String,
    name: String,
    #[serde(default)]
    stickers: Vec<PackEntry>,
}

fn one() -> u32 {
    1
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
struct PackEntry {
    id: String,
    name: String,
    #[serde(default)]
    keywords: Vec<String>,
    file: String,
}

#[derive(Deserialize)]
struct EmojiEntry {
    id: String,
    name: String,
    file: String,
    #[serde(default)]
    keywords: Vec<String>,
}

fn kind_of(file: &str) -> Option<&'static str> {
    match file.rsplit_once('.')?.1 {
        "inkj" => Some("ink"),
        "svg" => Some("svg"),
        "png" => Some("png"),
        _ => None,
    }
}

/// A file name inside a pack: a sticker id and a known extension.
fn valid_file(file: &str) -> bool {
    !file.contains(['/', '\\'])
        && !file.starts_with('.')
        && file.len() <= 80
        && kind_of(file).is_some()
}

fn valid_pack_id(id: &str) -> bool {
    !id.is_empty()
        && id.len() <= 64
        && id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
        && id != INKSTEAD_PACK
        && id != TWEMOJI_PACK
}

fn new_id(prefix: &str) -> String {
    format!("{prefix}-{}", ulid::Ulid::generate())
}

fn twemoji_index() -> Vec<EmojiEntry> {
    let Ok(mut zip) = zip::ZipArchive::new(std::io::Cursor::new(TWEMOJI_ZIP)) else {
        return Vec::new();
    };
    let mut text = String::new();
    if let Ok(mut f) = zip.by_name("index.json") {
        let _ = f.read_to_string(&mut text);
    }
    serde_json::from_str(&text).unwrap_or_default()
}

fn twemoji_file(file: &str) -> Option<Vec<u8>> {
    let mut zip = zip::ZipArchive::new(std::io::Cursor::new(TWEMOJI_ZIP)).ok()?;
    let mut f = zip.by_name(file).ok()?;
    let mut out = Vec::new();
    f.read_to_end(&mut out).ok()?;
    Some(out)
}

fn matches(query: &str, name: &str, keywords: &[String]) -> bool {
    let q = query.trim().to_lowercase();
    q.is_empty()
        || name.to_lowercase().contains(&q)
        || keywords.iter().any(|k| k.to_lowercase().contains(&q))
}

/// Sticker packs and files of one library. Cheap to make.
pub struct StickerStore {
    root: PathBuf,
    cache: PathBuf,
}

impl StickerStore {
    /// `root`: the library folder; `cache`: where built-in sticker files
    /// are written.
    pub fn new(root: &Path, cache: PathBuf) -> Self {
        StickerStore {
            root: root.to_owned(),
            cache,
        }
    }

    /// The store of the library a notebook folder is in (the nearest
    /// folder above it with `.inkstead/`).
    pub fn for_notebook(dir: &Path) -> Self {
        let root = dir
            .ancestors()
            .skip(1)
            .find(|d| d.join(INKSTEAD_DIR).is_dir())
            .unwrap_or_else(|| dir.parent().unwrap_or(dir))
            .to_owned();
        let cache = root.join(INKSTEAD_DIR).join("cache").join("stickers");
        StickerStore { root, cache }
    }

    fn packs_dir(&self) -> PathBuf {
        self.root.join(INKSTEAD_DIR).join("stickers")
    }

    fn pack_dir(&self, id: &str) -> Result<PathBuf> {
        if !valid_pack_id(id) {
            return Err(Error::InvalidArgument(format!(
                "{id:?} is not a custom sticker pack"
            )));
        }
        Ok(self.packs_dir().join(id))
    }

    fn read_pack(&self, id: &str) -> Result<PackFile> {
        let path = self.pack_dir(id)?.join(PACK_FILE);
        let bytes = fs::read(&path).at(&path)?;
        serde_json::from_slice(&bytes).map_err(|source| Error::Json { path, source })
    }

    fn write_pack(&self, pack: &PackFile) -> Result<()> {
        let dir = self.pack_dir(&pack.id)?;
        fs::create_dir_all(&dir).at(&dir)?;
        let mut text = serde_json::to_string_pretty(pack).unwrap_or_default();
        text.push('\n');
        crate::util::write_atomic(&dir.join(PACK_FILE), text.as_bytes())
    }

    fn custom_packs(&self) -> Vec<PackFile> {
        let Ok(entries) = fs::read_dir(self.packs_dir()) else {
            return Vec::new();
        };
        let mut out: Vec<PackFile> = entries
            .filter_map(|e| e.ok())
            .filter_map(|e| e.file_name().to_str().map(str::to_owned))
            .filter(|id| valid_pack_id(id))
            .filter_map(|id| self.read_pack(&id).ok())
            .collect();
        out.sort_by(|a, b| {
            a.name
                .to_lowercase()
                .cmp(&b.name.to_lowercase())
                .then(a.id.cmp(&b.id))
        });
        out
    }

    /// Every pack, built-in ones first. `hidden`: ids of hidden packs.
    pub fn packs(&self, hidden: &HashSet<String>) -> Vec<StickerPack> {
        let mut out = vec![
            StickerPack {
                id: INKSTEAD_PACK.into(),
                name: "Inkstead".into(),
                builtin: true,
                hidden: hidden.contains(INKSTEAD_PACK),
            },
            StickerPack {
                id: TWEMOJI_PACK.into(),
                name: "Twemoji".into(),
                builtin: true,
                hidden: hidden.contains(TWEMOJI_PACK),
            },
        ];
        out.extend(self.custom_packs().into_iter().map(|p| StickerPack {
            hidden: hidden.contains(&p.id),
            id: p.id,
            name: p.name,
            builtin: false,
        }));
        out
    }

    fn cached(
        &self,
        pack: &str,
        file: &str,
        bytes: impl FnOnce() -> Option<Vec<u8>>,
    ) -> Option<String> {
        let path = self.cache.join(pack).join(file);
        if !path.is_file() {
            let bytes = bytes()?;
            fs::create_dir_all(path.parent()?).ok()?;
            crate::util::write_atomic(&path, &bytes).ok()?;
        }
        Some(path.to_string_lossy().into_owned())
    }

    /// The stickers of a pack matching `query` (name or keyword, any
    /// case), with names in `lang` (`en`, `nl` or `ar`) where the pack has
    /// them.
    pub fn stickers(&self, pack: &str, query: &str, lang: &str) -> Result<Vec<Sticker>> {
        match pack {
            INKSTEAD_PACK => {
                let li = match lang {
                    "nl" => 1,
                    "ar" => 2,
                    _ => 0,
                };
                Ok(builtin::DEFS
                    .iter()
                    .filter_map(|d| {
                        let mut keywords: Vec<String> =
                            d.keywords.iter().map(|k| (*k).to_owned()).collect();
                        keywords.extend(d.names.iter().map(|n| (*n).to_owned()));
                        let name = d.names[li].to_owned();
                        if !matches(query, &name, &keywords) {
                            return None;
                        }
                        let file = format!("{}.inkj", d.id);
                        let path =
                            self.cached(pack, &file, || Some(builtin::fragment(d).into_bytes()))?;
                        Some(Sticker {
                            id: d.id.into(),
                            name,
                            keywords,
                            kind: "ink".into(),
                            path,
                        })
                    })
                    .collect())
            }
            TWEMOJI_PACK => Ok(twemoji_index()
                .into_iter()
                .filter(|e| matches(query, &e.name, &e.keywords) && valid_file(&e.file))
                .filter_map(|e| {
                    let path = self.cached(pack, &e.file, || twemoji_file(&e.file))?;
                    Some(Sticker {
                        id: e.id,
                        name: e.name,
                        keywords: e.keywords,
                        kind: "svg".into(),
                        path,
                    })
                })
                .collect()),
            id => {
                let dir = self.pack_dir(id)?;
                let p = self.read_pack(id)?;
                Ok(p.stickers
                    .into_iter()
                    .filter(|s| valid_file(&s.file) && matches(query, &s.name, &s.keywords))
                    .map(|s| Sticker {
                        kind: kind_of(&s.file).unwrap_or("png").into(),
                        path: dir.join(&s.file).to_string_lossy().into_owned(),
                        id: s.id,
                        name: s.name,
                        keywords: s.keywords,
                    })
                    .collect())
            }
        }
    }

    /// The file of one sticker: its name (with extension) and bytes.
    pub fn sticker_file(&self, pack: &str, sticker: &str) -> Result<(String, Vec<u8>)> {
        let missing = || Error::NotFound(format!("sticker {sticker} in {pack}"));
        match pack {
            INKSTEAD_PACK => {
                let d = builtin::DEFS
                    .iter()
                    .find(|d| d.id == sticker)
                    .ok_or_else(missing)?;
                Ok((format!("{}.inkj", d.id), builtin::fragment(d).into_bytes()))
            }
            TWEMOJI_PACK => {
                let e = twemoji_index()
                    .into_iter()
                    .find(|e| e.id == sticker)
                    .ok_or_else(missing)?;
                let bytes = twemoji_file(&e.file).ok_or_else(missing)?;
                Ok((e.file, bytes))
            }
            id => {
                let p = self.read_pack(id)?;
                let s = p
                    .stickers
                    .iter()
                    .find(|s| s.id == sticker)
                    .ok_or_else(missing)?;
                if !valid_file(&s.file) {
                    return Err(missing());
                }
                let path = self.pack_dir(id)?.join(&s.file);
                Ok((s.file.clone(), fs::read(&path).at(&path)?))
            }
        }
    }

    /// A custom pack to add to: `pack` when it exists, a new pack with
    /// that name otherwise (an empty id makes "My stickers").
    fn pack_for_adding(&self, pack: &str) -> Result<PackFile> {
        if pack == INKSTEAD_PACK || pack == TWEMOJI_PACK {
            return Err(Error::InvalidArgument(
                "built-in packs cannot change".into(),
            ));
        }
        if valid_pack_id(pack)
            && let Ok(p) = self.read_pack(pack)
        {
            return Ok(p);
        }
        let p = PackFile {
            version: 1,
            id: if valid_pack_id(pack) {
                pack.to_owned()
            } else {
                new_id("sp")
            },
            name: if pack.is_empty() {
                "My stickers".into()
            } else {
                pack.to_owned()
            },
            stickers: Vec::new(),
        };
        self.write_pack(&p)?;
        Ok(p)
    }

    /// Adds a sticker file to a custom pack.
    pub fn add_sticker(&self, pack: &str, name: &str, ext: &str, bytes: &[u8]) -> Result<Sticker> {
        if bytes.is_empty() {
            return Err(Error::InvalidArgument("a sticker needs content".into()));
        }
        let mut p = self.pack_for_adding(pack)?;
        let id = new_id("st");
        let file = format!("{id}.{ext}");
        if !valid_file(&file) {
            return Err(Error::InvalidArgument(format!("stickers cannot be .{ext}")));
        }
        let dir = self.pack_dir(&p.id)?;
        crate::util::write_atomic(&dir.join(&file), bytes)?;
        let name = name.trim().to_owned();
        p.stickers.push(PackEntry {
            id: id.clone(),
            name: name.clone(),
            keywords: Vec::new(),
            file: file.clone(),
        });
        self.write_pack(&p)?;
        Ok(Sticker {
            id,
            name,
            keywords: Vec::new(),
            kind: kind_of(&file).unwrap_or("png").into(),
            path: dir.join(&file).to_string_lossy().into_owned(),
        })
    }

    /// Writes a pack as a zip (`stickers.json` and the files) to `dest`.
    pub fn export_pack(&self, pack: &str, dest: &Path) -> Result<()> {
        let (p, files): (PackFile, Vec<(String, Vec<u8>)>) = match pack {
            INKSTEAD_PACK | TWEMOJI_PACK => {
                let stickers = self.stickers(pack, "", "en")?;
                let mut entries = Vec::new();
                let mut files = Vec::new();
                for s in stickers {
                    let (file, bytes) = self.sticker_file(pack, &s.id)?;
                    entries.push(PackEntry {
                        id: s.id,
                        name: s.name,
                        keywords: s.keywords,
                        file: file.clone(),
                    });
                    files.push((file, bytes));
                }
                let name = if pack == INKSTEAD_PACK {
                    "Inkstead"
                } else {
                    "Twemoji"
                };
                (
                    PackFile {
                        version: 1,
                        id: pack.into(),
                        name: name.into(),
                        stickers: entries,
                    },
                    files,
                )
            }
            id => {
                let p = self.read_pack(id)?;
                let dir = self.pack_dir(id)?;
                let mut files = Vec::new();
                for s in p.stickers.iter().filter(|s| valid_file(&s.file)) {
                    let path = dir.join(&s.file);
                    files.push((s.file.clone(), fs::read(&path).at(&path)?));
                }
                (p, files)
            }
        };
        let file = fs::File::create(dest).at(dest)?;
        let mut zip = zip::ZipWriter::new(file);
        let opts = zip::write::SimpleFileOptions::default()
            .compression_method(zip::CompressionMethod::Deflated)
            .last_modified_time(zip::DateTime::default());
        let zip_err = |e: zip::result::ZipError| Error::InvalidArgument(format!("zip: {e}"));
        zip.start_file(PACK_FILE, opts).map_err(zip_err)?;
        let json = serde_json::to_string_pretty(&p).unwrap_or_default();
        zip.write_all(json.as_bytes()).at(dest)?;
        if pack == TWEMOJI_PACK {
            zip.start_file("LICENSE.txt", opts).map_err(zip_err)?;
            zip.write_all(TWEMOJI_ATTRIBUTION.as_bytes()).at(dest)?;
        }
        for (name, bytes) in files {
            zip.start_file(name, opts).map_err(zip_err)?;
            zip.write_all(&bytes).at(dest)?;
        }
        zip.finish().map_err(zip_err)?;
        Ok(())
    }

    /// Imports a pack zip as a new custom pack (a new id when the pack is
    /// already here or is a built-in one).
    pub fn import_pack(&self, zip_path: &Path) -> Result<StickerPack> {
        let meta = fs::metadata(zip_path).at(zip_path)?;
        if meta.len() > MAX_ZIP {
            return Err(Error::InvalidArgument(
                "the sticker pack is too large".into(),
            ));
        }
        let file = fs::File::open(zip_path).at(zip_path)?;
        let bad = |e: zip::result::ZipError| Error::Format {
            path: zip_path.to_owned(),
            message: format!("not a sticker pack: {e}"),
        };
        let mut zip = zip::ZipArchive::new(file).map_err(bad)?;
        let mut text = String::new();
        zip.by_name(PACK_FILE)
            .map_err(bad)?
            .take(MAX_PACK_JSON)
            .read_to_string(&mut text)
            .at(zip_path)?;
        let mut p: PackFile = serde_json::from_str(&text).map_err(|source| Error::Json {
            path: zip_path.to_owned(),
            source,
        })?;
        if !valid_pack_id(&p.id) || self.pack_dir(&p.id)?.exists() {
            p.id = new_id("sp");
        }
        p.version = 1;
        if p.name.trim().is_empty() {
            p.name = "Stickers".into();
        }
        let dir = self.pack_dir(&p.id)?;
        fs::create_dir_all(&dir).at(&dir)?;
        let mut kept = Vec::new();
        for s in std::mem::take(&mut p.stickers) {
            if !valid_file(&s.file) {
                continue;
            }
            let Ok(f) = zip.by_name(&s.file) else {
                continue;
            };
            if f.size() > MAX_STICKER {
                continue;
            }
            // The size in the zip is its own word: read no more than allowed.
            let mut bytes = Vec::new();
            if f.take(MAX_STICKER + 1).read_to_end(&mut bytes).is_err()
                || bytes.is_empty()
                || bytes.len() as u64 > MAX_STICKER
            {
                continue;
            }
            crate::util::write_atomic(&dir.join(&s.file), &bytes)?;
            kept.push(s);
        }
        p.stickers = kept;
        self.write_pack(&p)?;
        Ok(StickerPack {
            id: p.id,
            name: p.name,
            builtin: false,
            hidden: false,
        })
    }

    /// Vector art for showing a sticker in the sheet, `size` pt wide.
    pub fn sticker_art(&self, pack: &str, sticker: &str, size: f64) -> Result<TemplateArt> {
        let (file, bytes) = self.sticker_file(pack, sticker)?;
        art_of_file(&file, &bytes, size)
    }
}

/// The art of a sticker or asset file, scaled to `size` pt wide (`.inkj`
/// fragments keep their own size when `size` is 0).
pub fn art_of_file(file: &str, bytes: &[u8], size: f64) -> Result<TemplateArt> {
    match kind_of(file) {
        Some("ink") => {
            let mut art = art_of_inkj(bytes)?;
            if size > 0.0
                && let Ok(f) = crate::ink::inkj::InkjFile::parse(bytes, Path::new(file))
                && let Some(w) = f.page.width.filter(|w| *w > 0.0)
            {
                art.place(size / w, 0.0, 0.0);
            }
            Ok(art)
        }
        Some("svg") => {
            let text = std::str::from_utf8(bytes)
                .map_err(|_| Error::InvalidArgument("the SVG is not UTF-8".into()))?;
            art_of_svg(text, if size > 0.0 { size } else { 100.0 })
        }
        _ => Err(Error::InvalidArgument(format!("{file} has no vector art"))),
    }
}

fn hidden_set(lib: &Library) -> HashSet<String> {
    lib.setting(HIDDEN_SETTING)
        .ok()
        .flatten()
        .and_then(|v| serde_json::from_str::<Vec<String>>(&v).ok())
        .unwrap_or_default()
        .into_iter()
        .collect()
}

impl Library {
    /// The sticker store of this library.
    pub fn sticker_store(&self) -> StickerStore {
        let cache = self
            .data_dir()
            .map(|d| d.join("stickers"))
            .unwrap_or_else(|| {
                self.root()
                    .join(INKSTEAD_DIR)
                    .join("cache")
                    .join("stickers")
            });
        StickerStore::new(self.root(), cache)
    }

    pub fn sticker_packs(&self) -> Vec<StickerPack> {
        self.sticker_store().packs(&hidden_set(self))
    }

    pub fn stickers(&self, pack: &str, query: &str, lang: &str) -> Result<Vec<Sticker>> {
        self.sticker_store().stickers(pack, query, lang)
    }

    /// Hides or shows a pack in the sticker sheet, on every device.
    pub fn set_pack_hidden(&self, pack: &str, hidden: bool) -> Result<()> {
        let mut set: Vec<String> = hidden_set(self).into_iter().filter(|p| p != pack).collect();
        if hidden {
            set.push(pack.to_owned());
        }
        set.sort();
        self.set_setting(
            HIDDEN_SETTING,
            &serde_json::to_string(&set).unwrap_or_default(),
        )
    }

    pub fn export_pack(&self, pack: &str, dest: &Path) -> Result<()> {
        self.sticker_store().export_pack(pack, dest)
    }

    pub fn import_pack(&self, zip: &Path) -> Result<StickerPack> {
        self.track_import("pack", || self.import_pack_inner(zip))
    }

    fn import_pack_inner(&self, zip: &Path) -> Result<StickerPack> {
        let store = self.sticker_store();
        let pack = store.import_pack(zip)?;
        self.imported_bundle(&store.pack_dir(&pack.id)?, &pack.id, "sticker")?;
        Ok(pack)
    }

    /// Makes a sticker of a lasso selection (an `.inkj` fragment).
    pub fn sticker_from_selection(
        &self,
        notebook: &crate::ids::NotebookId,
        page: &crate::ids::PageId,
        sel: &crate::edit::Selection,
        name: &str,
        pack: &str,
    ) -> Result<Sticker> {
        let book = self.open_notebook_shared(notebook)?;
        let editor = book
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .open_editor(page)?;
        let fragment = editor.lock().unwrap_or_else(|e| e.into_inner()).copy(sel);
        let file = crate::ink::inkj::InkjFile::parse(fragment.as_bytes(), Path::new("sel.inkj"))?;
        if file.strokes.is_empty() && file.objects.is_empty() {
            return Err(Error::InvalidArgument("the selection is empty".into()));
        }
        self.sticker_store()
            .add_sticker(pack, name, "inkj", fragment.as_bytes())
    }

    /// Makes a sticker of a picture (PNG, background already removed by
    /// the app where it can).
    pub fn sticker_from_image(&self, png: &[u8], name: &str, pack: &str) -> Result<Sticker> {
        if !png.starts_with(b"\x89PNG\r\n\x1a\n") {
            return Err(Error::InvalidArgument(
                "a sticker picture must be a PNG".into(),
            ));
        }
        self.sticker_store().add_sticker(pack, name, "png", png)
    }

    pub fn sticker_art(&self, pack: &str, sticker: &str, size: f64) -> Result<TemplateArt> {
        self.sticker_store().sticker_art(pack, sticker, size)
    }
}

impl Notebook {
    /// Copies a sticker into the notebook's assets and returns its `src`
    /// for a `sticker` object.
    pub fn place_sticker(&self, pack: &str, sticker: &str) -> Result<String> {
        let store = StickerStore::for_notebook(&self.dir());
        let (file, bytes) = store.sticker_file(pack, sticker)?;
        let ext = file.rsplit_once('.').map(|(_, e)| e).unwrap_or("png");
        self.add_asset(&bytes, ext)
    }

    /// Vector art of an asset (`.inkj` sticker or SVG), in its own size;
    /// `None` for pictures and missing files.
    pub fn asset_art(&self, src: &str) -> Option<TemplateArt> {
        let bytes = self.asset_bytes(src)?;
        art_of_file(src, &bytes, 0.0).ok()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn library() -> (tempfile::TempDir, std::sync::Arc<Library>) {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open_shared(dir.path(), crate::OpenOptions::default()).unwrap();
        (dir, lib)
    }

    #[test]
    fn builtin_packs_list_and_search() {
        let (_dir, lib) = library();
        let packs = lib.sticker_packs();
        assert_eq!(packs[0].id, INKSTEAD_PACK);
        assert_eq!(packs[1].id, TWEMOJI_PACK);
        let all = lib.stickers(TWEMOJI_PACK, "", "en").unwrap();
        assert_eq!(all.len(), 300);
        assert!(Path::new(&all[0].path).is_file());
        let cats = lib.stickers(TWEMOJI_PACK, "cat", "en").unwrap();
        assert!(!cats.is_empty() && cats.len() < 40);
        let art = lib.sticker_art(TWEMOJI_PACK, &cats[0].id, 72.0).unwrap();
        assert!(art.paths.len() > 2);
        let stars = lib.stickers(INKSTEAD_PACK, "ster", "nl").unwrap();
        assert_eq!(stars[0].name, "Ster");
        let ar = lib.stickers(INKSTEAD_PACK, "قلب", "ar").unwrap();
        assert_eq!(ar[0].id, "heart");
        lib.set_pack_hidden(TWEMOJI_PACK, true).unwrap();
        assert!(lib.sticker_packs()[1].hidden);
        lib.set_pack_hidden(TWEMOJI_PACK, false).unwrap();
        assert!(!lib.sticker_packs()[1].hidden);
    }

    #[test]
    fn a_pack_that_inflates_to_far_more_than_its_size_is_cut_short() {
        use std::io::Write as _;
        let (dir, lib) = library();
        let zip_path = dir.path().join("bomb.zip");
        {
            let mut zip = zip::ZipWriter::new(fs::File::create(&zip_path).unwrap());
            let opts = zip::write::SimpleFileOptions::default()
                .compression_method(zip::CompressionMethod::Deflated);
            zip.start_file(PACK_FILE, opts).unwrap();
            zip.write_all(
                br#"{"id":"sp-bomb","name":"Bomb","stickers":[
                    {"id":"big","name":"Big","file":"big.png"},
                    {"id":"ok","name":"Fine","file":"ok.png"}]}"#,
            )
            .unwrap();
            // 48 MB of zeros, a few dozen KB packed.
            zip.start_file("big.png", opts).unwrap();
            let zeros = vec![0u8; 1 << 20];
            for _ in 0..48 {
                zip.write_all(&zeros).unwrap();
            }
            zip.start_file("ok.png", opts).unwrap();
            zip.write_all(b"\x89PNG\r\n\x1a\n0000").unwrap();
            zip.finish().unwrap();
        }
        assert!(fs::metadata(&zip_path).unwrap().len() < 1 << 20);
        let pack = lib.import_pack(&zip_path).unwrap();
        let ids: Vec<String> = lib
            .stickers(&pack.id, "", "en")
            .unwrap()
            .into_iter()
            .map(|s| s.id)
            .collect();
        assert_eq!(ids, ["ok"], "the oversized sticker is left out");
    }

    #[test]
    fn sticker_zip_round_trip() {
        let (dir, lib) = library();
        let summary = lib.create_notebook("Biology").unwrap();
        let id = crate::NotebookId::parse(&summary.id).unwrap();
        let book = lib.open_notebook_shared(&id).unwrap();
        let page = book.lock().unwrap().pages()[0].id.clone();
        let editor = book.lock().unwrap().open_editor(&page).unwrap();
        editor
            .lock()
            .unwrap()
            .add_stroke(
                crate::edit::tests::pen(),
                crate::edit::tests::horizontal(100.0),
            )
            .unwrap();
        let sel =
            editor
                .lock()
                .unwrap()
                .select_rect([0.0, 0.0, 600.0, 800.0], false, Default::default());
        assert_eq!(sel.strokes.len(), 1, "{sel:?}");
        let cell = lib
            .sticker_from_selection(&id, &page, &sel, "Cell", "")
            .unwrap();
        assert_eq!(cell.kind, "ink");
        let png = b"\x89PNG\r\n\x1a\n0000";
        let packs = lib.sticker_packs();
        let mine = packs.iter().find(|p| !p.builtin).unwrap().clone();
        assert_eq!(mine.name, "My stickers");
        lib.sticker_from_image(png, "Photo", &mine.id).unwrap();
        assert_eq!(lib.stickers(&mine.id, "", "en").unwrap().len(), 2);
        let zip = dir.path().join("pack.zip");
        lib.export_pack(&mine.id, &zip).unwrap();
        let imported = lib.import_pack(&zip).unwrap();
        assert_ne!(imported.id, mine.id);
        let back = lib.stickers(&imported.id, "", "en").unwrap();
        assert_eq!(back.len(), 2);
        assert_eq!(back[0].name, "Cell");
        let a = std::fs::read(&back[0].path).unwrap();
        let b = std::fs::read(&cell.path).unwrap();
        assert_eq!(a, b);
        // Placing copies the file into the notebook once.
        let b = book.lock().unwrap();
        let src = b.place_sticker(&imported.id, &back[0].id).unwrap();
        assert_eq!(src, b.place_sticker(&mine.id, &cell.id).unwrap());
        assert!(b.asset_art(&src).is_some());
        let star = b.place_sticker(INKSTEAD_PACK, "star").unwrap();
        assert!(star.ends_with(".inkj"));
        let emoji = b.place_sticker(TWEMOJI_PACK, "tw-1f600").unwrap();
        assert!(b.asset_art(&emoji).unwrap().paths.len() >= 3);
        // Built-in zips export too, with the attribution.
        let tw = dir.path().join("tw.zip");
        lib.export_pack(TWEMOJI_PACK, &tw).unwrap();
        let reimported = lib.import_pack(&tw).unwrap();
        assert_eq!(lib.stickers(&reimported.id, "", "en").unwrap().len(), 300);
    }
}
