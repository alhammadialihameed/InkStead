// SPDX-License-Identifier: GPL-3.0-or-later

//! The library's side of per-file encryption: setting up, unlocking and
//! locking, and encrypting and decrypting notes and folders.

use std::collections::HashSet;
use std::fs;
use std::path::Path;

use age::secrecy::ExposeSecret;

use super::{
    AUTO_LOCK_CHOICES, DEFAULT_AUTO_LOCK, ENCRYPTED_EXT, IDENTITY_FILE, KEYS_DIR, MIN_STRENGTH,
    RECOVERY_FILE, SEALED_PREFIX, SETTING, Setting, is_encrypted_path, new_recovery_code,
    normalize_recovery_code, parse_identity, password_strength, unwrap, wrap,
};
use crate::crdt::log::MigrationCandidate;
use crate::crdt::log::Protection;
use crate::crdt::origin;
use crate::doc::note::note_doc_id;
use crate::doc::notebook::BOOK_FILE;
use crate::error::{Error, IoContext, Result};
use crate::ids::ItemId;
use crate::library::{ChangeKind, INKSTEAD_DIR, Library};
use crate::paths;
use crate::tree::{ItemKind, LibraryItem};
use crate::util::{now_ms, write_atomic};

/// Folder protection split between authoritative setting entries and
/// provisional entries kept while the setting is unreadable.
pub(crate) struct ProtectionFolders {
    /// Folders named by a readable setting.
    pub(crate) authoritative: Vec<String>,
    /// Known or inferred folders used only for non-ratcheting guards while
    /// the setting is unreadable.
    pub(crate) provisional: Vec<String>,
}

impl ProtectionFolders {
    pub(crate) fn all(&self) -> Vec<String> {
        let mut all = self.authoritative.clone();
        all.extend(self.provisional.iter().cloned());
        all
    }
}

/// What the apps show in the encryption settings and before opening an
/// encrypted note.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct EncryptionStatus {
    /// A password has been chosen for this library.
    pub set_up: bool,
    pub unlocked: bool,
    pub has_recovery_code: bool,
    /// 1, 5, 15 or 60, or 0 for "when you leave Inkstead".
    pub auto_lock_minutes: u32,
    /// Item paths of the encrypted notes.
    pub encrypted_notes: Vec<String>,
    /// Item paths of the encrypted folders.
    pub encrypted_folders: Vec<String>,
    /// Item paths of the encrypted notebooks.
    pub encrypted_notebooks: Vec<String>,
    /// M9: item paths of the locked notebooks (PAG-25), also listed in
    /// `encrypted_notebooks`.
    pub locked_notebooks: Vec<String>,
    /// M9: titles of locked notebooks show while they may not open
    /// ("Show titles of locked notebooks"); off by default.
    pub show_locked_titles: bool,
}

/// E5: this device's note that the migration of decryption marks (MUST 3) ran.
pub(super) const MARKS_MIGRATED: &str = "e5.marks_migrated";

/// E5: the documents whose plain snapshots a migration pass still has to write (should 4).
pub(super) const MIGRATION_SNAPSHOTS: &str = "e5.migration_snapshots";

/// The validated legacy files this library still needs for the next migration pass.
const MIGRATION_PENDING: &str = "e5.migration_pending";

/// E5: what the person reads when a note was just encrypted on another device and that hasn't fully arrived yet.
const TRY_LATER: &str = "This note was just encrypted on another device. Try again later.";

/// E5: this device's record of the sealings a decryption saw, until its mark is saved.
fn half_key(id: &ItemId) -> String {
    format!("e5.half.{}", id.as_str())
}

/// E5: what the person reads when a note is decrypted here but its mark couldn't be saved.
const MARK_NOT_SAVED: &str = "Decrypted here; other devices still see it encrypted. Try again.";

impl Library {
    /// The synced setting. `None` only when none is stored. A stored one that can't be read (damaged, another
    /// version, no recipient) is `EncryptionSettingUnreadable`: never "not set up" (EN-1), and never rewritten.
    pub(super) fn encryption_setting(&self) -> Result<Option<Setting>> {
        match self.setting(SETTING)? {
            None => Ok(None),
            Some(text) => Setting::parse(&text)
                .map(Some)
                .ok_or(Error::EncryptionSettingUnreadable),
        }
    }

    /// What an encrypted backup needs (`backup/`): the recipient to
    /// encrypt to and the identity wrapped with the password and, if there
    /// is one, with the recovery code. `None` while encryption is not set
    /// up. Needs no unlocking.
    // Classic age::x25519 keys are kept for existing library vault compatibility.
    #[allow(deprecated)]
    pub(crate) fn backup_keys(
        &self,
    ) -> Result<Option<(age::x25519::Recipient, String, Option<String>)>> {
        let Some(setting) = self.encryption_setting()? else {
            return Ok(None);
        };
        let recipient = setting
            .recipient
            .parse::<age::x25519::Recipient>()
            .map_err(|e| Error::Format {
                path: Default::default(),
                message: format!("encryption recipient: {e}"),
            })?;
        Ok(Some((recipient, setting.identity, setting.recovery)))
    }

    pub(super) fn save_encryption_setting(&self, setting: &Setting) -> Result<()> {
        self.set_setting(SETTING, &setting.to_json())?;
        self.log()
            .vault()
            .set_known_folders(Some(setting.folders.clone()));
        self.forget_tree();
        self.tree();
        self.write_key_files(setting)
    }

    /// Writes `.inkstead/keys/identity.age` and `recovery.age`, so the
    /// library folder alone is enough to open the notes with `age`.
    fn write_key_files(&self, setting: &Setting) -> Result<()> {
        let dir = self.root().join(INKSTEAD_DIR).join(KEYS_DIR);
        fs::create_dir_all(&dir).at(&dir)?;
        crate::util::write_if_changed(&dir.join(IDENTITY_FILE), setting.identity.as_bytes())?;
        let recovery = dir.join(RECOVERY_FILE);
        match &setting.recovery {
            Some(r) => {
                crate::util::write_if_changed(&recovery, r.as_bytes())?;
            }
            None => match fs::remove_file(&recovery) {
                Ok(()) => {}
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
                Err(e) => return Err(e).at(&recovery),
            },
        }
        Ok(())
    }

    /// Reads the synced setting into the vault: at open and when another
    /// device changed it.
    pub(crate) fn load_encryption(&self) -> Result<()> {
        let vault = self.log().vault();
        if let Some(bytes) = self.cache.get(MIGRATION_PENDING)
            && let Ok(pending) = serde_json::from_slice(&bytes)
        {
            self.log().set_migration_pending(pending);
        }
        let setting = match self.encryption_setting() {
            Ok(setting) => setting,
            Err(Error::EncryptionSettingUnreadable) => {
                // Keep the last readable setting in memory and refresh protection from the manifest.
                vault.mark_setting_unreadable();
                self.forget_tree();
                return self.load_notebook_membership();
            }
            Err(error) => return Err(error),
        };
        vault.set_known_folders(setting.as_ref().map(|setting| setting.folders.clone()));
        #[allow(deprecated)]
        let recipient = setting
            .as_ref()
            .and_then(|s| s.recipient.parse::<age::x25519::Recipient>().ok());
        vault.set_recipient(recipient);
        vault.set_notebooks(
            setting
                .as_ref()
                .map(|s| s.notebooks.iter().cloned().collect())
                .unwrap_or_default(),
        );
        vault.set_locked_books(
            setting
                .as_ref()
                .map(|s| s.locked.iter().cloned().collect())
                .unwrap_or_default(),
        );
        vault.set_show_locked_titles(setting.as_ref().is_some_and(|s| s.show_locked_titles));
        self.forget_tree();
        self.load_notebook_membership()?;
        if let Some(setting) = &setting {
            // Best effort: a read-only library folder still works.
            let _ = self.write_key_files(setting);
            let _ = self.sync_notebook_folders();
        }
        Ok(())
    }

    pub(crate) fn protected_folder_items(
        tree: &crate::manifest::Tree,
        folders: &[String],
    ) -> HashSet<ItemId> {
        folders
            .iter()
            .filter_map(|folder| ItemId::parse(folder).ok())
            .flat_map(|folder| tree.subtree(&folder))
            .collect()
    }

    pub(crate) fn in_protected_folder(
        id: &ItemId,
        entry: &crate::manifest::Entry,
        protected: &HashSet<ItemId>,
    ) -> bool {
        protected.contains(id)
            || entry
                .original_parent
                .as_ref()
                .is_some_and(|parent| protected.contains(parent))
    }

    /// Notes with an encrypted file or ancestor, including notes in the trash.
    pub(crate) fn sealed_items(
        tree: &crate::manifest::Tree,
        protected: &HashSet<ItemId>,
    ) -> HashSet<String> {
        tree.entries
            .iter()
            .filter(|(id, entry)| {
                entry.kind == ItemKind::Note
                    && (is_encrypted_path(tree.path(id).unwrap_or(&entry.name))
                        || Self::in_protected_folder(id, entry, protected))
            })
            .map(|(id, _)| id.to_string())
            .collect()
    }

    pub fn encryption_status(&self) -> Result<EncryptionStatus> {
        let setting = self.encryption_setting()?;
        let tree = self.tree();
        let mut notes: Vec<String> = tree
            .paths
            .values()
            .filter(|p| is_encrypted_path(p))
            .cloned()
            .collect();
        notes.sort();
        let mut folders: Vec<String> = setting
            .as_ref()
            .map(|s| {
                s.folders
                    .iter()
                    .filter_map(|id| ItemId::parse(id).ok())
                    .filter_map(|id| tree.path(&id).map(str::to_owned))
                    .collect()
            })
            .unwrap_or_default();
        folders.sort();
        let mut notebooks = self.encrypted_notebook_paths();
        notebooks.sort();
        let locked = self.locked_notebook_paths(false);
        Ok(EncryptionStatus {
            set_up: setting.is_some(),
            unlocked: self.encryption_unlocked(),
            has_recovery_code: setting.as_ref().is_some_and(|s| s.recovery.is_some()),
            auto_lock_minutes: setting
                .as_ref()
                .map_or(DEFAULT_AUTO_LOCK, |s| s.auto_lock_minutes),
            encrypted_notes: notes,
            encrypted_folders: folders,
            encrypted_notebooks: notebooks,
            locked_notebooks: locked,
            show_locked_titles: setting.as_ref().is_some_and(|s| s.show_locked_titles),
        })
    }

