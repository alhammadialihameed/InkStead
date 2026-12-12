// SPDX-License-Identifier: GPL-3.0-or-later

use super::cards::{CardForm, CardSyntax, CardWarning, parse};
use super::schedule::{DAY, MINUTE, Phase};
use super::*;
use crate::library::{Library, OpenOptions};

fn syntax() -> CardSyntax {
    CardSyntax::default()
}

fn lib() -> (tempfile::TempDir, tempfile::TempDir, Library) {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..OpenOptions::default()
        },
    )
    .unwrap();
    (dir, data, lib)
}

fn write(lib: &Library, parent: &str, title: &str, text: &str) -> String {
    let item = lib.create_note(parent, title).unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text(text);
    note.save().unwrap();
    item.path
}

/// 2026-11-02 09:00 UTC.
const NOW: i64 = 1_793_610_000_000;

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

#[test]
fn reviews_schedule_and_undo() {
    let (_d, _a, lib) = lib();
    let path = write(&lib, "", "Bio", "#flashcards/bio\n\nQ1::A1\n\nQ2:::A2\n");
    let marks = lib.card_marks(&path).unwrap();
    assert_eq!(marks.len(), 2);
    assert_eq!(marks[1].sides, 2);
    let o = lib.study_overview(NOW).unwrap();
    assert_eq!(o.decks.len(), 1);
    assert_eq!(o.decks[0].deck, "bio");
    // One new side of the two-way card a day.
    assert_eq!((o.decks[0].new, o.decks[0].total), (2, 3));
    let q = lib.study_queue("", 0, NOW).unwrap();
    assert_eq!(q.cards.len(), 2);
    let card = q.cards[0].clone();
    let p = lib.study_preview(&card.id, NOW).unwrap();
    assert_eq!(p.len(), 4);
    assert_eq!(p[0].interval, MINUTE);
    let s = lib.study_rate(&card.id, 3, 4000, NOW).unwrap();
    assert_eq!((s.phase, s.step), (Phase::Learning, 1));
    // The learning card comes back after its step; the other new one now.
    let q = lib.study_queue("", 0, NOW + 1000).unwrap();
    assert_eq!(q.cards.len(), 1);
    assert_ne!(q.cards[0].id, card.id);
    let q = lib.study_queue("", 0, NOW + 11 * MINUTE).unwrap();
    assert_eq!(q.cards[0].id, card.id);
    let s = lib
        .study_rate(&card.id, 3, 70_000, NOW + 11 * MINUTE)
        .unwrap();
    assert_eq!(s.phase, Phase::Review);
    // The history is in the file, with time capped at a minute.
    let year = std::fs::read_dir(lib.root().join(".inkstead/study"))
        .unwrap()
        .flatten()
        .find(|e| e.file_name().to_string_lossy().starts_with("reviews-"))
        .unwrap();
    let lines = std::fs::read_to_string(year.path()).unwrap();
    assert_eq!(lines.lines().count(), 2);
    assert!(lines.contains("\"ms\":60000"));
    // Undo takes the last rating back.
    assert_eq!(
        lib.study_undo(NOW + 12 * MINUTE).unwrap(),
        Some(card.id.clone())
    );
    let s = lib.study_card_state(&card.id, NOW + 12 * MINUTE).unwrap();
    assert_eq!(s.phase, Phase::Learning);
    let lines = std::fs::read_to_string(year.path()).unwrap();
    assert_eq!(lines.lines().count(), 1);
    let sum = lib.study_summary("", NOW - 1).unwrap();
    assert_eq!((sum.cards, sum.ratings, sum.right_percent), (1, 1, 100));
    // Suspend and bury.
    let other = lib.study_queue("", 0, NOW + 12 * MINUTE).unwrap().cards;
    let o_id = other.iter().find(|c| c.id != card.id).unwrap().id.clone();
    lib.study_suspend(&o_id, true, NOW + 12 * MINUTE).unwrap();
    assert!(lib.study_card_state(&o_id, NOW).unwrap().suspended);
    lib.study_star(&o_id, true, NOW + 12 * MINUTE).unwrap();
    assert!(lib.study_card_state(&o_id, NOW).unwrap().starred);
    assert!(lines_now(&year).contains("\"star\""));
    lib.study_bury(&card.id, NOW + 13 * MINUTE).unwrap();
    let q = lib.study_queue("", 0, NOW + 20 * MINUTE).unwrap();
    assert!(q.cards.iter().all(|c| c.id != card.id && c.id != o_id));
    // The streak and statistics.
    let o = lib.study_overview(NOW + DAY).unwrap();
    assert_eq!(o.streak, 1);
    let stats = lib.study_stats("", 30, NOW).unwrap();
    assert_eq!(stats.heatmap.iter().sum::<u32>(), 1);
    assert_eq!(stats.total_cards, 3);
    assert_eq!(stats.suspended_cards, 1);
}

#[test]
fn without_the_plugin_notes_stay_byte_identical() {
    let (_d, _a, lib) = lib();
    let text = "#flashcards\n\nQ::A\n\nThe ==gap== here.\n<!--SR:!2026-10-27,1,230-->\n";
    let path = write(&lib, "", "Cards", text);
    let abs = lib.root().join(&path);
    let before = std::fs::read(&abs).unwrap();
    let mut now = NOW;
    for _ in 0..6 {
        let q = lib.study_queue("", 0, now).unwrap();
        for c in q.cards {
            lib.study_rate(&c.id, 3, 1000, now).unwrap();
        }
        now += 11 * MINUTE;
    }
    assert_eq!(std::fs::read(&abs).unwrap(), before);
    // The imported SM-2 card was due: it was reviewed from its comment.
    let o = lib.study_stats("", 30, now).unwrap();
    assert!(o.ratings_period >= 3);
}

