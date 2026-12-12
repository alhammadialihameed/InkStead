// SPDX-License-Identifier: GPL-3.0-or-later

//! The library's search side: attaching and refreshing the index, search
//! (ORG-09, 10), the quick switcher (ORG-11), recents (ORG-13), backlinks
//! and unlinked mentions (MD-08), tags (MD-09), link resolution (MD-05) and
//! the reading view (MD-01).
//!
//! Until the app attaches an index with [`Library::attach_index`], the
//! first call that needs one builds it in memory.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::fs;
use std::path::Path;
use std::sync::{Arc, Mutex, MutexGuard};

use comrak::Arena;
use comrak::nodes::NodeValue;

use super::{Content, Index, NameEntry, link_key, query};
use crate::doc::note::SaveHook;
use crate::doc::notebook::BOOK_FILE;
use crate::error::{Error, Result};
use crate::library::Library;
use crate::markdown::{self, Lines, html, plain_line, props, tag_key};
use crate::paths;
use crate::text::{fold, fold_with_map, natural_cmp};
use crate::tree::{ItemKind, LibraryItem, Scanned};
use crate::util::{mtime_ms, now_ms};

/// Items read per index transaction while reindexing; the index is free
/// for searches in between.
const BATCH: usize = 200;
/// Characters of context in a search snippet.
const SNIPPET_CHARS: usize = 160;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct IndexStatus {
    pub indexed: u32,
    pub total: u32,
    pub ready: bool,
}

/// One search result. In `snippet` the matched words are wrapped in
/// U+0002 and U+0003.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SearchHit {
    pub path: String,
    pub title: String,
    pub kind: ItemKind,
    pub snippet: String,
    /// Line of the snippet in the note, from 0.
    pub line: u32,
}

/// A place in a note that links to (or mentions) another note.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LinkRef {
    pub source_path: String,
    pub source_title: String,
    /// Line, from 0.
    pub line: u32,
    /// The text of that line, without Markdown syntax.
    pub context: String,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TagCount {
    /// `a/b`, without `#`, in its most common spelling.
    pub tag: String,
    /// Items with this tag or a tag below it.
    pub count: u32,
}

/// The library's index and its state.
#[derive(Default)]
pub(crate) struct IndexSlot {
    db: Mutex<Option<Index>>,
    status: Mutex<IndexStatus>,
    /// Recents kept while no index is attached.
    recent_mem: Mutex<Vec<(String, i64)>>,
    /// One reindex at a time.
    reindexing: Mutex<()>,
}

fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

fn created_ms(meta: &fs::Metadata) -> i64 {
    meta.created()
        .ok()
        .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
        .map(|d| d.as_millis() as i64)
        .unwrap_or_else(|| mtime_ms(meta))
}

/// Reads what the index stores about a scanned item, with its recognized
/// and spoken text (M5).
pub(super) fn read_content(root: &Path, s: &Scanned) -> Content {
    let abs = paths::fs_path(root, &s.path);
    let mut content = read_own_content(&abs, s);
    content.sources = super::sources::read(&abs, s.kind);
    content
}

fn read_own_content(abs: &Path, s: &Scanned) -> Content {
    let abs = abs.to_path_buf();
    let name = paths::name(&s.path);
    let created = fs::metadata(&abs).map(|m| created_ms(&m)).unwrap_or(0);
    match s.kind {
        // An encrypted note (SYN-23) is found by its name only, which is
        // not encrypted on disk either.
        ItemKind::Note if crate::vault::is_encrypted_path(&s.path) => {
            let stem = crate::tree::note_stem(name);
            Content {
                name: stem.to_owned(),
                title: stem.to_owned(),
                created,
                ..Content::default()
            }
        }
        ItemKind::Note => {
            let stem = name.strip_suffix(".md").unwrap_or(name);
            match fs::read(&abs).ok().and_then(|b| String::from_utf8(b).ok()) {
                Some(text) => Content::note(stem, &text, created),
                None => Content {
                    name: stem.to_owned(),
                    title: stem.to_owned(),
                    created,
                    ..Content::default()
                },
            }
        }
        ItemKind::Notebook => {
            let book_path = abs.join(BOOK_FILE);
            let book = fs::read(&book_path)
                .ok()
                .and_then(|b| crate::book::BookFile::parse(&b, &book_path).ok());
            let fallback = name.strip_suffix(".ink").unwrap_or(name).to_owned();
            match book {
                Some(book) => Content {
                    name: book.title.clone(),
                    title: book.title,
                    notebook_id: Some(book.id.to_string()),
                    created: if book.created > 0 {
                        book.created
                    } else {
                        created
                    },
                    ..Content::default()
                },
                None => Content {
                    name: fallback.clone(),
                    title: fallback,
                    created,
                    ..Content::default()
                },
            }
        }
        _ => Content {
            name: name.to_owned(),
            title: name.to_owned(),
            created,
            ..Content::default()
        },
    }
}

