// SPDX-License-Identifier: GPL-3.0-or-later

//! Voice notes in a chat view (AUD-07). Each conversation is a Markdown
//! note in `Voice notes/` (`Inbox.md` by default); each message is a block
//! of it (see `voicefile.rs`). The audio goes to `Voice notes/audio/` as
//! `2026-10-25 091402.m4a`, a library file that syncs as a blob, with its
//! transcript next to it. Photos go to `Voice notes/photos/`.
//!
//! The app records a voice note as for a notebook recording (AAC-LC ADTS
//! frames into the chunk file the core names); on release the core turns
//! it into an M4A without re-encoding and adds the message.

use std::fs;
use std::io::{ErrorKind, Write as _};
use std::path::PathBuf;

use chrono::{DateTime, Local, Utc};
use serde::{Deserialize, Serialize};
use yrs::Transact;
use yrs::updates::decoder::Decode;

use super::jobs::{Job, JobState};
use super::sidecar::{self, Stored};
use super::voicefile::{self, Block};
use crate::audio::{adts, mp4};
use crate::crdt::{DocState, origin};
use crate::doc::note::{Note, note_doc_id};
use crate::error::{Error, IoContext, Result};
use crate::library::{ChangeKind, Library};
use crate::paths;
use crate::tree::{ItemKind, SortOrder};
use crate::util::{now_ms, unique_name, write_atomic};

/// The folder of the conversations ("Voice notes folder").
pub const VOICE_DIR: &str = "Voice notes";
/// The conversation every library has.
pub const INBOX: &str = "Inbox";
pub const AUDIO_DIR: &str = "audio";
pub const PHOTO_DIR: &str = "photos";
/// Shorter voice notes are dropped (AUD-07 edge case).
pub const MIN_MS: u64 = 500;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum VoiceKind {
    Voice,
    Text,
    Photo,
}

impl VoiceKind {
    fn as_str(self) -> &'static str {
        match self {
            VoiceKind::Voice => "voice",
            VoiceKind::Text => "text",
            VoiceKind::Photo => "photo",
        }
    }

    fn parse(s: &str) -> Option<Self> {
        match s {
            "voice" => Some(VoiceKind::Voice),
            "text" => Some(VoiceKind::Text),
            "photo" => Some(VoiceKind::Photo),
            _ => None,
        }
    }
}

/// How the transcript of a voice note stands.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TranscriptState {
    /// No transcript and nothing queued.
    None,
    Queued,
    Running,
    /// "Transcription is waiting for a speech model".
    WaitingModel,
    Paused,
    NoSpeech,
    Done,
    Failed,
}

impl From<JobState> for TranscriptState {
    fn from(s: JobState) -> Self {
        match s {
            JobState::Queued => TranscriptState::Queued,
            JobState::WaitingModel => TranscriptState::WaitingModel,
            JobState::Running => TranscriptState::Running,
            JobState::Paused => TranscriptState::Paused,
            JobState::Done => TranscriptState::Done,
            JobState::NoSpeech => TranscriptState::NoSpeech,
            JobState::Failed => TranscriptState::Failed,
        }
    }
}

/// A conversation in the sidebar.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Conversation {
    /// Library path of the note.
    pub path: String,
    pub title: String,
    pub messages: u32,
    /// Time of the newest message, Unix ms (0 when empty).
    pub last_ms: i64,
}

/// One message of a conversation.
#[derive(Clone, Debug, PartialEq)]
pub struct VoiceMessage {
    pub id: String,
    pub kind: VoiceKind,
    /// Unix ms.
    pub at_ms: i64,
    /// The `###` line, the local time as it was written.
    pub heading: String,
    /// Library path of the audio, for a voice note.
    pub audio: Option<String>,
    /// Library path of the picture, for a photo.
    pub photo: Option<String>,
    pub duration_ms: u64,
    /// Language of the transcript, when known.
    pub lang: String,
    /// The model that made the transcript.
    pub model: String,
    /// The transcript, the typed text or the photo's caption.
    pub text: String,
    pub transcript: TranscriptState,
    /// Audio transcribed so far, while a job runs.
    pub done_ms: u64,
    /// Why transcription failed.
    pub message: String,
}

