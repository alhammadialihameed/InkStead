// SPDX-License-Identifier: GPL-3.0-or-later

//! Device-local history. Only generated ids, digests, counts and fixed codes
//! belong here. In particular a link target, error string or title can contain
//! arbitrary note text. The 200 examples returned by exchange are independent
//! of the journal. Keep the newest 100 settled runs plus unfinished work.

use crate::{Error, ItemKind, Library, Result, error::IoContext, ids::ItemId, paths, util::now_ms};
use rusqlite::params;
use serde::{Deserialize, Serialize};
use std::{cell::RefCell, collections::BTreeMap, fs, path::Path};
mod undo;
pub use undo::ImportUndo;

#[derive(Clone, Debug)]
pub struct ImportRun {
    pub id: String,
    pub source: String,
    pub started_ms: i64,
    pub ended_ms: Option<i64>,
    pub state: String,
    pub notes: u32,
    pub notebooks: u32,
    pub files: u32,
    pub issue_count: u32,
}

#[derive(Default, Clone, Debug, Serialize, Deserialize)]
pub struct ImportCounts {
    pub folders: u32,
    pub relinked: u32,
    pub unresolved_links: u32,
    pub pages: u32,
    pub strokes: u32,
    pub images: u32,
    pub texts: u32,
    pub issues: BTreeMap<String, u32>,
}

#[derive(Debug)]
pub struct ImportRunReport {
    pub run: ImportRun,
    pub counts: ImportCounts,
    /// Settled decisions so far, including after an interrupted undo.
    pub outcomes: BTreeMap<String, u32>,
}

struct Active {
    library: usize,
    id: String,
    counts: ImportCounts,
}
// The importers are synchronous. A backup calls the individual importers on
// the same thread. Neither a concurrent import nor a sync scan joins its run.
thread_local! { static ACTIVE:RefCell<Vec<Active>>=const{RefCell::new(Vec::new())}; }
struct Scope;
impl Drop for Scope {
    fn drop(&mut self) {
        ACTIVE.with_borrow_mut(|s| {
            s.pop();
        });
    }
}

pub(crate) fn issue(code: &str, count: u32) {
    ACTIVE.with_borrow_mut(|s| {
        if let Some(a) = s.last_mut() {
            *a.counts.issues.entry(code.into()).or_default() += count;
        }
    });
}
fn digest(b: &[u8]) -> String {
    blake3::hash(b).to_hex().to_string()
}
fn name_key(rel: &str) -> String {
    digest(rel.as_bytes())
}

fn version(path: &Path) -> Result<String> {
    let mut file = fs::File::open(path).at(path)?;
    let meta = file.metadata().at(path)?;
    if !meta.is_file() {
        return Err(Error::InvalidArgument("not a regular file".into()));
    }
    let key = file_identity(&meta);
    let mut hash = blake3::Hasher::new();
    std::io::copy(&mut file, &mut hash).at(path)?;
    Ok(format!("{key}:{}", hash.finalize().to_hex()))
}
fn file_identity(meta: &fs::Metadata) -> String {
    #[cfg(unix)]
    {
        use std::os::unix::fs::MetadataExt;
        format!("{}:{}", meta.dev(), meta.ino())
    }
    #[cfg(not(unix))]
    {
        let _ = meta;
        String::new()
    }
}
fn encode(counts: &ImportCounts) -> Result<String> {
    serde_json::to_string(counts).map_err(|e| Error::Index(e.to_string()))
}