    /// Chooses the password for this library's encrypted notes and unlocks
    /// it. With `recovery_code` a recovery code is made too and returned;
    /// it is shown once. Refused when a password is set already, and with
    /// `WeakPassword` below "fair".
    pub fn set_up_encryption(&self, password: &str, recovery_code: bool) -> Result<Option<String>> {
        if self.encryption_setting()?.is_some() {
            return Err(Error::InvalidArgument(
                "encryption is set up already".into(),
            ));
        }
        if password_strength(password) < MIN_STRENGTH {
            return Err(Error::WeakPassword);
        }
        #[allow(deprecated)]
        let identity = age::x25519::Identity::generate();
        let code = recovery_code.then(new_recovery_code);
        let setting = Setting {
            v: 1,
            recipient: identity.to_public().to_string(),
            identity: wrap(&identity, password)?,
            recovery: match &code {
                Some(c) => Some(wrap(&identity, &normalize_recovery_code(c))?),
                None => None,
            },
            auto_lock_minutes: DEFAULT_AUTO_LOCK,
            folders: Vec::new(),
            notebooks: Vec::new(),
            locked: Vec::new(),
            show_locked_titles: false,
        };
        self.save_encryption_setting(&setting)?;
        self.log().vault().unlock(identity)?;
        self.notify_encryption();
        Ok(code)
    }

    pub(super) fn require_setting(&self) -> Result<Setting> {
        self.encryption_setting()?
            .ok_or_else(|| Error::InvalidArgument("encryption is not set up".into()))
    }

    /// Unlocks the encrypted notes with the password.
    pub fn unlock_encryption(&self, password: &str) -> Result<()> {
        let setting = self.require_setting()?;
        let identity = unwrap(&setting.identity, password)?;
        self.finish_unlock(identity)
    }

    /// Unlocks with the key the app kept in the system keystore (see
    /// [`Library::encryption_key`]).
    pub fn unlock_encryption_with_key(&self, key: &str) -> Result<()> {
        self.require_setting()?;
        let identity = parse_identity(key.as_bytes()).map_err(|_| Error::WrongPassword)?;
        self.finish_unlock(identity)
    }

    /// The library's key, for the app to keep behind biometrics. Only while
    /// unlocked.
    pub fn encryption_key(&self) -> Result<String> {
        Ok(self
            .log()
            .vault()
            .identity_text()?
            .expose_secret()
            .to_owned())
    }

    fn finish_unlock(&self, identity: age::x25519::Identity) -> Result<()> {
        let mut recovery = self.lock_recovery.lock().unwrap_or_else(|e| e.into_inner());
        let vault = self.log().vault();
        self.locking_notes
            .store(true, std::sync::atomic::Ordering::Release);
        if let Err(error) = vault.unlock(identity) {
            self.locking_notes
                .store(false, std::sync::atomic::Ordering::Release);
            return Err(error);
        }
        // A fresh handle must not race recovery or reconciliation. Hold the
        // transition through write_dirty, including its failure path.
        let result = self
            .replay_note_recovery(&mut recovery)
            .and_then(|_| self.after_unlock());
        if result.is_err() {
            self.lock_with_recovery(recovery)?;
            return result;
        }
        self.locking_notes
            .store(false, std::sync::atomic::Ordering::Release);
        drop(recovery);
        self.notify_encryption();
        Ok(())
    }

    fn note_recovery_dir(&self) -> std::path::PathBuf {
        self.data_dir()
            .unwrap_or_else(|| self.log().root().join(self.log().device().as_str()))
            .join("note-recovery")
    }

    /// Also callable while locked. No key is required to persist ciphertext.
    fn persist_note_recovery(&self, memory: &mut Vec<(String, Vec<u8>)>) -> Result<()> {
        let dir = self.note_recovery_dir();
        while let Some((doc, sealed)) = memory.last() {
            fs::create_dir_all(&dir).at(&dir)?;
            let file = dir.join(format!(
                "{}.{}.sealed",
                doc.trim_start_matches("md:"),
                ulid::Ulid::generate()
            ));
            crate::util::write_atomic_private(&file, sealed)?;
            memory.pop();
        }
        Ok(())
    }

    /// Replay Yrs updates, never replace the note with a stale text snapshot.
    /// A crash between append and removal is safe: updates are idempotent.
    fn replay_note_recovery(&self, memory: &mut Vec<(String, Vec<u8>)>) -> Result<()> {
        let dir = self.note_recovery_dir();
        let replay = |doc: &str, bytes: &[u8]| -> Result<()> {
            // Authenticate both the record and its destination before indexing it.
            self.log().vault().open_update(doc, bytes).map_err(|_| Error::Format {
                path: dir.clone(),
                message: "Damaged encrypted note recovery record. Keep it and restore a valid copy before unlocking.".into(),
            })?;
            // Reconcile against the pre-replay log. Otherwise an edit already
            // present in both the file and log can be imported a second time.
            if let Some(id) = doc
                .strip_prefix("md:")
                .and_then(|id| ItemId::parse(id).ok())
                && let Some(path) = self.tree().path(&id)
            {
                let report = self.check_content(&id, path, ItemKind::Note)?;
                self.after_reconcile(&report);
            }
            if !self
                .log()
                .sealed_records(doc)?
                .iter()
                .any(|existing| existing == bytes)
            {
                self.log().append_sealed(doc, bytes)?;
            }
            self.log().vault().mark_pending(doc);
            Ok(())
        };
        while let Some((doc, bytes)) = memory.last() {
            replay(doc, bytes)?;
            memory.pop();
        }
        let entries = match fs::read_dir(&dir) {
            Ok(entries) => entries,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(()),
            Err(e) => return Err(e).at(&dir),
        };
        for entry in entries {
            let path = entry.at(&dir)?.path();
            if path.extension().is_some_and(|ext| ext == "sealed") {
                let item = path
                    .file_stem()
                    .and_then(|stem| stem.to_str())
                    .and_then(|stem| stem.split_once('.'))
                    .and_then(|(id, _)| ItemId::parse(id).ok())
                    .ok_or_else(|| Error::Format {
                        path: path.clone(),
                        message: "Invalid note recovery id".into(),
                    })?;
                let bytes = fs::read(&path).at(&path)?;
                replay(&note_doc_id(&item), &bytes)?;
                fs::remove_file(&path).at(&path)?;
            }
        }
        Ok(())
    }

    /// Seals what this device still holds in the clear and writes the files
    /// of encrypted notes that changed while locked.
    fn after_unlock(&self) -> Result<()> {
        let _guard = self.lock_tree();
        let vault = self.log().vault();
        self.refresh_incoming_protection(&[])?;
        // E5: packs whose sources didn't reach the synced marks yet are recorded now (best effort).
        if super::marks::reconcile_packs(self.log()).is_err() {
            crate::crash::log_event("pack_sources.unrecorded", None);
        }
        // E5: before anything reseals, items decrypted before E5 get their marks once. Best effort: it never fails the
        // unlock, and a pass that didn't finish runs again at the next unlock (its flag is set only after a full pass).
        let pending = if self.migrate_decryption_marks().is_err() {
            crate::crash::log_event("marks_migration.failed", None);
            self.legacy_decryption_candidates().unwrap_or_default()
        } else {
            Vec::new()
        };
        self.set_migration_pending(pending);
        self.reprotect_migration_records()?;
        self.flush_classified_incoming()?;
        self.seal_strays_locked()?;
        self.write_dirty()?;
        self.sync_notebook_folders()?;
        // A note moved to `.md.age` by another device before this one had
        // the key may still be in the clear.
        for path in self.tree().paths.values() {
            if !is_encrypted_path(path) {
                continue;
            }
            let abs = paths::fs_path(self.root(), path);
            if let Ok(bytes) = fs::read(&abs)
                && !super::looks_like_age(&bytes)
            {
                let sealed = vault.encrypt_file(&bytes)?;
                write_atomic(&abs, &sealed)?;
                self.log().wrote_file(&abs, &sealed);
            }
        }
        Ok(())
    }

    /// Unlocks with the recovery code and sets a new password.
    pub fn recover_encryption(&self, code: &str, new_password: &str) -> Result<()> {
        let mut setting = self.require_setting()?;
        let recovery = setting.recovery.clone().ok_or(Error::WrongPassword)?;
        if password_strength(new_password) < MIN_STRENGTH {
            return Err(Error::WeakPassword);
        }
        let identity = unwrap(&recovery, &normalize_recovery_code(code))?;
        setting.identity = wrap(&identity, new_password)?;
        self.save_encryption_setting(&setting)?;
        self.finish_unlock(identity)
    }

    /// Changes the password. The notes are not encrypted again.
    pub fn change_encryption_password(&self, old: &str, new: &str) -> Result<()> {
        let mut setting = self.require_setting()?;
        let identity = unwrap(&setting.identity, old)?;
        if password_strength(new) < MIN_STRENGTH {
            return Err(Error::WeakPassword);
        }
        setting.identity = wrap(&identity, new)?;
        self.save_encryption_setting(&setting)?;
        self.finish_unlock(identity)
    }

