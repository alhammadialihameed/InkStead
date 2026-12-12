// SPDX-License-Identifier: GPL-3.0-or-later
use crate::{InkLibrary, InksteadError};
#[derive(uniffi::Record)]
pub struct ReadingPosition {
    pub page: Option<u32>,
    pub total: Option<u32>,
    pub fraction: Option<f64>,
}
#[uniffi::export]
impl InkLibrary {
    pub fn reading_position(&self, path: String) -> Result<Option<ReadingPosition>, InksteadError> {
        self.with(|lib| {
            Ok(lib.reading_position(&path)?.map(|p| ReadingPosition {
                page: p.page,
                total: p.total,
                fraction: p.fraction,
            }))
        })
    }
}
#[test]
fn current_notebook_page() {
    let (_dir, lib) = super::library();
    let item = lib.create_notebook_in("".into(), "Read".into()).unwrap();
    assert!(lib.reading_position(item.path.clone()).unwrap().is_none());
    let book = lib.open_notebook(item.notebook_id.unwrap()).unwrap();
    let id = book.add_page(1, "blank".into()).unwrap().id;
    lib.set_position(item.path.clone(), Some(id.clone()))
        .unwrap();
    let pos = lib.reading_position(item.path.clone()).unwrap().unwrap();
    assert_eq!((pos.page, pos.total), (Some(1), Some(2)));
    book.delete_page(id).unwrap();
    assert!(lib.reading_position(item.path).unwrap().is_none());
}
