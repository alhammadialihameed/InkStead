// SPDX-License-Identifier: GPL-3.0-or-later

//! Version history per note (M8, ORG-12), the same API as the UniFFI
//! bindings.

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::{InkLibrary, to_js_error};

#[napi(string_enum = "kebab-case")]
pub enum VersionReason {
    First,
    Edited,
    BeforeChange,
    Restored,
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

#[napi(object)]
pub struct NoteVersion {
    pub id: String,
    pub time_ms: i64,
    pub device_id: String,
    pub device_name: String,
    pub this_device: bool,
    pub reason: VersionReason,
    pub name: Option<String>,
    pub restored_from_ms: Option<i64>,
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

#[napi(string_enum = "lowercase")]
pub enum DiffKind {
    Same,
    Added,
    Removed,
}

#[napi(object)]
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

#[napi]
impl InkLibrary {
    #[napi]
    pub fn note_versions(&self, path: String) -> Result<Vec<NoteVersion>> {
        self.with(|lib| {
            lib.note_versions(&path)
                .map(|v| v.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn version_text(&self, path: String, version: String) -> Result<String> {
        self.with(|lib| lib.version_text(&path, &version).map_err(to_js_error))
    }

    #[napi]
    pub fn version_changes(&self, path: String, version: String) -> Result<Vec<DiffSpan>> {
        self.with(|lib| {
            lib.version_changes(&path, &version)
                .map(|v| v.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn restore_version(&self, path: String, version: String) -> Result<()> {
        self.with(|lib| lib.restore_version(&path, &version).map_err(to_js_error))
    }

    #[napi]
    pub fn name_version(&self, path: String, version: String, name: String) -> Result<()> {
        self.with(|lib| {
            lib.name_version(&path, &version, &name)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn checkpoint_note(&self, path: String) -> Result<bool> {
        self.with(|lib| lib.checkpoint_note(&path).map_err(to_js_error))
    }
}
