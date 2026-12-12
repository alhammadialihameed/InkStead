// SPDX-License-Identifier: GPL-3.0-or-later
use crate::{InkLibrary, InksteadError};
#[derive(uniffi::Record)]
pub struct SlideMarks {
    pub id: String,
    pub data: Vec<u8>,
    pub stale: bool,
    pub ambiguous: bool,
}
#[uniffi::export]
impl InkLibrary {
    pub fn slide_marks(
        &self,
        path: String,
        text: String,
    ) -> Result<Vec<SlideMarks>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .slide_marks(&path, &text)?
                .into_iter()
                .map(|m| SlideMarks {
                    id: m.id,
                    data: m.data,
                    stale: m.stale,
                    ambiguous: m.ambiguous,
                })
                .collect())
        })
    }
    pub fn save_slide_marks(
        &self,
        path: String,
        id: String,
        data: Vec<u8>,
    ) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.save_slide_marks(&path, &id, &data)?))
    }
}
#[test]
fn marks_follow_content() {
    let (_dir, lib) = super::library();
    let path = lib.create_note("".into(), "Slides".into()).unwrap().path;
    let note = lib.open_note(path.clone()).unwrap();
    note.set_text("First\n---\nSecond".into());
    let load = || lib.slide_marks(path.clone(), note.text()).unwrap();
    let key = load()[0].id.clone();
    lib.save_slide_marks(path.clone(), key.clone(), vec![251, 255])
        .unwrap();
    let text = note.text();
    assert!(
        lib.slides(path.clone(), text.clone()).unwrap().slides[0]
            .notes
            .is_empty()
    );
    let first = text.split("\n---").next().unwrap();
    note.set_text(format!("Second\n---\n{first}"));
    assert_eq!(load()[1].data, [251, 255]);
    note.set_text(note.text().replace("First", "Other"));
    assert!(load()[1].stale);
    assert!(load()[1].data.is_empty());
    assert!(
        lib.save_slide_marks(path.clone(), key.clone(), vec![1])
            .is_err()
    );
    note.set_text(format!("{first}\n---\nFirst"));
    assert!(load().iter().all(|s| s.ambiguous && s.data.is_empty()));
    note.set_text("Second".into());
    assert!(load()[0].data.is_empty());
}
