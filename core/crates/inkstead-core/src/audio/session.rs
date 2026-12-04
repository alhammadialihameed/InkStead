// SPDX-License-Identifier: GPL-3.0-or-later

//! The recording clock (AUD-01, AUD-04) and what happens on stop and after
//! a crash.
//!
//! The app owns the microphone and the encoder. It writes ADTS-AAC frames
//! to the chunk file the core names (`r_<ULID>.000.aac.part`, then `.001`
//! after 30 minutes of audio, ...). The core keeps the clock: time since
//! the start with pauses left out, which is what new strokes are stamped
//! with. On stop the chunks are joined into `r_<ULID>.m4a` without
//! re-encoding. While recording, `r_<ULID>.part.json` holds the metadata
//! so far, so a crash loses nothing but the audio after the last whole
//! frame.

use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, MutexGuard};

use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

use super::adts::{self, Config};
use super::{BITRATES, CHUNK_MS, DIR, Event, Recording, Segment, Stamp, wall_time};
use crate::crdt::log::{CrdtLog, Protection};
use crate::doc::notebook::book_doc_id;
use crate::error::{Error, IoContext, Result};
use crate::ids::{NotebookId, PageId};
use crate::library::{ChangeKind, Library};
use crate::util::{mtime_ms, now_ms, write_atomic_raw};
use crate::vault::{ENCRYPTED_EXT, files};

/// Milliseconds on a monotonic clock, for everything the recording clock
/// measures. Wall-clock changes (time zone, NTP) do not move it.
pub fn clock_ms() -> u64 {
    static START: std::sync::OnceLock<std::time::Instant> = std::sync::OnceLock::new();
    START
        .get_or_init(std::time::Instant::now)
        .elapsed()
        .as_millis() as u64
}

/// What the app needs to start writing audio.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RecordingStart {
    pub id: String,
    /// Absolute path of the first chunk to write ADTS frames to.
    pub chunk_path: PathBuf,
    /// Audio per chunk; start the next chunk ([`Library::next_recording_chunk`])
    /// after this much.
    pub chunk_ms: u64,
}

/// The running recording, for the recording bar.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RecordingStatus {
    pub id: String,
    pub notebook: NotebookId,
    pub title: String,
    /// Time recorded so far, pauses left out.
    pub elapsed_ms: u64,
    pub paused: bool,
    pub chunk: u32,
    pub chunk_path: PathBuf,
}

/// A recording finished on stop.
#[derive(Clone, Debug, PartialEq)]
pub struct StopResult {
    pub notebook: NotebookId,
    pub recording: Recording,
}

/// A recording rebuilt from the chunks a crash left behind.
#[derive(Clone, Debug, PartialEq)]
pub struct RepairedRecording {
    pub notebook: NotebookId,
    /// Library path of the notebook.
    pub notebook_path: String,
    pub recording: Recording,
    /// Bytes after the last whole frame that were dropped.
    pub dropped_bytes: u64,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct Open {
    wall_start: String,
    from_ms: u64,
}

/// `r_<ULID>.part.json` while recording.
#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct Journal {
    notebook: NotebookId,
    recording: Recording,
    /// The stretch being recorded now; `None` while paused.
    open: Option<Open>,
}

struct Session {
    notebook: NotebookId,
    dir: PathBuf,
    recording: Recording,
    log: Option<Arc<CrdtLog>>,
    /// Time recorded before the current stretch.
    done_ms: u64,
    /// Clock at the start of the current stretch; `None` while paused.
    since: Option<u64>,
    open_wall: String,
    chunk: u32,
}

impl Session {
    fn elapsed(&self, now: u64) -> u64 {
        self.done_ms + self.since.map_or(0, |s| now.saturating_sub(s))
    }

    fn journal(&self) -> Journal {
        Journal {
            notebook: self.notebook.clone(),
            recording: self.recording.clone(),
            open: self.since.map(|_| Open {
                wall_start: self.open_wall.clone(),
                from_ms: self.done_ms,
            }),
        }
    }

    fn save_journal(&self) -> Result<()> {
        let json = serde_json::to_vec(&self.journal()).unwrap_or_default();
        let path = journal_path(&self.dir, &self.recording.id);
        match &self.log {
            Some(log) => log
                .write_document_file(&book_doc_id(&self.notebook), &path, &json)
                .map(drop),
            None => write_atomic_raw(&path, &json),
        }
    }

    fn chunk_path(&self) -> PathBuf {
        chunk_path(&self.dir, &self.recording.id, self.chunk)
    }

    fn pause(&mut self, now: u64) {
        if self.since.is_some() {
            let end = self.elapsed(now);
            self.recording.segments.push(Segment {
                wall_start: self.open_wall.clone(),
                from_ms: self.done_ms,
                to_ms: end,
            });
            self.done_ms = end;
            self.since = None;
        }
    }

