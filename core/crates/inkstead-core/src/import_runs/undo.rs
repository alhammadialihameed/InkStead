// SPDX-License-Identifier: GPL-3.0-or-later

use super::references::References;
use super::*;
use crate::cache::ItemRecord;
use crate::library::ChangeKind;
use std::collections::HashSet;

#[derive(Default, Debug, PartialEq, Eq)]
pub struct ImportUndo {
    /// Eligible in a preview, actually moved in a completed undo.
    pub moved: u32,
    pub changed: u32,
    pub missing: u32,
    pub used: u32,
    pub uncertain: u32,
    /// An external edit raced the move and someone occupied the old name.
    pub changed_in_trash: u32,
    pub other_devices: bool,
}

struct File {
    run: String,
    key: String,
    id: Option<ItemId>,
    kind: Option<ItemKind>,
    version: String,
    doc: Option<String>,
    sv: Option<String>,
}
enum Decision {
    Move,
    Changed,
    Missing,
    Used,
    Uncertain,
    ChangedInTrash,
}
impl Decision {
    fn code(&self) -> &'static str {
        match self {
            Self::Move => "moved",
            Self::Changed => "changed",
            Self::Missing => "missing",
            Self::Used => "used",
            Self::Uncertain => "uncertain",
            Self::ChangedInTrash => "changed_in_trash",
        }
    }
}

// Unlike checking exists() and then calling rename(), this cannot replace
// someone else's file when a name is taken during rollback.
fn exclusive(from: &Path, to: &Path) -> std::io::Result<()> {
    #[cfg(any(target_os = "linux", target_os = "android", target_vendor = "apple"))]
    {
        use std::{ffi::CString, os::unix::ffi::OsStrExt};
        let a = CString::new(from.as_os_str().as_bytes())?;
        let b = CString::new(to.as_os_str().as_bytes())?;
        // SAFETY: both C strings live through the call. Relative paths, if any,
        // use the process working directory just as std::fs::rename does.
        #[cfg(any(target_os = "linux", target_os = "android"))]
        let rc = unsafe {
            libc::syscall(
                libc::SYS_renameat2,
                libc::AT_FDCWD,
                a.as_ptr(),
                libc::AT_FDCWD,
                b.as_ptr(),
                libc::RENAME_NOREPLACE,
            )
        };
        #[cfg(target_vendor = "apple")]
        let rc = unsafe { libc::renamex_np(a.as_ptr(), b.as_ptr(), libc::RENAME_EXCL) };
        if rc == 0 {
            Ok(())
        } else {
            Err(std::io::Error::last_os_error())
        }
    }
    #[cfg(not(any(target_os = "linux", target_os = "android", target_vendor = "apple")))]
    Err(std::io::ErrorKind::Unsupported.into())
}

#[cfg(test)]
type MoveHook = fn(&Path, &str);
#[cfg(test)]
thread_local! {pub(super) static HOOK:RefCell<Option<MoveHook>>=const{RefCell::new(None)};}
#[cfg(test)]
fn hook(p: &Path, stage: &str) {
    HOOK.with_borrow(|h| {
        if let Some(f) = h {
            f(p, stage)
        }
    })
}

impl Library {
    fn run_files(&self, run: Option<&str>, startup: bool) -> Result<Vec<File>> {
        let db = self.cache.conn();
        let mut q = db.prepare(if run.is_some() {
            "SELECT run,name_hash,item,kind,version,doc,sv FROM import_files
             WHERE run=?1 AND result IS NULL AND kind!='notebook_part'
             ORDER BY CASE WHEN kind='note' THEN 0 ELSE 1 END,rowid"
        } else {
            "SELECT run,name_hash,item,kind,version,doc,sv FROM import_files WHERE result='moving'"
        })?;
        let rows = q.query_map(rusqlite::params_from_iter(run), |r| {
            Ok(File {
                run: r.get(0)?,
                key: r.get(1)?,
                id: r
                    .get::<_, Option<String>>(2)?
                    .and_then(|v| ItemId::parse(&v).ok()),
                kind: ItemKind::parse(&r.get::<_, String>(3)?),
                version: r.get(4)?,
                doc: r.get(5)?,
                sv: r.get(6)?,
            })
        })?;
        let mut files = Vec::new();
        for row in rows {
            match row {
                Ok(f) => files.push(f),
                Err(_) if startup => continue,
                Err(e) => return Err(e.into()),
            }
        }
        Ok(files)
    }
    fn result_for(&self, f: &File, d: &Decision) -> Result<()> {
        self.cache.conn().execute(
            "UPDATE import_files SET result=?3,sv=NULL WHERE run=?1 AND name_hash=?2",
            params![f.run, f.key, d.code()],
        )?;
        Ok(())
    }
    /// Runs before startup reconciliation, so a crash after the rename cannot
    /// be mistaken for an external deletion. No filesystem entry is discarded.
    pub(crate) fn recover_imports(&self, startup: bool) -> Result<()> {
        if startup {
            let _ = self.cache.conn().execute(
                "UPDATE import_runs SET state='interrupted' WHERE state='running'",
                [],
            );
        }
        for f in self.run_files(None, startup)? {
            let settled = self.recover_move(&f);
            if !startup {
                settled?;
            }
        }
        Ok(())
    }

