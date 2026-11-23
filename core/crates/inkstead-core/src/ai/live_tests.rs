// SPDX-License-Identifier: GPL-3.0-or-later

//! AUD-24 and AUD-25: asking about a selection and during a recording.

use std::sync::Arc;

use super::Assistant;
use super::ask::Conversation;
use super::live::{
    RecordingQuestion, Suggestion, TranscriptLine, answer_time, keep_questions, questions_in,
    transcript_passages, with_questions,
};
use super::model::{AiError, Cancel};
use super::plan::{Decision, Notice};
use super::sources::Anchor;
use super::switches::AiSwitch;
use crate::library::Library;

/// The start of a PNG: enough for a picture to be recognized as one.
const PNG: &[u8] = b"\x89PNG\r\n\x1a\nIHDR fake picture";

fn setup() -> (tempfile::TempDir, Arc<Library>, Assistant, String) {
    let dir = tempfile::tempdir().unwrap();
    let lib = Arc::new(Library::open(dir.path()).unwrap());
    let item = lib.create_note("", "Lecture").unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text("# Lecture\n\nThe exam covers chapters one to four.\n");
    note.save().unwrap();
    let a = Assistant::new(Arc::clone(&lib));
    a.use_test_model().unwrap();
    a.set_ai_enabled(true).unwrap();
    (dir, lib, a, item.path)
}

fn lines() -> Vec<TranscriptLine> {
    let said = [
        "Welcome to the lecture on cell biology.",
        "Today we look at how cells divide.",
        "Mitosis gives two identical cells.",
        "Meiosis gives four cells with half the chromosomes.",
        "The deadline for the essay is Friday the twelfth.",
        "Please hand it in through the course page.",
    ];
    said.iter()
        .enumerate()
        .map(|(i, t)| TranscriptLine {
            start_ms: i as u64 * 20_000,
            end_ms: i as u64 * 20_000 + 15_000,
            text: (*t).to_owned(),
        })
        .collect()
}

#[test]
fn a_selection_is_asked_about_as_its_text() {
    let (_d, _lib, a, path) = setup();
    let plan = a
        .prepare_ask_selection(
            &Conversation::default(),
            &path,
            "x^2 + 2x + 1 = (x + 1)^2",
            Some(PNG.to_vec()),
            Suggestion::Check.question(),
            None,
        )
        .unwrap();
    assert_eq!(plan.items.len(), 1);
    assert_eq!(plan.items[0].anchor, Anchor::Selection);
    assert!(plan.notices.contains(&Notice::TextOnly));
    assert!(!plan.needs_consent);
    let out = a
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    assert!(!out.text.is_empty());
    assert_eq!(
        plan.question(),
        Some("Check this for mistakes, step by step.")
    );
}

#[test]
fn nothing_readable_in_a_selection() {
    let (_d, _lib, a, path) = setup();
    let r = a.prepare_ask_selection(
        &Conversation::default(),
        &path,
        "  ",
        Some(PNG.to_vec()),
        "What is this?",
        None,
    );
    assert!(matches!(r, Err(AiError::NoText(_))));
    assert!(matches!(
        a.prepare_ask_selection(&Conversation::default(), &path, "x", None, " ", None),
        Err(AiError::Invalid(_))
    ));
}

#[test]
fn asking_needs_each_switch() {
    let (_d, _lib, a, path) = setup();
    a.set_feature_switch(AiSwitch::AskSelection, false).unwrap();
    assert!(
        a.prepare_ask_selection(&Conversation::default(), &path, "x", None, "Why?", None)
            .is_err()
    );
    assert!(
        a.prepare_ask_recording(
            &Conversation::default(),
            &path,
            "Lecture.m4a",
            &lines(),
            "Why?",
            None
        )
        .is_ok()
    );
    a.set_feature_switch(AiSwitch::AskRecording, false).unwrap();
    assert!(
        a.prepare_ask_recording(
            &Conversation::default(),
            &path,
            "Lecture.m4a",
            &lines(),
            "Why?",
            None
        )
        .is_err()
    );
}

#[test]
fn a_recording_answer_says_when_it_was_said() {
    let (_d, _lib, a, path) = setup();
    let plan = a
        .prepare_ask_recording(
            &Conversation::default(),
            &path,
            "Lecture.m4a",
            &lines(),
            "When is the essay deadline?",
            None,
        )
        .unwrap();
    // The note and the transcript, the note first.
    assert_eq!(plan.items[0].path, path);
    assert!(
        plan.items
            .iter()
            .any(|i| matches!(i.anchor, Anchor::Time { .. }))
    );
    let out = a
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    let at = answer_time(&out);
    assert!(at.is_some(), "{out:#?}");
}