/// A plain-text snippet of `body` around the first match of `terms` (folded), with
/// matches wrapped in U+0002 and U+0003, and its line. Without a match: the
/// first line with text.
pub(super) fn snippet(body: &str, terms: &[String]) -> (String, u32) {
    let skip = props::front_matter(body).map_or(0, |(_, block)| block.end);
    let fm_lines = body[..skip].matches('\n').count();
    if !terms.is_empty() {
        for (n, raw) in body.lines().enumerate() {
            let line = &plain_line(raw);
            let (folded, map) = fold_with_map(line);
            let mut hits: Vec<(usize, usize)> = Vec::new();
            for term in terms {
                let mut from = 0;
                while let Some(i) = folded[from..].find(term.as_str()) {
                    let s = from + i;
                    let e = s + term.len();
                    hits.push((s, e));
                    from = e.max(s + 1);
                    while !folded.is_char_boundary(from) {
                        from += 1;
                    }
                }
            }
            if hits.is_empty() {
                continue;
            }
            hits.sort();
            let mut ranges: Vec<(usize, usize)> = Vec::new();
            for (s, e) in hits {
                let os = map[s];
                let last = map[e - 1];
                let oe = last + line[last..].chars().next().map_or(0, char::len_utf8);
                match ranges.last_mut() {
                    Some(prev) if os <= prev.1 => prev.1 = prev.1.max(oe),
                    _ => ranges.push((os, oe)),
                }
            }
            return (window(line, &ranges), n as u32);
        }
    }
    for (n, raw) in body.lines().enumerate().skip(fm_lines) {
        let line = plain_line(raw);
        if !line.trim().is_empty() {
            return (window(&line, &[]), n as u32);
        }
    }
    (String::new(), 0)
}

fn window(line: &str, ranges: &[(usize, usize)]) -> String {
    let chars: Vec<(usize, char)> = line.char_indices().collect();
    let first = ranges.first().map_or(0, |r| r.0);
    let first_char = chars.iter().position(|(i, _)| *i >= first).unwrap_or(0);
    let start_char = first_char.saturating_sub(40);
    let end_char = (start_char + SNIPPET_CHARS).min(chars.len());
    let start = chars.get(start_char).map_or(line.len(), |c| c.0);
    let end = chars.get(end_char).map_or(line.len(), |c| c.0);
    let mut out = String::new();
    if start > 0 {
        out.push('\u{2026}');
    }
    let mut pos = start;
    for &(s, e) in ranges {
        if s >= end || e <= pos {
            continue;
        }
        let s = s.max(pos);
        let e = e.min(end);
        out.push_str(&line[pos..s]);
        out.push('\u{2}');
        out.push_str(&line[s..e]);
        out.push('\u{3}');
        pos = e;
    }
    out.push_str(&line[pos..end]);
    if end < line.len() {
        out.push('\u{2026}');
    }
    if start == 0 {
        out.trim_start().to_owned()
    } else {
        out
    }
}

/// Fuzzy match of `query` (folded, without spaces) in `name` (folded).
fn fuzzy_score(query: &[char], name: &str) -> Option<i64> {
    let name: Vec<char> = name.chars().collect();
    let mut score = 0i64;
    let mut pos = 0usize;
    let mut prev: Option<usize> = None;
    for &q in query {
        let found = (pos..name.len()).find(|&i| name[i] == q)?;
        score += 16;
        match prev {
            Some(p) if found == p + 1 => score += 24,
            Some(p) => score -= ((found - p - 1) as i64).min(10),
            None => score -= (found as i64).min(10),
        }
        if found == 0 {
            score += 32;
        } else if matches!(name[found - 1], ' ' | '-' | '_' | '/' | '.' | '(') {
            score += 20;
        }
        prev = Some(found);
        pos = found + 1;
    }
    let joined: String = query.iter().collect();
    let flat: String = name.iter().filter(|c| **c != ' ').collect();
    if flat.starts_with(&joined) {
        score += 80;
    } else if flat.contains(&joined) {
        score += 40;
    }
    Some(score - name.len() as i64 / 4)
}

