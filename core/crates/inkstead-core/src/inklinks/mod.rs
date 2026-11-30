// SPDX-License-Identifier: GPL-3.0-or-later

//! Links on ink pages (PAG-12): link objects and the `link` field of any
//! object point at a page, a notebook, a note (with a heading), a document
//! page or a web address. The target is written like the inside of a
//! Markdown wikilink, so the same resolution rules apply (MD-05):
//!
//! - `https://...`, `http://...`, `mailto:...`: the web.
//! - `#page=p-...`: a page of the same notebook.
//! - `Biology#page=p-...` or `Biology.ink#page=p-...`: a page of another
//!   notebook; `Biology` alone opens the notebook.
//! - `Cells#Mitosis`, `Folder/Cells.md#Mitosis`: a note and a heading.
//! - `Paper.pdf#page=12`: a document page, counted from 1 as in notes.
//!
//! "Linked from" for a page lists Markdown notes that link to it and ink
//! pages with link objects that point at it.

use std::fs;

use serde_json::Value;

use crate::error::Result;
use crate::index::api::LinkRef;
use crate::library::Library;
use crate::tree::ItemKind;

/// Where an ink link goes.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct LinkTarget {
    /// `page`, `note`, `document`, `web` or `missing`.
    pub kind: String,
    /// The item path (empty for the web).
    pub path: String,
    pub page_id: Option<String>,
    pub heading: Option<String>,
    /// Document page, from 0.
    pub page: Option<u32>,
    pub url: Option<String>,
}

fn is_web(target: &str) -> bool {
    let t = target.to_ascii_lowercase();
    t.starts_with("https://") || t.starts_with("http://") || t.starts_with("mailto:")
}

/// The page id in an anchor `page=p-...` (or a bare `p-...`).
pub(crate) fn anchor_page_id(anchor: &str) -> Option<String> {
    let id = anchor.strip_prefix("page=").unwrap_or(anchor);
    crate::ids::PageId::parse(id).ok().map(|p| p.to_string())
}

impl Library {
    /// Resolves an ink link written on a page of the notebook at
    /// `from_path`.
    pub fn resolve_ink_link(&self, target: &str, from_path: &str) -> Result<LinkTarget> {
        let target = target.trim();
        if is_web(target) {
            return Ok(LinkTarget {
                kind: "web".into(),
                url: Some(target.to_owned()),
                ..Default::default()
            });
        }
        let target = target
            .trim_start_matches("[[")
            .trim_end_matches("]]")
            .split('|')
            .next()
            .unwrap_or("");
        let (name, anchor) = match target.split_once('#') {
            Some((n, a)) => (n.trim(), Some(a.trim())),
            None => (target.trim(), None),
        };
        let missing = || LinkTarget {
            kind: "missing".into(),
            path: name.to_owned(),
            ..Default::default()
        };
        let path = if name.is_empty() {
            Some(crate::paths::normalize(from_path)?)
        } else {
            match self.resolve_link(name, from_path)? {
                Some(p) => Some(p),
                None if !name.ends_with(".ink") => {
                    self.resolve_link(&format!("{name}.ink"), from_path)?
                }
                None => None,
            }
        };
        let Some(path) = path else {
            return Ok(missing());
        };
        let Ok(item) = self.item(&path) else {
            return Ok(missing());
        };
        Ok(match item.kind {
            ItemKind::Notebook => LinkTarget {
                kind: "page".into(),
                page_id: anchor.and_then(anchor_page_id),
                path,
                ..Default::default()
            },
            ItemKind::Note | ItemKind::Text => LinkTarget {
                kind: "note".into(),
                heading: anchor.filter(|a| !a.is_empty()).map(str::to_owned),
                path,
                ..Default::default()
            },
            ItemKind::File => LinkTarget {
                kind: "document".into(),
                page: anchor
                    .and_then(|a| a.strip_prefix("page="))
                    .and_then(|n| n.trim().parse::<u32>().ok())
                    .map(|n| n.saturating_sub(1)),
                path,
                ..Default::default()
            },
            ItemKind::Folder | ItemKind::InkBlock => missing(),
        })
    }