#[test]
fn in_a_plugin_vault_comments_are_written() {
    let (_d, _a, lib) = lib();
    let root = lib.root().to_owned();
    std::fs::create_dir_all(root.join(".obsidian/plugins").join(sr::PLUGIN_ID)).unwrap();
    std::fs::write(
        root.join(".obsidian/community-plugins.json"),
        format!("[\"{}\"]", sr::PLUGIN_ID),
    )
    .unwrap();
    let path = write(
        &lib,
        "",
        "Cards",
        "#flashcards\n\nQ::A\n\nR:::S\n<!--SR:!2026-10-27,3,250!2026-10-28,4,250-->\n",
    );
    assert!(lib.writes_sr_comments());
    let q = lib.study_queue("", 0, NOW).unwrap();
    let new = q.cards.iter().find(|c| c.front == "Q").unwrap().clone();
    // Easy graduates at once: a comment appears under the card.
    lib.study_rate(&new.id, 4, 1000, NOW).unwrap();
    let text = std::fs::read_to_string(root.join(&path)).unwrap();
    let mut lines = text.lines();
    assert_eq!(lines.nth(2), Some("Q::A"));
    let comment = lines.next().unwrap();
    let s = sr::parse_comment(comment);
    assert_eq!(s.len(), 1);
    assert!(s[0].interval >= 1);
    // A two-way card updates its comment in place, both blocks kept.
    let due = q.cards.iter().find(|c| c.front == "R").unwrap().clone();
    lib.study_rate(&due.id, 3, 1000, NOW).unwrap();
    let text = std::fs::read_to_string(root.join(&path)).unwrap();
    let last = text.lines().last().unwrap();
    let s = sr::parse_comment(last);
    assert_eq!(s.len(), 2);
    assert_eq!(s[1].due, "2026-10-28");
    assert_ne!(s[0].due, "2026-10-27");
    assert_eq!(text.matches("<!--SR:").count(), 2);
    // Turned off by the setting.
    lib.set_setting(keys::WRITE_SR, "\"never\"").unwrap();
    assert!(!lib.writes_sr_comments());
}

#[test]
fn cards_keep_their_id_while_edited() {
    let (_d, _a, lib) = lib();
    let path = write(
        &lib,
        "",
        "Edits",
        "#flashcards\n\nIntro::x\n\nQuestion 0::Answer\n",
    );
    let id = lib.card_marks(&path).unwrap()[1].id.clone();
    let note = lib.open_note(&path).unwrap();
    for i in 1..=100 {
        let text = note.text();
        let at = text.find("Question ").unwrap();
        let end = text[at..].find("::").unwrap() + at;
        let start16 = text[..at].encode_utf16().count() as u32;
        let len16 = text[at..end].encode_utf16().count() as u32;
        note.replace(start16, len16, &format!("Question {i}"))
            .unwrap();
        if i % 10 == 0 {
            // Text added above moves the card down.
            note.insert(0, "Line above\n\n").unwrap();
        }
        note.save().unwrap();
        let marks = lib.card_marks(&path).unwrap();
        let m = marks.iter().find(|m| m.line > 0 && m.id == id);
        assert!(m.is_some(), "edit {i}: {marks:?}");
    }
    drop(note);
    // Edited outside Inkstead: the question changes a little, the id stays.
    let abs = lib.root().join(&path);
    let text = std::fs::read_to_string(&abs).unwrap();
    std::fs::write(&abs, text.replace("Question 100", "Question 100!")).unwrap();
    let marks = lib.card_marks(&path).unwrap();
    assert!(marks.iter().any(|m| m.id == id));
}

#[test]
fn two_devices_merge_their_reviews() {
    let (_d, _a, lib) = lib();
    let _ = write(&lib, "", "Bio", "#flashcards\n\nQ::A\n");
    let card = lib.study_queue("", 0, NOW).unwrap().cards[0].id.clone();
    lib.study_rate(&card, 4, 1000, NOW).unwrap();
    // A rating from another device, earlier, offline.
    let doc = lib.study_doc().unwrap();
    let other = ReviewEvent {
        card: card.clone(),
        deck: "Bio".into(),
        t: NOW - 1000,
        rating: 1,
        kind: EventKind::Learn,
        elapsed: 0.0,
        ms: 1000,
        dev: "d_other".into(),
        due: None,
        n: Some(0),
        until: None,
    };
    doc.push(lib.log(), &[other]).unwrap();
    session::forget_states(lib.id());
    let a = lib.study_card_state(&card, NOW).unwrap();
    // Replayed in time order: Again first, then Easy.
    assert_eq!(a.ratings, 2);
    assert_eq!(a.lapses, 0);
    assert_eq!(a.phase, Phase::Review);
    // Worked out again from scratch: the same.
    session::forget_states(lib.id());
    assert_eq!(lib.study_card_state(&card, NOW).unwrap(), a);
}

#[test]
fn presets_limits_and_backlog() {
    let (_d, _a, lib) = lib();
    let mut text = String::from("#flashcards/lang\n\n");
    for i in 0..30 {
        text.push_str(&format!("w{i}::m{i}\n\n"));
    }
    write(&lib, "", "Words", &text);
    assert_eq!(lib.study_queue("lang", 0, NOW).unwrap().new, 20);
    lib.set_study_preset(
        "Lang",
        &Preset {
            decks: vec!["lang".into()],
            new_per_day: 5,
            ..Preset::default()
        },
    )
    .unwrap();
    assert_eq!(lib.study_queue("", 0, NOW).unwrap().new, 5);
    assert_eq!(lib.study_queue("", 10, NOW).unwrap().new, 15);
    let json = std::fs::read_to_string(lib.root().join(".inkstead/study/fsrs.json")).unwrap();
    assert!(json.contains("\"Lang\""));
    // Learn 5, come back after a long break, spread the backlog.
    for c in lib.study_queue("", 0, NOW).unwrap().cards {
        lib.study_rate(&c.id, 4, 1000, NOW).unwrap();
    }
    let later = NOW + 200 * DAY;
    assert_eq!(lib.study_queue("", 0, later).unwrap().due, 5);
    let moved = lib.study_spread_backlog("", 5, later).unwrap();
    assert_eq!(moved, 4);
    assert_eq!(lib.study_queue("", 0, later).unwrap().due, 1);
    assert!(lib.remove_study_preset(history::DEFAULT_PRESET).is_err());
}

