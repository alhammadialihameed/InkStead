// SPDX-License-Identifier: GPL-3.0-or-later

//! Audio recorded with the pen (M5, AUD-01 to AUD-06): the recording
//! clock, stop and crash repair, recordings of a notebook, taps on stamped
//! ink, replay, imports, the trash and playback positions.
//!
//! Times are milliseconds within a recording, pauses left out. The app
//! records ADTS-AAC (AAC-LC, 48 kHz mono) into the chunk file the core
//! names and moves on to the next chunk after `chunk_ms` of audio.

use std::path::Path;

use inkstead_core as core;
use inkstead_core::audio;

use crate::ink::{InkNotebook, InkPage, invalid, lock};
use crate::{InkLibrary, InksteadError, TrashEntry};

fn parse_notebook(id: &str) -> Result<core::NotebookId, InksteadError> {
    core::NotebookId::parse(id).map_err(invalid)
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct RecordingSegment {
    /// RFC 3339 UTC with milliseconds.
    pub wall_start: String,
    pub from_ms: u64,
    pub to_ms: u64,
}

/// `kind` is `page`, `marker`, `interrupted`, `route-change` or one this
/// version does not know; `detail` is the page id, label, reason or route.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct RecordingEvent {
    pub at_ms: u64,
    pub kind: String,
    pub detail: String,
}

/// A recording's metadata (`r_<ULID>.json`).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct RecordingInfo {
    pub id: String,
    pub title: String,
    /// File name in the notebook's `audio/` folder.
    pub file: String,
    pub sha256: String,
    /// RFC 3339 UTC with milliseconds.
    pub started: String,
    pub duration_ms: u64,
    pub sample_rate: u32,
    pub channels: u32,
    pub bitrate: u32,
    /// `import` for an imported file.
    pub source: Option<String>,
    pub original_name: Option<String>,
    pub transcript: Option<String>,
    pub segments: Vec<RecordingSegment>,
    /// Sorted by time.
    pub events: Vec<RecordingEvent>,
}

impl From<audio::Recording> for RecordingInfo {
    fn from(r: audio::Recording) -> Self {
        let events = r
            .events_sorted()
            .into_iter()
            .map(|e| RecordingEvent {
                at_ms: e.at_ms,
                detail: e.detail(),
                kind: e.kind,
            })
            .collect();
        RecordingInfo {
            id: r.id,
            title: r.title,
            file: r.file,
            sha256: r.sha256,
            started: r.started,
            duration_ms: r.duration_ms,
            sample_rate: r.sample_rate,
            channels: u32::from(r.channels),
            bitrate: r.bitrate,
            source: r.source,
            original_name: r.original_name,
            transcript: r.transcript,
            segments: r
                .segments
                .into_iter()
                .map(|s| RecordingSegment {
                    wall_start: s.wall_start,
                    from_ms: s.from_ms,
                    to_ms: s.to_ms,
                })
                .collect(),
            events,
        }
    }
}

/// A recording and its file on this device.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct RecordingSize {
    pub recording: RecordingInfo,
    /// 0 when the file is not on this device (yet).
    pub bytes: u64,
    pub local: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct RecordingStart {
    pub id: String,
    /// Absolute path of the first chunk file.
    pub chunk_path: String,
    /// Audio per chunk; call `next_recording_chunk` after this much.
    pub chunk_ms: u64,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct RecordingStatus {
    pub id: String,
    pub notebook_id: String,
    pub title: String,
    pub elapsed_ms: u64,
    pub paused: bool,
    pub chunk: u32,
    pub chunk_path: String,
}

impl From<audio::RecordingStatus> for RecordingStatus {
    fn from(s: audio::RecordingStatus) -> Self {
        RecordingStatus {
            id: s.id,
            notebook_id: s.notebook.to_string(),
            title: s.title,
            elapsed_ms: s.elapsed_ms,
            paused: s.paused,
            chunk: s.chunk,
            chunk_path: s.chunk_path.to_string_lossy().into_owned(),
        }
    }
}

/// A recording a crash interrupted, finished at launch.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct RepairedRecording {
    pub notebook_id: String,
    pub notebook_path: String,
    pub recording: RecordingInfo,
    /// Bytes after the last whole frame that were dropped.
    pub dropped_bytes: u64,
}

