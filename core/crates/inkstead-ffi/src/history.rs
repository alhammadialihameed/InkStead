// SPDX-License-Identifier: GPL-3.0-or-later

//! Version history per note (M8, ORG-12): the timeline, a version's text
//! and changes, restore and names.

use inkstead_core as core;

use crate::{InkLibrary, InksteadError};

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum VersionReason {
    /// The note as it was when version history first saw it.
    First,
    /// After a stretch of editing, or when the note was closed.
    Edited,
    /// Just before a restore, a large paste or delete, or a change made
    /// outside Inkstead.
    BeforeChange,
    /// Right after an older version was restored.
    Restored,
    /// The file was changed outside Inkstead.
    External,
}

impl From<core::VersionReason> for VersionReason {
    fn from(r: core::VersionReason) -> Self {
        match r {
            core::VersionReason::First => VersionReason::First,
            core::VersionReason::Edited => VersionReason::Edited,
            core::VersionReason::BeforeChange => VersionReason::BeforeChange,
            core::VersionReason::Restored => VersionReason::Restored,
            core::VersionReason::External => VersionReason::External,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct NoteVersion {
    pub id: String,
    pub time_ms: i64,
    pub device_id: String,
    /// The device's sync name; empty when it had none.
    pub device_name: String,
    pub this_device: bool,
    pub reason: VersionReason,
    pub name: Option<String>,
    /// For a restore: the time of the version brought back.
    pub restored_from_ms: Option<i64>,
    /// Length of the text in UTF-16 code units.
    pub length: u32,
}

impl From<core::NoteVersion> for NoteVersion {
    fn from(v: core::NoteVersion) -> Self {
        NoteVersion {
            id: v.id,
            time_ms: v.time_ms,
            device_id: v.device_id,
            device_name: v.device_name,
            this_device: v.this_device,
            reason: v.reason.into(),
            name: v.name,
            restored_from_ms: v.restored_from_ms,
            length: v.length,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum DiffKind {
    Same,
    Added,
    Removed,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct DiffSpan {
    pub kind: DiffKind,
    pub text: String,
}

impl From<core::DiffSpan> for DiffSpan {
    fn from(s: core::DiffSpan) -> Self {
        DiffSpan {
            kind: match s.kind {
                core::DiffKind::Same => DiffKind::Same,
                core::DiffKind::Added => DiffKind::Added,
                core::DiffKind::Removed => DiffKind::Removed,
            },
            text: s.text,
        }
    }
}

#[uniffi::export]
impl InkLibrary {
    /// The saved versions of a note, newest first.
    pub fn note_versions(&self, path: String) -> Result<Vec<NoteVersion>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .note_versions(&path)?
                .into_iter()
                .map(Into::into)
                .collect())
        })
    }

    /// The text of a version, for the preview.
    pub fn version_text(&self, path: String, version: String) -> Result<String, InksteadError> {
        self.with(|lib| Ok(lib.version_text(&path, &version)?))
    }

    /// What changed in a version against the one before it, word by word.
    pub fn version_changes(
        &self,
        path: String,
        version: String,
    ) -> Result<Vec<DiffSpan>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .version_changes(&path, &version)?
                .into_iter()
                .map(Into::into)
                .collect())
        })
    }

    /// Makes the note's text what it was in `version`, as a normal edit
    /// that syncs and can be undone. An open editor reads the note's text
    /// again afterwards.
    pub fn restore_version(&self, path: String, version: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.restore_version(&path, &version)?))
    }

    /// Names a version, or clears the name with an empty one.
    pub fn name_version(
        &self,
        path: String,
        version: String,
        name: String,
    ) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.name_version(&path, &version, &name)?))
    }

    /// Saves a version if the note changed since the newest one. Call it
    /// when a note is closed. True when a version was saved.
    pub fn checkpoint_note(&self, path: String) -> Result<bool, InksteadError> {
        self.with(|lib| Ok(lib.checkpoint_note(&path)?))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn versions_through_the_bindings() {
        let dir = tempfile::tempdir().unwrap();
        let lib = crate::open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let item = lib.create_note(String::new(), "Plan".into()).unwrap();
        let note = lib.open_note(item.path.clone()).unwrap();
        let first = note.text();
        note.set_text("# Plan\n\nChanged\n".into());
        assert!(lib.checkpoint_note(item.path.clone()).unwrap());
        let versions = lib.note_versions(item.path.clone()).unwrap();
        assert_eq!(versions.len(), 2);
        assert_eq!(versions[1].reason, VersionReason::First);
        assert!(
            lib.version_changes(item.path.clone(), versions[0].id.clone())
                .unwrap()
                .iter()
                .any(|s| s.kind == DiffKind::Added && s.text.contains("Changed"))
        );
        lib.restore_version(item.path.clone(), versions[1].id.clone())
            .unwrap();
        assert_eq!(note.text(), first);
        lib.name_version(item.path.clone(), versions[1].id.clone(), "Start".into())
            .unwrap();
        let versions = lib.note_versions(item.path).unwrap();
        assert_eq!(versions[0].reason, VersionReason::Restored);
        assert_eq!(versions.last().unwrap().name.as_deref(), Some("Start"));
    }
}
