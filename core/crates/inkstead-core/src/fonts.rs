// SPDX-License-Identifier: GPL-3.0-or-later

//! More fonts (UI-27): a catalog of open fonts from Inkstead's own mirror,
//! and the fonts a library keeps.
//!
//! The catalog is a signed list (`inkstead-font-manifest/1`, signed with
//! the same Ed25519 key as the model manifest, AUD-09), kept in the app data
//! folder like the speech model list. Every family in it is under the SIL
//! Open Font License or Apache 2.0, so picking a font tells no third party
//! anything (Q-UI-15).
//!
//! A font picked for a note is downloaded once, checked against the list's
//! SHA-256 and kept in the library at `.inkstead/fonts/<family id>/`, with a
//! `font.json` that names it, so the library shows the same font on every
//! device and in its exports. Text boxes, sticky notes and Markdown notes
//! name a kept font by its family id in their `font` style; the apps
//! register the family's files from [`Library::kept_fonts`].

use std::collections::HashMap;
use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::SystemTime;

use serde::{Deserialize, Serialize};

use crate::error::{Error, IoContext, Result};
use crate::library::{INKSTEAD_DIR, Library};
use crate::speech::models::{file_sha256, manifest_keys};
use crate::util::write_atomic;

pub const MANIFEST_FORMAT: &str = "inkstead-font-manifest/1";
pub const MANIFEST_FILE: &str = "manifest.json";
pub const SIGNATURE_FILE: &str = "manifest.json.sig";
/// The catalog in the app data folder.
pub const CATALOG_DIR: &str = "fonts";
/// The kept fonts inside the library's `.inkstead/`.
pub const LIBRARY_DIR: &str = "fonts";
/// "Download over mobile data" (UI-27): synced per library, off by default. The apps know whether the
/// connection is mobile data; off, they download catalog fonts only over Wi-Fi or a cable.
pub const MOBILE_DATA_KEY: &str = "fonts.mobileData";
/// The file that names a kept family.
pub const FAMILY_FILE: &str = "font.json";
/// Where the catalog is published: the project's own mirror.
pub const MANIFEST_URLS: &[&str] =
    &["https://github.com/alhammadialihameed/inkstead/releases/download/fonts/manifest.json"];
/// The catalog's groups, in the order the app shows them.
pub const GROUPS: [&str; 7] = [
    "serif",
    "sans",
    "handwriting",
    "display",
    "mono",
    "arabic",
    "cjk",
];
/// The licenses a catalog font may have.
pub const LICENSES: [&str; 2] = ["OFL-1.1", "Apache-2.0"];
/// The fonts the apps bundle: never kept, never removed. The monospaced one
/// is `monospace` and the Caveat one `handwriting`, as HarmonyOS writes them
/// and as the font menus write them from UI-27 on.
pub const BUILT_IN: [&str; 7] = [
    "system",
    "serif",
    "inkstead",
    "monospace",
    "handwriting",
    "naskh",
    "sans-arabic",
];

/// Older names of built-in fonts, as notes may still have them (Android's
/// text box menu wrote `mono` and `caveat`): (old, name). Never a catalog id
/// either.
pub const BUILT_IN_ALIASES: [(&str, &str); 2] = [("mono", "monospace"), ("caveat", "handwriting")];

/// The name to use for a font a note names: an older built-in name becomes
/// today's (`mono` → `monospace`, `caveat` → `handwriting`); every other
/// name stays as it is.
pub fn font_name(name: &str) -> &str {
    BUILT_IN_ALIASES
        .iter()
        .find(|(old, _)| *old == name)
        .map_or(name, |(_, now)| now)
}

fn reserved(id: &str) -> bool {
    BUILT_IN.contains(&id) || BUILT_IN_ALIASES.iter().any(|(old, _)| *old == id)
}

/// The signed catalog.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct FontManifest {
    pub format: String,
    pub version: u64,
    pub families: Vec<FontFamily>,
}

/// A font family in the catalog, and in a kept family's `font.json`.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct FontFamily {
    /// `[a-z0-9-]+`, also the folder name and the `font` style value.
    pub id: String,
    /// The family name as the font calls itself ("Atkinson Hyperlegible").
    pub name: String,
    /// One of [`GROUPS`].
    pub group: String,
    /// One of [`LICENSES`].
    pub license: String,
    /// Scripts it covers (`latn`, `arab`, `jpan`, ...), for the preview.
    #[serde(default)]
    pub scripts: Vec<String>,
    pub files: Vec<FontFile>,
}

/// One file of a family: a style and where to get it.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct FontFile {
    /// `regular`, `bold`, `italic` or `bold-italic`.
    pub style: String,
    pub file: String,
    pub size: u64,
    pub sha256: String,
    #[serde(default)]
    pub urls: Vec<String>,
}

impl FontFamily {
    pub fn size(&self) -> u64 {
        self.files.iter().map(|f| f.size).sum()
    }
}

