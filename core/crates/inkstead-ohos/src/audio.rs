// SPDX-License-Identifier: GPL-3.0-or-later

//! Audio recorded with the pen (M5), the same API as the UniFFI bindings.
//! Milliseconds are JS numbers (`i64` here); negative values count as 0.

use std::path::Path;

use inkstead_core as core;
use inkstead_core::audio;
use napi_derive_ohos::napi;
use napi_ohos::{Error, Result};

use crate::ink::{InkNotebook, InkPage, lock, page_id};
use crate::{InkLibrary, Js, TrashEntry};

fn parse_notebook(id: &str) -> Result<core::NotebookId> {
    core::NotebookId::parse(id).map_err(|e| Error::from_reason(e.to_string()))
}

fn ms(v: i64) -> u64 {
    v.max(0) as u64
}

fn js(v: u64) -> i64 {
    v.min(i64::MAX as u64) as i64
}

#[napi(object)]
pub struct RecordingSegment {
    pub wall_start: String,
    pub from_ms: i64,
    pub to_ms: i64,
}

#[napi(object)]
pub struct RecordingEvent {
    pub at_ms: i64,
    pub kind: String,
    pub detail: String,
}

#[napi(object)]
pub struct RecordingInfo {
    pub id: String,
    pub title: String,
    pub file: String,
    pub sha256: String,
    pub started: String,
    pub duration_ms: i64,
    pub sample_rate: u32,
    pub channels: u32,
    pub bitrate: u32,
    pub source: Option<String>,
    pub original_name: Option<String>,
    pub transcript: Option<String>,
    pub segments: Vec<RecordingSegment>,
    pub events: Vec<RecordingEvent>,
}

impl From<audio::Recording> for RecordingInfo {
    fn from(r: audio::Recording) -> Self {
        let events = r
            .events_sorted()
            .into_iter()
            .map(|e| RecordingEvent {
                at_ms: js(e.at_ms),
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
            duration_ms: js(r.duration_ms),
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
                    from_ms: js(s.from_ms),
                    to_ms: js(s.to_ms),
                })
                .collect(),
            events,
        }
    }
}

#[napi(object)]
pub struct RecordingSize {
    pub recording: RecordingInfo,
    pub bytes: i64,
    pub local: bool,
}

#[napi(object)]
pub struct RecordingStart {
    pub id: String,
    pub chunk_path: String,
    pub chunk_ms: i64,
}

#[napi(object)]
pub struct RecordingStatus {
    pub id: String,
    pub notebook_id: String,
    pub title: String,
    pub elapsed_ms: i64,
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
            elapsed_ms: js(s.elapsed_ms),
            paused: s.paused,
            chunk: s.chunk,
            chunk_path: s.chunk_path.to_string_lossy().into_owned(),
        }
    }
}

#[napi(object)]
pub struct RepairedRecording {
    pub notebook_id: String,
    pub notebook_path: String,
    pub recording: RecordingInfo,
    pub dropped_bytes: i64,
}

#[napi(object)]
pub struct AudioStamp {
    pub rec: String,
    pub at_ms: i64,
}

#[napi(object)]
pub struct StampedItem {
    pub id: String,
    pub rec: String,
    pub at_ms: i64,
}

#[napi(object)]
pub struct AudioHit {
    pub id: String,
    pub rec: String,
    pub at_ms: i64,
    pub play_from_ms: i64,
}

#[napi(string_enum = "lowercase")]
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum ReplayMode {
    Follow,
    DimFuture,
    BuildUp,
    Off,
}

#[napi(object)]
#[derive(Clone)]
pub struct ReplaySettings {
    pub mode: ReplayMode,
    pub follow_page: bool,
    pub future_opacity: f64,
    pub highlight_ms: i64,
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
            future_opacity: s.future_opacity,
            highlight_ms: js(s.highlight_ms),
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
            future_opacity: s.future_opacity,
            highlight_ms: ms(s.highlight_ms),
            show_untimestamped: s.show_untimestamped,
        }
        .clamped()
    }
}