    /// Places that link to one page of a notebook: Markdown notes (with
    /// the page id in the link) and link objects on ink pages. For ink
    /// sources `line` is the page's position in its notebook and `context`
    /// the object's text.
    pub fn page_backlinks(&self, notebook_path: &str, page_id: &str) -> Result<Vec<LinkRef>> {
        let notebook_path = crate::paths::normalize(notebook_path)?;
        let mut out = Vec::new();
        let stem = notebook_path.trim_end_matches(".ink");
        let keys = vec![
            crate::index::link_key(&notebook_path),
            crate::index::link_key(stem),
        ];
        let rows = self
            .with_index(|index| index.links_to(&keys))
            .unwrap_or_default();
        let mut seen = std::collections::HashSet::new();
        for (row, body, target, line) in rows {
            let Some(text) = body.lines().nth(line as usize) else {
                continue;
            };
            if !text.contains(page_id) || !seen.insert((row.path.clone(), line)) {
                continue;
            }
            let Ok(t) = self.resolve_ink_link(&target, &row.path) else {
                continue;
            };
            if t.kind == "page" && t.path == notebook_path {
                out.push(LinkRef {
                    source_path: row.path,
                    source_title: row.name,
                    line,
                    context: text.trim().to_owned(),
                });
            }
        }
        let tree = self.tree();
        let mut notebooks: Vec<(String, String)> = tree
            .paths
            .iter()
            .filter(|(id, _)| tree.entry(id).is_some_and(|e| e.kind == ItemKind::Notebook))
            .map(|(_, p)| {
                (
                    p.clone(),
                    crate::paths::name(p).trim_end_matches(".ink").to_owned(),
                )
            })
            .collect();
        notebooks.sort();
        for (source, title) in notebooks {
            let dir = crate::paths::fs_path(self.root(), &source);
            let order = crate::book::BookFile::parse(
                &fs::read(dir.join(crate::doc::notebook::BOOK_FILE)).unwrap_or_default(),
                &dir,
            )
            .map(|b| {
                let mut pages: Vec<_> = b
                    .pages
                    .into_iter()
                    .filter(|p| p.deleted_at.is_none())
                    .collect();
                pages.sort_by(|a, b| a.order.cmp(&b.order));
                pages
                    .into_iter()
                    .map(|p| p.id.to_string())
                    .collect::<Vec<_>>()
            })
            .unwrap_or_default();
            let Ok(entries) = fs::read_dir(&dir) else {
                continue;
            };
            for e in entries.filter_map(|e| e.ok()) {
                let file = e.file_name().to_string_lossy().into_owned();
                if !file.ends_with(".inkj") {
                    continue;
                }
                let Ok(bytes) = fs::read(e.path()) else {
                    continue;
                };
                if !contains(&bytes, page_id.as_bytes()) {
                    continue;
                }
                let Ok(json) = serde_json::from_slice::<Value>(&bytes) else {
                    continue;
                };
                let from_page = file.trim_end_matches(".inkj").to_owned();
                let objects = json
                    .get("objects")
                    .and_then(Value::as_array)
                    .cloned()
                    .unwrap_or_default();
                for o in objects {
                    let Some(link) = o.get("link").and_then(Value::as_str) else {
                        continue;
                    };
                    if !link.contains(page_id) {
                        continue;
                    }
                    let Ok(t) = self.resolve_ink_link(link, &source) else {
                        continue;
                    };
                    if t.kind != "page"
                        || t.path != notebook_path
                        || t.page_id.as_deref() != Some(page_id)
                    {
                        continue;
                    }
                    let context = ["text", "label", "title", "md"]
                        .iter()
                        .find_map(|k| o.get(*k).and_then(Value::as_str))
                        .unwrap_or(link)
                        .to_owned();
                    out.push(LinkRef {
                        source_path: source.clone(),
                        source_title: title.clone(),
                        line: order.iter().position(|p| *p == from_page).unwrap_or(0) as u32,
                        context,
                    });
                }
            }
        }
        Ok(out)
    }
}