/// A family in the catalog as the "More fonts" list shows it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CatalogFont {
    pub id: String,
    pub name: String,
    pub group: String,
    pub license: String,
    pub scripts: Vec<String>,
    /// All its files, bytes.
    pub size: u64,
    /// Kept in this library already: it can be picked offline.
    pub kept: bool,
}

/// A family the library keeps ("Fonts in this library").
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct KeptFont {
    pub id: String,
    pub name: String,
    /// Bytes on disk.
    pub size: u64,
    /// The font files, to register, by style.
    pub files: Vec<(String, PathBuf)>,
    /// A note in the library uses it.
    pub used: bool,
    /// How many notes use it ("Used in 3 notes"): a Markdown note, a notebook (once, however many of
    /// its pages) or a handwriting block each count once.
    pub notes: u32,
}

fn valid_id(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 64
        && s.bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
        && !s.starts_with('-')
}

fn valid_file(s: &str) -> bool {
    !s.is_empty()
        && !s.contains(['/', '\\'])
        && !s.starts_with('.')
        && [".ttf", ".otf", ".ttc"]
            .iter()
            .any(|ext| s.to_ascii_lowercase().ends_with(ext))
}

fn valid_hex(s: &str) -> bool {
    s.len() == 64
        && s.bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
}

/// Checks a family's fields: what goes on disk and what the catalog may
/// hold.
fn check_family(f: &FontFamily) -> std::result::Result<(), String> {
    if !valid_id(&f.id) || reserved(&f.id) {
        return Err(format!("bad family id {:?}", f.id));
    }
    if !GROUPS.contains(&f.group.as_str()) {
        return Err(format!("{}: unknown group {:?}", f.id, f.group));
    }
    if !LICENSES.contains(&f.license.as_str()) {
        return Err(format!("{}: license {:?} is not open", f.id, f.license));
    }
    if f.files.is_empty() {
        return Err(format!("{}: no files", f.id));
    }
    for file in &f.files {
        if !valid_file(&file.file) || !valid_hex(&file.sha256) {
            return Err(format!("{}: bad file {:?}", f.id, file.file));
        }
        if !matches!(
            file.style.as_str(),
            "regular" | "bold" | "italic" | "bold-italic"
        ) {
            return Err(format!("{}: unknown style {:?}", f.id, file.style));
        }
    }
    Ok(())
}

/// Checks the catalog's signature (base64 Ed25519 over `json`) against
/// `keys` and reads it.
pub fn verify_manifest(json: &[u8], signature: &str, keys: &[[u8; 32]]) -> Result<FontManifest> {
    let bad = |m: &str| Error::InvalidArgument(format!("font manifest: {m}"));
    if keys.is_empty() {
        return Err(bad("this build has no key to check it with"));
    }
    let sig = crate::util::b64_decode(signature.trim()).ok_or_else(|| bad("bad signature"))?;
    if !keys
        .iter()
        .any(|k| crate::sync::crypto::verify(k, json, &sig))
    {
        return Err(bad("the signature does not match"));
    }
    let m: FontManifest = serde_json::from_slice(json).map_err(|e| bad(&e.to_string()))?;
    if m.format != MANIFEST_FORMAT {
        return Err(bad("unknown format"));
    }
    let mut ids = BTreeSet::new();
    for f in &m.families {
        check_family(f).map_err(|e| bad(&e))?;
        if !ids.insert(f.id.as_str()) {
            return Err(bad(&format!("{} is listed twice", f.id)));
        }
    }
    Ok(m)
}

/// The families matching `query` (in the name, any case) in `group` (all
/// groups when empty), by name.
pub fn search<'a>(m: &'a FontManifest, query: &str, group: &str) -> Vec<&'a FontFamily> {
    let q = query.trim().to_lowercase();
    let mut out: Vec<&FontFamily> = m
        .families
        .iter()
        .filter(|f| group.is_empty() || f.group == group)
        .filter(|f| q.is_empty() || f.name.to_lowercase().contains(&q) || f.id.contains(&q))
        .collect();
    out.sort_by_key(|f| f.name.to_lowercase());
    out
}

/// Whether `text` (a page file or a note) names font `id` in a style.
fn names_font(text: &str, id: &str) -> bool {
    text.contains(&format!("\"font\":\"{id}\""))
        || text.contains(&format!("\"font\": \"{id}\""))
        || text.contains(&format!("font: {id}\n"))
}

/// A font file's size and time as last seen, and its SHA-256 then.
type Seen = HashMap<PathBuf, (u64, Option<SystemTime>, String)>;

/// Whether the font file at `path` has `size` bytes and the SHA-256 `sha256`. The hash is
/// worked out once per file as it is on disk (its size and time), so loading the fonts again
/// costs a look at each file, not a read.
fn file_matches(path: &Path, size: u64, sha256: &str) -> bool {
    static SEEN: Mutex<Option<Seen>> = Mutex::new(None);
    let Ok(meta) = fs::metadata(path) else {
        return false;
    };
    if !meta.is_file() || meta.len() != size {
        return false;
    }
    let stamp = (meta.len(), meta.modified().ok());
    let mut seen = SEEN.lock().unwrap_or_else(|e| e.into_inner());
    let seen = seen.get_or_insert_with(HashMap::new);
    if let Some((len, time, hash)) = seen.get(path)
        && (*len, *time) == stamp
    {
        return hash == sha256;
    }
    let Ok(hash) = file_sha256(path) else {
        return false;
    };
    let ok = hash == sha256;
    seen.insert(path.to_owned(), (stamp.0, stamp.1, hash));
    ok
}

