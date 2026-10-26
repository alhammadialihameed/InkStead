// SPDX-License-Identifier: GPL-3.0-or-later

//! Link resolution with Obsidian's rules (MD-05): a target with a `/` is a
//! path (from the root, then relative to the linking note, then any path
//! ending in it); a bare name matches a note's name without `.md` or any
//! file's full name. Matching ignores case after NFC normalization. With
//! several candidates the one in the linking note's folder wins, then the
//! shortest path, then the first in alphabetical order.

use std::collections::HashMap;

use crate::paths::{self, resolve_relative};
use crate::text::nfc;

fn key(s: &str) -> String {
    nfc(s).to_lowercase()
}

/// The link targets of a library: notes, notebooks and other files.
#[derive(Clone, Debug, Default)]
pub struct Resolver {
    by_path: HashMap<String, String>,
    /// Full file name (`note.md`, `photo.png`) to paths.
    by_name: HashMap<String, Vec<String>>,
    /// Note name without `.md` to paths.
    by_stem: HashMap<String, Vec<String>>,
}

impl Resolver {
    pub fn new<I, S>(paths: I) -> Self
    where
        I: IntoIterator<Item = S>,
        S: Into<String>,
    {
        let mut r = Resolver::default();
        for p in paths {
            r.add(p.into());
        }
        r
    }

    pub fn add(&mut self, path: String) {
        let name = key(paths::name(&path));
        if let Some(stem) = name.strip_suffix(".md") {
            self.by_stem
                .entry(stem.to_owned())
                .or_default()
                .push(path.clone());
        }
        self.by_name.entry(name).or_default().push(path.clone());
        self.by_path.insert(key(&path), path);
    }

    pub fn contains(&self, path: &str) -> bool {
        self.by_path.contains_key(&key(path))
    }

    fn exact(&self, path: &str) -> Option<String> {
        self.by_path
            .get(&key(path))
            .or_else(|| self.by_path.get(&key(&format!("{path}.md"))))
            .cloned()
    }

    fn pick(candidates: Vec<&String>, from_dir: &str) -> Option<String> {
        candidates
            .into_iter()
            .min_by(|a, b| {
                let same_a = paths::parent(a) == from_dir;
                let same_b = paths::parent(b) == from_dir;
                same_b
                    .cmp(&same_a)
                    .then_with(|| a.matches('/').count().cmp(&b.matches('/').count()))
                    .then_with(|| a.len().cmp(&b.len()))
                    .then_with(|| a.cmp(b))
            })
            .cloned()
    }

    /// The item a link written in the note at `from` points to. `target` is
    /// the link target without anchor and alias (percent-decoded for
    /// Markdown links). An empty target is the note itself.
    pub fn resolve(&self, target: &str, from: &str) -> Option<String> {
        let target = nfc(target.trim());
        if target.is_empty() {
            return Some(from.to_owned());
        }
        let from_dir = paths::parent(from);
        if target.contains('/') {
            let abs = target.trim_start_matches('/');
            if let Some(found) = self.exact(abs) {
                return Some(found);
            }
            if !target.starts_with('/')
                && let Some(rel) = resolve_relative(from_dir, &target)
                && let Some(found) = self.exact(&rel)
            {
                return Some(found);
            }
            let tail = key(abs.trim_start_matches("./"));
            let last = paths::name(&tail).to_owned();
            let mut candidates: Vec<&String> = Vec::new();
            for list in [self.by_name.get(&last), self.by_stem.get(&last)]
                .into_iter()
                .flatten()
            {
                candidates.extend(list.iter().filter(|p| {
                    let k = key(p);
                    k.ends_with(&format!("/{tail}")) || k.ends_with(&format!("/{tail}.md"))
                }));
            }
            return Self::pick(candidates, from_dir);
        }
        let k = key(&target);
        let mut candidates: Vec<&String> = Vec::new();
        if let Some(list) = self.by_stem.get(&k) {
            candidates.extend(list);
        }
        if candidates.is_empty()
            && let Some(list) = self.by_name.get(&k)
        {
            candidates.extend(list);
        }
        Self::pick(candidates, from_dir)
    }

    /// True when more than one item matches the bare name `target`.
    pub fn is_ambiguous(&self, target: &str) -> bool {
        let k = key(target.trim());
        self.by_stem
            .get(&k)
            .or_else(|| self.by_name.get(&k))
            .is_some_and(|l| l.len() > 1)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn obsidian_rules() {
        let r = Resolver::new([
            "Cells.md",
            "Biology/Cells.md",
            "Biology/Plants/Leaf.md",
            "Chemistry/Leaf.md",
            "Biology/photo.png",
            "Café.md",
            "ملاحظة.md",
        ]);
        assert_eq!(
            r.resolve("Cells", "Biology/x.md").as_deref(),
            Some("Biology/Cells.md")
        );
        assert_eq!(
            r.resolve("cells", "Other/x.md").as_deref(),
            Some("Cells.md")
        );
        assert_eq!(
            r.resolve("Leaf", "x.md").as_deref(),
            Some("Chemistry/Leaf.md")
        );
        assert_eq!(
            r.resolve("Plants/Leaf", "x.md").as_deref(),
            Some("Biology/Plants/Leaf.md")
        );
        assert_eq!(
            r.resolve("Biology/Cells.md", "x.md").as_deref(),
            Some("Biology/Cells.md")
        );
        assert_eq!(
            r.resolve("../Cells.md", "Biology/x.md").as_deref(),
            Some("Cells.md")
        );
        assert_eq!(
            r.resolve("photo.png", "x.md").as_deref(),
            Some("Biology/photo.png")
        );
        assert_eq!(r.resolve("Cafe\u{301}", "x.md").as_deref(), Some("Café.md"));
        assert_eq!(r.resolve("ملاحظة", "x.md").as_deref(), Some("ملاحظة.md"));
        assert_eq!(r.resolve("Missing", "x.md"), None);
        assert_eq!(r.resolve("", "x.md").as_deref(), Some("x.md"));
        assert!(r.is_ambiguous("leaf"));
        assert!(!r.is_ambiguous("Café"));
    }
}