    fn status(&self, now: u64) -> RecordingStatus {
        RecordingStatus {
            id: self.recording.id.clone(),
            notebook: self.notebook.clone(),
            title: self.recording.title.clone(),
            elapsed_ms: self.elapsed(now),
            paused: self.since.is_none(),
            chunk: self.chunk,
            chunk_path: self.chunk_path(),
        }
    }
}

/// Playing an imported recording while writing along (AUD-06): new
/// strokes get the playback position.
struct WriteAlong {
    notebook: NotebookId,
    rec: String,
    position_ms: u64,
    /// Clock when playback last started; `None` while paused.
    since: Option<u64>,
    /// Playback speed in thousandths (1000 is 1x).
    rate: u64,
}

enum Live {
    Recording(Box<Session>),
    WriteAlong(WriteAlong),
}

/// The one recording (or write-along playback) of this device, shared by
/// the library and the page editors it opens. Only one runs at a time.
#[derive(Clone, Default)]
pub struct Recorder(Arc<Mutex<Option<Live>>>);

impl Recorder {
    fn lock(&self) -> MutexGuard<'_, Option<Live>> {
        self.0.lock().unwrap_or_else(|e| e.into_inner())
    }

    fn with_session<T>(&self, f: impl FnOnce(&mut Session) -> Result<T>) -> Result<T> {
        match self.lock().as_mut() {
            Some(Live::Recording(s)) => f(s),
            _ => Err(Error::InvalidArgument("nothing is being recorded".into())),
        }
    }

    /// The stamp for an item made now in a page of `notebook` whose first
    /// point was `duration_ms` ago. `None` while paused, while nothing
    /// runs, or when the recording belongs to another notebook.
    pub(crate) fn stamp(&self, notebook: &NotebookId, duration_ms: u64, now: u64) -> Option<Stamp> {
        match self.lock().as_ref()? {
            Live::Recording(s) if &s.notebook == notebook => {
                s.since?;
                // A stroke begun during the pause counts from the resume.
                let at = s.elapsed(now).saturating_sub(duration_ms).max(s.done_ms);
                Some(Stamp {
                    rec: s.recording.id.clone(),
                    at,
                })
            }
            Live::WriteAlong(w) if &w.notebook == notebook => {
                let played = w
                    .since
                    .map_or(0, |since| now.saturating_sub(since) * w.rate / 1000);
                Some(Stamp {
                    rec: w.rec.clone(),
                    at: (w.position_ms + played).saturating_sub(duration_ms * w.rate / 1000),
                })
            }
            _ => None,
        }
    }

    /// The notebook of the running recording (not of a write-along).
    pub(crate) fn recording_notebook(&self) -> Option<NotebookId> {
        match self.lock().as_ref()? {
            Live::Recording(s) => Some(s.notebook.clone()),
            Live::WriteAlong(_) => None,
        }
    }

    pub(crate) fn active_id(&self) -> Option<String> {
        match self.lock().as_ref()? {
            Live::Recording(s) => Some(s.recording.id.clone()),
            Live::WriteAlong(_) => None,
        }
    }

    /// `at` is the monotonic clock and the wall clock (Unix ms) now.
    fn start(
        &self,
        notebook: NotebookId,
        (dir, log): (PathBuf, Option<Arc<CrdtLog>>),
        title: &str,
        bitrate: u32,
        page: Option<&PageId>,
        (now, wall_ms): (u64, i64),
    ) -> Result<RecordingStart> {
        if !BITRATES.contains(&bitrate) {
            return Err(Error::InvalidArgument(format!(
                "{bitrate} is not a recording bit rate"
            )));
        }
        let mut live = self.lock();
        if matches!(live.as_ref(), Some(Live::Recording(_))) {
            return Err(Error::InvalidArgument(
                "a recording is running; stop it first".into(),
            ));
        }
        if let Some(log) = &log
            && log.require_document_write(&book_doc_id(&notebook))? != Protection::Plain
        {
            return Err(Error::Locked);
        }
        fs::create_dir_all(&dir).at(&dir)?;
        let mut recording = Recording::new(super::new_id(), title, bitrate, wall_ms);
        if let Some(page) = page {
            recording.events.push(Event::page(0, page.as_str()));
        }
        let session = Session {
            notebook,
            dir,
            open_wall: recording.started.clone(),
            recording,
            log,
            done_ms: 0,
            since: Some(now),
            chunk: 0,
        };
        session.save_journal()?;
        let start = RecordingStart {
            id: session.recording.id.clone(),
            chunk_path: session.chunk_path(),
            chunk_ms: CHUNK_MS,
        };
        *live = Some(Live::Recording(Box::new(session)));
        Ok(start)
    }

    fn pause(&self, now: u64) -> Result<RecordingStatus> {
        self.with_session(|s| {
            s.pause(now);
            s.save_journal()?;
            Ok(s.status(now))
        })
    }

    fn resume(&self, now: u64, wall_ms: i64) -> Result<RecordingStatus> {
        self.with_session(|s| {
            if s.since.is_none() {
                s.since = Some(now);
                s.open_wall = wall_time(wall_ms);
                s.save_journal()?;
            }
            Ok(s.status(now))
        })
    }

    fn event(&self, now: u64, event: impl FnOnce(u64) -> Event) -> Result<u64> {
        self.with_session(|s| {
            let at = s.elapsed(now);
            s.recording.events.push(event(at));
            s.save_journal()?;
            Ok(at)
        })
    }

    fn status(&self, now: u64) -> Option<RecordingStatus> {
        match self.lock().as_ref()? {
            Live::Recording(s) => Some(s.status(now)),
            Live::WriteAlong(_) => None,
        }
    }

    fn take(&self, now: u64) -> Result<Session> {
        let mut live = self.lock();
        match live.take() {
            Some(Live::Recording(mut s)) => {
                s.pause(now);
                Ok(*s)
            }
            other => {
                *live = other;
                Err(Error::InvalidArgument("nothing is being recorded".into()))
            }
        }
    }
}