/// What the app needs to record a voice note.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct VoiceNoteStart {
    pub id: String,
    /// Absolute path to write ADTS frames to.
    pub chunk_path: PathBuf,
}

/// The voice note being recorded.
#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct VoiceSession {
    id: String,
    conversation: String,
    started_ms: i64,
    #[serde(skip)]
    chunk: PathBuf,
}

fn chunk_name(id: &str) -> String {
    format!(".{id}.aac.part")
}

fn journal_name(id: &str) -> String {
    format!(".{id}.part.json")
}

/// RFC 3339 UTC with milliseconds.
fn at_value(ms: i64) -> String {
    DateTime::<Utc>::from_timestamp_millis(ms)
        .unwrap_or_default()
        .to_rfc3339_opts(chrono::SecondsFormat::Millis, true)
}

fn parse_at(v: &str) -> i64 {
    DateTime::parse_from_rfc3339(v).map_or(0, |d| d.timestamp_millis())
}

/// "Oct 25, 2026, 09:14" in the device's time zone.
fn heading(ms: i64) -> String {
    DateTime::<Utc>::from_timestamp_millis(ms)
        .unwrap_or_default()
        .with_timezone(&Local)
        .format("%b %-d, %Y, %H:%M")
        .to_string()
}

/// "2026-10-25 091402", the file name of a voice note.
fn file_stem(ms: i64) -> String {
    DateTime::<Utc>::from_timestamp_millis(ms)
        .unwrap_or_default()
        .with_timezone(&Local)
        .format("%Y-%m-%d %H%M%S")
        .to_string()
}

fn new_id() -> String {
    format!("v_{}", ulid::Ulid::generate())
}

fn inbox_path() -> String {
    format!("{VOICE_DIR}/{INBOX}.md")
}

fn is_conversation(path: &str) -> bool {
    paths::parent(path) == VOICE_DIR && path.ends_with(".md")
}

impl Library {
    /// Makes the folders on the way to `folder` with ids derived from
    /// their path, so two devices that make them offline make the same
    /// ones. The tree lock is held.
    fn make_voice_folders(&self, folder: &str) -> Result<()> {
        let mut path = String::new();
        for part in folder.split('/') {
            path = paths::join(&path, part);
            let abs = paths::fs_path(self.root(), &path);
            if abs.is_dir() {
                if self.tree().id_at(&path).is_none() {
                    let _ = self.id_locked(&path);
                }
                continue;
            }
            fs::create_dir_all(&abs).at(&abs)?;
            let id = match self.tree().id_at(&path) {
                Some(id) => id.clone(),
                None => crate::daily::derived_id(self.id(), &path),
            };
            self.register_new_with_id(&path, ItemKind::Folder, &id)?;
        }
        Ok(())
    }

    /// The Inbox conversation, made the first time (with a derived id and
    /// a fixed first update, like a daily note, so two devices that make
    /// it offline end up with one).
    pub fn voice_inbox(&self) -> Result<String> {
        let rel = inbox_path();
        if self.item(&rel).is_ok() {
            return Ok(rel);
        }
        let _guard = self.lock_tree();
        if self.tree().id_at(&rel).is_some() {
            let _ = self.apply_tree(&Default::default());
            if self.item(&rel).is_ok() {
                return Ok(rel);
            }
        }
        self.make_voice_folders(VOICE_DIR)?;
        let id = crate::daily::derived_id(self.id(), &rel);
        let doc_id = note_doc_id(&id);
        {
            let state = DocState::load(self.log(), doc_id.clone(), |doc| {
                doc.get_or_insert_text("body");
                doc.get_or_insert_map("meta");
            })?;
            let first = crate::daily::initial_update(&format!("# {INBOX}\n"));
            let update = yrs::Update::decode_v1(&first).map_err(|e| Error::Crdt {
                doc: doc_id.clone(),
                message: format!("cannot decode the first update: {e}"),
            })?;
            state
                .doc
                .transact_mut_with(origin::IMPORT)
                .apply_update(update)
                .map_err(|e| Error::Crdt {
                    doc: doc_id.clone(),
                    message: format!("cannot apply the first update: {e}"),
                })?;
            state.flush(self.log())?;
        }
        let abs = paths::fs_path(self.root(), &rel);
        let note = Note::open(
            std::sync::Arc::clone(self.log()),
            doc_id,
            rel.clone(),
            abs,
            self.save_hook(),
        )?;
        note.save()?;
        drop(note);
        self.register_new_with_id(&rel, ItemKind::Note, &id)?;
        drop(_guard);
        self.index_refresh(&[rel.as_str()]);
        self.notify(ChangeKind::Tree, None);
        Ok(rel)
    }