#[test]
fn history_comes_back_from_the_files() {
    let dir = tempfile::tempdir().unwrap();
    let study = dir.path().join(history::STUDY_DIR);
    std::fs::create_dir_all(&study).unwrap();
    std::fs::write(
        study.join("reviews-2026.jsonl"),
        "{\"card\":\"c_X\",\"deck\":\"d\",\"t\":\"2026-10-25T09:14:03Z\",\"rating\":3,\"kind\":\"review\",\"elapsed\":4.02,\"ms\":5400,\"dev\":\"d_7Q\"}\nnot json\n",
    )
    .unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..OpenOptions::default()
        },
    )
    .unwrap();
    let doc = lib.study_doc().unwrap();
    assert_eq!(doc.events().len(), 1);
    assert_eq!(doc.events()[0].card, "c_X");
}

/// An Obsidian vault with 5,000 cards reviewed in the plugin keeps every
/// card and every due date (LRN-03).
#[test]
fn imports_a_plugin_vault() {
    let (_d, _a, lib) = lib();
    let mut expected = std::collections::BTreeMap::new();
    for f in 0..50 {
        let mut text = format!("---\ntags: [flashcards/vault/f{f}]\n---\n");
        for i in 0..100 {
            let day = 1 + (f * 7 + i) % 28;
            let due = format!("2026-11-{day:02}");
            text.push_str(&format!(
                "Question {f}-{i}::Answer {i}\n<!--SR:!{due},{},{}-->\n\n",
                1 + i % 30,
                130 + (i * 7) % 220
            ));
            expected.insert(format!("Question {f}-{i}"), due);
        }
        write(&lib, "", &format!("File {f}"), &text);
    }
    let st = lib.study_states(NOW).unwrap();
    assert_eq!(st.cards.len(), 5000);
    let days = lib.study_days();
    for c in &st.cards {
        let s = &st.states[&c.card.id];
        assert_eq!(s.phase, Phase::Review);
        let date = days.date(days.day(s.due)).format("%Y-%m-%d").to_string();
        assert_eq!(expected[&c.card.front], date, "{}", c.card.front);
    }
}

/// LRN-03: 50,000 cards parse in under 3 seconds (release build, run with
/// `--ignored`).
#[test]
#[ignore = "release timing (LRN-03): run with --release -- --ignored"]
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

/// LRN-03, LRN-05: a library of 50,000 cards in 100 notes is read and
/// scheduled in under 3 seconds; a change in one note in under 50 ms;
/// statistics over 100,000 reviews in under 500 ms (release build, run
/// with `--ignored`).
#[test]
#[ignore = "release timing: run with --release -- --ignored"]
fn a_big_library_stays_fast() {
    let (_d, _a, lib) = lib();
    let mut paths = Vec::new();
    for f in 0..100 {
        let mut text = format!("#flashcards/big/f{f}\n\n");
        for i in 0..500 {
            text.push_str(&format!("Question {f} number {i}::Answer {i}\n\n"));
        }
        paths.push(write(&lib, "", &format!("Big {f}"), &text));
    }
    let t = std::time::Instant::now();
    let st = lib.study_states(NOW).unwrap();
    assert_eq!(st.cards.len(), 50_000);
    let first = t.elapsed();
    assert!(first.as_secs_f64() < 3.0, "first read {first:?}");
    // 100,000 reviews, two per card.
    let doc = lib.study_doc().unwrap();
    let mut events = Vec::new();
    for (n, c) in st.cards.iter().enumerate() {
        for k in 0..2 {
            events.push(ReviewEvent {
                card: c.card.id.clone(),
                deck: c.card.deck.clone(),
                t: NOW - 100 * DAY + (n as i64 % 90) * DAY + k * 3 * DAY,
                rating: if n % 9 == 0 { 1 } else { 3 },
                kind: if k == 0 {
                    EventKind::Learn
                } else {
                    EventKind::Review
                },
                elapsed: 0.0,
                ms: 4000,
                dev: "d_1".into(),
                due: None,
                n: Some(k as u32),
                until: None,
            });
        }
    }
    doc.push(lib.log(), &events).unwrap();
    session::forget_states(lib.id());
    let t = std::time::Instant::now();
    let n = doc.events().len();
    eprintln!("events {n} in {:?}", t.elapsed());
    let t = std::time::Instant::now();
    lib.study_states(NOW).unwrap();
    eprintln!("states {:?}", t.elapsed());
    let t = std::time::Instant::now();
    lib.study_overview(NOW).unwrap();
    let replay = t.elapsed();
    let t = std::time::Instant::now();
    let stats = lib.study_stats("", 30, NOW).unwrap();
    let stats_time = t.elapsed();
    assert!(stats.ratings_period > 0);
    assert!(stats_time.as_secs_f64() < 0.5, "stats {stats_time:?}");
    // One note changes.
    let note = lib.open_note(&paths[3]).unwrap();
    note.insert(0, "Extra::card\n\n").unwrap();
    note.save().unwrap();
    drop(note);
    let t = std::time::Instant::now();
    lib.file_cards(&paths[3]).unwrap();
    let one = t.elapsed();
    assert!(one.as_secs_f64() < 0.05, "one note {one:?}");
    // Rating to the next card.
    let q = lib.study_queue("", 0, NOW).unwrap();
    let t = std::time::Instant::now();
    lib.study_rate(&q.cards[0].id, 3, 1000, NOW).unwrap();
    lib.study_queue("", 0, NOW).unwrap();
    let rate = t.elapsed();
    eprintln!(
        "first {first:?}, replay {replay:?}, stats {stats_time:?}, one note {one:?}, rate {rate:?}"
    );
    assert!(rate.as_secs_f64() < 0.1, "rating {rate:?}");
}

mod ink_cards {
    use super::*;
    use crate::ink::{Color, InkPoint, StrokeStyle, Tool};
    use crate::study::cards::HIDE_ALL;
    use crate::study::ink::{InkSelection, InkSide, NewInkCard};
    use crate::study::occlusion::{NewOcclusionCard, OcclusionImage, freeform_path, simplify};

    /// A straight stroke: tool, from, to.
    type Line = (Tool, (f64, f64), (f64, f64));