fn journal_path(dir: &Path, id: &str) -> PathBuf {
    dir.join(format!("{id}.part.json"))
}

fn chunk_path(dir: &Path, id: &str, chunk: u32) -> PathBuf {
    dir.join(format!("{id}.{chunk:03}.aac.part"))
}

/// The chunk files of a recording in order. `r_<ULID>.aac.part` (one file,
/// as AUD-01 first described it) comes first.
fn chunks(dir: &Path, id: &str) -> Result<Vec<PathBuf>> {
    let mut found: Vec<(i64, PathBuf)> = Vec::new();
    let entries = match fs::read_dir(dir) {
        Ok(e) => e,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
        Err(e) => return Err(e).at(dir),
    };
    for entry in entries.filter_map(|e| e.ok()) {
        let name = entry.file_name();
        let Some(original) = name.to_str() else {
            continue;
        };
        let name = original.strip_suffix(ENCRYPTED_EXT).unwrap_or(original);
        let Some(rest) = name
            .strip_prefix(id)
            .and_then(|r| r.strip_suffix(".aac.part"))
        else {
            continue;
        };
        let index = match rest.strip_prefix('.') {
            None if rest.is_empty() => -1,
            Some(n) if !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit()) => {
                n.parse().unwrap_or(i64::MAX)
            }
            _ => continue,
        };
        found.push((index, dir.join(name)));
    }
    found.sort();
    found.dedup();
    Ok(found.into_iter().map(|(_, p)| p).collect())
}

/// Recording ids with chunk files in `dir`.
fn ids_with_chunks(dir: &Path) -> Vec<String> {
    let Ok(entries) = fs::read_dir(dir) else {
        return Vec::new();
    };
    let mut ids: Vec<String> = entries
        .filter_map(|e| e.ok())
        .filter_map(|e| e.file_name().to_str().map(str::to_owned))
        .filter(|n| {
            n.strip_suffix(ENCRYPTED_EXT)
                .unwrap_or(n)
                .ends_with(".aac.part")
        })
        .filter_map(|n| n.get(..28).map(str::to_owned))
        .filter(|id| super::is_recording_id(id))
        .collect();
    ids.sort();
    ids.dedup();
    ids
}

