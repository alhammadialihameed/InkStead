// SPDX-License-Identifier: GPL-3.0-or-later

//! The transcription queue (AUD-08, AUD-10): jobs that survive the app
//! being closed and go on from the last finished piece, with progress,
//! pausing for heat or battery, and the work itself.
//!
//! The app decodes the recording to 16 kHz mono 16-bit PCM (the platform
//! decoders read AAC best) into the file [`Library::speech_job_input`]
//! names, then calls [`Library::run_speech_job`] off the main thread. The
//! core finds the speech, hands it to the engine piece by piece, drops
//! repetition loops, writes the transcript after every piece and, when
//! asked, labels the speakers.

use std::fs;
use std::io::{ErrorKind, Read, Seek, SeekFrom};
use std::path::{Path, PathBuf};
use std::sync::atomic::Ordering;

use serde::{Deserialize, Serialize};

use super::engine::{SpeakerDiarizer, SpeechEngine, SpeechRequest, hallucination};
use super::sidecar::{self, Filtered, Stored};
use super::transcript::{Cue, Meta, Transcript, spread_words, words_from_pieces};
use super::vad::{self, RATE, Vad, VadSettings};
use crate::error::{Error, IoContext, Result};
use crate::library::{ChangeKind, Library};
use crate::paths;
use crate::util::{now_ms, write_atomic};

const JOBS_FILE: &str = "speech-jobs.json";
const JOBS_FORMAT: &str = "inkstead-speech-jobs/1";

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum JobState {
    Queued,
    /// The model is not downloaded yet.
    WaitingModel,
    Running,
    /// Paused for heat, battery or by the user; goes on from `doneMs`.
    Paused,
    Done,
    /// Finished, and nothing was said.
    NoSpeech,
    Failed,
}

fn auto() -> String {
    "auto".to_owned()
}

fn yes() -> bool {
    true
}

/// What a job is asked to do.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct JobOptions {
    /// `auto`, or a Whisper language code for the whole recording.
    #[serde(default = "auto")]
    pub lang: String,
    /// Model id; empty for the default.
    #[serde(default)]
    pub model: String,
    #[serde(default)]
    pub translate: bool,
    /// "Use vocabulary from the note".
    #[serde(default = "yes")]
    pub vocabulary: bool,
    /// "Identify speakers" (AUD-10).
    #[serde(default)]
    pub speakers: bool,
    /// Number of speakers, 0 for automatic.
    #[serde(default)]
    pub speaker_count: u32,
    /// CPU threads, 0 for automatic.
    #[serde(default)]
    pub threads: u32,
    /// Only label the speakers of the transcript there is.
    #[serde(default)]
    pub speakers_only: bool,
    /// Transcribe even when a transcript is there ("Transcribe again").
    #[serde(default)]
    pub again: bool,
}