impl IndexSlot {
    fn note_saved(&self, root: &Path, rel: &str, text: &str) {
        let mut db = lock(&self.db);
        let Some(index) = db.as_mut() else {
            return;
        };
        let abs = paths::fs_path(root, rel);
        let Ok(meta) = fs::metadata(&abs) else {
            return;
        };
        let name = paths::name(rel);
        if crate::vault::is_encrypted_path(rel) {
            let stem = crate::tree::note_stem(name);
            let content = Content {
                name: stem.to_owned(),
                title: stem.to_owned(),
                created: created_ms(&meta),
                ..Content::default()
            };
            let _ = index.upsert(rel, ItemKind::Note, meta.len(), mtime_ms(&meta), &content);
            return;
        }
        if !rel.ends_with(".md") {
            // M6: a text file (`.txt`, `.base`) saved through a note.
            let content = Content {
                name: name.to_owned(),
                title: name.to_owned(),
                created: created_ms(&meta),
                ..Content::default()
            };
            let _ = index.upsert(rel, ItemKind::Text, meta.len(), mtime_ms(&meta), &content);
            return;
        }
        let stem = name.strip_suffix(".md").unwrap_or(name);
        let content = Content::note(stem, text, created_ms(&meta));
        let _ = index.upsert(rel, ItemKind::Note, meta.len(), mtime_ms(&meta), &content);
    }
}

impl Library {
    /// Keeps the index current when a note is saved.
    pub(crate) fn save_hook(&self) -> Option<SaveHook> {
        let weak = Arc::downgrade(&self.index);
        let root = self.root().to_path_buf();
        Some(Arc::new(move |rel: &str, text: &str| {
            if let Some(slot) = weak.upgrade() {
                slot.note_saved(&root, rel, text);
            }
        }))
    }

    /// Opens (or creates) the index at `<cache_dir>/index.sqlite`. The
    /// folder must be outside the library; the apps use app-private
    /// storage, one folder per library. Call [`Library::reindex`] next.
    pub fn attach_index(&self, cache_dir: impl AsRef<Path>) -> Result<IndexStatus> {
        let dir = cache_dir.as_ref();
        fs::create_dir_all(dir).map_err(|source| Error::Io {
            path: dir.to_path_buf(),
            source,
        })?;
        let inside = match (dir.canonicalize(), self.root().canonicalize()) {
            (Ok(d), Ok(r)) => d.starts_with(&r),
            _ => dir.starts_with(self.root()),
        };
        if inside {
            return Err(Error::InvalidArgument(
                "the index must not be inside the library folder".into(),
            ));
        }
        let index = Index::open_file(dir, self.id())?;
        // Recents gathered before, in memory, carry over.
        let earlier = match lock(&self.index.db).as_ref() {
            Some(old) => old.recent()?,
            None => Vec::new(),
        };
        for (path, at) in lock(&self.index.recent_mem).drain(..).chain(earlier) {
            index.mark_opened(&path, at)?;
        }
        let count = index.count()?;
        *lock(&self.index.db) = Some(index);
        let status = IndexStatus {
            indexed: count,
            total: count,
            ready: false,
        };
        *lock(&self.index.status) = status;
        Ok(status)
    }

    /// Progress of the current or last reindex.
    pub fn index_status(&self) -> IndexStatus {
        *lock(&self.index.status)
    }

    fn ensure_index(&self) -> Result<()> {
        if lock(&self.index.db).is_some() {
            return Ok(());
        }
        {
            let mut db = lock(&self.index.db);
            if db.is_none() {
                let index = Index::open_memory(self.id())?;
                for (path, at) in lock(&self.index.recent_mem).iter() {
                    index.mark_opened(path, *at)?;
                }
                *db = Some(index);
            }
        }
        self.reindex().map(|_| ())
    }

