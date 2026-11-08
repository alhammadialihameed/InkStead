// SPDX-License-Identifier: GPL-3.0-or-later

//! Finishing ORG-19 for ArkTS, the same API as the UniFFI bindings: the
//! import sheet's options, PDF exports with their ink recovered, whole
//! backups, and OneNote through a Microsoft account. The account is kept
//! here and named by a handle, so the network calls can run on a worker
//! thread and return Promises.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use std::collections::HashMap;
use std::path::Path;
use std::sync::{Arc, Mutex, OnceLock};

use inkstead_core as core;
use inkstead_core::exchange as ex;
use inkstead_core::import as imp;
use napi_derive_ohos::napi;
use napi_ohos::bindgen_prelude::AsyncTask;
use napi_ohos::{Env, Error, Result, Task};

use crate::exchange::ImportReport;
use crate::import::NotebookImport;
use crate::transport::CloudAuthRequest;
use crate::{InkLibrary, to_js_error};

#[napi(object)]
#[derive(Clone, Copy)]
pub struct ImportOptions {
    pub keep_folders: bool,
    pub keep_ink: bool,
    pub recordings: bool,
}

impl From<ImportOptions> for imp::ImportOptions {
    fn from(o: ImportOptions) -> Self {
        imp::ImportOptions {
            keep_folders: o.keep_folders,
            keep_ink: o.keep_ink,
            recordings: o.recordings,
        }
    }
}

#[napi]
pub fn is_backup_file(name: String) -> bool {
    ex::is_backup_file(&name)
}