/// A stroke's or object's time in a recording.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AudioStamp {
    pub rec: String,
    pub at_ms: u64,
}

/// A stamped stroke or object (to mark tappable ink, AUD-02).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct StampedItem {
    pub id: String,
    pub rec: String,
    pub at_ms: u64,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AudioHit {
    /// The stroke or object id.
    pub id: String,
    pub rec: String,
    /// The item's time (for a group, its earliest item's).
    pub at_ms: u64,
    /// Where playback starts: `at_ms` minus the lead-in.
    pub play_from_ms: u64,
}

impl From<audio::AudioHit> for AudioHit {
    fn from(h: audio::AudioHit) -> Self {
        AudioHit {
            id: h.id,
            rec: h.rec,
            at_ms: h.at_ms,
            play_from_ms: h.play_from_ms,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum ReplayMode {
    Follow,
    DimFuture,
    BuildUp,
    Off,
}

/// A notebook's replay settings (AUD-03), `audioReplay` in `book.json`.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct ReplaySettings {
    pub mode: ReplayMode,
    pub follow_page: bool,
    /// 0.1 to 0.5.
    pub future_opacity: f32,
    /// 1000 to 10000.
    pub highlight_ms: u64,
    pub show_untimestamped: bool,
}

impl From<audio::ReplaySettings> for ReplaySettings {
    fn from(s: audio::ReplaySettings) -> Self {
        ReplaySettings {
            mode: match s.mode {
                audio::ReplayMode::Follow => ReplayMode::Follow,
                audio::ReplayMode::DimFuture => ReplayMode::DimFuture,
                audio::ReplayMode::BuildUp => ReplayMode::BuildUp,
                audio::ReplayMode::Off => ReplayMode::Off,
            },
            follow_page: s.follow_page,
            future_opacity: s.future_opacity as f32,
            highlight_ms: s.highlight_ms,
            show_untimestamped: s.show_untimestamped,
        }
    }
}

impl From<ReplaySettings> for audio::ReplaySettings {
    fn from(s: ReplaySettings) -> Self {
        audio::ReplaySettings {
            mode: match s.mode {
                ReplayMode::Follow => audio::ReplayMode::Follow,
                ReplayMode::DimFuture => audio::ReplayMode::DimFuture,
                ReplayMode::BuildUp => audio::ReplayMode::BuildUp,
                ReplayMode::Off => audio::ReplayMode::Off,
            },
            follow_page: s.follow_page,
            future_opacity: (f64::from(s.future_opacity) * 100.0).round() / 100.0,
            highlight_ms: s.highlight_ms,
            show_untimestamped: s.show_untimestamped,
        }
        .clamped()
    }
}

/// How one item looks during playback.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct ItemReplay {
    pub id: String,
    pub visible: bool,
    /// Multiplies the item's own opacity.
    pub opacity: f32,
    /// 0 to 1: how strongly to draw it in the accent color.
    pub highlight: f32,
    /// Draw the highlight as an outline (highlighter ink).
    pub outline: bool,
    /// Draw only the first this many points; `None` for all.
    pub points: Option<u32>,
}

impl From<audio::ItemReplay> for ItemReplay {
    fn from(r: audio::ItemReplay) -> Self {
        ItemReplay {
            id: r.id,
            visible: r.visible,
            opacity: r.opacity,
            highlight: r.highlight,
            outline: r.outline,
            points: r.points,
        }
    }
}

/// When playback moves to another page ("Follow page").
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct PageMoment {
    pub at_ms: u64,
    pub page_id: String,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AudioUsage {
    pub notebook_id: String,
    pub path: String,
    pub recordings: u32,
    pub bytes: u64,
}

/// A moment in a recording, from a time link.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TimeLink {
    /// Library path of the notebook.
    pub notebook: String,
    pub rec: String,
    /// `m4a` or `aac`.
    pub ext: String,
    pub at_ms: u64,
    /// Library path of the audio file.
    pub file_path: String,
}

/// The wikilink to a moment in a recording, with a `#t=` time in seconds
/// and an `m:ss` label (AUD-02, "Copy time link").
#[uniffi::export]
pub fn audio_time_link(
    notebook_path: String,
    rec: String,
    ext: String,
    at_ms: u64,
) -> Result<String, InksteadError> {
    Ok(audio::TimeLink {
        notebook: notebook_path,
        rec,
        ext,
        at_ms,
    }
    .to_markdown()?)
}

/// Reads a time link (the whole `[[…]]` or its target). `None` when it is
/// not a link to a moment in a recording.
#[uniffi::export]
pub fn parse_audio_time_link(link: String) -> Option<TimeLink> {
    let l = audio::TimeLink::parse(&link).ok()?;
    Some(TimeLink {
        file_path: l.file_path(),
        notebook: l.notebook,
        rec: l.rec,
        ext: l.ext,
        at_ms: l.at_ms,
    })
}

/// The page for "Follow page" at time `t_ms`: the last moment at or
/// before it.
#[uniffi::export]
pub fn follow_page(moments: Vec<PageMoment>, t_ms: u64) -> Option<String> {
    let n = moments.partition_point(|m| m.at_ms <= t_ms);
    n.checked_sub(1).map(|i| moments[i].page_id.clone())
}

#[uniffi::export]
impl InkLibrary {
    /// Starts recording into a notebook. `page_id` is the page shown now.
    /// `bitrate` is 48000, 64000 or 128000.
    pub fn start_recording(
        &self,
        notebook_id: String,
        title: String,
        bitrate: u32,
        page_id: Option<String>,
    ) -> Result<RecordingStart, InksteadError> {
        let notebook = parse_notebook(&notebook_id)?;
        let page = page_id.as_deref().map(crate::ink::page_id).transpose()?;
        let s = self.with(|lib| lib.start_recording(&notebook, &title, bitrate, page.as_ref()))?;
        Ok(RecordingStart {
            id: s.id,
            chunk_path: s.chunk_path.to_string_lossy().into_owned(),
            chunk_ms: s.chunk_ms,
        })
    }

