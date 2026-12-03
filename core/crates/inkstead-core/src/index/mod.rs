// SPDX-License-Identifier: GPL-3.0-or-later

//! The search index (ORG-08): one SQLite database with FTS5 per library, in
//! app-private storage and never in the library folder. It is a cache: it
//! can always be rebuilt from the files.
//!
//! Text is folded in Rust before it reaches FTS5 (see
//! [`crate::text::fold`]): case, accents, Arabic harakat and letter
//! variants do not matter. The original note text is kept for snippets and
//! for unlinked mentions.
//!
//! Since M5 the index also holds what was recognized or spoken (AUD-14):
//! `chunks` has one row per page of handwriting, scanned page, PDF page or
//! transcript cue with its words and their places, `chunks_fts` searches
//! them by word (the engines' alternative readings in their own column)
//! and `chunks_tri` by trigram, for words inside longer words. See
//! [`sources`].

pub mod api;
pub mod everywhere;
pub mod query;
pub mod sources;

use std::collections::HashMap;
use std::path::Path;

use rusqlite::{Connection, OptionalExtension, params};

use crate::error::Result;
use crate::index::sources::HitSource;
use crate::markdown::{links, props, tag_key};
use crate::paths;
use crate::resolve::Resolver;
use crate::text::{fold, nfc};
use crate::tree::{ItemKind, LibraryItem};

/// Version of the schema below. A database with another version is
/// rebuilt (recents are kept).
pub const SCHEMA_VERSION: i64 = 2;
/// Name of the database file inside the cache folder.
pub const INDEX_FILE: &str = "index.sqlite";
/// Recents kept (ORG-13).
pub const MAX_RECENT: i64 = 200;