    /// Runs `f` on the index, building one in memory first if needed.
    pub(crate) fn with_index<T>(&self, f: impl FnOnce(&mut Index) -> Result<T>) -> Result<T> {
        self.ensure_index()?;
        let mut db = lock(&self.index.db);
        match db.as_mut() {
            Some(index) => f(index),
            None => Err(Error::Index("no index".into())),
        }
    }

    /// Brings the index up to date with the folder: items whose size or
    /// modification time changed are read again, and since M5 also items
    /// whose recognized text, OCR results or transcripts changed (see
    /// [`super::sources::stamp`]); removed items are dropped. Safe to call
    /// from a background thread; searches keep working while it runs.
    pub fn reindex(&self) -> Result<IndexStatus> {
        let _one = lock(&self.index.reindexing);
        if lock(&self.index.db).is_none() {
            *lock(&self.index.db) = Some(Index::open_memory(self.id())?);
        }
        self.reload_ignore();
        let scanned = self.walk("")?;
        let stored = match lock(&self.index.db).as_ref() {
            Some(index) => index.stored()?,
            None => HashMap::new(),
        };
        let present: HashSet<&str> = scanned.iter().map(|s| s.path.as_str()).collect();
        let gone: Vec<String> = stored
            .keys()
            .filter(|p| !present.contains(p.as_str()))
            .cloned()
            .collect();
        let root = self.root();
        let todo: Vec<&Scanned> = scanned
            .iter()
            .filter(|s| match stored.get(&s.path) {
                Some((size, mtime, stamp)) => {
                    (*size, *mtime) != (s.size, s.mtime)
                        || *stamp != super::sources::stamp(&paths::fs_path(root, &s.path), s.kind)
                }
                None => true,
            })
            .collect();
        let total = scanned.len() as u32;
        let mut indexed = total - todo.len() as u32;
        *lock(&self.index.status) = IndexStatus {
            indexed,
            total,
            ready: false,
        };
        for batch in todo.chunks(BATCH) {
            let contents: Vec<Content> =
                batch.iter().map(|s| read_content(self.root(), s)).collect();
            let mut db = lock(&self.index.db);
            let Some(index) = db.as_mut() else {
                break;
            };
            index.begin()?;
            for (s, content) in batch.iter().zip(&contents) {
                if let Err(e) = index.upsert(&s.path, s.kind, s.size, s.mtime, content) {
                    index.rollback();
                    return Err(e);
                }
            }
            index.commit()?;
            indexed += batch.len() as u32;
            *lock(&self.index.status) = IndexStatus {
                indexed,
                total,
                ready: false,
            };
        }
        {
            let mut db = lock(&self.index.db);
            if let Some(index) = db.as_mut() {
                index.begin()?;
                for path in &gone {
                    if let Err(e) = index.remove(path) {
                        index.rollback();
                        return Err(e);
                    }
                }
                index.commit()?;
            }
        }
        let status = IndexStatus {
            indexed: total,
            total,
            ready: true,
        };
        *lock(&self.index.status) = status;
        Ok(status)
    }

    /// Re-reads the items at and below each path into the index (after the
    /// core changed them). Does nothing without an index; failures only
    /// leave the index stale until the next reindex.
    /// See [`super::Index::scrub`].
    pub(crate) fn index_scrub(&self) {
        if let Some(index) = lock(&self.index.db).as_mut() {
            let _ = index.scrub();
        }
    }

    pub(crate) fn index_refresh(&self, rels: &[&str]) {
        if lock(&self.index.db).is_none() {
            return;
        }
        for rel in rels {
            let scanned = self.walk(rel).unwrap_or_default();
            let contents: Vec<Content> = scanned
                .iter()
                .map(|s| read_content(self.root(), s))
                .collect();
            let mut db = lock(&self.index.db);
            let Some(index) = db.as_mut() else {
                return;
            };
            if index.begin().is_err() {
                continue;
            }
            let mut ok = index.remove_within(rel).is_ok();
            for (s, content) in scanned.iter().zip(&contents) {
                ok = ok
                    && index
                        .upsert(&s.path, s.kind, s.size, s.mtime, content)
                        .is_ok();
            }
            if ok {
                let _ = index.commit();
            } else {
                index.rollback();
            }
        }
    }