    /// The conversations, Inbox first, then the most recent.
    pub fn voice_conversations(&self) -> Result<Vec<Conversation>> {
        let inbox = self.voice_inbox()?;
        let mut out = Vec::new();
        for item in self.list_folder(VOICE_DIR, SortOrder::default())? {
            if item.kind != ItemKind::Note || !item.path.ends_with(".md") {
                continue;
            }
            let text = self.current_text(&item.path).unwrap_or_default();
            let blocks = voicefile::parse(&text);
            let last_ms = blocks
                .iter()
                .filter_map(|b| b.attr("at"))
                .map(parse_at)
                .max()
                .unwrap_or(0);
            out.push(Conversation {
                title: item.name.clone(),
                messages: blocks
                    .iter()
                    .filter(|b| VoiceKind::parse(&b.kind).is_some())
                    .count() as u32,
                last_ms,
                path: item.path,
            });
        }
        out.sort_by(|a, b| {
            (b.path == inbox)
                .cmp(&(a.path == inbox))
                .then(b.last_ms.cmp(&a.last_ms))
                .then(a.title.cmp(&b.title))
        });
        Ok(out)
    }

    /// A new conversation, for example per course or project.
    pub fn create_voice_conversation(&self, title: &str) -> Result<Conversation> {
        if title.trim().is_empty() {
            return Err(Error::InvalidArgument("a conversation needs a name".into()));
        }
        self.voice_inbox()?;
        let item = self.create_note(VOICE_DIR, title)?;
        Ok(Conversation {
            path: item.path,
            title: item.name,
            messages: 0,
            last_ms: 0,
        })
    }

    fn check_conversation(&self, path: &str) -> Result<String> {
        let rel = paths::normalize(path)?;
        if !is_conversation(&rel) {
            return Err(Error::InvalidArgument(format!(
                "{rel} is not a voice notes conversation"
            )));
        }
        if !paths::fs_path(self.root(), &rel).is_file() {
            return Err(Error::NotFound(format!("conversation {rel}")));
        }
        Ok(rel)
    }

    /// The messages of a conversation, oldest first.
    pub fn voice_messages(&self, conversation: &str) -> Result<Vec<VoiceMessage>> {
        let rel = self.check_conversation(conversation)?;
        let text = self.current_text(&rel)?;
        let jobs = self.speech_jobs();
        let mut out: Vec<VoiceMessage> = voicefile::parse(&text)
            .iter()
            .filter_map(|b| self.message_of(&rel, b, &jobs))
            .collect();
        out.sort_by_key(|m| m.at_ms);
        Ok(out)
    }

    fn message_of(&self, conversation: &str, b: &Block, jobs: &[Job]) -> Option<VoiceMessage> {
        let kind = VoiceKind::parse(&b.kind)?;
        let folder = paths::parent(conversation);
        let target = b
            .embed
            .as_deref()
            .map(|e| e.split('|').next().unwrap_or(e).trim())
            .and_then(|e| paths::normalize(&paths::join(folder, e)).ok());
        let (audio, photo) = match kind {
            VoiceKind::Voice => (target, None),
            VoiceKind::Photo => (None, target),
            VoiceKind::Text => (None, None),
        };
        let mut msg = VoiceMessage {
            id: b.id().to_owned(),
            kind,
            at_ms: b.attr("at").map_or(0, parse_at),
            heading: b.heading.clone(),
            duration_ms: b
                .attr("dur")
                .and_then(|d| d.parse::<f64>().ok())
                .map_or(0, |s| (s * 1000.0).round().max(0.0) as u64),
            lang: b.attr("lang").unwrap_or_default().to_owned(),
            model: b.attr("model").unwrap_or_default().to_owned(),
            text: b.text.clone(),
            transcript: TranscriptState::None,
            done_ms: 0,
            message: String::new(),
            audio,
            photo,
        };
        if let Some(audio) = &msg.audio {
            if let Some(job) = jobs.iter().rev().find(|j| &j.audio == audio) {
                msg.transcript = job.state.into();
                msg.done_ms = job.done_ms;
                msg.message = job.message.clone();
            } else if let Ok(Some(s)) = sidecar::read(&paths::fs_path(self.root(), audio)) {
                msg.transcript = match (s.complete, s.transcript.cues.is_empty()) {
                    (true, true) => TranscriptState::NoSpeech,
                    (true, false) => TranscriptState::Done,
                    (false, _) => TranscriptState::Paused,
                };
            }
        }
        Some(msg)
    }

