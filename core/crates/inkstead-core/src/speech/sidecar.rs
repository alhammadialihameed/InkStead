// SPDX-License-Identifier: GPL-3.0-or-later

//! `<recording>.transcript.json` next to the `.vtt` (AUD-08, AUD-10): what
//! WebVTT has no place for. Confidence per word, language per cue, the
//! speaker names, progress of a transcript still being made and the
//! segments that were left out as likely hallucinations. Derived: the
//! `.vtt` reads on its own.

use std::collections::BTreeMap;
use std::io::ErrorKind;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use super::transcript::Transcript;
use crate::error::{Error, IoContext, Result};
use crate::util::write_if_changed;

pub const FORMAT: &str = "inkstead-transcript/1";
pub const VTT_EXT: &str = "vtt";
/// Added to the recording's file stem for the JSON.
pub const JSON_SUFFIX: &str = ".transcript.json";

fn is_false(v: &bool) -> bool {
    !*v
}

/// Per cue, in the order of the `.vtt`.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CueInfo {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub speaker: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub lang: Option<String>,
    #[serde(default, skip_serializing_if = "is_false")]
    pub approximate: bool,
    /// Confidence per word, rounded to two decimals.
    #[serde(default)]
    pub conf: Vec<f32>,
}

/// A segment left out of the transcript (AUD-08 edge case "repetition
/// loops").
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Filtered {
    pub from_ms: u64,
    pub to_ms: u64,
    pub text: String,
    /// `repetition` (compression ratio above 2.4) or `lowConfidence`
    /// (average log probability below -1.0).
    pub reason: String,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Sidecar {
    pub format: String,
    /// Length of the recording.
    #[serde(default)]
    pub duration_ms: u64,
    /// Audio transcribed so far; equal to `durationMs` when complete.
    #[serde(default)]
    pub done_ms: u64,
    #[serde(default)]
    pub complete: bool,
    /// Speaker key to name.
    #[serde(default)]
    pub speakers: BTreeMap<String, String>,
    #[serde(default)]
    pub cues: Vec<CueInfo>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub filtered: Vec<Filtered>,
    /// Fields this version does not know.
    #[serde(flatten)]
    pub extra: serde_json::Map<String, serde_json::Value>,
}

impl Default for Sidecar {
    fn default() -> Self {
        Sidecar {
            format: FORMAT.to_owned(),
            duration_ms: 0,
            done_ms: 0,
            complete: false,
            speakers: BTreeMap::new(),
            cues: Vec::new(),
            filtered: Vec::new(),
            extra: serde_json::Map::new(),
        }
    }
}

/// A transcript with its progress, as stored next to a recording.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Stored {
    pub transcript: Transcript,
    pub duration_ms: u64,
    pub done_ms: u64,
    pub complete: bool,
    pub filtered: Vec<Filtered>,
}

/// `audio/r_X.m4a` → `audio/r_X.vtt` and `audio/r_X.transcript.json`.
pub fn paths_for(audio: &Path) -> (PathBuf, PathBuf) {
    let stem = audio
        .file_stem()
        .map(|s| s.to_string_lossy().into_owned())
        .unwrap_or_default();
    (
        audio.with_file_name(format!("{stem}.{VTT_EXT}")),
        audio.with_file_name(format!("{stem}{JSON_SUFFIX}")),
    )
}

/// The same for a library path (`/` separated).
pub fn library_paths_for(audio: &str) -> (String, String) {
    let (dir, name) = match audio.rsplit_once('/') {
        Some((d, n)) => (format!("{d}/"), n),
        None => (String::new(), audio),
    };
    let stem = name.rsplit_once('.').map_or(name, |(s, _)| s);
    (
        format!("{dir}{stem}.{VTT_EXT}"),
        format!("{dir}{stem}{JSON_SUFFIX}"),
    )
}