    pub fn pause_recording(&self) -> Result<RecordingStatus, InksteadError> {
        Ok(self.with(|lib| lib.pause_recording())?.into())
    }

    pub fn resume_recording(&self) -> Result<RecordingStatus, InksteadError> {
        Ok(self.with(|lib| lib.resume_recording())?.into())
    }

    pub fn recording_status(&self) -> Option<RecordingStatus> {
        self.with(|lib| lib.recording_status()).map(Into::into)
    }

    /// "Mark moment". Returns its time.
    pub fn mark_recording(&self, label: String) -> Result<u64, InksteadError> {
        Ok(self.with(|lib| lib.mark_recording(&label))?)
    }

    /// Names the mark at `at_ms` of the running recording.
    pub fn label_recording_mark(&self, at_ms: u64, label: String) -> Result<(), InksteadError> {
        Ok(self.with(|lib| lib.label_recording_mark(at_ms, &label))?)
    }

    /// Logs a page turn. Returns its time.
    pub fn recording_page(&self, page_id: String) -> Result<u64, InksteadError> {
        let page = crate::ink::page_id(&page_id)?;
        Ok(self.with(|lib| lib.recording_page(&page))?)
    }

    /// A call or another app took the microphone: logs it and pauses.
    pub fn interrupt_recording(&self, reason: String) -> Result<RecordingStatus, InksteadError> {
        Ok(self.with(|lib| lib.interrupt_recording(&reason))?.into())
    }

    /// The microphone changed (`built-in`, `bluetooth`, `usb`, ...).
    pub fn recording_route_change(&self, to: String) -> Result<u64, InksteadError> {
        Ok(self.with(|lib| lib.recording_route_change(&to))?)
    }

    /// The path of the next chunk file.
    pub fn next_recording_chunk(&self) -> Result<String, InksteadError> {
        let path = self.with(|lib| lib.next_recording_chunk())?;
        Ok(path.to_string_lossy().into_owned())
    }

    /// Stops recording and writes `r_<ULID>.m4a` and its metadata. Close
    /// the chunk file first. Runs for a moment on long recordings; call it
    /// off the main thread.
    pub fn stop_recording(&self) -> Result<RecordingInfo, InksteadError> {
        Ok(self.with(|lib| lib.stop_recording())?.recording.into())
    }