impl Library {
    /// `<app data>/fonts/`: the catalog on this device.
    fn font_catalog_dir(&self) -> Result<PathBuf> {
        let base = self
            .app_data_dir()
            .ok_or_else(|| Error::NotFound("no app data folder for the font list".into()))?;
        let dir = base.join(CATALOG_DIR);
        fs::create_dir_all(&dir).at(&dir)?;
        Ok(dir)
    }

    /// `.inkstead/fonts/` in the library: the kept fonts.
    pub fn fonts_dir(&self) -> PathBuf {
        self.root().join(INKSTEAD_DIR).join(LIBRARY_DIR)
    }

    /// The last verified font catalog on this device.
    pub fn font_manifest(&self) -> Option<FontManifest> {
        let dir = self.font_catalog_dir().ok()?;
        let json = fs::read(dir.join(MANIFEST_FILE)).ok()?;
        let sig = fs::read_to_string(dir.join(SIGNATURE_FILE)).ok()?;
        verify_manifest(&json, &sig, &manifest_keys()).ok()
    }

    /// Checks and keeps a catalog the app fetched (or a managed
    /// configuration supplied). An older one than the kept one is refused.
    /// Returns its version.
    pub fn set_font_manifest(&self, json: &[u8], signature: &str) -> Result<u64> {
        let m = verify_manifest(json, signature, &manifest_keys())?;
        if let Some(old) = self.font_manifest()
            && old.version > m.version
        {
            return Err(Error::InvalidArgument(format!(
                "font manifest {} is older than {}",
                m.version, old.version
            )));
        }
        let dir = self.font_catalog_dir()?;
        write_atomic(&dir.join(MANIFEST_FILE), json)?;
        write_atomic(&dir.join(SIGNATURE_FILE), signature.trim().as_bytes())?;
        Ok(m.version)
    }

    /// Fetches the catalog from the mirror (or `base_url/manifest.json`)
    /// and keeps it. Blocking.
    pub fn refresh_font_manifest(&self, base_url: Option<&str>) -> Result<u64> {
        let urls: Vec<String> = match base_url.map(str::trim).filter(|u| !u.is_empty()) {
            Some(b) => vec![format!("{}/{MANIFEST_FILE}", b.trim_end_matches('/'))],
            None => MANIFEST_URLS.iter().map(|u| (*u).to_owned()).collect(),
        };
        let mut last = String::from("no address");
        for url in urls {
            let got = crate::sync::runtime().block_on(async {
                let http = crate::speech::models::http();
                let json = http.get(&url).send().await.map_err(|e| e.to_string())?;
                if !json.status().is_success() {
                    return Err(format!("HTTP {}", json.status().as_u16()));
                }
                let json = json.bytes().await.map_err(|e| e.to_string())?;
                let sig = http
                    .get(format!("{url}.sig"))
                    .send()
                    .await
                    .map_err(|e| e.to_string())?;
                if !sig.status().is_success() {
                    return Err(format!("HTTP {}", sig.status().as_u16()));
                }
                let sig = sig.text().await.map_err(|e| e.to_string())?;
                Ok::<_, String>((json.to_vec(), sig))
            });
            match got {
                Ok((json, sig)) => return self.set_font_manifest(&json, &sig),
                Err(e) => last = format!("{url}: {e}"),
            }
        }
        Err(Error::NotFound(format!("font list not available ({last})")))
    }

    /// "More fonts": the catalog's families matching `query` in `group`,
    /// with whether the library keeps them. Empty without a catalog.
    pub fn font_catalog(&self, query: &str, group: &str) -> Vec<CatalogFont> {
        let Some(m) = self.font_manifest() else {
            return Vec::new();
        };
        let kept: BTreeSet<String> = self.kept_fonts().into_iter().map(|k| k.id).collect();
        search(&m, query, group)
            .into_iter()
            .map(|f| CatalogFont {
                id: f.id.clone(),
                name: f.name.clone(),
                group: f.group.clone(),
                license: f.license.clone(),
                scripts: f.scripts.clone(),
                size: f.size(),
                kept: kept.contains(&f.id),
            })
            .collect()
    }

