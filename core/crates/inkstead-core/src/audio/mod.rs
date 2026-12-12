// SPDX-License-Identifier: GPL-3.0-or-later

//! Audio recorded along with the pen (AUD-01 to AUD-06): recording
//! metadata, the recording clock, ADTS-AAC to M4A without re-encoding,
//! crash repair, the tap-a-stroke hit test, stroke replay and time links.
//!
//! A recording lives in `<Notebook>.ink/audio/`: `r_<ULID>.m4a` (or
//! `.aac` when imported as such) and `r_<ULID>.json`, whose content is
//! kept in the notebook document. The full description is in
//! `docs/formats/audio-format.md`.

pub mod adts;
pub mod hit;
pub mod link;
pub mod mp4;
mod overview;
pub mod pcm;
pub mod replay;
mod session;
pub(crate) mod store;

use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

use crate::error::{Error, Result};

pub use hit::{AudioHit, HitIndex};
pub use link::TimeLink;
pub use overview::{RecordingPage, RecordingRow};
pub use replay::{ItemReplay, ReplayItem, ReplayMode, ReplaySettings};
pub use session::{
    Recorder, RecordingStart, RecordingStatus, RepairedRecording, StopResult, clock_ms,
};
pub use store::{AudioUsage, PageMoment, RecordingSize, follow_page};

/// Value of the `format` field of `r_<ULID>.json`.
pub const FORMAT: &str = "inkstead-audio/1";
/// Folder of the recordings inside a notebook folder.
pub const DIR: &str = "audio";
/// Length of one `.aac.part` chunk while recording (AUD-04).
pub const CHUNK_MS: u64 = 30 * 60 * 1000;
/// Bit rates of the quality settings: Speech, Standard, High (AUD-01).
pub const BITRATES: [u32; 3] = [48_000, 64_000, 128_000];
/// Imports longer than this are refused (AUD-06).
pub const MAX_IMPORT_MS: u64 = 12 * 3_600_000;
/// Imports larger than this are refused (AUD-06).
pub const MAX_IMPORT_BYTES: u64 = 2 * 1024 * 1024 * 1024;

/// True for `r_` followed by a ULID.
pub fn is_recording_id(id: &str) -> bool {
    id.strip_prefix("r_")
        .is_some_and(|u| u.len() == 26 && u.parse::<ulid::Ulid>().is_ok())
}

pub(crate) fn check_id(id: &str) -> Result<()> {
    if is_recording_id(id) {
        Ok(())
    } else {
        Err(Error::InvalidArgument(format!(
            "{id:?} is not a recording id"
        )))
    }
}

pub(crate) fn new_id() -> String {
    format!("r_{}", ulid::Ulid::generate())
}

/// The recording id of an audio file name (`r_<ULID>.m4a` or `.aac`).
pub fn id_of_file(name: &str) -> Option<&str> {
    let id = name
        .strip_suffix(".m4a")
        .or_else(|| name.strip_suffix(".aac"))?;
    is_recording_id(id).then_some(id)
}

/// True for a notebook-relative audio file path, `audio/r_<ULID>.m4a` or
/// `audio/r_<ULID>.aac`. These files sync as blobs like notebook assets.
pub fn is_audio_src(src: &str) -> bool {
    src.strip_prefix("audio/").and_then(id_of_file).is_some()
}

/// The time of a stroke, text box or shape in a recording: the `audio`
/// field of a stroke or object, `{ "rec": "r_…", "at": 754120 }`. `at` is
/// in milliseconds from the start of the recording, pauses left out, at
/// the first point.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Stamp {
    pub rec: String,
    pub at: u64,
}

impl Stamp {
    pub(crate) fn from_value(v: &Value) -> Option<Self> {
        let s: Stamp = serde_json::from_value(v.clone()).ok()?;
        is_recording_id(&s.rec).then_some(s)
    }

    pub(crate) fn to_value(&self) -> Value {
        serde_json::json!({ "rec": self.rec, "at": self.at })
    }
}

/// A stretch of continuous recording: from a start or resume to the next
/// pause or stop.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Segment {
    /// Wall clock at the start of the stretch, RFC 3339 UTC with
    /// milliseconds.
    pub wall_start: String,
    pub from_ms: u64,
    pub to_ms: u64,
}

