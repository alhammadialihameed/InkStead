// SPDX-License-Identifier: GPL-3.0-or-later

//! Item paths: an item is addressed by its path relative to the library
//! root, with `/` separators, in NFC. The root itself is `""`.

use std::fs;
use std::path::{Path, PathBuf};

use crate::error::{Error, Result};
use crate::text::nfc;

/// Checks and normalizes an item path from the apps. Leading and trailing
/// slashes are dropped; empty, `.`, `..` and hidden components (starting
/// with `.`) are refused.
pub fn normalize(path: &str) -> Result<String> {
    let path = nfc(path.trim_matches('/'));
    if path.is_empty() {
        return Ok(path);
    }
    for part in path.split('/') {
        if part.is_empty() || part.starts_with('.') || part.contains('\\') || part.contains('\0') {
            return Err(Error::InvalidArgument(format!(
                "{path:?} is not an item path in the library"
            )));
        }
    }
    Ok(path)
}

/// The parent folder of an item path (`""` for items in the root).
pub fn parent(path: &str) -> &str {
    path.rfind('/').map_or("", |i| &path[..i])
}

/// The last component of an item path.
pub fn name(path: &str) -> &str {
    path.rfind('/').map_or(path, |i| &path[i + 1..])
}

/// `parent/name`, or `name` in the root.
pub fn join(parent: &str, name: &str) -> String {
    if parent.is_empty() {
        name.to_owned()
    } else {
        format!("{parent}/{name}")
    }
}

/// True when `path` is `ancestor` or inside it. Everything is inside the
/// root `""`.
pub fn is_within(path: &str, ancestor: &str) -> bool {
    ancestor.is_empty()
        || path == ancestor
        || (path.len() > ancestor.len()
            && path.starts_with(ancestor)
            && path.as_bytes()[ancestor.len()] == b'/')
}

/// Replaces the prefix `from` of `path` by `to` (both item paths), when
/// `path` is within `from`.
pub fn rebase(path: &str, from: &str, to: &str) -> Option<String> {
    if !is_within(path, from) {
        return None;
    }
    let rest = path[from.len()..].trim_start_matches('/');
    Some(if rest.is_empty() {
        to.to_owned()
    } else {
        join(to, rest)
    })
}

/// The file system path of an item. A component that is not on disk in
/// exactly this form is looked up among the folder's entries by its NFC
/// form, so a name stored decomposed (as older macOS file systems do) is
/// still found.
pub fn fs_path(root: &Path, rel: &str) -> PathBuf {
    let mut out = root.to_path_buf();
    if rel.is_empty() {
        return out;
    }
    for part in rel.split('/') {
        let direct = out.join(part);
        if fs::symlink_metadata(&direct).is_ok() {
            out = direct;
            continue;
        }
        let found = fs::read_dir(&out).ok().and_then(|entries| {
            entries
                .filter_map(|e| e.ok())
                .find(|e| e.file_name().to_str().is_some_and(|n| nfc(n) == part))
                .map(|e| e.path())
        });
        out = found.unwrap_or(direct);
    }
    out
}

/// Path of `target` relative to the folder `from_dir` (both item paths),
/// with `..` where needed.
pub fn relative(from_dir: &str, target: &str) -> String {
    let from: Vec<&str> = from_dir.split('/').filter(|s| !s.is_empty()).collect();
    let to: Vec<&str> = target.split('/').filter(|s| !s.is_empty()).collect();
    let common = from.iter().zip(&to).take_while(|(a, b)| a == b).count();
    let mut parts: Vec<&str> = vec![".."; from.len() - common];
    parts.extend(&to[common..]);
    parts.join("/")
}

/// Resolves `rel` (which may contain `.` and `..`) against the folder
/// `base`. Returns `None` when it climbs above the root.
pub fn resolve_relative(base: &str, rel: &str) -> Option<String> {
    let mut parts: Vec<&str> = if rel.starts_with('/') {
        Vec::new()
    } else {
        base.split('/').filter(|s| !s.is_empty()).collect()
    };
    for part in rel.split('/') {
        match part {
            "" | "." => {}
            ".." => {
                parts.pop()?;
            }
            p => parts.push(p),
        }
    }
    Some(parts.join("/"))
}

/// Splits a file name into stem and extension (without the dot). Names
/// starting with a dot have no extension.
pub fn split_ext(name: &str) -> (&str, Option<&str>) {
    match name.rfind('.') {
        Some(i) if i > 0 && i + 1 < name.len() => (&name[..i], Some(&name[i + 1..])),
        _ => (name, None),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalizing() {
        assert_eq!(normalize("/a/b/").unwrap(), "a/b");
        assert_eq!(normalize("").unwrap(), "");
        assert_eq!(normalize("Cafe\u{301}.md").unwrap(), "Café.md");
        assert!(normalize("a/../b").is_err());
        assert!(normalize(".inkstead/x").is_err());
        assert!(normalize("a//b").is_err());
    }

    #[test]
    fn components() {
        assert_eq!(parent("a/b/c.md"), "a/b");
        assert_eq!(parent("c.md"), "");
        assert_eq!(name("a/b/c.md"), "c.md");
        assert!(is_within("a/b", "a"));
        assert!(!is_within("ab", "a"));
        assert!(is_within("x", ""));
        assert_eq!(rebase("a/b/c", "a/b", "z").as_deref(), Some("z/c"));
        assert_eq!(rebase("a/b", "a/b", "z").as_deref(), Some("z"));
        assert_eq!(rebase("a/bc", "a/b", "z"), None);
        assert_eq!(relative("a/b", "a/c/d.md"), "../c/d.md");
        assert_eq!(relative("", "x.md"), "x.md");
        assert_eq!(relative("a", "x.md"), "../x.md");
        assert_eq!(
            resolve_relative("a/b", "../c.md").as_deref(),
            Some("a/c.md")
        );
        assert_eq!(resolve_relative("a", "/c.md").as_deref(), Some("c.md"));
        assert_eq!(resolve_relative("", "../c.md"), None);
        assert_eq!(split_ext("photo.png"), ("photo", Some("png")));
        assert_eq!(split_ext("README"), ("README", None));
        assert_eq!(split_ext(".hidden"), (".hidden", None));
    }
}