/// Joins the chunks of `recording` into `<id>.m4a`, fills in the audio
/// fields and removes the chunks and the journal. With `lenient`, each
/// chunk is read up to its last whole frame (crash repair); otherwise a
/// cut-off frame at the end of a chunk is dropped too, since the app may
/// have been stopped mid-write, but anything else that is not ADTS is an
/// error. The publisher saves the finished recording before the chunks
/// are discarded. Returns the recording and the bytes dropped.
fn finalize(
    dir: &Path,
    work_dir: &Path,
    mut recording: Recording,
    lenient: bool,
    publish: impl FnOnce(&Path, &Recording) -> Result<()>,
) -> Result<(Recording, u64)> {
    let parts = chunks(dir, &recording.id)?;
    let mut config: Option<Config> = None;
    let mut sizes: Vec<u32> = Vec::new();
    let mut dropped = 0u64;
    // Per chunk: how many frames to take.
    let mut takes: Vec<usize> = Vec::new();
    for part in &parts {
        let bytes = files::read_file(part)?;
        let stream = adts::parse(&bytes, false)?;
        let rest = bytes.len() - stream.whole;
        // Without `lenient`, only a frame cut off at the end may follow.
        if !lenient && rest > 0 && !adts::looks_like_adts(&bytes[stream.whole..]) {
            return Err(Error::Format {
                path: part.clone(),
                message: "not an AAC-LC ADTS stream".into(),
            });
        }
        dropped += rest as u64;
        let take = match (config, stream.config) {
            (Some(known), Some(c)) if known != c => 0,
            _ => stream.frames.len(),
        };
        if config.is_none() {
            config = stream.config;
        }
        sizes.extend(stream.frames[..take].iter().map(|f| f.len as u32));
        takes.push(take);
    }
    let Some(config) = config.filter(|_| !sizes.is_empty()) else {
        discard(dir, &recording.id)?;
        return Err(Error::InvalidArgument(
            "the recording holds no audio".into(),
        ));
    };
    let header = super::mp4::header(&config, recording.bitrate.max(1), &sizes)?;
    let file = format!("{}.m4a", recording.id);
    let tmp = work_dir.join(format!(".{file}.inkstead-tmp"));
    let mut hash = Sha256::new();
    {
        let mut out = std::io::BufWriter::new(fs::File::create(&tmp).at(&tmp)?);
        out.write_all(&header).at(&tmp)?;
        hash.update(&header);
        for (part, take) in parts.iter().zip(&takes) {
            let bytes = files::read_file(part)?;
            let stream = adts::parse(&bytes, false)?;
            for f in &stream.frames[..*take] {
                let data = &bytes[f.start..f.start + f.len];
                out.write_all(data).at(&tmp)?;
                hash.update(data);
            }
        }
        let file = out.into_inner().map_err(|e| e.into_error()).at(&tmp)?;
        file.sync_all().at(&tmp)?;
    }
    let duration = sizes.len() as u64 * adts::FRAME_SAMPLES * 1000 / u64::from(config.rate);
    let payload: u64 = sizes.iter().map(|s| u64::from(*s)).sum();
    recording.file = file;
    recording.sha256 = crate::util::hex(&hash.finalize());
    recording.sample_rate = config.rate;
    recording.channels = config.channels;
    if recording.bitrate == 0 && duration > 0 {
        recording.bitrate = (payload * 8 * 1000 / duration) as u32;
    }
    // The audio is what plays; the clock may differ by a frame or two.
    recording.duration_ms = duration;
    for seg in &mut recording.segments {
        seg.to_ms = seg.to_ms.min(duration);
        seg.from_ms = seg.from_ms.min(seg.to_ms);
    }
    if let Some(last) = recording.segments.last_mut() {
        last.to_ms = duration;
    }
    if lenient {
        recording.events.push(Event::interrupted(duration, "crash"));
    }
    let published = publish(&tmp, &recording);
    let _ = fs::remove_file(&tmp);
    published?;
    discard(dir, &recording.id)?;
    Ok((recording, dropped))
}

/// Removes the chunks and the journal of a recording.
fn discard(dir: &Path, id: &str) -> Result<()> {
    for part in chunks(dir, id)? {
        files::remove_file(&part)?;
    }
    files::remove_file(&journal_path(dir, id))
}

/// Rebuilds a recording that a crash interrupted.
fn repair(
    dir: &Path,
    work_dir: &Path,
    notebook: &NotebookId,
    id: &str,
    publish: impl FnOnce(&Path, &Recording) -> Result<()>,
) -> Result<(Recording, u64)> {
    let journal: Option<Journal> = files::read_file(&journal_path(dir, id))
        .ok()
        .and_then(|b| serde_json::from_slice(&b).ok())
        .filter(|j: &Journal| j.recording.id == id && &j.notebook == notebook);
    let (mut recording, open) = match journal {
        Some(j) => (j.recording, j.open),
        None => {
            let started = chunks(dir, id)?
                .first()
                .and_then(|p| {
                    fs::metadata(p)
                        .or_else(|_| fs::metadata(files::age_path(p)))
                        .ok()
                })
                .map_or_else(now_ms, |m| mtime_ms(&m));
            let r = Recording::new(id.to_owned(), "", 0, started);
            let open = Open {
                wall_start: r.started.clone(),
                from_ms: 0,
            };
            (r, Some(open))
        }
    };
    if let Some(open) = open {
        recording.segments.push(Segment {
            wall_start: open.wall_start,
            from_ms: open.from_ms,
            to_ms: u64::MAX,
        });
    }
    finalize(dir, work_dir, recording, true, publish)
}

