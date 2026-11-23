// SPDX-License-Identifier: GPL-3.0-or-later

//! Videos on the page (PAG-27): a lecture clip, a lab video or a screen
//! recording next to the notes about it.
//!
//! ```json
//! { "type": "video", "id": "o-…", "x": 72, "y": 140, "w": 320, "h": 180,
//!   "src": "assets/<hash>.mp4", "poster": "assets/<hash>.jpg", "duration": 734.2,
//!   "title": "Lecture 4: the pendulum clip" }
//! ```
//!
//! The file is copied into the notebook's `assets/` (up to 500 MB; a bigger
//! one is linked instead, Q-PAG-16) and syncs as a blob, over Wi-Fi only.
//! The frame shows the poster (the first image), a play button and the
//! length. Videos never play by themselves (UI-23).
//!
//! Ink written while a video plays is tied to the playing time, as ink is
//! tied to a recording (AUD-01): the stroke field `video` is
//! `{ "media": <video object id>, "at": <ms> }`, and a tap on that ink later
//! jumps the video there.

use serde_json::{Value, json};

use super::{ObjectJson, ObjectKind, get_f64, get_str, num};

/// The largest video copied into a notebook: 500 MB (PAG-27 settings).
pub const MAX_BYTES: u64 = 500 * 1024 * 1024;

/// The width of a new video frame, pt; its height follows the video's
/// shape (16:9 when unknown).
pub const WIDTH: f64 = 320.0;

/// The stroke field that ties ink to a video's playing time.
pub const FIELD: &str = "video";

pub fn is_video(obj: &ObjectJson) -> bool {
    ObjectKind::of(obj) == ObjectKind::Video
}

/// Whether a file of `bytes` is copied into the notebook; a bigger one is
/// linked (PAG-12) instead.
pub fn fits(bytes: u64) -> bool {
    bytes <= MAX_BYTES
}

/// The video's length in seconds; 0 when unknown.
pub fn duration(obj: &ObjectJson) -> f64 {
    get_f64(obj, "duration").unwrap_or(0.0).max(0.0)
}

pub fn src(obj: &ObjectJson) -> &str {
    get_str(obj, "src").unwrap_or("")
}

pub fn poster(obj: &ObjectJson) -> Option<&str> {
    get_str(obj, "poster").filter(|p| !p.is_empty())
}

/// A length as the frame shows it: `0:07`, `12:14`, `1:02:03`.
pub fn duration_label(seconds: f64) -> String {
    let total = if seconds.is_finite() {
        seconds.max(0.0).round() as u64
    } else {
        0
    };
    let (h, m, s) = (total / 3600, total / 60 % 60, total % 60);
    if h > 0 {
        format!("{h}:{m:02}:{s:02}")
    } else {
        format!("{m}:{s:02}")
    }
}

/// The size of a new frame for a video of `width` × `height` pixels: 320 pt
/// wide, the video's shape (16:9 when unknown).
pub fn frame_size(width: f64, height: f64) -> (f64, f64) {
    let ratio = if width > 0.0 && height > 0.0 && (width / height).is_finite() {
        height / width
    } else {
        9.0 / 16.0
    };
    (WIDTH, (WIDTH * ratio).clamp(40.0, 4.0 * WIDTH))
}

/// The defaults of a new video object: a 16:9 frame, no length known yet.
pub fn normalize(obj: &mut ObjectJson) {
    obj.entry("w").or_insert_with(|| num(WIDTH));
    let w = get_f64(obj, "w").unwrap_or(WIDTH);
    obj.entry("h").or_insert_with(|| num(w * 9.0 / 16.0));
    obj.entry("src").or_insert_with(|| json!(""));
    let d = duration(obj);
    obj.insert("duration".into(), json!((d * 10.0).round() / 10.0));
}

/// A stroke's tie to a video: the video object and the time in ms.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct VideoTime {
    pub media: String,
    pub at: u64,
}

impl VideoTime {
    pub fn from_value(v: &Value) -> Option<Self> {
        let media = v.get("media")?.as_str()?.to_owned();
        let at = v.get("at")?.as_u64()?;
        (!media.is_empty()).then_some(VideoTime { media, at })
    }

    pub fn to_value(&self) -> Value {
        json!({ "media": self.media, "at": self.at })
    }
}

/// A video playing on the page now: ink written meanwhile is tied to it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct VideoClock {
    pub media: String,
    /// The video's position, ms, at `clock_ms`.
    pub at_ms: u64,
    pub clock_ms: u64,
}

impl VideoClock {
    /// The video's position when a stroke that lasted `duration_ms` ends
    /// now: its first point was that long ago.
    pub fn time_of_stroke(&self, now_ms: u64, duration_ms: u64) -> VideoTime {
        let played = now_ms.saturating_sub(self.clock_ms);
        VideoTime {
            media: self.media.clone(),
            at: (self.at_ms + played).saturating_sub(duration_ms),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lengths_read_like_a_player() {
        assert_eq!(duration_label(7.2), "0:07");
        assert_eq!(duration_label(734.2), "12:14");
        assert_eq!(duration_label(3723.0), "1:02:03");
        assert_eq!(duration_label(f64::NAN), "0:00");
        assert_eq!(duration_label(-3.0), "0:00");
    }

    #[test]
    fn a_new_frame_takes_the_videos_shape() {
        assert_eq!(frame_size(1920.0, 1080.0), (320.0, 180.0));
        assert_eq!(frame_size(1080.0, 1920.0).1, 320.0 * 1920.0 / 1080.0);
        assert_eq!(frame_size(0.0, 0.0), (320.0, 180.0));
    }

    #[test]
    fn big_files_are_linked_instead() {
        assert!(fits(MAX_BYTES));
        assert!(!fits(MAX_BYTES + 1));
    }

    #[test]
    fn ink_written_while_playing_takes_the_time_its_first_point_was_written() {
        let clock = VideoClock {
            media: "o-1".into(),
            at_ms: 247_000,
            clock_ms: 1_000,
        };
        // 3 s after play at 4:07, a stroke of 1 s ends: it began at 4:09.
        let t = clock.time_of_stroke(4_000, 1_000);
        assert_eq!(t.at, 249_000);
        let v = t.to_value();
        assert_eq!(VideoTime::from_value(&v), Some(t));
        assert_eq!(VideoTime::from_value(&json!({"media": "", "at": 1})), None);
    }
}
