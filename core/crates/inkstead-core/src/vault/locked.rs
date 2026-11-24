// SPDX-License-Identifier: GPL-3.0-or-later

//! Locked notebooks (PAG-25, M9): an encrypted notebook that also asks for
//! the face, finger or device passcode each time it opens, even while the
//! library's encrypted notes are unlocked.
//!
//! The lock is a list of notebook ids in the synced setting `encryption`
//! (`locked`), so it follows the notebook to every device. Which locked
//! notebooks may open right now is kept in memory only: the app asks the
//! system to check the person ([`NotebookAccess::Authenticate`]) and then
//! calls [`Library::grant_notebook`]. A grant ends with "Lock now", when
//! the notebook wasn't used for the auto-lock time (or the app went to the
//! background, with auto-lock 0), and when the library locks.
//!
//! The content itself is protected by the notebook's encryption (SYN-23):
//! the grant only decides whether the core opens it.

use super::is_encrypted_path;
use crate::error::{Error, Result};
use crate::ids::NotebookId;
use crate::library::{ChangeKind, Library};
use crate::paths;
use crate::tree::{ItemKind, LibraryItem};

/// What has to happen before a notebook opens.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum NotebookAccess {
    /// It opens now.
    Open,
    /// A locked notebook while the library is unlocked: ask for the face,
    /// finger or device passcode, then call [`Library::grant_notebook`].
    Authenticate,
    /// The library is locked: show the lock screen for encrypted notes
    /// (password or the key from the keystore). For a locked notebook, call
    /// [`Library::grant_notebook`] after unlocking.
    Unlock,
}

impl Library {
    /// The notebook id at an item path, from the tree.
    pub(crate) fn notebook_id_at(&self, rel: &str) -> Option<String> {
        let tree = self.tree();
        let id = tree.id_at(rel)?;
        tree.entry(id)
            .filter(|e| e.kind == ItemKind::Notebook)
            .and_then(|e| e.notebook.clone())
    }

    /// True for a locked notebook that may not open now.
    pub(crate) fn notebook_closed(&self, item: &LibraryItem) -> bool {
        item.notebook_id
            .as_deref()
            .is_some_and(|nb| self.log().vault().book_closed(nb))
    }

    /// Refuses a locked notebook that wasn't opened with the face, finger
    /// or passcode, and notes the use of one that was.
    pub(crate) fn check_notebook_open(&self, id: &NotebookId) -> Result<()> {
        let vault = self.log().vault();
        if vault.book_closed(id.as_str()) {
            return Err(Error::Locked);
        }
        vault.touch_grant(id.as_str());
        Ok(())
    }

    /// What has to happen before the item at `path` opens. Notes and files
    /// that are not encrypted, and plain notebooks, always open.
    pub fn notebook_access(&self, path: &str) -> Result<NotebookAccess> {
        let rel = paths::normalize(path)?;
        let item = self.item(&rel)?;
        let vault = self.log().vault();
        let encrypted = item.encrypted || is_encrypted_path(&rel);
        if !encrypted {
            return Ok(NotebookAccess::Open);
        }
        if !vault.is_unlocked() {
            return Ok(NotebookAccess::Unlock);
        }
        if item.kind == ItemKind::Notebook && self.notebook_closed(&item) {
            return Ok(NotebookAccess::Authenticate);
        }
        Ok(NotebookAccess::Open)
    }

    /// Lets a locked notebook open until it locks again; the app calls it
    /// after the system checked the person, or right after the lock screen
    /// unlocked the library. Needs the library to be unlocked.
    pub fn grant_notebook(&self, path: &str) -> Result<()> {
        let rel = paths::normalize(path)?;
        let nb = self
            .notebook_id_at(&rel)
            .ok_or_else(|| Error::NotFound(format!("notebook {rel}")))?;
        let vault = self.log().vault();
        if vault.is_locked_book(&nb) {
            let was_hidden = vault.hides_title(&nb);
            vault.grant(&nb)?;
            if was_hidden {
                // Its title shows now.
                self.notify(ChangeKind::Tree, None);
            }
        }
        Ok(())
    }

    /// Locks a notebook: it is encrypted (SYN-23) if it isn't yet, and asks
    /// for the face, finger or passcode each time it opens. Needs the
    /// password to be set up and the library unlocked. The notebook stays
    /// open on this device until it locks again.
    pub fn lock_notebook(&self, path: &str) -> Result<LibraryItem> {
        let rel = paths::normalize(path)?;
        let item = self.item(&rel)?;
        if item.kind != ItemKind::Notebook {
            return Err(Error::InvalidArgument(format!("{rel} is not a notebook")));
        }
        self.require_setting()?;
        if !self.log().vault().is_unlocked() {
            return Err(Error::Locked);
        }
        if !item.encrypted {
            self.encrypt_item(&rel)?;
        }
        let nb = self
            .notebook_id_at(&rel)
            .ok_or_else(|| Error::NotFound(format!("notebook {rel}")))?;
        let mut setting = self.require_setting()?;
        if !setting.locked.contains(&nb) {
            setting.locked.push(nb.clone());
            self.save_encryption_setting(&setting)?;
        }
        let vault = self.log().vault();
        vault.set_locked_books(setting.locked.iter().cloned().collect());
        vault.grant(&nb)?;
        self.notify(ChangeKind::Tree, None);
        self.notify_encryption();
        self.item(&rel)
    }