    fn recover_move(&self, f: &File) -> Result<()> {
        let id = f.id.as_ref().ok_or(Error::ImportUndoUnavailable)?;
        let tree = self.tree();
        let decision = if let Some(rel) = tree.path(id) {
            if name_key(rel) != f.key {
                return Err(Error::ImportUndoUnavailable);
            }
            let dst = self.trash_dir().join(id.as_str()).join(paths::name(rel));
            if dst.try_exists().at(&dst)? {
                self.settle_move(
                    f,
                    id,
                    rel,
                    &dst,
                    f.sv.as_deref().ok_or(Error::ImportUndoUnavailable)?,
                )?
            } else if paths::fs_path(self.root(), rel).try_exists().at(rel)? {
                Decision::Changed
            } else {
                // Both locations may be unavailable on this provider.
                return Err(Error::ImportUndoUnavailable);
            }
        } else if tree.trashed.contains(id) {
            self.mark_moved(id, f.kind.ok_or(Error::ImportUndoUnavailable)?)?;
            Decision::Move
        } else {
            return Err(Error::ImportUndoUnavailable);
        };
        self.result_for(f, &decision)
    }

    /// Keep a pending move out of external deletion and rename detection.
    /// Either identifier can be missing independently after an interruption.
    pub(crate) fn pending_import_items(&self, tree: &crate::manifest::Tree) -> HashSet<ItemId> {
        let mut ids = HashSet::new();
        let mut names = HashSet::new();
        {
            // Use the partial index, even for a large import history. A
            // malformed column must not hide another row's valid identity.
            let db = self.cache.conn();
            let Ok(mut q) =
                db.prepare("SELECT item,name_hash FROM import_files WHERE result='moving'")
            else {
                return ids;
            };
            let Ok(mut rows) = q.query([]) else {
                return ids;
            };
            while let Ok(Some(row)) = rows.next() {
                if let Ok(s) = row.get::<_, String>(0)
                    && let Ok(id) = ItemId::parse(&s)
                {
                    ids.insert(id);
                }
                if let Ok(key) = row.get::<_, String>(1) {
                    names.insert(key);
                }
            }
        }
        if names.is_empty() {
            return ids;
        }
        for (id, rel) in &tree.paths {
            if names.contains(&name_key(rel)) {
                ids.insert(id.clone());
            }
        }
        ids
    }

    pub fn preview_import_undo(&self, run: &str) -> Result<ImportUndo> {
        self.process_import(run, false)
    }
    pub fn undo_import(&self, run: &str) -> Result<ImportUndo> {
        self.process_import(run, true)
    }

    fn process_import(&self, run: &str, apply: bool) -> Result<ImportUndo> {
        let _guard = self.lock_tree();
        let status = self
            .encryption_status()
            .map_err(|_| Error::ImportUndoUnavailable)?;
        if self.my_role().is_some_and(|role| !role.can_write())
            || (!status.unlocked
                && (status.set_up
                    || !status.encrypted_notes.is_empty()
                    || !status.encrypted_notebooks.is_empty()))
            || !status.locked_notebooks.is_empty()
            || self.encrypted_folders_unknown()
        {
            return Err(Error::ImportUndoUnavailable);
        }
        self.recover_imports(false)?;
        let state = self.import_run_report(run)?.run.state;
        let mut out = ImportUndo {
            other_devices: self.cloud().is_some()
                || self.is_shared()
                || self.sync_status().state != crate::sync::SyncState::Off,
            ..Default::default()
        };
        if state == "undone" {
            return Ok(out);
        }
        if state == "running" {
            return Err(Error::ImportUndoUnavailable);
        }
        let files = self.run_files(Some(run), false)?;
        let keys: HashSet<_> = files.iter().map(|f| f.key.as_str()).collect();
        let mut references =
            References::read(self, &keys).map_err(|_| Error::ImportUndoUnavailable)?;
        if apply {
            self.cache
                .conn()
                .execute("UPDATE import_runs SET state='undoing' WHERE id=?1", [run])?;
        }
        for f in &files {
            let d = self.decide(f, &mut references, apply)?;
            if apply {
                self.result_for(f, &d)?
            }
            match d {
                Decision::Move => {
                    out.moved += 1;
                }
                Decision::Changed => out.changed += 1,
                Decision::Missing => out.missing += 1,
                Decision::Used => out.used += 1,
                Decision::Uncertain => out.uncertain += 1,
                Decision::ChangedInTrash => out.changed_in_trash += 1,
            }
        }
        if apply {
            self.cache
                .conn()
                .execute("UPDATE import_runs SET state='undone' WHERE id=?1", [run])?;
            self.notify(ChangeKind::Tree, None);
        }
        Ok(out)
    }

