// SPDX-License-Identifier: GPL-3.0-or-later

//! Mounts (`docs/collaboration.md` 2.1): a shared library, or a folder or
//! note in one, shown inside another library's tree.
//!
//! A shared item is a library of its own. A mount is a pointer to it in
//! the folder where it belongs: after `share_item` the shared copy takes
//! the place of the original, and someone who joined a shared folder can
//! put it into one of their own libraries. Mounts are synced settings
//! (`collab.mount.<id>`), so they follow the person to their other
//! devices, and name the folder by its item id, so they move along when
//! the folder is renamed or moved. The shared library itself is found on
//! this device by its library id ([`resolve_mount`]); on a device that
//! never joined it, the mount shows as not here.

use serde::{Deserialize, Serialize};

use super::collab::libraries_in;
use super::crypto::random;
use crate::error::{Error, Result};
use crate::ids::ItemId;
use crate::library::{ChangeKind, Library};
use crate::util::hex;

/// Synced setting per mount (empty when removed).
const MOUNT_SETTING: &str = "collab.mount.";

/// What a mount shows.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum MountKind {
    /// A whole shared library.
    Library,
    Folder,
    Note,
    Notebook,
}

/// A shared item shown in this library's tree.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Mount {
    pub id: String,
    /// The item path of the folder it is in (`""` for the root), as the
    /// tree is now.
    pub parent: String,
    /// The name shown.
    pub name: String,
    /// The shared library's id.
    pub library_id: String,
    /// The item inside the shared library (`""` for all of it).
    pub item: String,
    pub kind: MountKind,
}

#[derive(Serialize, Deserialize)]
struct Stored {
    /// The folder's item id, `""` for the root.
    at: String,
    name: String,
    library: String,
    #[serde(default)]
    item: String,
    kind: MountKind,
}

fn valid_name(name: &str) -> Option<String> {
    let name = name.trim();
    (!name.is_empty() && name.chars().count() <= 120 && !name.contains(['/', '\\']))
        .then(|| name.to_owned())
}

/// The kind of the item at `item` in `lib` (`""` is the whole library).
fn kind_in(lib: &Library, item: &str) -> Result<MountKind> {
    if item.is_empty() {
        return Ok(MountKind::Library);
    }
    Ok(match lib.item(item)?.kind {
        crate::tree::ItemKind::Folder => MountKind::Folder,
        crate::tree::ItemKind::Notebook => MountKind::Notebook,
        crate::tree::ItemKind::Note => MountKind::Note,
        other => {
            return Err(Error::InvalidArgument(format!(
                "a {} can't be shown in another library",
                other.as_str()
            )));
        }
    })
}

/// Where the library of a mount is on this device: its folder among the
/// libraries in `libraries_dir` (where the app keeps shared libraries), or
/// `None` when this device doesn't have it.
pub fn resolve_mount(mount: &Mount, libraries_dir: &str) -> Option<String> {
    libraries_in(std::path::Path::new(libraries_dir))
        .into_iter()
        .find(|l| l.id == mount.library_id)
        .map(|l| l.path)
}

impl Library {
    /// Every mount whose folder still exists, by folder and name.
    pub fn mounts(&self) -> Result<Vec<Mount>> {
        let tree = self.tree();
        let settings = self.settings()?;
        let mut out: Vec<Mount> = settings
            .values_with_prefix(MOUNT_SETTING)
            .into_iter()
            .filter_map(|(key, value)| {
                let stored: Stored = serde_json::from_str(&value).ok()?;
                let parent = if stored.at.is_empty() {
                    String::new()
                } else {
                    tree.path(&ItemId::parse(&stored.at).ok()?)?.to_owned()
                };
                Some(Mount {
                    id: key[MOUNT_SETTING.len()..].to_owned(),
                    parent,
                    name: stored.name,
                    library_id: stored.library,
                    item: stored.item,
                    kind: stored.kind,
                })
            })
            .collect();
        out.sort_by(|a, b| {
            (a.parent.as_str(), a.name.to_lowercase())
                .cmp(&(b.parent.as_str(), b.name.to_lowercase()))
        });
        Ok(out)
    }