    /// Stops recording and throws the audio away.
    pub fn cancel_recording(&self) -> Result<(), InksteadError> {
        Ok(self.with(|lib| lib.cancel_recording())?)
    }

    /// Finishes recordings a crash or a killed app left behind. Call it at
    /// launch and tell the user about each one.
    pub fn repair_recordings(&self) -> Result<Vec<RepairedRecording>, InksteadError> {
        let list = self.with(|lib| lib.repair_recordings())?;
        Ok(list
            .into_iter()
            .map(|r| RepairedRecording {
                notebook_id: r.notebook.to_string(),
                notebook_path: r.notebook_path,
                recording: r.recording.into(),
                dropped_bytes: r.dropped_bytes,
            })
            .collect())
    }

    /// The stamp an item made now in a notebook would get. Page editors
    /// stamp strokes, shapes and objects by themselves.
    pub fn audio_stamp(&self, notebook_id: String, duration_ms: u64) -> Option<AudioStamp> {
        let notebook = core::NotebookId::parse(&notebook_id).ok()?;
        self.with(|lib| lib.audio_stamp(&notebook, duration_ms))
            .map(|s| AudioStamp {
                rec: s.rec,
                at_ms: s.at,
            })
    }

    /// "Write along with import": new items get the playback position of
    /// `rec`. Keep it current with `update_write_along`.
    pub fn start_write_along(
        &self,
        notebook_id: String,
        rec: String,
        position_ms: u64,
    ) -> Result<(), InksteadError> {
        let notebook = parse_notebook(&notebook_id)?;
        Ok(self.with(|lib| lib.start_write_along(&notebook, &rec, position_ms))?)
    }

    pub fn update_write_along(
        &self,
        position_ms: u64,
        playing: bool,
        rate: f32,
    ) -> Result<(), InksteadError> {
        Ok(self.with(|lib| lib.update_write_along(position_ms, playing, f64::from(rate)))?)
    }

    pub fn stop_write_along(&self) {
        self.with(|lib| lib.stop_write_along());
    }

    /// Moves a recording to the trash; with `remove_timestamps` the ink
    /// forgets it too. `restore_trash` brings it back.
    pub fn delete_recording(
        &self,
        notebook_id: String,
        rec: String,
        remove_timestamps: bool,
    ) -> Result<TrashEntry, InksteadError> {
        let notebook = parse_notebook(&notebook_id)?;
        Ok(self
            .with(|lib| lib.delete_recording(&notebook, &rec, remove_timestamps))?
            .into())
    }

    /// Adds an M4A (AAC-LC) or ADTS-AAC file to a notebook as it is. Other
    /// formats are converted by the app first.
    pub fn import_recording(
        &self,
        notebook_id: String,
        path: String,
        title: String,
    ) -> Result<RecordingInfo, InksteadError> {
        let notebook = parse_notebook(&notebook_id)?;
        Ok(self
            .with(|lib| lib.import_recording(&notebook, Path::new(&path), &title))?
            .into())
    }

    /// "Save as recording" (AUD-26): the spoken version the app made with
    /// its own voices, as a normal recording with `spoken: true`.
    pub fn import_spoken_recording(
        &self,
        notebook_id: String,
        path: String,
        title: String,
    ) -> Result<RecordingInfo, InksteadError> {
        let notebook = parse_notebook(&notebook_id)?;
        Ok(self
            .with(|lib| lib.import_spoken_recording(&notebook, Path::new(&path), &title))?
            .into())
    }

    /// "Save as recording" for a Markdown note (AUD-26): the spoken version
    /// as `<Note> (spoken).m4a` in `_media/`, embedded at the end of the
    /// note. Returns the audio file's path.
    pub fn save_spoken_for_note(
        &self,
        note_path: String,
        path: String,
    ) -> Result<String, InksteadError> {
        Ok(self.with(|lib| lib.save_spoken_for_note(&note_path, Path::new(&path)))?)
    }

    /// Audio on this device per notebook, largest first.
    pub fn audio_usage(&self) -> Vec<AudioUsage> {
        self.with(|lib| lib.audio_usage())
            .into_iter()
            .map(|u| AudioUsage {
                notebook_id: u.notebook.to_string(),
                path: u.path,
                recordings: u.recordings,
                bytes: u.bytes,
            })
            .collect()
    }