    /// Full-text search over titles, text and tags with the query syntax of
    /// ORG-10 (see [`super::query`]). Best matches first.
    pub fn search(&self, query: &str, limit: u32) -> Result<Vec<SearchHit>> {
        let q = query::parse(query);
        if q.is_empty() || limit == 0 {
            return Ok(Vec::new());
        }
        let rows = self.with_index(|index| index.search(&q, limit))?;
        let terms = q.highlight_terms();
        let hidden = self.hidden_title_paths();
        Ok(rows
            .into_iter()
            .filter(|(row, _)| !hidden.contains(&row.path))
            .map(|(row, body)| {
                let (snippet, line) = match &body {
                    Some(body) => snippet(body, &terms),
                    None => (String::new(), 0),
                };
                SearchHit {
                    path: row.path,
                    title: row.name,
                    kind: row.kind,
                    snippet,
                    line,
                }
            })
            .collect())
    }

    /// Fuzzy match on names ("biochap3" finds "Biology chapter 3"), recent
    /// items first among equals. An empty query gives the recents.
    pub fn quick_switch(&self, query: &str, limit: u32) -> Result<Vec<LibraryItem>> {
        let q: Vec<char> = fold(query).chars().filter(|c| !c.is_whitespace()).collect();
        if q.is_empty() {
            return self.recent(limit);
        }
        let recents: HashMap<String, usize> = self
            .recent_paths()?
            .into_iter()
            .enumerate()
            .map(|(i, (p, _))| (p, i))
            .collect();
        // A hidden title isn't found by its name either.
        let hidden = self.hidden_title_paths();
        let mut scored: Vec<(i64, NameEntry)> = self.with_index(|index| {
            Ok(index
                .names()?
                .iter()
                .filter(|e| !hidden.contains(&e.row.path))
                .filter_map(|e| {
                    let s = fuzzy_score(&q, &e.folded)?;
                    let bonus = recents
                        .get(&e.row.path)
                        .map_or(0, |&i| 30 - (i as i64).min(30));
                    Some((s + bonus, e.clone()))
                })
                .collect())
        })?;
        scored.sort_by(|a, b| {
            b.0.cmp(&a.0)
                .then_with(|| natural_cmp(&a.1.row.name, &b.1.row.name))
                .then_with(|| a.1.row.path.cmp(&b.1.row.path))
        });
        Ok(scored
            .into_iter()
            .take(limit as usize)
            // The item from disk knows an encrypted or locked notebook.
            .map(|(_, e)| self.item(&e.row.path).unwrap_or_else(|_| e.row.to_item()))
            .collect())
    }

    fn recent_paths(&self) -> Result<Vec<(String, i64)>> {
        let db = lock(&self.index.db);
        match db.as_ref() {
            Some(index) => index.recent(),
            None => Ok(lock(&self.index.recent_mem).clone()),
        }
    }

    /// Records that the item was opened (ORG-13).
    pub fn mark_opened(&self, path: &str) -> Result<()> {
        let item = self.item(path)?;
        let now = now_ms();
        let db = lock(&self.index.db);
        match db.as_ref() {
            Some(index) => index.mark_opened(&item.path, now),
            None => {
                let mut mem = lock(&self.index.recent_mem);
                mem.retain(|(p, _)| *p != item.path);
                mem.insert(0, (item.path, now));
                mem.truncate(super::MAX_RECENT as usize);
                Ok(())
            }
        }
    }

    /// Recently opened items that still exist, newest first.
    pub fn recent(&self, limit: u32) -> Result<Vec<LibraryItem>> {
        let mut out = Vec::new();
        for (path, _) in self.recent_paths()? {
            if out.len() >= limit as usize {
                break;
            }
            if let Ok(item) = self.item(&path) {
                out.push(item);
            }
        }
        Ok(out)
    }

    pub(crate) fn remove_recents(&self, path: &str) {
        if let Some(index) = lock(&self.index.db).as_ref() {
            let _ = index.remove_recent_within(path);
        }
        lock(&self.index.recent_mem).retain(|(p, _)| !paths::is_within(p, path));
    }