    /// Makes a new recovery code, replacing any earlier one. Only while
    /// unlocked.
    pub fn new_encryption_recovery_code(&self) -> Result<String> {
        let mut setting = self.require_setting()?;
        let text = self.log().vault().identity_text()?;
        let identity = parse_identity(text.expose_secret().as_bytes())?;
        let code = new_recovery_code();
        setting.recovery = Some(wrap(&identity, &normalize_recovery_code(&code))?);
        self.save_encryption_setting(&setting)?;
        self.notify_encryption();
        Ok(code)
    }

    /// Removes the recovery code. Only while unlocked.
    pub fn remove_encryption_recovery_code(&self) -> Result<()> {
        let mut setting = self.require_setting()?;
        self.log().vault().identity_text()?;
        setting.recovery = None;
        self.save_encryption_setting(&setting)?;
        self.notify_encryption();
        Ok(())
    }

    /// Sets the auto-lock time: 1, 5, 15 or 60 minutes, or 0 for when the
    /// app goes to the background.
    pub fn set_encryption_auto_lock(&self, minutes: u32) -> Result<()> {
        if !AUTO_LOCK_CHOICES.contains(&minutes) {
            return Err(Error::InvalidArgument(format!(
                "auto-lock after {minutes} minutes is not offered"
            )));
        }
        let mut setting = self.require_setting()?;
        setting.auto_lock_minutes = minutes;
        self.save_encryption_setting(&setting)?;
        self.notify_encryption();
        Ok(())
    }

    /// Whether the library, Recent, search, tabs and the graph show the
    /// titles of locked notebooks that may not open now (PAG-25 "Show title
    /// in library"). Synced, so every device hides them alike.
    pub fn set_show_locked_titles(&self, show: bool) -> Result<()> {
        let mut setting = self.require_setting()?;
        setting.show_locked_titles = show;
        self.save_encryption_setting(&setting)?;
        self.log().vault().set_show_locked_titles(show);
        self.notify(ChangeKind::Tree, None);
        self.notify_encryption();
        Ok(())
    }

    /// Locks the encrypted notes: open ones are saved and closed, and the
    /// keys are dropped.
    pub fn lock_encryption(&self) -> Result<()> {
        self.lock_with_recovery(self.lock_recovery.lock().unwrap_or_else(|e| e.into_inner()))
    }

    fn lock_with_recovery(
        &self,
        mut recovery: std::sync::MutexGuard<'_, Vec<(String, Vec<u8>)>>,
    ) -> Result<()> {
        let vault = self.log().vault();
        if !vault.is_unlocked() {
            return self.persist_note_recovery(&mut recovery);
        }
        let mut result = Ok(());
        // A recording into an encrypted notebook is ended and kept first:
        // its audio waits in the app's private storage, which locking
        // clears.
        if self.recording_sealed()
            && let Err(e) = self.stop_recording()
        {
            result = Err(e);
        }
        self.locking_notes
            .store(true, std::sync::atomic::Ordering::Release);
        for (path, note) in self.open_notes() {
            if !matches!(
                self.log().protection(&note.doc_id(), true),
                Ok(Protection::Plain)
            ) {
                let doc = note.doc_id();
                if let Err(e) =
                    note.save_and_retire(&mut |sealed| recovery.push((doc.clone(), sealed)))
                {
                    vault.mark_pending(&doc);
                    result = Err(e);
                }
                self.forget_note(&path);
            }
        }
        for book in self.open_notebooks() {
            let book = book.lock().unwrap_or_else(|e| e.into_inner());
            let doc = crate::doc::notebook::book_doc_id(book.id());
            if !matches!(self.log().protection(&doc, true), Ok(Protection::Plain)) {
                if let Err(e) = book.save_open_editors().and_then(|_| book.save()) {
                    result = Err(e);
                }
                self.forget_notebook(book.id());
            }
        }
        let titles_hide = !vault.grants().is_empty() && !vault.shows_locked_titles();
        vault.lock();
        if let Err(e) = self.persist_note_recovery(&mut recovery) {
            result = Err(e);
        }
        self.locking_notes
            .store(false, std::sync::atomic::Ordering::Release);
        drop(recovery);
        if titles_hide {
            self.notify(ChangeKind::Tree, None);
        }
        self.notify_encryption();
        result
    }

    /// Locks when nothing encrypted was used for the auto-lock time, or,
    /// with auto-lock 0, when the app is in the background. The apps call it
    /// every 30 seconds and when they come back. True when it locked.
    pub fn lock_encryption_if_idle(&self, in_background: bool) -> Result<bool> {
        let vault = self.log().vault();
        if !vault.is_unlocked() {
            let mut recovery = self.lock_recovery.lock().unwrap_or_else(|e| e.into_inner());
            self.persist_note_recovery(&mut recovery)?;
            return Ok(false);
        }
        // EN-1: an unreadable setting still locks, after the default time.
        let minutes = match self.encryption_setting() {
            Ok(s) => s.map_or(DEFAULT_AUTO_LOCK, |s| s.auto_lock_minutes),
            Err(Error::EncryptionSettingUnreadable) => DEFAULT_AUTO_LOCK,
            Err(e) => return Err(e),
        };
        // A recording into an encrypted notebook (a lecture with the app in
        // the background) counts as use: auto-lock waits until it ends.
        let due = if self.recording_sealed() {
            false
        } else if minutes == 0 {
            in_background
        } else {
            vault.idle().as_secs() >= u64::from(minutes) * 60
        };
        if due {
            self.lock_encryption()?;
        } else {
            self.expire_notebook_grants(in_background, minutes)?;
        }
        Ok(due)
    }

    pub(super) fn notify_encryption(&self) {
        self.notify(ChangeKind::Settings, Some(SETTING.to_owned()));
    }

    /// Whether the encrypted notes are unlocked on this device now.
    pub fn encryption_unlocked(&self) -> bool {
        !self
            .locking_notes
            .load(std::sync::atomic::Ordering::Acquire)
            && self.log().vault().is_unlocked()
    }

    /// Whether `path` is sealed: an encrypted note, inside an encrypted
    /// folder or an encrypted notebook, or in a locked notebook (SYN-23,
    /// UI-26), or a path that can't be read as one. Its content never leaves the device and is
    /// never kept outside the encryption (the AI index, an external engine,
    /// a system assistant).
    /// Whether where the person is in `path` stays with this device: collaboration presence
    /// (the open item's cursor, pointer and live strokes, collaboration spec §7) is never sent
    /// from anything sealed. An encrypted notebook, or one inside an encrypted folder, counts:
    /// `is_encrypted` alone saw only encrypted notes and the encrypted folder itself.
    pub fn presence_is_private(&self, path: &str) -> bool {
        self.is_sealed(path)
    }

    /// Recompute on each listing. Manifest protection can precede the files,
    /// while legacy entries and deleted recordings may only have files.
    pub(crate) fn trash_locked(&self, id: &str, recording_book: Option<&str>) -> bool {
        let vault = self.log().vault();
        if vault.is_unlocked() {
            return false;
        }
        let tree = self.tree();
        let protected_book =
            |nb: &str| vault.is_sealed(&format!("book:{nb}")) || vault.is_locked_book(nb);
        if recording_book.is_some_and(protected_book) {
            return true;
        }
        if let Ok(item) = ItemId::parse(id) {
            let folders = vault.known_folders().unwrap_or_default();
            let protected = |key: &ItemId| {
                vault.is_sealed(&note_doc_id(key))
                    || folders.iter().any(|f| f == key.as_str())
                    || tree
                        .entry(key)
                        .and_then(|e| e.notebook.as_deref())
                        .is_some_and(protected_book)
            };
            if protected(&item)
                || (tree
                    .entry(&item)
                    .is_some_and(|e| e.kind == ItemKind::Folder)
                    && tree.subtree(&item).iter().any(protected))
            {
                return true;
            }
        }
        holds_sealed_files(&self.trash_dir().join(id))
    }

    /// Refuses to share `rel` when it is sealed or holds anything sealed: an encrypted note,
    /// notebook or folder, or a locked notebook. Their files would be copied into a library
    /// that has no key for them (or no lock).
    pub(crate) fn check_shareable(&self, rel: &str) -> Result<()> {
        let inside = |p: &String| p.as_str() == rel || p.starts_with(&format!("{rel}/"));
        if self.is_sealed(rel)
            || self.encrypted_notebook_paths().iter().any(inside)
            || self.locked_notebook_paths(false).iter().any(inside)
            || holds_sealed_files(&self.root().join(rel))
        {
            return Err(Error::InvalidArgument(
                "Encrypted notes can't be shared yet.".into(),
            ));
        }
        Ok(())
    }

    pub fn is_sealed(&self, path: &str) -> bool {
        let Ok(rel) = paths::normalize(path) else {
            return true;
        };
        let locked = self.locked_notebook_paths(false);
        let books = self.encrypted_notebook_paths();
        let mut at = rel.as_str();
        loop {
            if self.is_encrypted(at).unwrap_or(true)
                || locked.iter().any(|l| l == at)
                || books.iter().any(|b| b == at)
            {
                return true;
            }
            let parent = paths::parent(at);
            if parent.is_empty() || parent == at {
                return false;
            }
            at = parent;
        }
    }

    pub fn is_encrypted(&self, path: &str) -> Result<bool> {
        let rel = paths::normalize(path)?;
        if is_encrypted_path(&rel) {
            return Ok(true);
        }
        let ids = match self.encrypted_folder_ids() {
            Err(Error::EncryptionSettingUnreadable) if self.in_encrypted_folder(&rel) => {
                return Ok(true);
            }
            result => result?,
        };
        Ok(ids.iter().any(|id| {
            ItemId::parse(id)
                .ok()
                .and_then(|id| self.tree().path(&id).map(|p| p == rel))
                .unwrap_or(false)
        }))
    }

    /// The folder ids explicitly listed by the synced setting.
    fn encrypted_folder_ids(&self) -> Result<Vec<String>> {
        Ok(self
            .encryption_setting()?
            .map(|setting| setting.folders)
            .unwrap_or_default())
    }

