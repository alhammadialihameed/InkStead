// SPDX-License-Identifier: GPL-3.0-or-later
#[uniffi::export]
impl crate::InkDocument {
    pub fn annotated_pages(&self) -> Result<Vec<u32>, crate::InksteadError> {
        Ok(self.inner.annotated_pages()?)
    }
}
