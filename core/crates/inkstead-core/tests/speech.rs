// SPDX-License-Identifier: GPL-3.0-or-later

//! M5: voice notes (AUD-07), the transcription queue (AUD-08), speech
//! models (AUD-09), speakers (AUD-10) and transcripts (AUD-11), through the
//! library with a stand-in speech engine.

use std::fs;
use std::path::Path;
use std::sync::atomic::{AtomicUsize, Ordering};

use inkstead_core::speech::{
    EngineInfo, EngineSegment, Format, JobOptions, JobState, Piece, SpeakerDiarizer, SpeechEngine,
    SpeechRequest, TranscriptState, Turn, VoiceKind, voicefile,
};
use inkstead_core::{
    Color, InkPoint, Library, NotebookId, OpenOptions, SortOrder, StrokeStyle, Tool,
};

const TONE: &[u8] = include_bytes!("fixtures/tone.aac");

struct Setup {
    dir: tempfile::TempDir,
    data: tempfile::TempDir,
    lib: Library,
}

fn setup() -> Setup {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    Setup { dir, data, lib }
}

impl Setup {
    /// Puts a stand-in for a downloaded model in the model folder.
    fn install_model(&self) {
        let dir = self.data.path().join("models/whisper");
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join("ggml-small-q5_1.bin"), b"model").unwrap();
        fs::write(
            dir.join("models.json"),
            r#"{"format":"inkstead-models/1","models":{"small-q5_1":{"version":"1","file":"ggml-small-q5_1.bin","sha256":"00","size":5,"installedMs":0,"lastUsedMs":0}}}"#,
        )
        .unwrap();
    }

    fn voice_note(
        &self,
        conversation: &str,
        audio: &[u8],
    ) -> Option<inkstead_core::speech::VoiceMessage> {
        let start = self.lib.start_voice_note(conversation).unwrap();
        fs::write(&start.chunk_path, audio).unwrap();
        self.lib.finish_voice_note().unwrap()
    }

    /// Writes the decoded audio of a job: a tone, a pause and a tone.
    fn decode(&self, job: &str) {
        let input = self.lib.speech_job_input(job).unwrap();
        assert!(input.audio_file.is_file());
        write_pcm(&input.pcm_file, &[(1.5, true), (1.0, false), (1.0, true)]);
    }
}

fn write_pcm(path: &Path, parts: &[(f64, bool)]) {
    let mut bytes = Vec::new();
    for &(secs, loud) in parts {
        for i in 0..(secs * 16_000.0) as usize {
            let v = if loud {
                ((i as f64) * 2.0 * std::f64::consts::PI * 300.0 / 16_000.0).sin() * 9000.0
            } else {
                0.0
            };
            bytes.extend_from_slice(&(v as i16).to_le_bytes());
        }
    }
    fs::write(path, bytes).unwrap();
}

/// Says "Hello there." in the first half of each piece and "General
/// Kenobi." in the second; with `loops` it adds a repetition loop.
struct FakeEngine {
    calls: AtomicUsize,
    loops: bool,
}

fn pieces(words: &[&str], from: u64, step: u64) -> Vec<Piece> {
    words
        .iter()
        .enumerate()
        .map(|(i, w)| Piece {
            text: format!(" {w}"),
            from_ms: from + i as u64 * step,
            to_ms: from + (i as u64 + 1) * step,
            p: 0.9,
        })
        .collect()
}

impl SpeechEngine for FakeEngine {
    fn info(&self) -> EngineInfo {
        EngineInfo {
            id: "fake".into(),
            version: "1".into(),
        }
    }

