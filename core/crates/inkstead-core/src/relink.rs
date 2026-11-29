// SPDX-License-Identifier: GPL-3.0-or-later

//! Updating links after a rename or move (MD-07, ORG-03). Every link that
//! pointed at a moved item, and every relative link in a moved note, is
//! checked against the new layout. A link that no longer reaches its item
//! is rewritten in its own form: a wikilink stays a wikilink (a bare name
//! when that is unambiguous, else the path), a Markdown link gets the new
//! relative path, percent-encoded again. Aliases and anchors stay.

use std::collections::HashMap;
use std::fs;

use crate::crdt::origin;
use crate::error::Result;
use crate::library::Library;
use crate::markdown::links::{Link, LinkKind, extract};
use crate::paths;
use crate::resolve::Resolver;
use crate::text::Utf16Map;

/// Encodes a path for a Markdown link destination: spaces and the
/// characters that would end or confuse the destination.
pub(crate) fn encode_destination(path: &str) -> String {
    let mut out = String::with_capacity(path.len());
    for c in path.chars() {
        match c {
            ' ' => out.push_str("%20"),
            '%' => out.push_str("%25"),
            '(' => out.push_str("%28"),
            ')' => out.push_str("%29"),
            '<' => out.push_str("%3C"),
            '>' => out.push_str("%3E"),
            '#' => out.push_str("%23"),
            '?' => out.push_str("%3F"),
            '[' => out.push_str("%5B"),
            ']' => out.push_str("%5D"),
            c => out.push(c),
        }
    }
    out
}

/// The new text for a link's target, or `None` when it already reaches
/// `new_target` from `new_src`.
pub(crate) fn rewrite(
    link: &Link,
    written: &str,
    new_src: &str,
    new_target: &str,
    resolver: &Resolver,
) -> Option<String> {
    if resolver.resolve(&link.target, new_src).as_deref() == Some(new_target) {
        return None;
    }
    match link.kind {
        LinkKind::Wiki => {
            let keep_md = link.target.to_lowercase().ends_with(".md");
            let strip = |p: &str| -> String {
                if keep_md {
                    p.to_owned()
                } else {
                    p.strip_suffix(".md").unwrap_or(p).to_owned()
                }
            };
            if !link.target.contains('/') {
                let bare = strip(paths::name(new_target));
                if resolver.resolve(&bare, new_src).as_deref() == Some(new_target) {
                    return Some(bare);
                }
            }
            Some(strip(new_target))
        }
        LinkKind::Markdown => {
            let path = if written.starts_with('/') {
                format!("/{new_target}")
            } else {
                paths::relative(paths::parent(new_src), new_target)
            };
            Some(if link.angle {
                path
            } else {
                encode_destination(&path)
            })
        }
    }
}

/// Rewrites links after the items in `moved` (old item path to new item
/// path) moved. `before` lists every note, notebook and file before the
/// move. Returns the number of notes changed.
pub(crate) fn update_links(
    lib: &Library,
    before: &[String],
    moved: &HashMap<String, String>,
) -> Result<u32> {
    update_links_from(lib, before, moved, true)
}

/// [`update_links`], where `incoming` false leaves the links in other notes
/// as they were ("After a rename: Don't update", flow 3): only the notes that
/// moved have their own relative links fixed, so they still point where they
/// did.
pub(crate) fn update_links_from(
    lib: &Library,
    before: &[String],
    moved: &HashMap<String, String>,
    incoming: bool,
) -> Result<u32> {
    let old_resolver = Resolver::new(before.iter().cloned());
    let after: Vec<String> = before
        .iter()
        .map(|p| moved.get(p).cloned().unwrap_or_else(|| p.clone()))
        .collect();
    let new_resolver = Resolver::new(after.iter().cloned());
    // Words that a link to a moved item must contain, for a cheap first
    // pass over the notes.
    let mut needles: Vec<String> = Vec::new();
    for old in moved.keys() {
        let name = paths::name(old).to_lowercase();
        let stem = name.strip_suffix(".md").unwrap_or(&name).to_owned();
        needles.push(encode_destination(&stem).to_lowercase());
        needles.push(stem);
    }
    needles.sort();
    needles.dedup();
    let moved_sources: HashMap<&str, &str> = moved
        .iter()
        .map(|(old, new)| (new.as_str(), old.as_str()))
        .collect();

    let mut changed = 0;
    for new_src in after.iter().filter(|p| p.ends_with(".md")) {
        let old_src = moved_sources
            .get(new_src.as_str())
            .copied()
            .unwrap_or(new_src);
        let source_moved = old_src != new_src;
        if !source_moved && !incoming {
            continue;
        }
        let abs = paths::fs_path(lib.root(), new_src);
        if !source_moved {
            let Ok(file) = fs::read_to_string(&abs) else {
                continue;
            };
            let lower = file.to_lowercase();
            if !needles.iter().any(|n| lower.contains(n.as_str())) {
                continue;
            }
        }
        let Some(note) = lib.load_note(new_src)? else {
            continue;
        };
        let text = note.text();
        let units = Utf16Map::new(&text);
        let mut edits = Vec::new();
        for link in extract(&text).links {
            let Some(range) = link.target_range.clone() else {
                continue;
            };
            let Some(old_target) = old_resolver.resolve(&link.target, old_src) else {
                continue;
            };
            let new_target = moved.get(&old_target).cloned().unwrap_or(old_target);
            let written = &text[range.clone()];
            if let Some(new_text) = rewrite(&link, written, new_src, &new_target, &new_resolver) {
                let start = units.at(range.start);
                let end = units.at(range.end);
                edits.push((start, end - start, new_text));
            }
        }
        if !edits.is_empty() {
            note.apply_edits(edits, origin::RENAME)?;
            note.save()?;
            changed += 1;
        }
    }
    Ok(changed)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn destinations() {
        assert_eq!(encode_destination("a b/(c).md"), "a%20b/%28c%29.md");
        assert_eq!(encode_destination("علم.md"), "علم.md");
    }
}
