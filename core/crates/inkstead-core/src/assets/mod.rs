// SPDX-License-Identifier: GPL-3.0-or-later

//! Notebook assets (PAG-17, PAG-18): images and sticker art that objects
//! point at. Each file is stored once, under the first 16 hex digits of
//! its SHA-256: `Name.ink/assets/<hash>.<ext>`. An image object keeps
//! `src: "assets/<hash>.<ext>"`; only the object travels through the CRDT.
//!
//! Adding the same bytes twice gives the same name and writes nothing new,
//! so a picture pasted on ten pages costs its size once.

pub mod art;

use std::fs;
use std::path::PathBuf;

use sha2::{Digest, Sha256};

use crate::doc::notebook::Notebook;
use crate::error::{Error, IoContext, Result};

/// The folder inside a notebook.
pub const DIR: &str = "assets";
/// The largest asset accepted, bytes.
pub const MAX_SIZE: usize = 64 * 1024 * 1024;

/// The stored name of some bytes: 16 hex digits of SHA-256 and the
/// extension, lowercase.
pub fn asset_name(bytes: &[u8], ext: &str) -> Result<String> {
    let ext = clean_ext(ext)?;
    let digest = Sha256::digest(bytes);
    let hex: String = digest[..8].iter().map(|b| format!("{b:02x}")).collect();
    Ok(format!("{hex}.{ext}"))
}

fn clean_ext(ext: &str) -> Result<String> {
    let ext = ext.trim_start_matches('.').to_ascii_lowercase();
    let ext = if ext == "jpeg" { "jpg".to_owned() } else { ext };
    if ext.is_empty() || ext.len() > 8 || !ext.bytes().all(|b| b.is_ascii_alphanumeric()) {
        return Err(Error::InvalidArgument(format!(
            "asset extension {ext:?} is not valid"
        )));
    }
    Ok(ext)
}

/// True for `assets/<16 hex>.<ext>`.
pub fn is_asset_src(src: &str) -> bool {
    let Some(name) = src.strip_prefix("assets/") else {
        return false;
    };
    let Some((hash, ext)) = name.split_once('.') else {
        return false;
    };
    hash.len() == 16
        && hash
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
        && clean_ext(ext).is_ok_and(|e| e == ext)
}

/// Guesses an extension from the first bytes, for imports without a name.
pub fn sniff_ext(bytes: &[u8]) -> Option<&'static str> {
    if bytes.starts_with(b"\x89PNG\r\n\x1a\n") {
        Some("png")
    } else if bytes.starts_with(&[0xFF, 0xD8, 0xFF]) {
        Some("jpg")
    } else if bytes.starts_with(b"GIF8") {
        Some("gif")
    } else if bytes.len() > 12 && &bytes[..4] == b"RIFF" && &bytes[8..12] == b"WEBP" {
        Some("webp")
    } else if bytes.starts_with(b"<svg") || bytes.starts_with(b"<?xml") {
        Some("svg")
    } else if bytes.starts_with(b"{") {
        Some("inkj")
    } else {
        None
    }
}

impl Notebook {
    /// Stores bytes as an asset and returns its `src` (`assets/...`).
    /// The same bytes always give the same `src` and are stored once.
    pub fn add_asset(&self, bytes: &[u8], ext: &str) -> Result<String> {
        if bytes.is_empty() || bytes.len() > MAX_SIZE {
            return Err(Error::InvalidArgument(format!(
                "an asset must be 1 byte to {MAX_SIZE} bytes"
            )));
        }
        let name = asset_name(bytes, ext)?;
        let dir = self.dir().join(DIR);
        let path = dir.join(&name);
        self.log.require_document_write(&self.state.doc_id)?;
        fs::create_dir_all(&dir).at(&dir)?;
        let (protection, _) = self
            .log
            .write_document_file(&self.state.doc_id, &path, bytes)?;
        if protection == crate::crdt::log::Protection::Sealed {
            self.log.vault().add_sealed_dir(&self.dir());
        }
        Ok(format!("{DIR}/{name}"))
    }

    /// The file of an asset `src`. The file may be missing while sync
    /// brings it; the apps then draw a gray box.
    ///
    /// In an encrypted notebook it is a decrypted copy in the app's private
    /// storage, removed when the library locks (SYN-23).
    pub fn asset_path(&self, src: &str) -> Result<PathBuf> {
        if !is_asset_src(src) {
            return Err(Error::InvalidArgument(format!("{src:?} is not an asset")));
        }
        let path = self.dir().join(src);
        if !path.exists()
            && let Some(vault) = crate::vault::files::sealed_for(&path)
            && crate::vault::files::age_path(&path).is_file()
        {
            return vault.mirror(&path);
        }
        Ok(path)
    }

    /// The bytes of an asset, if the file is here.
    pub fn asset_bytes(&self, src: &str) -> Option<Vec<u8>> {
        crate::vault::files::read(&self.dir().join(src)).ok()
    }

    /// Every asset the notebook has on disk, as `src`.
    pub fn asset_list(&self) -> Vec<String> {
        let dir = self.dir().join(DIR);
        let Ok(entries) = fs::read_dir(&dir) else {
            return Vec::new();
        };
        let mut out: Vec<String> = entries
            .filter_map(|e| e.ok())
            .filter_map(|e| {
                e.file_name().to_str().map(|n| {
                    let n = n.strip_suffix(crate::vault::ENCRYPTED_EXT).unwrap_or(n);
                    format!("{DIR}/{n}")
                })
            })
            .filter(|src| is_asset_src(src))
            .collect();
        out.sort();
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Library;

    #[test]
    fn same_bytes_are_stored_once() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Pictures").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let png = b"\x89PNG\r\n\x1a\nnot really a picture";
        let a = book.add_asset(png, "PNG").unwrap();
        let b = book.add_asset(png, ".png").unwrap();
        assert_eq!(a, b);
        assert!(is_asset_src(&a));
        assert_eq!(a.len(), "assets/".len() + 16 + 4);
        assert_eq!(book.asset_list(), vec![a.clone()]);
        assert_eq!(book.asset_bytes(&a).unwrap(), png);
        let c = book.add_asset(b"other", "jpeg").unwrap();
        assert!(c.ends_with(".jpg"));
        assert_eq!(book.asset_list().len(), 2);
        assert!(book.add_asset(png, "p/ng").is_err());
        assert!(book.asset_path("../book.json").is_err());
        assert!(book.asset_path("assets/0123456789abcdef.png").is_ok());
        assert_eq!(sniff_ext(png), Some("png"));
    }
}