    /// The item paths of the encrypted notebooks.
    pub(crate) fn encrypted_notebook_paths(&self) -> Vec<String> {
        let ids = self.log().vault().notebooks();
        if ids.is_empty() {
            return Vec::new();
        }
        let tree = self.tree();
        tree.paths
            .iter()
            .filter(|(item, _)| {
                tree.entry(item)
                    .and_then(|e| e.notebook.as_ref())
                    .is_some_and(|nb| ids.contains(nb))
            })
            .map(|(_, p)| p.clone())
            .collect()
    }

    /// EN-1: the setting can't be read and none was read before, so which folders are encrypted isn't known.
    pub(crate) fn encrypted_folders_unknown(&self) -> bool {
        self.log().vault().folders_unknown()
    }

    pub(crate) fn encryption_setting_unreadable(&self) -> bool {
        self.log().vault().is_setting_unreadable()
    }

    /// The explicitly configured folders. Inferred protection can prevent a plain write,
    /// but reconciling existing files uses the folders named by a readable setting.
    pub(crate) fn encrypted_folder_paths(&self) -> Vec<String> {
        let ids = match self.encrypted_folder_ids() {
            Err(Error::EncryptionSettingUnreadable) => {
                self.log().vault().known_folders().unwrap_or_default()
            }
            result => result.unwrap_or_default(),
        };
        let tree = self.tree();
        ids.iter()
            .filter_map(|id| ItemId::parse(id).ok())
            .filter_map(|id| tree.path(&id).map(str::to_owned))
            .filter(|p| !p.is_empty())
            .collect()
    }

    /// True when `rel` is inside a folder that requires encryption (or is one).
    pub(crate) fn in_encrypted_folder(&self, rel: &str) -> bool {
        self.tree();
        self.log()
            .vault()
            .in_encrypted_folder(&paths::fs_path(self.root(), rel))
    }

    /// An unreadable setting leaves the last known folders and folders with
    /// sealed descendants provisionally protected. Only a readable setting
    /// produces authoritative folder protection. The root cannot be encrypted.
    pub(crate) fn folders_for_protection(
        &self,
        tree: &crate::manifest::Tree,
    ) -> Result<ProtectionFolders> {
        match self.encrypted_folder_ids() {
            Ok(folders) => {
                return Ok(ProtectionFolders {
                    authoritative: folders,
                    provisional: Vec::new(),
                });
            }
            Err(Error::EncryptionSettingUnreadable) => {}
            Err(error) => return Err(error),
        }
        let mut folders: HashSet<_> = self
            .log()
            .vault()
            .known_folders()
            .unwrap_or_default()
            .into_iter()
            .collect();
        let mut candidates = Vec::new();
        for (id, path) in &tree.paths {
            let Some(folder) = path.split_once('/').and_then(|(name, _)| tree.id_at(name)) else {
                continue;
            };
            let Some(entry) = tree.entry(id) else {
                continue;
            };
            let (sealed_file, doc) = match entry.kind {
                ItemKind::Note => (is_encrypted_path(path), Some(note_doc_id(id))),
                ItemKind::Notebook => (
                    super::files::sealed_book_on_disk(&paths::fs_path(self.root(), path)),
                    entry.notebook.as_ref().map(|id| format!("book:{id}")),
                ),
                _ => continue,
            };
            if sealed_file {
                folders.insert(folder.to_string());
            } else if let Some(doc) = doc {
                candidates.push((folder, doc));
            }
        }
        if !candidates.is_empty() {
            let decisions = self
                .log()
                .recorded_protections(candidates.iter().map(|(_, doc)| doc.as_str()))
                .unwrap_or_else(|_| vec![Protection::Pending; candidates.len()]);
            folders.extend(
                candidates
                    .into_iter()
                    .zip(decisions)
                    .filter(|(_, protection)| *protection != Protection::Plain)
                    .map(|((folder, _), _)| folder.to_string()),
            );
        }
        Ok(ProtectionFolders {
            authoritative: Vec::new(),
            provisional: folders.into_iter().collect(),
        })
    }

    /// Encrypts a Markdown note, or every Markdown note in a folder (and
    /// notes created in it later). Needs the library to be unlocked.
    /// Returns the item as it is now.
    pub fn encrypt_item(&self, path: &str) -> Result<LibraryItem> {
        let item = self.encrypt_item_only(path)?;
        // A note's views (AUD-23) are encrypted with it.
        if item.kind == ItemKind::Note {
            self.views_follow(&item.path, true)?;
        }
        Ok(item)
    }

    /// The `.views` folder of a note, encrypted or decrypted with it.
    fn views_follow(&self, note: &str, encrypt: bool) -> Result<()> {
        let folder = crate::ai::views::views_folder(note);
        let Ok(views) = self.item(&folder) else {
            return Ok(());
        };
        if views.kind != ItemKind::Folder {
            return Ok(());
        }
        let encrypted = self.in_encrypted_folder(&folder);
        if encrypt && !encrypted {
            self.encrypt_item_only(&folder)?;
        } else if !encrypt && encrypted && !self.in_encrypted_folder(paths::parent(&folder)) {
            self.decrypt_item_only(&folder)?;
        }
        Ok(())
    }

    fn encrypt_item_only(&self, path: &str) -> Result<LibraryItem> {
        let rel = paths::normalize(path)?;
        self.require_setting()?;
        if !self.log().vault().is_unlocked() {
            return Err(Error::Locked);
        }
        let item = self.item(&rel)?;
        let _guard = self.lock_tree();
        self.log().refresh()?;
        let target = match item.kind {
            ItemKind::Note if is_encrypted_path(&rel) => rel,
            ItemKind::Note => self.encrypt_note_locked(&rel)?,
            ItemKind::Notebook => {
                let registered = item
                    .notebook_id
                    .as_deref()
                    .is_some_and(|id| self.log().vault().notebooks().contains(id));
                if !registered
                    || !item.encrypted
                    || super::files::plain_files_below(&paths::fs_path(self.root(), &rel))
                        .next()
                        .is_some()
                {
                    self.switch_notebook(&rel, true)?;
                }
                rel
            }
            ItemKind::Folder if !rel.is_empty() => {
                let id = self
                    .id_locked(&rel)
                    .ok_or_else(|| Error::NotFound(format!("folder {rel}")))?;
                let notes: Vec<String> = self
                    .tree()
                    .within(&rel)
                    .into_iter()
                    .filter(|(id, p)| {
                        p.ends_with(".md")
                            && self
                                .tree()
                                .entry(id)
                                .is_some_and(|e| e.kind == ItemKind::Note)
                    })
                    .map(|(_, p)| p.to_owned())
                    .collect();
                for note in notes {
                    self.encrypt_note_locked(&note)?;
                }
                for book in self.notebooks_within(&rel, false) {
                    self.switch_notebook(&book, true)?;
                }
                let mut setting = self.require_setting()?;
                if !setting.folders.contains(&id.to_string()) {
                    setting.folders.push(id.to_string());
                    self.save_encryption_setting(&setting)?;
                }
                rel
            }
            _ => {
                return Err(Error::InvalidArgument(format!(
                    "{rel} is not a Markdown note, a notebook or a folder"
                )));
            }
        };
        let resealed = self.reseal_log();
        self.index_scrub();
        self.cache.scrub()?;
        resealed?;
        self.notify(ChangeKind::Tree, None);
        self.notify_encryption();
        self.item(&target)
    }

    /// Removes the encryption from a note, or from a folder and every note
    /// in it. Needs the library to be unlocked.
    pub fn decrypt_item(&self, path: &str) -> Result<LibraryItem> {
        let item = self.decrypt_item_only(path)?;
        if item.kind == ItemKind::Note {
            self.views_follow(&item.path, false)?;
        }
        Ok(item)
    }

    fn decrypt_item_only(&self, path: &str) -> Result<LibraryItem> {
        let rel = paths::normalize(path)?;
        self.require_setting()?;
        if !self.log().vault().is_unlocked() {
            return Err(Error::Locked);
        }
        let item = self.item(&rel)?;
        // Inside a folder that stays encrypted nothing is decrypted on its
        // own: it would sit there in plain text. The folder goes first.
        if self
            .encrypted_folder_paths()
            .iter()
            .any(|f| *f != rel && paths::is_within(&rel, f))
        {
            return Err(Error::InvalidArgument(format!(
                "{rel} is in an encrypted folder; remove the folder's encryption first"
            )));
        }
        let _guard = self.lock_tree();
        self.log().refresh()?;
        let target = match item.kind {
            ItemKind::Note if is_encrypted_path(&rel) => self.decrypt_note_locked(&rel)?,
            ItemKind::Note => {
                // Already plain: a decryption whose mark wasn't saved is finished now.
                self.mark_half_decrypted(&rel)?;
                rel
            }
            ItemKind::Notebook => {
                if item.locked && self.notebook_closed(&item) {
                    return Err(Error::Locked);
                }
                if item.encrypted {
                    self.switch_notebook(&rel, false)?;
                }
                rel
            }
            ItemKind::Folder => {
                // A folder inside that was encrypted on its own keeps its
                // encryption, as a locked notebook keeps its lock: it is
                // removed on its own.
                let nested: Vec<String> = self
                    .encrypted_folder_paths()
                    .into_iter()
                    .filter(|f| *f != rel && paths::is_within(f, &rel))
                    .collect();
                let kept = |p: &str| nested.iter().any(|f| paths::is_within(p, f));
                let notes: Vec<String> = self
                    .tree()
                    .within(&rel)
                    .into_iter()
                    .filter(|(_, p)| is_encrypted_path(p) && !kept(p))
                    .map(|(_, p)| p.to_owned())
                    .collect();
                let mut opened_docs = Vec::new();
                for note in notes {
                    if let Some(id) = self.id_locked(&note) {
                        opened_docs.extend(self.note_docs(&id)?);
                    }
                    self.decrypt_note_locked(&note)?;
                }
                // A locked notebook keeps its own lock (and so its
                // encryption) until it is removed on its own.
                for book in self.notebooks_within(&rel, true) {
                    let locked = self
                        .notebook_id_at(&book)
                        .is_some_and(|nb| self.log().vault().is_locked_book(&nb));
                    if !locked && !kept(&book) {
                        if let Some(id) = self.id_locked(&book) {
                            opened_docs.extend(self.docs_of(&self.tree(), &id)?);
                        }
                        self.switch_notebook(&book, false)?;
                    }
                }
                if let Some(id) = self.id_locked(&rel) {
                    let mut setting = self.require_setting()?;
                    let before = setting.folders.len();
                    setting.folders.retain(|f| *f != id.to_string());
                    if setting.folders.len() != before {
                        self.save_encryption_setting(&setting)?;
                    }
                }
                // The ancestor kept these records sealed while its children opened.
                self.append_plain_snapshots(&opened_docs)?;
                self.requeue(opened_docs)?;
                rel
            }
            _ => {
                return Err(Error::InvalidArgument(format!(
                    "{rel} is not a Markdown note, a notebook or a folder"
                )));
            }
        };
        self.reseal_log()?;
        self.notify(ChangeKind::Tree, None);
        self.notify_encryption();
        self.item(&target)
    }

