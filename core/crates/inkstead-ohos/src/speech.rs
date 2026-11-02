// SPDX-License-Identifier: GPL-3.0-or-later

//! Speech (M5, AUD-07 to AUD-11), the same API as the UniFFI bindings.
//! ArkTS cannot answer a core thread synchronously, so the speech engine is
//! the core's own whisper.cpp (the `whisper` feature) and there is no
//! engine callback: `runSpeechJob`, `downloadSpeechModel` and
//! `refreshSpeechManifest` return Promises and run on a worker thread.
//! Milliseconds are JS numbers.

use std::path::Path;
use std::sync::Arc;

use inkstead_core as core;
use inkstead_core::speech::{self, models, voice};
use napi_derive_ohos::napi;
use napi_ohos::bindgen_prelude::{AsyncTask, Buffer};
use napi_ohos::{Env, Error, Result, Task};

use crate::ink::InkPage;
use crate::{InkLibrary, Js, to_js_error};

fn ms(v: i64) -> u64 {
    v.max(0) as u64
}

fn js(v: u64) -> i64 {
    v.min(i64::MAX as u64) as i64
}

#[napi(object)]
pub struct VoiceConversation {
    pub path: String,
    pub title: String,
    pub messages: u32,
    pub last_ms: i64,
}

impl From<voice::Conversation> for VoiceConversation {
    fn from(c: voice::Conversation) -> Self {
        VoiceConversation {
            path: c.path,
            title: c.title,
            messages: c.messages,
            last_ms: c.last_ms,
        }
    }
}

/// `voice`, `text` or `photo`.
#[napi(string_enum = "lowercase")]
pub enum VoiceMessageKind {
    Voice,
    Text,
    Photo,
}

/// `notstarted`, `queued`, `running`, `waitingmodel`, `paused`,
/// `nospeech`, `done` or `failed`.
#[napi(string_enum = "lowercase")]
pub enum TranscriptState {
    NotStarted,
    Queued,
    Running,
    WaitingModel,
    Paused,
    NoSpeech,
    Done,
    Failed,
}

impl From<voice::TranscriptState> for TranscriptState {
    fn from(s: voice::TranscriptState) -> Self {
        match s {
            voice::TranscriptState::None => TranscriptState::NotStarted,
            voice::TranscriptState::Queued => TranscriptState::Queued,
            voice::TranscriptState::Running => TranscriptState::Running,
            voice::TranscriptState::WaitingModel => TranscriptState::WaitingModel,
            voice::TranscriptState::Paused => TranscriptState::Paused,
            voice::TranscriptState::NoSpeech => TranscriptState::NoSpeech,
            voice::TranscriptState::Done => TranscriptState::Done,
            voice::TranscriptState::Failed => TranscriptState::Failed,
        }
    }
}

#[napi(object)]
pub struct VoiceMessage {
    pub id: String,
    pub kind: VoiceMessageKind,
    pub at_ms: i64,
    pub heading: String,
    pub audio_path: Option<String>,
    pub photo_path: Option<String>,
    pub duration_ms: i64,
    pub lang: String,
    pub model: String,
    pub text: String,
    pub transcript: TranscriptState,
    pub done_ms: i64,
    pub message: String,
}

impl From<voice::VoiceMessage> for VoiceMessage {
    fn from(m: voice::VoiceMessage) -> Self {
        VoiceMessage {
            id: m.id,
            kind: match m.kind {
                voice::VoiceKind::Voice => VoiceMessageKind::Voice,
                voice::VoiceKind::Text => VoiceMessageKind::Text,
                voice::VoiceKind::Photo => VoiceMessageKind::Photo,
            },
            at_ms: m.at_ms,
            heading: m.heading,
            audio_path: m.audio,
            photo_path: m.photo,
            duration_ms: js(m.duration_ms),
            lang: m.lang,
            model: m.model,
            text: m.text,
            transcript: m.transcript.into(),
            done_ms: js(m.done_ms),
            message: m.message,
        }
    }
}

#[napi(object)]
pub struct VoiceNoteStart {
    pub id: String,
    pub chunk_path: String,
}

#[napi(object)]
pub struct TranscriptWord {
    pub text: String,
    pub at_ms: i64,
    pub conf: f64,
    pub low_confidence: bool,
}