fn contains(hay: &[u8], needle: &[u8]) -> bool {
    !needle.is_empty() && hay.windows(needle.len()).any(|w| w == needle)
}

#[cfg(test)]
mod tests {
    use crate::Library;

    #[test]
    fn resolves_and_finds_links_to_a_page() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open_shared(dir.path(), crate::OpenOptions::default()).unwrap();
        let bio = lib.create_notebook_in("", "Biology").unwrap();
        let chem = lib.create_notebook_in("", "Chemistry").unwrap();
        lib.create_note("", "Cells").unwrap();
        std::fs::write(dir.path().join("Paper.pdf"), b"%PDF-1.4").unwrap();
        lib.reindex().unwrap();
        let bio_book = lib
            .open_notebook_shared(
                &crate::NotebookId::parse(bio.notebook_id.as_deref().unwrap()).unwrap(),
            )
            .unwrap();
        let target_page = bio_book.lock().unwrap().pages()[0].id.to_string();

        let t = lib
            .resolve_ink_link("https://example.org", &chem.path)
            .unwrap();
        assert_eq!(t.kind, "web");
        let t = lib
            .resolve_ink_link(&format!("Biology#page={target_page}"), &chem.path)
            .unwrap();
        assert_eq!((t.kind.as_str(), t.path.as_str()), ("page", "Biology.ink"));
        assert_eq!(t.page_id.as_deref(), Some(target_page.as_str()));
        let t = lib
            .resolve_ink_link(&format!("#page={target_page}"), &bio.path)
            .unwrap();
        assert_eq!(t.path, "Biology.ink");
        let t = lib.resolve_ink_link("Cells#Mitosis", &chem.path).unwrap();
        assert_eq!(
            (t.kind.as_str(), t.heading.as_deref()),
            ("note", Some("Mitosis"))
        );
        let t = lib
            .resolve_ink_link("Paper.pdf#page=12", &chem.path)
            .unwrap();
        assert_eq!((t.kind.as_str(), t.page), ("document", Some(11)));
        assert_eq!(
            lib.resolve_ink_link("Nowhere", &chem.path).unwrap().kind,
            "missing"
        );

        // A link object on a Chemistry page and a note line.
        let chem_book = lib
            .open_notebook_shared(
                &crate::NotebookId::parse(chem.notebook_id.as_deref().unwrap()).unwrap(),
            )
            .unwrap();
        let chem_page = chem_book.lock().unwrap().pages()[0].id.clone();
        let editor = chem_book.lock().unwrap().open_editor(&chem_page).unwrap();
        editor
            .lock()
            .unwrap()
            .add_object(
                &serde_json::json!({ "type": "link", "x": 10, "y": 10, "w": 120, "h": 30,
                    "text": "See cells", "link": format!("Biology#page={target_page}") })
                .to_string(),
            )
            .unwrap();
        editor.lock().unwrap().save().unwrap();
        std::fs::write(
            dir.path().join("Cells.md"),
            format!("# Cells\n\nSee [[Biology#page={target_page}|the drawing]].\n"),
        )
        .unwrap();
        lib.reindex().unwrap();
        let refs = lib.page_backlinks("Biology.ink", &target_page).unwrap();
        let sources: Vec<&str> = refs.iter().map(|r| r.source_path.as_str()).collect();
        assert!(sources.contains(&"Cells.md"), "{refs:?}");
        assert!(sources.contains(&"Chemistry.ink"), "{refs:?}");
        let ink = refs
            .iter()
            .find(|r| r.source_path == "Chemistry.ink")
            .unwrap();
        assert_eq!(ink.context, "See cells");
    }
}