    fn decide(&self, f: &File, references: &mut References, apply: bool) -> Result<Decision> {
        let (Some(id), Some(kind)) = (&f.id, f.kind) else {
            return Ok(Decision::Uncertain);
        };
        let tree = self.tree();
        let Some(rel) = tree.path(id) else {
            return Ok(Decision::Missing);
        };
        let path = paths::fs_path(self.root(), rel);
        if name_key(rel) != f.key
            || tree.entry(id).is_none_or(|e| e.kind != kind)
            || self
                .cache
                .item(id.as_str())
                .is_none_or(|r| r.trashed || r.path != rel)
        {
            return Ok(Decision::Changed);
        }
        if !path.try_exists().at(&path)? {
            return Ok(Decision::Missing);
        }
        // A remote blob may be ahead of the readable file. Until its
        // origin can be proven, a matching disk hash alone is insufficient.
        if tree
            .entry(id)
            .is_none_or(|e| e.created_by != self.device_id().as_str() || e.blob.is_some())
        {
            return Ok(Decision::Uncertain);
        }
        if !matches!(
            kind,
            ItemKind::Note | ItemKind::File | ItemKind::Text | ItemKind::Notebook
        ) || crate::vault::is_encrypted_path(rel)
            || self.in_encrypted_folder(rel)
            || !cfg!(any(
                target_os = "linux",
                target_os = "android",
                target_vendor = "apple"
            ))
        {
            return Ok(Decision::Uncertain);
        }
        if kind == ItemKind::Notebook
            && (f.version.is_empty()
                || f.doc.is_none()
                || self.is_sealed(rel)
                || self.notebook_busy(id)?)
        {
            return Ok(Decision::Uncertain);
        }
        if !path.symlink_metadata().is_ok_and(|m| {
            if kind == ItemKind::Notebook {
                m.is_dir()
            } else {
                m.is_file()
            }
        }) || path.canonicalize().at(&path)?
            != self
                .root()
                .canonicalize()
                .at(self.root())?
                .join(path.strip_prefix(self.root()).unwrap())
        {
            return Ok(Decision::Uncertain);
        }
        if self
            .open_note_if_live(rel)
            .is_some_and(|n| n.has_unsaved_changes())
            || self.doc_version(id, kind)? != f.doc
            || self.output_version(id, kind, &path).ok().as_ref() != Some(&f.version)
        {
            return Ok(Decision::Changed);
        }
        if self.open_note_if_live(rel).is_some() {
            return Ok(Decision::Uncertain);
        }
        if matches!(kind, ItemKind::File | ItemKind::Text) {
            if [".ink", ".md", ".ocr.json", ".transcript.json", ".vtt"]
                .iter()
                .any(|s| paths::fs_path(self.root(), &format!("{rel}{s}")).exists())
            {
                return Ok(Decision::Uncertain);
            }
            match references.used(self, rel, apply) {
                Ok(true) => return Ok(Decision::Used),
                Err(_) => return Ok(Decision::Uncertain),
                Ok(false) => {}
            }
        }
        if self
            .trash_dir()
            .symlink_metadata()
            .is_ok_and(|m| m.is_symlink())
            || self.trash_dir().parent().is_some_and(|p| p.is_symlink())
        {
            return Ok(Decision::Uncertain);
        }
        let dir = self.trash_dir().join(id.as_str());
        if dir.exists() {
            return Ok(Decision::Uncertain);
        }
        if !apply {
            references.removed(rel);
            return Ok(Decision::Move);
        }
        let sv = self.trash_state_vectors(&tree, id)?;
        self.cache.conn().execute(
            "UPDATE import_files SET result='moving',sv=?3 WHERE run=?1 AND name_hash=?2",
            params![f.run, f.key, sv],
        )?;
        #[cfg(test)]
        hook(&path, "intent");
        self.write_trash_json(
            id.as_str(),
            paths::name(rel),
            kind,
            paths::parent(rel),
            now_ms(),
            self.device_id().as_str(),
        )?;
        fs::create_dir(&dir).at(&dir)?;
        let dest = dir.join(paths::name(rel));
        #[cfg(test)]
        hook(&path, "before");
        if let Err(e) = exclusive(&path, &dest) {
            // The destination may be on a provider without no-replace rename.
            // Never fall back to an overwriting move.
            return Ok(if e.kind() == std::io::ErrorKind::NotFound {
                Decision::Missing
            } else {
                Decision::Uncertain
            });
        }
        #[cfg(test)]
        hook(&path, "after");
        let decision = self.settle_move(f, id, rel, &dest, &sv)?;
        if matches!(decision, Decision::Move | Decision::ChangedInTrash) {
            references.removed(rel);
        }
        Ok(decision)
    }

