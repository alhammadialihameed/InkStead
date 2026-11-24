// SPDX-License-Identifier: GPL-3.0-or-later

//! LRN-16: cards from a whole note, always a draft first.

use std::sync::Arc;

use super::Assistant;
use super::cards::{
    CardDraft, CardTypes, CardsSettings, card_block, card_count, parse_cards, supported,
};
use super::model::Cancel;
use super::plan::Decision;
use super::switches::AiSwitch;
use crate::library::Library;

const NOTE: &str = "# Cells\n\n## Nucleus\n\nThe nucleus holds the genetic material. It controls growth.\n\n## Energy\n\nMitochondria produce energy for the cell.\n\n## Proteins\n\nRibosomes build proteins from amino acids.\n";

fn setup() -> (tempfile::TempDir, Arc<Library>, Assistant, String) {
    let dir = tempfile::tempdir().unwrap();
    let lib = Arc::new(Library::open(dir.path()).unwrap());
    let item = lib.create_note("", "Cells").unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text(NOTE);
    note.save().unwrap();
    let a = Assistant::new(Arc::clone(&lib));
    a.use_test_model().unwrap();
    a.set_ai_enabled(true).unwrap();
    (dir, lib, a, item.path)
}

fn drafts(a: &Assistant, path: &str, deck: Option<&str>) -> super::cards::CardDrafts {
    let plan = a.prepare_cards(path, None).unwrap();
    let outcome = a
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    a.card_drafts(&plan, &outcome, deck).unwrap()
}

#[test]
fn cards_open_as_a_draft_with_links_back() {
    let (_d, lib, a, path) = setup();
    let d = drafts(&a, &path, None);
    assert_eq!(d.dropped, 0);
    assert!(d.cards.len() >= 2, "{:#?}", d.cards);
    assert!(d.cards.iter().all(|c| c.keep && !c.already_in_deck));
    assert!(d.cards.iter().any(|c| c.cloze), "{:#?}", d.cards);
    assert!(d.cards.iter().any(|c| !c.cloze));
    let nucleus = d
        .cards
        .iter()
        .find(|c| c.answer.contains("nucleus holds"))
        .unwrap_or_else(|| panic!("{:#?}", d.cards));
    assert!(nucleus.source.starts_with("Cells#"), "{nucleus:#?}");
    assert_eq!(nucleus.source_label, "Cells");
    // Nothing is written before the person keeps them.
    assert!(lib.item("Flashcards").is_err());
}

#[test]
fn kept_cards_are_normal_cards_in_the_deck() {
    let (_d, lib, a, path) = setup();
    let mut d = drafts(&a, &path, None);
    // Nothing ticked: nothing is written.
    let mut none = d.cards.clone();
    none.iter_mut().for_each(|c| c.keep = false);
    assert_eq!(
        a.keep_cards("Flashcards/Biology.md", "Biology", &none)
            .unwrap(),
        0
    );
    assert!(lib.item("Flashcards/Biology.md").is_err());
    let last = d.cards.len();
    d.cards.iter_mut().for_each(|c| c.keep = true);
    let n = a
        .keep_cards("Flashcards/Biology.md", "Biology", &d.cards)
        .unwrap();
    assert_eq!(n as usize, last);
    let text = std::fs::read_to_string(lib.root().join("Flashcards/Biology.md")).unwrap();
    assert!(text.starts_with("#flashcards"), "{text}");
    assert!(
        text.contains("\n?\nThe nucleus holds the genetic material\n[[Cells#"),
        "{text}"
    );
    assert!(text.contains("|Source: Cells]]"), "{text}");
    assert!(text.contains("=="), "{text}");
    // The study side reads them as cards with their source.
    let parsed = crate::study::cards::parse("Flashcards/Biology.md", &text, &lib.card_syntax());
    assert_eq!(parsed.blocks.len(), last, "{text}");
    assert!(
        parsed
            .blocks
            .iter()
            .any(|b| b.source.as_deref().is_some_and(|s| s.starts_with("Cells#")))
    );
    // Made again: the same questions are already in the deck and unticked.
    let again = drafts(&a, &path, Some("Flashcards/Biology.md"));
    for (i, c) in again.cards.iter().enumerate() {
        assert!(c.already_in_deck, "{i}: {c:#?}");
        assert!(!c.keep);
    }
}