#[napi(object)]
pub struct ItemReplay {
    pub id: String,
    pub visible: bool,
    pub opacity: f64,
    pub highlight: f64,
    pub outline: bool,
    pub points: Option<u32>,
}

#[napi(object)]
pub struct PageMoment {
    pub at_ms: i64,
    pub page_id: String,
}

#[napi(object)]
pub struct AudioUsage {
    pub notebook_id: String,
    pub path: String,
    pub recordings: u32,
    pub bytes: i64,
}

#[napi(object)]
pub struct TimeLink {
    pub notebook: String,
    pub rec: String,
    pub ext: String,
    pub at_ms: i64,
    pub file_path: String,
}

#[napi]
pub fn audio_time_link(
    notebook_path: String,
    rec: String,
    ext: String,
    at_ms: i64,
) -> Result<String> {
    audio::TimeLink {
        notebook: notebook_path,
        rec,
        ext,
        at_ms: ms(at_ms),
    }
    .to_markdown()
    .js()
}

#[napi]
pub fn parse_audio_time_link(link: String) -> Option<TimeLink> {
    let l = audio::TimeLink::parse(&link).ok()?;
    Some(TimeLink {
        file_path: l.file_path(),
        notebook: l.notebook,
        rec: l.rec,
        ext: l.ext,
        at_ms: js(l.at_ms),
    })
}