    /// Removes a notebook's lock, and with it its encryption, so it is
    /// plain files again. A locked notebook must have been opened with the
    /// face, finger or passcode first.
    pub fn remove_notebook_lock(&self, path: &str) -> Result<LibraryItem> {
        let rel = paths::normalize(path)?;
        let item = self.item(&rel)?;
        if item.kind != ItemKind::Notebook {
            return Err(Error::InvalidArgument(format!("{rel} is not a notebook")));
        }
        if !item.locked {
            return Ok(item);
        }
        self.decrypt_item(&rel)
    }

    /// Locks every open locked notebook now ("Lock now"): open ones are
    /// saved and closed. The rest of the encrypted notes stay unlocked.
    pub fn lock_notebooks(&self) -> Result<()> {
        let vault = self.log().vault();
        let granted: Vec<String> = vault.grants().into_iter().map(|(id, _)| id).collect();
        if granted.is_empty() {
            return Ok(());
        }
        let result = self.close_notebooks(&granted);
        self.notify_encryption();
        result
    }

    /// Ends the grants of locked notebooks not used for `minutes` (with 0:
    /// when the app is in the background). An open notebook counts as used
    /// while anything encrypted is read or written.
    pub(crate) fn expire_notebook_grants(&self, in_background: bool, minutes: u32) -> Result<()> {
        let vault = self.log().vault();
        let open: Vec<String> = self
            .open_notebooks()
            .iter()
            .map(|b| b.lock().unwrap_or_else(|e| e.into_inner()).id().to_string())
            .collect();
        let limit = u64::from(minutes) * 60;
        // A notebook that records counts as used: its grant waits until
        // the recording ends (its audio is in the app's private storage).
        let recording = self.recorder.recording_notebook().map(|nb| nb.to_string());
        let due: Vec<String> = vault
            .grants()
            .into_iter()
            .filter(|(id, _)| recording.as_deref() != Some(id.as_str()))
            .filter(|(id, since)| {
                if minutes == 0 {
                    return in_background;
                }
                let idle = if open.contains(id) {
                    (*since).min(vault.idle())
                } else {
                    *since
                };
                idle.as_secs() >= limit
            })
            .map(|(id, _)| id)
            .collect();
        if due.is_empty() {
            return Ok(());
        }
        let result = self.close_notebooks(&due);
        self.notify_encryption();
        result
    }

    /// Saves and closes the given locked notebooks and ends their grants.
    fn close_notebooks(&self, ids: &[String]) -> Result<()> {
        let vault = self.log().vault();
        let mut result = Ok(());
        // A recording into one of them is ended and kept first.
        if self
            .recorder
            .recording_notebook()
            .is_some_and(|nb| ids.iter().any(|id| *id == nb.as_str()))
            && let Err(e) = self.stop_recording()
        {
            result = Err(e);
        }
        for book in self.open_notebooks() {
            let book = book.lock().unwrap_or_else(|e| e.into_inner());
            if ids.iter().any(|id| id == book.id().as_str()) {
                if let Err(e) = book.save_open_editors().and_then(|_| book.save()) {
                    result = Err(e);
                }
                self.forget_notebook(book.id());
            }
        }
        for id in ids {
            vault.revoke(id);
        }
        if !vault.shows_locked_titles() {
            // Their titles are hidden again.
            self.notify(ChangeKind::Tree, None);
        }
        result
    }

    /// Item paths of the locked notebooks whose titles are hidden now (see
    /// `LibraryItem::title_hidden`). Search and the quick switcher don't
    /// match them by name, which would give the title away.
    pub(crate) fn hidden_title_paths(&self) -> std::collections::HashSet<String> {
        if self.log().vault().shows_locked_titles() {
            return Default::default();
        }
        self.locked_notebook_paths(true).into_iter().collect()
    }

    /// Item paths of the locked notebooks; with `closed_only`, only those
    /// that may not open now.
    pub(crate) fn locked_notebook_paths(&self, closed_only: bool) -> Vec<String> {
        let vault = self.log().vault();
        let tree = self.tree();
        let mut out: Vec<String> = tree
            .paths
            .iter()
            .filter(|(item, _)| {
                tree.entry(item)
                    .filter(|e| e.kind == ItemKind::Notebook)
                    .and_then(|e| e.notebook.as_deref())
                    .is_some_and(|nb| {
                        if closed_only {
                            vault.book_closed(nb)
                        } else {
                            vault.is_locked_book(nb)
                        }
                    })
            })
            .map(|(_, p)| p.clone())
            .collect();
        out.sort();
        out
    }
}