    /// The mounts directly in `folder` (`""` for the root).
    pub fn mounts_in(&self, folder: &str) -> Result<Vec<Mount>> {
        let folder = crate::paths::normalize(folder)?;
        Ok(self
            .mounts()?
            .into_iter()
            .filter(|m| m.parent == folder)
            .collect())
    }

    /// The folder's id to store, `""` for the root.
    fn mount_at(&self, folder: &str) -> Result<String> {
        let folder = crate::paths::normalize(folder)?;
        if folder.is_empty() {
            return Ok(String::new());
        }
        if self.item(&folder)?.kind != crate::tree::ItemKind::Folder {
            return Err(Error::InvalidArgument(format!(
                "{folder:?} is not a folder"
            )));
        }
        self.tree()
            .id_at(&folder)
            .map(ToString::to_string)
            .ok_or(Error::NotFound(folder))
    }

    /// Shows `item` of the shared library `shared` (`""` for all of it)
    /// in `folder` of this library, named `name` (by default the item's or
    /// the library's name).
    pub fn add_mount(
        &self,
        folder: &str,
        shared: &Library,
        item: &str,
        name: Option<&str>,
    ) -> Result<Mount> {
        if shared.id() == self.id() {
            return Err(Error::InvalidArgument(
                "a library can't be shown inside itself".into(),
            ));
        }
        let item = crate::paths::normalize(item)?;
        let kind = kind_in(shared, &item)?;
        let default = if item.is_empty() {
            shared.name().to_owned()
        } else {
            shared.item(&item)?.name
        };
        let name = valid_name(name.unwrap_or(&default))
            .ok_or_else(|| Error::InvalidArgument("that is not a name".into()))?;
        self.save_mount(Stored {
            at: self.mount_at(folder)?,
            name,
            library: shared.id().to_owned(),
            item,
            kind,
        })
    }

    /// Shows a whole shared library, known by its id and name (from
    /// [`libraries_in`]), in `folder` of this library. For the list of
    /// libraries, where the shared one is not open.
    pub fn add_library_mount(&self, folder: &str, library_id: &str, name: &str) -> Result<Mount> {
        if library_id.is_empty() || library_id == self.id() {
            return Err(Error::InvalidArgument(
                "a library can't be shown inside itself".into(),
            ));
        }
        let name =
            valid_name(name).ok_or_else(|| Error::InvalidArgument("that is not a name".into()))?;
        self.save_mount(Stored {
            at: self.mount_at(folder)?,
            name,
            library: library_id.to_owned(),
            item: String::new(),
            kind: MountKind::Library,
        })
    }

    fn save_mount(&self, stored: Stored) -> Result<Mount> {
        let id = hex(&random::<8>());
        self.set_setting(
            &format!("{MOUNT_SETTING}{id}"),
            &serde_json::to_string(&stored).unwrap_or_default(),
        )?;
        self.notify(ChangeKind::Tree, None);
        self.mounts()?
            .into_iter()
            .find(|m| m.id == id)
            .ok_or(Error::NotFound(id))
    }

    fn stored_mount(&self, id: &str) -> Result<Stored> {
        self.setting(&format!("{MOUNT_SETTING}{id}"))?
            .and_then(|v| serde_json::from_str(&v).ok())
            .ok_or_else(|| Error::NotFound(format!("mount {id}")))
    }

    /// Moves a mount to another folder, or renames it.
    pub fn move_mount(&self, id: &str, folder: &str, name: Option<&str>) -> Result<Mount> {
        let mut stored = self.stored_mount(id)?;
        stored.at = self.mount_at(folder)?;
        if let Some(name) = name {
            stored.name = valid_name(name)
                .ok_or_else(|| Error::InvalidArgument("that is not a name".into()))?;
        }
        self.set_setting(
            &format!("{MOUNT_SETTING}{id}"),
            &serde_json::to_string(&stored).unwrap_or_default(),
        )?;
        self.notify(ChangeKind::Tree, None);
        self.mounts()?
            .into_iter()
            .find(|m| m.id == id)
            .ok_or_else(|| Error::NotFound(id.to_owned()))
    }