    /// Keeps a downloaded font file in the library, after checking it
    /// against the catalog entry. The download is moved (or copied) into
    /// `.inkstead/fonts/<id>/`; a file that doesn't match is deleted.
    pub fn keep_font_file(
        &self,
        family: &FontFamily,
        style: &str,
        downloaded: &Path,
    ) -> Result<PathBuf> {
        check_family(family).map_err(Error::InvalidArgument)?;
        let entry = family
            .files
            .iter()
            .find(|f| f.style == style)
            .ok_or_else(|| Error::NotFound(format!("{} {style}", family.id)))?;
        let size = fs::metadata(downloaded).at(downloaded)?.len();
        let hash = file_sha256(downloaded)?;
        if size != entry.size || hash != entry.sha256 {
            let _ = fs::remove_file(downloaded);
            return Err(Error::Format {
                path: downloaded.to_owned(),
                message: "the downloaded font does not match the font list and was deleted".into(),
            });
        }
        let dir = self.fonts_dir().join(&family.id);
        fs::create_dir_all(&dir).at(&dir)?;
        let target = dir.join(&entry.file);
        if fs::rename(downloaded, &target).is_err() {
            fs::copy(downloaded, &target).at(&target)?;
            let _ = fs::remove_file(downloaded);
        }
        // The family as kept: its name and only the files that are here.
        let mut kept = family.clone();
        kept.files
            .retain(|f| f.style == style || dir.join(&f.file).exists());
        for f in &mut kept.files {
            f.urls.clear();
        }
        let json =
            serde_json::to_vec_pretty(&kept).map_err(|e| Error::InvalidArgument(e.to_string()))?;
        write_atomic(&dir.join(FAMILY_FILE), &json)?;
        Ok(target)
    }

    /// Downloads a catalog family's files once and keeps them in the
    /// library (UI-27: "Picking one downloads it once"). Already kept files
    /// are not fetched again. Blocking: run it off the main thread.
    pub fn download_font(&self, id: &str, base_url: Option<&str>) -> Result<KeptFont> {
        let family = self
            .font_manifest()
            .and_then(|m| m.families.into_iter().find(|f| f.id == id))
            .ok_or_else(|| {
                Error::NotFound("the font list is not available; connect and try again".into())
            })?;
        let temp = self.font_catalog_dir()?.join("downloads");
        fs::create_dir_all(&temp).at(&temp)?;
        for file in &family.files {
            if self.fonts_dir().join(&family.id).join(&file.file).exists() {
                continue;
            }
            let part = temp.join(format!("{}.part", file.file));
            // Never more than the font list says: a download that grows past it is stopped
            // and deleted (a left-over part that is already too big too).
            if fs::metadata(&part).is_ok_and(|m| m.len() > file.size) {
                let _ = fs::remove_file(&part);
            }
            let stop = AtomicBool::new(false);
            let too_big = AtomicBool::new(false);
            let limit = file.size;
            let watch = |done: u64, total: u64| {
                if done > limit || total > limit {
                    too_big.store(true, Ordering::SeqCst);
                    stop.store(true, Ordering::SeqCst);
                }
            };
            let urls: Vec<String> = match base_url.map(str::trim).filter(|u| !u.is_empty()) {
                Some(b) => vec![format!(
                    "{}/{}/{}",
                    b.trim_end_matches('/'),
                    family.id,
                    file.file
                )],
                None => file.urls.clone(),
            };
            let mut result: std::result::Result<(), String> = Err("no address".into());
            for url in &urls {
                result = crate::sync::runtime()
                    .block_on(crate::speech::models::fetch(url, &part, &stop, &watch));
                if too_big.load(Ordering::SeqCst) {
                    let _ = fs::remove_file(&part);
                    return Err(Error::Format {
                        path: part.clone(),
                        message: format!("{url} is larger than the font list says"),
                    });
                }
                if result.is_ok() {
                    break;
                }
            }
            result.map_err(|e| Error::NotFound(format!("could not download {id}: {e}")))?;
            self.keep_font_file(&family, &file.style, &part)?;
        }
        self.kept_fonts()
            .into_iter()
            .find(|k| k.id == id)
            .ok_or_else(|| Error::NotFound(format!("font {id}")))
    }

    /// "Fonts in this library": every kept family with its size, files and
    /// whether a note uses it.
    pub fn kept_fonts(&self) -> Vec<KeptFont> {
        let usage = self.font_usage();
        let catalog = self.font_manifest();
        let Ok(dirs) = fs::read_dir(self.fonts_dir()) else {
            return Vec::new();
        };
        let mut out: Vec<KeptFont> = dirs
            .flatten()
            .filter_map(|d| {
                let json = fs::read(d.path().join(FAMILY_FILE)).ok()?;
                let family: FontFamily = serde_json::from_slice(&json).ok()?;
                check_family(&family).ok()?;
                if d.file_name().to_str() != Some(family.id.as_str()) {
                    return None;
                }
                // Every time, each file against the signed font list on this device (or, without
                // one, against its own entry): a file or family that arrived some other way, such
                // as through a synced library folder, is not drawn.
                let listed = catalog
                    .as_ref()
                    .map(|m| m.families.iter().find(|f| f.id == family.id));
                if let Some(None) = listed {
                    return None;
                }
                let files: Vec<(String, PathBuf)> = family
                    .files
                    .iter()
                    .filter(|f| {
                        let expected = match listed {
                            Some(Some(signed)) => match signed
                                .files
                                .iter()
                                .find(|s| s.file == f.file && s.style == f.style)
                            {
                                Some(s) => s,
                                None => return false,
                            },
                            _ => *f,
                        };
                        file_matches(&d.path().join(&f.file), expected.size, &expected.sha256)
                    })
                    .map(|f| (f.style.clone(), d.path().join(&f.file)))
                    .collect();
                if files.is_empty() {
                    return None;
                }
                let size = files
                    .iter()
                    .filter_map(|(_, p)| fs::metadata(p).ok())
                    .map(|m| m.len())
                    .sum();
                let notes = usage.get(&family.id).copied().unwrap_or(0);
                Some(KeptFont {
                    used: notes > 0,
                    notes,
                    id: family.id,
                    name: family.name,
                    size,
                    files,
                })
            })
            .collect();
        out.sort_by_key(|f| f.name.to_lowercase());
        out
    }