    /// A notebook with one page; returns its id, the page id and the ids
    /// of the strokes drawn by `draw` (tool, from, to).
    fn notebook(lib: &Library, draw: &[Line]) -> (String, String, Vec<String>) {
        let nb = lib.create_notebook("Biology").unwrap();
        let book = lib
            .open_notebook_shared(&crate::NotebookId::parse(&nb.id).unwrap())
            .unwrap();
        let book = book.lock().unwrap();
        let page = book.page_summaries()[0].id.clone();
        let editor = book.open_editor(&page).unwrap();
        let mut editor = editor.lock().unwrap();
        let mut ids = Vec::new();
        for (tool, a, b) in draw {
            let width = if *tool == Tool::Tape { 14.0 } else { 1.5 };
            let style = StrokeStyle::for_pen(tool.clone(), Color::rgba(20, 20, 20, 255), width);
            let points: Vec<InkPoint> = (0..=10)
                .map(|i| {
                    let f = f64::from(i) / 10.0;
                    InkPoint::new(a.0 + (b.0 - a.0) * f, a.1 + (b.1 - a.1) * f, i * 8)
                        .with_pressure(0.5)
                })
                .collect();
            ids.push(
                editor
                    .add_stroke(style, points)
                    .unwrap()
                    .id
                    .as_str()
                    .to_owned(),
            );
        }
        editor.save().unwrap();
        book.save().unwrap();
        (nb.id, page.as_str().to_owned(), ids)
    }

    #[test]
    fn distant_strokes_on_a_dotted_board_export_without_expanding_the_pattern() {
        let (_d, _a, lib) = lib();
        let (nb, page, ids) = notebook(
            &lib,
            &[
                (Tool::Ballpoint, (-450_000., 100.), (-449_980., 105.)),
                (Tool::Ballpoint, (450_000., 500.), (450_020., 505.)),
            ],
        );
        {
            let book = lib
                .open_notebook_shared(&crate::NotebookId::parse(&nb).unwrap())
                .unwrap();
            let book = book.lock().unwrap();
            let id = crate::PageId::parse(&page).unwrap();
            book.make_whiteboard(&id).unwrap();
            let blank = book.pdf_bytes(&Default::default()).unwrap();
            book.set_template(&id, "dotted").unwrap();
            let preview = book.page_svg(&id).unwrap();
            assert!(preview.len() < 100_000 && !preview.contains("h0M"));
            let pdf = book.pdf_bytes(&Default::default()).unwrap();
            assert_eq!(
                crate::pdf::notebook::tests::contents(&pdf),
                crate::pdf::notebook::tests::contents(&blank)
            );
            assert!(
                book.export_whiteboard(&id, Some([-450_000., 0., 900_000., 600.]), true, "pdf")
                    .unwrap()
                    .len()
                    < 100_000
            );
        }
        let made = lib
            .make_ink_card(&NewInkCard {
                question: InkSide::Selection {
                    selection: InkSelection {
                        notebook: nb,
                        page,
                        strokes: vec![ids[0].clone()],
                        bbox: [-450_010., 90., -449_970., 115.],
                        png: None,
                    },
                    text: None,
                },
                answer: InkSide::Text("Answer".into()),
                deck_file: String::new(),
                both_ways: false,
                include_background: true,
            })
            .unwrap();
        let media = std::fs::read_dir(lib.root().join("Flashcards/_media"))
            .unwrap()
            .next()
            .unwrap()
            .unwrap()
            .path();
        let picture = std::fs::read_to_string(media).unwrap();
        assert!(picture.contains("<svg") && !picture.contains("h0M") && picture.len() < 100_000);
        assert!(lib.root().join(made.deck_file).is_file());
    }

    #[test]
    fn a_card_from_two_lassos() {
        let (_d, _a, lib) = lib();
        let (nb, page, ids) = notebook(
            &lib,
            &[
                (Tool::Ballpoint, (60.0, 100.0), (200.0, 104.0)),
                (Tool::Ballpoint, (60.0, 300.0), (220.0, 302.0)),
            ],
        );
        let sel = |i: usize, y: f64| InkSelection {
            notebook: nb.clone(),
            page: page.clone(),
            strokes: vec![ids[i].clone()],
            bbox: [55.0, y - 10.0, 225.0, y + 10.0],
            png: None,
        };
        let made = lib
            .make_ink_card(&NewInkCard {
                question: InkSide::Selection {
                    selection: sel(0, 100.0),
                    text: None,
                },
                answer: InkSide::Selection {
                    selection: sel(1, 300.0),
                    text: Some("Mitochondrion".into()),
                },
                deck_file: String::new(),
                both_ways: false,
                include_background: false,
            })
            .unwrap();
        assert_eq!(made.deck_file, "Flashcards/Biology.md");
        let text = std::fs::read_to_string(lib.root().join(&made.deck_file)).unwrap();
        assert!(
            text.starts_with("#flashcards/Biology\n\n![[_media/biology-p001-"),
            "{text}"
        );
        assert!(
            text.contains(".svg]]\n?\nMitochondrion\n[[Biology.ink#page="),
            "{text}"
        );
        assert!(text.contains("|Source: Biology, p. 1]]"));
        // The image holds the stroke and is readable SVG.
        let media = std::fs::read_dir(lib.root().join("Flashcards/_media"))
            .unwrap()
            .count();
        assert_eq!(media, 1);
        // It is a card to review, and the page shows its icon.
        let q = lib.study_queue("", 0, NOW).unwrap();
        assert_eq!(q.cards.len(), 1);
        assert_eq!(q.cards[0].back, "Mitochondrion");
        assert!(
            q.cards[0]
                .source
                .as_deref()
                .is_some_and(|s| s.starts_with("Biology.ink#page=p-"))
        );
        let marks = lib.page_card_marks(&nb, &page).unwrap();
        assert_eq!(marks.len(), 1);
        assert_eq!(marks[0].side, "question");
        assert_eq!(marks[0].block, made.block);
        // Update from source: the same strokes, drawn again.
        lib.update_ink_card(&made.deck_file, &made.block).unwrap();
        // A typed card with no page fails without a deck.
        assert!(
            lib.make_ink_card(&NewInkCard {
                question: InkSide::Text("Q".into()),
                answer: InkSide::Text("A".into()),
                deck_file: String::new(),
                both_ways: true,
                include_background: false,
            })
            .is_err()
        );
    }