    fn transcribe(
        &self,
        samples: &[f32],
        request: &SpeechRequest<'_>,
    ) -> Result<Vec<EngineSegment>, String> {
        self.calls.fetch_add(1, Ordering::SeqCst);
        // Empty for the system recognizer, which needs no model file.
        assert!(
            request.model_path.as_os_str().is_empty()
                || request.model_path.ends_with("ggml-small-q5_1.bin")
        );
        let len = samples.len() as u64 / 16;
        let half = len / 2;
        let mut out = vec![
            EngineSegment {
                from_ms: 0,
                to_ms: half,
                lang: "en".into(),
                pieces: pieces(&["Hello", "there."], 0, 300),
                avg_logprob: -0.2,
                no_speech: 0.0,
                approximate: false,
            },
            EngineSegment {
                from_ms: half + 100,
                to_ms: len,
                lang: "nl".into(),
                pieces: pieces(&["General", "Kenobi."], half + 100, 300),
                avg_logprob: -0.3,
                no_speech: 0.0,
                approximate: false,
            },
        ];
        if self.loops {
            out.push(EngineSegment {
                from_ms: len - 10,
                to_ms: len,
                lang: "en".into(),
                pieces: pieces(&["Thank you."; 30], len - 10, 0),
                avg_logprob: -0.2,
                no_speech: 0.0,
                approximate: false,
            });
        }
        Ok(out)
    }
}

fn engine() -> FakeEngine {
    FakeEngine {
        calls: AtomicUsize::new(0),
        loops: false,
    }
}

/// Speaker 7 until 2 s, then speaker 3.
struct FakeDiarizer;

impl SpeakerDiarizer for FakeDiarizer {
    fn diarize(&self, samples: &[f32], speakers: u32) -> Result<Vec<Turn>, String> {
        assert_eq!(speakers, 0);
        let end = samples.len() as u64 / 16;
        Ok(vec![
            Turn {
                from_ms: 0,
                to_ms: 2000,
                speaker: 7,
            },
            Turn {
                from_ms: 2000,
                to_ms: end,
                speaker: 3,
            },
        ])
    }
}