    pub(crate) fn reseal_log(&self) -> Result<()> {
        let drop = crate::history::pruned_docs(self.log())?;
        self.log().reseal(&drop)?;
        Ok(())
    }

    /// The documents of a note: its own and its version history.
    fn note_docs(&self, id: &ItemId) -> Result<Vec<String>> {
        let hist = format!("hist:{id}");
        let mut docs: Vec<String> = self
            .log()
            .doc_ids()?
            .into_iter()
            .filter(|d| *d == hist || d.starts_with(&format!("{hist}:")))
            .collect();
        docs.sort();
        docs.insert(0, note_doc_id(id));
        Ok(docs)
    }

    /// Encrypts one note; the tree lock is held. Returns its new path.
    fn encrypt_note_locked(&self, rel: &str) -> Result<String> {
        let target = format!("{rel}{ENCRYPTED_EXT}");
        self.switch_note(rel, &target, true)?;
        Ok(target)
    }

    fn decrypt_note_locked(&self, rel: &str) -> Result<String> {
        let target = rel
            .strip_suffix(ENCRYPTED_EXT)
            .ok_or_else(|| Error::InvalidArgument(format!("{rel} is not encrypted")))?
            .to_owned();
        self.switch_note(rel, &target, false)?;
        Ok(target)
    }

    /// Moves a note between `X.md` and `X.md.age`: the file is written in
    /// its new form, the item renamed, and the note's documents marked as
    /// sealed or not. The log itself is resealed by the caller.
    fn switch_note(&self, rel: &str, target: &str, encrypt: bool) -> Result<()> {
        let id = self
            .id_locked(rel)
            .ok_or_else(|| Error::NotFound(format!("note {rel}")))?;
        let new_abs = paths::fs_path(self.root(), target);
        if new_abs.exists() {
            return Err(Error::InvalidArgument(format!(
                "{} already exists in this folder",
                paths::name(target)
            )));
        }
        let note = self
            .load_note(rel)?
            .ok_or_else(|| Error::NotFound(format!("note {rel}")))?;
        note.save()?;
        let text = note.text();
        let vault = self.log().vault();
        // E5: a sealing is marked first; a decryption is marked only once its plain file is written and the sealed one
        // is gone, so a failed one leaves no proof behind.
        if encrypt {
            super::marks::mark_sealed(self.log(), &[id.as_str()])?;
            vault.add_sealed(id.as_str());
        } else {
            vault.remove_sealed(id.as_str());
        }
        let bytes = if encrypt {
            vault.encrypt_file(text.as_bytes())?
        } else {
            text.clone().into_bytes()
        };
        let old_abs = paths::fs_path(self.root(), rel);
        let switch = || -> Result<()> {
            write_atomic(&new_abs, &bytes)?;
            match fs::remove_file(&old_abs) {
                Ok(()) => Ok(()),
                Err(error) if encrypt && error.kind() == std::io::ErrorKind::NotFound => Ok(()),
                Err(error) => Err(error).at(&old_abs),
            }
        };
        switch()?;
        self.manifest
            .set_name(&id, paths::name(target), origin::LOCAL_UI);
        self.commit_manifest()?;
        self.cache.move_items(rel, target)?;
        self.cache.move_files(rel, target)?;
        self.log().wrote_file(&new_abs, &bytes);
        self.follow_move(rel, target);
        self.index_refresh(&[rel, target]);
        self.rename_recents(rel, target);
        if !encrypt {
            // E5: the sealings this decryption saw, kept until its mark is saved, so a retry never covers a sealing
            // that arrived later (`mark_half_decrypted`).
            let mut seen: Vec<String> = super::marks::sealings(self.log(), id.as_str())?
                .into_iter()
                .collect();
            seen.sort();
            self.cache.set(&half_key(&id), seen.join("\n").as_bytes())?;
            // E5: marked once the decryption is done here, and before anything plain is queued for sending. A mark
            // that can't be saved leaves the note plain here, sealed elsewhere and nothing plain sent; decrypting it
            // again writes the mark and queues it (`mark_half_decrypted`).
            super::marks::mark_opened(self.log(), &[id.as_str()])
                .map_err(|_| Error::InvalidArgument(MARK_NOT_SAVED.to_owned()))?;
            // Only a note to itself; a failed remove never skips what follows.
            let _ = self.cache.remove(&half_key(&id));
            self.append_plain_snapshots(&self.note_docs(&id)?)?;
        }
        // What waits to be sent goes in its new form: sealed records under
        // `sealed:<doc>`, or the whole state in the clear.
        self.requeue(self.note_docs(&id)?)?;
        Ok(())
    }

    /// E5 (MUST 6): while unlocked, after the decryption mark: one full plain snapshot of each document, so a locked
    /// read of a decrypted item is complete without its sealed records.
    fn append_plain_snapshots(&self, docs: &[String]) -> Result<()> {
        for doc in docs {
            // Tests only: an app before E5 wrote no snapshot.
            #[cfg(test)]
            if super::item_of(doc).is_some_and(super::marks::is_older_app) {
                continue;
            }
            match self.log().protection(doc, true)? {
                Protection::Sealed => continue,
                Protection::Pending => return Err(Error::Locked),
                Protection::Plain => {}
            }
            if let Some(state) = crate::crdt::stored_state(self.log(), doc)? {
                self.log().append_plain_snapshot(doc, &state)?;
            }
        }
        Ok(())
    }

    /// E5 (option c): the notes the migration couldn't prove: plain on disk here, outside the sealed set, with sealed
    /// records and no marks at all. They stay sealed in the log (Locked while locked). An app offers "Make them
    /// readable?" once, and on a yes decrypts each again (`decrypt_item`), which writes its mark through
    /// `mark_half_decrypted`. Read only; paths, sorted.
    pub fn half_decrypted_items(&self) -> Result<Vec<String>> {
        let vault = self.log().vault();
        let tree = self.tree();
        // As the migration: never inside a folder the setting lists as encrypted.
        let encrypted_folders = self.encrypted_folder_paths();
        let mut out = Vec::new();
        for (id, path) in &tree.paths {
            if is_encrypted_path(path)
                || tree.entry(id).is_none_or(|e| e.kind != ItemKind::Note)
                || encrypted_folders.iter().any(|f| paths::is_within(path, f))
            {
                continue;
            }
            let doc = crate::doc::note::note_doc_id(id);
            if !vault.is_sealed(&doc)
                && !super::marks::has_any_mark(self.log(), id.as_str())
                && self.log().stays_sealed(&doc)?
                && paths::fs_path(self.root(), path).is_file()
            {
                out.push(path.clone());
            }
        }
        out.sort();
        Ok(out)
    }

    /// E5 (MUST 3): once, at the first unlock after the update and only after a good read of the encryption setting:
    /// every item that's plain on disk here, outside the sealed set, but still has sealed records (it was decrypted
    /// before E5 wrote marks) gets an opened mark. Only items with no marks at all: one with any mark was sealed or
    /// opened under E5, and a sealing that's still arriving (its rename and setting not here yet) must never be
    /// covered by an opening. It only writes marks; nothing is unsealed by it. Items this device
    /// doesn't know stay as they are.
    pub(super) fn migrate_decryption_marks(&self) -> Result<()> {
        if self.cache.get(MARKS_MIGRATED).is_some()
            || !matches!(self.encryption_setting(), Ok(Some(_)))
        {
            return Ok(());
        }
        // Snapshots a pass that stopped after its marks didn't write yet.
        if let Some(pending) = self.cache.get(MIGRATION_SNAPSHOTS) {
            let docs: Vec<String> = String::from_utf8_lossy(&pending)
                .lines()
                .filter(|doc| !doc.is_empty())
                .map(str::to_owned)
                .collect();
            self.append_plain_snapshots(&docs)?;
            let _ = self.cache.remove(MIGRATION_SNAPSHOTS);
        }
        #[cfg(test)]
        {
            let mut fail = super::marks::FAIL_MIGRATION
                .lock()
                .unwrap_or_else(|e| e.into_inner());
            if let Some(i) = fail.iter().position(|p| p.as_path() == self.root()) {
                fail.remove(i);
                return Err(Error::InvalidArgument("test: the migration fails".into()));
            }
        }
        let candidates = self.legacy_decryption_candidates()?;
        #[cfg(test)]
        super::marks::deliver_during_migration(self.log())?;
        for candidate in candidates {
            // Remember the snapshots before marking so an interrupted migration can retry them.
            self.cache
                .set(MIGRATION_SNAPSHOTS, candidate.docs.join("\n").as_bytes())?;
            if super::marks::mark_migration_opened(self.log(), &candidate)? {
                self.append_plain_snapshots(&candidate.docs)?;
            }
            let _ = self.cache.remove(MIGRATION_SNAPSHOTS);
        }
        self.cache.set(MARKS_MIGRATED, b"1")
    }

