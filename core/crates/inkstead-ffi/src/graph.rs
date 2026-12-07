// SPDX-License-Identifier: GPL-3.0-or-later

//! The local graph of a note (M9): its links both ways, laid out in the
//! core so the apps only draw it.

use inkstead_core as core;

use crate::{InkLibrary, InksteadError};

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct GraphOptions {
    /// Links away from the note, 1 to 3.
    pub depth: u32,
    /// Show links to notes that don't exist yet.
    pub show_missing: bool,
    /// Only items with one of these tags (or below); empty for all.
    pub tags: Vec<String>,
    /// Only items in one of these folders (or below); empty for all.
    pub folders: Vec<String>,
    /// Most nodes; 0 for the default (300).
    pub max_nodes: u32,
    /// Show daily notes.
    #[uniffi(default = true)]
    pub show_daily_notes: bool,
    /// Show notebooks and handwriting pages.
    #[uniffi(default = true)]
    pub show_handwriting_pages: bool,
    /// Show PDFs, EPUBs and other files.
    #[uniffi(default = true)]
    pub show_pdfs_and_files: bool,
}

impl From<GraphOptions> for core::GraphOptions {
    fn from(o: GraphOptions) -> Self {
        core::GraphOptions {
            depth: o.depth,
            show_missing: o.show_missing,
            tags: o.tags,
            folders: o.folders,
            max_nodes: o.max_nodes,
            show_daily_notes: o.show_daily_notes,
            show_handwriting_pages: o.show_handwriting_pages,
            show_pdfs_and_files: o.show_pdfs_and_files,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum GraphNodeKind {
    Note,
    Notebook,
    File,
    /// A link to a note that doesn't exist yet.
    Missing,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct GraphNode {
    /// Item path; for a missing note the link target.
    pub path: String,
    pub title: String,
    pub kind: GraphNodeKind,
    /// 0 for the note itself.
    pub depth: u32,
    pub encrypted: bool,
    /// Encrypted and locked: its links are not shown.
    pub locked: bool,
    /// A locked notebook whose title is hidden: show "Locked notebook".
    pub title_hidden: bool,
    /// Edges at this node.
    pub links: u32,
    /// The note is at (0, 0); about one point per unit.
    pub x: f32,
    pub y: f32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Record)]
pub struct GraphEdge {
    pub from: u32,
    pub to: u32,
    /// The two link to each other.
    pub both: bool,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct LocalGraph {
    /// The note first.
    pub nodes: Vec<GraphNode>,
    pub edges: Vec<GraphEdge>,
    /// For the filter menu, before filtering.
    pub tags: Vec<String>,
    /// For the filter menu, before filtering; `""` is the root.
    pub folders: Vec<String>,
    pub truncated: bool,
    /// Nodes left out by the node limit.
    pub hidden: u32,
}

impl From<core::LocalGraph> for LocalGraph {
    fn from(g: core::LocalGraph) -> Self {
        LocalGraph {
            nodes: g
                .nodes
                .into_iter()
                .map(|n| GraphNode {
                    path: n.path,
                    title: n.title,
                    kind: match n.kind {
                        core::GraphNodeKind::Note => GraphNodeKind::Note,
                        core::GraphNodeKind::Notebook => GraphNodeKind::Notebook,
                        core::GraphNodeKind::File => GraphNodeKind::File,
                        core::GraphNodeKind::Missing => GraphNodeKind::Missing,
                    },
                    depth: n.depth,
                    encrypted: n.encrypted,
                    locked: n.locked,
                    title_hidden: n.title_hidden,
                    links: n.links,
                    x: n.x,
                    y: n.y,
                })
                .collect(),
            edges: g
                .edges
                .into_iter()
                .map(|e| GraphEdge {
                    from: e.from,
                    to: e.to,
                    both: e.both,
                })
                .collect(),
            tags: g.tags,
            folders: g.folders,
            truncated: g.truncated,
            hidden: g.hidden,
        }
    }
}

#[uniffi::export]
impl InkLibrary {
    /// The local graph of the note at `path`. Reads the index; off the
    /// main thread in big libraries.
    pub fn local_graph(
        &self,
        path: String,
        options: GraphOptions,
    ) -> Result<LocalGraph, InksteadError> {
        Ok(self.inner.local_graph(&path, &options.into())?.into())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn options(daily: bool, handwriting: bool, files: bool) -> GraphOptions {
        GraphOptions {
            depth: 1,
            show_missing: true,
            tags: Vec::new(),
            folders: Vec::new(),
            max_nodes: 0,
            show_daily_notes: daily,
            show_handwriting_pages: handwriting,
            show_pdfs_and_files: files,
        }
    }

    #[test]
    fn graph_type_filters_through_the_bindings() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path();
        std::fs::create_dir_all(root.join("Daily notes")).unwrap();
        std::fs::write(
            root.join("Hub.md"),
            "[[Daily notes/2026-10-25]] [[Sketches.ink]] [[paper.pdf]] [[Regular]]\n",
        )
        .unwrap();
        std::fs::write(root.join("Daily notes/2026-10-25.md"), "Day.\n").unwrap();
        std::fs::write(root.join("Regular.md"), "Regular.\n").unwrap();
        std::fs::write(root.join("paper.pdf"), "%PDF-1.4").unwrap();
        let lib = crate::open_library(root.to_string_lossy().into_owned()).unwrap();
        lib.create_notebook("Sketches".into()).unwrap();
        lib.reindex().unwrap();

        fn paths(g: &LocalGraph) -> Vec<&str> {
            g.nodes.iter().map(|n| n.path.as_str()).collect()
        }

        let all = lib
            .local_graph("Hub.md".into(), options(true, true, true))
            .unwrap();
        assert_eq!(
            paths(&all),
            [
                "Hub.md",
                "Daily notes/2026-10-25.md",
                "Regular.md",
                "Sketches.ink",
                "paper.pdf",
            ]
        );

        let no_daily = lib
            .local_graph("Hub.md".into(), options(false, true, true))
            .unwrap();
        assert!(!paths(&no_daily).contains(&"Daily notes/2026-10-25.md"));
        assert!(paths(&no_daily).contains(&"Sketches.ink"));
        assert!(paths(&no_daily).contains(&"paper.pdf"));

        let no_ink = lib
            .local_graph("Hub.md".into(), options(true, false, true))
            .unwrap();
        assert!(!paths(&no_ink).contains(&"Sketches.ink"));
        assert!(paths(&no_ink).contains(&"Daily notes/2026-10-25.md"));

        let no_files = lib
            .local_graph("Hub.md".into(), options(true, true, false))
            .unwrap();
        assert!(!paths(&no_files).contains(&"paper.pdf"));
        assert!(paths(&no_files).contains(&"Sketches.ink"));

        let none = lib
            .local_graph("Hub.md".into(), options(false, false, false))
            .unwrap();
        assert_eq!(paths(&none), ["Hub.md", "Regular.md"]);
    }
}