impl Library {
    /// Starts recording into a notebook (AUD-01). `page` is the page shown
    /// now; it is logged as the first page event. Only one recording runs
    /// on a device.
    pub fn start_recording(
        &self,
        notebook: &NotebookId,
        title: &str,
        bitrate: u32,
        page: Option<&PageId>,
    ) -> Result<RecordingStart> {
        if self.voice_note_recording() {
            return Err(Error::InvalidArgument(
                "a voice note is being recorded; finish it first".into(),
            ));
        }
        let audio = self.notebook_dir(notebook)?.join(DIR);
        let doc = book_doc_id(notebook);
        // An encrypted notebook records into the app's private storage.
        let (dir, journal_log) = if self.log().require_document_write(&doc)? == Protection::Plain {
            (audio, Some(Arc::clone(self.log())))
        } else {
            (self.recording_mirror(&audio)?, None)
        };
        self.recorder.start(
            notebook.clone(),
            (dir, journal_log),
            title,
            bitrate,
            page,
            (clock_ms(), now_ms()),
        )
    }

    /// Whether a recording runs into an encrypted notebook: its audio is in
    /// the app's private storage until it stops, and locking would clear it.
    pub(crate) fn recording_sealed(&self) -> bool {
        self.recorder.recording_notebook().is_some_and(|nb| {
            !matches!(
                self.log().protection(&book_doc_id(&nb), true),
                Ok(Protection::Plain)
            )
        })
    }

    /// Pauses the recording. Strokes drawn now get no stamp.
    pub fn pause_recording(&self) -> Result<RecordingStatus> {
        self.recorder.pause(clock_ms())
    }

    /// Resumes a paused recording; the time goes on where it stopped.
    pub fn resume_recording(&self) -> Result<RecordingStatus> {
        self.recorder.resume(clock_ms(), now_ms())
    }

    /// The running recording, if any.
    pub fn recording_status(&self) -> Option<RecordingStatus> {
        self.recorder.status(clock_ms())
    }

    /// "Mark moment": a bookmark at the current time. Returns the time.
    pub fn mark_recording(&self, label: &str) -> Result<u64> {
        self.recorder
            .event(clock_ms(), |at| Event::marker(at, label.trim()))
    }

    /// Names the bookmark at `at_ms` of the running recording (a long
    /// press on "Mark moment").
    pub fn label_recording_mark(&self, at_ms: u64, label: &str) -> Result<()> {
        self.recorder.with_session(|s| {
            let mark = s
                .recording
                .events
                .iter_mut()
                .rev()
                .find(|e| e.kind == "marker" && e.at_ms == at_ms)
                .ok_or_else(|| Error::NotFound(format!("marker at {at_ms} ms")))?;
            mark.fields
                .insert("label".into(), serde_json::json!(label.trim()));
            s.save_journal()
        })
    }

    /// Logs a page turn (playback follows it).
    pub fn recording_page(&self, page: &PageId) -> Result<u64> {
        self.recorder
            .event(clock_ms(), |at| Event::page(at, page.as_str()))
    }

    /// A call or another app took the microphone (AUD-04): logs an
    /// `interrupted` event and pauses.
    pub fn interrupt_recording(&self, reason: &str) -> Result<RecordingStatus> {
        let now = clock_ms();
        self.recorder.with_session(|s| {
            let at = s.elapsed(now);
            s.recording.events.push(Event::interrupted(at, reason));
            s.pause(now);
            s.save_journal()?;
            Ok(s.status(now))
        })
    }

    /// The microphone changed, for example from Bluetooth to built-in.
    pub fn recording_route_change(&self, to: &str) -> Result<u64> {
        self.recorder
            .event(clock_ms(), |at| Event::route_change(at, to))
    }

    /// Moves on to the next chunk file (every 30 minutes of audio, AUD-04)
    /// and returns its path.
    pub fn next_recording_chunk(&self) -> Result<PathBuf> {
        self.recorder.with_session(|s| {
            // An encoder already given a shared path can close that chunk, but
            // it can't start another once the notebook becomes protected.
            if let Some(log) = &s.log
                && log.require_document_write(&book_doc_id(&s.notebook))? != Protection::Plain
            {
                return Err(Error::Locked);
            }
            s.chunk += 1;
            Ok(s.chunk_path())
        })
    }

    /// The stamp a new item made in `notebook` would get now; `duration_ms`
    /// is how long ago its first point was. Page editors stamp new strokes,
    /// shapes and objects by themselves.
    pub fn audio_stamp(&self, notebook: &NotebookId, duration_ms: u64) -> Option<Stamp> {
        self.recorder.stamp(notebook, duration_ms, clock_ms())
    }

