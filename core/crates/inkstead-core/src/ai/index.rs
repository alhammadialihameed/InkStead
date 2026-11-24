// SPDX-License-Identifier: GPL-3.0-or-later

//! The passage index for questions (AUD-17): passages with their source in
//! `vectors.sqlite` in app-private storage, keywords through FTS5 (BM25)
//! and, with a local embedding model, vectors in `chunk_vec`. Like the
//! search index it is a cache: it is rebuilt from the files and never
//! synced.
//!
//! Vectors are compared in Rust rather than through `sqlite-vec`, so the
//! index needs no SQLite extension on any platform; the table keeps the
//! shape `chunk_vec(chunk_id, embedding)` the spec names.

use std::collections::{HashMap, HashSet};
use std::path::Path;

use rusqlite::{Connection, OptionalExtension, params};
use serde_json::{Value, json};

use super::chunk::{PASSAGE_TOKENS, Passage, passages};
use super::model::{AiError, Cancel, LanguageModel};
use super::sources::{Anchor, ItemRef, SourceKind, TextSource, gather};
use crate::library::Library;
use crate::paths;
use crate::text::fold;
use crate::tree::ItemKind;

pub const INDEX_FILE: &str = "vectors.sqlite";
const SCHEMA_VERSION: i64 = 1;
/// Reciprocal rank fusion constant.
const RRF_K: f64 = 60.0;
/// Vectors asked for per request.
const EMBED_BATCH: usize = 32;

const SCHEMA: &str = "
CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS items(path TEXT PRIMARY KEY, sig TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS chunks(
  id INTEGER PRIMARY KEY,
  chunk_id TEXT NOT NULL,
  path TEXT NOT NULL,
  ord INTEGER NOT NULL,
  kind TEXT NOT NULL,
  anchor TEXT NOT NULL,
  text TEXT NOT NULL,
  tokens INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS chunks_path ON chunks(path);
CREATE INDEX IF NOT EXISTS chunks_id ON chunks(chunk_id);
CREATE VIRTUAL TABLE IF NOT EXISTS chunk_fts USING fts5(
  body, content='', contentless_delete=1,
  tokenize='unicode61 remove_diacritics 0'
);
CREATE TABLE IF NOT EXISTS chunk_vec(
  chunk_id TEXT NOT NULL,
  model TEXT NOT NULL,
  embedding BLOB NOT NULL,
  PRIMARY KEY(chunk_id, model)
) WITHOUT ROWID;
";

pub(crate) fn anchor_json(a: &Anchor) -> Value {
    match a {
        Anchor::Line { line, heading } => json!({"line": line, "heading": heading}),
        Anchor::Page {
            page_id,
            index,
            bbox,
        } => json!({"pageId": page_id, "index": index, "bbox": bbox}),
        Anchor::DocPage { page, bbox } => json!({"page": page, "bbox": bbox}),
        Anchor::Time { recording, ms } => json!({"recording": recording, "ms": ms}),
        Anchor::Selection => json!({"selection": true}),
    }
}

fn bbox_of(v: &Value) -> Option<[f64; 4]> {
    let a = v.get("bbox")?.as_array()?;
    if a.len() != 4 {
        return None;
    }
    let mut out = [0.0; 4];
    for (o, x) in out.iter_mut().zip(a) {
        *o = x.as_f64()?;
    }
    Some(out)
}

pub(crate) fn anchor_from(v: &Value) -> Anchor {
    let u = |k: &str| {
        v.get(k)
            .and_then(Value::as_u64)
            .map_or(0, |n| u32::try_from(n).unwrap_or(u32::MAX))
    };
    if let Some(id) = v.get("pageId").and_then(Value::as_str) {
        Anchor::Page {
            page_id: id.to_owned(),
            index: u("index"),
            bbox: bbox_of(v),
        }
    } else if v.get("page").is_some() {
        Anchor::DocPage {
            page: u("page"),
            bbox: bbox_of(v),
        }
    } else if let Some(r) = v.get("recording").and_then(Value::as_str) {
        Anchor::Time {
            recording: r.to_owned(),
            ms: v.get("ms").and_then(Value::as_i64).unwrap_or(0),
        }
    } else if v.get("line").is_some() {
        Anchor::Line {
            line: u("line"),
            heading: v.get("heading").and_then(Value::as_str).map(str::to_owned),
        }
    } else {
        Anchor::Selection
    }
}

/// What a question may search.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Scope {
    /// One item.
    Item(String),
    /// A folder and everything in it.
    Folder(String),
    Library,
}

impl Scope {
    fn sql(&self) -> (String, String) {
        match self {
            Scope::Item(p) => (p.clone(), String::new()),
            Scope::Folder(f) if f.is_empty() => (String::new(), String::new()),
            Scope::Folder(f) => (String::new(), format!("{f}/")),
            Scope::Library => (String::new(), String::new()),
        }
    }

    pub(crate) fn contains(&self, path: &str) -> bool {
        match self {
            Scope::Item(p) => p == path,
            Scope::Folder(f) => f.is_empty() || path.starts_with(&format!("{f}/")),
            Scope::Library => true,
        }
    }
}

/// What the index did.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct IndexReport {
    /// Items read again.
    pub updated: u32,
    pub removed: u32,
    /// Passages in the index.
    pub chunks: u32,
    /// Passages with a vector of the current embedding model.
    pub vectors: u32,
}