#[test]
fn voice_notes_are_messages_with_audio_and_a_transcript() {
    let s = setup();
    let convs = s.lib.voice_conversations().unwrap();
    assert_eq!(convs.len(), 1);
    assert_eq!(convs[0].path, "Voice notes/Inbox.md");
    assert_eq!(convs[0].title, "Inbox");
    let inbox = convs[0].path.clone();

    let msg = s.voice_note(&inbox, TONE).unwrap();
    assert_eq!(msg.kind, VoiceKind::Voice);
    assert!(msg.id.starts_with("v_"));
    let audio = msg.audio.clone().unwrap();
    assert!(
        audio.starts_with("Voice notes/audio/") && audio.ends_with(".m4a"),
        "{audio}"
    );
    assert!(msg.duration_ms > 1000, "{}", msg.duration_ms);
    assert!(s.dir.path().join(&audio).is_file());
    // No chunk or journal is left behind.
    let leftovers: Vec<String> = fs::read_dir(s.dir.path().join("Voice notes/audio"))
        .unwrap()
        .filter_map(|e| e.ok())
        .map(|e| e.file_name().to_string_lossy().into_owned())
        .filter(|n| n.starts_with('.'))
        .collect();
    assert!(leftovers.is_empty(), "{leftovers:?}");

    // The note is plain Markdown that other editors can read.
    let md = fs::read_to_string(s.dir.path().join(&inbox)).unwrap();
    assert!(
        md.starts_with("# Inbox\n\n<!-- inkstead:voice id=v_"),
        "{md}"
    );
    let name = audio.rsplit('/').next().unwrap();
    assert!(md.contains(&format!("![[audio/{name}]]")), "{md}");

    // No model yet: the job waits for one.
    let job = s
        .lib
        .queue_transcription(&audio, JobOptions::default(), true)
        .unwrap();
    assert_eq!(job.state, JobState::WaitingModel);
    let m = &s.lib.voice_messages(&inbox).unwrap()[0];
    assert_eq!(m.transcript, TranscriptState::WaitingModel);
    assert!(s.lib.next_speech_job().is_none());

    s.install_model();
    let next = s.lib.next_speech_job().unwrap();
    assert_eq!(next.id, job.id);
    // Not decoded yet.
    assert!(
        s.lib
            .run_speech_job(&job.id, Some(&engine()), None)
            .is_err()
    );
    s.decode(&job.id);
    let e = engine();
    let done = s.lib.run_speech_job(&job.id, Some(&e), None).unwrap();
    assert_eq!(done.state, JobState::Done, "{}", done.message);
    assert_eq!(e.calls.load(Ordering::SeqCst), 1);
    assert!(done.duration_ms >= 3400 && done.duration_ms <= 3600);

    let stored = s.lib.transcript(&audio).unwrap().unwrap();
    assert!(stored.complete);
    let texts: Vec<String> = stored.transcript.cues.iter().map(|c| c.text()).collect();
    assert_eq!(texts, ["Hello there.", "General Kenobi."]);
    assert_eq!(stored.transcript.cues[1].lang.as_deref(), Some("nl"));
    assert_eq!(stored.transcript.meta.model, "small-q5_1");
    // The decoded audio is removed afterwards.
    assert!(!s.lib.speech_job_input(&job.id).unwrap().pcm_file.exists());

    // The transcript is in the message, and the files sit next to the
    // audio, hidden from the listing.
    let m = &s.lib.voice_messages(&inbox).unwrap()[0];
    assert_eq!(m.transcript, TranscriptState::Done);
    assert_eq!(m.text, "Hello there. General Kenobi.");
    assert_eq!(m.lang, "en");
    assert_eq!(m.model, "small-q5_1");
    let stem = name.trim_end_matches(".m4a");
    let vtt = s.dir.path().join(format!("Voice notes/audio/{stem}.vtt"));
    assert!(
        fs::read_to_string(&vtt)
            .unwrap()
            .starts_with("WEBVTT\n\nNOTE inkstead engine=local")
    );
    let listed: Vec<String> = s
        .lib
        .list_folder("Voice notes/audio", SortOrder::default())
        .unwrap()
        .into_iter()
        .map(|i| i.name)
        .collect();
    assert_eq!(listed, [name.to_owned()]);

    // Editing the message keeps the word times.
    s.lib
        .edit_voice_message(&inbox, &m.id, "Hello there. General Grievous.")
        .unwrap();
    let after = s.lib.transcript(&audio).unwrap().unwrap();
    assert_eq!(after.transcript.cues[1].text(), "General Grievous.");
    assert_eq!(
        after.transcript.cues[1].words[1].at_ms,
        stored.transcript.cues[1].words[1].at_ms
    );
    // A second request for a finished transcript does no work.
    let again = s
        .lib
        .queue_transcription(&audio, JobOptions::default(), false)
        .unwrap();
    assert_eq!(again.state, JobState::Done);
}

#[test]
fn short_and_canceled_voice_notes_leave_nothing() {
    let s = setup();
    let inbox = s.lib.voice_inbox().unwrap();
    // A few frames: well under half a second.
    let short = inkstead_core::audio::adts::parse(TONE, false).unwrap();
    let cut = short.frames[5].start;
    assert!(s.voice_note(&inbox, &TONE[..cut]).is_none());
    let start = s.lib.start_voice_note(&inbox).unwrap();
    assert!(s.lib.start_voice_note(&inbox).is_err());
    fs::write(&start.chunk_path, TONE).unwrap();
    s.lib.cancel_voice_note().unwrap();
    assert!(!start.chunk_path.exists());
    assert!(s.lib.voice_messages(&inbox).unwrap().is_empty());
    assert_eq!(s.lib.voice_conversations().unwrap()[0].messages, 0);
}

#[test]
fn voice_notes_and_notebook_recordings_take_turns() {
    let s = setup();
    let inbox = s.lib.voice_inbox().unwrap();
    let book = s.lib.create_notebook("Biology").unwrap();
    let id = NotebookId::parse(&book.id).unwrap();
    s.lib.start_voice_note(&inbox).unwrap();
    assert!(s.lib.start_recording(&id, "", 64_000, None).is_err());
    s.lib.cancel_voice_note().unwrap();
    s.lib.start_recording(&id, "", 64_000, None).unwrap();
    assert!(s.lib.start_voice_note(&inbox).is_err());
    s.lib.cancel_recording().unwrap();
}