    /// The title of the conversation that holds the voice note `audio`.
    pub(crate) fn voice_conversation_of(&self, audio: &str) -> Option<String> {
        self.find_voice_message(audio)
            .map(|(conv, _)| paths::name(&conv).trim_end_matches(".md").to_owned())
    }

    /// The conversation and block of the voice note with audio `audio`.
    fn find_voice_message(&self, audio: &str) -> Option<(String, Block)> {
        if paths::parent(audio) != paths::join(VOICE_DIR, AUDIO_DIR) {
            return None;
        }
        let items = self.list_folder(VOICE_DIR, SortOrder::default()).ok()?;
        for item in items {
            if !is_conversation(&item.path) {
                continue;
            }
            let text = self.current_text(&item.path).unwrap_or_default();
            for b in voicefile::parse(&text) {
                let Some(e) = &b.embed else { continue };
                let target = paths::normalize(&paths::join(VOICE_DIR, e)).unwrap_or_default();
                if target == audio {
                    return Some((item.path.clone(), b));
                }
            }
        }
        None
    }

    fn edit_block(
        &self,
        conversation: &str,
        id: &str,
        f: impl FnOnce(&mut Block),
    ) -> Result<Block> {
        let mut found: Option<Block> = None;
        self.edit_text(conversation, |text| {
            let mut b = voicefile::parse(text).into_iter().find(|b| b.id() == id)?;
            f(&mut b);
            let new = voicefile::replace(text, id, &b);
            found = Some(b);
            new
        })?;
        found.ok_or_else(|| Error::NotFound(format!("message {id}")))
    }

    fn add_block(&self, conversation: &str, block: &Block) -> Result<VoiceMessage> {
        self.edit_text(conversation, |text| Some(voicefile::insert(text, block)))?;
        let jobs = self.speech_jobs();
        self.message_of(conversation, block, &jobs)
            .ok_or_else(|| Error::InvalidArgument("not a message".into()))
    }

    /// Starts recording a voice note into `conversation`. Only one
    /// recording runs on a device, notebook or voice note.
    pub fn start_voice_note(&self, conversation: &str) -> Result<VoiceNoteStart> {
        let rel = self.check_conversation(conversation)?;
        if self.recorder.active_id().is_some() {
            return Err(Error::InvalidArgument(
                "a recording is running; stop it first".into(),
            ));
        }
        let mut slot = self.speech.voice.lock().unwrap_or_else(|e| e.into_inner());
        if slot.is_some() {
            return Err(Error::InvalidArgument(
                "a voice note is being recorded".into(),
            ));
        }
        let audio_rel = paths::join(VOICE_DIR, AUDIO_DIR);
        {
            let _guard = self.lock_tree();
            self.make_voice_folders(&audio_rel)?;
        }
        let dir = paths::fs_path(self.root(), &audio_rel);
        let id = new_id();
        let session = VoiceSession {
            id: id.clone(),
            conversation: rel,
            started_ms: now_ms(),
            chunk: dir.join(chunk_name(&id)),
        };
        let journal = serde_json::to_vec(&session).unwrap_or_default();
        write_atomic(&dir.join(journal_name(&id)), &journal)?;
        let start = VoiceNoteStart {
            id,
            chunk_path: session.chunk.clone(),
        };
        *slot = Some(session);
        Ok(start)
    }