#[napi(object)]
pub struct TranscriptCue {
    pub index: u32,
    pub start_ms: i64,
    pub end_ms: i64,
    pub speaker: Option<String>,
    pub speaker_name: Option<String>,
    pub lang: Option<String>,
    pub approximate: bool,
    pub new_paragraph: bool,
    pub words: Vec<TranscriptWord>,
}

#[napi(object)]
pub struct TranscriptSpeaker {
    pub key: String,
    pub name: String,
}

#[napi(object)]
pub struct TranscriptInfo {
    pub audio_path: String,
    pub engine: String,
    pub model: String,
    pub lang: String,
    pub created: String,
    pub complete: bool,
    pub done_ms: i64,
    pub duration_ms: i64,
    pub cues: Vec<TranscriptCue>,
    pub speakers: Vec<TranscriptSpeaker>,
    pub filtered: u32,
}

fn transcript_info(audio: &str, s: speech::Stored, pause_ms: u64) -> TranscriptInfo {
    let t = &s.transcript;
    TranscriptInfo {
        audio_path: audio.to_owned(),
        engine: t.meta.engine.clone(),
        model: t.meta.model.clone(),
        lang: t.meta.lang.clone(),
        created: t.meta.created.clone(),
        complete: s.complete,
        done_ms: js(s.done_ms),
        duration_ms: js(s.duration_ms),
        cues: t
            .cues
            .iter()
            .enumerate()
            .map(|(i, c)| TranscriptCue {
                index: i as u32,
                start_ms: js(c.start_ms),
                end_ms: js(c.end_ms),
                speaker: c.speaker.clone(),
                speaker_name: c.speaker.as_deref().map(|k| t.speaker_name(k)),
                lang: c.lang.clone(),
                approximate: c.approximate,
                new_paragraph: t.starts_paragraph(i, pause_ms),
                words: c
                    .words
                    .iter()
                    .map(|w| TranscriptWord {
                        text: w.text.clone(),
                        at_ms: js(w.at_ms),
                        conf: f64::from(w.conf),
                        low_confidence: w.conf < 0.5,
                    })
                    .collect(),
            })
            .collect(),
        speakers: t
            .speaker_keys()
            .into_iter()
            .map(|k| TranscriptSpeaker {
                name: t.speaker_name(&k),
                key: k,
            })
            .collect(),
        filtered: s.filtered.len() as u32,
    }
}

#[napi(object)]
pub struct TranscriptMatch {
    pub cue: u32,
    pub word: u32,
    pub len: u32,
    pub at_ms: i64,
}

/// `markdown`, `text`, `webvtt` or `srt`.
#[napi(string_enum = "lowercase")]
pub enum TranscriptFormat {
    Markdown,
    Text,
    WebVtt,
    Srt,
}

/// `queued`, `waitingmodel`, `running`, `paused`, `done`, `nospeech` or
/// `failed`.
#[napi(string_enum = "lowercase")]
pub enum SpeechJobState {
    Queued,
    WaitingModel,
    Running,
    Paused,
    Done,
    NoSpeech,
    Failed,
}

#[napi(object)]
#[derive(Clone)]
pub struct SpeechJobOptions {
    pub lang: String,
    pub model: String,
    pub translate: bool,
    pub vocabulary: bool,
    pub speakers: bool,
    pub speaker_count: u32,
    pub threads: u32,
    pub speakers_only: bool,
    pub again: bool,
}

impl From<SpeechJobOptions> for speech::JobOptions {
    fn from(o: SpeechJobOptions) -> Self {
        speech::JobOptions {
            lang: if o.lang.trim().is_empty() {
                "auto".into()
            } else {
                o.lang
            },
            model: o.model,
            translate: o.translate,
            vocabulary: o.vocabulary,
            speakers: o.speakers,
            speaker_count: o.speaker_count,
            threads: o.threads,
            speakers_only: o.speakers_only,
            again: o.again,
        }
    }
}

#[napi(object)]
pub struct SpeechJob {
    pub id: String,
    pub audio_path: String,
    pub state: SpeechJobState,
    pub done_ms: i64,
    pub duration_ms: i64,
    pub message: String,
    pub user: bool,
    pub options: SpeechJobOptions,
}