#[test]
fn a_crashed_voice_note_is_repaired() {
    let s = setup();
    let inbox = s.lib.voice_inbox().unwrap();
    let start = s.lib.start_voice_note(&inbox).unwrap();
    fs::write(&start.chunk_path, TONE).unwrap();
    drop(s.lib);
    let lib = Library::open_with(
        s.dir.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(s.data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    let repaired = lib.repair_voice_notes().unwrap();
    assert_eq!(repaired.len(), 1);
    assert_eq!(repaired[0].id, start.id);
    assert_eq!(lib.voice_messages(&inbox).unwrap().len(), 1);
    assert!(lib.repair_voice_notes().unwrap().is_empty());
}

#[test]
fn conversations_text_photos_moving_and_deleting() {
    let s = setup();
    let course = s.lib.create_voice_conversation("Biology").unwrap();
    assert_eq!(course.path, "Voice notes/Biology.md");
    let text = s
        .lib
        .add_voice_text(&course.path, "  Buy lab goggles ")
        .unwrap();
    assert_eq!(text.kind, VoiceKind::Text);
    assert_eq!(text.text, "Buy lab goggles");
    let pic = s.data.path().join("pic.png");
    fs::write(&pic, b"\x89PNG\r\n\x1a\nfake").unwrap();
    let photo = s.lib.add_voice_photo(&course.path, &pic, "Board").unwrap();
    assert_eq!(photo.kind, VoiceKind::Photo);
    let photo_path = photo.photo.clone().unwrap();
    assert!(
        photo_path.starts_with("Voice notes/photos/"),
        "{photo_path}"
    );
    assert!(s.dir.path().join(&photo_path).is_file());
    let voice = s.voice_note(&course.path, TONE).unwrap();

    let msgs = s.lib.voice_messages(&course.path).unwrap();
    assert_eq!(msgs.len(), 3);
    let convs = s.lib.voice_conversations().unwrap();
    assert_eq!(convs[0].title, "Inbox");
    assert_eq!(convs[1].messages, 3);

    // Move the typed message to a new note.
    let note = s
        .lib
        .move_voice_message(&course.path, &text.id, None, "Shopping")
        .unwrap();
    assert_eq!(note, "Shopping.md");
    let body = fs::read_to_string(s.dir.path().join(&note)).unwrap();
    assert!(body.ends_with("Buy lab goggles\n"), "{body}");
    // Move the voice note to that note: its audio embed goes along.
    s.lib
        .move_voice_message(&course.path, &voice.id, Some(&note), "")
        .unwrap();
    let body = fs::read_to_string(s.dir.path().join(&note)).unwrap();
    assert!(
        body.contains(&format!("![[{}]]", voice.audio.unwrap())),
        "{body}"
    );
    // Delete the photo: its file goes to the trash.
    s.lib.delete_voice_message(&course.path, &photo.id).unwrap();
    assert!(!s.dir.path().join(&photo_path).exists());
    assert!(s.lib.voice_messages(&course.path).unwrap().is_empty());
    let md = fs::read_to_string(s.dir.path().join(&course.path)).unwrap();
    assert!(voicefile::parse(&md).is_empty(), "{md}");
    assert!(s.lib.delete_voice_message(&course.path, &photo.id).is_err());
}

fn line(y: f64) -> Vec<InkPoint> {
    (0..20)
        .map(|i| InkPoint::new(40.0 + f64::from(i) * 5.0, y, i * 10))
        .collect()
}

#[test]
fn notebook_recordings_get_a_transcript_with_speakers() {
    let s = setup();
    s.install_model();
    let summary = s.lib.create_notebook("Biology").unwrap();
    let id = NotebookId::parse(&summary.id).unwrap();
    let book = s.lib.open_notebook_shared(&id).unwrap();
    let page = book.lock().unwrap().page_summaries()[0].id.clone();
    let start = s
        .lib
        .start_recording(&id, "Lecture", 64_000, Some(&page))
        .unwrap();
    let editor = book.lock().unwrap().open_editor(&page).unwrap();
    let stroke = {
        let mut ed = editor.lock().unwrap();
        let style = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0);
        let view = ed.add_stroke(style, line(100.0)).unwrap();
        ed.save().unwrap();
        view.id
    };
    fs::write(&start.chunk_path, TONE).unwrap();
    let rec = s.lib.stop_recording().unwrap().recording;
    let audio = format!("Biology.ink/audio/{}", rec.file);

    let options = JobOptions {
        speakers: true,
        ..JobOptions::default()
    };
    let job = s.lib.queue_transcription(&audio, options, false).unwrap();
    assert_eq!(job.state, JobState::Queued);
    s.decode(&job.id);
    let e = FakeEngine {
        calls: AtomicUsize::new(0),
        loops: true,
    };
    let done = s
        .lib
        .run_speech_job(&job.id, Some(&e), Some(&FakeDiarizer))
        .unwrap();
    assert_eq!(done.state, JobState::Done, "{}", done.message);

    let stored = s.lib.transcript(&audio).unwrap().unwrap();
    // The repetition loop is left out and kept aside.
    assert_eq!(stored.transcript.cues.len(), 2);
    assert_eq!(stored.filtered.len(), 1);
    assert_eq!(stored.filtered[0].reason, "repetition");
    let speakers: Vec<Option<&str>> = stored
        .transcript
        .cues
        .iter()
        .map(|c| c.speaker.as_deref())
        .collect();
    assert_eq!(speakers, [Some("S1"), Some("S2")]);
    // The notebook names the transcript.
    let named = book.lock().unwrap().recording(&rec.id).unwrap().transcript;
    assert_eq!(named, Some(format!("{}.vtt", rec.id)));

    // Name a speaker, fix a word, search and export.
    let t = s
        .lib
        .rename_transcript_speaker(&audio, "S1", "Teacher")
        .unwrap();
    assert_eq!(t.transcript.speaker_name("S1"), "Teacher");
    let vtt = fs::read_to_string(
        s.dir
            .path()
            .join(format!("Biology.ink/audio/{}.vtt", rec.id)),
    )
    .unwrap();
    assert!(vtt.contains("<v Teacher>"), "{vtt}");
    s.lib
        .edit_transcript_cue(&audio, 1, "General Obi-Wan.")
        .unwrap();
    let hits = s.lib.search_transcript(&audio, "obi").unwrap();
    assert_eq!(hits.len(), 1);
    assert_eq!(hits[0].cue, 1);
    let md = s
        .lib
        .export_transcript(&audio, Format::Markdown, 2000)
        .unwrap();
    assert!(md.starts_with(&format!("[[{audio}#t=")), "{md}");
    assert!(md.contains("**Teacher:** Hello there."), "{md}");
    let srt = s.lib.export_transcript(&audio, Format::Srt, 2000).unwrap();
    assert!(srt.starts_with("1\n00:00:0"), "{srt}");
    s.lib.assign_transcript_speaker(&audio, 1, "S1").unwrap();
    let t = s.lib.transcript(&audio).unwrap().unwrap();
    assert_eq!(t.transcript.cues[1].speaker.as_deref(), Some("S1"));

    // The lasso's strokes give the stretch of audio written meanwhile.
    let span = editor
        .lock()
        .unwrap()
        .audio_span(&[stroke.to_string()], &rec.id)
        .unwrap();
    assert!(span.1 >= span.0 + 190, "{span:?}");

    // Speakers again on their own.
    let only = JobOptions {
        speakers_only: true,
        ..JobOptions::default()
    };
    let job = s.lib.queue_transcription(&audio, only, true).unwrap();
    s.decode(&job.id);
    let done = s
        .lib
        .run_speech_job(&job.id, None, Some(&FakeDiarizer))
        .unwrap();
    assert_eq!(done.state, JobState::Done, "{}", done.message);
    assert_eq!(
        s.lib
            .transcript(&audio)
            .unwrap()
            .unwrap()
            .transcript
            .speaker_name("S1"),
        "Speaker 1"
    );

    // Deleting the recording takes its transcript to the trash.
    s.lib.delete_recording(&id, &rec.id, false).unwrap();
    assert!(
        !s.dir
            .path()
            .join(format!("Biology.ink/audio/{}.vtt", rec.id))
            .exists()
    );
    assert!(
        !s.dir
            .path()
            .join(format!("Biology.ink/audio/{}.transcript.json", rec.id))
            .exists()
    );
}

#[test]
fn jobs_pause_resume_and_cancel() {
    let s = setup();
    s.install_model();
    let inbox = s.lib.voice_inbox().unwrap();
    let audio = s.voice_note(&inbox, TONE).unwrap().audio.unwrap();
    let job = s
        .lib
        .queue_transcription(&audio, JobOptions::default(), false)
        .unwrap();
    s.decode(&job.id);
    s.lib.pause_speech_jobs();
    assert!(s.lib.next_speech_job().is_none());
    let paused = s
        .lib
        .run_speech_job(&job.id, Some(&engine()), None)
        .unwrap();
    assert_eq!(paused.state, JobState::Paused);
    s.lib.resume_speech_jobs();
    assert_eq!(s.lib.next_speech_job().unwrap().state, JobState::Queued);
    s.lib.cancel_speech_job(&job.id);
    assert!(s.lib.speech_jobs().is_empty());
    assert!(s.lib.next_speech_job().is_none());
    // Without an engine of its own, a build without whisper.cpp says so.
    if !inkstead_core::speech::built_in_engine() {
        let job = s
            .lib
            .queue_transcription(&audio, JobOptions::default(), false)
            .unwrap();
        s.decode(&job.id);
        let failed = s.lib.run_speech_job(&job.id, None, None).unwrap();
        assert_eq!(failed.state, JobState::Failed);
        assert!(failed.message.contains("not part of this build"));
    }
}

#[test]
fn models_follow_the_device_and_need_a_manifest() {
    let s = setup();
    let models = s.lib.speech_models(3000);
    assert_eq!(models.len(), 7);
    let turbo = models
        .iter()
        .find(|m| m.entry.id == "large-v3-turbo-q5_0")
        .unwrap();
    assert!(!turbo.fits && !turbo.recommended);
    assert!(
        models
            .iter()
            .all(|m| m.manifest.is_none() && m.installed.is_none())
    );
    // Without a manifest nothing can be downloaded.
    assert!(
        s.lib
            .download_speech_model("small-q5_1", 3000, None)
            .is_err()
    );
    assert!(
        s.lib
            .download_speech_model("large-v3-turbo-q5_0", 3000, None)
            .is_err()
    );
    s.install_model();
    let small = s
        .lib
        .speech_models(3000)
        .into_iter()
        .find(|m| m.entry.id == "small-q5_1")
        .unwrap();
    assert!(small.installed.is_some() && small.recommended && small.unused);
    s.lib.delete_speech_model("small-q5_1").unwrap();
    assert!(s.lib.speech_model_file("small-q5_1").is_none());
    assert!(
        !s.data
            .path()
            .join("models/whisper/ggml-small-q5_1.bin")
            .exists()
    );
}

#[test]
fn the_system_recognizer_needs_no_model_file() {
    let s = setup();
    let inbox = s.lib.voice_inbox().unwrap();
    let audio = s.voice_note(&inbox, TONE).unwrap().audio.unwrap();
    let system = || JobOptions {
        model: "system".into(),
        ..JobOptions::default()
    };
    let job = s.lib.queue_transcription(&audio, system(), true).unwrap();
    assert_eq!(job.state, JobState::Queued);
    s.decode(&job.id);
    // Only the app can run it.
    let failed = s.lib.run_speech_job(&job.id, None, None).unwrap();
    assert_eq!(failed.state, JobState::Failed);
    let job = s.lib.queue_transcription(&audio, system(), true).unwrap();
    s.decode(&job.id);
    let done = s
        .lib
        .run_speech_job(&job.id, Some(&engine()), None)
        .unwrap();
    assert_eq!(done.state, JobState::Done, "{}", done.message);
    let t = s.lib.transcript(&audio).unwrap().unwrap();
    assert_eq!(t.transcript.meta.model, "system");
}
