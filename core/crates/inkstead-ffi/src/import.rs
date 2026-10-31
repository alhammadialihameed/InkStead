// SPDX-License-Identifier: GPL-3.0-or-later

//! Import of Goodnotes and Notability notebooks (M8).

use core::import as imp;
use inkstead_core as core;

use crate::library::LibraryItem;
use crate::{InkLibrary, InksteadError};

/// Something that was not taken over, or not exactly.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct NotebookIssue {
    /// `shape-as-ink`, `shape-fill`, `unknown-element`,
    /// `unreadable-stroke`, `image-format`, `missing-attachment`, `audio`,
    /// `text-style`, `template`, `pdf-split` or `pdf-page-repeated`; see
    /// `inkstead_core::import::ImportIssue`.
    pub code: String,
    pub count: u32,
    /// Pages from 1; empty for the notebook as a whole.
    pub pages: Vec<u32>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct NotebookImport {
    /// `goodnotes` or `notability`.
    pub format: String,
    pub title: String,
    /// A notebook for the pages on paper, a PDF for pages written on one.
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

/// True for `.goodnotes` and `.note` file names.
#[uniffi::export]
pub fn is_notebook_file(name: String) -> bool {
    imp::is_notebook_file(&name)
}

#[uniffi::export]
impl InkLibrary {
    /// Imports a Goodnotes or Notability notebook into `parent`, with the
    /// ink as strokes. Nothing is written when the file cannot be read.
    pub fn import_notebook(
        &self,
        source_path: String,
        parent: String,
    ) -> Result<NotebookImport, InksteadError> {
        self.with(|lib| Ok(lib.import_notebook(&source_path, &parent)?.into()))
    }
}
