// SPDX-License-Identifier: GPL-3.0-or-later

//! AUD-26: listen to a note.

use std::sync::Arc;

use super::Assistant;
use super::listen::{
    ListenSettings, Voice, conversation_voices, dialogue_script, guess_lang, latex_words,
    main_lang, pick_voice, script,
};
use super::model::Cancel;
use super::plan::Decision;
use super::switches::AiSwitch;
use crate::library::Library;

#[test]
fn maths_is_read_as_words() {
    assert_eq!(
        latex_words("x^2 + 2x + 1", "en"),
        "x squared plus 2x plus 1"
    );
    assert_eq!(
        latex_words("\\frac{a}{b} = c^3", "en"),
        "a over b equals c cubed"
    );
    assert_eq!(
        latex_words("\\sqrt{x} \\le \\pi", "en"),
        "the square root of x is less than or equal to pi"
    );
    assert_eq!(
        latex_words("a_1 \\cdot e^{n}", "en"),
        "a sub 1 times e to the power of n"
    );
    assert_eq!(latex_words("x^2", "nl"), "x kwadraat");
    assert_eq!(latex_words("x^2 = 4", "ar"), "x تربيع يساوي 4");
}

#[test]
fn a_note_becomes_a_script() {
    let md = "---\ntags: [bio]\n---\n# Cells\n\nThe **nucleus** holds the [[Genes|genetic material]]. See [the site](https://example.org).\n\n```rust\nfn main() {}\n```\n\n- Mitochondria make energy.\n- [x] Read chapter 2\n\n<!-- hidden -->\n| Part | Use |\n| --- | --- |\n| Wall | Shape |\n\nThe area is $\\pi r^2$.\n\n$$\nE = mc^2\n$$\n\n![photo](cell.png)\n";
    let s = script(md, "en");
    let texts: Vec<&str> = s.iter().map(|u| u.text.as_str()).collect();
    assert_eq!(
        texts,
        [
            "Cells",
            "The nucleus holds the genetic material. See the site.",
            "Mitochondria make energy.",
            "Read chapter 2",
            "Part, Use",
            "Wall, Shape",
            "The area is pi r squared.",
            "E equals mc squared",
        ]
    );
    assert!(s[0].heading);
    assert!(s.iter().all(|u| u.lang == "en"));
}

#[test]
fn each_piece_has_its_language() {
    assert_eq!(guess_lang("الخلية هي وحدة الحياة"), "ar");
    assert_eq!(
        guess_lang("De cel is de kleinste eenheid van het leven"),
        "nl"
    );
    assert_eq!(guess_lang("The cell is the unit of life"), "en");
    assert_eq!(guess_lang("1 2 3"), "");
    let s = script("# الخلية\n\nالخلية هي وحدة الحياة.\n\nThe cell.\n", "nl");
    assert_eq!(s[0].lang, "ar");
    assert_eq!(s[2].lang, "en");
    assert_eq!(main_lang(&s), "ar");
}

#[test]
fn voices_are_picked_per_language() {
    let voices = vec![
        Voice {
            id: "nl-1".into(),
            lang: "nl-NL".into(),
            quality: 1,
        },
        Voice {
            id: "nl-2".into(),
            lang: "nl-BE".into(),
            quality: 3,
        },
        Voice {
            id: "en-1".into(),
            lang: "en-GB".into(),
            quality: 2,
        },
    ];
    assert_eq!(
        pick_voice("nl", &voices, None, "NL").as_deref(),
        Some("nl-1")
    );
    assert_eq!(pick_voice("nl", &voices, None, "").as_deref(), Some("nl-2"));
    assert_eq!(
        pick_voice("nl", &voices, Some("nl-2"), "NL").as_deref(),
        Some("nl-2")
    );
    // A chosen voice of another language is not used.
    assert_eq!(
        pick_voice("en", &voices, Some("nl-2"), "").as_deref(),
        Some("en-1")
    );
    // No voice for Arabic: the app says so.
    assert_eq!(pick_voice("ar", &voices, None, ""), None);
    assert_eq!(
        conversation_voices("nl", &voices, "NL"),
        Some(("nl-1".into(), "nl-2".into()))
    );
    assert_eq!(
        conversation_voices("en", &voices, ""),
        Some(("en-1".into(), "en-1".into()))
    );
}