    /// The recents at or below `path`, with when they were opened.
    pub(crate) fn recents_within(&self, path: &str) -> Vec<(String, i64)> {
        self.recent_paths()
            .unwrap_or_default()
            .into_iter()
            .filter(|(p, _)| paths::is_within(p, path))
            .collect()
    }

    /// Puts recents back with their original times (after a restore).
    pub(crate) fn add_recents(&self, entries: &[(String, i64)]) {
        let db = lock(&self.index.db);
        for (path, at) in entries {
            match db.as_ref() {
                Some(index) => {
                    let _ = index.mark_opened(path, *at);
                }
                None => {
                    let mut mem = lock(&self.index.recent_mem);
                    mem.retain(|(p, _)| p != path);
                    mem.push((path.clone(), *at));
                    mem.sort_by_key(|e| std::cmp::Reverse(e.1));
                    mem.truncate(super::MAX_RECENT as usize);
                }
            }
        }
    }

    pub(crate) fn rename_recents(&self, from: &str, to: &str) {
        if let Some(index) = lock(&self.index.db).as_ref() {
            let _ = index.rename_recents(from, to);
        }
        for (p, _) in lock(&self.index.recent_mem).iter_mut() {
            if let Some(new) = paths::rebase(p, from, to) {
                *p = new;
            }
        }
    }

    /// The item a link written in the note `from_path` points to, by
    /// Obsidian's rules (MD-05). `target` may still carry `#anchor` and
    /// `|alias`.
    pub fn resolve_link(&self, target: &str, from_path: &str) -> Result<Option<String>> {
        let from = paths::normalize(from_path)?;
        let target = target.split('|').next().unwrap_or("");
        let target = target.split('#').next().unwrap_or("");
        self.with_index(|index| Ok(index.resolver()?.resolve(target, &from)))
    }

    /// Read only the link rows. Import undo also scans the current note
    /// bodies, so it need not build a second index when none is attached.
    pub(crate) fn indexed_link_sources(&self, key: &str) -> Result<Vec<String>> {
        let db = lock(&self.index.db);
        let Some(index) = db.as_ref() else {
            return Ok(Vec::new());
        };
        Ok(index
            .linkers(key)?
            .into_iter()
            .map(|(row, _)| row.path)
            .collect())
    }

    /// Places in other notes that link to (or embed) the item at `path`.
    pub fn backlinks(&self, path: &str) -> Result<Vec<LinkRef>> {
        let rel = paths::normalize(path)?;
        let key = link_key(&rel);
        self.with_index(|index| {
            let rows = index.links_to(std::slice::from_ref(&key))?;
            let resolver = index.resolver()?;
            let mut out: Vec<LinkRef> = Vec::new();
            let mut seen = HashSet::new();
            for (row, body, target, line) in rows {
                if row.path == rel
                    || seen.contains(&(row.path.clone(), line))
                    || resolver.resolve(&target, &row.path).as_deref() != Some(rel.as_str())
                {
                    continue;
                }
                seen.insert((row.path.clone(), line));
                let context = plain_line(body.lines().nth(line as usize).unwrap_or(""))
                    .trim()
                    .to_owned();
                out.push(LinkRef {
                    source_path: row.path,
                    source_title: row.name,
                    line,
                    context,
                });
            }
            Ok(out)
        })
    }

    /// Places where the note's name or one of its aliases appears as plain
    /// text, outside links, code and front matter, on word boundaries.
    /// Names shorter than three characters or made of digits are skipped.
    pub fn unlinked_mentions(&self, path: &str) -> Result<Vec<LinkRef>> {
        let rel = paths::normalize(path)?;
        let item = self.item(&rel)?;
        let mut names = vec![item.name.clone()];
        if item.kind == ItemKind::Note {
            let abs = paths::fs_path(self.root(), &rel);
            if let Ok(text) = fs::read_to_string(&abs) {
                names.extend(props::aliases(&text));
            }
        }
        let names: Vec<String> = names
            .into_iter()
            .map(|n| fold(n.trim()))
            .filter(|n| n.chars().count() >= 3 && !n.chars().all(|c| c.is_ascii_digit()))
            .collect();
        let mut candidates: BTreeMap<String, (String, String)> = BTreeMap::new();
        self.with_index(|index| {
            for name in &names {
                for (row, body) in index.notes_containing(name)? {
                    if row.path != rel {
                        candidates.insert(row.path.clone(), (row.name, body));
                    }
                }
            }
            Ok(())
        })?;
        let mut out = Vec::new();
        for (source, (title, body)) in candidates {
            for line in mention_lines(&body, &names) {
                let context = plain_line(body.lines().nth(line as usize).unwrap_or(""))
                    .trim()
                    .to_owned();
                out.push(LinkRef {
                    source_path: source.clone(),
                    source_title: title.clone(),
                    line,
                    context,
                });
            }
        }
        Ok(out)
    }