    /// Whether a voice note is being recorded.
    pub fn voice_note_recording(&self) -> bool {
        self.speech
            .voice
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .is_some()
    }

    /// Stops the voice note: the frames become an M4A and the message is
    /// added. A note under half a second is dropped and gives `None`. The
    /// app closes its chunk file first.
    pub fn finish_voice_note(&self) -> Result<Option<VoiceMessage>> {
        let session = self
            .speech
            .voice
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .take()
            .ok_or_else(|| Error::InvalidArgument("no voice note is being recorded".into()))?;
        self.finish_session(&session)
    }

    /// Stops the voice note and throws it away (swipe to cancel).
    pub fn cancel_voice_note(&self) -> Result<()> {
        let session = self
            .speech
            .voice
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .take()
            .ok_or_else(|| Error::InvalidArgument("no voice note is being recorded".into()))?;
        discard_session(&session)
    }

    fn finish_session(&self, session: &VoiceSession) -> Result<Option<VoiceMessage>> {
        let dir = session
            .chunk
            .parent()
            .map(PathBuf::from)
            .unwrap_or_default();
        let bytes = match fs::read(&session.chunk) {
            Ok(b) => b,
            Err(e) if e.kind() == ErrorKind::NotFound => Vec::new(),
            Err(e) => return Err(e).at(&session.chunk),
        };
        let stream = adts::parse(&bytes, false)?;
        let config = match stream.config {
            Some(c) if !stream.frames.is_empty() => c,
            _ => {
                discard_session(session)?;
                return Ok(None);
            }
        };
        let duration =
            stream.frames.len() as u64 * adts::FRAME_SAMPLES * 1000 / u64::from(config.rate.max(1));
        if duration < MIN_MS {
            discard_session(session)?;
            return Ok(None);
        }
        let sizes: Vec<u32> = stream.frames.iter().map(|f| f.len as u32).collect();
        let payload: u64 = sizes.iter().map(|s| u64::from(*s)).sum();
        let bitrate = (payload * 8 * 1000 / duration.max(1)) as u32;
        let mut out = mp4::header(&config, bitrate.max(1), &sizes)?;
        for f in &stream.frames {
            out.extend_from_slice(&bytes[f.start..f.start + f.len]);
        }
        let name = {
            let _guard = self.lock_tree();
            let audio_rel = paths::join(VOICE_DIR, AUDIO_DIR);
            self.make_voice_folders(&audio_rel)?;
            let name = unique_name(&dir, &file_stem(session.started_ms), ".m4a")?;
            let abs = dir.join(&name);
            let tmp = dir.join(format!(".{name}.inkstead-tmp"));
            {
                let mut file = fs::File::create(&tmp).at(&tmp)?;
                file.write_all(&out).at(&tmp)?;
                file.sync_all().at(&tmp)?;
            }
            fs::rename(&tmp, &abs).at(&abs)?;
            let rel = paths::join(&audio_rel, &name);
            self.register_new(&rel, ItemKind::File, None)?;
            self.log().wrote_file(&abs, &out);
            name
        };
        discard_session(session)?;
        self.notify(ChangeKind::Tree, None);
        let block = Block {
            kind: VoiceKind::Voice.as_str().to_owned(),
            attrs: vec![
                ("id".into(), session.id.clone()),
                ("at".into(), at_value(session.started_ms)),
                ("dur".into(), format!("{:.1}", duration as f64 / 1000.0)),
            ],
            heading: heading(session.started_ms),
            embed: Some(format!("{AUDIO_DIR}/{name}")),
            text: String::new(),
            start: 0,
            end: 0,
        };
        self.add_block(&session.conversation, &block).map(Some)
    }