#[napi]
pub fn is_pdf_file(name: String) -> bool {
    imp::is_pdf_file(&name)
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn import_notebook_with(
        &self,
        source_path: String,
        parent: String,
        options: ImportOptions,
    ) -> Result<NotebookImport> {
        self.inner
            .import_notebook_with(&source_path, &parent, &options.into())
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn import_pdf_export(
        &self,
        source_path: String,
        parent: String,
        options: ImportOptions,
    ) -> Result<NotebookImport> {
        self.inner
            .import_pdf_export(&source_path, &parent, &options.into())
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn import_app_export_with(
        &self,
        path: String,
        parent: String,
        options: ImportOptions,
    ) -> Result<ImportReport> {
        self.inner
            .import_app_export_with(Path::new(&path), &parent, &options.into())
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn import_backup(
        &self,
        path: String,
        parent: String,
        options: ImportOptions,
    ) -> Result<ImportReport> {
        self.inner
            .import_backup(Path::new(&path), &parent, &options.into())
            .map(Into::into)
            .map_err(to_js_error)
    }

    /// Imports notebooks or sections of the signed-in account `handle`
    /// into a new folder in `parent`, on a worker thread.
    #[napi(ts_return_type = "Promise<ImportReport>")]
    pub fn import_onenote(
        &self,
        handle: String,
        ids: Vec<String>,
        parent: String,
        options: ImportOptions,
    ) -> AsyncTask<ImportTask> {
        let inner = Arc::clone(&self.inner);
        AsyncTask::new(ImportTask::new(move || {
            let account = account(&handle)?;
            account.import(&inner, &ids, &parent, &options.into())
        }))
    }
}

#[napi(object)]
pub struct OneNoteSection {
    pub id: String,
    pub name: String,
    pub groups: Vec<String>,
}

#[napi(object)]
pub struct OneNoteNotebook {
    pub id: String,
    pub name: String,
    pub sections: Vec<OneNoteSection>,
}

#[napi(object)]
pub struct OneNoteProgress {
    pub sections_done: u32,
    pub sections: u32,
    pub pages_done: u32,
    pub pages: u32,
    pub title: String,
}

fn accounts() -> &'static Mutex<HashMap<String, Arc<ex::OneNoteAccount>>> {
    static A: OnceLock<Mutex<HashMap<String, Arc<ex::OneNoteAccount>>>> = OnceLock::new();
    A.get_or_init(Default::default)
}

fn account(handle: &str) -> core::Result<Arc<ex::OneNoteAccount>> {
    accounts()
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .get(handle)
        .cloned()
        .ok_or_else(|| {
            core::Error::InvalidArgument("signed out of Microsoft: sign in again".into())
        })
}

/// Runs a OneNote call on a worker thread; `T` is what the core gives,
/// `J` what ArkTS gets.
macro_rules! task {
    ($name:ident, $t:ty, $j:ty, $conv:expr) => {
        pub struct $name(Option<Box<dyn FnOnce() -> core::Result<$t> + Send>>);

        impl $name {
            fn new(f: impl FnOnce() -> core::Result<$t> + Send + 'static) -> Self {
                $name(Some(Box::new(f)))
            }
        }

        impl Task for $name {
            type Output = $t;
            type JsValue = $j;

            fn compute(&mut self) -> Result<Self::Output> {
                let run = self
                    .0
                    .take()
                    .ok_or_else(|| Error::from_reason("already run"))?;
                run().map_err(to_js_error)
            }

            fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
                Ok($conv(output))
            }
        }
    };
}

task!(SignInTask, String, String, |h: String| h);
task!(
    NotebooksTask,
    Vec<ex::OneNoteNotebook>,
    Vec<OneNoteNotebook>,
    notebooks_to_js
);
task!(
    ImportTask,
    ex::ImportReport,
    ImportReport,
    |r: ex::ImportReport| ImportReport::from(r)
);

#[napi]
pub fn onenote_sign_in_start(client_id: String, redirect_uri: String) -> Result<CloudAuthRequest> {
    ex::onenote_sign_in_start(&client_id, &redirect_uri)
        .map(Into::into)
        .map_err(to_js_error)
}

#[napi]
pub fn is_onenote_sign_in(redirect_url: String) -> bool {
    ex::is_onenote_sign_in(&redirect_url)
}

/// Finishes the sign-in on a worker thread; resolves to the account's
/// handle.
#[napi(ts_return_type = "Promise<string>")]
pub fn onenote_sign_in_finish(redirect_url: String) -> AsyncTask<SignInTask> {
    AsyncTask::new(SignInTask::new(move || {
        let account = ex::onenote_sign_in_finish(&redirect_url)?;
        static NEXT: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
        let handle = format!(
            "onenote-{}",
            NEXT.fetch_add(1, std::sync::atomic::Ordering::SeqCst)
        );
        accounts()
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .insert(handle.clone(), Arc::new(account));
        Ok(handle)
    }))
}

fn notebooks_to_js(v: Vec<ex::OneNoteNotebook>) -> Vec<OneNoteNotebook> {
    v.into_iter()
        .map(|n| OneNoteNotebook {
            id: n.id,
            name: n.name,
            sections: n
                .sections
                .into_iter()
                .map(|s| OneNoteSection {
                    id: s.id,
                    name: s.name,
                    groups: s.groups,
                })
                .collect(),
        })
        .collect()
}

/// The account's notebooks with their sections, on a worker thread.
#[napi(ts_return_type = "Promise<Array<OneNoteNotebook>>")]
pub fn onenote_notebooks(handle: String) -> AsyncTask<NotebooksTask> {
    AsyncTask::new(NotebooksTask::new(move || account(&handle)?.notebooks()))
}

#[napi]
pub fn onenote_progress(handle: String) -> OneNoteProgress {
    let p = account(&handle).map(|a| a.progress()).unwrap_or_default();
    OneNoteProgress {
        sections_done: p.sections_done,
        sections: p.sections,
        pages_done: p.pages_done,
        pages: p.pages,
        title: p.title,
    }
}

#[napi]
pub fn onenote_cancel(handle: String) {
    if let Ok(a) = account(&handle) {
        a.cancel();
    }
}

/// Forgets the account and its tokens.
#[napi]
pub fn onenote_sign_out(handle: String) {
    let removed = accounts()
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .remove(&handle);
    if let Some(a) = removed {
        a.sign_out();
    }
}