    /// The kept families a note in the library names: in a text box's or
    /// sticky note's style in a page file, or in a Markdown note's `font`
    /// property.
    pub fn used_fonts(&self) -> BTreeSet<String> {
        self.font_usage().into_keys().collect()
    }

    /// For each kept family a note names, how many notes name it. A notebook counts once however
    /// many of its pages use the font; a Markdown note and a handwriting block count once each.
    pub fn font_usage(&self) -> BTreeMap<String, u32> {
        let ids: Vec<String> = fs::read_dir(self.fonts_dir())
            .map(|d| {
                d.flatten()
                    .filter_map(|e| e.file_name().to_str().map(str::to_owned))
                    .filter(|n| valid_id(n))
                    .collect()
            })
            .unwrap_or_default();
        let mut notes: BTreeMap<String, BTreeSet<PathBuf>> = BTreeMap::new();
        if ids.is_empty() {
            return BTreeMap::new();
        }
        // (folder, the notebook it is in)
        let mut stack: Vec<(PathBuf, Option<PathBuf>)> = vec![(self.root().to_owned(), None)];
        while let Some((dir, notebook)) = stack.pop() {
            let Ok(entries) = fs::read_dir(&dir) else {
                continue;
            };
            for e in entries.flatten() {
                let path = e.path();
                let name = e.file_name();
                let name = name.to_string_lossy();
                if name.starts_with('.') {
                    continue;
                }
                if path.is_dir() {
                    let inside = notebook
                        .clone()
                        .or_else(|| name.ends_with(".ink").then(|| path.clone()));
                    stack.push((path, inside));
                    continue;
                }
                if !(name.ends_with(".inkj") || name.ends_with(".md")) {
                    continue;
                }
                let Ok(text) = fs::read_to_string(&path) else {
                    continue;
                };
                let note = notebook.clone().unwrap_or_else(|| path.clone());
                for id in &ids {
                    if names_font(&text, id) {
                        notes.entry(id.clone()).or_default().insert(note.clone());
                    }
                }
            }
        }
        notes
            .into_iter()
            .map(|(id, set)| (id, u32::try_from(set.len()).unwrap_or(u32::MAX)))
            .collect()
    }

    /// Removes one kept family ("Remove" in Fonts in this library). A family a note uses stays, so
    /// the note looks the same on every device and in its PDF.
    pub fn remove_font(&self, id: &str) -> Result<()> {
        if !valid_id(id) {
            return Err(Error::InvalidArgument(format!("not a font id: {id}")));
        }
        let dir = self.fonts_dir().join(id);
        if !dir.is_dir() {
            return Err(Error::NotFound(format!("font {id}")));
        }
        if self.used_fonts().contains(id) {
            return Err(Error::InvalidArgument(format!(
                "the font {id} is used in a note"
            )));
        }
        fs::remove_dir_all(&dir).at(&dir)
    }

    /// "Download over mobile data" (UI-27): off by default.
    pub fn fonts_over_mobile_data(&self) -> bool {
        crate::templates::setting_bool(self, MOBILE_DATA_KEY, false)
    }

    pub fn set_fonts_over_mobile_data(&self, on: bool) -> Result<()> {
        self.set_setting(MOBILE_DATA_KEY, if on { "true" } else { "false" })
    }

    /// Removes the kept families no note uses; returns how many.
    pub fn remove_unused_fonts(&self) -> Result<u32> {
        let mut removed = 0;
        for f in self.kept_fonts().into_iter().filter(|f| !f.used) {
            let dir = self.fonts_dir().join(&f.id);
            fs::remove_dir_all(&dir).at(&dir)?;
            removed += 1;
        }
        Ok(removed)
    }
}

#[cfg(test)]
mod tests {
    /// An old note's `mono` and `caveat` read as the built-in `monospace` and `handwriting`;
    /// none of them can be a catalog id.
    #[test]
    fn mono_and_caveat_are_old_names() {
        assert_eq!(super::font_name("mono"), "monospace");
        assert_eq!(super::font_name("caveat"), "handwriting");
        assert_eq!(super::font_name("handwriting"), "handwriting");
        assert!(super::reserved("caveat") && super::reserved("handwriting"));
        assert_eq!(super::font_name("monospace"), "monospace");
        assert_eq!(
            super::font_name("atkinson-hyperlegible"),
            "atkinson-hyperlegible"
        );
        assert!(super::reserved("mono") && super::reserved("monospace"));
        assert!(super::BUILT_IN.contains(&"monospace"));
        for name in crate::objects::text::FONTS {
            assert_eq!(super::font_name(name), name, "{name} is an old name");
        }
    }