    /// Finishes voice notes a crash left behind (at launch, with
    /// `repair_recordings`). Returns the messages that were added.
    pub fn repair_voice_notes(&self) -> Result<Vec<VoiceMessage>> {
        let dir = paths::fs_path(self.root(), &paths::join(VOICE_DIR, AUDIO_DIR));
        let Ok(entries) = fs::read_dir(&dir) else {
            return Ok(Vec::new());
        };
        let active = self
            .speech
            .voice
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .as_ref()
            .map(|s| s.id.clone());
        let mut out = Vec::new();
        for e in entries.filter_map(|e| e.ok()) {
            let name = e.file_name().to_string_lossy().into_owned();
            let Some(id) = name
                .strip_prefix('.')
                .and_then(|n| n.strip_suffix(".part.json"))
            else {
                continue;
            };
            if active.as_deref() == Some(id) {
                continue;
            }
            let session: Option<VoiceSession> = fs::read(e.path())
                .ok()
                .and_then(|b| serde_json::from_slice(&b).ok());
            let Some(mut session) = session.filter(|s: &VoiceSession| s.id == id) else {
                let _ = fs::remove_file(e.path());
                continue;
            };
            session.chunk = dir.join(chunk_name(id));
            if self.check_conversation(&session.conversation).is_err() {
                session.conversation = self.voice_inbox()?;
            }
            if let Some(m) = self.finish_session(&session)? {
                out.push(m);
            }
        }
        Ok(out)
    }

    /// Adds a typed message.
    pub fn add_voice_text(&self, conversation: &str, text: &str) -> Result<VoiceMessage> {
        let rel = self.check_conversation(conversation)?;
        let text = text.trim();
        if text.is_empty() {
            return Err(Error::InvalidArgument("the message is empty".into()));
        }
        let at = now_ms();
        let block = Block {
            kind: VoiceKind::Text.as_str().to_owned(),
            attrs: vec![("id".into(), new_id()), ("at".into(), at_value(at))],
            heading: heading(at),
            embed: None,
            text: text.to_owned(),
            start: 0,
            end: 0,
        };
        self.add_block(&rel, &block)
    }

    /// Adds a photo (copied into `Voice notes/photos/`) with an optional
    /// caption.
    pub fn add_voice_photo(
        &self,
        conversation: &str,
        source: &std::path::Path,
        caption: &str,
    ) -> Result<VoiceMessage> {
        let rel = self.check_conversation(conversation)?;
        if !source.is_file() {
            return Err(Error::NotFound(format!("{}", source.display())));
        }
        let photos = paths::join(VOICE_DIR, PHOTO_DIR);
        {
            let _guard = self.lock_tree();
            self.make_voice_folders(&photos)?;
        }
        let at = now_ms();
        let ext = source
            .extension()
            .map(|e| e.to_string_lossy().to_lowercase())
            .unwrap_or_else(|| "jpg".into());
        let item = {
            // `import_file` names the copy after the source; give it the
            // time instead.
            let staged = std::env::temp_dir().join(format!("{}.{ext}", file_stem(at)));
            fs::copy(source, &staged).at(&staged)?;
            let item = self.import_file(&staged.to_string_lossy(), &photos);
            let _ = fs::remove_file(&staged);
            item?
        };
        let embed = paths::relative(VOICE_DIR, &item.path);
        let block = Block {
            kind: VoiceKind::Photo.as_str().to_owned(),
            attrs: vec![("id".into(), new_id()), ("at".into(), at_value(at))],
            heading: heading(at),
            embed: Some(embed),
            text: caption.trim().to_owned(),
            start: 0,
            end: 0,
        };
        self.add_block(&rel, &block)
    }

    /// Changes a message's text: the transcript of a voice note (its word
    /// times are kept, see [`super::transcript::Transcript::edit_all`]),
    /// the typed text or a caption.
    pub fn edit_voice_message(
        &self,
        conversation: &str,
        id: &str,
        text: &str,
    ) -> Result<VoiceMessage> {
        let rel = self.check_conversation(conversation)?;
        let text = text.trim().to_owned();
        let block = self.edit_block(&rel, id, |b| b.text = text.clone())?;
        let jobs = self.speech_jobs();
        let msg = self
            .message_of(&rel, &block, &jobs)
            .ok_or_else(|| Error::NotFound(format!("message {id}")))?;
        if let Some(audio) = &msg.audio {
            let abs = paths::fs_path(self.root(), audio);
            if let Some(mut stored) = sidecar::read(&abs)? {
                stored.transcript.edit_all(&text);
                sidecar::write(&abs, &stored)?;
                self.notify(ChangeKind::Document, Some(audio.clone()));
            }
        }
        Ok(msg)
    }