impl From<speech::Job> for SpeechJob {
    fn from(j: speech::Job) -> Self {
        let o = j.options;
        SpeechJob {
            id: j.id,
            audio_path: j.audio,
            state: match j.state {
                speech::JobState::Queued => SpeechJobState::Queued,
                speech::JobState::WaitingModel => SpeechJobState::WaitingModel,
                speech::JobState::Running => SpeechJobState::Running,
                speech::JobState::Paused => SpeechJobState::Paused,
                speech::JobState::Done => SpeechJobState::Done,
                speech::JobState::NoSpeech => SpeechJobState::NoSpeech,
                speech::JobState::Failed => SpeechJobState::Failed,
            },
            done_ms: js(j.done_ms),
            duration_ms: js(j.duration_ms),
            message: j.message,
            user: j.user,
            options: SpeechJobOptions {
                lang: o.lang,
                model: o.model,
                translate: o.translate,
                vocabulary: o.vocabulary,
                speakers: o.speakers,
                speaker_count: o.speaker_count,
                threads: o.threads,
                speakers_only: o.speakers_only,
                again: o.again,
            },
        }
    }
}

#[napi(object)]
pub struct SpeechJobInput {
    pub audio_file: String,
    /// 16 kHz mono signed 16-bit little-endian PCM, no header.
    pub pcm_file: String,
    pub from_ms: i64,
    pub sample_rate: u32,
}

/// `veryfast`, `fast`, `standard`, `accurate`, `veryaccurate`, `english`.
#[napi(string_enum = "lowercase")]
pub enum SpeechModelTier {
    VeryFast,
    Fast,
    Standard,
    Accurate,
    VeryAccurate,
    English,
}

#[napi(object)]
pub struct SpeechModel {
    pub id: String,
    pub tier: SpeechModelTier,
    pub file: String,
    pub size_mb: u32,
    pub ram_mb: u32,
    pub english_only: bool,
    pub recommended: bool,
    pub fits: bool,
    pub available: bool,
    pub installed: bool,
    pub download_bytes: i64,
    pub version: Option<String>,
    pub newer_version: Option<String>,
    pub last_used_ms: i64,
    pub unused: bool,
    pub license: String,
}

impl From<models::ModelState> for SpeechModel {
    fn from(m: models::ModelState) -> Self {
        let e = m.entry;
        SpeechModel {
            id: e.id.to_owned(),
            tier: match e.tier {
                speech::Tier::VeryFast => SpeechModelTier::VeryFast,
                speech::Tier::Fast => SpeechModelTier::Fast,
                speech::Tier::Standard => SpeechModelTier::Standard,
                speech::Tier::Accurate => SpeechModelTier::Accurate,
                speech::Tier::VeryAccurate => SpeechModelTier::VeryAccurate,
                speech::Tier::English => SpeechModelTier::English,
            },
            file: e.file.to_owned(),
            size_mb: e.size_mb,
            ram_mb: e.ram_mb,
            english_only: e.english_only,
            recommended: m.recommended,
            fits: m.fits,
            available: m.manifest.is_some(),
            installed: m.installed.is_some(),
            download_bytes: js(m.manifest.as_ref().map_or(0, |x| x.size)),
            version: m.installed.as_ref().map(|i| i.version.clone()),
            newer_version: m.newer_version,
            last_used_ms: m.installed.as_ref().map_or(0, |i| i.last_used_ms),
            unused: m.unused,
            license: m
                .manifest
                .as_ref()
                .map_or_else(|| "MIT".to_owned(), |x| x.license.clone()),
        }
    }
}

/// `downloading`, `verifying`, `done`, `stopped` or `failed`.
#[napi(string_enum = "lowercase")]
pub enum ModelDownloadState {
    Downloading,
    Verifying,
    Done,
    Stopped,
    Failed,
}

#[napi(object)]
pub struct ModelDownload {
    pub id: String,
    pub bytes: i64,
    pub total: i64,
    pub state: ModelDownloadState,
    pub message: String,
}

pub(crate) fn model_download(d: speech::Download) -> ModelDownload {
    ModelDownload {
        id: d.id,
        bytes: js(d.bytes),
        total: js(d.total),
        state: match d.state {
            speech::DownloadState::Downloading => ModelDownloadState::Downloading,
            speech::DownloadState::Verifying => ModelDownloadState::Verifying,
            speech::DownloadState::Done => ModelDownloadState::Done,
            speech::DownloadState::Stopped => ModelDownloadState::Stopped,
            speech::DownloadState::Failed => ModelDownloadState::Failed,
        },
        message: d.message,
    }
}