    use super::*;
    use crate::speech::models::{TEST_KEYS, sign_manifest};

    const SEED: [u8; 32] = [7; 32];

    fn family(id: &str, name: &str, group: &str, bytes: &[u8]) -> FontFamily {
        let hash = {
            use sha2::{Digest, Sha256};
            let mut h = Sha256::new();
            h.update(bytes);
            h.finalize()
                .iter()
                .map(|b| format!("{b:02x}"))
                .collect::<String>()
        };
        FontFamily {
            id: id.into(),
            name: name.into(),
            group: group.into(),
            license: "OFL-1.1".into(),
            scripts: vec!["latn".into()],
            files: vec![FontFile {
                style: "regular".into(),
                file: format!("{name}-Regular.ttf").replace(' ', ""),
                size: bytes.len() as u64,
                sha256: hash,
                urls: vec![format!("https://example.invalid/{id}.ttf")],
            }],
        }
    }

    fn signed(m: &FontManifest) -> (Vec<u8>, String) {
        let json = serde_json::to_vec(m).unwrap();
        let (sig, public) = sign_manifest(&json, &SEED);
        let key: [u8; 32] = crate::util::b64_decode(&public)
            .unwrap()
            .try_into()
            .unwrap();
        let mut keys = TEST_KEYS.lock().unwrap_or_else(|e| e.into_inner());
        if !keys.contains(&key) {
            keys.push(key);
        }
        (json, sig)
    }

    fn catalog() -> FontManifest {
        FontManifest {
            format: MANIFEST_FORMAT.into(),
            version: 3,
            families: vec![
                family(
                    "atkinson-hyperlegible",
                    "Atkinson Hyperlegible",
                    "sans",
                    b"atk",
                ),
                family("noto-naskh", "Noto Naskh", "arabic", b"naskh"),
                family("fredoka", "Fredoka", "display", b"fredoka"),
                family("eb-garamond", "EB Garamond", "serif", b"garamond"),
            ],
        }
    }

    fn library() -> (tempfile::TempDir, tempfile::TempDir, Library) {
        let root = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let lib = Library::open_with(
            root.path(),
            crate::library::OpenOptions {
                app_data_dir: Some(data.path().to_owned()),
                ..Default::default()
            },
        )
        .unwrap();
        (root, data, lib)
    }

    #[test]
    fn only_a_signed_open_catalog_is_kept() {
        let (_r, _d, lib) = library();
        let m = catalog();
        let (json, sig) = signed(&m);
        assert_eq!(lib.set_font_manifest(&json, &sig).unwrap(), 3);
        assert_eq!(lib.font_manifest().unwrap(), m);
        // A changed byte breaks the signature.
        let mut forged = json.clone();
        forged[10] ^= 1;
        assert!(lib.set_font_manifest(&forged, &sig).is_err());
        // A font that isn't open is refused, signed or not.
        let mut closed = catalog();
        closed.families[0].license = "Proprietary".into();
        let (json, sig) = signed(&closed);
        assert!(verify_manifest(&json, &sig, &manifest_keys()).is_err());
        // A path in a file name is refused.
        let mut sneaky = catalog();
        sneaky.families[0].files[0].file = "../x.ttf".into();
        let (json, sig) = signed(&sneaky);
        assert!(verify_manifest(&json, &sig, &manifest_keys()).is_err());
        // An older catalog than the kept one is refused.
        let mut old = catalog();
        old.version = 2;
        let (json, sig) = signed(&old);
        assert!(lib.set_font_manifest(&json, &sig).is_err());
    }

    #[test]
    fn the_catalog_searches_by_name_and_group() {
        let m = catalog();
        let names = |v: Vec<&FontFamily>| v.into_iter().map(|f| f.id.clone()).collect::<Vec<_>>();
        assert_eq!(
            names(search(&m, "", "")),
            vec![
                "atkinson-hyperlegible",
                "eb-garamond",
                "fredoka",
                "noto-naskh"
            ]
        );
        assert_eq!(names(search(&m, "GARA", "")), vec!["eb-garamond"]);
        assert_eq!(names(search(&m, "", "arabic")), vec!["noto-naskh"]);
        assert!(search(&m, "garamond", "sans").is_empty());
    }