    fn set_migration_pending(&self, pending: Vec<MigrationCandidate>) {
        let saved = if pending.is_empty() {
            self.cache.remove(MIGRATION_PENDING)
        } else {
            serde_json::to_vec(&pending)
                .map_err(|error| Error::InvalidArgument(error.to_string()))
                .and_then(|bytes| self.cache.set(MIGRATION_PENDING, &bytes))
        };
        if saved.is_err() {
            crate::crash::log_event("migration_pending.unrecorded", None);
        }
        self.log().set_migration_pending(pending);
    }

    /// Each shared batch may bring a sealing that invalidates a deferred migration even if its tree is unchanged.
    pub(crate) fn reprotect_migration_records(&self) -> Result<()> {
        let log = self.log();
        let mut pending = log.migration_pending();
        let count = pending.len();
        let mut keep = Vec::new();
        for candidate in pending.drain(..) {
            if log.migration_still_pending(&candidate)? {
                keep.push(candidate);
            }
        }
        if keep.len() != count {
            self.set_migration_pending(keep.clone());
        }
        if log.vault().is_unlocked() && log.needs_reseal_except(&keep)? {
            let resealed = self.reseal_log();
            self.index_scrub();
            self.cache.scrub()?;
            resealed?;
        }
        Ok(())
    }

    fn legacy_decryption_candidates(&self) -> Result<Vec<MigrationCandidate>> {
        let vault = self.log().vault();
        let tree = self.tree();
        let notebooks = vault.notebooks();
        let encrypted_folders = self.encrypted_folder_paths();
        let mut candidates = Vec::new();
        for (id, path) in &tree.paths {
            if encrypted_folders.iter().any(|f| paths::is_within(path, f)) {
                continue;
            }
            let Some(entry) = tree.entry(id) else {
                continue;
            };
            let (primary, items) = match entry.kind {
                ItemKind::Note if !is_encrypted_path(path) => {
                    (note_doc_id(id), vec![id.to_string()])
                }
                ItemKind::Notebook => {
                    let Some(nb) = entry.notebook.as_deref() else {
                        continue;
                    };
                    let dir = paths::fs_path(self.root(), path);
                    if notebooks.contains(nb) || super::files::has_sealed_book_file(&dir) {
                        continue;
                    }
                    let Ok(nb_id) = crate::ids::NotebookId::parse(nb) else {
                        continue;
                    };
                    let mut items = page_ids_on_disk(&dir);
                    items.push(nb.to_owned());
                    (crate::doc::notebook::book_doc_id(&nb_id), items)
                }
                _ => continue,
            };
            if vault.is_sealed(&primary)
                || items
                    .iter()
                    .any(|item| super::marks::has_any_mark(self.log(), item))
            {
                continue;
            }
            let items = items.iter().map(String::as_str).collect();
            if let Some(candidate) = self.log().migration_candidate(&primary, &items)? {
                candidates.push(candidate);
            }
        }
        Ok(candidates)
    }

    /// E5: a note that's plain here but whose decryption mark wasn't saved (its records are still sealed and nothing
    /// proves the decryption) gets its mark now, so other devices can follow.
    fn mark_half_decrypted(&self, rel: &str) -> Result<()> {
        let Some(id) = self.id_locked(rel) else {
            return Ok(());
        };
        if self
            .log()
            .stays_sealed(&crate::doc::note::note_doc_id(&id))?
        {
            // Only the sealings the decryption here saw: one that arrived since (another device sealed it, and its
            // rename hasn't come yet) is never covered by this mark.
            // With nothing pending (no decryption here whose mark failed), this is a fresh, deliberate decryption: it
            // records every current sealing and digest. Otherwise only the sealings that decryption saw count.
            if let Some(pending) = self.cache.get(&half_key(&id)) {
                let seen: HashSet<String> = String::from_utf8_lossy(&pending)
                    .split('\n')
                    .filter(|k| !k.is_empty())
                    .map(str::to_owned)
                    .collect();
                let now = super::marks::sealings(self.log(), id.as_str())?;
                if !now.is_subset(&seen) {
                    return Err(Error::InvalidArgument(TRY_LATER.to_owned()));
                }
            } else if !super::marks::sealings_all_seen(self.log(), id.as_str())? {
                // Nothing pending: a fresh opening only covers sealings an earlier opening saw. A new sealing (another
                // device encrypted it, and its rename hasn't arrived) waits; a sealed record with no sealing mark (an
                // app before E5, or a stale sealed set) is still covered.
                return Err(Error::InvalidArgument(TRY_LATER.to_owned()));
            }
            super::marks::mark_opened(self.log(), &[id.as_str()])
                .map_err(|_| Error::InvalidArgument(MARK_NOT_SAVED.to_owned()))?;
            // Only a note to itself; a failed remove never skips what follows.
            let _ = self.cache.remove(&half_key(&id));
            self.append_plain_snapshots(&self.note_docs(&id)?)?;
            // Only now does the plain state go out.
            self.requeue(self.note_docs(&id)?)?;
        }
        Ok(())
    }

    /// What waits to be sent for `docs` goes in its new form: sealed
    /// records under `sealed:<doc>`, or the whole state in the clear.
    fn requeue(&self, docs: Vec<String>) -> Result<()> {
        let now = now_ms();
        for doc in docs {
            let sealed_doc = format!("{SEALED_PREFIX}{doc}");
            let enabled = self.hub.outbox_on.load(std::sync::atomic::Ordering::SeqCst);
            let protection = self.log().protection(&doc, true)?;
            match protection {
                Protection::Plain => self.cache.remove_unsent_outbox(&sealed_doc)?,
                Protection::Sealed | Protection::Pending => {
                    self.cache.remove_unsent_outbox(&doc)?
                }
            };
            if !enabled || protection == Protection::Pending {
                continue;
            }
            if let Some(state) = crate::crdt::stored_state(self.log(), &doc)? {
                let (wire, body) = self.log().prepare_update(
                    &doc,
                    crate::crdt::log::RecordKind::Snapshot,
                    &state,
                )?;
                self.cache.push_outbox(&wire, &body, now)?;
            }
        }
        self.hub.outbox_wake.notify_one();
        Ok(())
    }

    /// A note renamed by another device between `X.md` and `X.md.age`: its
    /// file, just moved, is encrypted (which needs only the recipient) or
    /// decrypted (when unlocked; otherwise the plain state that device
    /// sent writes it).
    pub(crate) fn switch_note_file(&self, from_rel: &str, to_rel: &str, abs: &Path) -> Result<()> {
        let (from_enc, to_enc) = (is_encrypted_path(from_rel), is_encrypted_path(to_rel));
        if from_enc == to_enc || !abs.is_file() {
            return Ok(());
        }
        let vault = self.log().vault();
        let bytes = fs::read(abs).at(abs)?;
        let out = if to_enc {
            if super::looks_like_age(&bytes) || !vault.is_set_up() {
                return Ok(());
            }
            vault.encrypt_file(&bytes)?
        } else {
            match vault.decrypt_file(&bytes, abs) {
                Ok(plain) => plain,
                Err(_) => return Ok(()),
            }
        };
        super::files::write(abs, &out, false)?;
        self.log().wrote_file(abs, &out);
        if to_enc {
            // The note's last text, kept for merging outside edits, goes.
            self.cache.scrub()?;
        }
        Ok(())
    }

    pub(crate) fn notebook_membership_dir(
        &self,
        tree: &crate::manifest::Tree,
        item: &ItemId,
        entry: &crate::manifest::Entry,
    ) -> Option<std::path::PathBuf> {
        if let Some(path) = tree.path(item) {
            Some(paths::fs_path(self.root(), path))
        } else if tree.trashed.contains(item) {
            Some(
                self.trash_dir()
                    .join(item.as_str())
                    .join(crate::manifest::disk_name(entry.kind, &entry.name)),
            )
        } else {
            None
        }
    }

    pub(crate) fn notebook_pages_on_disk(
        notebook: &crate::NotebookId,
        dir: &Path,
    ) -> Vec<crate::PageId> {
        let mut pages: Vec<_> = page_ids_on_disk(dir)
            .iter()
            .filter_map(|id| crate::PageId::parse(id).ok())
            .collect();
        let path = dir.join(BOOK_FILE);
        if let Ok(bytes) = fs::read(&path)
            && let Ok(book) = crate::book::BookFile::parse(&bytes, &path)
            && &book.id == notebook
        {
            pages.extend(book.pages.into_iter().map(|page| page.id));
        }
        pages
    }