impl Default for JobOptions {
    fn default() -> Self {
        JobOptions {
            lang: auto(),
            model: String::new(),
            translate: false,
            vocabulary: true,
            speakers: false,
            speaker_count: 0,
            threads: 0,
            speakers_only: false,
            again: false,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Job {
    /// `j_<ULID>`.
    pub id: String,
    /// Library path of the recording.
    pub audio: String,
    pub state: JobState,
    pub options: JobOptions,
    /// Audio done so far.
    #[serde(default)]
    pub done_ms: u64,
    /// Length of the recording, once known.
    #[serde(default)]
    pub duration_ms: u64,
    /// Why it failed, in English.
    #[serde(default)]
    pub message: String,
    pub created_ms: i64,
    /// Started by the user: goes before background jobs.
    #[serde(default)]
    pub user: bool,
}

impl Job {
    /// The model this job uses.
    pub fn model(&self) -> &str {
        if self.options.model.is_empty() {
            super::models::DEFAULT_MODEL
        } else {
            &self.options.model
        }
    }

    pub fn is_open(&self) -> bool {
        matches!(
            self.state,
            JobState::Queued | JobState::WaitingModel | JobState::Running | JobState::Paused
        )
    }
}

#[derive(Serialize, Deserialize)]
struct JobsFile {
    format: String,
    jobs: Vec<Job>,
}

/// Where the app writes the decoded audio for a job.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct JobInput {
    /// The recording to decode.
    pub audio_file: PathBuf,
    /// Write 16 kHz mono signed 16-bit little-endian PCM here, no header.
    pub pcm_file: PathBuf,
    /// Audio before this is done already; decoding it all is fine.
    pub from_ms: u64,
}

/// Samples of 16-bit PCM in `from_ms..to_ms`, as -1 to 1.
fn read_pcm(path: &Path, from_ms: u64, to_ms: u64) -> Result<Vec<f32>> {
    let mut f = fs::File::open(path).at(path)?;
    let size = f.metadata().at(path)?.len();
    let per_ms = u64::from(RATE) / 1000;
    let start = from_ms.saturating_mul(per_ms * 2).min(size);
    let len = to_ms
        .saturating_sub(from_ms)
        .saturating_mul(per_ms * 2)
        .min(size - start);
    f.seek(SeekFrom::Start(start)).at(path)?;
    let mut bytes = Vec::with_capacity(len as usize);
    f.take(len).read_to_end(&mut bytes).at(path)?;
    Ok(bytes
        .chunks_exact(2)
        .map(|b| f32::from(i16::from_le_bytes([b[0], b[1]])) / 32768.0)
        .collect())
}

/// The speech in a PCM file and its length, read in blocks.
fn scan_pcm(path: &Path) -> Result<(Vec<vad::Region>, u64)> {
    let mut f = fs::File::open(path).at(path)?;
    let mut vad = Vad::new(VadSettings::default());
    let mut buf = vec![0u8; 1 << 20];
    let mut samples: Vec<i16> = Vec::with_capacity(buf.len() / 2);
    let mut carry: Option<u8> = None;
    let mut total: u64 = 0;
    loop {
        let n = f.read(&mut buf).at(path)?;
        if n == 0 {
            break;
        }
        samples.clear();
        let mut bytes = &buf[..n];
        if let Some(lo) = carry.take() {
            samples.push(i16::from_le_bytes([lo, bytes[0]]));
            bytes = &bytes[1..];
        }
        let mut it = bytes.chunks_exact(2);
        for b in &mut it {
            samples.push(i16::from_le_bytes([b[0], b[1]]));
        }
        carry = it.remainder().first().copied();
        total += samples.len() as u64;
        vad.push(&samples);
    }
    Ok((vad.finish(), total * 1000 / u64::from(RATE)))
}

/// Threads for "automatic": the cores minus one, 1 to 8.
fn auto_threads() -> u32 {
    let n = std::thread::available_parallelism().map_or(2, |n| n.get());
    n.saturating_sub(1).clamp(1, 8) as u32
}

impl Library {
    fn jobs_path(&self) -> Option<PathBuf> {
        self.data_dir().map(|d| d.join(JOBS_FILE))
    }

    /// Runs `f` on the job list and saves it when `f` says so.
    fn with_jobs<T>(&self, f: impl FnOnce(&mut Vec<Job>) -> (T, bool)) -> T {
        let mut slot = self.speech.jobs.lock().unwrap_or_else(|e| e.into_inner());
        if slot.is_none() {
            let loaded = self
                .jobs_path()
                .and_then(|p| fs::read(p).ok())
                .and_then(|b| serde_json::from_slice::<JobsFile>(&b).ok())
                .filter(|f| f.format == JOBS_FORMAT)
                .map(|f| f.jobs)
                .unwrap_or_default();
            *slot = Some(loaded);
        }
        let jobs = slot.get_or_insert_with(Vec::new);
        let (out, save) = f(jobs);
        if save && let Some(path) = self.jobs_path() {
            let file = JobsFile {
                format: JOBS_FORMAT.to_owned(),
                jobs: jobs.clone(),
            };
            if let Some(dir) = path.parent() {
                let _ = fs::create_dir_all(dir);
            }
            if let Ok(bytes) = serde_json::to_vec_pretty(&file) {
                let _ = write_atomic(&path, &bytes);
            }
        }
        out
    }

    fn update_job(&self, job: &Job) {
        self.with_jobs(|jobs| {
            if let Some(j) = jobs.iter_mut().find(|j| j.id == job.id) {
                *j = job.clone();
            }
            ((), true)
        });
    }

    /// The absolute path of a library item.
    pub(crate) fn abs_path(&self, rel: &str) -> PathBuf {
        paths::fs_path(self.root(), rel)
    }

    /// Queues transcription of the recording at library path `audio`
    /// (AUD-08 step 1). An open job for the same recording takes the new
    /// options. A recording with a finished transcript is left alone unless
    /// `options.again` is set. `user` puts it before background jobs.
    pub fn queue_transcription(&self, audio: &str, options: JobOptions, user: bool) -> Result<Job> {
        let audio = paths::normalize(audio)?;
        let abs = self.abs_path(&audio);
        if !abs.is_file() {
            return Err(Error::NotFound(format!("recording {audio}")));
        }
        let existing = sidecar::read(&abs).ok().flatten();
        if options.speakers_only && existing.is_none() {
            return Err(Error::InvalidArgument(
                "the recording has no transcript to label".into(),
            ));
        }
        let finished = existing
            .as_ref()
            .is_some_and(|s| s.complete && !options.again && !options.speakers_only);
        let running = self
            .speech
            .running
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        let job = self.with_jobs(|jobs| {
            if let Some(j) = jobs.iter_mut().find(|j| j.audio == audio && j.is_open()) {
                if running.as_deref() == Some(j.id.as_str()) {
                    return (
                        Err(Error::InvalidArgument(format!(
                            "{audio} is being transcribed"
                        ))),
                        false,
                    );
                }
                j.options = options.clone();
                j.user |= user;
                j.state = JobState::Queued;
                j.message.clear();
                if options.again || options.speakers_only {
                    j.done_ms = 0;
                }
                return (Ok(j.clone()), true);
            }
            jobs.retain(|j| j.audio != audio);
            let job = Job {
                id: format!("j_{}", ulid::Ulid::generate()),
                audio: audio.clone(),
                state: if finished {
                    JobState::Done
                } else {
                    JobState::Queued
                },
                options: options.clone(),
                done_ms: if finished {
                    existing.as_ref().map_or(0, |s| s.duration_ms)
                } else {
                    0
                },
                duration_ms: existing.as_ref().map_or(0, |s| s.duration_ms),
                message: String::new(),
                created_ms: now_ms(),
                user,
            };
            jobs.push(job.clone());
            (Ok(job), true)
        })?;
        let job = self.refresh_job(job);
        self.notify(ChangeKind::Document, Some(audio));
        Ok(job)
    }

    /// Queued jobs whose model is missing wait for it; once it is there
    /// they are queued again.
    fn refresh_job(&self, mut job: Job) -> Job {
        let wanted = match job.state {
            JobState::Queued | JobState::WaitingModel if !job.options.speakers_only => {
                if job.model() == super::models::SYSTEM_MODEL
                    || self.speech_model_file(job.model()).is_some()
                {
                    JobState::Queued
                } else {
                    JobState::WaitingModel
                }
            }
            s => s,
        };
        if wanted != job.state {
            job.state = wanted;
            self.update_job(&job);
        }
        job
    }

    /// Every job, oldest first, with waiting jobs brought up to date.
    pub fn speech_jobs(&self) -> Vec<Job> {
        let jobs = self.with_jobs(|jobs| (jobs.clone(), false));
        jobs.into_iter().map(|j| self.refresh_job(j)).collect()
    }

    /// The job of a recording, the newest one.
    pub fn speech_job_for(&self, audio: &str) -> Option<Job> {
        let audio = paths::normalize(audio).ok()?;
        self.speech_jobs()
            .into_iter()
            .rev()
            .find(|j| j.audio == audio)
    }

    /// The job to run next: one the user started before background jobs,
    /// then the oldest. `None` while jobs are paused or none can run.
    pub fn next_speech_job(&self) -> Option<Job> {
        if self.speech.paused.load(Ordering::SeqCst) {
            return None;
        }
        let running = self
            .speech
            .running
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        let mut open: Vec<Job> = self
            .speech_jobs()
            .into_iter()
            .filter(|j| match j.state {
                JobState::Queued => true,
                // Left running by an app that was closed.
                JobState::Running => running.as_deref() != Some(j.id.as_str()),
                _ => false,
            })
            .collect();
        open.sort_by_key(|j| (!j.user, j.created_ms));
        open.into_iter().next()
    }

    /// Where the app puts the decoded audio of job `id`.
    pub fn speech_job_input(&self, id: &str) -> Result<JobInput> {
        let job = self
            .speech_jobs()
            .into_iter()
            .find(|j| j.id == id)
            .ok_or_else(|| Error::NotFound(format!("speech job {id}")))?;
        let dir = match self.data_dir() {
            Some(d) => d.join("speech"),
            None => std::env::temp_dir(),
        };
        fs::create_dir_all(&dir).at(&dir)?;
        Ok(JobInput {
            audio_file: self.abs_path(&job.audio),
            pcm_file: dir.join(format!("{id}.pcm")),
            from_ms: job.done_ms,
        })
    }

    /// Pauses all transcription (heat, low battery, or by the user). A
    /// running job stops after its current piece.
    pub fn pause_speech_jobs(&self) {
        self.speech.paused.store(true, Ordering::SeqCst);
    }

    /// Lets paused jobs go on.
    pub fn resume_speech_jobs(&self) {
        self.speech.paused.store(false, Ordering::SeqCst);
        let changed: Vec<String> = self.with_jobs(|jobs| {
            let mut out = Vec::new();
            for j in jobs.iter_mut().filter(|j| j.state == JobState::Paused) {
                j.state = JobState::Queued;
                out.push(j.audio.clone());
            }
            let save = !out.is_empty();
            (out, save)
        });
        for audio in changed {
            self.notify(ChangeKind::Document, Some(audio));
        }
    }

    pub fn speech_jobs_paused(&self) -> bool {
        self.speech.paused.load(Ordering::SeqCst)
    }

    /// Removes a job. A running one stops after its current piece; what
    /// it wrote so far stays.
    pub fn cancel_speech_job(&self, id: &str) {
        self.speech
            .cancelled
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .insert(id.to_owned());
        let audio = self.with_jobs(|jobs| {
            let audio = jobs.iter().find(|j| j.id == id).map(|j| j.audio.clone());
            jobs.retain(|j| j.id != id);
            (audio, true)
        });
        if let Some(audio) = audio {
            self.notify(ChangeKind::Document, Some(audio));
        }
    }

    fn cancelled(&self, id: &str) -> bool {
        self.speech
            .cancelled
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .contains(id)
    }

    /// Words from the note to help the model (AUD-08 step 4): the
    /// notebook's or conversation's title and terms from its recognized
    /// handwriting.
    pub(crate) fn speech_vocabulary(&self, audio: &str) -> String {
        let mut terms: Vec<String> = Vec::new();
        let folder = paths::parent(paths::parent(audio));
        let folder_name = paths::name(folder);
        if let Some(title) = folder_name.strip_suffix(".ink") {
            terms.push(title.to_owned());
            let dir = self.abs_path(folder);
            if let Ok(entries) = fs::read_dir(&dir) {
                for e in entries.filter_map(|e| e.ok()) {
                    let name = e.file_name().to_string_lossy().into_owned();
                    if !name.ends_with(crate::recognize::files::TEXT_SUFFIX) {
                        continue;
                    }
                    if let Ok(Some(t)) = crate::recognize::files::read_text(&e.path()) {
                        for w in t.words {
                            let word = w.text.trim_matches(|c: char| !c.is_alphanumeric());
                            let notable = word.chars().count() >= 4
                                && word
                                    .chars()
                                    .next()
                                    .is_some_and(|c| c.is_uppercase() || c.is_ascii_digit());
                            if notable && !terms.iter().any(|t| t == word) {
                                terms.push(word.to_owned());
                            }
                        }
                    }
                }
            }
        } else if let Some(title) = self.voice_conversation_of(audio) {
            terms.push(title);
        }
        let mut out = String::new();
        for t in terms {
            if out.len() + t.len() > 600 {
                break;
            }
            if !out.is_empty() {
                out.push_str(", ");
            }
            out.push_str(&t);
        }
        out
    }

    /// Runs job `id` (blocking; off the main thread). `engine` is an
    /// engine the app supplies; without it the core's own whisper.cpp is
    /// used when this build has it. `diarizer` labels speakers when the job
    /// asks for it. Returns the job as it ended: done, paused, waiting for
    /// its model or failed (with a message). Errors are for jobs that do
    /// not exist or audio that was not decoded.
    pub fn run_speech_job(
        &self,
        id: &str,
        engine: Option<&dyn SpeechEngine>,
        diarizer: Option<&dyn SpeakerDiarizer>,
    ) -> Result<Job> {
        let mut job = self
            .speech_jobs()
            .into_iter()
            .find(|j| j.id == id)
            .ok_or_else(|| Error::NotFound(format!("speech job {id}")))?;
        if !job.is_open() {
            return Ok(job);
        }
        if self.speech_jobs_paused() {
            job.state = JobState::Paused;
            self.update_job(&job);
            return Ok(job);
        }
        {
            let mut running = self
                .speech
                .running
                .lock()
                .unwrap_or_else(|e| e.into_inner());
            if running.is_some() {
                return Err(Error::InvalidArgument(
                    "another transcription is running".into(),
                ));
            }
            *running = Some(job.id.clone());
        }
        let result = self.run_job_inner(&mut job, engine, diarizer);
        *self
            .speech
            .running
            .lock()
            .unwrap_or_else(|e| e.into_inner()) = None;
        self.speech
            .cancelled
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .remove(id);
        match result {
            Ok(()) => {}
            Err(Error::InvalidArgument(m)) if m.starts_with("decode") => {
                job.state = JobState::Queued;
                self.update_job(&job);
                return Err(Error::InvalidArgument(m));
            }
            Err(e) => {
                job.state = JobState::Failed;
                job.message = e.to_string();
            }
        }
        // A cancelled job is gone from the list and stays gone.
        if self.speech_jobs().iter().any(|j| j.id == job.id) {
            self.update_job(&job);
        }
        self.notify(ChangeKind::Document, Some(job.audio.clone()));
        Ok(job)
    }

    fn run_job_inner(
        &self,
        job: &mut Job,
        engine: Option<&dyn SpeechEngine>,
        diarizer: Option<&dyn SpeakerDiarizer>,
    ) -> Result<()> {
        let input = self.speech_job_input(&job.id)?;
        let audio_abs = input.audio_file.clone();
        let pcm = input.pcm_file.clone();
        if !pcm.is_file() {
            return Err(Error::InvalidArgument(
                "decode the audio to the job's PCM file first".into(),
            ));
        }
        // Without a diarizer from the app, the core's own one when a
        // speaker model is installed.
        let built_in_diarizer =
            if diarizer.is_none() && (job.options.speakers || job.options.speakers_only) {
                self.built_in_diarizer()?
            } else {
                None
            };
        let diarizer = diarizer.or(built_in_diarizer
            .as_ref()
            .map(|d| d as &dyn SpeakerDiarizer));
        if job.options.speakers_only {
            let mut stored = sidecar::read(&audio_abs)?
                .ok_or_else(|| Error::NotFound(format!("transcript of {}", job.audio)))?;
            let d = diarizer.ok_or_else(|| {
                Error::NotFound("speaker recognition needs the speaker model".into())
            })?;
            let samples = read_pcm(&pcm, 0, u64::MAX)?;
            let turns = d
                .diarize(&samples, job.options.speaker_count)
                .map_err(|e| Error::InvalidArgument(format!("speaker recognition: {e}")))?;
            stored.transcript.apply_turns(&turns);
            sidecar::write(&audio_abs, &stored)?;
            self.transcript_changed(&job.audio, &stored)?;
            let _ = fs::remove_file(&pcm);
            job.state = JobState::Done;
            return Ok(());
        }
        let system = job.model() == super::models::SYSTEM_MODEL;
        if system && engine.is_none() {
            job.state = JobState::Failed;
            job.message = "the system speech recognizer runs only in the app".into();
            return Ok(());
        }
        let model_path = if system {
            PathBuf::new()
        } else {
            let Some(path) = self.speech_model_file(job.model()) else {
                job.state = JobState::WaitingModel;
                return Ok(());
            };
            path
        };
        let built_in = if engine.is_none() {
            self.built_in_speech_engine(&model_path)
        } else {
            None
        };
        let engine: &dyn SpeechEngine = match (engine, built_in.as_deref()) {
            (Some(e), _) => e,
            (None, Some(e)) => e,
            (None, None) => {
                job.state = JobState::Failed;
                job.message = "on-device transcription is not part of this build".into();
                return Ok(());
            }
        };
        job.state = JobState::Running;
        self.update_job(job);
        let (regions, duration) = scan_pcm(&pcm)?;
        job.duration_ms = duration;
        let mut stored = match sidecar::read(&audio_abs)? {
            Some(s) if job.done_ms > 0 && !s.complete => s,
            _ => {
                job.done_ms = 0;
                Stored {
                    transcript: Transcript {
                        meta: Meta {
                            engine: "local".into(),
                            model: job.model().to_owned(),
                            lang: job.options.lang.clone(),
                            created: crate::util::rfc3339_utc(now_ms()),
                        },
                        ..Transcript::default()
                    },
                    duration_ms: duration,
                    ..Stored::default()
                }
            }
        };
        stored.duration_ms = duration;
        // Cues after the point we go on from belong to the unfinished
        // piece and are made again.
        let done = job.done_ms;
        stored.transcript.cues.retain(|c| c.end_ms <= done);
        let prompt = if job.options.vocabulary {
            self.speech_vocabulary(&job.audio)
        } else {
            String::new()
        };
        let threads = if job.options.threads == 0 {
            auto_threads()
        } else {
            job.options.threads.clamp(1, 8)
        };
        let lang = (job.options.lang != "auto" && !job.options.lang.is_empty())
            .then(|| job.options.lang.clone());
        let pieces = vad::remaining(&vad::pieces(&regions, vad::MAX_PIECE_MS), done);
        for piece in pieces {
            if self.speech_jobs_paused() || self.cancelled(&job.id) {
                job.state = JobState::Paused;
                return Ok(());
            }
            let samples = read_pcm(&pcm, piece.from_ms, piece.to_ms)?;
            let request = SpeechRequest {
                lang: lang.as_deref(),
                prompt: &prompt,
                translate: job.options.translate,
                threads,
                model_path: &model_path,
            };
            let segments = engine
                .transcribe(&samples, &request)
                .map_err(|e| Error::InvalidArgument(format!("transcription: {e}")))?;
            for seg in segments {
                let from = piece.from_ms + seg.from_ms;
                let to = (piece.from_ms + seg.to_ms).min(piece.to_ms.max(from));
                let mut cue = if seg.approximate {
                    let text: Vec<&str> = seg.pieces.iter().map(|p| p.text.trim()).collect();
                    spread_words(&text.join(" "), from, to)
                } else {
                    let mut words = words_from_pieces(&seg.pieces);
                    for w in &mut words {
                        w.at_ms = (w.at_ms + piece.from_ms).clamp(from, to);
                    }
                    Cue {
                        start_ms: from,
                        end_ms: to,
                        speaker: None,
                        lang: None,
                        approximate: false,
                        words,
                    }
                };
                if !seg.lang.is_empty() {
                    cue.lang = Some(seg.lang.clone());
                }
                let text = cue.text();
                if text.trim().is_empty() {
                    continue;
                }
                if let Some(reason) = hallucination(&text, &seg) {
                    stored.filtered.push(Filtered {
                        from_ms: from,
                        to_ms: to,
                        text,
                        reason: reason.to_owned(),
                    });
                    continue;
                }
                stored.transcript.cues.push(cue);
            }
            stored.done_ms = piece.to_ms;
            job.done_ms = piece.to_ms;
            sidecar::write(&audio_abs, &stored)?;
            self.update_job(job);
            self.notify(ChangeKind::Document, Some(job.audio.clone()));
        }
        stored.done_ms = duration;
        stored.complete = true;
        job.done_ms = duration;
        if job.options.speakers && !stored.transcript.cues.is_empty() {
            match diarizer {
                Some(d) => {
                    let samples = read_pcm(&pcm, 0, u64::MAX)?;
                    match d.diarize(&samples, job.options.speaker_count) {
                        Ok(turns) => stored.transcript.apply_turns(&turns),
                        Err(e) => job.message = format!("speaker recognition: {e}"),
                    }
                }
                // No model: the transcript is kept without labels.
                None => job.message = "speaker labels need the speaker model".into(),
            }
        }
        sidecar::write(&audio_abs, &stored)?;
        self.touch_speech_model(job.model());
        self.transcript_changed(&job.audio, &stored)?;
        match fs::remove_file(&pcm) {
            Ok(()) => {}
            Err(e) if e.kind() == ErrorKind::NotFound => {}
            Err(e) => return Err(e).at(&pcm),
        }
        job.state = if stored.transcript.cues.is_empty() {
            JobState::NoSpeech
        } else {
            JobState::Done
        };
        Ok(())
    }

    /// The core's own engine for `model`, when this build has one.
    fn built_in_speech_engine(&self, model: &Path) -> Option<std::sync::Arc<dyn SpeechEngine>> {
        #[cfg(feature = "whisper")]
        {
            super::whisper::shared(&self.speech, model)
        }
        #[cfg(not(feature = "whisper"))]
        {
            let _ = model;
            None
        }
    }
}

/// Whether this core has whisper.cpp built in.
pub fn built_in_engine() -> bool {
    cfg!(feature = "whisper")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_pcm_ranges() {
        let dir = tempfile::tempdir().unwrap();
        let p = dir.path().join("a.pcm");
        let samples: Vec<i16> = (0..32_000).map(|i| (i % 100) as i16 * 100).collect();
        let bytes: Vec<u8> = samples.iter().flat_map(|s| s.to_le_bytes()).collect();
        fs::write(&p, bytes).unwrap();
        let part = read_pcm(&p, 1000, 1001).unwrap();
        assert_eq!(part.len(), 16);
        assert_eq!(part[0], 0.0);
        assert_eq!(part[1], 100.0 / 32768.0);
        let (regions, ms) = scan_pcm(&p).unwrap();
        assert_eq!(ms, 2000);
        assert_eq!(regions.len(), 1);
        assert_eq!(read_pcm(&p, 1500, 9000).unwrap().len(), 8000);
    }
}
