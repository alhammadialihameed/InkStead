// SPDX-License-Identifier: GPL-3.0-or-later

//! Speech (M5): voice notes in a chat view (AUD-07), transcription on the
//! device (AUD-08), speech models (AUD-09), speakers (AUD-10) and the
//! transcript panel (AUD-11).
//!
//! A transcript sits next to its recording: `r_<ULID>.vtt` in a notebook's
//! `audio/` folder, or `2026-10-25 091402.vtt` next to a voice note, each
//! with a `.transcript.json`. Recordings are named by their library path
//! (`Courses/Biology.ink/audio/r_….m4a`, `Voice notes/audio/….m4a`). The
//! formats are in `docs/formats/transcript-format.md`.

pub mod engine;
pub mod jobs;
pub mod live;
pub mod models;
pub mod sidecar;
pub mod speakers;
pub mod transcript;
pub mod vad;
pub mod voice;
pub mod voicefile;
#[cfg(feature = "whisper")]
pub mod whisper;

use std::collections::HashSet;
use std::sync::Mutex;
use std::sync::atomic::AtomicBool;

pub use engine::{EngineInfo, EngineSegment, SpeakerDiarizer, SpeechEngine, SpeechRequest};
pub use jobs::{Job, JobInput, JobOptions, JobState, built_in_engine};
pub use live::{LiveStart, LiveText};
pub use models::{CatalogEntry, Download, DownloadState, Installed, ModelState, Tier};
pub use sidecar::{Filtered, Stored};
pub use transcript::{Cue, Format, Match, Meta, Piece, Transcript, Turn, Word};
pub use voice::{Conversation, TranscriptState, VoiceKind, VoiceMessage, VoiceNoteStart};

use crate::error::{Error, Result};
use crate::library::{ChangeKind, Library};
use crate::paths;

/// Speech state of a library on this device.
#[derive(Default)]
pub(crate) struct Speech {
    /// The job list, loaded on first use.
    pub(crate) jobs: Mutex<Option<Vec<Job>>>,
    pub(crate) paused: AtomicBool,
    /// The job being run now.
    pub(crate) running: Mutex<Option<String>>,
    pub(crate) cancelled: Mutex<HashSet<String>>,
    /// The voice note being recorded.
    pub(crate) voice: Mutex<Option<voice::VoiceSession>>,
    pub(crate) downloads: models::Downloads,
    /// The live transcript of the recording running now.
    pub(crate) live: Mutex<Option<std::sync::Arc<live::LiveSession>>>,
    /// The loaded speaker model.
    pub(crate) speakers: Mutex<Option<(std::path::PathBuf, std::sync::Arc<speakers::Embedder>)>>,
    #[cfg(feature = "whisper")]
    pub(crate) whisper: Mutex<Option<(std::path::PathBuf, std::sync::Arc<whisper::Whisper>)>>,
}

/// True for the library path of a recording a transcript can belong to:
/// a notebook recording or a voice note.
pub fn is_recording_path(path: &str) -> bool {
    let name = paths::name(path);
    let audio_file = name.ends_with(".m4a") || name.ends_with(".aac");
    let parent = paths::parent(path);
    let in_notebook = paths::name(parent) == crate::audio::DIR
        && paths::name(paths::parent(parent)).ends_with(".ink");
    audio_file && (in_notebook || parent == paths::join(voice::VOICE_DIR, voice::AUDIO_DIR))
}

impl Library {
    fn recording_abs(&self, audio: &str) -> Result<(String, std::path::PathBuf)> {
        let rel = paths::normalize(audio)?;
        if !is_recording_path(&rel) {
            return Err(Error::InvalidArgument(format!("{rel} is not a recording")));
        }
        let abs = paths::fs_path(self.root(), &rel);
        Ok((rel, abs))
    }

    /// The transcript of a recording, `None` when there is none yet. A
    /// transcript still being made has `complete` false and `done_ms`.
    pub fn transcript(&self, audio: &str) -> Result<Option<Stored>> {
        let (_, abs) = self.recording_abs(audio)?;
        sidecar::read(&abs)
    }