    /// All tags with the number of items that have them, parents included
    /// (`a` counts the items tagged `a/b`), sorted by name.
    pub fn tags(&self) -> Result<Vec<TagCount>> {
        let rows = self.with_index(|index| index.all_tags())?;
        let mut items: HashMap<String, HashSet<i64>> = HashMap::new();
        let mut spellings: HashMap<String, HashMap<String, u32>> = HashMap::new();
        for (key, display, item) in rows {
            let key_parts: Vec<&str> = key.split('/').collect();
            let display_parts: Vec<&str> = display.split('/').collect();
            for n in 1..=key_parts.len() {
                let k = key_parts[..n].join("/");
                let d = if display_parts.len() == key_parts.len() {
                    display_parts[..n].join("/")
                } else {
                    k.clone()
                };
                items.entry(k.clone()).or_default().insert(item);
                *spellings.entry(k).or_default().entry(d).or_default() += 1;
            }
        }
        let best = |key: &str| -> String {
            spellings
                .get(key)
                .and_then(|s| {
                    s.iter()
                        .max_by(|a, b| a.1.cmp(b.1).then_with(|| b.0.cmp(a.0)))
                        .map(|(d, _)| d.clone())
                })
                .unwrap_or_else(|| key.to_owned())
        };
        // A nested tag is shown under its parent's spelling, so the tree
        // the apps build from it is consistent.
        let mut keys: Vec<&String> = items.keys().collect();
        keys.sort_by_key(|k| k.matches('/').count());
        let mut shown: HashMap<String, String> = HashMap::new();
        for key in keys {
            let own = best(key);
            let last = own.rsplit('/').next().unwrap_or(&own).to_owned();
            let display = match key.rfind('/') {
                Some(i) => format!(
                    "{}/{last}",
                    shown.get(&key[..i]).cloned().unwrap_or_default()
                ),
                None => own,
            };
            shown.insert(key.clone(), display);
        }
        let mut out: Vec<TagCount> = items
            .iter()
            .map(|(key, set)| TagCount {
                tag: shown.get(key).cloned().unwrap_or_else(|| key.clone()),
                count: set.len() as u32,
            })
            .collect();
        out.sort_by(|a, b| natural_cmp(&a.tag, &b.tag));
        Ok(out)
    }

    /// Items tagged `tag` or a tag below it, by name.
    pub fn items_with_tag(&self, tag: &str) -> Result<Vec<LibraryItem>> {
        let key = tag_key(tag).trim_end_matches('/').to_owned();
        if key.is_empty() {
            return Ok(Vec::new());
        }
        let rows = self.with_index(|index| index.items_with_tag(&key))?;
        let mut items: Vec<LibraryItem> = rows.iter().map(|r| r.to_item()).collect();
        items.sort_by(|a, b| natural_cmp(&a.name, &b.name).then_with(|| a.path.cmp(&b.path)));
        Ok(items)
    }

    /// The reading view of a note's text (see [`markdown::html`]).
    /// `note_path` is the note's item path, for resolving its links.
    pub fn markdown_html(&self, text: &str, note_path: &str) -> Result<String> {
        self.markdown_html_themed(text, note_path, "")
    }