    #[test]
    fn a_picked_font_is_kept_once_in_the_library_and_removed_when_unused() {
        let (root, data, lib) = library();
        let m = catalog();
        let (json, sig) = signed(&m);
        lib.set_font_manifest(&json, &sig).unwrap();
        let fam = &m.families[0];
        // A download that doesn't match is refused and deleted.
        let bad = data.path().join("bad.part");
        fs::write(&bad, b"not atk").unwrap();
        assert!(lib.keep_font_file(fam, "regular", &bad).is_err());
        assert!(!bad.exists());
        // A matching one is kept under .inkstead/fonts/<id>/.
        let part = data.path().join("atk.part");
        fs::write(&part, b"atk").unwrap();
        let kept = lib.keep_font_file(fam, "regular", &part).unwrap();
        assert!(kept.starts_with(root.path().join(".inkstead/fonts/atkinson-hyperlegible")));
        let list = lib.kept_fonts();
        assert_eq!(list.len(), 1);
        assert_eq!(list[0].name, "Atkinson Hyperlegible");
        assert_eq!(list[0].size, 3);
        assert_eq!(list[0].files[0].0, "regular");
        assert!(!list[0].used);
        let shown = lib.font_catalog("", "sans");
        assert!(shown[0].kept);
        // A text box that uses it: it stays.
        let book = root.path().join("Essay.ink");
        fs::create_dir_all(&book).unwrap();
        fs::write(
            book.join("p-1.inkj"),
            r#"{"objects":[{"type":"text","style":{"font":"atkinson-hyperlegible"}}]}"#,
        )
        .unwrap();
        assert!(lib.kept_fonts()[0].used);
        assert_eq!(lib.remove_unused_fonts().unwrap(), 0);
        // Once no note uses it, "remove unused" takes it away.
        fs::remove_file(book.join("p-1.inkj")).unwrap();
        assert_eq!(lib.remove_unused_fonts().unwrap(), 1);
        assert!(lib.kept_fonts().is_empty());
    }

    /// Keeps the first two catalog families in the library.
    fn keep_two(root: &Path, data: &Path, lib: &Library) {
        let m = catalog();
        let (json, sig) = signed(&m);
        lib.set_font_manifest(&json, &sig).unwrap();
        for (fam, bytes) in [
            (&m.families[0], b"atk".as_slice()),
            (&m.families[1], b"naskh".as_slice()),
        ] {
            let part = data.join(format!("{}.part", fam.id));
            fs::write(&part, bytes).unwrap();
            lib.keep_font_file(fam, "regular", &part).unwrap();
        }
        assert!(root.join(".inkstead/fonts/noto-naskh").is_dir());
    }

    #[test]
    fn each_kept_font_counts_the_notes_that_use_it() {
        let (root, data, lib) = library();
        keep_two(root.path(), data.path(), &lib);
        // A notebook with the font on two pages counts once.
        let book = root.path().join("Essay.ink");
        fs::create_dir_all(book.join("pages")).unwrap();
        let page = r#"{"objects":[{"type":"text","style":{"font":"atkinson-hyperlegible"}}]}"#;
        fs::write(book.join("p-1.inkj"), page).unwrap();
        fs::write(book.join("pages/p-2.inkj"), page).unwrap();
        // Two Markdown notes, one in a folder.
        fs::create_dir_all(root.path().join("Biology")).unwrap();
        fs::write(
            root.path().join("Cells.md"),
            "---\nfont: atkinson-hyperlegible\n---\n# Cells\n",
        )
        .unwrap();
        fs::write(
            root.path().join("Biology/Osmosis.md"),
            "---\nfont: atkinson-hyperlegible\n---\nWater.\n",
        )
        .unwrap();
        let usage = lib.font_usage();
        assert_eq!(usage.get("atkinson-hyperlegible"), Some(&3));
        assert_eq!(usage.get("noto-naskh"), None);
        let kept = lib.kept_fonts();
        let atk = kept
            .iter()
            .find(|f| f.id == "atkinson-hyperlegible")
            .unwrap();
        assert_eq!((atk.notes, atk.used), (3, true));
        let naskh = kept.iter().find(|f| f.id == "noto-naskh").unwrap();
        assert_eq!((naskh.notes, naskh.used), (0, false));
        assert_eq!(
            lib.used_fonts().into_iter().collect::<Vec<_>>(),
            vec!["atkinson-hyperlegible".to_owned()]
        );
    }

    #[test]
    fn one_unused_font_can_be_removed_but_not_one_a_note_uses() {
        let (root, data, lib) = library();
        keep_two(root.path(), data.path(), &lib);
        fs::write(
            root.path().join("Cells.md"),
            "---\nfont: atkinson-hyperlegible\n---\n# Cells\n",
        )
        .unwrap();
        // Used: it stays.
        assert!(matches!(
            lib.remove_font("atkinson-hyperlegible"),
            Err(Error::InvalidArgument(_))
        ));
        assert!(
            root.path()
                .join(".inkstead/fonts/atkinson-hyperlegible")
                .is_dir()
        );
        // Not used: only that one goes.
        lib.remove_font("noto-naskh").unwrap();
        let ids: Vec<String> = lib.kept_fonts().into_iter().map(|f| f.id).collect();
        assert_eq!(ids, vec!["atkinson-hyperlegible"]);
        // Unknown and unsafe ids are refused.
        assert!(matches!(
            lib.remove_font("noto-naskh"),
            Err(Error::NotFound(_))
        ));
        assert!(matches!(
            lib.remove_font("../fonts"),
            Err(Error::InvalidArgument(_))
        ));
    }