impl Library {
    pub(crate) fn active_run(&self) -> Option<String> {
        ACTIVE.with_borrow(|s| {
            s.last()
                .filter(|a| a.library == std::ptr::from_ref(self) as usize)
                .map(|a| a.id.clone())
        })
    }
    pub(crate) fn track_import<T>(&self, source: &str, f: impl FnOnce() -> Result<T>) -> Result<T> {
        if self.active_run().is_some() {
            return f();
        }
        let id = ulid::Ulid::generate().to_string();
        self.cache.conn().execute(
            "INSERT INTO import_runs VALUES(?1,?2,?3,NULL,'running',?4)",
            params![id, source, now_ms(), encode(&ImportCounts::default())?],
        )?;
        ACTIVE.with_borrow_mut(|s| {
            s.push(Active {
                library: std::ptr::from_ref(self) as usize,
                id: id.clone(),
                counts: ImportCounts::default(),
            })
        });
        let scope = Scope;
        let outcome = f();
        let counts = ACTIVE.with_borrow(|s| encode(&s.last().unwrap().counts))?;
        drop(scope);
        let state = if outcome.is_ok() {
            "complete"
        } else {
            "interrupted"
        };
        let mut conn = self.cache.conn();
        let tx = conn.transaction()?;
        tx.execute(
            "UPDATE import_runs SET ended=?2,state=?3,report=?4 WHERE id=?1",
            params![id, now_ms(), state, counts],
        )?;
        tx.execute(
            "UPDATE import_files SET kind='unbound' WHERE run=?1 AND kind='staged'",
            [&id],
        )?;
        tx.execute_batch(
            "DELETE FROM import_runs WHERE id IN (
                SELECT id FROM import_runs WHERE state IN ('complete','interrupted','undone')
                ORDER BY started DESC,rowid DESC LIMIT -1 OFFSET 100
             );
             DELETE FROM import_files WHERE run NOT IN (SELECT id FROM import_runs);",
        )?;
        tx.commit()?;
        outcome
    }
    pub(crate) fn exchange_counts(&self, r: &crate::exchange::ImportReport) -> Result<()> {
        if let Some(run) = self.active_run() {
            let report = ACTIVE.with_borrow_mut(|s| {
                let c = &mut s.last_mut().unwrap().counts;
                c.folders = r.folders;
                c.relinked = r.relinked;
                c.unresolved_links = r.unresolved_links;
                encode(c)
            })?;
            self.cache.conn().execute(
                "UPDATE import_runs SET source=CASE WHEN source='backup' THEN source ELSE ?2 END,
                 report=?3 WHERE id=?1",
                params![run, format!("{:?}", r.source).to_lowercase(), report],
            )?;
        }
        Ok(())
    }
    pub(crate) fn notebook_counts(&self, r: &crate::import::NotebookImport) -> Result<()> {
        if let Some(run) = self.active_run() {
            for i in &r.issues {
                issue(&i.code, i.count)
            }
            let report = ACTIVE.with_borrow_mut(|s| {
                let c = &mut s.last_mut().unwrap().counts;
                c.pages += r.pages;
                c.strokes += r.strokes;
                c.images += r.images;
                c.texts += r.texts;
                encode(c)
            })?;
            self.cache.conn().execute(
                "UPDATE import_runs SET source=CASE WHEN source='notebook' THEN ?2 ELSE source END,
                 report=?3 WHERE id=?1",
                params![run, r.format, report],
            )?;
        }
        Ok(())
    }
    fn doc_version(&self, id: &ItemId, kind: ItemKind) -> Result<Option<String>> {
        if !kind.is_text_doc() {
            return Ok(None);
        }
        let doc = crate::doc::note::note_doc_id(id);
        let mut h = blake3::Hasher::new();
        for update in self.log().read_doc(&doc)? {
            h.update(blake3::hash(&update).as_bytes());
        }
        Ok(Some(h.finalize().to_hex().to_string()))
    }
    /// Journal a single output before registration can fail or be interrupted.
    /// The digest for a large binary was streamed outside the tree lock.
    pub(crate) fn stage_import_file(&self, rel: &str, path: &Path, hash: &[u8; 32]) -> Result<()> {
        let Some(run) = self.active_run() else {
            return Ok(());
        };
        let version = if crate::vault::is_encrypted_path(rel) {
            version(path)?
        } else {
            format!(
                "{}:{}",
                file_identity(&path.metadata().at(path)?),
                crate::util::hex(hash)
            )
        };
        self.cache.conn().execute(
            "INSERT OR IGNORE INTO import_files(run,name_hash,kind,version)
             VALUES(?1,?2,'staged',?3)",
            params![run, name_key(rel), version],
        )?;
        Ok(())
    }

    pub(crate) fn imported_file(&self, rel: &str, kind: ItemKind, id: &ItemId) -> Result<()> {
        let Some(run) = self.active_run() else {
            return Ok(());
        };
        let doc = self.doc_version(id, kind)?;
        self.cache.conn().execute(
            "UPDATE import_files SET item=?3,kind=?4,doc=?5
             WHERE run=?1 AND name_hash=?2 AND kind='staged'",
            params![run, name_key(rel), id.as_str(), kind.as_str(), doc],
        )?;
        Ok(())
    }

    pub(crate) fn imported_notebook(&self, rel: &str) -> Result<()> {
        let Some(run) = self.active_run() else {
            return Ok(());
        };
        let tree = self.tree();
        let id = tree.id_at(rel).map(ItemId::as_str);
        self.cache.conn().execute(
            "INSERT OR IGNORE INTO import_files(run,name_hash,item,kind,version) VALUES(?1,?2,?3,'notebook','')",
            params![run,name_key(rel),id])?;
        self.imported_bundle(&paths::fs_path(self.root(), rel), rel, "notebook_part")
    }
    pub(crate) fn imported_bundle(&self, dir: &Path, rel: &str, kind: &str) -> Result<()> {
        let Some(run) = self.active_run() else {
            return Ok(());
        };
        let mut rows = Vec::new();
        gather(dir, rel, &mut rows)?;
        let mut conn = self.cache.conn();
        let tx = conn.transaction()?;
        for (name, v) in rows {
            tx.execute(
                "INSERT OR IGNORE INTO import_files(run,name_hash,kind,version)
                 VALUES(?1,?2,?3,?4)",
                params![run, name_key(&name), kind, v],
            )?;
        }
        tx.commit()?;
        Ok(())
    }
    /// Reconciliation knows which ids are newly allocated. A reused id (e.g.
    /// a rename detected by the scanner) can never enter this manifest.
    /// This also runs at startup after a crash between publication and scan.
    pub(crate) fn bind_staged_imports(
        &self,
        ids: &std::collections::HashMap<String, ItemId>,
        entries: &[crate::manifest::Entry],
    ) -> Result<()> {
        if ids.is_empty() {
            return Ok(());
        }
        let pending = {
            let db = self.cache.conn();
            let mut query =
                db.prepare("SELECT name_hash,version,run FROM import_files WHERE kind='staged'")?;
            query
                .query_map([], |r| {
                    Ok((
                        r.get::<_, String>(0)?,
                        (r.get::<_, String>(1)?, r.get::<_, String>(2)?),
                    ))
                })?
                .collect::<rusqlite::Result<std::collections::HashMap<_, _>>>()?
        };
        if pending.is_empty() {
            return Ok(());
        }
        let kinds: std::collections::HashMap<_, _> =
            entries.iter().map(|e| (&e.id, e.kind)).collect();
        let mut rows = Vec::new();
        for (rel, id) in ids {
            let kind = kinds[id];
            if matches!(kind, ItemKind::Folder | ItemKind::Notebook) {
                continue;
            }
            let key = name_key(rel);
            let Some((expected, run)) = pending.get(&key) else {
                continue;
            };
            let path = paths::fs_path(self.root(), rel);
            if !path.is_file() {
                continue;
            }
            let Ok(v) = version(&path) else { continue };
            if &v != expected {
                continue;
            }
            let doc = self.doc_version(id, kind)?;
            rows.push((run, key, id, kind, doc));
        }
        let mut conn = self.cache.conn();
        let tx = conn.transaction()?;
        for (run, key, id, kind, doc) in rows {
            tx.execute(
                "UPDATE import_files SET item=?3,kind=?4,doc=?5
                WHERE run=?1 AND name_hash=?2 AND kind='staged'",
                params![run, key, id.as_str(), kind.as_str(), doc],
            )?;
        }
        tx.commit()?;
        Ok(())
    }
    pub fn list_import_runs(&self, offset: u32, limit: u32) -> Result<Vec<ImportRun>> {
        self.runs(None, offset, limit.min(100))
            .map(|rs| rs.into_iter().map(|r| r.run).collect())
    }
    pub fn import_run_report(&self, id: &str) -> Result<ImportRunReport> {
        let mut rows = self.runs(Some(id), 0, 1)?;
        let mut report = rows
            .pop()
            .ok_or_else(|| Error::NotFound("import run".into()))?;
        let db = self.cache.conn();
        let mut q = db.prepare(
            "SELECT result,count(*) FROM import_files
             WHERE run=?1 AND result IS NOT NULL AND result!='moving' GROUP BY result",
        )?;
        report.outcomes = q
            .query_map([id], |r| Ok((r.get(0)?, r.get(1)?)))?
            .collect::<rusqlite::Result<_>>()?;
        Ok(report)
    }
    fn runs(&self, id: Option<&str>, offset: u32, limit: u32) -> Result<Vec<ImportRunReport>> {
        let conn = self.cache.conn();
        let mut q = conn.prepare(
            "SELECT r.id,r.source,r.started,r.ended,r.state,r.report,
 count(CASE WHEN f.kind='note' THEN 1 END),count(CASE WHEN f.kind='notebook' THEN 1 END),
 count(CASE WHEN f.kind NOT IN ('note','notebook') THEN 1 END)
 FROM import_runs r LEFT JOIN import_files f ON r.id=f.run WHERE ?1 IS NULL OR r.id=?1
 GROUP BY r.rowid ORDER BY r.started DESC,r.rowid DESC LIMIT ?2 OFFSET ?3",
        )?;
        let mut rows = q.query(params![id, limit, offset])?;
        let mut out = Vec::new();
        while let Some(r) = rows.next()? {
            let counts: ImportCounts = serde_json::from_str(&r.get::<_, String>(5)?)
                .map_err(|e| Error::Index(e.to_string()))?;
            let run = ImportRun {
                id: r.get(0)?,
                source: r.get(1)?,
                started_ms: r.get(2)?,
                ended_ms: r.get(3)?,
                state: r.get(4)?,
                notes: r.get(6)?,
                notebooks: r.get(7)?,
                files: r.get(8)?,
                issue_count: counts.issues.values().sum(),
            };
            out.push(ImportRunReport {
                run,
                counts,
                outcomes: Default::default(),
            });
        }
        Ok(out)
    }
}