    /// Where playback of a recording stopped last, on any device.
    pub fn playback_position(&self, rec: String) -> Result<Option<u64>, InksteadError> {
        Ok(self.with(|lib| lib.playback_position(&rec))?)
    }

    pub fn set_playback_position(&self, rec: String, at_ms: u64) -> Result<(), InksteadError> {
        Ok(self.with(|lib| lib.set_playback_position(&rec, at_ms))?)
    }
}

#[uniffi::export]
impl InkNotebook {
    /// The recordings, oldest first.
    pub fn recordings(&self) -> Vec<RecordingInfo> {
        lock(&self.inner)
            .recordings()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// The recordings with the size of their file on this device.
    pub fn recording_sizes(&self) -> Vec<RecordingSize> {
        lock(&self.inner)
            .recording_sizes()
            .into_iter()
            .map(|s| RecordingSize {
                recording: s.recording.into(),
                bytes: s.bytes,
                local: s.local,
            })
            .collect()
    }

    /// The absolute path of a recording's audio file, for the player. The
    /// file may not be on this device yet.
    pub fn audio_path(&self, rec: String) -> Result<String, InksteadError> {
        let book = lock(&self.inner);
        let r = book
            .recording(&rec)
            .ok_or_else(|| core::Error::NotFound(format!("recording {rec}")))?;
        Ok(book.audio_dir().join(r.file).to_string_lossy().into_owned())
    }

    pub fn rename_recording(
        &self,
        rec: String,
        title: String,
    ) -> Result<RecordingInfo, InksteadError> {
        Ok(lock(&self.inner).rename_recording(&rec, &title)?.into())
    }

    /// Names the mark at `at_ms` of a finished recording, or adds one.
    pub fn label_mark(
        &self,
        rec: String,
        at_ms: u64,
        label: String,
    ) -> Result<RecordingInfo, InksteadError> {
        Ok(lock(&self.inner).label_mark(&rec, at_ms, &label)?.into())
    }

    pub fn audio_replay(&self) -> ReplaySettings {
        lock(&self.inner).audio_replay().into()
    }

    pub fn set_audio_replay(&self, settings: ReplaySettings) -> Result<(), InksteadError> {
        Ok(lock(&self.inner).set_audio_replay(&settings.into())?)
    }

    /// Removes the stamps of a recording from every page. Returns how many
    /// items changed; open pages hand the change out with
    /// `take_remote_change`.
    pub fn clear_audio_timestamps(&self, rec: String) -> Result<u32, InksteadError> {
        Ok(lock(&self.inner).clear_audio_stamps(&rec)?)
    }

    /// When playback should turn the page, sorted by time.
    pub fn recording_moments(&self, rec: String) -> Result<Vec<PageMoment>, InksteadError> {
        Ok(lock(&self.inner)
            .recording_moments(&rec)?
            .into_iter()
            .map(|m| PageMoment {
                at_ms: m.at_ms,
                page_id: m.page.to_string(),
            })
            .collect())
    }
}

#[uniffi::export]
impl InkPage {
    /// Strokes and objects with a time in a recording, earliest first.
    pub fn stamped_items(&self) -> Vec<StampedItem> {
        self.editor()
            .stamped_items()
            .into_iter()
            .map(|i| StampedItem {
                id: i.id,
                rec: i.stamp.rec,
                at_ms: i.stamp.at,
            })
            .collect()
    }

    /// The stamped item at a finger tap (pt), within 12 pt. `lead_ms` is
    /// the lead-in.
    pub fn audio_hit(&self, x: f32, y: f32, lead_ms: u64) -> Option<AudioHit> {
        self.editor()
            .audio_hit(f64::from(x), f64::from(y), lead_ms)
            .map(Into::into)
    }

