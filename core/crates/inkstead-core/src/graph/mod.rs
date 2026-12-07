// SPDX-License-Identifier: GPL-3.0-or-later

//! The local graph of a note (M9): the note, the items it links to and the
//! items that link to it, out to a depth of one to three links, laid out by
//! a force-directed layout that gives the same picture every time (see
//! [`layout`]). The apps only draw it, so the three look the same.
//!
//! Links come from the index. An encrypted note (SYN-23) that is locked
//! shows with its name only, as in the library, and without its links: the
//! links written in it would tell what it is about. When the library is
//! unlocked its links are read from the note itself.

mod layout;
#[cfg(test)]
mod tests;

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet, VecDeque};

use crate::daily::{DailySettings, daily_note_date};
use crate::error::Result;
use crate::index::{Index, Row, link_key};
use crate::library::Library;
use crate::markdown::{links, tag_key};
use crate::paths;
use crate::resolve::Resolver;
use crate::templates::format::Locale;
use crate::text::{natural_cmp, nfc};
use crate::tree::ItemKind;
use crate::vault::is_encrypted_path;

/// The deepest graph: links of links of links.
pub const MAX_DEPTH: u32 = 3;
/// Nodes shown when [`GraphOptions::max_nodes`] is 0.
pub const DEFAULT_MAX_NODES: u32 = 300;
/// Items looked at before filtering. Past this the graph is cut off, so a
/// note linked from everywhere stays quick in a big library.
const SCAN_LIMIT: usize = 3000;

/// What the local graph shows.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct GraphOptions {
    /// Links away from the note, 1 to 3 (clamped).
    pub depth: u32,
    /// Show links to notes that don't exist yet.
    pub show_missing: bool,
    /// Only items with one of these tags (or a tag below one), without `#`.
    /// Empty for all.
    pub tags: Vec<String>,
    /// Only items in one of these folders (or below). Empty for all.
    pub folders: Vec<String>,
    /// Most nodes shown; the nearest are kept. 0 for
    /// [`DEFAULT_MAX_NODES`].
    pub max_nodes: u32,
    /// Show daily notes.
    pub show_daily_notes: bool,
    /// Show notebooks and handwriting pages.
    pub show_handwriting_pages: bool,
    /// Show PDFs, EPUBs and other files.
    pub show_pdfs_and_files: bool,
}

