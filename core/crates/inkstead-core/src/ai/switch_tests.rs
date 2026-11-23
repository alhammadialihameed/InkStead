// SPDX-License-Identifier: GPL-3.0-or-later

//! AUD-22: the AI features switch and the per-feature switches.

use std::sync::Arc;
use std::sync::mpsc;
use std::time::Duration;

use super::Assistant;
use super::config::{EngineConfig, EngineKind, Feature};
use super::model::{AiError, Cancel, ChatReply, ChatRequest, Finish, LanguageModel, ModelInfo};
use super::plan::{Decision, SummaryTarget};
use super::switches::{AiSwitch, CARD_CLOSED_KEY, ENABLED_KEY};
use crate::library::Library;

/// A local model that answers at once, or waits for "Stop" when `hold`.
struct Model {
    hold: Option<mpsc::Sender<()>>,
}

impl LanguageModel for Model {
    fn info(&self) -> ModelInfo {
        ModelInfo {
            engine: "local".into(),
            name: "Test".into(),
            base_url: String::new(),
            model: "test".into(),
            external: false,
            context_tokens: 8192,
        }
    }

    fn chat(
        &self,
        _request: &ChatRequest,
        on_text: &mut dyn FnMut(&str),
        cancel: &Cancel,
    ) -> Result<ChatReply, AiError> {
        on_text("- A point [1]");
        if let Some(started) = &self.hold {
            let _ = started.send(());
            for _ in 0..500 {
                if cancel.is_cancelled() {
                    return Ok(ChatReply {
                        text: "- A point [1]".into(),
                        tokens_in: None,
                        tokens_out: None,
                        finish: Finish::Stopped,
                        status: None,
                    });
                }
                std::thread::sleep(Duration::from_millis(10));
            }
        }
        Ok(ChatReply {
            text: "- A point [1]".into(),
            tokens_in: None,
            tokens_out: None,
            finish: Finish::Done,
            status: None,
        })
    }
}

fn setup() -> (tempfile::TempDir, Arc<Library>, String) {
    let dir = tempfile::tempdir().unwrap();
    let lib = Arc::new(Library::open(dir.path()).unwrap());
    let item = lib.create_note("", "Cells").unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text("# Cells\n\nThe nucleus holds the genetic material of the cell.\n");
    note.save().unwrap();
    (dir, lib, item.path)
}

fn local(lib: &Arc<Library>, hold: Option<mpsc::Sender<()>>) -> Assistant {
    let a = Assistant::new(Arc::clone(lib));
    a.set_local_model(Some(Arc::new(Model { hold })));
    a
}

fn use_local(a: &Assistant) {
    let config = EngineConfig {
        engine: EngineKind::Local,
        ..EngineConfig::default()
    };
    a.set_engine_config(None, Some(&config)).unwrap();
}

fn item(path: &str) -> SummaryTarget {
    SummaryTarget::Item {
        path: path.into(),
        pages: None,
    }
}

#[test]
fn ai_features_are_off_by_default() {
    let (_d, lib, path) = setup();
    let a = local(&lib, None);
    assert!(!a.ai_enabled());
    let state = a.ai_state();
    assert!(!state.enabled);
    assert!(state.show_card);
    assert!(!state.waiting_for_model);
    for f in AiSwitch::ALL {
        assert!(!state.shows(f), "{f:?} shows while AI is off");
        // Each feature's own switch is on, for when AI is turned on.
        assert!(a.feature_switch(f));
    }
    assert!(matches!(
        a.prepare_summary(&item(&path), None, None),
        Err(AiError::NotAvailable(_))
    ));
    assert!(matches!(
        a.prepare_quiz(&path, 5, None),
        Err(AiError::NotAvailable(_))
    ));
    assert_eq!(a.default_engine(8 << 30), EngineKind::Off);
}

#[test]
fn recognition_is_not_behind_the_switch() {
    let (_d, lib, _) = setup();
    let a = local(&lib, None);
    assert!(a.check_feature(Feature::Transcribe).is_ok());
    assert!(a.check_feature(Feature::Test).is_ok());
    assert!(Feature::Transcribe.switch().is_none());
}

#[test]
fn switches_are_stored_in_the_synced_settings() {
    let (_d, lib, _) = setup();
    let a = local(&lib, None);
    a.set_ai_enabled(true).unwrap();
    a.set_feature_switch(AiSwitch::NoteViews, false).unwrap();
    assert_eq!(lib.setting(ENABLED_KEY).unwrap().as_deref(), Some("true"));
    assert_eq!(
        lib.setting("ai.feature.noteViews").unwrap().as_deref(),
        Some("false")
    );
    // A second assistant (another device after sync) reads the same.
    let b = Assistant::new(Arc::clone(&lib));
    assert!(b.ai_enabled());
    assert!(!b.feature_on(AiSwitch::NoteViews));
    assert!(b.feature_on(AiSwitch::Summaries));
    let names: Vec<_> = AiSwitch::ALL.iter().map(|f| f.as_str()).collect();
    assert_eq!(
        names,
        [
            "summaries",
            "ask",
            "noteViews",
            "askSelection",
            "askRecording",
            "listen",
            "generateCards",
            "writingTools"
        ]
    );
    for f in AiSwitch::ALL {
        assert_eq!(AiSwitch::parse(f.as_str()), Some(f));
    }
}