    /// [`Library::markdown_html`] for a diagram theme (`light`, `dark`,
    /// `contrast`; `""` for the `markdown.diagramTheme` setting). Formulas
    /// and diagrams come from the render cache (M6).
    pub fn markdown_html_themed(&self, text: &str, note_path: &str, theme: &str) -> Result<String> {
        let note_path = paths::normalize(note_path)?;
        let cached = |key: &str| self.render_cache_get(key);
        let theme = if theme.is_empty() {
            crate::templates::setting_str(self, "markdown.diagramTheme").unwrap_or_default()
        } else {
            theme.to_owned()
        };
        let rich = html::Rich::new(
            Some(&cached),
            self.katex_macros(),
            theme,
            self.custom_callouts(),
        );
        let root = self.root().to_path_buf();
        let read = |p: &str| -> Option<String> {
            match self.open_note_if_live(p) {
                Some(note) => Some(note.text()),
                None => fs::read_to_string(paths::fs_path(&root, p)).ok(),
            }
        };
        self.with_index(|index| {
            let ctx = html::HtmlContext {
                root: &root,
                resolver: index.resolver()?,
                read_note: &read,
            };
            Ok(html::to_html_with(text, &note_path, &ctx, &rich))
        })
    }
}

/// Lines of `body` where one of `names` (folded) appears as plain text.
fn mention_lines(body: &str, names: &[String]) -> Vec<u32> {
    let arena = Arena::new();
    let root = markdown::parse(&arena, body);
    let lines = Lines::new(body);
    let mut out = Vec::new();
    for node in root.descendants() {
        if !matches!(node.data().value, NodeValue::Text(_)) {
            continue;
        }
        let in_link = node.ancestors().skip(1).any(|a| {
            matches!(
                a.data().value,
                NodeValue::Link(_)
                    | NodeValue::Image(_)
                    | NodeValue::WikiLink(_)
                    | NodeValue::Code(_)
            )
        });
        if in_link {
            continue;
        }
        let range = lines.range(node.data().sourcepos);
        let slice = &body[range.clone()];
        let (folded, map) = fold_with_map(slice);
        for name in names {
            let mut from = 0;
            while let Some(i) = folded[from..].find(name.as_str()) {
                let s = from + i;
                let e = s + name.len();
                let os = range.start + map[s];
                let oe = range.start + map[e.min(map.len() - 1)];
                let before = body[..os].chars().next_back();
                let after = if e >= folded.len() {
                    body[range.end..].chars().next()
                } else {
                    body[oe..].chars().next()
                };
                let boundary = |c: Option<char>| c.is_none_or(|c| !c.is_alphanumeric());
                if boundary(before) && boundary(after) {
                    out.push(lines.line_of(os) as u32);
                }
                from = e.max(s + 1);
                while !folded.is_char_boundary(from) {
                    from += 1;
                }
            }
        }
    }
    out.sort();
    out.dedup();
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn snippets() {
        let body = "---\ntags: [x]\n---\n# Title\nThe café is open.\nNothing here.\n";
        let (s, line) = snippet(body, &["cafe".to_owned()]);
        assert_eq!(s, "The \u{2}café\u{3} is open.");
        assert_eq!(line, 4);
        let (s, line) = snippet(body, &[]);
        assert_eq!((s.as_str(), line), ("Title", 3));
        let (s, _) = snippet(
            "Read **the [[Cells|cell]] wall** today",
            &["cell".to_owned()],
        );
        assert_eq!(s, "Read the \u{2}cell\u{3} wall today");
        let long = format!("{} needle {}", "a".repeat(100), "b".repeat(300));
        let (s, _) = snippet(&long, &["needle".to_owned()]);
        assert!(s.starts_with('\u{2026}') && s.ends_with('\u{2026}'));
        assert!(s.contains("\u{2}needle\u{3}"));
        assert!(s.chars().count() <= SNIPPET_CHARS + 4);
    }

    #[test]
    fn fuzzy() {
        let q: Vec<char> = "biochap3".chars().collect();
        assert!(fuzzy_score(&q, "biology chapter 3").is_some());
        assert!(fuzzy_score(&q, "chemistry").is_none());
        let q: Vec<char> = "plan".chars().collect();
        assert!(fuzzy_score(&q, "plan").unwrap() > fuzzy_score(&q, "a plant list").unwrap());
    }

    #[test]
    fn mentions() {
        let body = "Cells are small.\n[[Cells]] and `Cells`\nMulticells no.\nAbout cells.\n";
        assert_eq!(mention_lines(body, &["cells".to_owned()]), [0, 3]);
    }
}