pub struct ChunkIndex {
    conn: Connection,
}

/// Size and time of each file an item's text comes from, so changed items
/// are found without reading them.
fn signature(lib: &Library, item: &ItemRef) -> String {
    let abs = paths::fs_path(lib.root(), &item.path);
    let stat = |p: &Path| {
        std::fs::metadata(p)
            .map(|m| format!("{}:{}", m.len(), crate::util::mtime_ms(&m)))
            .unwrap_or_default()
    };
    match item.kind {
        ItemKind::Notebook => {
            let mut parts = vec![stat(&abs.join("book.json"))];
            if let Ok(entries) = std::fs::read_dir(&abs) {
                let mut names: Vec<_> = entries
                    .filter_map(|e| e.ok())
                    .filter(|e| e.file_name().to_string_lossy().ends_with(".text.json"))
                    .map(|e| format!("{}={}", e.file_name().to_string_lossy(), stat(&e.path())))
                    .collect();
                names.sort();
                parts.extend(names);
            }
            parts.join(";")
        }
        _ => {
            let ocr = crate::recognize::files::ocr_path(&abs);
            format!("{};{}", stat(&abs), stat(&ocr))
        }
    }
}

fn kind_of(item: &crate::tree::Scanned) -> bool {
    matches!(
        item.kind,
        ItemKind::Note | ItemKind::Text | ItemKind::Notebook | ItemKind::File
    )
}

/// The words of a question as an FTS5 query: each word quoted, any of
/// them matching.
pub(crate) fn fts_query(question: &str) -> Option<String> {
    let folded = fold(question);
    let words: Vec<String> = folded
        .split(|c: char| !c.is_alphanumeric())
        .filter(|w| w.chars().count() >= 2)
        .map(|w| format!("\"{w}\""))
        .collect();
    (!words.is_empty()).then(|| words.join(" OR "))
}

fn to_blob(v: &[f32]) -> Vec<u8> {
    v.iter().flat_map(|x| x.to_le_bytes()).collect()
}

fn from_blob(b: &[u8]) -> Vec<f32> {
    b.chunks_exact(4)
        .map(|c| f32::from_le_bytes([c[0], c[1], c[2], c[3]]))
        .collect()
}

fn cosine(a: &[f32], b: &[f32]) -> f64 {
    if a.len() != b.len() || a.is_empty() {
        return 0.0;
    }
    let (mut dot, mut na, mut nb) = (0.0f64, 0.0f64, 0.0f64);
    for (x, y) in a.iter().zip(b) {
        let (x, y) = (f64::from(*x), f64::from(*y));
        dot += x * y;
        na += x * x;
        nb += y * y;
    }
    if na == 0.0 || nb == 0.0 {
        0.0
    } else {
        dot / (na.sqrt() * nb.sqrt())
    }
}

fn idx_err(e: rusqlite::Error) -> AiError {
    AiError::Library(format!("question index: {e}"))
}

