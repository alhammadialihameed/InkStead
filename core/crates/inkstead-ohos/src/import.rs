// SPDX-License-Identifier: GPL-3.0-or-later

//! Import of Goodnotes and Notability notebooks (M8), the same API as the
//! UniFFI bindings.

// The free function is called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use core::import as imp;
use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::library::LibraryItem;
use crate::{InkLibrary, to_js_error};

#[napi(object)]
pub struct NotebookIssue {
    pub code: String,
    pub count: u32,
    pub pages: Vec<u32>,
}

#[napi(object)]
pub struct NotebookImport {
    pub format: String,
    pub title: String,
    pub items: Vec<LibraryItem>,
    pub pages: u32,
    pub strokes: u32,
    pub images: u32,
    pub texts: u32,
    pub issues: Vec<NotebookIssue>,
}

impl From<imp::NotebookImport> for NotebookImport {
    fn from(r: imp::NotebookImport) -> Self {
        NotebookImport {
            format: r.format,
            title: r.title,
            items: r.items.into_iter().map(Into::into).collect(),
            pages: r.pages,
            strokes: r.strokes,
            images: r.images,
            texts: r.texts,
            issues: r
                .issues
                .into_iter()
                .map(|i| NotebookIssue {
                    code: i.code,
                    count: i.count,
                    pages: i.pages,
                })
                .collect(),
        }
    }
}

#[napi]
pub fn is_notebook_file(name: String) -> bool {
    imp::is_notebook_file(&name)
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn import_notebook(&self, source_path: String, parent: String) -> Result<NotebookImport> {
        self.with(|lib| {
            lib.import_notebook(&source_path, &parent)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }
}