    fn change_transcript(
        &self,
        audio: &str,
        f: impl FnOnce(&mut Transcript) -> bool,
    ) -> Result<Stored> {
        let (rel, abs) = self.recording_abs(audio)?;
        let mut stored =
            sidecar::read(&abs)?.ok_or_else(|| Error::NotFound(format!("transcript of {rel}")))?;
        if !f(&mut stored.transcript) {
            return Err(Error::InvalidArgument("no such cue".into()));
        }
        sidecar::write(&abs, &stored)?;
        self.transcript_changed(&rel, &stored)?;
        Ok(stored)
    }

    /// Replaces the text of a cue (AUD-11 editing); word times stay.
    pub fn edit_transcript_cue(&self, audio: &str, cue: usize, text: &str) -> Result<Stored> {
        self.change_transcript(audio, |t| t.edit_cue(cue, text))
    }

    /// Names a speaker of a recording ("Teacher"); all cues follow.
    pub fn rename_transcript_speaker(&self, audio: &str, key: &str, name: &str) -> Result<Stored> {
        self.change_transcript(audio, |t| {
            t.rename_speaker(key, name);
            true
        })
    }

    /// Gives a cue to another speaker; an empty `key` makes a new one.
    pub fn assign_transcript_speaker(&self, audio: &str, cue: usize, key: &str) -> Result<Stored> {
        self.change_transcript(audio, |t| {
            let key = if key.trim().is_empty() {
                t.new_speaker_key()
            } else {
                key.trim().to_owned()
            };
            t.assign_speaker(cue, &key)
        })
    }

    /// "Search transcript" in one recording, without case or accents.
    pub fn search_transcript(&self, audio: &str, query: &str) -> Result<Vec<Match>> {
        Ok(self
            .transcript(audio)?
            .map(|s| s.transcript.search(query, &crate::text::fold))
            .unwrap_or_default())
    }

    /// "Export transcript": Markdown with time links, plain text, WebVTT
    /// or SRT. `pause_ms` starts a new paragraph after a longer pause.
    pub fn export_transcript(&self, audio: &str, format: Format, pause_ms: u64) -> Result<String> {
        let (rel, _) = self.recording_abs(audio)?;
        let stored = self
            .transcript(&rel)?
            .ok_or_else(|| Error::NotFound(format!("transcript of {rel}")))?;
        Ok(stored.transcript.export(format, &rel, pause_ms))
    }

    /// Removes a recording's transcript (before transcribing again).
    pub fn delete_transcript(&self, audio: &str) -> Result<()> {
        let (rel, abs) = self.recording_abs(audio)?;
        sidecar::remove(&abs)?;
        self.notify(ChangeKind::Document, Some(rel));
        Ok(())
    }

    /// After a transcript was written: the notebook names it in the
    /// recording's metadata, a voice note shows its text, and the apps
    /// hear about it.
    pub(crate) fn transcript_changed(&self, audio: &str, stored: &Stored) -> Result<()> {
        let parent = paths::parent(audio);
        let notebook_path = paths::parent(parent);
        if paths::name(parent) == crate::audio::DIR && notebook_path.ends_with(".ink") {
            let notebook_path = notebook_path.to_owned();
            let rec = paths::name(audio)
                .rsplit_once('.')
                .map_or("", |(stem, _)| stem)
                .to_owned();
            let book_id = self
                .tree()
                .id_at(&notebook_path)
                .and_then(|id| self.tree().entry(id).and_then(|e| e.notebook.clone()))
                .and_then(|nb| crate::ids::NotebookId::parse(&nb).ok());
            if let Some(nb) = book_id
                && stored.complete
            {
                let book = self.open_notebook_shared(&nb)?;
                let recording = book
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .recording(&rec);
                if let Some(mut r) = recording {
                    let vtt = format!("{rec}.{}", sidecar::VTT_EXT);
                    if r.transcript.as_deref() != Some(vtt.as_str()) {
                        r.transcript = Some(vtt);
                        self.save_recording(&nb, &r)?;
                    }
                }
            }
            self.notify(ChangeKind::Document, Some(notebook_path));
        } else if stored.complete {
            self.voice_transcript_done(audio, stored)?;
        }
        self.notify(ChangeKind::Document, Some(audio.to_owned()));
        Ok(())
    }
}
