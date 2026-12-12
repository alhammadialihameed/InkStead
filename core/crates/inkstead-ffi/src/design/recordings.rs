// SPDX-License-Identifier: GPL-3.0-or-later
use crate::{InkLibrary, InksteadError};

#[uniffi::export(callback_interface)]
pub trait RecordingSampler: Send + Sync {
    /// Read up to 2048 mono samples per window, evenly spaced from the start.
    /// The tree lock is free during this call. The file may move or become
    /// protected. Return an empty list on failure. Core rechecks the source
    /// before it returns or caches any waveform.
    fn windows(&self, file: String, count: u32) -> Vec<Vec<f32>>;
}

#[derive(uniffi::Record)]
pub struct RecordingPage {
    pub rows: Vec<RecordingRow>,
    pub total: u64,
    pub skipped_locked: u32,
    pub skipped_unreadable: u32,
}

#[derive(uniffi::Record)]
pub struct RecordingRow {
    pub path: String,
    pub owner: String,
    pub id: String,
    pub title: String,
    pub started_ms: i64,
    pub duration_ms: u64,
    pub has_transcript: bool,
    pub local: bool,
    pub waveform: Option<Vec<u8>>,
}

#[uniffi::export]
impl InkLibrary {
    pub fn recordings_overview(
        &self,
        offset: u64,
        limit: u32,
        sampler: Box<dyn RecordingSampler>,
    ) -> Result<RecordingPage, InksteadError> {
        self.with(|lib| {
            let page = lib.recordings_overview(offset, limit, |path, count| {
                sampler.windows(path.to_string_lossy().into_owned(), count)
            })?;
            Ok(RecordingPage {
                total: page.total,
                skipped_locked: page.skipped_locked,
                skipped_unreadable: page.skipped_unreadable,
                rows: page
                    .rows
                    .into_iter()
                    .map(|r| RecordingRow {
                        path: r.path,
                        owner: r.owner,
                        id: r.id,
                        title: r.title,
                        started_ms: r.started_ms,
                        duration_ms: r.duration_ms,
                        has_transcript: r.has_transcript,
                        local: r.local,
                        waveform: r.waveform,
                    })
                    .collect(),
            })
        })
    }
}

#[test]
fn voice_waveform_crosses_the_binding_once() {
    struct Sampler;
    impl RecordingSampler for Sampler {
        fn windows(&self, file: String, count: u32) -> Vec<Vec<f32>> {
            assert!(file.ends_with("/audio/one.m4a"));
            assert_eq!(count, 32);
            vec![vec![0.4]; 32]
        }
    }
    let (dir, lib) = super::library();
    let owner = lib.voice_inbox().unwrap();
    let note = lib.open_note(owner.clone()).unwrap();
    note.set_text("<!-- inkstead:voice id=v_1 at=2026-10-25T09:14:02.120Z dur=2 -->\n### Morning\n![[audio/one.m4a]]\n".into());
    note.save().unwrap();
    let audio = dir.path().join("Voice notes/audio");
    std::fs::create_dir_all(&audio).unwrap();
    std::fs::write(audio.join("one.m4a"), [1]).unwrap();
    let page = lib.recordings_overview(0, 1, Box::new(Sampler)).unwrap();
    assert_eq!(page.total, 1);
    let r = &page.rows[0];
    assert_eq!(r.owner, owner);
    assert_eq!(r.duration_ms, 2000);
    assert_eq!(r.waveform.as_deref(), Some([255; 32].as_slice()));
}