    #[test]
    fn cornell_page_blocks() {
        let (_d, _a, lib) = lib();
        // Cue column up to 30% of 595 pt; two cues with answers beside.
        let (nb, page, _) = notebook(
            &lib,
            &[
                (Tool::Ballpoint, (30.0, 120.0), (150.0, 122.0)),
                (Tool::Ballpoint, (220.0, 120.0), (500.0, 121.0)),
                (Tool::Ballpoint, (220.0, 145.0), (480.0, 146.0)),
                (Tool::Ballpoint, (30.0, 300.0), (140.0, 301.0)),
                (Tool::Ballpoint, (220.0, 305.0), (520.0, 306.0)),
                // In the summary at the bottom.
                (Tool::Ballpoint, (30.0, 800.0), (500.0, 801.0)),
            ],
        );
        let blocks = lib.cornell_cards(&nb, &page, 0.3, 0.9).unwrap();
        assert_eq!(blocks.len(), 2);
        assert_eq!(blocks[0].question.strokes.len(), 1);
        assert_eq!(blocks[0].answer.strokes.len(), 2);
        assert_eq!(blocks[1].answer.strokes.len(), 1);
    }

    #[test]
    fn occlusion_cards_from_tape() {
        let (_d, _a, lib) = lib();
        let (nb, page, _) = notebook(
            &lib,
            &[
                (Tool::Ballpoint, (60.0, 100.0), (300.0, 100.0)),
                (Tool::Tape, (80.0, 200.0), (180.0, 200.0)),
                (Tool::Tape, (250.0, 200.0), (350.0, 200.0)),
                (Tool::Tape, (80.0, 400.0), (180.0, 400.0)),
            ],
        );
        let masks = lib.page_tape_masks(&nb, &page, None).unwrap();
        assert_eq!(masks.len(), 3);
        assert!(masks[0].rect[0] < masks[1].rect[0]);
        assert!(masks[1].rect[1] < masks[2].rect[1]);
        let made = lib.occlusion_from_tape(&nb, &page, "", None).unwrap();
        let text = std::fs::read_to_string(lib.root().join(&made.deck_file)).unwrap();
        assert!(text.contains("```inkstead-occlusion\nmode: hide-all-guess-one\nmasks:\n  - { id: 1, shape: rect, box: ["), "{text}");
        let q = lib.study_queue("", 0, NOW).unwrap();
        // One new card of a block a day.
        assert_eq!(q.new, 1);
        let st = lib.study_states(NOW).unwrap();
        let occ: Vec<_> = st
            .cards
            .iter()
            .filter(|c| c.card.form == CardForm::Occlusion)
            .collect();
        assert_eq!(occ.len(), 3);
        assert_eq!(occ[1].card.asked, 2);
        assert!(
            occ[0]
                .card
                .image
                .as_deref()
                .is_some_and(|p| p.ends_with(".svg"))
        );
        assert!(
            lib.root()
                .join(occ[0].card.image.as_deref().unwrap())
                .is_file()
        );
        // Labels, a freeform shape and the other mode.
        let mut m = masks.clone();
        m[0].label = Some("Left \"atrium\"".into());
        m.push(OcclusionMask {
            id: 4,
            shape: "path".into(),
            rect: [0.0; 4],
            d: freeform_path(
                &[(40.0, 70.0), (52.0, 71.0), (51.0, 75.0), (50.0, 80.0)],
                100.0,
                100.0,
            ),
            label: Some("Apex".into()),
        });
        lib.set_occlusion_masks(&made.deck_file, &made.block, &m, "hide-one-guess-one")
            .unwrap();
        let st = lib.study_states(NOW).unwrap();
        let occ: Vec<_> = st
            .cards
            .iter()
            .filter(|c| c.card.form == CardForm::Occlusion)
            .collect();
        assert_eq!(occ.len(), 4);
        assert_eq!(occ[0].card.back, "Left \"atrium\"");
        assert_eq!(occ[0].card.mode, "hide-one-guess-one");
        assert_eq!(occ[3].card.masks[3].d, "M0.4 0.7 L0.52 0.71 L0.5 0.8 Z");
        // A picture from the app.
        let made = lib
            .make_occlusion_card(&NewOcclusionCard {
                image: OcclusionImage::Png(vec![0x89, b'P', b'N', b'G']),
                masks: m[..1].to_vec(),
                mode: HIDE_ALL.into(),
                deck_file: "Flashcards/Heart.md".into(),
                notebook: None,
            })
            .unwrap();
        assert_eq!(made.deck_file, "Flashcards/Heart.md");
    }

    #[test]
    fn polygons_get_simpler() {
        let line: Vec<(f64, f64)> = (0..=10).map(|i| (f64::from(i), 0.0)).collect();
        assert_eq!(simplify(&line, 0.1), [(0.0, 0.0), (10.0, 0.0)]);
        let corner = [(0.0, 0.0), (5.0, 0.01), (10.0, 0.0), (10.0, 10.0)];
        assert_eq!(
            simplify(&corner, 0.1),
            [(0.0, 0.0), (10.0, 0.0), (10.0, 10.0)]
        );
    }

    #[test]
    fn occlusion_blocks_parse() {
        let text = "#flashcards\n\nIntro::x\n\n![[_media/heart-e5f6.png]]\n```inkstead-occlusion\nmode: hide-all-guess-one\nmasks:\n  - { id: 1, shape: rect, box: [0.12, 0.30, 0.20, 0.06], label: \"Left atrium\" }\n  - { id: 2, shape: rect, box: [0.55, 0.32, 0.22, 0.06], label: \"Right atrium\" }\n  - { id: 3, shape: path, d: \"M0.40 0.70 L0.52 0.71 L0.50 0.80 Z\", label: \"Apex\" }\n  - { id: 2, shape: rect, box: [0.5, 0.5, 0.1, 0.1] }\n```\n<!--SR:!2026-10-29,4,270!2026-10-30,5,270!2026-10-27,1,230-->\n\nAfter::card\n\n```inkstead-occlusion\nno image above\n```\n";
        let f = parse("Flashcards/Heart.md", text, &syntax());
        let forms: Vec<CardForm> = f.blocks.iter().map(|b| b.form).collect();
        assert_eq!(
            forms,
            [CardForm::Inline, CardForm::Occlusion, CardForm::Inline]
        );
        let o = &f.blocks[1];
        assert_eq!(o.sides(), 3);
        assert_eq!(o.schedule.len(), 3);
        assert_eq!(o.side(1).1, "Right atrium");
        assert_eq!(o.masks[2].d, "M0.40 0.70 L0.52 0.71 L0.50 0.80 Z");
        assert_eq!(o.lines, 4..12);
    }
}

