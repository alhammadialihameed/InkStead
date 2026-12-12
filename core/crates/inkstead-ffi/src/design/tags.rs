// SPDX-License-Identifier: GPL-3.0-or-later
use crate::{InkLibrary, InksteadError};

#[derive(uniffi::Record)]
pub struct TagRemoval {
    pub matched: u32,
    pub changed: Vec<String>,
    pub pending: Vec<String>,
    pub locked: Vec<String>,
    pub failed: Vec<String>,
}
#[uniffi::export]
impl InkLibrary {
    pub fn remove_tag_everywhere(
        &self,
        tag: String,
        include_subtags: bool,
        preview: bool,
    ) -> Result<TagRemoval, InksteadError> {
        self.with(|lib| {
            let r = lib.remove_tag_everywhere(&tag, include_subtags, preview)?;
            Ok(TagRemoval {
                matched: r.matched,
                changed: r.changed,
                pending: r.pending,
                locked: r.locked,
                failed: r.failed,
            })
        })
    }
}
#[test]
fn remove_parent() {
    let (_dir, lib) = super::library();
    let path = lib.create_note("".into(), "Tagged".into()).unwrap().path;
    let note = lib.open_note(path.clone()).unwrap();
    note.set_text("#parent #parent/child #parents".into());
    note.save().unwrap();
    let run = |sub, preview| {
        lib.remove_tag_everywhere("Parent".into(), sub, preview)
            .unwrap()
    };
    assert_eq!(run(false, true).pending, [path.clone()]);
    assert_eq!(run(false, false).changed, [path.clone()]);
    assert_eq!(note.text(), "#parent/child #parents");
    assert_eq!(run(false, false).matched, 0);
    assert_eq!(run(true, false).changed, [path]);
    assert_eq!(note.text(), "#parents");
}