const SCHEMA: &str = "
CREATE TABLE items(
  id INTEGER PRIMARY KEY,
  path TEXT NOT NULL UNIQUE,
  path_key TEXT NOT NULL,
  parent_key TEXT NOT NULL,
  name TEXT NOT NULL,
  kind INTEGER NOT NULL,
  size INTEGER NOT NULL,
  mtime INTEGER NOT NULL,
  created INTEGER NOT NULL,
  notebook_id TEXT,
  body TEXT,
  sources TEXT NOT NULL DEFAULT '',
  pending INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX items_parent ON items(parent_key);
CREATE TABLE chunks(
  id INTEGER PRIMARY KEY,
  item INTEGER NOT NULL,
  source TEXT NOT NULL,
  page INTEGER,
  page_id TEXT,
  target TEXT,
  start_ms INTEGER,
  end_ms INTEGER,
  speaker TEXT,
  words TEXT NOT NULL
);
CREATE INDEX chunks_item ON chunks(item);
CREATE VIRTUAL TABLE chunks_fts USING fts5(
  text, alt,
  content='', contentless_delete=1,
  tokenize='unicode61 remove_diacritics 0',
  prefix='2 3'
);
CREATE VIRTUAL TABLE chunks_tri USING fts5(
  text,
  content='', contentless_delete=1,
  tokenize='trigram'
);
CREATE VIRTUAL TABLE fts USING fts5(
  title, body, tags,
  content='', contentless_delete=1,
  tokenize='unicode61 remove_diacritics 0',
  prefix='2 3'
);
CREATE TABLE tags(item INTEGER NOT NULL, tag TEXT NOT NULL, display TEXT NOT NULL,
  PRIMARY KEY(tag, item)) WITHOUT ROWID;
CREATE INDEX tags_item ON tags(item);
CREATE TABLE links(item INTEGER NOT NULL, target TEXT NOT NULL, target_key TEXT NOT NULL,
  line INTEGER NOT NULL, embed INTEGER NOT NULL);
CREATE INDEX links_key ON links(target_key);
CREATE INDEX links_item ON links(item);
";

fn kind_code(kind: ItemKind) -> i64 {
    match kind {
        ItemKind::Folder => 0,
        ItemKind::Notebook => 1,
        ItemKind::Note => 2,
        ItemKind::File => 3,
        // M6: text files list as files.
        ItemKind::Text => 3,
        ItemKind::InkBlock => 3,
    }
}

fn kind_from(code: i64) -> ItemKind {
    match code {
        1 => ItemKind::Notebook,
        2 => ItemKind::Note,
        3 => ItemKind::File,
        _ => ItemKind::Folder,
    }
}

/// The key links are looked up by: the last component of the target,
/// lowercase, without `.md`.
pub(crate) fn link_key(target: &str) -> String {
    let name = nfc(paths::name(target.trim().trim_end_matches('/'))).to_lowercase();
    name.strip_suffix(".md").map(str::to_owned).unwrap_or(name)
}

/// What the index stores about one item.
#[derive(Clone, Debug, Default)]
pub(crate) struct Content {
    pub name: String,
    pub notebook_id: Option<String>,
    pub created: i64,
    /// Name and aliases, for the title column.
    pub title: String,
    pub body: Option<String>,
    /// Tag key and spelling.
    pub tags: Vec<(String, String)>,
    /// Target, line, embed.
    pub links: Vec<(String, u32, bool)>,
    /// Recognized and spoken text (M5).
    pub sources: sources::Sources,
}

impl Content {
    /// A note's content from its text.
    pub fn note(name: &str, text: &str, created: i64) -> Content {
        let extracted = links::extract(text);
        let mut tags: Vec<(String, String)> = props::tags(text)
            .into_iter()
            .chain(extracted.tags.into_iter().map(|t| t.tag))
            .map(|t| (tag_key(&t), t))
            .filter(|(k, _)| !k.is_empty())
            .collect();
        tags.sort();
        tags.dedup_by(|a, b| a.0 == b.0);
        let mut title = name.to_owned();
        for alias in props::aliases(text) {
            title.push(' ');
            title.push_str(&alias);
        }
        Content {
            name: name.to_owned(),
            notebook_id: None,
            created,
            title,
            body: Some(text.to_owned()),
            tags,
            links: extracted
                .links
                .into_iter()
                .filter(|l| !l.target.trim().is_empty())
                .map(|l| (l.target, l.line, l.embed))
                .collect(),
            sources: sources::Sources::default(),
        }
    }
}

/// A row of `chunks` that matched, with its item.
#[derive(Clone, Debug)]
pub(crate) struct ChunkHit {
    pub row: Row,
    pub id: i64,
    pub source: HitSource,
    pub page: Option<u32>,
    pub page_id: Option<String>,
    pub target: Option<String>,
    pub start_ms: Option<i64>,
    pub end_ms: Option<i64>,
    pub speaker: Option<String>,
    pub words: Vec<sources::ChunkWord>,
    /// bm25, lower is better.
    pub rank: f64,
    /// Found by trigram: the words are inside longer words.
    pub partial: bool,
}

/// A row of `items`.
#[derive(Clone, Debug)]
pub(crate) struct Row {
    pub path: String,
    pub name: String,
    pub kind: ItemKind,
    pub size: u64,
    pub mtime: i64,
    pub created: i64,
    pub notebook_id: Option<String>,
}

impl Row {
    pub fn to_item(&self) -> LibraryItem {
        LibraryItem {
            path: self.path.clone(),
            name: self.name.clone(),
            kind: self.kind,
            parent: paths::parent(&self.path).to_owned(),
            modified_ms: self.mtime,
            created_ms: self.created,
            size: self.size,
            child_count: 0,
            notebook_id: self.notebook_id.clone(),
            encrypted: crate::vault::is_encrypted_path(&self.path),
            color: None,
            symbol: None,
            cover: None,
            pinned: false,
            locked: false,
            title_hidden: false,
        }
    }
}

impl Row {
    /// The row an item would have, for one not indexed yet.
    pub fn of(item: &LibraryItem) -> Row {
        Row {
            path: item.path.clone(),
            name: item.name.clone(),
            kind: item.kind,
            size: item.size,
            mtime: item.modified_ms,
            created: item.created_ms,
            notebook_id: item.notebook_id.clone(),
        }
    }
}

/// Whether SQLite showed that the file itself is damaged or isn't a
/// database: only then may the index files be replaced.
fn is_damaged(e: &rusqlite::Error) -> bool {
    matches!(
        e.sqlite_error_code(),
        Some(rusqlite::ErrorCode::DatabaseCorrupt | rusqlite::ErrorCode::NotADatabase)
    )
}

const ROW_COLUMNS: &str = "i.path, i.name, i.kind, i.size, i.mtime, i.created, i.notebook_id";

fn read_row(r: &rusqlite::Row<'_>) -> rusqlite::Result<Row> {
    Ok(Row {
        path: r.get(0)?,
        name: r.get(1)?,
        kind: kind_from(r.get(2)?),
        size: r.get::<_, i64>(3)?.max(0) as u64,
        mtime: r.get(4)?,
        created: r.get(5)?,
        notebook_id: r.get(6)?,
    })
}

/// One searchable name, for the quick switcher.
#[derive(Clone, Debug)]
pub(crate) struct NameEntry {
    pub row: Row,
    pub folded: String,
}

pub(crate) struct Index {
    conn: Connection,
    resolver: Option<Resolver>,
    names: Option<Vec<NameEntry>>,
}

impl Index {
    /// Opens or creates `<dir>/index.sqlite`. One built for another library
    /// or with another schema is rebuilt in place. The files are replaced
    /// only when SQLite shows they are damaged; when the file can't be
    /// opened for any other reason (busy, locked, no permission, disk
    /// full), the index lives in memory for this run and the files stay.
    pub fn open_file(dir: &Path, library_id: &str) -> Result<Index> {
        let path = dir.join(INDEX_FILE);
        match Self::open_path(&path, library_id) {
            Ok(index) => return Ok(index),
            Err(e) if is_damaged(&e) => {
                for suffix in ["", "-wal", "-shm"] {
                    let _ = std::fs::remove_file(format!("{}{suffix}", path.display()));
                }
                if let Ok(index) = Self::open_path(&path, library_id) {
                    return Ok(index);
                }
            }
            Err(_) => {}
        }
        Self::open_memory(library_id)
    }

    fn open_path(path: &Path, library_id: &str) -> rusqlite::Result<Index> {
        let conn = Connection::open(path)?;
        conn.pragma_update(None, "journal_mode", "WAL")?;
        conn.pragma_update(None, "synchronous", "NORMAL")?;
        Self::init(conn, library_id)
    }

    /// An index in memory, for when the app has not attached one.
    pub fn open_memory(library_id: &str) -> Result<Index> {
        Ok(Self::init(Connection::open_in_memory()?, library_id)?)
    }

    fn init(conn: Connection, library_id: &str) -> rusqlite::Result<Index> {
        conn.execute_batch(
            "CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
             CREATE TABLE IF NOT EXISTS recent(path TEXT PRIMARY KEY, opened INTEGER NOT NULL);",
        )?;
        let get = |key: &str| -> rusqlite::Result<Option<String>> {
            conn.query_row("SELECT value FROM meta WHERE key = ?1", [key], |r| r.get(0))
                .optional()
        };
        let version = get("schema")?;
        let library = get("library")?;
        let current = version.as_deref() == Some(&SCHEMA_VERSION.to_string())
            && library.as_deref() == Some(library_id);
        if !current {
            if library.as_deref().is_some_and(|l| l != library_id) {
                conn.execute("DELETE FROM recent", [])?;
            }
            conn.execute_batch(
                "DROP TABLE IF EXISTS items; DROP TABLE IF EXISTS fts;
                 DROP TABLE IF EXISTS tags; DROP TABLE IF EXISTS links;
                 DROP TABLE IF EXISTS chunks; DROP TABLE IF EXISTS chunks_fts;
                 DROP TABLE IF EXISTS chunks_tri;",
            )?;
            conn.execute_batch(SCHEMA)?;
            conn.execute(
                "INSERT OR REPLACE INTO meta(key, value) VALUES('schema', ?1), ('library', ?2)",
                params![SCHEMA_VERSION.to_string(), library_id],
            )?;
        }
        Ok(Index {
            conn,
            resolver: None,
            names: None,
        })
    }

    fn changed(&mut self) {
        self.resolver = None;
        self.names = None;
    }

    pub fn begin(&self) -> Result<()> {
        self.conn.execute_batch("BEGIN")?;
        Ok(())
    }

    pub fn commit(&self) -> Result<()> {
        self.conn.execute_batch("COMMIT")?;
        Ok(())
    }

    pub fn rollback(&self) {
        let _ = self.conn.execute_batch("ROLLBACK");
    }

    pub fn count(&self) -> Result<u32> {
        Ok(self
            .conn
            .query_row("SELECT count(*) FROM items", [], |r| r.get::<_, i64>(0))?
            .max(0) as u32)
    }

    /// Size, modification time and sources stamp (see
    /// [`sources::stamp`]) of every indexed item, by path.
    pub fn stored(&self) -> Result<HashMap<String, (u64, i64, String)>> {
        let mut stmt = self
            .conn
            .prepare("SELECT path, size, mtime, sources FROM items")?;
        let rows = stmt.query_map([], |r| {
            Ok((
                r.get::<_, String>(0)?,
                (
                    r.get::<_, i64>(1)?.max(0) as u64,
                    r.get::<_, i64>(2)?,
                    r.get::<_, String>(3)?,
                ),
            ))
        })?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    /// Notebook pages with ink still waiting for recognition.
    pub fn pending_pages(&self) -> Result<u32> {
        Ok(self
            .conn
            .query_row("SELECT COALESCE(SUM(pending), 0) FROM items", [], |r| {
                r.get::<_, i64>(0)
            })?
            .max(0) as u32)
    }

    /// Adds or replaces an item.
    pub fn upsert(
        &mut self,
        path: &str,
        kind: ItemKind,
        size: u64,
        mtime: i64,
        content: &Content,
    ) -> Result<()> {
        let parent_key = nfc(paths::parent(path)).to_lowercase();
        let id: i64 = self.conn.query_row(
            "INSERT INTO items(path, path_key, parent_key, name, kind, size, mtime, created, notebook_id, body,
               sources, pending)
             VALUES(?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12)
             ON CONFLICT(path) DO UPDATE SET path_key = excluded.path_key,
               parent_key = excluded.parent_key, name = excluded.name, kind = excluded.kind,
               size = excluded.size, mtime = excluded.mtime, created = excluded.created,
               notebook_id = excluded.notebook_id, body = excluded.body,
               sources = excluded.sources, pending = excluded.pending
             RETURNING id",
            params![
                path,
                nfc(path).to_lowercase(),
                parent_key,
                content.name,
                kind_code(kind),
                size as i64,
                mtime,
                content.created,
                content.notebook_id,
                content.body,
                content.sources.stamp,
                i64::from(content.sources.pending),
            ],
            |r| r.get(0),
        )?;
        self.clear_content(id)?;
        self.insert_chunks(id, &content.sources.chunks)?;
        let tags_text: Vec<String> = content.tags.iter().map(|(k, _)| fold(k)).collect();
        self.conn.execute(
            "INSERT INTO fts(rowid, title, body, tags) VALUES(?1, ?2, ?3, ?4)",
            params![
                id,
                fold(&content.title),
                content.body.as_deref().map(fold).unwrap_or_default(),
                tags_text.join(" ")
            ],
        )?;
        {
            let mut stmt = self
                .conn
                .prepare("INSERT OR IGNORE INTO tags(item, tag, display) VALUES(?1, ?2, ?3)")?;
            for (key, display) in &content.tags {
                stmt.execute(params![id, key, display])?;
            }
            let mut stmt = self.conn.prepare(
                "INSERT INTO links(item, target, target_key, line, embed) VALUES(?1, ?2, ?3, ?4, ?5)",
            )?;
            for (target, line, embed) in &content.links {
                stmt.execute(params![id, target, link_key(target), line, embed])?;
            }
        }
        self.changed();
        Ok(())
    }

    fn clear_content(&self, id: i64) -> Result<()> {
        self.conn
            .execute("DELETE FROM fts WHERE rowid = ?1", [id])?;
        self.conn
            .execute("DELETE FROM tags WHERE item = ?1", [id])?;
        self.conn
            .execute("DELETE FROM links WHERE item = ?1", [id])?;
        let chunk_ids: Vec<i64> = {
            let mut stmt = self.conn.prepare("SELECT id FROM chunks WHERE item = ?1")?;
            stmt.query_map([id], |r| r.get(0))?
                .collect::<rusqlite::Result<_>>()?
        };
        for c in chunk_ids {
            self.conn
                .execute("DELETE FROM chunks_fts WHERE rowid = ?1", [c])?;
            self.conn
                .execute("DELETE FROM chunks_tri WHERE rowid = ?1", [c])?;
        }
        self.conn
            .execute("DELETE FROM chunks WHERE item = ?1", [id])?;
        Ok(())
    }

    /// Stores an item's recognized and spoken text (M5).
    fn insert_chunks(&self, item: i64, chunks: &[sources::Chunk]) -> Result<()> {
        if chunks.is_empty() {
            return Ok(());
        }
        let mut stmt = self.conn.prepare(
            "INSERT INTO chunks(item, source, page, page_id, target, start_ms, end_ms, speaker, words)
             VALUES(?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9) RETURNING id",
        )?;
        let mut fts = self
            .conn
            .prepare("INSERT INTO chunks_fts(rowid, text, alt) VALUES(?1, ?2, ?3)")?;
        let mut tri = self
            .conn
            .prepare("INSERT INTO chunks_tri(rowid, text) VALUES(?1, ?2)")?;
        for c in chunks {
            let words = serde_json::to_string(&c.words).unwrap_or_else(|_| "[]".into());
            let id: i64 = stmt.query_row(
                params![
                    item,
                    c.source.as_str(),
                    c.page,
                    c.page_id,
                    c.target,
                    c.start_ms,
                    c.end_ms,
                    c.speaker,
                    words
                ],
                |r| r.get(0),
            )?;
            let text = fold(&c.text());
            let alt = fold(&c.alt());
            tri.execute(params![id, text])?;
            fts.execute(params![id, text, alt])?;
        }
        Ok(())
    }

    /// Removes the items at `path` and inside it.
    pub fn remove_within(&mut self, path: &str) -> Result<()> {
        let ids: Vec<i64> = {
            let mut stmt = self.conn.prepare(
                "SELECT id FROM items WHERE ?1 = '' OR path = ?1 OR (path >= ?1 || '/' AND path < ?1 || '0')",
            )?;
            stmt.query_map([path], |r| r.get(0))?
                .collect::<rusqlite::Result<_>>()?
        };
        for id in ids {
            self.clear_content(id)?;
            self.conn.execute("DELETE FROM items WHERE id = ?1", [id])?;
        }
        self.changed();
        Ok(())
    }

    /// Makes removed text unreadable in the database file, after a note
    /// was encrypted (SYN-23): FTS5 keeps removed words in its segments
    /// until they are merged, and SQLite keeps freed pages as they were.
    pub fn scrub(&mut self) -> Result<()> {
        self.conn.pragma_update(None, "secure_delete", "ON")?;
        for table in ["fts", "chunks_fts", "chunks_tri"] {
            self.conn.execute(
                &format!("INSERT INTO {table}({table}) VALUES('optimize')"),
                [],
            )?;
        }
        self.conn.execute_batch("VACUUM")?;
        self.conn
            .query_row("PRAGMA wal_checkpoint(TRUNCATE)", [], |_| Ok(()))?;
        Ok(())
    }

    /// Removes one item.
    pub fn remove(&mut self, path: &str) -> Result<()> {
        if let Some(id) = self
            .conn
            .query_row("SELECT id FROM items WHERE path = ?1", [path], |r| {
                r.get::<_, i64>(0)
            })
            .optional()?
        {
            self.clear_content(id)?;
            self.conn.execute("DELETE FROM items WHERE id = ?1", [id])?;
            self.changed();
        }
        Ok(())
    }

    /// All item paths, for link resolution.
    pub fn resolver(&mut self) -> Result<&Resolver> {
        if self.resolver.is_none() {
            let mut stmt = self.conn.prepare("SELECT path FROM items")?;
            let paths: Vec<String> = stmt
                .query_map([], |r| r.get(0))?
                .collect::<rusqlite::Result<_>>()?;
            self.resolver = Some(Resolver::new(paths));
        }
        Ok(self.resolver.get_or_insert_with(Resolver::default))
    }

    /// The index with its resolver, both to read.
    pub fn with_resolver(&mut self) -> Result<(&Index, &Resolver)> {
        self.resolver()?;
        let this: &Index = self;
        Ok((this, this.resolver.as_ref().expect("built above")))
    }

    pub fn names(&mut self) -> Result<&[NameEntry]> {
        if self.names.is_none() {
            let mut stmt = self
                .conn
                .prepare(&format!("SELECT {ROW_COLUMNS} FROM items i"))?;
            let rows: Vec<Row> = stmt
                .query_map([], read_row)?
                .collect::<rusqlite::Result<_>>()?;
            self.names = Some(
                rows.into_iter()
                    .map(|row| NameEntry {
                        folded: fold(&row.name),
                        row,
                    })
                    .collect(),
            );
        }
        Ok(self.names.as_deref().unwrap_or_default())
    }

    /// Runs a parsed query; returns rows with the note text (if any), best
    /// first.
    pub fn search(&self, q: &query::Query, limit: u32) -> Result<Vec<(Row, Option<String>)>> {
        Ok(self
            .search_ranked(q, None, None, limit)?
            .into_iter()
            .map(|(row, body, _)| (row, body))
            .collect())
    }

    /// The kind, tag and folder parts of a query as conditions on `items
    /// i`, and one item when `item` is given. Their arguments go to `args`.
    fn item_filters(
        q: &query::Query,
        item: Option<&str>,
        args: &mut Vec<rusqlite::types::Value>,
    ) -> Vec<String> {
        use rusqlite::types::Value;
        let mut filters: Vec<String> = Vec::new();
        if let Some(path) = item {
            args.push(Value::Text(path.to_owned()));
            filters.push(format!("i.path = ?{}", args.len()));
        }
        if !q.kinds.is_empty() {
            let codes: Vec<String> = q.kinds.iter().map(|k| kind_code(*k).to_string()).collect();
            filters.push(format!("i.kind IN ({})", codes.join(", ")));
        }
        for tag in &q.tags {
            let n = args.len();
            filters.push(format!(
                "i.id IN (SELECT item FROM tags WHERE tag = ?{} OR (tag >= ?{} AND tag < ?{}))",
                n + 1,
                n + 2,
                n + 3
            ));
            args.push(Value::Text(tag.clone()));
            args.push(Value::Text(format!("{tag}/")));
            args.push(Value::Text(format!("{tag}0")));
        }
        for p in &q.paths {
            let n = args.len();
            filters.push(format!(
                "(i.parent_key = ?{} OR (i.parent_key >= ?{} AND i.parent_key < ?{}))",
                n + 1,
                n + 2,
                n + 3
            ));
            args.push(Value::Text(p.clone()));
            args.push(Value::Text(format!("{p}/")));
            args.push(Value::Text(format!("{p}0")));
        }
        filters
    }

    /// [`Index::search`] with the bm25 rank of each row (lower is better;
    /// 0 without words), optionally with the words limited to one column
    /// (`title` or `body`) and the search to one item.
    pub fn search_ranked(
        &self,
        q: &query::Query,
        column: Option<&str>,
        item: Option<&str>,
        limit: u32,
    ) -> Result<Vec<(Row, Option<String>, f64)>> {
        use rusqlite::types::Value;
        if q.is_empty() {
            return Ok(Vec::new());
        }
        let mut args: Vec<Value> = Vec::new();
        let mut filters = Self::item_filters(q, item, &mut args);
        if let Some(excluded) = query::fts_excluded(q) {
            args.push(Value::Text(excluded));
            filters.push(format!(
                "i.id NOT IN (SELECT rowid FROM fts WHERE fts MATCH ?{})",
                args.len()
            ));
        }
        let matched = match column {
            Some(col) => query::fts_match_in(q, col),
            None => query::fts_match(q),
        };
        let sql = match matched {
            Some(m) => {
                args.push(Value::Text(m));
                let match_arg = args.len();
                args.push(Value::Integer(i64::from(limit)));
                let mut where_ = vec![format!("fts MATCH ?{match_arg}")];
                where_.extend(filters);
                format!(
                    "SELECT {ROW_COLUMNS}, i.body, bm25(fts, 10.0, 1.0, 6.0) FROM fts
                     JOIN items i ON i.id = fts.rowid
                     WHERE {} ORDER BY bm25(fts, 10.0, 1.0, 6.0), i.mtime DESC LIMIT ?{}",
                    where_.join(" AND "),
                    args.len()
                )
            }
            None => {
                args.push(Value::Integer(i64::from(limit)));
                let where_ = if filters.is_empty() {
                    "1".to_owned()
                } else {
                    filters.join(" AND ")
                };
                format!(
                    "SELECT {ROW_COLUMNS}, i.body, 0.0 FROM items i WHERE {where_}
                     ORDER BY i.mtime DESC LIMIT ?{}",
                    args.len()
                )
            }
        };
        let mut stmt = self.conn.prepare(&sql)?;
        let rows: rusqlite::Result<Vec<_>> = stmt
            .query_map(rusqlite::params_from_iter(args), |r| {
                Ok((
                    read_row(r)?,
                    r.get::<_, Option<String>>(7)?,
                    r.get::<_, f64>(8)?,
                ))
            })
            .and_then(|rows| rows.collect());
        match rows {
            Ok(rows) => Ok(rows),
            // A query FTS5 still cannot read finds nothing rather than failing.
            Err(rusqlite::Error::SqliteFailure(..)) => Ok(Vec::new()),
            Err(e) => Err(e.into()),
        }
    }

    /// Recognized and spoken text matching `q` (M5), from the given
    /// sources, best first: word matches, then trigram matches for words
    /// inside longer words (`partial`).
    pub fn search_chunks(
        &self,
        q: &query::Query,
        sources: &[HitSource],
        alternatives: bool,
        item: Option<&str>,
        limit: u32,
    ) -> Result<Vec<ChunkHit>> {
        if sources.is_empty() || limit == 0 {
            return Ok(Vec::new());
        }
        let Some(m) = query::chunk_match(q, alternatives) else {
            return Ok(Vec::new());
        };
        let mut out = self.chunk_query(q, sources, item, "chunks_fts", &m, limit)?;
        if let Some(t) = query::trigram_match(q) {
            let seen: std::collections::HashSet<i64> = out.iter().map(|h| h.id).collect();
            let more = self.chunk_query(q, sources, item, "chunks_tri", &t, limit)?;
            out.extend(more.into_iter().filter(|h| !seen.contains(&h.id)));
        }
        Ok(out)
    }

    fn chunk_query(
        &self,
        q: &query::Query,
        sources: &[HitSource],
        item: Option<&str>,
        table: &str,
        m: &str,
        limit: u32,
    ) -> Result<Vec<ChunkHit>> {
        use rusqlite::types::Value;
        let partial = table == "chunks_tri";
        let rank = if partial {
            "bm25(chunks_tri)"
        } else {
            "bm25(chunks_fts, 1.0, 0.35)"
        };
        let mut args: Vec<Value> = Vec::new();
        let mut filters = Self::item_filters(q, item, &mut args);
        let names: Vec<String> = sources
            .iter()
            .map(|s| format!("'{}'", s.as_str()))
            .collect();
        filters.push(format!("c.source IN ({})", names.join(", ")));
        if let Some(excluded) = query::chunk_excluded(q) {
            args.push(Value::Text(excluded));
            filters.push(format!(
                "c.id NOT IN (SELECT rowid FROM chunks_fts WHERE chunks_fts MATCH ?{})",
                args.len()
            ));
        }
        args.push(Value::Text(m.to_owned()));
        let match_arg = args.len();
        args.push(Value::Integer(i64::from(limit)));
        let sql = format!(
            "SELECT {ROW_COLUMNS}, c.id, c.source, c.page, c.page_id, c.target, c.start_ms,
               c.end_ms, c.speaker, c.words, {rank}
             FROM {table} JOIN chunks c ON c.id = {table}.rowid JOIN items i ON i.id = c.item
             WHERE {table} MATCH ?{match_arg} AND {}
             ORDER BY {rank}, i.mtime DESC LIMIT ?{}",
            filters.join(" AND "),
            args.len()
        );
        let mut stmt = self.conn.prepare(&sql)?;
        let rows: rusqlite::Result<Vec<ChunkHit>> = stmt
            .query_map(rusqlite::params_from_iter(args), |r| {
                let words: String = r.get(15)?;
                let source: String = r.get(8)?;
                Ok(ChunkHit {
                    row: read_row(r)?,
                    id: r.get(7)?,
                    source: HitSource::from_name(&source).unwrap_or(HitSource::Handwriting),
                    page: r.get::<_, Option<i64>>(9)?.map(|p| p.max(0) as u32),
                    page_id: r.get(10)?,
                    target: r.get(11)?,
                    start_ms: r.get(12)?,
                    end_ms: r.get(13)?,
                    speaker: r.get(14)?,
                    words: serde_json::from_str(&words).unwrap_or_default(),
                    rank: r.get(16)?,
                    partial,
                })
            })
            .and_then(|rows| rows.collect());
        match rows {
            Ok(rows) => Ok(rows),
            Err(rusqlite::Error::SqliteFailure(..)) => Ok(Vec::new()),
            Err(e) => Err(e.into()),
        }
    }

    /// Notes that contain the folded phrase `phrase` in their text.
    pub fn notes_containing(&self, phrase: &str) -> Result<Vec<(Row, String)>> {
        let m = format!("body : \"{}\"", phrase.replace('"', "\"\""));
        let mut stmt = self.conn.prepare(&format!(
            "SELECT {ROW_COLUMNS}, i.body FROM fts JOIN items i ON i.id = fts.rowid
             WHERE fts MATCH ?1 AND i.body IS NOT NULL"
        ))?;
        let rows = stmt.query_map([m], |r| Ok((read_row(r)?, r.get::<_, String>(7)?)))?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    /// Links whose target ends in one of `keys` (see [`link_key`]): the
    /// source row, its text, the target as written and the line.
    pub fn links_to(&self, keys: &[String]) -> Result<Vec<(Row, String, String, u32)>> {
        let mut out = Vec::new();
        let mut stmt = self.conn.prepare(&format!(
            "SELECT {ROW_COLUMNS}, i.body, l.target, l.line FROM links l JOIN items i ON i.id = l.item
             WHERE l.target_key = ?1 ORDER BY i.path, l.line"
        ))?;
        for key in keys {
            let rows = stmt.query_map([key], |r| {
                Ok((
                    read_row(r)?,
                    r.get::<_, Option<String>>(7)?.unwrap_or_default(),
                    r.get::<_, String>(8)?,
                    r.get::<_, i64>(9)?.max(0) as u32,
                ))
            })?;
            for row in rows {
                out.push(row?);
            }
        }
        Ok(out)
    }

    /// The row of the item at `path`, if it is indexed.
    pub fn row(&self, path: &str) -> Result<Option<Row>> {
        let mut stmt = self.conn.prepare(&format!(
            "SELECT {ROW_COLUMNS} FROM items i WHERE i.path = ?1"
        ))?;
        Ok(stmt.query_row([path], read_row).optional()?)
    }

    /// The links written in the item at `path`: target as written and
    /// whether it is an embed, in file order (local graph, M9).
    pub fn links_from(&self, path: &str) -> Result<Vec<(String, bool)>> {
        let mut stmt = self.conn.prepare(
            "SELECT l.target, l.embed FROM links l JOIN items i ON i.id = l.item
             WHERE i.path = ?1 ORDER BY l.line",
        )?;
        let rows = stmt.query_map([path], |r| Ok((r.get(0)?, r.get::<_, i64>(1)? != 0)))?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    /// The items with a link whose target ends in `key` (see [`link_key`]),
    /// with the target as written; without their text, unlike
    /// [`Index::links_to`].
    pub fn linkers(&self, key: &str) -> Result<Vec<(Row, String)>> {
        let mut stmt = self.conn.prepare(&format!(
            "SELECT {ROW_COLUMNS}, l.target FROM links l JOIN items i ON i.id = l.item
             WHERE l.target_key = ?1 ORDER BY i.path, l.line"
        ))?;
        let rows = stmt.query_map([key], |r| Ok((read_row(r)?, r.get::<_, String>(7)?)))?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    /// The tag spellings of the item at `path`.
    pub fn tags_of(&self, path: &str) -> Result<Vec<String>> {
        let mut stmt = self.conn.prepare(
            "SELECT t.display FROM tags t JOIN items i ON i.id = t.item WHERE i.path = ?1
             ORDER BY t.tag",
        )?;
        let rows = stmt.query_map([path], |r| r.get(0))?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    /// Every (tag key, spelling, item id).
    pub fn all_tags(&self) -> Result<Vec<(String, String, i64)>> {
        let mut stmt = self.conn.prepare("SELECT tag, display, item FROM tags")?;
        let rows = stmt.query_map([], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)))?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    pub fn items_with_tag(&self, tag: &str) -> Result<Vec<Row>> {
        let mut stmt = self.conn.prepare(&format!(
            "SELECT DISTINCT {ROW_COLUMNS} FROM tags t JOIN items i ON i.id = t.item
             WHERE t.tag = ?1 OR (t.tag >= ?2 AND t.tag < ?3)"
        ))?;
        let rows = stmt.query_map(params![tag, format!("{tag}/"), format!("{tag}0")], read_row)?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    pub fn mark_opened(&self, path: &str, at: i64) -> Result<()> {
        self.conn.execute(
            "INSERT OR REPLACE INTO recent(path, opened) VALUES(?1, ?2)",
            params![path, at],
        )?;
        self.conn.execute(
            "DELETE FROM recent WHERE path NOT IN
             (SELECT path FROM recent ORDER BY opened DESC LIMIT ?1)",
            [MAX_RECENT],
        )?;
        Ok(())
    }

    pub fn recent(&self) -> Result<Vec<(String, i64)>> {
        let mut stmt = self
            .conn
            .prepare("SELECT path, opened FROM recent ORDER BY opened DESC, path")?;
        let rows = stmt.query_map([], |r| Ok((r.get(0)?, r.get(1)?)))?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    pub fn remove_recent_within(&self, path: &str) -> Result<()> {
        self.conn.execute(
            "DELETE FROM recent WHERE path = ?1 OR (path >= ?1 || '/' AND path < ?1 || '0')",
            [path],
        )?;
        Ok(())
    }

    pub fn rename_recents(&self, from: &str, to: &str) -> Result<()> {
        let rows = self.recent()?;
        for (path, opened) in rows {
            if let Some(new) = paths::rebase(&path, from, to) {
                self.conn
                    .execute("DELETE FROM recent WHERE path = ?1", [&path])?;
                self.mark_opened(&new, opened)?;
            }
        }
        Ok(())
    }
}

#[cfg(test)]
mod open_tests {
    use super::*;

    #[cfg(unix)]
    #[test]
    fn open_error_keeps_files() {
        use std::os::unix::fs::PermissionsExt;
        let dir = tempfile::tempdir().unwrap();
        {
            let index = Index::open_file(dir.path(), "lib-a").unwrap();
            index.mark_opened("Note.md", 1).unwrap();
        }
        let path = dir.path().join(INDEX_FILE);
        let before = std::fs::read(&path).unwrap();
        std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o000)).unwrap();
        if std::fs::File::open(&path).is_ok() {
            eprintln!("SKIPPED (doesn't count): the file is still readable");
            return;
        }
        let index = Index::open_file(dir.path(), "lib-a").unwrap();
        assert_eq!(index.count().unwrap(), 0);
        drop(index);
        std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o600)).unwrap();
        assert_eq!(std::fs::read(&path).unwrap(), before);
    }

    #[test]
    fn damaged_file_is_rebuilt() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(INDEX_FILE);
        std::fs::write(&path, vec![b'x'; 4096]).unwrap();
        let index = Index::open_file(dir.path(), "lib-a").unwrap();
        index.mark_opened("Note.md", 1).unwrap();
        drop(index);
        assert!(
            std::fs::read(&path)
                .unwrap()
                .starts_with(b"SQLite format 3\0")
        );
    }

    #[cfg(unix)]
    #[test]
    fn other_library_is_rebuilt_in_place() {
        use std::os::unix::fs::MetadataExt;
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(INDEX_FILE);
        {
            let index = Index::open_file(dir.path(), "lib-a").unwrap();
            index.mark_opened("Note.md", 1).unwrap();
        }
        let ino = std::fs::metadata(&path).unwrap().ino();
        let index = Index::open_file(dir.path(), "lib-b").unwrap();
        assert!(index.recent().unwrap().is_empty());
        drop(index);
        assert_eq!(std::fs::metadata(&path).unwrap().ino(), ino);
    }
}