    /// A writer already holding the file open may finish even after this
    /// second check. Its writes follow the inode to the trash. A new file
    /// created beside it is never overwritten by rollback.
    fn settle_move(
        &self,
        f: &File,
        id: &ItemId,
        rel: &str,
        dest: &Path,
        sv: &str,
    ) -> Result<Decision> {
        let kind = f.kind.ok_or(Error::ImportUndoUnavailable)?;
        let differs = match self.output_version(id, kind, dest) {
            Ok(v) => v != f.version,
            Err(e @ Error::Io { .. }) => return Err(e),
            Err(_) => true,
        };
        let changed = differs
            || (kind == ItemKind::Notebook && self.notebook_busy(id)?)
            || self.open_note_if_live(rel).is_some()
            || self.doc_version(id, kind)? != f.doc;
        if changed && exclusive(dest, &paths::fs_path(self.root(), rel)).is_ok() {
            return Ok(Decision::Changed);
        }
        if kind.is_text_doc() || kind == ItemKind::Notebook {
            self.cache.set(
                &format!("undo-restore:{id}"),
                format!("{}|{}", f.version, f.doc.as_deref().unwrap_or_default()).as_bytes(),
            )?;
        }
        self.commit_trash(id, sv, now_ms())?;
        self.mark_moved(id, kind)?;
        self.cache.remove_files_within(rel)?;
        self.remove_recents(rel);
        self.index_refresh(&[rel]);
        Ok(if changed {
            Decision::ChangedInTrash
        } else {
            Decision::Move
        })
    }
    fn mark_moved(&self, id: &ItemId, kind: ItemKind) -> Result<()> {
        self.cache.set_item(&ItemRecord {
            item: id.to_string(),
            path: id.to_string(),
            kind: kind.as_str().into(),
            trashed: true,
        })
    }
    pub(crate) fn restore_import_edit(&self, id: &ItemId, rel: &str, path: &Path) -> Result<bool> {
        let key = format!("undo-restore:{id}");
        let Some(expected) = self.cache.get_str(&key) else {
            return Ok(false);
        };
        let (original, doc) = expected
            .split_once('|')
            .ok_or(Error::ImportUndoUnavailable)?;
        let kind = self
            .tree()
            .entry(id)
            .ok_or(Error::ImportUndoUnavailable)?
            .kind;
        let changed = self
            .output_version(id, kind, path)
            .ok()
            .is_none_or(|v| v != original);
        // Keep the entire folder as moved, including late writes and
        // generated files. Only newer CRDT edits require regeneration.
        if kind == ItemKind::Notebook && self.doc_version(id, kind)?.as_deref() == Some(doc) {
            self.cache.remove(&key)?;
            return Ok(true);
        }
        if changed {
            // Keep a late external write separate if ORG-05 also restored
            // concurrent CRDT edits. A legacy trash entry restores as a new
            // item, so it cannot overwrite either document.
            if self.doc_version(id, kind)?.as_deref() != Some(doc) {
                let extra = format!("t-{}", ulid::Ulid::generate());
                let name = paths::name(rel);
                self.write_trash_json(
                    &extra,
                    name,
                    kind,
                    paths::parent(rel),
                    now_ms(),
                    self.device_id().as_str(),
                )?;
                let dir = self.trash_dir().join(extra);
                fs::create_dir(&dir).at(&dir)?;
                super::notebook::preserve(path, &dir.join(name))?;
                self.cache.remove(&key)?;
                return Ok(false);
            }
            self.adopt_note_file(id, rel, true)?;
        }
        self.cache.remove(&key)?;
        Ok(changed)
    }
}