#[test]
fn transcript_passages_keep_their_time() {
    let mut long = lines();
    for i in 0..60 {
        long.push(TranscriptLine {
            start_ms: 200_000 + i * 5_000,
            end_ms: 204_000 + i * 5_000,
            text: format!("More about chromosomes and how they pair, part {i}."),
        });
    }
    let p = transcript_passages("Lecture.m4a", &long);
    assert!(p.len() > 2);
    assert_eq!(p[0].label, "0:00");
    assert!(matches!(p[1].anchor, Anchor::Time { ms, .. } if ms > 0));
    let mut ns: Vec<u32> = p.iter().map(|i| i.n).collect();
    ns.dedup();
    assert_eq!(ns.len(), p.len());
}

#[test]
fn questions_are_kept_in_the_transcript() {
    let vtt = "WEBVTT\n\nNOTE inkstead engine=local model=small lang=en created=2026-11-23T10:00:00Z\n\n00:00:00.000 --> 00:00:05.000\nWelcome.\n\n00:00:05.000 --> 00:00:09.000\nThe deadline is Friday.\n";
    let qs = vec![
        RecordingQuestion {
            question: "When is the deadline?".into(),
            answer: "On Friday.".into(),
            at_ms: Some(5_000),
        },
        RecordingQuestion {
            question: "Any homework?\nReally?".into(),
            answer: "None --> yet.".into(),
            at_ms: None,
        },
    ];
    let with = with_questions(vtt, &qs);
    assert!(
        with.contains(
            "\n\nNOTE Questions\nQ: When is the deadline?\nA: [00:00:05.000] On Friday.\n"
        ),
        "{with}"
    );
    let back = questions_in(&with);
    assert_eq!(back[0], qs[0]);
    assert_eq!(back[1].question, "Any homework? Really?");
    assert!(
        !with
            .split("NOTE Questions")
            .nth(1)
            .unwrap()
            .split("\n\n")
            .next()
            .unwrap()
            .contains("-->")
    );
    // Still a transcript with the same cues.
    let t = crate::speech::transcript::Transcript::from_vtt(&with, &Default::default()).unwrap();
    assert_eq!(t.cues.len(), 2);
    // An edit of the transcript keeps them; replacing them works.
    let edited = keep_questions(&with, &t.to_vtt());
    assert_eq!(questions_in(&edited).len(), 2);
    assert_eq!(questions_in(&with_questions(&with, &qs[..1])).len(), 1);
    assert!(questions_in(&with_questions(&with, &[])).is_empty());
}

#[test]
fn recording_questions_are_saved_in_the_vtt() {
    let (_d, lib, a, _) = setup();
    std::fs::write(
        lib.root().join("Talk.vtt"),
        "WEBVTT\n\n00:00:00.000 --> 00:00:02.000\nHello.\n",
    )
    .unwrap();
    let q = RecordingQuestion {
        question: "Who spoke?".into(),
        answer: "The teacher.".into(),
        at_ms: Some(0),
    };
    a.save_recording_questions("Talk.vtt", std::slice::from_ref(&q))
        .unwrap();
    assert_eq!(a.recording_questions("Talk.vtt"), [q]);
}

#[test]
fn the_live_transcript_becomes_lines() {
    use crate::speech::live::LiveText;
    use crate::speech::transcript::Word;
    let w = |text: &str, at_ms: u64| Word {
        text: text.into(),
        at_ms,
        conf: 1.0,
    };
    let live = LiveText {
        stable: String::new(),
        tentative: "and then the".into(),
        words: vec![
            w("The", 0),
            w("deadline", 400),
            w("is", 800),
            w("Friday.", 1_100),
            w("Questions?", 4_000),
        ],
        heard_ms: 6_000,
        paused: false,
    };
    let lines = super::live::live_lines(&live);
    assert_eq!(lines.len(), 3);
    assert_eq!(lines[0].text, "The deadline is Friday.");
    assert_eq!((lines[0].start_ms, lines[0].end_ms), (0, 1_100));
    assert_eq!(lines[1].text, "Questions?");
    assert_eq!(lines[1].start_ms, 4_000);
    assert_eq!(lines[2].text, "and then the");
    assert_eq!(lines[2].end_ms, 6_000);
}