    #[test]
    fn fonts_over_mobile_data_is_off_until_turned_on() {
        let (_r, _d, lib) = library();
        assert!(!lib.fonts_over_mobile_data());
        lib.set_fonts_over_mobile_data(true).unwrap();
        assert!(lib.fonts_over_mobile_data());
        lib.set_fonts_over_mobile_data(false).unwrap();
        assert!(!lib.fonts_over_mobile_data());
    }

    #[test]
    fn built_in_fonts_are_not_catalog_fonts() {
        let mut m = catalog();
        m.families[0].id = "caveat".into();
        let (json, sig) = signed(&m);
        assert!(verify_manifest(&json, &sig, &manifest_keys()).is_err());
    }

    /// A kept font is checked against the signed font list every time the fonts load: a file
    /// replaced later, or a family that arrived through a synced library folder, is not drawn.
    #[test]
    fn kept_fonts_are_checked_every_time_they_load() {
        let (root, data, lib) = library();
        let m = catalog();
        let (json, sig) = signed(&m);
        lib.set_font_manifest(&json, &sig).unwrap();
        let part = data.path().join("atk.part");
        fs::write(&part, b"atk").unwrap();
        let kept = lib
            .keep_font_file(&m.families[0], "regular", &part)
            .unwrap();
        assert_eq!(lib.kept_fonts().len(), 1);
        // The file is changed afterwards (same size): no longer drawn; put back, drawn again.
        std::thread::sleep(std::time::Duration::from_millis(20));
        fs::write(&kept, b"evl").unwrap();
        assert!(lib.kept_fonts().is_empty(), "a changed font file was drawn");
        std::thread::sleep(std::time::Duration::from_millis(20));
        fs::write(&kept, b"atk").unwrap();
        assert_eq!(lib.kept_fonts().len(), 1);

        // A family written straight into the folder (a sync), with a font.json that matches its
        // own file but not the signed list: not drawn.
        let fonts = root.path().join(".inkstead/fonts");
        let mut fake = family("fredoka", "Fredoka", "display", b"evil font");
        fake.files[0].urls.clear();
        fs::create_dir_all(fonts.join("fredoka")).unwrap();
        fs::write(
            fonts.join("fredoka").join(&fake.files[0].file),
            b"evil font",
        )
        .unwrap();
        fs::write(
            fonts.join("fredoka").join(FAMILY_FILE),
            serde_json::to_vec(&fake).unwrap(),
        )
        .unwrap();
        // And one the signed list doesn't have at all.
        let mut other = family("not-listed", "Not Listed", "sans", b"other");
        other.files[0].urls.clear();
        fs::create_dir_all(fonts.join("not-listed")).unwrap();
        fs::write(
            fonts.join("not-listed").join(&other.files[0].file),
            b"other",
        )
        .unwrap();
        fs::write(
            fonts.join("not-listed").join(FAMILY_FILE),
            serde_json::to_vec(&other).unwrap(),
        )
        .unwrap();
        let ids: Vec<String> = lib.kept_fonts().into_iter().map(|k| k.id).collect();
        assert_eq!(ids, vec!["atkinson-hyperlegible".to_owned()]);
    }

    /// A font download stops as soon as it grows past the size in the font list, and nothing of
    /// it is kept.
    #[test]
    fn a_font_download_is_capped_at_its_listed_size() {
        use std::io::{Read, Write};
        let (root, data, lib) = library();
        let m = catalog();
        let (json, sig) = signed(&m);
        lib.set_font_manifest(&json, &sig).unwrap();
        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let port = listener.local_addr().unwrap().port();
        let server = std::thread::spawn(move || {
            if let Ok((mut c, _)) = listener.accept() {
                let mut buf = [0u8; 2048];
                let _ = c.read(&mut buf);
                // Far more than the 3 bytes the list gives, without saying so up front.
                let _ = c.write_all(b"HTTP/1.1 200 OK\r\nConnection: close\r\n\r\n");
                for _ in 0..64 {
                    if c.write_all(&[b'x'; 16 * 1024]).is_err() {
                        break;
                    }
                }
            }
        });
        let base = format!("http://127.0.0.1:{port}");
        let err = lib
            .download_font("atkinson-hyperlegible", Some(&base))
            .unwrap_err();
        assert!(
            err.to_string().contains("larger than the font list says"),
            "{err}"
        );
        let _ = server.join();
        assert!(lib.kept_fonts().is_empty());
        assert!(
            !root
                .path()
                .join(".inkstead/fonts/atkinson-hyperlegible")
                .exists()
        );
        let leftovers: Vec<_> = walk_files(data.path())
            .into_iter()
            .filter(|p| p.to_string_lossy().ends_with(".part"))
            .collect();
        assert!(leftovers.is_empty(), "{leftovers:?}");
    }

    fn walk_files(dir: &Path) -> Vec<PathBuf> {
        let mut out = Vec::new();
        for e in fs::read_dir(dir).into_iter().flatten().flatten() {
            let p = e.path();
            if p.is_dir() {
                out.extend(walk_files(&p));
            } else {
                out.push(p);
            }
        }
        out
    }
}