    /// How every visible stroke and object looks at `t_ms` of `rec`.
    pub fn audio_replay(
        &self,
        rec: String,
        t_ms: u64,
        settings: ReplaySettings,
    ) -> Vec<ItemReplay> {
        self.editor()
            .audio_replay(&rec, t_ms, &settings.into())
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// The outline of a stroke's first `points` points, for an item that
    /// `audio_replay` shows partly written (Build up). Same format as
    /// `StrokeView.outline`; empty for an unknown id or a shape, which
    /// are drawn whole.
    pub fn partial_outline(&self, stroke_id: String, points: u32) -> Vec<f32> {
        let Ok(id) = core::StrokeId::parse(&stroke_id) else {
            return Vec::new();
        };
        let editor = self.editor();
        let Some(stroke) = editor.stroke(&id) else {
            return Vec::new();
        };
        if stroke.shape().is_some() {
            return Vec::new();
        }
        let n = (points as usize).min(stroke.points.len());
        core::ink::geometry::outline(
            &stroke.style,
            &stroke.points[..n],
            stroke.transform.as_ref(),
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{InkPoint, PenTool, StrokeStyle, open_library};

    #[test]
    fn record_tap_and_link() {
        let dir = tempfile::tempdir().unwrap();
        let lib = open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let summary = lib.create_notebook("Biology".into()).unwrap();
        let book = lib.open_notebook(summary.id.clone()).unwrap();
        let page_id = book.pages()[0].id.clone();
        let start = lib
            .start_recording(
                summary.id.clone(),
                "Lecture".into(),
                64_000,
                Some(page_id.clone()),
            )
            .unwrap();
        let page = book.open_page(page_id.clone()).unwrap();
        let points = (0..10)
            .map(|i| InkPoint {
                x: 50.0 + i as f32 * 5.0,
                y: 100.0,
                pressure: 0.5,
                altitude: 1.0,
                azimuth: 0.8,
                t_ms: i * 10,
            })
            .collect();
        let style = StrokeStyle {
            tool: PenTool::Ballpoint,
            color: "#1A1A1A".into(),
            width: 1.5,
        };
        let stroke = page.add_stroke(style, points).unwrap();
        assert_eq!(lib.recording_status().unwrap().id, start.id);
        std::fs::write(
            &start.chunk_path,
            include_bytes!("../../inkstead-core/tests/fixtures/tone.aac"),
        )
        .unwrap();
        let info = lib.stop_recording().unwrap();
        assert_eq!(info.events[0].kind, "page");
        assert_eq!(info.events[0].detail, page_id);
        assert_eq!(book.recordings(), vec![info.clone()]);
        assert!(std::path::Path::new(&book.audio_path(info.id.clone()).unwrap()).is_file());

        let items = page.stamped_items();
        assert_eq!(items.len(), 1);
        let hit = page.audio_hit(60.0, 104.0, 2_000).unwrap();
        assert_eq!(hit.id, stroke.id);
        let replay = page.audio_replay(info.id.clone(), 0, book.audio_replay());
        assert_eq!(replay.len(), 1);
        let part = page.partial_outline(stroke.id.clone(), 3);
        assert!(!part.is_empty());
        let part_right = part.chunks(2).map(|p| p[0]).fold(f32::MIN, f32::max);
        let full_right = stroke
            .outline
            .chunks(2)
            .map(|p| p[0])
            .fold(f32::MIN, f32::max);
        assert!(part_right < full_right - 20.0);
        assert!(page.partial_outline("s-nothing".into(), 3).is_empty());

        let link =
            audio_time_link("Biology.ink".into(), info.id.clone(), "m4a".into(), 754_120).unwrap();
        let back = parse_audio_time_link(link).unwrap();
        assert_eq!(back.at_ms, 754_000);
        assert!(parse_audio_time_link("[[Note]]".into()).is_none());
        let moments = book.recording_moments(info.id.clone()).unwrap();
        assert_eq!(follow_page(moments, 0), Some(page_id));

        lib.set_playback_position(info.id.clone(), 1_000).unwrap();
        assert_eq!(lib.playback_position(info.id.clone()).unwrap(), Some(1_000));
        let entry = lib
            .delete_recording(summary.id.clone(), info.id.clone(), true)
            .unwrap();
        assert!(page.stamped_items().is_empty());
        assert!(book.recordings().is_empty());
        lib.restore_trash(entry.id).unwrap();
        assert_eq!(book.recordings().len(), 1);
    }
}