#[test]
fn asking_live_needs_the_live_transcript() {
    let (_d, _lib, a, path) = setup();
    let r = a.prepare_ask_live(
        &Conversation::default(),
        &path,
        "Lecture.m4a",
        "When?",
        None,
    );
    assert!(matches!(r, Err(AiError::NotAvailable(_))));
}

#[test]
fn a_picture_goes_only_to_an_engine_that_reads_pictures() {
    use super::config::{EngineConfig, EngineKind};
    let (_d, _lib, a, path) = setup();
    // The local test model reads text only.
    let local = a
        .prepare_ask_selection(
            &Conversation::default(),
            &path,
            "",
            None,
            "What is this?",
            None,
        )
        .unwrap_err();
    assert!(matches!(local, AiError::NoText(_)));
    let own = EngineConfig {
        engine: EngineKind::OwnServer,
        name: "Home".into(),
        base_url: "http://127.0.0.1:9/v1".into(),
        model: "vision-model".into(),
        adapter: String::new(),
        pictures: true,
    };
    a.set_engine_config(Some(super::config::Feature::AskSelection), Some(&own))
        .unwrap();
    let plan = a
        .prepare_ask_selection(
            &Conversation::default(),
            &path,
            "",
            Some(PNG.to_vec()),
            "What is this?",
            None,
        )
        .unwrap();
    assert_eq!(plan.images.len(), 1);
    assert!(!plan.notices.contains(&Notice::TextOnly));
    assert!(plan.needs_consent);
    assert!(plan.preview().contains("[1 picture of the selection]"));
    // The same engine without pictures: text only, and a drawing alone is refused.
    let own_text = EngineConfig {
        pictures: false,
        ..own
    };
    a.set_engine_config(Some(super::config::Feature::AskSelection), Some(&own_text))
        .unwrap();
    let plan = a
        .prepare_ask_selection(
            &Conversation::default(),
            &path,
            "x",
            Some(PNG.to_vec()),
            "Why?",
            None,
        )
        .unwrap();
    assert!(plan.images.is_empty());
    assert!(plan.notices.contains(&Notice::TextOnly));
}

#[test]
fn pictures_are_sent_in_the_format_of_the_adapter() {
    use super::adapter::{anthropic, openai_compatible};
    use super::config::{EngineConfig, EngineKind};
    use super::http::HttpModel;
    use super::model::{ChatImage, ChatMessage, ChatRequest, LanguageModel};
    let image = ChatImage::from_bytes(PNG.to_vec()).unwrap();
    assert_eq!(image.mime, "image/png");
    assert!(ChatImage::from_bytes(b"GIF89a".to_vec()).is_none());
    assert_eq!(
        ChatImage {
            mime: "x".into(),
            data: b"Man".to_vec()
        }
        .base64(),
        "TWFu"
    );
    assert_eq!(
        ChatImage {
            mime: "x".into(),
            data: b"Ma".to_vec()
        }
        .base64(),
        "TWE="
    );
    let mut msg = ChatMessage::user("What is this?");
    msg.images = vec![image];
    let request = ChatRequest {
        messages: vec![msg],
        temperature: 0.3,
        max_tokens: 100,
    };
    let config = EngineConfig {
        engine: EngineKind::OwnServer,
        name: "Home".into(),
        base_url: "http://127.0.0.1:9/v1".into(),
        model: "m".into(),
        adapter: String::new(),
        pictures: true,
    };
    let openai = HttpModel::new(&config, openai_compatible(), None).unwrap();
    assert!(openai.reads_pictures());
    let body = openai.chat_body(&request, false);
    let parts = &body["messages"][0]["content"];
    assert_eq!(parts[0]["type"], "image_url");
    assert!(
        parts[0]["image_url"]["url"]
            .as_str()
            .unwrap()
            .starts_with("data:image/png;base64,iVBORw0K")
    );
    assert_eq!(parts[1]["text"], "What is this?");
    let claude = HttpModel::new(&config, anthropic(), None).unwrap();
    let body = claude.chat_body(&request, false);
    let parts = &body["messages"][0]["content"];
    assert_eq!(parts[0]["type"], "image");
    assert_eq!(parts[0]["source"]["media_type"], "image/png");
    // Without "reads pictures", only the text goes.
    let text_only = HttpModel::new(
        &EngineConfig {
            pictures: false,
            ..config
        },
        openai_compatible(),
        None,
    )
    .unwrap();
    assert!(!text_only.reads_pictures());
    assert_eq!(
        text_only.chat_body(&request, false)["messages"][0]["content"],
        "What is this?"
    );
}