mod quizzes {
    use super::*;
    use crate::study::quiz::*;

    #[test]
    fn answers_are_compared_loosely() {
        let ok = |g: &str, a: &str| check_answer(g, &[a.to_owned()]);
        assert_eq!(ok("  mitochondrion. ", "Mitochondrion"), Verdict::Right);
        assert_eq!(ok("Ecole", "École"), Verdict::Right);
        assert_eq!(ok("mitocondrion", "Mitochondrion"), Verdict::Almost);
        assert_eq!(ok("cat", "car"), Verdict::Wrong);
        assert_eq!(ok("", "x"), Verdict::Wrong);
        // Arabic: harakat, hamza forms and teh marbuta fold like search.
        assert_eq!(ok("مكتبه", "مَكْتَبَة"), Verdict::Right);
        assert_eq!(ok("احمد", "أحمد"), Verdict::Right);
        assert_eq!(
            check_answer("بغداد", &["Baghdad".into(), "بغداد".into()]),
            Verdict::Right
        );
    }

    #[test]
    fn quiz_files_parse() {
        let text = "---\ntags: [quiz]\nquiz: { shuffle: true, timeLimit: 600 }\n---\n## Which organelle makes ATP?\n- [ ] Ribosome\n- [x] Mitochondrion\n- [ ] Golgi apparatus\n\n## The nucleus contains DNA.\n- [x] True\n- [ ] False\n\n## What is the capital of Iraq?\n> Answer: Baghdad | بغداد\n\n## No answer at all\n";
        let (qs, shuffle, limit) = parse_quiz_file(text);
        assert!(shuffle);
        assert_eq!(limit, 600);
        assert_eq!(qs.len(), 3);
        assert_eq!(qs[0].kind, CHOICE);
        assert_eq!(qs[0].correct, [1]);
        assert_eq!(qs[1].options, ["True", "False"]);
        assert_eq!(qs[2].kind, TYPE);
        assert_eq!(qs[2].accepted, ["Baghdad", "بغداد"]);
    }

    fn deck(lib: &Library) {
        let mut text = String::from("#flashcards/history\n\n");
        let cards = [
            ("Fall of the Berlin Wall", "1989"),
            ("Moon landing", "1969"),
            ("End of World War II", "1945"),
            ("French Revolution", "1789"),
            ("Capital of Iraq", "Baghdad"),
            ("Capital of France", "Paris"),
            ("Capital of Egypt", "Cairo"),
            ("Capital of Japan", "Tokyo"),
            ("Boiling point of water", "100"),
            ("Freezing point of water", "0"),
        ];
        for (q, a) in cards {
            text.push_str(&format!("{q}::{a}\n\n"));
        }
        write(lib, "", "History", &text);
    }

    #[test]
    fn quizzes_from_a_deck() {
        let (_d, _a, lib) = lib();
        deck(&lib);
        let opts = QuizOptions {
            seed: 7,
            kinds: vec![CHOICE.into()],
            ..QuizOptions::default()
        };
        let quiz = lib.quiz_from_deck("history", &opts, NOW).unwrap();
        assert_eq!(quiz.questions.len(), 10);
        for q in &quiz.questions {
            assert_eq!(q.options.len(), 4);
            assert_eq!(q.correct.len(), 1);
            let right = &q.options[q.correct[0] as usize];
            // Distractors of the same kind: years with years.
            if right.len() == 4 && right.chars().all(|c| c.is_ascii_digit()) {
                let years = q
                    .options
                    .iter()
                    .filter(|o| o.len() == 4 && o.chars().all(|c| c.is_ascii_digit()))
                    .count();
                assert_eq!(years, 4, "{q:?}");
            }
        }
        // The same seed gives the same quiz.
        assert_eq!(lib.quiz_from_deck("history", &opts, NOW).unwrap(), quiz);
        // Every type mixed, with one mix and match of 4 to 6 pairs.
        let mixed = lib
            .quiz_from_deck(
                "",
                &QuizOptions {
                    seed: 3,
                    kinds: vec![MATCH.into(), TRUE_FALSE.into(), TYPE.into()],
                    count: 5,
                    ..QuizOptions::default()
                },
                NOW,
            )
            .unwrap();
        let m = mixed.questions.iter().find(|q| q.kind == MATCH).unwrap();
        assert!((4..=6).contains(&m.left.len()));
        assert_eq!(m.cards.len(), m.left.len());
        let mut seen = m.pair_of.clone();
        seen.sort_unstable();
        assert_eq!(seen, (0..m.left.len() as u32).collect::<Vec<_>>());
        assert!(
            mixed
                .questions
                .iter()
                .any(|q| q.kind == TRUE_FALSE && q.statement.is_some())
        );
        // A small deck gets no multiple choice.
        let (_d2, _a2, small) = super::lib();
        write(&small, "", "Tiny", "#flashcards\n\nA::1\n\nB::2\n");
        let q = small.quiz_from_deck("", &opts, NOW).unwrap();
        assert!(
            q.questions
                .iter()
                .all(|q| q.kind == TYPE || q.kind == TRUE_FALSE)
        );
        assert!(
            small
                .quiz_from_deck(
                    "",
                    &QuizOptions {
                        hard_only: true,
                        ..opts.clone()
                    },
                    NOW
                )
                .is_err()
        );
    }