    /// Stops the recording: the chunks become `r_<ULID>.m4a` (the AAC
    /// frames are copied, not re-encoded) and the metadata goes into the
    /// notebook. The app closes its chunk file before calling this.
    pub fn stop_recording(&self) -> Result<StopResult> {
        let session = self.recorder.take(clock_ms())?;
        let audio = self.notebook_dir(&session.notebook)?.join(DIR);
        let doc = book_doc_id(&session.notebook);
        let work = self.recording_work_dir(&doc, &audio)?;
        let (recording, _) = finalize(
            &session.dir,
            &work,
            session.recording,
            false,
            |tmp, recording| {
                self.publish_recording(&session.notebook, &doc, &audio, tmp, recording)
            },
        )?;
        Ok(StopResult {
            notebook: session.notebook,
            recording,
        })
    }

    /// Stops the recording and throws its audio away.
    pub fn cancel_recording(&self) -> Result<()> {
        let session = self.recorder.take(clock_ms())?;
        discard(&session.dir, &session.recording.id)
    }

    /// Writes a finished recording's metadata into its notebook and tells
    /// the apps.
    pub(crate) fn save_recording(
        &self,
        notebook: &NotebookId,
        recording: &Recording,
    ) -> Result<()> {
        let book = self.open_notebook_shared(notebook)?;
        book.lock()
            .unwrap_or_else(|e| e.into_inner())
            .put_recording(recording)?;
        if let Some(path) = self.notebook_path(notebook) {
            self.notify(ChangeKind::Document, Some(path));
        }
        Ok(())
    }

    /// Finds recordings a crash or a killed app left as `.aac.part` chunks,
    /// keeps their audio up to the last whole frame and finishes them
    /// (AUD-01, AUD-04). The apps call it at launch and tell the user
    /// about each one.
    pub fn repair_recordings(&self) -> Result<Vec<RepairedRecording>> {
        let active = self.recorder.active_id();
        let mut out = Vec::new();
        for (notebook, path, dir) in self.notebook_dirs() {
            let audio = dir.join(DIR);
            let doc = book_doc_id(&notebook);
            let sources = self
                .log()
                .vault()
                .mirror_path(&audio)
                .into_iter()
                .chain([audio.clone()]);
            for source in sources {
                for id in ids_with_chunks(&source) {
                    if active.as_deref() == Some(id.as_str()) {
                        continue;
                    }
                    let work = match self.recording_work_dir(&doc, &audio) {
                        Ok(work) => work,
                        Err(Error::Locked) => break,
                        Err(e) => return Err(e),
                    };
                    let (recording, dropped_bytes) =
                        match repair(&source, &work, &notebook, &id, |tmp, recording| {
                            self.publish_recording(&notebook, &doc, &audio, tmp, recording)
                        }) {
                            Ok(repaired) => repaired,
                            // No whole frame at all: the chunks were removed.
                            Err(Error::InvalidArgument(_)) => continue,
                            Err(e) => return Err(e),
                        };
                    out.push(RepairedRecording {
                        notebook: notebook.clone(),
                        notebook_path: path.clone(),
                        recording,
                        dropped_bytes,
                    });
                }
            }
        }
        Ok(out)
    }

    fn recording_work_dir(&self, doc: &str, audio: &Path) -> Result<PathBuf> {
        if self.log().require_document_write(doc)? == Protection::Plain {
            fs::create_dir_all(audio).at(audio)?;
            Ok(audio.to_owned())
        } else {
            let mirror = self.recording_mirror(audio)?;
            fs::create_dir_all(&mirror).at(&mirror)?;
            Ok(mirror)
        }
    }

    fn recording_mirror(&self, audio: &Path) -> Result<PathBuf> {
        self.log().vault().mirror_path(audio).ok_or(Error::Locked)
    }

    fn publish_recording(
        &self,
        notebook: &NotebookId,
        doc: &str,
        audio: &Path,
        tmp: &Path,
        recording: &Recording,
    ) -> Result<()> {
        let target = audio.join(&recording.file);
        let protection = self.log().require_document_write(doc)?;
        fs::create_dir_all(audio).at(audio)?;
        if protection == Protection::Plain && tmp.parent() == Some(audio) {
            fs::rename(tmp, &target).at(&target)?;
        } else {
            let bytes = fs::read(tmp).at(tmp)?;
            self.log().write_document_file(doc, &target, &bytes)?;
        }
        self.save_recording(notebook, recording)
    }

    /// Starts "Write along with import" (AUD-06): while it runs, new items
    /// in `notebook` are stamped with the playback position of `rec`.
    pub fn start_write_along(
        &self,
        notebook: &NotebookId,
        rec: &str,
        position_ms: u64,
    ) -> Result<()> {
        super::check_id(rec)?;
        let mut live = self.recorder.lock();
        if matches!(live.as_ref(), Some(Live::Recording(_))) {
            return Err(Error::InvalidArgument(
                "a recording is running; stop it first".into(),
            ));
        }
        *live = Some(Live::WriteAlong(WriteAlong {
            notebook: notebook.clone(),
            rec: rec.to_owned(),
            position_ms,
            since: None,
            rate: 1000,
        }));
        Ok(())
    }

