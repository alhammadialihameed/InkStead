// SPDX-License-Identifier: GPL-3.0-or-later

use super::cards::{CardForm, CardSyntax, CardWarning, parse};

fn syntax() -> CardSyntax {
    CardSyntax::default()
}

#[test]
fn parses_every_card_form() {
    let text = "---\ntags: [flashcards/biology]\n---\n# Cell\n\nPowerhouse of the cell::Mitochondrion\n<!--SR:!2026-10-29,4,270-->\n\nNucleus:::Contains the DNA\n<!--SR:!2026-10-28,3,250!2026-11-02,8,270-->\n\nName the three parts of a nucleotide.\n?\n- Phosphate group\n- Sugar (deoxyribose)\n- Nitrogenous base\n<!--SR:!2026-11-05,12,290-->\n\nThe ==ribosome== makes proteins.\n<!--SR:!2026-10-27,1,230-->\n\nBoth\nways\n??\nyes\n\nAnki {{c1::cloze::hint}} and {{c2::two}} and {{c1::again}}.\n";
    let f = parse("Flashcards/Biology.md", text, &syntax());
    assert!(!f.yaml_error);
    let forms: Vec<CardForm> = f.blocks.iter().map(|b| b.form).collect();
    assert_eq!(
        forms,
        [
            CardForm::Inline,
            CardForm::InlineBoth,
            CardForm::Multi,
            CardForm::Cloze,
            CardForm::MultiBoth,
            CardForm::Cloze
        ]
    );
    let b = &f.blocks;
    assert_eq!(b[0].question, "Powerhouse of the cell");
    assert_eq!(b[0].answer, "Mitochondrion");
    assert_eq!(b[0].deck, "biology");
    assert_eq!(b[0].schedule[0].interval, 4);
    assert_eq!(b[1].sides(), 2);
    assert_eq!(b[1].side(1), ("Contains the DNA".into(), "Nucleus".into()));
    assert_eq!(b[1].schedule.len(), 2);
    assert_eq!(b[2].question, "Name the three parts of a nucleotide.");
    assert!(b[2].answer.starts_with("- Phosphate group"));
    assert_eq!(b[2].lines, 11..15);
    assert_eq!(b[3].side(0).0, "The [...] makes proteins.");
    assert_eq!(b[3].side(0).1, "The ==ribosome== makes proteins.");
    assert_eq!(b[4].question, "Both\nways");
    // Anki numbers: c1 twice is one card, c2 another.
    assert_eq!(b[5].sides(), 2);
    assert_eq!(b[5].side(0).0, "Anki [hint] and two and [...].");
    assert_eq!(b[5].side(1).0, "Anki cloze and [...] and again.");
}

#[test]
fn no_deck_tag_no_cards() {
    let f = parse("a.md", "Not a card::really\n", &syntax());
    assert!(f.blocks.is_empty());
    // A tag in the text makes it a deck, from where it is.
    let f = parse(
        "Notes/Chem.md",
        "Intro::x\n\n#flashcards/chem\n\nH2O::Water\n\n#flashcards/chem/acids\n\nHCl::Hydrochloric acid\n",
        &syntax(),
    );
    let decks: Vec<&str> = f.blocks.iter().map(|b| b.deck.as_str()).collect();
    assert_eq!(decks, ["chem", "chem", "chem/acids"]);
    // The plain tag names the deck after the note.
    let f = parse(
        "Flashcards/Arabic words.md",
        "#flashcards\n\nكتاب::book\n",
        &syntax(),
    );
    assert_eq!(f.blocks[0].deck, "Arabic words");
    assert_eq!(f.blocks[0].question, "كتاب");
}

#[test]
fn code_and_edge_cases() {
    let text = "#flashcards\n\n```\nin::code\n```\n\nInline `a::b` code\n\nNo answer::\n\nSame::card\n\nSame::card\n\n:: no question\n\n**bold** is not a gap\n";
    let f = parse("x.md", text, &syntax());
    let qs: Vec<(&str, Option<CardWarning>)> = f
        .blocks
        .iter()
        .map(|b| (b.question.as_str(), b.warning))
        .collect();
    assert_eq!(
        qs,
        [
            ("No answer", Some(CardWarning::NoAnswer)),
            ("Same", None),
            ("Same", Some(CardWarning::Duplicate)),
            ("", Some(CardWarning::NoAnswer)),
        ]
    );
    assert_eq!(f.blocks[0].sides(), 0);
    // Bold gaps only when turned on.
    let on = CardSyntax {
        cloze_bold: true,
        ..syntax()
    };
    let f = parse("x.md", "#flashcards\n\n**bold** gap\n", &on);
    assert_eq!(f.blocks[0].form, CardForm::Cloze);
    // A broken front matter: cards still read, the tag not.
    let f = parse(
        "x.md",
        "---\ntags: [a\n---\n#flashcards\n\nQ::A\n",
        &syntax(),
    );
    assert!(f.yaml_error);
    assert_eq!(f.blocks.len(), 1);
    // Folder decks.
    let folders = CardSyntax {
        folder_decks: true,
        ..syntax()
    };
    let f = parse("Flashcards/Bio/Cell.md", "Q::A\n", &folders);
    assert_eq!(f.blocks[0].deck, "Bio");
    // Own separators.
    let own = CardSyntax {
        inline: ";;".into(),
        ..syntax()
    };
    let f = parse("x.md", "#flashcards\n\nQ;;A\n\nR::S\n", &own);
    assert_eq!(f.blocks.len(), 1);
    // A schedule comment at the end of the line.
    let f = parse(
        "x.md",
        "#flashcards\n\nQ::A <!--SR:!2026-01-01,1,250-->\n",
        &syntax(),
    );
    assert_eq!(f.blocks[0].answer, "A");
    assert!(f.blocks[0].schedule_inline);
}

/// LRN-03: 50,000 cards parse in under 3 seconds (release build, run with
/// `--ignored`).
#[test]
#[ignore]
fn parses_fifty_thousand_cards_quickly() {
    let mut text = String::from("#flashcards/big\n\n");
    for i in 0..50_000 {
        text.push_str(&format!("Question number {i}::Answer {i}\n\n"));
    }
    let t = std::time::Instant::now();
    let f = parse("Big.md", &text, &syntax());
    assert_eq!(f.blocks.len(), 50_000);
    assert!(t.elapsed().as_secs_f64() < 3.0, "{:?}", t.elapsed());
}