    #[test]
    fn deck_quizzes_leave_out_occlusion_cards() {
        let (_d, _a, lib) = lib();
        deck(&lib);
        write(
            &lib,
            "",
            "Heart",
            "#flashcards/history\n\n![[_media/heart-e5f6.png]]\n```inkstead-occlusion\nmode: hide-all-guess-one\nmasks:\n  - { id: 1, shape: rect, box: [0.12, 0.30, 0.20, 0.06], label: \"Left atrium\" }\n```\n",
        );
        let quiz = lib
            .quiz_from_deck(
                "history",
                &QuizOptions {
                    seed: 5,
                    count: 50,
                    kinds: vec![CHOICE.into(), TYPE.into(), MATCH.into()],
                    ..QuizOptions::default()
                },
                NOW,
            )
            .unwrap();
        for q in &quiz.questions {
            assert!(!q.prompt.contains("heart-e5f6"), "{q:?}");
            assert!(q.right.iter().all(|r| !r.is_empty()), "{q:?}");
            assert!(q.kind != TYPE || !q.accepted.is_empty(), "{q:?}");
        }
    }

    #[test]
    fn results_and_reviews() {
        let (_d, _a, lib) = lib();
        deck(&lib);
        let quiz = lib
            .quiz_from_deck(
                "history",
                &QuizOptions {
                    kinds: vec![TYPE.into()],
                    count: 3,
                    ..QuizOptions::default()
                },
                NOW,
            )
            .unwrap();
        let answers: Vec<QuizAnswer> = quiz
            .questions
            .iter()
            .enumerate()
            .map(|(i, q)| QuizAnswer {
                question: q.prompt.clone(),
                cards: vec![q.id.clone()],
                right: i != 1,
            })
            .collect();
        // Without "counts as review" the schedule stays.
        let r = lib.quiz_finish(&quiz.source, &answers, false, NOW).unwrap();
        assert_eq!((r.score, r.of, r.wrong.len()), (2, 3, 1));
        assert_eq!(
            lib.study_card_state(&quiz.questions[0].id, NOW)
                .unwrap()
                .ratings,
            0
        );
        lib.quiz_finish(&quiz.source, &answers, true, NOW + 1)
            .unwrap();
        let s = lib
            .study_card_state(&quiz.questions[1].id, NOW + 2)
            .unwrap();
        assert_eq!(s.ratings, 1);
        assert_eq!(lib.quiz_results(&quiz.source).unwrap().len(), 2);
        assert_eq!(lib.quiz_results("other").unwrap().len(), 0);
        let file =
            std::fs::read_to_string(lib.root().join(".inkstead/study/quiz-results.jsonl")).unwrap();
        assert_eq!(file.lines().count(), 2);
        assert!(file.contains("\"quiz\":\"deck:history\""));
    }

    #[test]
    fn html_export_works_offline() {
        let (_d, _a, lib) = lib();
        let png = lib.root().join("dot.png");
        std::fs::write(&png, [0x89, b'P', b'N', b'G', 0, 1, 2]).unwrap();
        let path = write(
            &lib,
            "",
            "Quiz",
            "---\ntags: [quiz]\n---\n## Which is it? </script><b>\n![[dot.png]]\n- [x] This\n- [ ] That\n\n## Capital of Iraq?\n> Answer: Baghdad | بغداد\n",
        );
        let quiz = lib.quiz_from_file(&path, &QuizOptions::default()).unwrap();
        let html = lib.quiz_html(&quiz, "ar").unwrap();
        assert!(html.starts_with("<!doctype html>"));
        assert!(html.contains("dir=\"rtl\""));
        assert!(html.contains("data:image/png;base64,"));
        assert!(!html.contains("http://") && !html.contains("https://"));
        // The script element is not closed early by the question text.
        assert_eq!(html.matches("</script>").count(), 2);
        assert!(html.contains("بغداد"));
        assert!(html.len() < 2_000_000);
    }
}

mod timer {
    use super::*;
    use crate::study::timer::*;

    #[test]
    fn blocks_breaks_and_sessions() {
        let (_d, _a, lib) = lib();
        let t0 = NOW;
        let s = lib.timer_start(FOCUS, "Courses/Biology.ink", t0).unwrap();
        assert_eq!((s.phase.as_str(), s.block), (FOCUS, 1));
        assert_eq!(s.remaining_ms, 25 * MINUTE);
        let mirror =
            std::fs::read_to_string(lib.root().join(".inkstead/state/timer.json")).unwrap();
        assert!(mirror.contains("\"phase\": \"focus\""));
        assert!(mirror.contains("\"endsAt\": \"2026-11-02T09:25:00Z\""));
        // Paused for five minutes: the end moves along.
        lib.timer_pause(t0 + 10 * MINUTE).unwrap();
        let p = lib.timer(t0 + 14 * MINUTE).unwrap();
        assert!(p.paused);
        assert_eq!(p.remaining_ms, 15 * MINUTE);
        let r = lib.timer_resume(t0 + 15 * MINUTE).unwrap();
        assert_eq!(r.ends_at, t0 + 30 * MINUTE);
        // The block ends (the app was closed): recorded once, a short
        // break is next.
        let (s, ended) = lib.timer_tick(t0 + 40 * MINUTE).unwrap();
        assert_eq!(ended.as_deref(), Some(FOCUS));
        assert!(!s.running);
        assert_eq!(s.next, SHORT_BREAK);
        let (_, again) = lib.timer_tick(t0 + 41 * MINUTE).unwrap();
        assert!(again.is_none());
        let sessions = lib.study_sessions().unwrap();
        assert_eq!(sessions.len(), 1);
        assert_eq!(sessions[0].minutes, 25);
        let file =
            std::fs::read_to_string(lib.root().join(".inkstead/study/sessions.jsonl")).unwrap();
        assert_eq!(file.lines().count(), 1);
        // The break, then the next block counts on.
        lib.timer_start(SHORT_BREAK, "", t0 + 41 * MINUTE).unwrap();
        let s = lib.timer_skip(t0 + 42 * MINUTE).unwrap();
        assert_eq!((s.phase.as_str(), s.block), (FOCUS, 2));
        assert_eq!(s.subject, "Courses/Biology.ink");
        // Stopped before a minute: not counted.
        lib.timer_stop(t0 + 42 * MINUTE + 30_000).unwrap();
        assert_eq!(lib.study_sessions().unwrap().len(), 1);
        assert!(!lib.root().join(".inkstead/state/timer.json").exists());
        let stats = lib.timer_stats(7, t0 + DAY).unwrap();
        assert_eq!((stats.minutes, stats.blocks), (25, 1));
        assert_eq!(stats.subjects[0], ("Courses/Biology.ink".to_owned(), 25, 1));
        assert_eq!(stats.minutes_per_day[5], 25);
    }