    /// Refreshes the protection inherited from settings or the manifest, including the trash.
    /// A page learned from an update can be protected before its files arrive.
    /// Provisional folder protection while the setting is unreadable never ratchets plain
    /// notebooks into the sealed set; notebooks already observed sealed on disk still are.
    pub(crate) fn refresh_sealed_notebooks(&self, tree: &crate::manifest::Tree) {
        let vault = self.log().vault();
        let protected = self
            .folders_for_protection(tree)
            .map(|folders| Self::protected_folder_items(tree, &folders.authoritative))
            .unwrap_or_default();
        let mut keys = vault.notebooks();
        let mut observed_sealed = HashSet::new();
        let mut dirs = Vec::new();
        for (item, entry) in &tree.entries {
            let Some(nb) = entry
                .notebook
                .as_deref()
                .and_then(|id| crate::NotebookId::parse(id).ok())
            else {
                continue;
            };
            if entry.kind != ItemKind::Notebook {
                continue;
            }
            let dir = self.notebook_membership_dir(tree, item, entry);
            if Self::in_protected_folder(item, entry, &protected) {
                keys.insert(nb.to_string());
            } else if dir
                .as_deref()
                .is_some_and(super::files::sealed_book_on_disk)
            {
                observed_sealed.insert(nb.to_string());
            }
            if let Some(dir) = dir {
                dirs.push((nb, dir));
            }
        }
        let previously_sealed = vault.sealed_book_keys();
        let mut candidates: HashSet<_> = previously_sealed.difference(&keys).cloned().collect();
        candidates.extend(observed_sealed.iter().cloned());
        let opened = if candidates.is_empty() {
            HashSet::new()
        } else {
            self.log()
                .opened_notebook_keys(&candidates)
                .unwrap_or_default()
        };
        keys.extend(
            observed_sealed
                .into_iter()
                .filter(|nb| !opened.contains(nb)),
        );
        for (nb, dir) in &dirs {
            if keys.contains(nb.as_str()) {
                keys.extend(
                    Self::notebook_pages_on_disk(nb, dir)
                        .into_iter()
                        .map(|page| page.to_string()),
                );
            }
        }
        for (page, book) in vault.known_notebook_pages() {
            if book
                .strip_prefix("book:")
                .is_some_and(|id| keys.contains(id))
            {
                keys.insert(page);
            }
        }
        vault.refresh_sealed_book_keys(keys, &opened);
        if dirs.is_empty() {
            vault.set_sealed_dirs(HashSet::new());
            return;
        }
        let docs: Vec<_> = dirs
            .iter()
            .map(|(nb, _)| crate::doc::notebook::book_doc_id(nb))
            .collect();
        let protections = self
            .log()
            .classified_protections(docs.iter().map(String::as_str))
            .unwrap_or_else(|_| vec![Protection::Pending; dirs.len()]);
        vault.set_sealed_dirs(
            dirs.into_iter()
                .zip(protections)
                .filter_map(|((_, dir), protection)| {
                    (protection != Protection::Plain).then_some(dir)
                })
                .collect(),
        );
    }

    /// Seals every remaining plain file in a protected notebook when the
    /// recipient is available. Applies a proven opening once unlocked.
    pub(crate) fn sync_notebook_folders(&self) -> Result<()> {
        self.reconcile_notebook_folders(true).map(drop)
    }

    fn reconcile_notebook_folders(&self, open_proven: bool) -> Result<bool> {
        let vault = self.log().vault();
        // Without a readable setting, no notebook changes form on disk.
        if vault.is_setting_unreadable() || !vault.is_set_up() {
            return Ok(false);
        }
        match self.encryption_setting() {
            Ok(_) => {}
            Err(Error::EncryptionSettingUnreadable) => return Ok(false),
            Err(error) => return Err(error),
        }
        let tree = self.tree();
        let dirs: Vec<_> = tree
            .entries
            .iter()
            .filter_map(|(item, entry)| {
                let nb = entry
                    .notebook
                    .as_deref()
                    .filter(|_| entry.kind == ItemKind::Notebook)?;
                let dir = self.notebook_membership_dir(&tree, item, entry)?;
                Some((format!("book:{nb}"), nb, dir, tree.path(item).is_some()))
            })
            .collect();
        if dirs.is_empty() {
            return Ok(false);
        }
        let protections = self
            .log()
            .classified_protections(dirs.iter().map(|(doc, _, _, _)| doc.as_str()))?;
        let mut sealed_strays = false;
        for ((_, nb, dir, live), protection) in dirs.into_iter().zip(protections) {
            if protection == Protection::Sealed {
                sealed_strays |= super::files::seal_folder(vault, &dir)?;
            } else if open_proven
                && live
                && protection == Protection::Plain
                && vault.is_unlocked()
                && super::files::has_sealed_book_file(&dir)
                && super::marks::seal_state(self.log(), nb) == super::marks::SealState::Opened
            {
                super::files::open_folder(vault, &dir)?;
            }
        }
        Ok(sealed_strays)
    }

    /// Prepares vault state and sealing marks for a brand-new encrypted
    /// notebook before any of its files are written to disk or the log.
    pub(crate) fn prepare_sealed_notebook(
        &self,
        nb: &crate::ids::NotebookId,
        pages: &[crate::ids::PageId],
        dir: &Path,
    ) -> Result<()> {
        let vault = self.log().vault();
        if !vault.is_unlocked() {
            return Err(Error::Locked);
        }
        self.require_setting()?;
        let mut marked: Vec<&str> = Vec::with_capacity(1 + pages.len());
        marked.push(nb.as_str());
        marked.extend(pages.iter().map(|p| p.as_str()));
        super::marks::mark_sealed(self.log(), &marked)?;
        vault.add_sealed_book_key(nb.as_str());
        for p in pages {
            vault.add_sealed_book_key(p.as_str());
        }
        vault.add_sealed_dir(dir);
        Ok(())
    }

    /// Records a newly created sealed notebook in the synced encryption
    /// setting (and, when `locked`, in the locked-notebook list with an
    /// active grant on this device).
    pub(crate) fn register_sealed_notebook(
        &self,
        nb: &crate::ids::NotebookId,
        locked: bool,
    ) -> Result<()> {
        let vault = self.log().vault();
        let nb_str = nb.to_string();
        let mut setting = self.require_setting()?;
        if !setting.notebooks.contains(&nb_str) {
            setting.notebooks.push(nb_str.clone());
        }
        let mut ids = vault.notebooks();
        ids.insert(nb_str.clone());
        vault.set_notebooks(ids);
        if locked {
            if !setting.locked.contains(&nb_str) {
                setting.locked.push(nb_str.clone());
            }
            vault.set_locked_books(setting.locked.iter().cloned().collect());
            vault.grant(&nb_str)?;
        }
        self.save_encryption_setting(&setting)?;
        self.notify_encryption();
        Ok(())
    }

    /// Encrypts or decrypts one notebook; the tree lock is held.
    fn switch_notebook(&self, rel: &str, encrypt: bool) -> Result<()> {
        let id = self
            .id_locked(rel)
            .ok_or_else(|| Error::NotFound(format!("notebook {rel}")))?;
        let nb = self
            .tree()
            .entry(&id)
            .and_then(|e| e.notebook.clone())
            .ok_or_else(|| Error::NotFound(format!("notebook {rel}")))?;
        let nb_id = crate::ids::NotebookId::parse(&nb)
            .map_err(|e| Error::InvalidArgument(e.to_string()))?;
        // Unsaved edits go to disk first, in the form they had.
        if let Some(book) = self.open_notebook_if_live(&nb_id) {
            let book = book.lock().unwrap_or_else(|e| e.into_inner());
            book.save_open_editors()?;
            book.save()?;
        }
        let pages = self.notebook_page_ids(&nb_id)?;
        let dir = paths::fs_path(self.root(), rel);
        let vault = self.log().vault();
        let mut setting = self.require_setting()?;
        setting.notebooks.retain(|n| *n != nb);
        if encrypt {
            setting.notebooks.push(nb.clone());
        } else if setting.locked.contains(&nb) {
            // A notebook without encryption can't stay locked.
            setting.locked.retain(|n| *n != nb);
            vault.set_locked_books(setting.locked.iter().cloned().collect());
        }
        // E5: the mark goes first. A decryption is proven before anything is made plain; a sealing ends what an earlier
        // decryption allowed.
        let mut marked: Vec<&str> = vec![nb.as_str()];
        marked.extend(pages.iter().map(|p| p.as_str()));
        // E5: a sealing is marked first; a decryption only once the folder is open (see `marks::opened_after`).
        if encrypt {
            super::marks::mark_sealed(self.log(), &marked)?;
        }
        let mut ids = vault.notebooks();
        if encrypt {
            ids.insert(nb.clone());
            vault.set_notebooks(ids);
            vault.add_sealed_book_key(&nb);
            for p in &pages {
                vault.add_sealed_book_key(p.as_str());
            }
            vault.add_sealed_dir(&dir);
            super::files::seal_folder(vault, &dir)?;
        } else {
            ids.remove(&nb);
            vault.set_notebooks(ids);
            vault.remove_sealed_dir(&dir);
            super::marks::opened_after(self.log(), &marked, || {
                super::files::open_folder(vault, &dir)
            })?;
            self.refresh_sealed_notebooks(&self.tree());
            let mut snapshot = vec![crate::doc::notebook::book_doc_id(&nb_id)];
            snapshot.extend(pages.iter().map(crate::doc::page::page_doc_id));
            self.append_plain_snapshots(&snapshot)?;
        }
        self.save_encryption_setting(&setting)?;
        let mut docs = vec![crate::doc::notebook::book_doc_id(&nb_id)];
        docs.extend(pages.iter().map(crate::doc::page::page_doc_id));
        self.requeue(docs)?;
        self.index_refresh(&[rel]);
        Ok(())
    }

    /// Notebooks at or below `rel` with an encrypted book file, or,
    /// with `encrypted` false, those still needing sealing or registration.
    fn notebooks_within(&self, rel: &str, encrypted: bool) -> Vec<String> {
        let tree = self.tree();
        let registered = self.log().vault().notebooks();
        let mut out: Vec<String> = tree
            .within(rel)
            .into_iter()
            .filter_map(|(id, path)| {
                let entry = tree.entry(id)?;
                let book = entry
                    .notebook
                    .as_deref()
                    .filter(|_| entry.kind == ItemKind::Notebook)?;
                let dir = paths::fs_path(self.root(), path);
                let registered = registered.contains(book);
                let has_sealed_book = super::files::has_sealed_book_file(&dir);
                let matches = if encrypted {
                    has_sealed_book
                } else {
                    !registered
                        || !has_sealed_book
                        || super::files::plain_files_below(&dir).next().is_some()
                };
                matches.then(|| path.to_owned())
            })
            .collect();
        out.sort();
        out
    }