#[napi]
pub fn follow_page(moments: Vec<PageMoment>, t_ms: i64) -> Option<String> {
    let n = moments.partition_point(|m| m.at_ms <= t_ms);
    n.checked_sub(1).map(|i| moments[i].page_id.clone())
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn start_recording(
        &self,
        notebook_id: String,
        title: String,
        bitrate: u32,
        page_id: Option<String>,
    ) -> Result<RecordingStart> {
        let notebook = parse_notebook(&notebook_id)?;
        let page = page_id.as_deref().map(self::page_id).transpose()?;
        let s = self
            .with(|lib| lib.start_recording(&notebook, &title, bitrate, page.as_ref()))
            .js()?;
        Ok(RecordingStart {
            id: s.id,
            chunk_path: s.chunk_path.to_string_lossy().into_owned(),
            chunk_ms: js(s.chunk_ms),
        })
    }

    #[napi]
    pub fn pause_recording(&self) -> Result<RecordingStatus> {
        self.with(|lib| lib.pause_recording()).js().map(Into::into)
    }

    #[napi]
    pub fn resume_recording(&self) -> Result<RecordingStatus> {
        self.with(|lib| lib.resume_recording()).js().map(Into::into)
    }

    #[napi]
    pub fn recording_status(&self) -> Option<RecordingStatus> {
        self.with(|lib| lib.recording_status()).map(Into::into)
    }

    #[napi]
    pub fn mark_recording(&self, label: String) -> Result<i64> {
        self.with(|lib| lib.mark_recording(&label)).js().map(js)
    }

    #[napi]
    pub fn label_recording_mark(&self, at_ms: i64, label: String) -> Result<()> {
        self.with(|lib| lib.label_recording_mark(ms(at_ms), &label))
            .js()
    }

    #[napi]
    pub fn recording_page(&self, page_id: String) -> Result<i64> {
        let page = self::page_id(&page_id)?;
        self.with(|lib| lib.recording_page(&page)).js().map(js)
    }

    #[napi]
    pub fn interrupt_recording(&self, reason: String) -> Result<RecordingStatus> {
        self.with(|lib| lib.interrupt_recording(&reason))
            .js()
            .map(Into::into)
    }

    #[napi]
    pub fn recording_route_change(&self, to: String) -> Result<i64> {
        self.with(|lib| lib.recording_route_change(&to))
            .js()
            .map(js)
    }

    #[napi]
    pub fn next_recording_chunk(&self) -> Result<String> {
        let path = self.with(|lib| lib.next_recording_chunk()).js()?;
        Ok(path.to_string_lossy().into_owned())
    }

    #[napi]
    pub fn stop_recording(&self) -> Result<RecordingInfo> {
        self.with(|lib| lib.stop_recording())
            .js()
            .map(|done| done.recording.into())
    }

    #[napi]
    pub fn cancel_recording(&self) -> Result<()> {
        self.with(|lib| lib.cancel_recording()).js()
    }

    #[napi]
    pub fn repair_recordings(&self) -> Result<Vec<RepairedRecording>> {
        let list = self.with(|lib| lib.repair_recordings()).js()?;
        Ok(list
            .into_iter()
            .map(|r| RepairedRecording {
                notebook_id: r.notebook.to_string(),
                notebook_path: r.notebook_path,
                recording: r.recording.into(),
                dropped_bytes: js(r.dropped_bytes),
            })
            .collect())
    }

    #[napi]
    pub fn audio_stamp(&self, notebook_id: String, duration_ms: i64) -> Option<AudioStamp> {
        let notebook = core::NotebookId::parse(&notebook_id).ok()?;
        self.with(|lib| lib.audio_stamp(&notebook, ms(duration_ms)))
            .map(|s| AudioStamp {
                rec: s.rec,
                at_ms: js(s.at),
            })
    }

    #[napi]
    pub fn start_write_along(
        &self,
        notebook_id: String,
        rec: String,
        position_ms: i64,
    ) -> Result<()> {
        let notebook = parse_notebook(&notebook_id)?;
        self.with(|lib| lib.start_write_along(&notebook, &rec, ms(position_ms)))
            .js()
    }

    #[napi]
    pub fn update_write_along(&self, position_ms: i64, playing: bool, rate: f64) -> Result<()> {
        self.with(|lib| lib.update_write_along(ms(position_ms), playing, rate))
            .js()
    }

    #[napi]
    pub fn stop_write_along(&self) {
        self.with(|lib| lib.stop_write_along());
    }

    #[napi]
    pub fn delete_recording(
        &self,
        notebook_id: String,
        rec: String,
        remove_timestamps: bool,
    ) -> Result<TrashEntry> {
        let notebook = parse_notebook(&notebook_id)?;
        self.with(|lib| lib.delete_recording(&notebook, &rec, remove_timestamps))
            .js()
            .map(Into::into)
    }

    /// "Save as recording" (AUD-26): the spoken version as a normal
    /// recording with `spoken: true`.
    #[napi]
    pub fn import_spoken_recording(
        &self,
        notebook_id: String,
        path: String,
        title: String,
    ) -> Result<RecordingInfo> {
        let notebook = parse_notebook(&notebook_id)?;
        self.with(|lib| lib.import_spoken_recording(&notebook, Path::new(&path), &title))
            .js()
            .map(Into::into)
    }

    /// "Save as recording" for a Markdown note (AUD-26).
    #[napi]
    pub fn save_spoken_for_note(&self, note_path: String, path: String) -> Result<String> {
        self.with(|lib| lib.save_spoken_for_note(&note_path, Path::new(&path)))
            .js()
    }

    #[napi]
    pub fn import_recording(
        &self,
        notebook_id: String,
        path: String,
        title: String,
    ) -> Result<RecordingInfo> {
        let notebook = parse_notebook(&notebook_id)?;
        self.with(|lib| lib.import_recording(&notebook, Path::new(&path), &title))
            .js()
            .map(Into::into)
    }

    #[napi]
    pub fn audio_usage(&self) -> Vec<AudioUsage> {
        self.with(|lib| lib.audio_usage())
            .into_iter()
            .map(|u| AudioUsage {
                notebook_id: u.notebook.to_string(),
                path: u.path,
                recordings: u.recordings,
                bytes: js(u.bytes),
            })
            .collect()
    }

    #[napi]
    pub fn playback_position(&self, rec: String) -> Result<Option<i64>> {
        self.with(|lib| lib.playback_position(&rec))
            .js()
            .map(|p| p.map(js))
    }

    #[napi]
    pub fn set_playback_position(&self, rec: String, at_ms: i64) -> Result<()> {
        self.with(|lib| lib.set_playback_position(&rec, ms(at_ms)))
            .js()
    }
}