    #[test]
    fn auto_continue_runs_the_cycle() {
        let (_d, _a, lib) = lib();
        lib.set_setting(crate::study::timer::keys::AUTO_CONTINUE, "true")
            .unwrap();
        lib.set_setting(crate::study::timer::keys::LONG_EVERY, "2")
            .unwrap();
        lib.set_setting(crate::study::timer::keys::DAILY_LINE, "true")
            .unwrap();
        lib.timer_start(FOCUS, "Biology.md", NOW).unwrap();
        // Off for an hour: focus 25, break 5, focus 25, then the long break.
        let (s, ended) = lib.timer_tick(NOW + 60 * MINUTE).unwrap();
        assert_eq!(ended.as_deref(), Some(FOCUS));
        assert_eq!((s.phase.as_str(), s.block), (LONG_BREAK, 2));
        assert_eq!(s.ends_at, NOW + 70 * MINUTE);
        assert_eq!(lib.study_sessions().unwrap().len(), 2);
        let (s, _) = lib.timer_tick(NOW + 71 * MINUTE).unwrap();
        assert_eq!((s.phase.as_str(), s.block), (FOCUS, 1));
        // The daily note got a line per block.
        let date = crate::templates::local_time(NOW)
            .format("%Y-%m-%d")
            .to_string();
        let daily = lib.daily_note(&date).unwrap();
        let text = std::fs::read_to_string(lib.root().join(&daily.path)).unwrap();
        assert_eq!(text.matches("- 25 min Biology").count(), 2, "{text}");
        assert!(lib.timer_start("nap", "", NOW).is_err());
    }

    #[test]
    fn the_stopwatch_and_focus_mode() {
        let (_d, _a, lib) = lib();
        lib.timer_start(STOPWATCH, "#physics", NOW).unwrap();
        let s = lib.timer(NOW + 3 * MINUTE).unwrap();
        assert_eq!((s.elapsed_ms, s.ends_at), (3 * MINUTE, 0));
        let done = lib.timer_stop(NOW + 3 * MINUTE).unwrap().unwrap();
        assert_eq!((done.minutes, done.kind.as_str()), (3, STOPWATCH));
        assert!(lib.focus_status().is_none());
        lib.focus_begin(Some(1), NOW).unwrap();
        // After a crash the record is still there.
        assert_eq!(
            lib.focus_status(),
            Some(FocusRecord {
                since: NOW,
                dnd_before: Some(1)
            })
        );
        assert_eq!(lib.focus_end().unwrap().unwrap().dnd_before, Some(1));
        assert!(lib.focus_status().is_none());
    }
}

fn lines_now(file: &std::fs::DirEntry) -> String {
    std::fs::read_to_string(file.path()).unwrap()
}

#[test]
fn a_typed_card_is_made_in_one_step_and_undo_takes_it_out_again() {
    // #185, the simple form: Front and Back typed, Add card, and Undo on
    // the toast.
    use crate::study::ink::{InkSide, NewInkCard};
    let (_d, _data, lib) = lib();
    let deck = "Flashcards/Cell biology.md";
    let card = |q: &str, a: &str, both: bool| NewInkCard {
        question: InkSide::Text(q.into()),
        answer: InkSide::Text(a.into()),
        deck_file: deck.into(),
        both_ways: both,
        include_background: false,
    };
    let first = lib
        .make_ink_card(&card("What does the mitochondrion make?", "ATP", false))
        .unwrap();
    assert_eq!(first.deck_file, deck);
    let after_first = std::fs::read_to_string(lib.root().join(deck)).unwrap();
    assert!(
        after_first.ends_with("What does the mitochondrion make?\n?\nATP\n"),
        "{after_first}"
    );
    assert_eq!(lib.study_queue("", 0, NOW).unwrap().cards.len(), 1);

    // Both ways (Advanced) is two cards for one question.
    let both = lib
        .make_ink_card(&card("DNA", "Carries the genetic code", true))
        .unwrap();
    let cards_in = |lib: &Library| -> u32 {
        lib.file_cards(deck)
            .unwrap()
            .parsed
            .blocks
            .iter()
            .map(|b| b.sides())
            .sum()
    };
    assert_eq!(cards_in(&lib), 3);

    // Undo takes the last card out and leaves the file as it was.
    assert!(lib.remove_card(deck, &both.block).unwrap());
    assert_eq!(
        std::fs::read_to_string(lib.root().join(deck)).unwrap(),
        after_first
    );
    assert_eq!(cards_in(&lib), 1);
    assert!(!lib.remove_card(deck, &both.block).unwrap());
    // An empty side is refused, so Add card stays off.
    assert!(
        lib.make_ink_card(&card("Only a front", " ", false))
            .is_err()
    );
}

#[test]
fn deck_retention_counts_only_reviews_in_the_requested_period() {
    let (_d, _a, lib) = lib();
    let retention = |deck, days, now| {
        let s = lib.study_stats(deck, days, now).unwrap();
        (s.retention_period, s.reviews_period)
    };
    assert_eq!(retention("", 30, NOW), (None, 0));
    write(&lib, "", "Bio", "#flashcards/bio\n\nQ::A\n");
    let id = &lib.study_queue("bio", 0, NOW).unwrap().cards[0].id;
    let first = lib.study_rate(id, 4, 1000, NOW).unwrap();
    assert_eq!(first.phase, Phase::Review);
    assert_eq!(retention("bio", 30, NOW), (None, 0));
    let next = lib.study_rate(id, 3, 1000, first.due).unwrap();
    assert_eq!(retention("bio", 1, first.due), (Some(100.0), 1));
    lib.study_rate(id, 1, 1000, next.due).unwrap();
    assert_eq!(retention("bio", 1, next.due), (Some(0.0), 1));
    assert_eq!(retention("bio", 365, next.due), (Some(50.0), 2));
    assert_eq!(retention("other", 365, next.due), (None, 0));
    assert_eq!(retention("bio", 1, next.due + DAY), (None, 0));
}