    fn notebook_needs_sealing(&self, dir: &Path, notebook_id: Option<&str>) -> bool {
        let registered = notebook_id.is_some_and(|id| self.log().vault().notebooks().contains(id));
        !registered
            || !super::files::has_sealed_book_file(dir)
            || super::files::plain_files_below(dir).next().is_some()
    }

    fn dir_has_notebook_needing_sealing(&self, dir: &Path) -> bool {
        if dir
            .extension()
            .is_some_and(|ext| ext == crate::doc::notebook::NOTEBOOK_EXTENSION)
            && super::files::file_exists(&dir.join(BOOK_FILE))
        {
            let book_path = dir.join(BOOK_FILE);
            let book_id = fs::read(&book_path)
                .ok()
                .and_then(|bytes| crate::book::BookFile::parse(&bytes, &book_path).ok())
                .map(|book| book.id.to_string());
            return self.notebook_needs_sealing(dir, book_id.as_deref());
        }
        let Ok(entries) = fs::read_dir(dir) else {
            return false;
        };
        for entry in entries.flatten() {
            let Ok(ft) = entry.file_type() else {
                continue;
            };
            if ft.is_symlink() || !ft.is_dir() {
                continue;
            }
            if entry
                .file_name()
                .to_str()
                .is_some_and(|name| name.starts_with('.'))
            {
                continue;
            }
            if self.dir_has_notebook_needing_sealing(&entry.path()) {
                return true;
            }
        }
        false
    }

    /// Preflight for creating or importing a plain notebook into `parent`:
    /// refuses before any file, manifest, log or registry mutation when
    /// `parent` is protected and the setting is unreadable or the vault is
    /// locked. Returns whether the notebook must be sealed on arrival.
    pub(crate) fn check_notebook_arrival_locked(&self, parent: &str) -> Result<bool> {
        if !self.in_encrypted_folder(parent) {
            return Ok(false);
        }
        self.require_setting()?;
        if !self.log().vault().is_unlocked() {
            return Err(Error::Locked);
        }
        Ok(true)
    }

    /// Preflight for moving `item` into `parent`: refuses before any file,
    /// manifest, log or registry mutation when `parent` is protected and
    /// `item` (or its subtree) contains a notebook that needs sealing while
    /// the setting is unreadable, or when the vault is locked.
    pub(crate) fn check_item_arrival_locked(
        &self,
        item: &LibraryItem,
        parent: &str,
    ) -> Result<bool> {
        if !self.in_encrypted_folder(parent) {
            return Ok(false);
        }
        let needs_notebook_seal = match item.kind {
            ItemKind::Notebook => self.notebook_needs_sealing(
                &paths::fs_path(self.root(), &item.path),
                item.notebook_id.as_deref(),
            ),
            ItemKind::Folder => {
                !self.notebooks_within(&item.path, false).is_empty()
                    || self.walk(&item.path)?.into_iter().any(|entry| {
                        entry.kind == ItemKind::Notebook
                            && self.notebook_needs_sealing(
                                &paths::fs_path(self.root(), &entry.path),
                                self.notebook_id_at(&entry.path).as_deref(),
                            )
                    })
            }
            _ => false,
        };
        if needs_notebook_seal {
            self.require_setting()?;
        }
        if !self.log().vault().is_unlocked() {
            return Err(Error::Locked);
        }
        Ok(true)
    }

    /// Preflight for restoring a trashed item or folder into `folder`: refuses
    /// before untrash or filesystem mutations when `folder` is protected, a
    /// restored notebook needs sealing, and the setting is unreadable.
    pub(crate) fn check_trashed_arrival_locked(
        &self,
        tree: &crate::manifest::Tree,
        item_id: &ItemId,
        folder: &str,
    ) -> Result<()> {
        if !self.in_encrypted_folder(folder) {
            return Ok(());
        }
        let registered = self.log().vault().notebooks();
        let unregistered_notebook = tree.subtree(item_id).into_iter().any(|id| {
            tree.entry(&id).is_some_and(|entry| {
                entry.kind == ItemKind::Notebook
                    && !entry
                        .notebook
                        .as_deref()
                        .is_some_and(|nb| registered.contains(nb))
            })
        });
        let trash_dir = self.trash_dir().join(item_id.as_str());
        if unregistered_notebook || self.dir_has_notebook_needing_sealing(&trash_dir) {
            self.encryption_setting()?;
        }
        Ok(())
    }

    /// Preflight for restoring a legacy (pre-manifest) trash entry into `parent`.
    pub(crate) fn check_legacy_trashed_arrival_locked(
        &self,
        kind: ItemKind,
        from: &Path,
        parent: &str,
    ) -> Result<()> {
        if !self.in_encrypted_folder(parent) {
            return Ok(());
        }
        if matches!(kind, ItemKind::Notebook | ItemKind::Folder)
            && self.dir_has_notebook_needing_sealing(from)
        {
            self.encryption_setting()?;
        }
        Ok(())
    }

    /// Preflight for importing staged or planned notebooks into `parent`.
    pub(crate) fn check_import_notebooks_arrival_locked(&self, parent: &str) -> Result<()> {
        if self.in_encrypted_folder(parent) {
            self.encryption_setting()?;
        }
        Ok(())
    }

    /// Notes created in an encrypted folder are encrypted at once.
    /// An item that arrives in an encrypted folder (moved, imported, made
    /// or restored there) is encrypted like the folder's own: its Markdown
    /// notes and its notebooks. Needs the key; called with the tree lock
    /// held. Returns the item's path afterwards.
    pub(crate) fn seal_arrival_locked(&self, rel: &str) -> Result<String> {
        if !self.in_encrypted_folder(rel) {
            return Ok(rel.to_owned());
        }
        if !self.log().vault().is_unlocked() {
            return Err(Error::Locked);
        }
        let item = self.item(rel)?;
        let target = match item.kind {
            ItemKind::Note if rel.ends_with(".md") => self.encrypt_note_locked(rel)?,
            ItemKind::Notebook
                if self.notebook_needs_sealing(
                    &paths::fs_path(self.root(), rel),
                    item.notebook_id.as_deref(),
                ) =>
            {
                self.switch_notebook(rel, true)?;
                rel.to_owned()
            }
            ItemKind::Folder => {
                let books = self.notebooks_within(rel, false);
                if !books.is_empty() {
                    self.require_setting()?;
                }
                let tree = self.tree();
                let notes: Vec<String> = tree
                    .within(rel)
                    .into_iter()
                    .filter(|(id, p)| {
                        p.ends_with(".md")
                            && tree.entry(id).is_some_and(|e| e.kind == ItemKind::Note)
                    })
                    .map(|(_, p)| p.to_owned())
                    .collect();
                for note in notes {
                    self.encrypt_note_locked(&note)?;
                }
                for book in books {
                    self.switch_notebook(&book, true)?;
                }
                rel.to_owned()
            }
            _ => return Ok(rel.to_owned()),
        };
        self.reseal_log()?;
        Ok(target)
    }

    /// Encrypts what sits plain in an encrypted folder however it got there
    /// (dropped in by another app, imported, written by sync): its Markdown
    /// notes and notebooks. Known protected notebook files can be sealed
    /// while locked, when the recipient is available. The tree lock is held.
    pub(crate) fn seal_strays_locked(&self) -> Result<bool> {
        let vault = self.log().vault();
        if vault.is_setting_unreadable()
            || matches!(
                self.encryption_setting(),
                Err(Error::EncryptionSettingUnreadable)
            )
        {
            return Ok(false);
        }
        if !vault.is_unlocked() {
            return self.reconcile_notebook_folders(false);
        }
        let folders = self.encrypted_folder_paths();
        let tree = self.tree();
        let mut notes = Vec::new();
        let mut books = Vec::new();
        for folder in &folders {
            for (id, p) in tree.within(folder) {
                if p.ends_with(".md") && tree.entry(id).is_some_and(|e| e.kind == ItemKind::Note) {
                    notes.push(p.to_owned());
                }
            }
            books.extend(self.notebooks_within(folder, false));
        }
        if notes.is_empty() && books.is_empty() {
            return self.reconcile_notebook_folders(false);
        }
        for note in notes {
            self.encrypt_note_locked(&note)?;
        }
        for book in books {
            self.switch_notebook(&book, true)?;
        }
        self.reconcile_notebook_folders(false)?;
        self.reseal_log()?;
        Ok(true)
    }

    /// [`Self::seal_strays_locked`] with the tree lock taken.
    pub(crate) fn seal_strays(&self) -> Result<()> {
        let _guard = self.lock_tree();
        if self.seal_strays_locked()? {
            self.notify(ChangeKind::Tree, None);
        }
        Ok(())
    }
}

/// Page ids from the file names in a notebook folder, `p-<id>.inkj` or
/// `p-<id>.inkj.age`.
fn page_ids_on_disk(dir: &Path) -> Vec<String> {
    let Ok(entries) = fs::read_dir(dir) else {
        return Vec::new();
    };
    entries
        .flatten()
        .filter_map(|e| e.file_name().to_str().map(str::to_owned))
        .filter_map(|n| {
            let n = n
                .strip_suffix(super::ENCRYPTED_EXT)
                .unwrap_or(&n)
                .to_owned();
            n.strip_suffix(".inkj").map(str::to_owned)
        })
        .filter(|n| n.starts_with("p-"))
        .collect()
}

/// Whether `path` is or holds an encrypted file (`.age`): a note, a notebook's pages and
/// assets, a recording.
fn holds_sealed_files(path: &std::path::Path) -> bool {
    // A link in a trash entry must not lead the scan outside the library.
    if path.is_symlink() {
        return true;
    }
    if path.is_file() {
        return path.extension().is_some_and(|e| e == "age");
    }
    std::fs::read_dir(path)
        .map(|dir| dir.flatten().any(|e| holds_sealed_files(&e.path())))
        .unwrap_or(false)
}
