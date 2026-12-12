// SPDX-License-Identifier: GPL-3.0-or-later
use crate::{InkLibrary, InksteadError, import::NotebookImport};
#[uniffi::export]
pub fn pdf_has_recoverable_ink(source: String) -> Result<bool, InksteadError> {
    Ok(inkstead_core::import::pdf_has_recoverable_ink(&source)?)
}
#[uniffi::export]
impl InkLibrary {
    pub fn import_pdf_notebook(
        &self,
        source: String,
        parent: String,
    ) -> Result<NotebookImport, InksteadError> {
        self.with(|lib| Ok(lib.import_pdf_notebook(&source, &parent)?.into()))
    }
}
