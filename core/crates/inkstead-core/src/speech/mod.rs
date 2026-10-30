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

pub mod models;
pub mod sidecar;
pub mod transcript;

pub use models::{CatalogEntry, Download, DownloadState, Installed, ModelState, Tier};
pub use sidecar::{Filtered, Stored};
pub use transcript::{Cue, Format, Match, Meta, Piece, Transcript, Turn, Word};

/// Speech state of a library on this device.
#[derive(Default)]
pub(crate) struct Speech {
    pub(crate) downloads: models::Downloads,
}