#[napi]
impl InkNotebook {
    #[napi]
    pub fn recordings(&self) -> Vec<RecordingInfo> {
        lock(&self.inner)
            .recordings()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    #[napi]
    pub fn recording_sizes(&self) -> Vec<RecordingSize> {
        lock(&self.inner)
            .recording_sizes()
            .into_iter()
            .map(|s| RecordingSize {
                recording: s.recording.into(),
                bytes: js(s.bytes),
                local: s.local,
            })
            .collect()
    }

    #[napi]
    pub fn audio_path(&self, rec: String) -> Result<String> {
        let book = lock(&self.inner);
        let r = book
            .recording(&rec)
            .ok_or_else(|| Error::from_reason(format!("recording {rec} not found")))?;
        Ok(book.audio_dir().join(r.file).to_string_lossy().into_owned())
    }

    #[napi]
    pub fn rename_recording(&self, rec: String, title: String) -> Result<RecordingInfo> {
        lock(&self.inner)
            .rename_recording(&rec, &title)
            .js()
            .map(Into::into)
    }

    #[napi]
    pub fn label_mark(&self, rec: String, at_ms: i64, label: String) -> Result<RecordingInfo> {
        lock(&self.inner)
            .label_mark(&rec, ms(at_ms), &label)
            .js()
            .map(Into::into)
    }

    #[napi]
    pub fn audio_replay(&self) -> ReplaySettings {
        lock(&self.inner).audio_replay().into()
    }

    #[napi]
    pub fn set_audio_replay(&self, settings: ReplaySettings) -> Result<()> {
        lock(&self.inner).set_audio_replay(&settings.into()).js()
    }

    #[napi]
    pub fn clear_audio_timestamps(&self, rec: String) -> Result<u32> {
        lock(&self.inner).clear_audio_stamps(&rec).js()
    }

    #[napi]
    pub fn recording_moments(&self, rec: String) -> Result<Vec<PageMoment>> {
        Ok(lock(&self.inner)
            .recording_moments(&rec)
            .js()?
            .into_iter()
            .map(|m| PageMoment {
                at_ms: js(m.at_ms),
                page_id: m.page.to_string(),
            })
            .collect())
    }
}

#[napi]
impl InkPage {
    #[napi]
    pub fn stamped_items(&self) -> Vec<StampedItem> {
        self.editor()
            .stamped_items()
            .into_iter()
            .map(|i| StampedItem {
                id: i.id,
                rec: i.stamp.rec,
                at_ms: js(i.stamp.at),
            })
            .collect()
    }

    #[napi]
    pub fn audio_hit(&self, x: f64, y: f64, lead_ms: i64) -> Option<AudioHit> {
        self.editor()
            .audio_hit(x, y, ms(lead_ms))
            .map(|h| AudioHit {
                id: h.id,
                rec: h.rec,
                at_ms: js(h.at_ms),
                play_from_ms: js(h.play_from_ms),
            })
    }

    #[napi]
    pub fn audio_replay(
        &self,
        rec: String,
        t_ms: i64,
        settings: ReplaySettings,
    ) -> Vec<ItemReplay> {
        self.editor()
            .audio_replay(&rec, ms(t_ms), &settings.into())
            .into_iter()
            .map(|r| ItemReplay {
                id: r.id,
                visible: r.visible,
                opacity: f64::from(r.opacity),
                highlight: f64::from(r.highlight),
                outline: r.outline,
                points: r.points,
            })
            .collect()
    }
}