    /// Tells the core where write-along playback is: the position, whether
    /// it plays and at what speed (1.0 is normal).
    pub fn update_write_along(&self, position_ms: u64, playing: bool, rate: f64) -> Result<()> {
        let now = clock_ms();
        match self.recorder.lock().as_mut() {
            Some(Live::WriteAlong(w)) => {
                w.position_ms = position_ms;
                w.since = playing.then_some(now);
                w.rate = if rate.is_finite() && rate > 0.0 {
                    (rate * 1000.0).round() as u64
                } else {
                    1000
                };
                Ok(())
            }
            _ => Err(Error::InvalidArgument("write along is not on".into())),
        }
    }

    pub fn stop_write_along(&self) {
        let mut live = self.recorder.lock();
        if matches!(live.as_ref(), Some(Live::WriteAlong(_))) {
            *live = None;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::super::adts::tests::{TONE, frame};
    use super::*;

    fn book() -> NotebookId {
        NotebookId::generate()
    }

    fn start(r: &Recorder, dir: &Path, nb: &NotebookId, now: u64) -> RecordingStart {
        r.start(
            nb.clone(),
            (dir.to_owned(), None),
            "Lecture",
            64_000,
            None,
            (now, 1_761_382_812_004),
        )
        .unwrap()
    }

    fn publish_to(dir: &Path) -> impl FnOnce(&Path, &Recording) -> Result<()> {
        move |tmp, recording| {
            let target = dir.join(&recording.file);
            fs::rename(tmp, &target).at(&target)
        }
    }

    #[test]
    fn time_leaves_out_pauses() {
        let dir = tempfile::tempdir().unwrap();
        let r = Recorder::default();
        let nb = book();
        let s = start(&r, dir.path(), &nb, 1_000);
        assert!(s.chunk_path.ends_with(format!("{}.000.aac.part", s.id)));
        assert_eq!(r.stamp(&nb, 0, 4_000).unwrap().at, 3_000);
        // A stroke that took 500 ms starts 500 ms before it ends.
        assert_eq!(r.stamp(&nb, 500, 4_000).unwrap().at, 2_500);
        // Another notebook gets nothing.
        assert!(r.stamp(&book(), 0, 4_000).is_none());
        r.pause(5_000).unwrap();
        assert!(r.stamp(&nb, 0, 6_000).is_none());
        assert_eq!(r.status(9_000).unwrap().elapsed_ms, 4_000);
        r.resume(10_000, 1_761_382_830_000).unwrap();
        assert_eq!(r.stamp(&nb, 0, 12_000).unwrap().at, 6_000);
        // A stroke begun during the pause counts from the resume.
        assert_eq!(r.stamp(&nb, 5_000, 11_000).unwrap().at, 4_000);
        let at = r.event(13_000, |at| Event::marker(at, "Exam")).unwrap();
        assert_eq!(at, 7_000);
        let session = r.take(15_000).unwrap();
        assert_eq!(
            session.recording.segments,
            vec![
                Segment {
                    wall_start: "2025-10-25T09:00:12.004Z".into(),
                    from_ms: 0,
                    to_ms: 4_000
                },
                Segment {
                    wall_start: "2025-10-25T09:00:30.000Z".into(),
                    from_ms: 4_000,
                    to_ms: 9_000
                },
            ]
        );
        assert!(r.status(15_000).is_none());
    }

    #[test]
    fn one_recording_at_a_time() {
        let dir = tempfile::tempdir().unwrap();
        let r = Recorder::default();
        let nb = book();
        start(&r, dir.path(), &nb, 0);
        assert!(
            r.start(nb, (dir.path().into(), None), "", 64_000, None, (0, 0))
                .is_err()
        );
        assert!(
            Recorder::default()
                .start(book(), (dir.path().into(), None), "", 96_000, None, (0, 0))
                .is_err()
        );
    }

    #[test]
    fn stop_joins_chunks_into_one_m4a() {
        let dir = tempfile::tempdir().unwrap();
        let r = Recorder::default();
        let nb = book();
        let s = start(&r, dir.path(), &nb, 0);
        let half = TONE.len() / 2;
        let cut = adts::parse(&TONE[..half], false).unwrap().whole;
        fs::write(&s.chunk_path, &TONE[..cut]).unwrap();
        let next = r
            .with_session(|s| {
                s.chunk += 1;
                Ok(s.chunk_path())
            })
            .unwrap();
        fs::write(&next, &TONE[cut..]).unwrap();
        let session = r.take(2_000).unwrap();
        let (rec, dropped) = finalize(
            &session.dir,
            dir.path(),
            session.recording,
            false,
            publish_to(dir.path()),
        )
        .unwrap();
        assert_eq!(dropped, 0);
        let m4a = fs::read(dir.path().join(&rec.file)).unwrap();
        assert_eq!(m4a, super::super::mp4::mux(TONE, 64_000).unwrap());
        assert_eq!(rec.sha256, crate::util::hex(&Sha256::digest(&m4a)));
        assert_eq!(
            rec.duration_ms,
            adts::parse(TONE, true).unwrap().duration_ms()
        );
        assert_eq!(rec.segments.last().unwrap().to_ms, rec.duration_ms);
        let left: Vec<_> = fs::read_dir(dir.path()).unwrap().collect();
        assert_eq!(left.len(), 1, "only the m4a is left");
    }

    #[test]
    fn repair_keeps_whole_frames_and_the_journal() {
        let dir = tempfile::tempdir().unwrap();
        let r = Recorder::default();
        let nb = book();
        let s = start(&r, dir.path(), &nb, 0);
        r.event(1_000, |at| Event::marker(at, "Start")).unwrap();
        let mut bytes = [frame(100), frame(100), frame(100)].concat();
        bytes.extend_from_slice(&frame(100)[..50]);
        fs::write(&s.chunk_path, &bytes).unwrap();
        // The app is killed: the session is gone, the files stay.
        drop(r);
        assert_eq!(ids_with_chunks(dir.path()), vec![s.id.clone()]);
        let (rec, dropped) =
            repair(dir.path(), dir.path(), &nb, &s.id, publish_to(dir.path())).unwrap();
        assert_eq!(dropped, 50);
        assert_eq!(rec.title, "Lecture");
        assert_eq!(rec.duration_ms, 3 * 1024 * 1000 / 48_000);
        assert_eq!(rec.events[0].detail(), "Start");
        assert_eq!(rec.events.last().unwrap().kind, "interrupted");
        assert_eq!(rec.segments.len(), 1);
        assert_eq!(rec.segments[0].to_ms, rec.duration_ms);
        let info =
            super::super::mp4::probe(&fs::read(dir.path().join(&rec.file)).unwrap()).unwrap();
        assert_eq!(info.duration_ms, rec.duration_ms);
        assert!(ids_with_chunks(dir.path()).is_empty());
        assert!(!journal_path(dir.path(), &s.id).exists());
    }

    #[test]
    fn repair_without_a_journal_and_without_audio() {
        let dir = tempfile::tempdir().unwrap();
        let nb = book();
        let id = super::super::new_id();
        fs::write(chunk_path(dir.path(), &id, 0), frame(40)).unwrap();
        fs::write(dir.path().join(format!("{id}.aac.part")), frame(40)).unwrap();
        let (rec, _) = repair(dir.path(), dir.path(), &nb, &id, publish_to(dir.path())).unwrap();
        assert_eq!(rec.duration_ms, 2 * 1024 * 1000 / 48_000);
        assert!(rec.bitrate > 0);
        let empty = super::super::new_id();
        fs::write(chunk_path(dir.path(), &empty, 0), b"\xFF\xF1").unwrap();
        assert!(matches!(
            repair(dir.path(), dir.path(), &nb, &empty, publish_to(dir.path())),
            Err(Error::InvalidArgument(_))
        ));
        assert!(ids_with_chunks(dir.path()).is_empty());
    }

    #[test]
    fn stop_refuses_a_chunk_that_is_not_adts() {
        let dir = tempfile::tempdir().unwrap();
        let r = Recorder::default();
        let nb = book();
        let s = start(&r, dir.path(), &nb, 0);
        fs::write(
            &s.chunk_path,
            [frame(10), b"RIFF....WAVE".to_vec()].concat(),
        )
        .unwrap();
        let session = r.take(1).unwrap();
        assert!(
            finalize(
                &session.dir,
                dir.path(),
                session.recording,
                false,
                publish_to(dir.path())
            )
            .is_err()
        );
    }

    #[test]
    fn write_along_follows_the_playback_position() {
        let r = Recorder::default();
        let nb = book();
        *r.lock() = Some(Live::WriteAlong(WriteAlong {
            notebook: nb.clone(),
            rec: super::super::new_id(),
            position_ms: 60_000,
            since: Some(1_000),
            rate: 1500,
        }));
        assert_eq!(r.stamp(&nb, 0, 3_000).unwrap().at, 63_000);
        assert_eq!(r.stamp(&nb, 1_000, 3_000).unwrap().at, 61_500);
        assert!(r.active_id().is_none());
    }
}