/// Something that happened during a recording. Known types: `page`
/// (`page`), `marker` (`label`), `interrupted` (`reason`) and
/// `route-change` (`to`). Types and fields this version does not know are
/// kept.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Event {
    pub at_ms: u64,
    #[serde(rename = "type")]
    pub kind: String,
    #[serde(flatten)]
    pub fields: Map<String, Value>,
}

impl Event {
    fn new(at_ms: u64, kind: &str, key: &str, value: &str) -> Self {
        let mut fields = Map::new();
        fields.insert(key.to_owned(), Value::String(value.to_owned()));
        Event {
            at_ms,
            kind: kind.to_owned(),
            fields,
        }
    }

    pub fn page(at_ms: u64, page: &str) -> Self {
        Self::new(at_ms, "page", "page", page)
    }

    pub fn marker(at_ms: u64, label: &str) -> Self {
        Self::new(at_ms, "marker", "label", label)
    }

    pub fn interrupted(at_ms: u64, reason: &str) -> Self {
        Self::new(at_ms, "interrupted", "reason", reason)
    }

    pub fn route_change(at_ms: u64, to: &str) -> Self {
        Self::new(at_ms, "route-change", "to", to)
    }

    /// The event's main text: the page id, marker label, reason or route.
    pub fn detail(&self) -> String {
        let key = match self.kind.as_str() {
            "page" => "page",
            "marker" => "label",
            "interrupted" => "reason",
            "route-change" => "to",
            _ => return String::new(),
        };
        self.fields
            .get(key)
            .and_then(Value::as_str)
            .unwrap_or_default()
            .to_owned()
    }
}

/// `r_<ULID>.json`: a recording's metadata.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Recording {
    pub format: String,
    pub id: String,
    /// The audio file next to it, `<id>.m4a` (or `<id>.aac`).
    pub file: String,
    /// SHA-256 of the audio file, lowercase hex.
    #[serde(default)]
    pub sha256: String,
    #[serde(default = "aac_lc")]
    pub codec: String,
    #[serde(default)]
    pub sample_rate: u32,
    #[serde(default)]
    pub channels: u16,
    #[serde(default)]
    pub bitrate: u32,
    #[serde(default)]
    pub title: String,
    /// Wall clock at the start, RFC 3339 UTC with milliseconds.
    #[serde(default)]
    pub started: String,
    #[serde(default)]
    pub duration_ms: u64,
    #[serde(default)]
    pub segments: Vec<Segment>,
    #[serde(default)]
    pub events: Vec<Event>,
    /// `import` for an imported file (AUD-06).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub source: Option<String>,
    /// The imported file's name.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub original_name: Option<String>,
    /// The transcript next to it (AUD-08), `<id>.vtt`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub transcript: Option<String>,
    /// Fields this version does not know, kept as they are.
    #[serde(flatten)]
    pub extra: Map<String, Value>,
}

fn aac_lc() -> String {
    "aac-lc".to_owned()
}

impl Recording {
    pub(crate) fn new(id: String, title: &str, bitrate: u32, started_ms: i64) -> Self {
        let started = wall_time(started_ms);
        Recording {
            format: FORMAT.to_owned(),
            file: format!("{id}.m4a"),
            id,
            sha256: String::new(),
            codec: aac_lc(),
            sample_rate: 48_000,
            channels: 1,
            bitrate,
            title: if title.trim().is_empty() {
                default_title(started_ms)
            } else {
                title.trim().to_owned()
            },
            started,
            duration_ms: 0,
            segments: Vec::new(),
            events: Vec::new(),
            source: None,
            original_name: None,
            transcript: None,
            extra: Map::new(),
        }
    }

    /// Parses `r_<ULID>.json`.
    pub fn parse(bytes: &[u8], path: &std::path::Path) -> Result<Self> {
        let r: Recording = serde_json::from_slice(bytes).map_err(|source| Error::Json {
            path: path.to_owned(),
            source,
        })?;
        r.validate().map_err(|e| Error::Format {
            path: path.to_owned(),
            message: e.to_string(),
        })?;
        Ok(r)
    }

