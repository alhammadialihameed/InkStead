// SPDX-License-Identifier: GPL-3.0-or-later

//! Speech (M5, AUD-07 to AUD-11): voice notes in a chat view, the
//! transcription queue, speech models, speakers and transcripts.
//!
//! Recordings are named by their library path: `Courses/Biology.ink/audio/
//! r_….m4a` for a notebook recording, `Voice notes/audio/….m4a` for a voice
//! note. Times are milliseconds within the recording.

use std::path::Path;

use inkstead_core::speech::{self, models, voice};

use crate::ink::InkPage;
use crate::{InkLibrary, InksteadError};

/// A voice notes conversation in the sidebar.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct VoiceConversation {
    /// Library path of its Markdown note.
    pub path: String,
    pub title: String,
    pub messages: u32,
    /// Newest message, Unix ms (0 when empty).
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

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum VoiceMessageKind {
    Voice,
    Text,
    Photo,
}

/// How a transcript stands, for the spinner and the notices.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum TranscriptState {
    /// No transcript, and none queued.
    NotStarted,
    Queued,
    Running,
    /// "Transcription is waiting for a speech model".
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

/// A message of a conversation.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct VoiceMessage {
    pub id: String,
    pub kind: VoiceMessageKind,
    /// Unix ms.
    pub at_ms: i64,
    /// The `###` line: the local time when it was made.
    pub heading: String,
    /// Library path of the audio (voice notes).
    pub audio_path: Option<String>,
    /// Library path of the picture (photos).
    pub photo_path: Option<String>,
    pub duration_ms: u64,
    pub lang: String,
    pub model: String,
    /// The transcript, the typed text or the caption.
    pub text: String,
    pub transcript: TranscriptState,
    /// Audio transcribed so far.
    pub done_ms: u64,
    /// Why transcription failed, in English.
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
            duration_ms: m.duration_ms,
            lang: m.lang,
            model: m.model,
            text: m.text,
            transcript: m.transcript.into(),
            done_ms: m.done_ms,
            message: m.message,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct VoiceNoteStart {
    pub id: String,
    /// Absolute path to write ADTS-AAC frames to (AAC-LC, mono).
    pub chunk_path: String,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct TranscriptWord {
    pub text: String,
    pub at_ms: u64,
    /// 0 to 1.
    pub conf: f32,
    /// Under 0.5: shown with a dotted underline (AUD-08).
    pub low_confidence: bool,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct TranscriptCue {
    pub index: u32,
    pub start_ms: u64,
    pub end_ms: u64,
    /// Speaker key (`S1`, ...), `None` when speakers are not labelled.
    pub speaker: Option<String>,
    /// The name to show for the speaker.
    pub speaker_name: Option<String>,
    pub lang: Option<String>,
    /// Word times spread evenly, not measured.
    pub approximate: bool,
    /// Starts a paragraph (after a pause or a change of speaker).
    pub new_paragraph: bool,
    pub words: Vec<TranscriptWord>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TranscriptSpeaker {
    pub key: String,
    pub name: String,
}

/// A transcript for the panel.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct TranscriptInfo {
    pub audio_path: String,
    /// `local`, or `api:<connection>`.
    pub engine: String,
    pub model: String,
    pub lang: String,
    pub created: String,
    /// False while it is being made; `done_ms` tells how far.
    pub complete: bool,
    pub done_ms: u64,
    pub duration_ms: u64,
    pub cues: Vec<TranscriptCue>,
    /// In order of first appearance.
    pub speakers: Vec<TranscriptSpeaker>,
    /// Segments left out as likely repetition loops.
    pub filtered: u32,
}

/// The low-confidence threshold of AUD-08.
const LOW: f32 = 0.5;

fn transcript_info(audio: &str, s: speech::Stored, pause_ms: u64) -> TranscriptInfo {
    let t = &s.transcript;
    let cues = t
        .cues
        .iter()
        .enumerate()
        .map(|(i, c)| TranscriptCue {
            index: i as u32,
            start_ms: c.start_ms,
            end_ms: c.end_ms,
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
                    at_ms: w.at_ms,
                    conf: w.conf,
                    low_confidence: w.conf < LOW,
                })
                .collect(),
        })
        .collect();
    TranscriptInfo {
        audio_path: audio.to_owned(),
        engine: t.meta.engine.clone(),
        model: t.meta.model.clone(),
        lang: t.meta.lang.clone(),
        created: t.meta.created.clone(),
        complete: s.complete,
        done_ms: s.done_ms,
        duration_ms: s.duration_ms,
        speakers: t
            .speaker_keys()
            .into_iter()
            .map(|k| TranscriptSpeaker {
                name: t.speaker_name(&k),
                key: k,
            })
            .collect(),
        filtered: s.filtered.len() as u32,
        cues,
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TranscriptMatch {
    pub cue: u32,
    pub word: u32,
    /// Words matched.
    pub len: u32,
    pub at_ms: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum TranscriptFormat {
    /// Paragraphs that start with a time link.
    Markdown,
    Text,
    WebVtt,
    Srt,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum SpeechJobState {
    Queued,
    WaitingModel,
    Running,
    Paused,
    Done,
    NoSpeech,
    Failed,
}

impl From<speech::JobState> for SpeechJobState {
    fn from(s: speech::JobState) -> Self {
        match s {
            speech::JobState::Queued => SpeechJobState::Queued,
            speech::JobState::WaitingModel => SpeechJobState::WaitingModel,
            speech::JobState::Running => SpeechJobState::Running,
            speech::JobState::Paused => SpeechJobState::Paused,
            speech::JobState::Done => SpeechJobState::Done,
            speech::JobState::NoSpeech => SpeechJobState::NoSpeech,
            speech::JobState::Failed => SpeechJobState::Failed,
        }
    }
}

/// What to transcribe with (AUD-08 settings).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SpeechJobOptions {
    /// `auto` or a Whisper language code.
    pub lang: String,
    /// Model id; empty for the default (`small-q5_1`).
    pub model: String,
    pub translate: bool,
    /// "Use vocabulary from the note".
    pub vocabulary: bool,
    /// "Identify speakers".
    pub speakers: bool,
    /// 0 for automatic.
    pub speaker_count: u32,
    /// 0 for automatic.
    pub threads: u32,
    /// Only label the speakers of the transcript there is.
    pub speakers_only: bool,
    /// "Transcribe again": replaces a finished transcript.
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

impl From<speech::JobOptions> for SpeechJobOptions {
    fn from(o: speech::JobOptions) -> Self {
        SpeechJobOptions {
            lang: o.lang,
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SpeechJob {
    pub id: String,
    pub audio_path: String,
    pub state: SpeechJobState,
    pub done_ms: u64,
    pub duration_ms: u64,
    pub message: String,
    /// Started by the user.
    pub user: bool,
    pub options: SpeechJobOptions,
}

impl From<speech::Job> for SpeechJob {
    fn from(j: speech::Job) -> Self {
        SpeechJob {
            id: j.id,
            audio_path: j.audio,
            state: j.state.into(),
            done_ms: j.done_ms,
            duration_ms: j.duration_ms,
            message: j.message,
            user: j.user,
            options: j.options.into(),
        }
    }
}

/// Where the app writes the decoded audio of a job.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SpeechJobInput {
    /// The recording to decode.
    pub audio_file: String,
    /// 16 kHz mono signed 16-bit little-endian PCM, no header.
    pub pcm_file: String,
    /// Audio before this is done already.
    pub from_ms: u64,
    pub sample_rate: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum SpeechModelTier {
    VeryFast,
    Fast,
    Standard,
    Accurate,
    VeryAccurate,
    English,
}

/// A speech model for the list in Settings > Speech and AI > Models.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SpeechModel {
    pub id: String,
    pub tier: SpeechModelTier,
    pub file: String,
    /// Approximate download size and memory use.
    pub size_mb: u32,
    pub ram_mb: u32,
    pub english_only: bool,
    /// One of the three suggested for this device.
    pub recommended: bool,
    /// The device has enough memory for it.
    pub fits: bool,
    /// In the verified model list, so it can be downloaded.
    pub available: bool,
    pub installed: bool,
    /// Exact size from the model list, 0 when not known.
    pub download_bytes: u64,
    pub version: Option<String>,
    /// A newer version in the model list (never installed by itself).
    pub newer_version: Option<String>,
    /// Unix ms, 0 when never used.
    pub last_used_ms: i64,
    /// Unused for 90 days: suggest deleting it.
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
            download_bytes: m.manifest.as_ref().map_or(0, |x| x.size),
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

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum ModelDownloadState {
    Downloading,
    Verifying,
    Done,
    Stopped,
    Failed,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct ModelDownload {
    pub id: String,
    pub bytes: u64,
    pub total: u64,
    pub state: ModelDownloadState,
    pub message: String,
}

impl From<speech::Download> for ModelDownload {
    fn from(d: speech::Download) -> Self {
        ModelDownload {
            id: d.id,
            bytes: d.bytes,
            total: d.total,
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
}

/// What an app's speech engine is asked.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct SpeechEngineRequest {
    /// A Whisper language code, `None` to detect it.
    pub lang: Option<String>,
    /// Words from the note, for names and jargon.
    pub prompt: String,
    pub translate: bool,
    pub threads: u32,
    /// The model file in the app's model folder.
    pub model_path: String,
}

/// A piece of text: a whole word, or part of one. A piece that starts with
/// a space begins a new word.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct SpeechEnginePiece {
    pub text: String,
    /// Within the piece of audio passed in.
    pub from_ms: u64,
    pub to_ms: u64,
    /// 0 to 1.
    pub p: f32,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct SpeechEngineSegment {
    pub from_ms: u64,
    pub to_ms: u64,
    /// Detected language, empty when unknown.
    pub lang: String,
    pub pieces: Vec<SpeechEnginePiece>,
    /// 0 when unknown.
    pub avg_logprob: f32,
    pub no_speech: f32,
    /// No word times: the core spreads the words evenly.
    pub approximate: bool,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct SpeechEngineOutput {
    pub segments: Vec<SpeechEngineSegment>,
    pub error: Option<String>,
}

/// A speech engine the app brings (a platform build of whisper.cpp, or a
/// test engine). Called off the main thread, one piece of at most 30
/// seconds at a time.
#[uniffi::export(callback_interface)]
pub trait SpeechEngineAdapter: Send + Sync {
    fn engine_id(&self) -> String;
    /// `samples` are 16 kHz mono, -1 to 1.
    fn transcribe(&self, samples: Vec<f32>, request: SpeechEngineRequest) -> SpeechEngineOutput;
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SpeakerTurn {
    pub from_ms: u64,
    pub to_ms: u64,
    pub speaker: u32,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct DiarizerOutput {
    pub turns: Vec<SpeakerTurn>,
    pub error: Option<String>,
}

/// Speaker diarization the app brings (AUD-10).
#[uniffi::export(callback_interface)]
pub trait SpeakerDiarizerAdapter: Send + Sync {
    /// `samples` are the whole recording, 16 kHz mono, -1 to 1; `speakers`
    /// is 0 for automatic.
    fn diarize(&self, samples: Vec<f32>, speakers: u32) -> DiarizerOutput;
}

struct Engine(Box<dyn SpeechEngineAdapter>);

impl speech::SpeechEngine for Engine {
    fn info(&self) -> speech::EngineInfo {
        speech::EngineInfo {
            id: self.0.engine_id(),
            version: String::new(),
        }
    }

    fn transcribe(
        &self,
        samples: &[f32],
        request: &speech::SpeechRequest<'_>,
    ) -> Result<Vec<speech::EngineSegment>, String> {
        let out = self.0.transcribe(
            samples.to_vec(),
            SpeechEngineRequest {
                lang: request.lang.map(str::to_owned),
                prompt: request.prompt.to_owned(),
                translate: request.translate,
                threads: request.threads,
                model_path: request.model_path.to_string_lossy().into_owned(),
            },
        );
        if let Some(e) = out.error {
            return Err(e);
        }
        Ok(out
            .segments
            .into_iter()
            .map(|s| speech::EngineSegment {
                from_ms: s.from_ms,
                to_ms: s.to_ms,
                lang: s.lang,
                pieces: s
                    .pieces
                    .into_iter()
                    .map(|p| speech::Piece {
                        text: p.text,
                        from_ms: p.from_ms,
                        to_ms: p.to_ms,
                        p: p.p,
                    })
                    .collect(),
                avg_logprob: s.avg_logprob,
                no_speech: s.no_speech,
                approximate: s.approximate,
            })
            .collect())
    }
}

struct Diarizer(Box<dyn SpeakerDiarizerAdapter>);

impl speech::SpeakerDiarizer for Diarizer {
    fn diarize(&self, samples: &[f32], speakers: u32) -> Result<Vec<speech::Turn>, String> {
        let out = self.0.diarize(samples.to_vec(), speakers);
        if let Some(e) = out.error {
            return Err(e);
        }
        Ok(out
            .turns
            .into_iter()
            .map(|t| speech::Turn {
                from_ms: t.from_ms,
                to_ms: t.to_ms,
                speaker: t.speaker,
            })
            .collect())
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TimeRange {
    pub from_ms: u64,
    pub to_ms: u64,
}

/// Whether this core has whisper.cpp built in. Without it, transcription
/// needs a `SpeechEngineAdapter`.
#[uniffi::export]
pub fn speech_engine_built_in() -> bool {
    speech::built_in_engine()
}

/// The ids of the three models suggested for a device with `ram_mb` of
/// memory, best first.
#[uniffi::export]
pub fn recommended_speech_models(ram_mb: u64) -> Vec<String> {
    models::recommended(ram_mb)
        .iter()
        .map(|s| (*s).to_owned())
        .collect()
}

/// The next smaller model that fits, for "Not enough memory" or "Not
/// enough space".
#[uniffi::export]
pub fn smaller_speech_model(id: String, ram_mb: u64) -> Option<String> {
    models::smaller_than(&id, ram_mb).map(str::to_owned)
}

#[uniffi::export]
impl InkLibrary {
    // Voice notes (AUD-07).

    /// The Inbox, made the first time. Returns its path.
    pub fn voice_inbox(&self) -> Result<String, InksteadError> {
        Ok(self.with(|lib| lib.voice_inbox())?)
    }

    /// The conversations, Inbox first, then the most recent.
    pub fn voice_conversations(&self) -> Result<Vec<VoiceConversation>, InksteadError> {
        Ok(self
            .with(|lib| lib.voice_conversations())?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    pub fn create_voice_conversation(
        &self,
        title: String,
    ) -> Result<VoiceConversation, InksteadError> {
        Ok(self
            .with(|lib| lib.create_voice_conversation(&title))?
            .into())
    }

    /// The messages of a conversation, oldest first.
    pub fn voice_messages(&self, conversation: String) -> Result<Vec<VoiceMessage>, InksteadError> {
        Ok(self
            .with(|lib| lib.voice_messages(&conversation))?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    /// Starts a voice note; write ADTS frames to `chunk_path`.
    pub fn start_voice_note(&self, conversation: String) -> Result<VoiceNoteStart, InksteadError> {
        let s = self.with(|lib| lib.start_voice_note(&conversation))?;
        Ok(VoiceNoteStart {
            id: s.id,
            chunk_path: s.chunk_path.to_string_lossy().into_owned(),
        })
    }

    /// Release to send: the message, or `None` for a note under half a
    /// second. Close the chunk file first.
    pub fn finish_voice_note(&self) -> Result<Option<VoiceMessage>, InksteadError> {
        Ok(self.with(|lib| lib.finish_voice_note())?.map(Into::into))
    }

    /// Swipe to cancel.
    pub fn cancel_voice_note(&self) -> Result<(), InksteadError> {
        Ok(self.with(|lib| lib.cancel_voice_note())?)
    }

    pub fn voice_note_recording(&self) -> bool {
        self.with(|lib| lib.voice_note_recording())
    }

    /// At launch, with `repair_recordings`.
    pub fn repair_voice_notes(&self) -> Result<Vec<VoiceMessage>, InksteadError> {
        Ok(self
            .with(|lib| lib.repair_voice_notes())?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    pub fn add_voice_text(
        &self,
        conversation: String,
        text: String,
    ) -> Result<VoiceMessage, InksteadError> {
        Ok(self
            .with(|lib| lib.add_voice_text(&conversation, &text))?
            .into())
    }

    /// Copies the picture into `Voice notes/photos/`.
    pub fn add_voice_photo(
        &self,
        conversation: String,
        source_path: String,
        caption: String,
    ) -> Result<VoiceMessage, InksteadError> {
        Ok(self
            .with(|lib| lib.add_voice_photo(&conversation, Path::new(&source_path), &caption))?
            .into())
    }

    /// "Edit transcript" (or the text or caption); word times stay.
    pub fn edit_voice_message(
        &self,
        conversation: String,
        id: String,
        text: String,
    ) -> Result<VoiceMessage, InksteadError> {
        Ok(self
            .with(|lib| lib.edit_voice_message(&conversation, &id, &text))?
            .into())
    }

    /// Deletes a message; its audio or picture goes to the trash.
    pub fn delete_voice_message(
        &self,
        conversation: String,
        id: String,
    ) -> Result<(), InksteadError> {
        Ok(self.with(|lib| lib.delete_voice_message(&conversation, &id))?)
    }

    /// "Move to note": to the end of `note_path`, or of a new note named
    /// `new_title` when it is `None`. Returns the note's path.
    pub fn move_voice_message(
        &self,
        conversation: String,
        id: String,
        note_path: Option<String>,
        new_title: String,
    ) -> Result<String, InksteadError> {
        Ok(self.with(|lib| {
            lib.move_voice_message(&conversation, &id, note_path.as_deref(), &new_title)
        })?)
    }

    // Transcripts (AUD-08, AUD-10, AUD-11).

    /// The transcript of a recording; `pause_ms` decides the paragraphs.
    pub fn transcript(
        &self,
        audio_path: String,
        pause_ms: u64,
    ) -> Result<Option<TranscriptInfo>, InksteadError> {
        Ok(self
            .with(|lib| lib.transcript(&audio_path))?
            .map(|s| transcript_info(&audio_path, s, pause_ms)))
    }

    /// Replaces a cue's text; word times stay.
    pub fn edit_transcript_cue(
        &self,
        audio_path: String,
        cue: u32,
        text: String,
        pause_ms: u64,
    ) -> Result<TranscriptInfo, InksteadError> {
        let s = self.with(|lib| lib.edit_transcript_cue(&audio_path, cue as usize, &text))?;
        Ok(transcript_info(&audio_path, s, pause_ms))
    }

    /// Names a speaker ("Teacher"); an empty name goes back to "Speaker 1".
    pub fn rename_transcript_speaker(
        &self,
        audio_path: String,
        key: String,
        name: String,
        pause_ms: u64,
    ) -> Result<TranscriptInfo, InksteadError> {
        let s = self.with(|lib| lib.rename_transcript_speaker(&audio_path, &key, &name))?;
        Ok(transcript_info(&audio_path, s, pause_ms))
    }

    /// Gives a cue to another speaker; an empty `key` makes a new speaker.
    pub fn assign_transcript_speaker(
        &self,
        audio_path: String,
        cue: u32,
        key: String,
        pause_ms: u64,
    ) -> Result<TranscriptInfo, InksteadError> {
        let s = self.with(|lib| lib.assign_transcript_speaker(&audio_path, cue as usize, &key))?;
        Ok(transcript_info(&audio_path, s, pause_ms))
    }

    /// "Search transcript", without case or accents.
    pub fn search_transcript(
        &self,
        audio_path: String,
        query: String,
    ) -> Result<Vec<TranscriptMatch>, InksteadError> {
        Ok(self
            .with(|lib| lib.search_transcript(&audio_path, &query))?
            .into_iter()
            .map(|m| TranscriptMatch {
                cue: m.cue as u32,
                word: m.word as u32,
                len: m.len as u32,
                at_ms: m.at_ms,
            })
            .collect())
    }

    /// "Export transcript".
    pub fn export_transcript(
        &self,
        audio_path: String,
        format: TranscriptFormat,
        pause_ms: u64,
    ) -> Result<String, InksteadError> {
        let format = match format {
            TranscriptFormat::Markdown => speech::Format::Markdown,
            TranscriptFormat::Text => speech::Format::Text,
            TranscriptFormat::WebVtt => speech::Format::WebVtt,
            TranscriptFormat::Srt => speech::Format::Srt,
        };
        Ok(self.with(|lib| lib.export_transcript(&audio_path, format, pause_ms))?)
    }

    pub fn delete_transcript(&self, audio_path: String) -> Result<(), InksteadError> {
        Ok(self.with(|lib| lib.delete_transcript(&audio_path))?)
    }

    // The transcription queue (AUD-08).

    /// Queues a recording. `user` puts it first.
    pub fn queue_transcription(
        &self,
        audio_path: String,
        options: SpeechJobOptions,
        user: bool,
    ) -> Result<SpeechJob, InksteadError> {
        Ok(self
            .with(|lib| lib.queue_transcription(&audio_path, options.into(), user))?
            .into())
    }

    pub fn speech_jobs(&self) -> Vec<SpeechJob> {
        self.with(|lib| lib.speech_jobs())
            .into_iter()
            .map(Into::into)
            .collect()
    }

    pub fn speech_job_for(&self, audio_path: String) -> Option<SpeechJob> {
        self.with(|lib| lib.speech_job_for(&audio_path))
            .map(Into::into)
    }

    /// The job to run next, `None` while paused or when nothing can run.
    pub fn next_speech_job(&self) -> Option<SpeechJob> {
        self.with(|lib| lib.next_speech_job()).map(Into::into)
    }

    /// Where to write the decoded audio before `run_speech_job`.
    pub fn speech_job_input(&self, id: String) -> Result<SpeechJobInput, InksteadError> {
        let i = self.with(|lib| lib.speech_job_input(&id))?;
        Ok(SpeechJobInput {
            audio_file: i.audio_file.to_string_lossy().into_owned(),
            pcm_file: i.pcm_file.to_string_lossy().into_owned(),
            from_ms: i.from_ms,
            sample_rate: speech::vad::RATE,
        })
    }

    /// Runs a job (blocking; off the main thread). Without `engine` the
    /// core's own whisper.cpp is used when this build has it.
    pub fn run_speech_job(
        &self,
        id: String,
        engine: Option<Box<dyn SpeechEngineAdapter>>,
        diarizer: Option<Box<dyn SpeakerDiarizerAdapter>>,
    ) -> Result<SpeechJob, InksteadError> {
        let engine = engine.map(Engine);
        let diarizer = diarizer.map(Diarizer);
        let job = self.with(|lib| {
            lib.run_speech_job(
                &id,
                engine.as_ref().map(|e| e as &dyn speech::SpeechEngine),
                diarizer.as_ref().map(|d| d as &dyn speech::SpeakerDiarizer),
            )
        })?;
        Ok(job.into())
    }

    /// Heat or low battery: the running job stops after its piece.
    pub fn pause_speech_jobs(&self) {
        self.with(|lib| lib.pause_speech_jobs());
    }

    pub fn resume_speech_jobs(&self) {
        self.with(|lib| lib.resume_speech_jobs());
    }

    pub fn speech_jobs_paused(&self) -> bool {
        self.with(|lib| lib.speech_jobs_paused())
    }

    pub fn cancel_speech_job(&self, id: String) {
        self.with(|lib| lib.cancel_speech_job(&id));
    }

    // Speech models (AUD-09).

    /// Every supported model; `ram_mb` is the device's memory (0 when not
    /// known).
    pub fn speech_models(&self, ram_mb: u64) -> Vec<SpeechModel> {
        self.with(|lib| lib.speech_models(ram_mb))
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Fetches the signed model list (blocking). `base_url` is a managed
    /// download address, if any. Returns the list's version.
    pub fn refresh_speech_manifest(&self, base_url: Option<String>) -> Result<u64, InksteadError> {
        Ok(self.with(|lib| lib.refresh_speech_manifest(base_url.as_deref()))?)
    }

    /// Keeps a model list the app fetched itself.
    pub fn set_speech_manifest(
        &self,
        json: Vec<u8>,
        signature: String,
    ) -> Result<u64, InksteadError> {
        Ok(self.with(|lib| lib.set_speech_manifest(&json, &signature))?)
    }

    /// Downloads, checks and installs a model (blocking; off the main
    /// thread). Goes on from a partial download.
    pub fn download_speech_model(
        &self,
        id: String,
        ram_mb: u64,
        base_url: Option<String>,
    ) -> Result<SpeechModel, InksteadError> {
        self.with(|lib| lib.download_speech_model(&id, ram_mb, base_url.as_deref()))?;
        self.speech_models(ram_mb)
            .into_iter()
            .find(|m| m.id == id)
            .ok_or(InksteadError::NotFound { detail: id })
    }

    /// Checks a file the app downloaded and moves it into the model folder.
    pub fn install_speech_model(&self, id: String, path: String) -> Result<(), InksteadError> {
        self.with(|lib| lib.install_speech_model(&id, Path::new(&path)))?;
        Ok(())
    }

    pub fn speech_model_download(&self, id: String) -> Option<ModelDownload> {
        self.with(|lib| lib.speech_model_download(&id))
            .map(Into::into)
    }

    /// Pauses a download; the next one goes on from there.
    pub fn stop_speech_model_download(&self, id: String) {
        self.with(|lib| lib.stop_speech_model_download(&id));
    }

    pub fn delete_speech_model(&self, id: String) -> Result<(), InksteadError> {
        Ok(self.with(|lib| lib.delete_speech_model(&id))?)
    }

    /// The model folder (exclude it from backups).
    pub fn speech_models_dir(&self) -> Result<String, InksteadError> {
        Ok(self
            .with(|lib| lib.speech_models_dir())?
            .to_string_lossy()
            .into_owned())
    }
}

/// A speaker model (AUD-10) for the speech settings.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SpeakerModel {
    pub id: String,
    /// In the verified model list, so it can be downloaded.
    pub available: bool,
    pub installed: bool,
    /// Exact size from the model list, 0 when not known.
    pub download_bytes: u64,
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
            download_bytes: m.manifest.as_ref().map_or(0, |x| x.size),
            version: m.installed.as_ref().map(|i| i.version.clone()),
            newer_version: m.newer_version,
            license: m.manifest.map(|x| x.license).unwrap_or_default(),
        }
    }
}

/// The live transcript while recording (AUD-08 step 8).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct LiveTranscript {
    /// Text that no longer changes.
    pub stable: String,
    /// Text that may still change, shown lighter.
    pub tentative: String,
    pub heard_ms: u64,
    /// Paused for low battery.
    pub paused: bool,
}

impl From<speech::LiveText> for LiveTranscript {
    fn from(t: speech::LiveText) -> Self {
        LiveTranscript {
            stable: t.stable,
            tentative: t.tentative,
            heard_ms: t.heard_ms,
            paused: t.paused,
        }
    }
}

#[uniffi::export]
impl InkLibrary {
    /// Speaker models in the signed model list and the ones installed.
    pub fn speaker_models(&self) -> Vec<SpeakerModel> {
        self.with(|lib| lib.speaker_models())
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Downloads a speaker model (blocking; progress through
    /// `speech_model_download`).
    pub fn download_speaker_model(
        &self,
        id: String,
        base_url: Option<String>,
    ) -> Result<(), InksteadError> {
        self.with(|lib| lib.download_speaker_model(&id, base_url.as_deref()))?;
        Ok(())
    }

    pub fn delete_speaker_model(&self, id: String) -> Result<(), InksteadError> {
        Ok(self.with(|lib| lib.delete_speaker_model(&id))?)
    }

    /// A speaker model is installed, so "Identify speakers" works.
    pub fn speaker_labels_available(&self) -> bool {
        self.with(|lib| lib.speaker_labels_available())
    }

    /// Starts the live transcript of the voice note being recorded, with
    /// audio at `rate` Hz. Returns the speech model it uses.
    pub fn start_live_transcript(&self, lang: String, rate: u32) -> Result<String, InksteadError> {
        Ok(self
            .with(|lib| lib.start_live_transcript(&lang, rate))?
            .model)
    }

    /// Microphone audio (mono, -1 to 1). Only buffers.
    pub fn push_live_audio(&self, samples: Vec<f32>, rate: u32) {
        self.with(|lib| lib.push_live_audio(&samples, rate));
    }

    /// Runs a pass when one is due (blocking; about once a second off the
    /// main thread). The text when it changed.
    pub fn step_live_transcript(&self) -> Result<Option<LiveTranscript>, InksteadError> {
        Ok(self
            .with(|lib| lib.step_live_transcript(None))?
            .map(Into::into))
    }

    pub fn live_transcript(&self) -> Option<LiveTranscript> {
        self.with(|lib| lib.live_transcript()).map(Into::into)
    }

    /// Low battery or heat: pauses live passes until cleared.
    pub fn set_live_low_power(&self, low: bool) {
        self.with(|lib| lib.set_live_low_power(low));
    }

    pub fn stop_live_transcript(&self) -> Option<LiveTranscript> {
        self.with(|lib| lib.stop_live_transcript()).map(Into::into)
    }
}

#[uniffi::export]
impl InkPage {
    /// When the strokes and objects `ids` were written in recording `rec`
    /// (AUD-11: a lasso highlights what was said meanwhile).
    pub fn transcript_range(&self, ids: Vec<String>, rec: String) -> Option<TimeRange> {
        self.editor()
            .audio_span(&ids, &rec)
            .map(|(from_ms, to_ms)| TimeRange { from_ms, to_ms })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::open_library_with;

    struct Fake;

    impl SpeechEngineAdapter for Fake {
        fn engine_id(&self) -> String {
            "fake".into()
        }

        fn transcribe(
            &self,
            samples: Vec<f32>,
            request: SpeechEngineRequest,
        ) -> SpeechEngineOutput {
            assert!(request.model_path.ends_with("ggml-small-q5_1.bin"));
            let end = samples.len() as u64 / 16;
            SpeechEngineOutput {
                segments: vec![SpeechEngineSegment {
                    from_ms: 0,
                    to_ms: end,
                    lang: "nl".into(),
                    pieces: vec![SpeechEnginePiece {
                        text: "Hallo daar".into(),
                        from_ms: 0,
                        to_ms: end,
                        p: 0.4,
                    }],
                    avg_logprob: 0.0,
                    no_speech: 0.0,
                    approximate: true,
                }],
                error: None,
            }
        }
    }

    #[test]
    fn voice_note_through_the_bindings() {
        let dir = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let lib = open_library_with(
            dir.path().to_string_lossy().into_owned(),
            data.path().to_string_lossy().into_owned(),
            None,
        )
        .unwrap();
        let inbox = lib.voice_inbox().unwrap();
        let start = lib.start_voice_note(inbox.clone()).unwrap();
        std::fs::write(
            &start.chunk_path,
            include_bytes!("../../inkstead-core/tests/fixtures/tone.aac"),
        )
        .unwrap();
        let msg = lib.finish_voice_note().unwrap().unwrap();
        let audio = msg.audio_path.clone().unwrap();
        let models = std::path::PathBuf::from(lib.speech_models_dir().unwrap());
        std::fs::write(models.join("ggml-small-q5_1.bin"), b"m").unwrap();
        std::fs::write(
            models.join("models.json"),
            r#"{"format":"inkstead-models/1","models":{"small-q5_1":{"version":"1","file":"ggml-small-q5_1.bin","sha256":"00","size":1,"installedMs":0}}}"#,
        )
        .unwrap();
        let options = SpeechJobOptions {
            lang: String::new(),
            model: String::new(),
            translate: false,
            vocabulary: true,
            speakers: false,
            speaker_count: 0,
            threads: 0,
            speakers_only: false,
            again: false,
        };
        let job = lib
            .queue_transcription(audio.clone(), options, true)
            .unwrap();
        assert_eq!(job.state, SpeechJobState::Queued);
        let input = lib.speech_job_input(job.id.clone()).unwrap();
        let tone: Vec<u8> = (0..16_000)
            .flat_map(|i| (((i as f32 * 0.12).sin() * 9000.0) as i16).to_le_bytes())
            .collect();
        std::fs::write(&input.pcm_file, tone).unwrap();
        let done = lib
            .run_speech_job(job.id, Some(Box::new(Fake)), None)
            .unwrap();
        assert_eq!(done.state, SpeechJobState::Done, "{}", done.message);
        let t = lib.transcript(audio.clone(), 2000).unwrap().unwrap();
        assert_eq!(t.cues.len(), 1);
        assert!(t.cues[0].approximate);
        assert_eq!(t.cues[0].words.len(), 2);
        assert!(!t.cues[0].words[0].low_confidence);
        let msgs = lib.voice_messages(inbox).unwrap();
        assert_eq!(msgs[0].text, "Hallo daar");
        assert_eq!(msgs[0].transcript, TranscriptState::Done);
        assert_eq!(recommended_speech_models(8000)[0], "large-v3-turbo-q5_0");
        assert!(!lib.speech_models(8000).is_empty());
    }
}