    /// Takes a mount out of this library's tree. The shared library and
    /// what is in it stay as they are.
    pub fn remove_mount(&self, id: &str) -> Result<()> {
        self.stored_mount(id)?;
        self.set_setting(&format!("{MOUNT_SETTING}{id}"), "")?;
        self.notify(ChangeKind::Tree, None);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::library::OpenOptions;

    fn lib() -> (tempfile::TempDir, std::sync::Arc<Library>) {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open_shared(dir.path(), OpenOptions::default()).unwrap();
        (dir, lib)
    }

    #[test]
    fn mounts_live_in_folders_and_follow_renames() {
        let (_a, home) = lib();
        let shared_parent = tempfile::tempdir().unwrap();
        let shared_path = shared_parent.path().join("Class");
        let shared = Library::open_shared(&shared_path, OpenOptions::default()).unwrap();
        home.create_folder("", "School").unwrap();
        shared.create_folder("", "Biology").unwrap();
        shared.create_note("Biology", "Cells").unwrap();

        let m = home.add_mount("School", &shared, "Biology", None).unwrap();
        assert_eq!(m.parent, "School");
        assert_eq!(m.name, "Biology");
        assert_eq!(m.kind, MountKind::Folder);
        assert_eq!(m.library_id, shared.id());
        assert_eq!(home.mounts_in("School").unwrap(), vec![m.clone()]);
        assert!(home.mounts_in("").unwrap().is_empty());

        // The folder is renamed: the mount goes along.
        home.rename_item("School", "Uni").unwrap();
        assert_eq!(home.mounts_in("Uni").unwrap()[0].id, m.id);

        // The whole library, at the root, under another name; then moved.
        let all = home.add_mount("", &shared, "", Some("Class")).unwrap();
        assert_eq!(all.kind, MountKind::Library);
        assert_eq!(all.name, "Class");
        let note = home
            .add_mount("", &shared, "Biology/Cells.md", None)
            .unwrap();
        assert_eq!(note.kind, MountKind::Note);
        assert_eq!(note.name, "Cells");
        let moved = home.move_mount(&all.id, "Uni", Some("Class 2")).unwrap();
        assert_eq!(
            (moved.parent.as_str(), moved.name.as_str()),
            ("Uni", "Class 2")
        );
        assert_eq!(home.mounts_in("Uni").unwrap().len(), 2);

        // Found on this device by library id.
        let parent = shared_parent.path().to_str().unwrap();
        assert_eq!(
            resolve_mount(&m, parent).as_deref(),
            Some(shared_path.to_str().unwrap())
        );
        let elsewhere = tempfile::tempdir().unwrap();
        assert!(resolve_mount(&m, elsewhere.path().to_str().unwrap()).is_none());

        // By id and name, from the list of libraries.
        let by_id = home.add_library_mount("", shared.id(), "Class").unwrap();
        assert_eq!((by_id.kind, by_id.item.as_str()), (MountKind::Library, ""));
        assert!(home.add_library_mount("", home.id(), "Me").is_err());
        home.remove_mount(&by_id.id).unwrap();

        home.remove_mount(&note.id).unwrap();
        assert!(home.mounts_in("").unwrap().is_empty());
        assert!(home.remove_mount(&note.id).is_err());

        // Not into itself, not onto a note, not with a bad name.
        assert!(home.add_mount("", &home, "", None).is_err());
        home.create_note("", "Loose").unwrap();
        assert!(home.add_mount("Loose.md", &shared, "", None).is_err());
        assert!(home.add_mount("", &shared, "", Some("a/b")).is_err());
        assert!(home.add_mount("", &shared, "Nope", None).is_err());
    }
}