    pub(crate) fn validate(&self) -> Result<()> {
        check_id(&self.id)?;
        if self.format != FORMAT {
            return Err(Error::InvalidArgument(format!(
                "\"format\" is not \"{FORMAT}\""
            )));
        }
        if id_of_file(&self.file) != Some(self.id.as_str()) {
            return Err(Error::InvalidArgument(format!(
                "{:?} is not the audio file of {}",
                self.file, self.id
            )));
        }
        Ok(())
    }

    /// The file's JSON, fields in a fixed order and unknown fields sorted
    /// after the known ones.
    pub fn to_json(&self) -> String {
        let mut r = self.clone();
        r.extra = crate::util::sorted_object(std::mem::take(&mut r.extra));
        let value = serde_json::to_value(&r).unwrap_or(Value::Null);
        crate::util::to_pretty_json(&value)
    }

    /// The time of the marker, page or other event, sorted by time.
    pub fn events_sorted(&self) -> Vec<Event> {
        let mut events = self.events.clone();
        events.sort_by_key(|e| e.at_ms);
        events
    }
}

/// RFC 3339 UTC with milliseconds, like `2026-10-25T09:00:12.004Z`.
pub(crate) fn wall_time(ms: i64) -> String {
    chrono::DateTime::from_timestamp_millis(ms)
        .unwrap_or_default()
        .to_rfc3339_opts(chrono::SecondsFormat::Millis, true)
}

/// "Recording Oct 25, 2026, 09:14" in the device's time zone, for a
/// recording started without a title.
fn default_title(ms: i64) -> String {
    let local = chrono::DateTime::from_timestamp_millis(ms)
        .unwrap_or_default()
        .with_timezone(&chrono::Local);
    local.format("Recording %b %-d, %Y, %H:%M").to_string()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ids_and_sources() {
        let id = new_id();
        assert!(is_recording_id(&id));
        assert!(!is_recording_id("r_123"));
        assert!(!is_recording_id(&id.replace("r_", "p-")));
        assert!(is_audio_src(&format!("audio/{id}.m4a")));
        assert!(is_audio_src(&format!("audio/{id}.aac")));
        assert!(!is_audio_src(&format!("audio/{id}.aac.part")));
        assert!(!is_audio_src(&format!("audio/{id}.json")));
        assert!(!is_audio_src(&format!("assets/{id}.m4a")));
        assert_eq!(id_of_file(&format!("{id}.m4a")), Some(id.as_str()));
    }

    #[test]
    fn metadata_round_trips_with_unknown_fields() {
        let json = r#"{
  "format": "inkstead-audio/1",
  "id": "r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E",
  "file": "r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.m4a",
  "sha256": "9f2c",
  "codec": "aac-lc",
  "sampleRate": 48000,
  "channels": 1,
  "bitrate": 64000,
  "title": "Lecture 5: cell division",
  "started": "2026-10-25T09:00:12.004Z",
  "durationMs": 3123456,
  "segments": [
    {
      "wallStart": "2026-10-25T09:00:12.004Z",
      "fromMs": 0,
      "toMs": 1800000
    }
  ],
  "events": [
    {
      "atMs": 120000,
      "type": "page",
      "page": "p-01JB9W6Q3K7Z8X9Y0A1B2C3D4E"
    },
    {
      "atMs": 845300,
      "type": "marker",
      "label": "Exam material"
    },
    {
      "atMs": 900000,
      "type": "speaker",
      "who": "A"
    }
  ],
  "transcript": "r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.vtt",
  "zzz": 1
}
"#;
        let r = Recording::parse(json.as_bytes(), std::path::Path::new("r.json")).unwrap();
        assert_eq!(r.events[1].detail(), "Exam material");
        assert_eq!(r.events[2].kind, "speaker");
        assert_eq!(r.to_json(), json);
        let bad = json.replace(".m4a\"", ".mp3\"");
        assert!(Recording::parse(bad.as_bytes(), std::path::Path::new("r.json")).is_err());
    }

    #[test]
    fn stamps_parse_and_check_the_id() {
        let id = new_id();
        let s = Stamp::from_value(&serde_json::json!({"rec": id, "at": 754120})).unwrap();
        assert_eq!(s.at, 754_120);
        assert_eq!(s.to_value()["rec"], id);
        assert!(Stamp::from_value(&serde_json::json!({"rec": "x", "at": 1})).is_none());
        assert!(Stamp::from_value(&serde_json::json!({"rec": id, "at": -1})).is_none());
    }
}