#[test]
fn answers_not_in_the_note_are_dropped() {
    assert!(supported(
        "The nucleus holds DNA",
        "the NUCLEUS holds dna, and more"
    ));
    assert!(!supported("Paris", "The nucleus holds DNA"));
    assert!(!supported(
        "The mitochondria store calcium for the whole organism",
        "Mitochondria produce energy for the cell."
    ));
    let cards = parse_cards(
        "Q: What holds DNA?\nA: The nucleus [1]\n\nC: The {{nucleus}} holds DNA [1][2]\n\nnoise\nQ: no answer\n",
    );
    assert_eq!(cards.len(), 2);
    assert_eq!(cards[0].answer, "The nucleus");
    assert_eq!(cards[0].refs, [1]);
    assert!(cards[1].cloze);
    assert_eq!(cards[1].answer, "nucleus");
    assert_eq!(cards[1].refs, [1, 2]);
}

#[test]
fn count_settings_and_blocks() {
    assert_eq!(card_count(1000, 8), 8);
    assert_eq!(card_count(100, 8), 3);
    assert_eq!(card_count(100_000, 8), 40);
    let (_d, _lib, a, _) = setup();
    assert_eq!(a.cards_settings(), CardsSettings::default());
    a.set_cards_settings(&CardsSettings {
        per_thousand_words: 12,
        types: CardTypes::Cloze,
    })
    .unwrap();
    assert_eq!(a.cards_settings().types, CardTypes::Cloze);
    let card = CardDraft {
        cloze: true,
        question: "The {{nucleus}} holds DNA".into(),
        answer: "nucleus".into(),
        source: "Cells#Nucleus".into(),
        source_label: "Cells".into(),
        already_in_deck: false,
        keep: true,
    };
    assert_eq!(
        card_block(&card, "?"),
        "The ==nucleus== holds DNA [[Cells#Nucleus|Source: Cells]]"
    );
}

#[test]
fn cards_need_their_switch() {
    let (_d, _lib, a, path) = setup();
    a.set_feature_switch(AiSwitch::GenerateCards, false)
        .unwrap();
    assert!(a.prepare_cards(&path, None).is_err());
}

/// Security review of LRN-16: cards made from an encrypted note or a locked notebook don't go into
/// a plain deck unless the person chose that step; an encrypted deck is fine.
#[test]
fn cards_from_a_private_note_need_a_step_before_a_plain_deck() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Arc::new(
        Library::open_with(
            dir.path(),
            crate::OpenOptions {
                device_id: None,
                app_data_dir: Some(data.path().to_owned()),
                ..Default::default()
            },
        )
        .unwrap(),
    );
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    lib.create_folder("", "Private").unwrap();
    lib.encrypt_item("Private").unwrap();
    let a = Assistant::new(Arc::clone(&lib));
    let card = |source: &str| super::cards::CardDraft {
        cloze: false,
        question: "What does the diary keep?".into(),
        answer: "Saffron lighthouse".into(),
        source: source.into(),
        source_label: "Diary".into(),
        already_in_deck: false,
        keep: true,
    };
    let deck_text = |lib: &Library| {
        std::fs::read_to_string(lib.root().join("Flashcards/Biology.md")).unwrap_or_default()
    };
    for source in ["Private/Diary#Monday", "Diary.md.age#Monday"] {
        let refused = a.keep_cards("Flashcards/Biology.md", "Biology", &[card(source)]);
        assert!(
            matches!(refused, Err(super::model::AiError::Blocked(_))),
            "{source}: {refused:?}"
        );
        assert!(!deck_text(&lib).contains("Saffron"), "{source}");
    }
    // An encrypted deck keeps them encrypted.
    assert_eq!(
        a.keep_cards(
            "Private/Cards.md",
            "Private cards",
            &[card("Private/Diary#Monday")]
        )
        .unwrap(),
        1
    );
    // The explicit step writes them into the plain deck.
    assert_eq!(
        a.keep_cards_from_private(
            "Flashcards/Biology.md",
            "Biology",
            &[card("Private/Diary#Monday")]
        )
        .unwrap(),
        1
    );
    assert!(deck_text(&lib).contains("Saffron"));
    // Cards from a plain note need no step.
    let plain = super::cards::CardDraft {
        question: "Where is DNA?".into(),
        answer: "In the nucleus".into(),
        ..card("Biology/Cells#Nucleus")
    };
    assert_eq!(
        a.keep_cards("Flashcards/Biology.md", "Biology", &[plain])
            .unwrap(),
        1
    );
}