/// Reads the transcript next to `audio`, `None` when there is none.
pub fn read(audio: &Path) -> Result<Option<Stored>> {
    let (vtt_path, json_path) = paths_for(audio);
    let vtt = match crate::vault::files::read_to_string(&vtt_path) {
        Ok(t) => t,
        Err(e) if e.kind() == ErrorKind::NotFound => return Ok(None),
        Err(e) => return Err(e).at(&vtt_path),
    };
    let side: Option<Sidecar> = match crate::vault::files::read(&json_path) {
        Ok(b) => serde_json::from_slice::<Sidecar>(&b)
            .ok()
            .filter(|s| s.format == FORMAT),
        Err(e) if e.kind() == ErrorKind::NotFound => None,
        Err(e) => return Err(e).at(&json_path),
    };
    let names = side
        .as_ref()
        .map(|s| s.speakers.clone())
        .unwrap_or_default();
    let mut t = Transcript::from_vtt(&vtt, &names).ok_or_else(|| Error::Format {
        path: vtt_path.clone(),
        message: "not a WebVTT file".into(),
    })?;
    let Some(side) = side else {
        let end = t.end_ms();
        return Ok(Some(Stored {
            transcript: t,
            duration_ms: end,
            done_ms: end,
            complete: true,
            filtered: Vec::new(),
        }));
    };
    // The JSON belongs to this `.vtt` only when the cues line up; after an
    // edit outside Inkstead it is ignored per cue.
    if side.cues.len() == t.cues.len() {
        for (cue, info) in t.cues.iter_mut().zip(&side.cues) {
            if info.conf.len() == cue.words.len() {
                for (w, c) in cue.words.iter_mut().zip(&info.conf) {
                    w.conf = c.clamp(0.0, 1.0);
                }
            }
            cue.lang = info.lang.clone();
            cue.approximate = info.approximate;
            // The key from the JSON wins over one made up from the name.
            if info.speaker.is_some() && cue.speaker.is_some() {
                cue.speaker = info.speaker.clone();
            }
        }
    }
    Ok(Some(Stored {
        transcript: t,
        duration_ms: side.duration_ms,
        done_ms: side.done_ms,
        complete: side.complete,
        filtered: side.filtered,
    }))
}

/// Writes the `.vtt` and the JSON next to `audio`. Returns whether either
/// changed.
pub fn write(audio: &Path, stored: &Stored) -> Result<bool> {
    let (vtt_path, json_path) = paths_for(audio);
    let t = &stored.transcript;
    let side = Sidecar {
        duration_ms: stored.duration_ms,
        done_ms: stored.done_ms,
        complete: stored.complete,
        speakers: t.speakers.clone(),
        cues: t
            .cues
            .iter()
            .map(|c| CueInfo {
                speaker: c.speaker.clone(),
                lang: c.lang.clone(),
                approximate: c.approximate,
                conf: c
                    .words
                    .iter()
                    .map(|w| (w.conf * 100.0).round() / 100.0)
                    .collect(),
            })
            .collect(),
        filtered: stored.filtered.clone(),
        ..Sidecar::default()
    };
    let json = serde_json::to_value(&side).unwrap_or(serde_json::Value::Null);
    // Questions asked during the recording (AUD-25) stay with it.
    let vtt = match crate::vault::files::read_file(&vtt_path) {
        Ok(old) => crate::ai::live::keep_questions(&String::from_utf8_lossy(&old), &t.to_vtt()),
        Err(crate::error::Error::Locked) => return Err(crate::error::Error::Locked),
        Err(_) => t.to_vtt(),
    };
    let mut changed = write_if_changed(&vtt_path, vtt.as_bytes())?;
    changed |= write_if_changed(&json_path, crate::util::to_pretty_json(&json).as_bytes())?;
    Ok(changed)
}

/// Removes the transcript files next to `audio`.
pub fn remove(audio: &Path) -> Result<()> {
    let (vtt, json) = paths_for(audio);
    for p in [vtt, json] {
        crate::vault::files::remove_file(&p)?;
    }
    Ok(())
}

/// True for a file name that is a transcript of the audio file `audio`
/// in the same folder (`X.vtt` or `X.transcript.json` for `X.m4a`).
pub fn is_transcript_of(name: &str, audio: &str) -> bool {
    let stem = audio
        .strip_suffix(".m4a")
        .or_else(|| audio.strip_suffix(".aac"));
    let Some(stem) = stem.filter(|s| !s.is_empty()) else {
        return false;
    };
    name.strip_prefix(stem)
        .is_some_and(|rest| rest == ".vtt" || rest == JSON_SUFFIX)
}

/// The audio file names a transcript file can belong to.
pub fn audio_names_for(name: &str) -> Vec<String> {
    let stem = name
        .strip_suffix(JSON_SUFFIX)
        .or_else(|| name.strip_suffix(".vtt"));
    match stem.filter(|s| !s.is_empty()) {
        Some(s) => vec![format!("{s}.m4a"), format!("{s}.aac")],
        None => Vec::new(),
    }
}