#[test]
fn turning_one_feature_off_hides_exactly_that_feature() {
    let (_d, lib, path) = setup();
    let a = local(&lib, None);
    use_local(&a);
    a.set_ai_enabled(true).unwrap();
    assert!(a.prepare_summary(&item(&path), None, None).is_ok());
    a.set_feature_switch(AiSwitch::Summaries, false).unwrap();
    let state = a.ai_state();
    assert!(!state.shows(AiSwitch::Summaries));
    for f in AiSwitch::ALL
        .into_iter()
        .filter(|f| *f != AiSwitch::Summaries)
    {
        assert!(state.shows(f), "{f:?} hidden too");
    }
    assert!(matches!(
        a.prepare_summary(&item(&path), None, None),
        Err(AiError::NotAvailable(_))
    ));
    // Quiz questions have their own switch, so they still run.
    let plan = a.prepare_quiz(&path, 3, None).unwrap();
    assert_eq!(plan.feature, Feature::Quiz);
    a.set_feature_switch(AiSwitch::GenerateCards, false)
        .unwrap();
    assert!(a.prepare_quiz(&path, 3, None).is_err());
}

#[test]
fn a_plan_made_before_the_switch_went_off_does_not_run() {
    let (_d, lib, path) = setup();
    let a = local(&lib, None);
    use_local(&a);
    a.set_ai_enabled(true).unwrap();
    let plan = a.prepare_summary(&item(&path), None, None).unwrap();
    a.set_ai_enabled(false).unwrap();
    let r = a.run(
        &plan,
        Decision::Send,
        &mut |_| {},
        &mut |_, _| {},
        &Cancel::new(),
    );
    assert!(matches!(r, Err(AiError::NotAvailable(_))));
}

#[test]
fn turning_ai_off_stops_the_answer_being_written() {
    let (_d, lib, path) = setup();
    let (tx, rx) = mpsc::channel();
    let a = Arc::new(local(&lib, Some(tx)));
    use_local(&a);
    a.set_ai_enabled(true).unwrap();
    let plan = a.prepare_summary(&item(&path), None, None).unwrap();
    let runner = Arc::clone(&a);
    let t = std::thread::spawn(move || {
        runner.run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
    });
    rx.recv_timeout(Duration::from_secs(5)).unwrap();
    a.set_ai_enabled(false).unwrap();
    let outcome = t.join().unwrap().unwrap();
    // Kept as "interrupted": the text so far with a stopped finish.
    assert_eq!(outcome.finish, Finish::Stopped);
    assert!(!outcome.text.is_empty());
}

#[test]
fn a_library_that_chose_an_engine_before_keeps_ai_on() {
    let (_d, lib, _) = setup();
    let a = local(&lib, None);
    use_local(&a);
    assert!(a.ai_enabled());
    a.set_ai_enabled(false).unwrap();
    assert!(!a.ai_enabled());
    // Choosing "Off" as the engine is not "on".
    let (_d2, lib2, _) = setup();
    let b = local(&lib2, None);
    b.set_engine_config(None, None).unwrap();
    assert!(!b.ai_enabled());
}

#[test]
fn waiting_for_a_model_until_one_is_ready() {
    let (_d, lib, _) = setup();
    let a = Assistant::new(Arc::clone(&lib));
    a.set_ai_enabled(true).unwrap();
    assert!(a.ai_state().waiting_for_model);
    use_local(&a);
    assert!(a.ai_state().waiting_for_model);
    a.set_local_model(Some(Arc::new(Model { hold: None })));
    assert!(!a.ai_state().waiting_for_model);
    assert_eq!(a.default_engine(8 << 30), EngineKind::Local);
}

#[test]
fn a_managed_setting_turns_ai_off_and_hides_the_switch() {
    let (_d, lib, path) = setup();
    let a = local(&lib, None);
    use_local(&a);
    a.set_ai_enabled(true).unwrap();
    a.set_managed_off(true);
    let state = a.ai_state();
    assert!(state.managed_off);
    assert!(!state.enabled);
    assert!(!state.show_card);
    assert!(matches!(a.set_ai_enabled(true), Err(AiError::Blocked(_))));
    assert!(matches!(
        a.prepare_summary(&item(&path), None, None),
        Err(AiError::Blocked(_))
    ));
    // The synced choice is untouched; only this device is managed.
    assert_eq!(lib.setting(ENABLED_KEY).unwrap().as_deref(), Some("true"));
    a.set_managed_off(false);
    assert!(a.ai_enabled());
}

#[test]
fn the_card_can_be_closed_for_good() {
    let (_d, lib, _) = setup();
    let a = local(&lib, None);
    assert!(a.ai_state().show_card);
    a.close_ai_card().unwrap();
    assert!(!a.ai_state().show_card);
    assert_eq!(
        lib.setting(CARD_CLOSED_KEY).unwrap().as_deref(),
        Some("true")
    );
}

#[test]
fn no_downloaded_models_means_nothing_to_remove() {
    let (_d, lib, _) = setup();
    let a = local(&lib, None);
    assert_eq!(a.downloaded_models_bytes(), 0);
    assert_eq!(a.remove_downloaded_models().unwrap(), 0);
}