#[test]
fn a_conversation_needs_its_switch_and_has_two_voices() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Arc::new(Library::open(dir.path()).unwrap());
    let item = lib.create_note("", "Cells").unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text("# Cells\n\nThe nucleus holds DNA.\n\nMitochondria make energy.\n");
    note.save().unwrap();
    let a = Assistant::new(Arc::clone(&lib));
    a.use_test_model().unwrap();
    a.set_ai_enabled(false).unwrap();
    // AI off: reading aloud works, the conversation does not.
    assert!(a.prepare_listen_conversation(&item.path, None).is_err());
    assert!(!a.listen_script(&item.path).unwrap().is_empty());
    a.set_ai_enabled(true).unwrap();
    let plan = a.prepare_listen_conversation(&item.path, None).unwrap();
    let out = a
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    let s = a.conversation_script(&out, "en");
    assert!(!s.is_empty(), "{out:#?}");
    assert_eq!(s[0].speaker, 0);
    a.set_feature_switch(AiSwitch::Listen, false).unwrap();
    assert!(a.prepare_listen_conversation(&item.path, None).is_err());
    let d = dialogue_script("A: Hello **there**.\nnoise\nB: Hi!\n", "en");
    assert_eq!(d.len(), 2);
    assert_eq!(d[0].text, "Hello there.");
    assert_eq!(d[1].speaker, 1);
}

#[test]
fn listen_settings_stay_on_the_device() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        crate::library::OpenOptions {
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    assert_eq!(lib.listen_settings(), ListenSettings::default());
    let mut s = ListenSettings::default();
    s.voices.insert("nl".into(), "nl-1".into());
    s.speeds.insert("nl".into(), 5.0);
    lib.set_listen_settings(&s).unwrap();
    let back = lib.listen_settings();
    assert_eq!(back.voices["nl"], "nl-1");
    assert_eq!(back.speeds["nl"], 2.0);
    // Not in the synced settings.
    assert!(lib.setting("listen").unwrap().is_none());
}

#[test]
fn the_spoken_version_is_a_normal_recording() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let summary = lib.create_notebook("Biology").unwrap();
    let id = crate::ids::NotebookId::parse(&summary.id).unwrap();
    let src = tempfile::tempdir().unwrap();
    let aac = src.path().join("spoken.aac");
    std::fs::write(&aac, include_bytes!("../../tests/fixtures/tone.aac")).unwrap();
    let r = lib
        .import_spoken_recording(&id, &aac, "Biology (spoken)")
        .unwrap();
    assert_eq!(r.title, "Biology (spoken)");
    assert!(r.file.ends_with(".m4a"), "{}", r.file);
    assert_eq!(r.source.as_deref(), Some("spoken"));
    assert_eq!(r.extra.get("spoken"), Some(&serde_json::Value::Bool(true)));
    let book = lib.open_notebook_shared(&id).unwrap();
    let back = book.lock().unwrap().recording(&r.id).unwrap();
    assert_eq!(
        back.extra.get("spoken"),
        Some(&serde_json::Value::Bool(true))
    );
}

#[test]
fn a_note_keeps_its_spoken_version_as_an_m4a() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    lib.create_folder("", "Biology").unwrap();
    let item = lib.create_note("Biology", "Cells").unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text("# Cells\n\nThe nucleus holds DNA.\n");
    note.save().unwrap();
    let src = tempfile::tempdir().unwrap();
    let aac = src.path().join("spoken.aac");
    std::fs::write(&aac, include_bytes!("../../tests/fixtures/tone.aac")).unwrap();
    let path = lib.save_spoken_for_note(&item.path, &aac).unwrap();
    assert_eq!(path, "Biology/_media/Cells (spoken).m4a");
    let bytes = std::fs::read(lib.root().join(&path)).unwrap();
    assert_eq!(crate::audio::mp4::probe(&bytes).unwrap().object_type, 2);
    let text = std::fs::read_to_string(lib.root().join(&item.path)).unwrap();
    assert!(
        text.ends_with("DNA.\n\n![[Biology/_media/Cells (spoken).m4a]]\n"),
        "{text}"
    );
    // Again: a second file, never over the first.
    let again = lib.save_spoken_for_note(&item.path, &aac).unwrap();
    assert_eq!(again, "Biology/_media/Cells (spoken 2).m4a");
    assert!(lib.save_spoken_for_note("Biology", &aac).is_err());
}
