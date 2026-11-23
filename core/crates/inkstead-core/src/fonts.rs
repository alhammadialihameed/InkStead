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

use std::collections::BTreeSet;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::AtomicBool;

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
/// The fonts the apps bundle: never kept, never removed.
pub const BUILT_IN: [&str; 8] = [
    "system",
    "serif",
    "inkstead",
    "mono",
    "handwriting",
    "caveat",
    "naskh",
    "sans-arabic",
];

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
    if !valid_id(&f.id) || BUILT_IN.contains(&f.id.as_str()) {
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
        let stop = AtomicBool::new(false);
        for file in &family.files {
            if self.fonts_dir().join(&family.id).join(&file.file).exists() {
                continue;
            }
            let part = temp.join(format!("{}.part", file.file));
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
                result = crate::sync::runtime().block_on(crate::speech::models::fetch(
                    url,
                    &part,
                    &stop,
                    &|_, _| {},
                ));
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
        let used = self.used_fonts();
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
                let files: Vec<(String, PathBuf)> = family
                    .files
                    .iter()
                    .map(|f| (f.style.clone(), d.path().join(&f.file)))
                    .filter(|(_, p)| p.is_file())
                    .collect();
                if files.is_empty() {
                    return None;
                }
                let size = files
                    .iter()
                    .filter_map(|(_, p)| fs::metadata(p).ok())
                    .map(|m| m.len())
                    .sum();
                Some(KeptFont {
                    used: used.contains(&family.id),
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
        let ids: Vec<String> = fs::read_dir(self.fonts_dir())
            .map(|d| {
                d.flatten()
                    .filter_map(|e| e.file_name().to_str().map(str::to_owned))
                    .filter(|n| valid_id(n))
                    .collect()
            })
            .unwrap_or_default();
        let mut used = BTreeSet::new();
        if ids.is_empty() {
            return used;
        }
        let mut stack = vec![self.root().to_owned()];
        while let Some(dir) = stack.pop() {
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
                    stack.push(path);
                    continue;
                }
                if !(name.ends_with(".inkj") || name.ends_with(".md")) {
                    continue;
                }
                let Ok(text) = fs::read_to_string(&path) else {
                    continue;
                };
                for id in &ids {
                    if names_font(&text, id) {
                        used.insert(id.clone());
                    }
                }
            }
            if used.len() == ids.len() {
                break;
            }
        }
        used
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

    #[test]
    fn built_in_fonts_are_not_catalog_fonts() {
        let mut m = catalog();
        m.families[0].id = "caveat".into();
        let (json, sig) = signed(&m);
        assert!(verify_manifest(&json, &sig, &manifest_keys()).is_err());
    }
}