#[napi(object)]
pub struct TimeRange {
    pub from_ms: i64,
    pub to_ms: i64,
}

/// Runs a speech job on a worker thread.
pub struct SpeechJobTask(Option<Box<dyn FnOnce() -> core::Result<speech::Job> + Send>>);

impl Task for SpeechJobTask {
    type Output = speech::Job;
    type JsValue = SpeechJob;

    fn compute(&mut self) -> Result<Self::Output> {
        let run = self
            .0
            .take()
            .ok_or_else(|| Error::from_reason("already run"))?;
        run().map_err(to_js_error)
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(output.into())
    }
}

/// Downloads a model or the model list on a worker thread; resolves to a
/// number (the list's version, or the model's size).
pub struct SpeechFetchTask(Option<Box<dyn FnOnce() -> core::Result<u64> + Send>>);

impl Task for SpeechFetchTask {
    type Output = u64;
    type JsValue = i64;

    fn compute(&mut self) -> Result<Self::Output> {
        let run = self
            .0
            .take()
            .ok_or_else(|| Error::from_reason("already run"))?;
        run().map_err(to_js_error)
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(js(output))
    }
}

/// Whether this core has whisper.cpp built in.
#[napi]
pub fn speech_engine_built_in() -> bool {
    speech::built_in_engine()
}

#[napi]
pub fn recommended_speech_models(ram_mb: i64) -> Vec<String> {
    models::recommended(ms(ram_mb))
        .iter()
        .map(|s| (*s).to_owned())
        .collect()
}