impl Default for GraphOptions {
    fn default() -> Self {
        GraphOptions {
            depth: 1,
            show_missing: true,
            tags: Vec::new(),
            folders: Vec::new(),
            max_nodes: 0,
            show_daily_notes: true,
            show_handwriting_pages: true,
            show_pdfs_and_files: true,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum GraphNodeKind {
    Note,
    Notebook,
    /// A PDF or other file a note links to.
    File,
    /// The target of a link to a note that doesn't exist yet.
    Missing,
}

#[derive(Clone, Debug, PartialEq)]
pub struct GraphNode {
    /// The item path; for a missing note the link target as written.
    pub path: String,
    /// The name shown: the item's name, or the last part of the target.
    pub title: String,
    pub kind: GraphNodeKind,
    /// Links away from the note; 0 for the note itself.
    pub depth: u32,
    /// An encrypted note.
    pub encrypted: bool,
    /// An encrypted note while the library is locked, or a locked notebook
    /// (M9) that may not open now: its links are not
    /// known.
    pub locked: bool,
    /// A locked notebook whose title is hidden (see
    /// `LibraryItem::title_hidden`): show "Locked notebook" instead of
    /// `title`.
    pub title_hidden: bool,
    /// Edges at this node, for its size.
    pub links: u32,
    /// Position, with the note at (0, 0). One unit is about a point at
    /// zoom 1; the apps fit the graph to the panel.
    pub x: f32,
    pub y: f32,
}

/// A link between two nodes, by index in [`LocalGraph::nodes`].
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct GraphEdge {
    /// The linking item.
    pub from: u32,
    pub to: u32,
    /// They link to each other.
    pub both: bool,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct LocalGraph {
    /// The note first, then by depth and path.
    pub nodes: Vec<GraphNode>,
    pub edges: Vec<GraphEdge>,
    /// Tags of the items around the note, before filtering, for the filter
    /// menu.
    pub tags: Vec<String>,
    /// Folders of the items around the note, before filtering (`""` is the
    /// library's root).
    pub folders: Vec<String>,
    /// Items were left out to stay within the limits.
    pub truncated: bool,
    /// Items left out by the node limit (not counting those past the scan
    /// limit, which are not known).
    pub hidden: u32,
}

/// One item found around the note.
struct Found {
    path: String,
    title: String,
    kind: GraphNodeKind,
    depth: u32,
    encrypted: bool,
    locked: bool,
    title_hidden: bool,
    /// Tag keys and spellings.
    tags: Vec<(String, String)>,
    is_daily: bool,
    is_handwriting: bool,
}

impl Found {
    fn existing(row: &Row, depth: u32, locked: bool, tags: Vec<String>, is_daily: bool) -> Found {
        let encrypted = is_encrypted_path(&row.path);
        Found {
            path: row.path.clone(),
            title: row.name.clone(),
            kind: node_kind(row.kind),
            depth,
            encrypted,
            locked: encrypted && locked,
            title_hidden: false,
            tags: tags.into_iter().map(|t| (tag_key(&t), t)).collect(),
            is_daily,
            is_handwriting: matches!(row.kind, ItemKind::Notebook | ItemKind::InkBlock),
        }
    }
}

fn node_kind(kind: ItemKind) -> GraphNodeKind {
    match kind {
        ItemKind::Note => GraphNodeKind::Note,
        ItemKind::Notebook => GraphNodeKind::Notebook,
        _ => GraphNodeKind::File,
    }
}

/// The item a link points to, by the usual rules; a bare name also finds
/// an encrypted note (`name.md.age`).
fn resolve(resolver: &Resolver, target: &str, from: &str) -> Option<String> {
    resolver
        .resolve(target, from)
        .or_else(|| resolver.resolve(&format!("{}.md.age", target.trim()), from))
}

/// The key links to the item at `path` are stored under.
fn key_of(path: &str) -> String {
    link_key(path.strip_suffix(".age").unwrap_or(path))
}

/// The key a missing note is known by: links to `Plans` and `plans` meet.
fn missing_key(target: &str) -> String {
    format!("?{}", nfc(target.trim()).to_lowercase())
}

/// Walks the links around the note.
struct Walk<'a> {
    index: &'a Index,
    resolver: &'a Resolver,
    root: &'a std::path::Path,
    vault: &'a crate::vault::Vault,
    unlocked: bool,
    /// M9: paths of locked notebooks that may not open now.
    closed_books: HashSet<String>,
    /// Titles of closed locked notebooks are hidden.
    hide_titles: bool,
    daily: DailySettings,
    daily_locale: Locale,
    found: Vec<Found>,
    by_key: HashMap<String, usize>,
    /// Directed: linking item, target.
    edges: BTreeSet<(usize, usize)>,
    truncated: bool,
}

impl Walk<'_> {
    /// The node for an item, added at `depth` when new.
    fn node(&mut self, row: &Row, depth: u32) -> Result<Option<usize>> {
        if let Some(&i) = self.by_key.get(&row.path) {
            return Ok(Some(i));
        }
        if self.found.len() >= SCAN_LIMIT {
            self.truncated = true;
            return Ok(None);
        }
        let tags = self.index.tags_of(&row.path)?;
        let is_daily = row.kind == ItemKind::Note
            && daily_note_date(&row.path, &self.daily, self.daily_locale).is_some();
        let mut found = Found::existing(row, depth, !self.unlocked, tags, is_daily);
        if self.closed_books.contains(&row.path) {
            // A locked notebook shows its name only, like a locked note.
            found.encrypted = true;
            found.locked = true;
            found.title_hidden = self.hide_titles;
            found.tags.clear();
        }
        self.found.push(found);
        self.by_key.insert(row.path.clone(), self.found.len() - 1);
        Ok(Some(self.found.len() - 1))
    }

    fn missing(&mut self, target: &str, depth: u32) -> Option<usize> {
        let key = missing_key(target);
        if let Some(&i) = self.by_key.get(&key) {
            return Some(i);
        }
        if self.found.len() >= SCAN_LIMIT {
            self.truncated = true;
            return None;
        }
        let target = target.trim();
        let title = paths::name(target.trim_end_matches('/'));
        let title = title.strip_suffix(".md").unwrap_or(title);
        self.found.push(Found {
            path: target.to_owned(),
            title: title.to_owned(),
            kind: GraphNodeKind::Missing,
            depth,
            encrypted: false,
            locked: false,
            title_hidden: false,
            tags: Vec::new(),
            is_daily: false,
            is_handwriting: false,
        });
        self.by_key.insert(key, self.found.len() - 1);
        Some(self.found.len() - 1)
    }

    /// The links written in the item at `i`.
    fn written_links(&self, i: usize) -> Result<Vec<(String, bool)>> {
        let f = &self.found[i];
        if f.locked {
            return Ok(Vec::new());
        }
        if f.encrypted {
            let abs = paths::fs_path(self.root, &f.path);
            let Ok(text) = self.vault.read_note(&abs) else {
                return Ok(Vec::new());
            };
            return Ok(links::extract(&text)
                .links
                .into_iter()
                .filter(|l| !l.target.trim().is_empty())
                .map(|l| (l.target, l.embed))
                .collect());
        }
        self.index.links_from(&f.path)
    }

    /// Follows the links of the item at `i`. With `grow` false only links
    /// to items already found are kept (the last ring).
    fn expand(&mut self, i: usize, grow: bool) -> Result<()> {
        let (path, depth) = (self.found[i].path.clone(), self.found[i].depth);
        for (target, embed) in self.written_links(i)? {
            let to = match resolve(self.resolver, &target, &path) {
                Some(p) if p == path => continue,
                Some(p) => {
                    let Some(row) = self.index.row(&p)? else {
                        continue;
                    };
                    // Pictures and other files shown in the note are not
                    // links to follow.
                    if row.kind == ItemKind::Folder || (embed && row.kind == ItemKind::File) {
                        continue;
                    }
                    if grow {
                        self.node(&row, depth + 1)?
                    } else {
                        self.by_key.get(&row.path).copied()
                    }
                }
                None if grow => self.missing(&target, depth + 1),
                None => self.by_key.get(&missing_key(&target)).copied(),
            };
            if let Some(to) = to {
                self.edges.insert((i, to));
            }
        }
        if !grow {
            return Ok(());
        }
        for (row, target) in self.index.linkers(&key_of(&path))? {
            if row.path == path || resolve(self.resolver, &target, &row.path) != Some(path.clone())
            {
                continue;
            }
            if let Some(from) = self.node(&row, depth + 1)? {
                self.edges.insert((from, i));
            }
        }
        Ok(())
    }
}

/// The local graph of the note at `path` (see the module docs).
pub(crate) fn local_graph(lib: &Library, path: &str, options: &GraphOptions) -> Result<LocalGraph> {
    let rel = paths::normalize(path)?;
    let item = lib.item(&rel)?;
    let depth = options.depth.clamp(1, MAX_DEPTH);
    let vault = lib.log().vault();
    let unlocked = vault.is_unlocked();
    let closed_books: HashSet<String> = lib.locked_notebook_paths(true).into_iter().collect();
    let daily = lib.daily_settings();
    let daily_locale = lib.daily_locale(&daily);
    let (found, edges, scan_truncated) = lib.with_index(|index| {
        let (index, resolver) = index.with_resolver()?;
        let row = index.row(&rel)?.unwrap_or_else(|| Row::of(&item));
        let mut walk = Walk {
            index,
            resolver,
            root: lib.root(),
            vault,
            unlocked,
            closed_books,
            hide_titles: !vault.shows_locked_titles(),
            daily,
            daily_locale,
            found: Vec::new(),
            by_key: HashMap::new(),
            edges: BTreeSet::new(),
            truncated: false,
        };
        walk.node(&row, 0)?;
        let mut queue = VecDeque::from([0usize]);
        while let Some(i) = queue.pop_front() {
            if walk.found[i].kind == GraphNodeKind::Missing {
                continue;
            }
            let grow = walk.found[i].depth < depth;
            let before = walk.found.len();
            walk.expand(i, grow)?;
            queue.extend(before..walk.found.len());
        }
        Ok((walk.found, walk.edges, walk.truncated))
    })?;
    Ok(build(found, &edges, depth, options, scan_truncated))
}

/// Filters, limits and lays out what the walk found.
fn build(
    found: Vec<Found>,
    edges: &BTreeSet<(usize, usize)>,
    depth: u32,
    options: &GraphOptions,
    mut truncated: bool,
) -> LocalGraph {
    // The filter menu offers what is around the note before filtering.
    let mut tags: BTreeMap<String, String> = BTreeMap::new();
    let mut folders: BTreeSet<String> = BTreeSet::new();
    for f in &found {
        if f.kind == GraphNodeKind::Missing {
            continue;
        }
        for (key, display) in &f.tags {
            tags.entry(key.clone()).or_insert_with(|| display.clone());
        }
        folders.insert(paths::parent(&f.path).to_owned());
    }
    let mut tags: Vec<String> = tags.into_values().collect();
    tags.sort_by(|a, b| natural_cmp(a, b));
    let mut folders: Vec<String> = folders.into_iter().collect();
    folders.sort_by(|a, b| natural_cmp(a, b));

    let want_tags: Vec<String> = options
        .tags
        .iter()
        .map(|t| tag_key(t).trim_end_matches('/').to_owned())
        .filter(|t| !t.is_empty())
        .collect();
    let want_folders: Vec<String> = options
        .folders
        .iter()
        .filter_map(|f| paths::normalize(f).ok())
        .collect();
    let kept = |f: &Found| -> bool {
        if f.kind == GraphNodeKind::Missing {
            return options.show_missing;
        }
        if f.is_daily && !options.show_daily_notes {
            return false;
        }
        if f.is_handwriting && !options.show_handwriting_pages {
            return false;
        }
        if !f.is_handwriting && f.kind == GraphNodeKind::File && !options.show_pdfs_and_files {
            return false;
        }
        let tag_ok = want_tags.is_empty()
            || f.tags.iter().any(|(k, _)| {
                want_tags
                    .iter()
                    .any(|w| k == w || (k.starts_with(w.as_str()) && k[w.len()..].starts_with('/')))
            });
        let folder_ok =
            want_folders.is_empty() || want_folders.iter().any(|w| paths::is_within(&f.path, w));
        tag_ok && folder_ok
    };

    // Depths again, through the items the filters keep only.
    let mut around: Vec<Vec<usize>> = vec![Vec::new(); found.len()];
    for &(a, b) in edges {
        around[a].push(b);
        around[b].push(a);
    }
    let mut dist: Vec<Option<u32>> = vec![None; found.len()];
    if !found.is_empty() {
        dist[0] = Some(0);
    }
    let mut queue = VecDeque::from([0usize]);
    while let Some(i) = queue.pop_front() {
        let d = dist[i].unwrap_or(0);
        if d >= depth || (i != 0 && found[i].kind == GraphNodeKind::Missing) {
            continue;
        }
        for &j in &around[i] {
            if dist[j].is_none() && kept(&found[j]) {
                dist[j] = Some(d + 1);
                queue.push_back(j);
            }
        }
    }
    let degree = |i: usize| around[i].iter().filter(|&&j| dist[j].is_some()).count();
    let mut order: Vec<usize> = (0..found.len()).filter(|&i| dist[i].is_some()).collect();
    // The nearest first; among them the best linked. Each kept node has
    // a kept neighbour one step nearer, so the graph stays in one piece.
    order.sort_by(|&a, &b| {
        dist[a]
            .cmp(&dist[b])
            .then_with(|| degree(b).cmp(&degree(a)))
            .then_with(|| found[a].path.cmp(&found[b].path))
    });
    let max = match options.max_nodes {
        0 => DEFAULT_MAX_NODES,
        n => n.max(1),
    } as usize;
    let mut hidden = 0;
    if order.len() > max {
        hidden = (order.len() - max) as u32;
        order.truncate(max);
        truncated = true;
    }
    // Shown in a fixed order, so the layout doesn't depend on how the
    // walk went.
    order[1..].sort_by(|&a, &b| {
        dist[a]
            .cmp(&dist[b])
            .then_with(|| found[a].path.cmp(&found[b].path))
    });
    let mut new_index = vec![u32::MAX; found.len()];
    for (n, &i) in order.iter().enumerate() {
        new_index[i] = n as u32;
    }
    let mut pairs: BTreeMap<(u32, u32), GraphEdge> = BTreeMap::new();
    for &(a, b) in edges {
        let (from, to) = (new_index[a], new_index[b]);
        if from == u32::MAX || to == u32::MAX || from == to {
            continue;
        }
        let key = (from.min(to), from.max(to));
        pairs
            .entry(key)
            .and_modify(|e| e.both |= e.from != from)
            .or_insert(GraphEdge {
                from,
                to,
                both: false,
            });
    }
    let edges: Vec<GraphEdge> = pairs.into_values().collect();
    let mut links = vec![0u32; order.len()];
    for e in &edges {
        links[e.from as usize] += 1;
        links[e.to as usize] += 1;
    }
    let keys: Vec<&str> = order.iter().map(|&i| found[i].path.as_str()).collect();
    let depths: Vec<u32> = order.iter().map(|&i| dist[i].unwrap_or(0)).collect();
    let pairs: Vec<(usize, usize)> = edges
        .iter()
        .map(|e| (e.from as usize, e.to as usize))
        .collect();
    let positions = layout::layout(&keys, &depths, &pairs);
    let mut found: Vec<Option<Found>> = found.into_iter().map(Some).collect();
    let nodes = order
        .iter()
        .enumerate()
        .map(|(n, &i)| {
            let f = found[i].take().expect("each node once");
            GraphNode {
                path: f.path,
                title: f.title,
                kind: f.kind,
                depth: depths[n],
                encrypted: f.encrypted,
                locked: f.locked,
                title_hidden: f.title_hidden,
                links: links[n],
                x: positions[n].0,
                y: positions[n].1,
            }
        })
        .collect();
    LocalGraph {
        nodes,
        edges,
        tags,
        folders,
        truncated,
        hidden,
    }
}

impl Library {
    /// The local graph of the note (or other item) at `path`: what it links
    /// to and what links to it, out to `options.depth` links, laid out the
    /// same way every time.
    pub fn local_graph(&self, path: &str, options: &GraphOptions) -> Result<LocalGraph> {
        local_graph(self, path, options)
    }
}
