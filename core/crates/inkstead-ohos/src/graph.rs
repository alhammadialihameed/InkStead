// SPDX-License-Identifier: GPL-3.0-or-later

//! The local graph of a note (M9); see `index.d.ts`.

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::{InkLibrary, to_js_error};

#[napi(object)]
pub struct GraphOptions {
    pub depth: u32,
    pub show_missing: bool,
    pub tags: Vec<String>,
    pub folders: Vec<String>,
    pub max_nodes: Option<u32>,
    pub show_daily_notes: Option<bool>,
    pub show_handwriting_pages: Option<bool>,
    pub show_pdfs_and_files: Option<bool>,
}

#[napi(string_enum = "lowercase")]
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum GraphNodeKind {
    Note,
    Notebook,
    File,
    Missing,
}

#[napi(object)]
pub struct GraphNode {
    pub path: String,
    pub title: String,
    pub kind: GraphNodeKind,
    pub depth: u32,
    pub encrypted: bool,
    pub locked: bool,
    /// A locked notebook whose title is hidden: show "Locked notebook".
    pub title_hidden: bool,
    pub links: u32,
    pub x: f64,
    pub y: f64,
}

#[napi(object)]
pub struct GraphEdge {
    pub from: u32,
    pub to: u32,
    pub both: bool,
}

#[napi(object)]
pub struct LocalGraph {
    pub nodes: Vec<GraphNode>,
    pub edges: Vec<GraphEdge>,
    pub tags: Vec<String>,
    pub folders: Vec<String>,
    pub truncated: bool,
    /// Nodes left out by the node limit.
    pub hidden: u32,
}

fn graph(g: core::LocalGraph) -> LocalGraph {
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
                x: f64::from(n.x),
                y: f64::from(n.y),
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

#[napi]
impl InkLibrary {
    #[napi]
    pub fn local_graph(&self, path: String, options: GraphOptions) -> Result<LocalGraph> {
        let options = core::GraphOptions {
            depth: options.depth,
            show_missing: options.show_missing,
            tags: options.tags,
            folders: options.folders,
            max_nodes: options.max_nodes.unwrap_or(0),
            show_daily_notes: options.show_daily_notes.unwrap_or(true),
            show_handwriting_pages: options.show_handwriting_pages.unwrap_or(true),
            show_pdfs_and_files: options.show_pdfs_and_files.unwrap_or(true),
        };
        self.inner
            .local_graph(&path, &options)
            .map(graph)
            .map_err(to_js_error)
    }
}