#[napi]
pub fn smaller_speech_model(id: String, ram_mb: i64) -> Option<String> {
    models::smaller_than(&id, ms(ram_mb)).map(str::to_owned)
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn voice_inbox(&self) -> Result<String> {
        self.with(|lib| lib.voice_inbox()).js()
    }

    #[napi]
    pub fn voice_conversations(&self) -> Result<Vec<VoiceConversation>> {
        Ok(self
            .with(|lib| lib.voice_conversations())
            .js()?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    #[napi]
    pub fn create_voice_conversation(&self, title: String) -> Result<VoiceConversation> {
        self.with(|lib| lib.create_voice_conversation(&title))
            .js()
            .map(Into::into)
    }

    #[napi]
    pub fn voice_messages(&self, conversation: String) -> Result<Vec<VoiceMessage>> {
        Ok(self
            .with(|lib| lib.voice_messages(&conversation))
            .js()?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    #[napi]
    pub fn start_voice_note(&self, conversation: String) -> Result<VoiceNoteStart> {
        let s = self.with(|lib| lib.start_voice_note(&conversation)).js()?;
        Ok(VoiceNoteStart {
            id: s.id,
            chunk_path: s.chunk_path.to_string_lossy().into_owned(),
        })
    }

    #[napi]
    pub fn finish_voice_note(&self) -> Result<Option<VoiceMessage>> {
        Ok(self
            .with(|lib| lib.finish_voice_note())
            .js()?
            .map(Into::into))
    }

    #[napi]
    pub fn cancel_voice_note(&self) -> Result<()> {
        self.with(|lib| lib.cancel_voice_note()).js()
    }

    #[napi]
    pub fn voice_note_recording(&self) -> bool {
        self.with(|lib| lib.voice_note_recording())
    }

    #[napi]
    pub fn repair_voice_notes(&self) -> Result<Vec<VoiceMessage>> {
        Ok(self
            .with(|lib| lib.repair_voice_notes())
            .js()?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    #[napi]
    pub fn add_voice_text(&self, conversation: String, text: String) -> Result<VoiceMessage> {
        self.with(|lib| lib.add_voice_text(&conversation, &text))
            .js()
            .map(Into::into)
    }

    #[napi]
    pub fn add_voice_photo(
        &self,
        conversation: String,
        source_path: String,
        caption: String,
    ) -> Result<VoiceMessage> {
        self.with(|lib| lib.add_voice_photo(&conversation, Path::new(&source_path), &caption))
            .js()
            .map(Into::into)
    }

    #[napi]
    pub fn edit_voice_message(
        &self,
        conversation: String,
        id: String,
        text: String,
    ) -> Result<VoiceMessage> {
        self.with(|lib| lib.edit_voice_message(&conversation, &id, &text))
            .js()
            .map(Into::into)
    }

    #[napi]
    pub fn delete_voice_message(&self, conversation: String, id: String) -> Result<()> {
        self.with(|lib| lib.delete_voice_message(&conversation, &id))
            .js()
    }

    #[napi]
    pub fn move_voice_message(
        &self,
        conversation: String,
        id: String,
        note_path: Option<String>,
        new_title: String,
    ) -> Result<String> {
        self.with(|lib| {
            lib.move_voice_message(&conversation, &id, note_path.as_deref(), &new_title)
        })
        .js()
    }

    #[napi]
    pub fn transcript(&self, audio_path: String, pause_ms: i64) -> Result<Option<TranscriptInfo>> {
        Ok(self
            .with(|lib| lib.transcript(&audio_path))
            .js()?
            .map(|s| transcript_info(&audio_path, s, ms(pause_ms))))
    }

    #[napi]
    pub fn edit_transcript_cue(
        &self,
        audio_path: String,
        cue: u32,
        text: String,
        pause_ms: i64,
    ) -> Result<TranscriptInfo> {
        let s = self
            .with(|lib| lib.edit_transcript_cue(&audio_path, cue as usize, &text))
            .js()?;
        Ok(transcript_info(&audio_path, s, ms(pause_ms)))
    }

    #[napi]
    pub fn rename_transcript_speaker(
        &self,
        audio_path: String,
        key: String,
        name: String,
        pause_ms: i64,
    ) -> Result<TranscriptInfo> {
        let s = self
            .with(|lib| lib.rename_transcript_speaker(&audio_path, &key, &name))
            .js()?;
        Ok(transcript_info(&audio_path, s, ms(pause_ms)))
    }

    #[napi]
    pub fn assign_transcript_speaker(
        &self,
        audio_path: String,
        cue: u32,
        key: String,
        pause_ms: i64,
    ) -> Result<TranscriptInfo> {
        let s = self
            .with(|lib| lib.assign_transcript_speaker(&audio_path, cue as usize, &key))
            .js()?;
        Ok(transcript_info(&audio_path, s, ms(pause_ms)))
    }

    #[napi]
    pub fn search_transcript(
        &self,
        audio_path: String,
        query: String,
    ) -> Result<Vec<TranscriptMatch>> {
        Ok(self
            .with(|lib| lib.search_transcript(&audio_path, &query))
            .js()?
            .into_iter()
            .map(|m| TranscriptMatch {
                cue: m.cue as u32,
                word: m.word as u32,
                len: m.len as u32,
                at_ms: js(m.at_ms),
            })
            .collect())
    }

    #[napi]
    pub fn export_transcript(
        &self,
        audio_path: String,
        format: TranscriptFormat,
        pause_ms: i64,
    ) -> Result<String> {
        let format = match format {
            TranscriptFormat::Markdown => speech::Format::Markdown,
            TranscriptFormat::Text => speech::Format::Text,
            TranscriptFormat::WebVtt => speech::Format::WebVtt,
            TranscriptFormat::Srt => speech::Format::Srt,
        };
        self.with(|lib| lib.export_transcript(&audio_path, format, ms(pause_ms)))
            .js()
    }

    #[napi]
    pub fn delete_transcript(&self, audio_path: String) -> Result<()> {
        self.with(|lib| lib.delete_transcript(&audio_path)).js()
    }

    #[napi]
    pub fn queue_transcription(
        &self,
        audio_path: String,
        options: SpeechJobOptions,
        user: bool,
    ) -> Result<SpeechJob> {
        self.with(|lib| lib.queue_transcription(&audio_path, options.into(), user))
            .js()
            .map(Into::into)
    }

    #[napi]
    pub fn speech_jobs(&self) -> Vec<SpeechJob> {
        self.with(|lib| lib.speech_jobs())
            .into_iter()
            .map(Into::into)
            .collect()
    }

    #[napi]
    pub fn speech_job_for(&self, audio_path: String) -> Option<SpeechJob> {
        self.with(|lib| lib.speech_job_for(&audio_path))
            .map(Into::into)
    }

    #[napi]
    pub fn next_speech_job(&self) -> Option<SpeechJob> {
        self.with(|lib| lib.next_speech_job()).map(Into::into)
    }

    #[napi]
    pub fn speech_job_input(&self, id: String) -> Result<SpeechJobInput> {
        let i = self.with(|lib| lib.speech_job_input(&id)).js()?;
        Ok(SpeechJobInput {
            audio_file: i.audio_file.to_string_lossy().into_owned(),
            pcm_file: i.pcm_file.to_string_lossy().into_owned(),
            from_ms: js(i.from_ms),
            sample_rate: speech::vad::RATE,
        })
    }

    /// Runs a job with the core's whisper.cpp on a worker thread.
    #[napi(ts_return_type = "Promise<SpeechJob>")]
    pub fn run_speech_job(&self, id: String) -> AsyncTask<SpeechJobTask> {
        let lib = Arc::clone(&self.inner);
        AsyncTask::new(SpeechJobTask(Some(Box::new(move || {
            lib.run_speech_job(&id, None, None)
        }))))
    }

    #[napi]
    pub fn pause_speech_jobs(&self) {
        self.with(|lib| lib.pause_speech_jobs());
    }

    #[napi]
    pub fn resume_speech_jobs(&self) {
        self.with(|lib| lib.resume_speech_jobs());
    }

    #[napi]
    pub fn speech_jobs_paused(&self) -> bool {
        self.with(|lib| lib.speech_jobs_paused())
    }

    #[napi]
    pub fn cancel_speech_job(&self, id: String) {
        self.with(|lib| lib.cancel_speech_job(&id));
    }

    #[napi]
    pub fn speech_models(&self, ram_mb: i64) -> Vec<SpeechModel> {
        self.with(|lib| lib.speech_models(ms(ram_mb)))
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Resolves to the version of the model list.
    #[napi(ts_return_type = "Promise<number>")]
    pub fn refresh_speech_manifest(&self, base_url: Option<String>) -> AsyncTask<SpeechFetchTask> {
        let lib = Arc::clone(&self.inner);
        AsyncTask::new(SpeechFetchTask(Some(Box::new(move || {
            lib.refresh_speech_manifest(base_url.as_deref())
        }))))
    }

    #[napi]
    pub fn set_speech_manifest(&self, json: String, signature: String) -> Result<i64> {
        self.with(|lib| lib.set_speech_manifest(json.as_bytes(), &signature))
            .js()
            .map(js)
    }

    /// Resolves to the model's size in bytes once it is checked and
    /// installed.
    #[napi(ts_return_type = "Promise<number>")]
    pub fn download_speech_model(
        &self,
        id: String,
        ram_mb: i64,
        base_url: Option<String>,
    ) -> AsyncTask<SpeechFetchTask> {
        let lib = Arc::clone(&self.inner);
        AsyncTask::new(SpeechFetchTask(Some(Box::new(move || {
            lib.download_speech_model(&id, ms(ram_mb), base_url.as_deref())
                .map(|i| i.size)
        }))))
    }

    #[napi]
    pub fn install_speech_model(&self, id: String, path: String) -> Result<()> {
        self.with(|lib| lib.install_speech_model(&id, Path::new(&path)))
            .js()
            .map(|_| ())
    }

    #[napi]
    pub fn speech_model_download(&self, id: String) -> Option<ModelDownload> {
        self.with(|lib| lib.speech_model_download(&id))
            .map(model_download)
    }

    #[napi]
    pub fn stop_speech_model_download(&self, id: String) {
        self.with(|lib| lib.stop_speech_model_download(&id));
    }

    #[napi]
    pub fn delete_speech_model(&self, id: String) -> Result<()> {
        self.with(|lib| lib.delete_speech_model(&id)).js()
    }

    #[napi]
    pub fn speech_models_dir(&self) -> Result<String> {
        self.with(|lib| lib.speech_models_dir())
            .js()
            .map(|p| p.to_string_lossy().into_owned())
    }
}

/// A speaker model (AUD-10) for the speech settings.
#[napi(object)]
pub struct SpeakerModel {
    pub id: String,
    pub available: bool,
    pub installed: bool,
    pub download_bytes: i64,
    pub version: Option<String>,
    pub newer_version: Option<String>,
    pub license: String,
}

impl From<speech::speakers::SpeakerModel> for SpeakerModel {
    fn from(m: speech::speakers::SpeakerModel) -> Self {
        SpeakerModel {
            id: m.id,
            available: m.manifest.is_some(),
            installed: m.installed.is_some(),
            download_bytes: js(m.manifest.as_ref().map_or(0, |x| x.size)),
            version: m.installed.as_ref().map(|i| i.version.clone()),
            newer_version: m.newer_version,
            license: m.manifest.map(|x| x.license).unwrap_or_default(),
        }
    }
}

/// The live transcript while recording (AUD-08 step 8).
#[napi(object)]
pub struct LiveTranscript {
    pub stable: String,
    pub tentative: String,
    pub heard_ms: i64,
    pub paused: bool,
}

impl From<speech::LiveText> for LiveTranscript {
    fn from(t: speech::LiveText) -> Self {
        LiveTranscript {
            stable: t.stable,
            tentative: t.tentative,
            heard_ms: js(t.heard_ms),
            paused: t.paused,
        }
    }
}

/// Runs a live pass on a worker thread.
pub struct LiveStepTask(Arc<core::Library>);

impl Task for LiveStepTask {
    type Output = Option<speech::LiveText>;
    type JsValue = Option<LiveTranscript>;

    fn compute(&mut self) -> Result<Self::Output> {
        self.0.step_live_transcript(None).map_err(to_js_error)
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(output.map(Into::into))
    }
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn speaker_models(&self) -> Vec<SpeakerModel> {
        self.with(|lib| lib.speaker_models())
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Resolves to the model's size in bytes once it is installed.
    #[napi(ts_return_type = "Promise<number>")]
    pub fn download_speaker_model(
        &self,
        id: String,
        base_url: Option<String>,
    ) -> AsyncTask<SpeechFetchTask> {
        let lib = Arc::clone(&self.inner);
        AsyncTask::new(SpeechFetchTask(Some(Box::new(move || {
            lib.download_speaker_model(&id, base_url.as_deref())
                .map(|i| i.size)
        }))))
    }

    #[napi]
    pub fn delete_speaker_model(&self, id: String) -> Result<()> {
        self.with(|lib| lib.delete_speaker_model(&id)).js()
    }

    #[napi]
    pub fn speaker_labels_available(&self) -> bool {
        self.with(|lib| lib.speaker_labels_available())
    }

    /// Starts the live transcript of the voice note being recorded, with
    /// audio at `rate` Hz; returns the speech model it uses.
    #[napi]
    pub fn start_live_transcript(&self, lang: String, rate: u32) -> Result<String> {
        self.with(|lib| lib.start_live_transcript(&lang, rate))
            .js()
            .map(|s| s.model)
    }

    /// Microphone audio as 16-bit little-endian mono PCM at `rate` Hz.
    #[napi]
    pub fn push_live_audio(&self, pcm: Buffer, rate: u32) {
        let samples: Vec<f32> = pcm
            .chunks_exact(2)
            .map(|b| f32::from(i16::from_le_bytes([b[0], b[1]])) / 32768.0)
            .collect();
        self.with(|lib| lib.push_live_audio(&samples, rate));
    }

    /// Runs a pass when one is due; resolves to the text when it changed.
    #[napi(ts_return_type = "Promise<LiveTranscript | null>")]
    pub fn step_live_transcript(&self) -> AsyncTask<LiveStepTask> {
        AsyncTask::new(LiveStepTask(Arc::clone(&self.inner)))
    }

    #[napi]
    pub fn live_transcript(&self) -> Option<LiveTranscript> {
        self.with(|lib| lib.live_transcript()).map(Into::into)
    }

    #[napi]
    pub fn set_live_low_power(&self, low: bool) {
        self.with(|lib| lib.set_live_low_power(low));
    }

    #[napi]
    pub fn stop_live_transcript(&self) -> Option<LiveTranscript> {
        self.with(|lib| lib.stop_live_transcript()).map(Into::into)
    }
}

#[napi]
impl InkPage {
    #[napi]
    pub fn transcript_range(&self, ids: Vec<String>, rec: String) -> Option<TimeRange> {
        self.editor()
            .audio_span(&ids, &rec)
            .map(|(from, to)| TimeRange {
                from_ms: js(from),
                to_ms: js(to),
            })
    }
}