fn gather(dir: &Path, rel: &str, out: &mut Vec<(String, String)>) -> Result<()> {
    if dir.is_file() {
        out.push((rel.into(), version(dir)?));
        return Ok(());
    }
    for e in fs::read_dir(dir).at(dir)? {
        let e = e.at(dir)?;
        let ft = e.file_type().at(e.path())?;
        if ft.is_symlink() {
            continue;
        }
        if ft.is_file() || ft.is_dir() {
            gather(
                &e.path(),
                &paths::join(rel, &crate::text::nfc(&e.file_name().to_string_lossy())),
                out,
            )?
        }
    }
    Ok(())
}

impl Library {
    pub(crate) fn new_import_companions(&self, rel: &str) -> Vec<String> {
        [".md", ".ink"]
            .map(|s| format!("{rel}{s}"))
            .into_iter()
            .filter(|p| matches!(paths::fs_path(self.root(), p).try_exists(), Ok(false)))
            .collect()
    }
    pub(crate) fn record_import_companions(&self, names: Vec<String>) -> Result<()> {
        for name in names {
            let p = paths::fs_path(self.root(), &name);
            if p.exists() {
                self.imported_bundle(&p, &name, "companion")?
            }
        }
        Ok(())
    }
}
#[cfg(test)]
mod tests;
