// SPDX-License-Identifier: GPL-3.0-or-later

//! OneNote packages (`.onepkg`): "Export notebook" in OneNote for Windows
//! writes a cabinet archive ([MS-CAB]) with the notebook's table of
//! contents (`.onetoc2`), one `.one` file per section and a folder with
//! its own `.onetoc2` per section group. OneNote compresses it with LZX;
//! the `cab` crate reads LZX, MSZIP and stored data.
//!
//! The package is unpacked into the import's staging folder, file by file,
//! with the same limits as a `.zip`: no path may leave the folder, and the
//! files may not unpack to more than [`MAX_RATIO`] times the package.

use std::fs;
use std::io::{self, Read as _};
use std::path::{Path, PathBuf};

use crate::error::{Error, IoContext, Result};

const MAX_RATIO: u64 = 100;
const MAX_UNPACKED: u64 = 64 * 1024 * 1024 * 1024;

/// Unpacks `package` into `dir` and returns the path of the notebook's
/// top `.onetoc2`.
pub(super) fn unpack(package: &Path, dir: &Path) -> Result<PathBuf> {
    let bad = |message: String| Error::Format {
        path: package.to_owned(),
        message,
    };
    let file = fs::File::open(package).at(package)?;
    let size = file.metadata().at(package)?.len();
    let mut cabinet = cab::Cabinet::new(io::BufReader::new(file))
        .map_err(|e| bad(format!("not a OneNote package: {e}")))?;
    let names: Vec<(String, u64)> = cabinet
        .folder_entries()
        .flat_map(|f| f.file_entries())
        .map(|e| (e.name().to_owned(), u64::from(e.uncompressed_size())))
        .collect();
    let limit = size.saturating_mul(MAX_RATIO).clamp(1 << 20, MAX_UNPACKED);
    let total: u64 = names.iter().map(|(_, n)| n).sum();
    if total > limit {
        return Err(bad("the package unpacks to too much data".into()));
    }
    let mut top = None;
    for (name, len) in &names {
        let Some(rel) = safe_path(name) else {
            continue;
        };
        let out = dir.join(&rel);
        if let Some(parent) = out.parent() {
            fs::create_dir_all(parent).at(parent)?;
        }
        let mut reader = cabinet
            .read_file(name)
            .map_err(|e| bad(format!("{name}: {e}")))?;
        let mut writer = fs::File::create(&out).at(&out)?;
        // The declared size is trusted no further than the data it gives.
        let copied = io::copy(&mut (&mut reader).take(*len), &mut writer).at(&out)?;
        if copied != *len {
            return Err(bad(format!("{name} is cut short")));
        }
        let is_toc = rel
            .extension()
            .is_some_and(|e| e.eq_ignore_ascii_case("onetoc2"));
        if is_toc && rel.components().count() == 1 && top.is_none() {
            top = Some(out);
        }
    }
    top.ok_or_else(|| bad("the package holds no notebook (.onetoc2)".into()))
}

/// A name from the archive as a relative path, or `None` when it would
/// leave the folder. Cabinets separate folders with `\`.
fn safe_path(name: &str) -> Option<PathBuf> {
    let mut out = PathBuf::new();
    for part in name.split(['\\', '/']) {
        match part {
            "" | "." => continue,
            ".." => return None,
            p if p.contains(':') => return None,
            p => out.push(p),
        }
    }
    (!out.as_os_str().is_empty()).then_some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names_stay_inside() {
        assert_eq!(
            safe_path("Group\\Section.one"),
            Some(PathBuf::from("Group/Section.one"))
        );
        assert_eq!(safe_path("..\\evil.one"), None);
        assert_eq!(safe_path("C:\\evil.one"), None);
        assert_eq!(safe_path("\\\\"), None);
        assert_eq!(safe_path("\\abs.one"), Some(PathBuf::from("abs.one")));
    }
}