    /// Deletes a message; its audio or photo goes to the trash and the
    /// transcript files are removed.
    pub fn delete_voice_message(&self, conversation: &str, id: &str) -> Result<()> {
        let rel = self.check_conversation(conversation)?;
        let text = self.current_text(&rel)?;
        let jobs = self.speech_jobs();
        let msg = voicefile::parse(&text)
            .iter()
            .find(|b| b.id() == id)
            .and_then(|b| self.message_of(&rel, b, &jobs))
            .ok_or_else(|| Error::NotFound(format!("message {id}")))?;
        self.edit_text(&rel, |t| voicefile::remove(t, id))?;
        if let Some(audio) = &msg.audio {
            for j in jobs.iter().filter(|j| &j.audio == audio) {
                self.cancel_speech_job(&j.id);
            }
            sidecar::remove(&paths::fs_path(self.root(), audio))?;
        }
        for file in msg.audio.iter().chain(msg.photo.iter()) {
            if self.item(file).is_ok() {
                self.trash_item(file)?;
            }
        }
        Ok(())
    }

    /// "Move to note" (AUD-07): the audio embed and transcript (or the
    /// text, or the photo) go to the end of `note`, or of a new note named
    /// `new_title` in the library root when `note` is `None`, and the
    /// message leaves the conversation. Returns the note's path.
    pub fn move_voice_message(
        &self,
        conversation: &str,
        id: &str,
        note: Option<&str>,
        new_title: &str,
    ) -> Result<String> {
        let rel = self.check_conversation(conversation)?;
        let jobs = self.speech_jobs();
        let text = self.current_text(&rel)?;
        let msg = voicefile::parse(&text)
            .iter()
            .find(|b| b.id() == id)
            .and_then(|b| self.message_of(&rel, b, &jobs))
            .ok_or_else(|| Error::NotFound(format!("message {id}")))?;
        let target = match note {
            Some(n) => paths::normalize(n)?,
            None => {
                let title = if new_title.trim().is_empty() {
                    msg.heading.clone()
                } else {
                    new_title.trim().to_owned()
                };
                self.create_note("", &title)?.path
            }
        };
        let mut piece = String::new();
        for file in msg.audio.iter().chain(msg.photo.iter()) {
            piece.push_str(&format!("![[{file}]]\n"));
        }
        if !msg.text.is_empty() {
            if !piece.is_empty() {
                piece.push('\n');
            }
            piece.push_str(&msg.text);
            piece.push('\n');
        }
        self.edit_text(&target, |t| {
            let mut out = t.trim_end().to_owned();
            if !out.is_empty() {
                out.push_str("\n\n");
            }
            out.push_str(&piece);
            Some(out)
        })?;
        self.edit_text(&rel, |t| voicefile::remove(t, id))?;
        Ok(target)
    }

    /// Puts a finished transcript into its voice note message (when the
    /// message's text was not typed over), with its language and model.
    pub(crate) fn voice_transcript_done(&self, audio: &str, stored: &Stored) -> Result<()> {
        let Some((conv, block)) = self.find_voice_message(audio) else {
            return Ok(());
        };
        let text = stored.transcript.plain_text(2000);
        let lang = stored
            .transcript
            .cues
            .iter()
            .find_map(|c| c.lang.clone())
            .unwrap_or_default();
        let model = stored.transcript.meta.model.clone();
        self.edit_block(&conv, block.id(), |b| {
            b.text = text;
            if !lang.is_empty() {
                b.set_attr("lang", &lang);
            }
            if !model.is_empty() {
                b.set_attr("model", &model);
            }
        })?;
        Ok(())
    }
}

fn discard_session(session: &VoiceSession) -> Result<()> {
    let dir = session
        .chunk
        .parent()
        .map(PathBuf::from)
        .unwrap_or_default();
    for p in [session.chunk.clone(), dir.join(journal_name(&session.id))] {
        match fs::remove_file(&p) {
            Ok(()) => {}
            Err(e) if e.kind() == ErrorKind::NotFound => {}
            Err(e) => return Err(e).at(&p),
        }
    }
    Ok(())
}