impl ChunkIndex {
    /// Opens `dir/vectors.sqlite`, or an index in memory without a folder.
    pub fn open(dir: Option<&Path>) -> Result<Self, AiError> {
        let conn = match dir {
            Some(d) => {
                std::fs::create_dir_all(d).map_err(|e| AiError::Library(e.to_string()))?;
                Connection::open(d.join(INDEX_FILE)).map_err(idx_err)?
            }
            None => Connection::open_in_memory().map_err(idx_err)?,
        };
        // Passages taken out (an item encrypted since it was read) are
        // overwritten on disk, not left in free pages.
        conn.execute_batch("PRAGMA secure_delete = ON;")
            .map_err(idx_err)?;
        let version: Option<i64> = conn
            .query_row("SELECT value FROM meta WHERE key = 'version'", [], |r| {
                r.get::<_, String>(0)
            })
            .optional()
            .ok()
            .flatten()
            .and_then(|s| s.parse().ok());
        if version.is_some_and(|v| v != SCHEMA_VERSION) {
            conn.execute_batch(
                "DROP TABLE IF EXISTS meta; DROP TABLE IF EXISTS items; DROP TABLE IF EXISTS chunks;
                 DROP TABLE IF EXISTS chunk_fts; DROP TABLE IF EXISTS chunk_vec;",
            )
            .map_err(idx_err)?;
        }
        conn.execute_batch(SCHEMA).map_err(idx_err)?;
        conn.execute(
            "INSERT OR REPLACE INTO meta(key, value) VALUES('version', ?1)",
            [SCHEMA_VERSION.to_string()],
        )
        .map_err(idx_err)?;
        Ok(ChunkIndex { conn })
    }

    fn remove_item(&self, path: &str) -> Result<(), AiError> {
        let ids: Vec<(i64, String)> = {
            let mut stmt = self
                .conn
                .prepare("SELECT id, chunk_id FROM chunks WHERE path = ?1")
                .map_err(idx_err)?;
            stmt.query_map([path], |r| Ok((r.get(0)?, r.get(1)?)))
                .map_err(idx_err)?
                .filter_map(|r| r.ok())
                .collect()
        };
        for (id, chunk_id) in ids {
            self.conn
                .execute("DELETE FROM chunk_fts WHERE rowid = ?1", [id])
                .map_err(idx_err)?;
            self.conn
                .execute("DELETE FROM chunk_vec WHERE chunk_id = ?1", [&chunk_id])
                .map_err(idx_err)?;
        }
        self.conn
            .execute("DELETE FROM chunks WHERE path = ?1", [path])
            .map_err(idx_err)?;
        self.conn
            .execute("DELETE FROM items WHERE path = ?1", [path])
            .map_err(idx_err)?;
        Ok(())
    }

    fn put_item(&self, path: &str, sig: &str, list: &[Passage]) -> Result<(), AiError> {
        self.remove_item(path)?;
        for (ord, p) in list.iter().enumerate() {
            self.conn
                .execute(
                    "INSERT INTO chunks(chunk_id, path, ord, kind, anchor, text, tokens)
                     VALUES(?1, ?2, ?3, ?4, ?5, ?6, ?7)",
                    params![
                        p.id,
                        path,
                        ord as i64,
                        p.kind.as_str(),
                        anchor_json(&p.anchor).to_string(),
                        p.text,
                        i64::from(p.tokens)
                    ],
                )
                .map_err(idx_err)?;
            let id = self.conn.last_insert_rowid();
            self.conn
                .execute(
                    "INSERT INTO chunk_fts(rowid, body) VALUES(?1, ?2)",
                    params![id, fold(&p.text)],
                )
                .map_err(idx_err)?;
        }
        self.conn
            .execute(
                "INSERT OR REPLACE INTO items(path, sig) VALUES(?1, ?2)",
                params![path, sig],
            )
            .map_err(idx_err)?;
        Ok(())
    }

