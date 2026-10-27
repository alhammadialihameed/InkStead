// SPDX-License-Identifier: GPL-3.0-or-later

//! Quick capture (ORG-14): a new note or notebook in the inbox folder,
//! named after the moment (`Inbox/2026-10-25 14.32.md`), from a widget, a
//! shortcut, a tile or the lock screen. The manifest entry records where it
//! came from (`capturedVia`).

use crate::crdt::origin;
use crate::error::{Error, Result};
use crate::library::{ChangeKind, Library};
use crate::paths;
use crate::templates::{format_date, setting_str};
use crate::tree::{ItemKind, LibraryItem};

/// The inbox folder by default.
pub const DEFAULT_FOLDER: &str = "Inbox";
/// The default name (Moment format).
pub const DEFAULT_NAME: &str = "YYYY-MM-DD HH.mm";

impl Library {
    /// Creates a note (`kind` `note`) or notebook (`notebook`) in the inbox
    /// (`quickCapture.folder`, made again when it was deleted), named with
    /// `quickCapture.nameFormat`. `via` (`widget`, `shortcut`, `tile`,
    /// `lockscreen`, ...) is recorded as `capturedVia`.
    pub fn quick_capture(&self, kind: &str, via: &str) -> Result<LibraryItem> {
        self.quick_capture_at(kind, via, 0)
    }

    pub(crate) fn quick_capture_at(
        &self,
        kind: &str,
        via: &str,
        now_ms: i64,
    ) -> Result<LibraryItem> {
        let folder = setting_str(self, "quickCapture.folder")
            .map(|f| f.trim().trim_matches('/').to_owned())
            .filter(|f| !f.is_empty())
            .unwrap_or_else(|| DEFAULT_FOLDER.to_owned());
        let format = setting_str(self, "quickCapture.nameFormat")
            .filter(|f| !f.trim().is_empty())
            .unwrap_or_else(|| DEFAULT_NAME.to_owned());
        let lang = setting_str(self, "quickCapture.lang").unwrap_or_else(|| "en".to_owned());
        let name = format_date(&format, now_ms, &lang);
        let folder = paths::normalize(&folder)?;
        self.make_folders(&folder)?;
        let item = match kind {
            "note" | "" => self.create_note(&folder, &name)?,
            "notebook" => self.create_notebook_in(&folder, &name)?,
            other => {
                return Err(Error::InvalidArgument(format!(
                    "{other:?} is not a capture kind (note, notebook)"
                )));
            }
        };
        if !via.trim().is_empty()
            && let Some(id) = self.item_id(&item.path)
        {
            let _guard = self.lock_tree();
            self.manifest
                .set_extra(&id, "capturedVia", via.trim(), origin::LOCAL_UI);
            self.commit_manifest()?;
        }
        self.notify(ChangeKind::Tree, None);
        Ok(item)
    }

    /// Where a captured item came from.
    pub fn captured_via(&self, path: &str) -> Option<String> {
        let id = self.item_id(path)?;
        self.manifest.extra(&id, "capturedVia")
    }

    /// Makes the folders of `folder` that are missing.
    fn make_folders(&self, folder: &str) -> Result<()> {
        let mut path = String::new();
        for part in folder.split('/').filter(|p| !p.is_empty()) {
            let next = paths::join(&path, part);
            match self.item(&next) {
                Ok(i) if i.kind == ItemKind::Folder => {}
                Ok(_) => {
                    return Err(Error::InvalidArgument(format!("{next} is not a folder")));
                }
                Err(_) => {
                    self.create_folder(&path, part)?;
                }
            }
            path = next;
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use crate::library::Library;
    use crate::tree::ItemKind;
    use chrono::TimeZone;

    #[test]
    fn names_and_recreated_inbox() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let at = chrono::Local
            .with_ymd_and_hms(2026, 10, 25, 14, 32, 0)
            .single()
            .unwrap()
            .timestamp_millis();
        let n = lib.quick_capture_at("note", "widget", at).unwrap();
        assert_eq!(n.path, "Inbox/2026-10-25 14.32.md");
        assert_eq!(lib.captured_via(&n.path).as_deref(), Some("widget"));
        let again = lib.quick_capture_at("note", "shortcut", at).unwrap();
        assert_eq!(again.path, "Inbox/2026-10-25 14.32 (2).md");
        let nb = lib.quick_capture_at("notebook", "tile", at).unwrap();
        assert_eq!(nb.kind, ItemKind::Notebook);
        assert_eq!(nb.path, "Inbox/2026-10-25 14.32.ink");
        // The inbox was deleted: it comes back.
        lib.trash_item("Inbox").unwrap();
        assert!(lib.item("Inbox").is_err());
        let n = lib.quick_capture_at("note", "lockscreen", at).unwrap();
        assert_eq!(n.path, "Inbox/2026-10-25 14.32.md");
        assert_eq!(lib.item("Inbox").unwrap().kind, ItemKind::Folder);
        assert!(lib.quick_capture_at("photo", "", at).is_err());
        lib.set_setting("quickCapture.folder", "\"Capture/Quick\"")
            .unwrap();
        let n = lib.quick_capture_at("note", "", at).unwrap();
        assert_eq!(n.path, "Capture/Quick/2026-10-25 14.32.md");
        assert_eq!(lib.captured_via(&n.path), None);
    }
}