    fn stored_sigs(&self) -> Result<HashMap<String, String>, AiError> {
        let mut stmt = self
            .conn
            .prepare("SELECT path, sig FROM items")
            .map_err(idx_err)?;
        let rows = stmt
            .query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?)))
            .map_err(idx_err)?
            .filter_map(|r| r.ok())
            .collect();
        Ok(rows)
    }

    /// Brings the passages of `scope` up to date: reads only items whose
    /// files changed and drops items that are gone.
    pub fn refresh(
        &mut self,
        lib: &Library,
        sources: &[std::sync::Arc<dyn TextSource>],
        scope: &Scope,
    ) -> Result<IndexReport, AiError> {
        let start = match scope {
            Scope::Item(p) => p.clone(),
            Scope::Folder(f) => f.clone(),
            Scope::Library => String::new(),
        };
        let items: Vec<ItemRef> = lib
            .walk(&start)?
            .into_iter()
            .filter(kind_of)
            // Encrypted notes, encrypted folders and locked notebooks never
            // go in: their text would sit here outside the encryption. One
            // indexed before it was encrypted is dropped below, as gone.
            .filter(|s| !lib.is_sealed(&s.path))
            .map(|s| ItemRef {
                path: s.path,
                kind: s.kind,
            })
            .collect();
        let stored = self.stored_sigs()?;
        let mut report = IndexReport::default();
        let seen: HashSet<&str> = items.iter().map(|i| i.path.as_str()).collect();
        let tx = self.conn.unchecked_transaction().map_err(idx_err)?;
        for item in &items {
            let sig = signature(lib, item);
            if stored.get(&item.path) == Some(&sig) {
                continue;
            }
            let segs = gather(lib, sources, item).unwrap_or_default();
            let list = passages(&item.path, &segs, PASSAGE_TOKENS);
            self.put_item(&item.path, &sig, &list)?;
            report.updated += 1;
        }
        for path in stored.keys() {
            if scope.contains(path) && !seen.contains(path.as_str()) {
                self.remove_item(path)?;
                report.removed += 1;
            }
        }
        tx.commit().map_err(idx_err)?;
        report.chunks = self.count("SELECT count(*) FROM chunks")?;
        Ok(report)
    }

    fn count(&self, sql: &str) -> Result<u32, AiError> {
        self.conn
            .query_row(sql, [], |r| r.get::<_, i64>(0))
            .map(|n| u32::try_from(n).unwrap_or(0))
            .map_err(idx_err)
    }

    /// Adds vectors from `embedder` for passages that have none for it.
    pub fn embed_missing(
        &mut self,
        embedder: &dyn LanguageModel,
        cancel: &Cancel,
        limit: usize,
    ) -> Result<u32, AiError> {
        let model = embedder.info().model;
        let todo: Vec<(String, String)> = {
            let mut stmt = self
                .conn
                .prepare(
                    "SELECT c.chunk_id, c.text FROM chunks c
                     WHERE NOT EXISTS (SELECT 1 FROM chunk_vec v WHERE v.chunk_id = c.chunk_id AND v.model = ?1)
                     GROUP BY c.chunk_id LIMIT ?2",
                )
                .map_err(idx_err)?;
            stmt.query_map(params![model, limit as i64], |r| Ok((r.get(0)?, r.get(1)?)))
                .map_err(idx_err)?
                .filter_map(|r| r.ok())
                .collect()
        };
        let mut done = 0;
        for batch in todo.chunks(EMBED_BATCH) {
            if cancel.is_cancelled() {
                break;
            }
            let texts: Vec<String> = batch.iter().map(|(_, t)| t.clone()).collect();
            let vectors = embedder.embed(&texts, cancel)?;
            for ((id, _), v) in batch.iter().zip(vectors) {
                self.conn
                    .execute(
                        "INSERT OR REPLACE INTO chunk_vec(chunk_id, model, embedding) VALUES(?1, ?2, ?3)",
                        params![id, model, to_blob(&v)],
                    )
                    .map_err(idx_err)?;
                done += 1;
            }
        }
        Ok(done)
    }

    /// Passages with a vector of `model`.
    pub fn vector_count(&self, model: &str) -> Result<u32, AiError> {
        self.conn
            .query_row(
                "SELECT count(*) FROM chunk_vec WHERE model = ?1",
                [model],
                |r| r.get::<_, i64>(0),
            )
            .map(|n| u32::try_from(n).unwrap_or(0))
            .map_err(idx_err)
    }

    fn passage(&self, id: i64) -> Result<Option<Passage>, AiError> {
        self.conn
            .query_row(
                "SELECT chunk_id, path, kind, anchor, text, tokens FROM chunks WHERE id = ?1",
                [id],
                |r| {
                    Ok((
                        r.get::<_, String>(0)?,
                        r.get::<_, String>(1)?,
                        r.get::<_, String>(2)?,
                        r.get::<_, String>(3)?,
                        r.get::<_, String>(4)?,
                        r.get::<_, i64>(5)?,
                    ))
                },
            )
            .optional()
            .map_err(idx_err)
            .map(|row| {
                row.map(|(cid, path, kind, anchor, text, tokens)| Passage {
                    id: cid,
                    path,
                    kind: SourceKind::parse(&kind).unwrap_or(SourceKind::Note),
                    anchor: serde_json::from_str::<Value>(&anchor)
                        .map(|v| anchor_from(&v))
                        .unwrap_or(Anchor::Selection),
                    text,
                    tokens: u32::try_from(tokens).unwrap_or(0),
                })
            })
    }

    /// Every passage of one item, in order.
    pub fn item_passages(&self, path: &str) -> Result<Vec<Passage>, AiError> {
        let ids: Vec<i64> = {
            let mut stmt = self
                .conn
                .prepare("SELECT id FROM chunks WHERE path = ?1 ORDER BY ord")
                .map_err(idx_err)?;
            stmt.query_map([path], |r| r.get(0))
                .map_err(idx_err)?
                .filter_map(|r| r.ok())
                .collect()
        };
        let mut out = Vec::new();
        for id in ids {
            if let Some(p) = self.passage(id)? {
                out.push(p);
            }
        }
        Ok(out)
    }

    fn keyword_ranks(&self, query: &str, scope: &Scope, limit: usize) -> Result<Vec<i64>, AiError> {
        let Some(q) = fts_query(query) else {
            return Ok(Vec::new());
        };
        let (exact, prefix) = scope.sql();
        let mut stmt = self
            .conn
            .prepare(
                "SELECT c.id FROM chunk_fts f JOIN chunks c ON c.id = f.rowid
                 WHERE chunk_fts MATCH ?1
                   AND (?2 = '' OR c.path = ?2)
                   AND (?3 = '' OR substr(c.path, 1, length(?3)) = ?3)
                 ORDER BY bm25(chunk_fts) LIMIT ?4",
            )
            .map_err(idx_err)?;
        let rows = stmt
            .query_map(params![q, exact, prefix, limit as i64], |r| r.get(0))
            .map_err(idx_err)?
            .filter_map(|r| r.ok())
            .collect();
        Ok(rows)
    }

    fn vector_ranks(
        &self,
        query: &[f32],
        model: &str,
        scope: &Scope,
        limit: usize,
    ) -> Result<Vec<i64>, AiError> {
        let (exact, prefix) = scope.sql();
        let mut stmt = self
            .conn
            .prepare(
                "SELECT c.id, v.embedding FROM chunk_vec v JOIN chunks c ON c.chunk_id = v.chunk_id
                 WHERE v.model = ?1
                   AND (?2 = '' OR c.path = ?2)
                   AND (?3 = '' OR substr(c.path, 1, length(?3)) = ?3)",
            )
            .map_err(idx_err)?;
        let mut scored: Vec<(i64, f64)> = stmt
            .query_map(params![model, exact, prefix], |r| {
                Ok((r.get::<_, i64>(0)?, r.get::<_, Vec<u8>>(1)?))
            })
            .map_err(idx_err)?
            .filter_map(|r| r.ok())
            .map(|(id, blob)| (id, cosine(query, &from_blob(&blob))))
            .collect();
        scored.sort_by(|a, b| b.1.total_cmp(&a.1));
        Ok(scored.into_iter().take(limit).map(|(id, _)| id).collect())
    }

    /// The best `limit` passages for `question` in `scope`: keywords and,
    /// with a query vector, vectors, merged by reciprocal rank fusion.
    /// `allow` filters items (privacy rules) before ranking.
    pub fn retrieve(
        &self,
        question: &str,
        query_vector: Option<(&[f32], &str)>,
        scope: &Scope,
        limit: usize,
        allow: &dyn Fn(&str) -> bool,
    ) -> Result<Vec<Passage>, AiError> {
        let wide = limit * 4 + 16;
        let mut lists = vec![self.keyword_ranks(question, scope, wide)?];
        if let Some((v, model)) = query_vector {
            lists.push(self.vector_ranks(v, model, scope, wide)?);
        }
        let mut score: HashMap<i64, f64> = HashMap::new();
        for list in &lists {
            for (rank, id) in list.iter().enumerate() {
                *score.entry(*id).or_default() += 1.0 / (RRF_K + rank as f64 + 1.0);
            }
        }
        let mut ranked: Vec<(i64, f64)> = score.into_iter().collect();
        ranked.sort_by(|a, b| b.1.total_cmp(&a.1).then(a.0.cmp(&b.0)));
        let mut out = Vec::new();
        let mut seen = HashSet::new();
        for (id, _) in ranked {
            if out.len() >= limit {
                break;
            }
            if let Some(p) = self.passage(id)?
                && allow(&p.path)
                && seen.insert(p.id.clone())
            {
                out.push(p);
            }
        }
        Ok(out)
    }
}
