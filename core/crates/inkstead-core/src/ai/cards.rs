// SPDX-License-Identifier: GPL-3.0-or-later

//! Cards from a whole note (LRN-16, Q-LRN-13): the model writes
//! question-and-answer and cloze cards from every source of the note, the
//! core checks each answer against the note, and the cards open as a draft.
//! Nothing joins a deck before the person keeps it; kept cards are written
//! into the deck file like hand-made cards (LRN-03), each with a link back
//! to where it came from, and are scheduled with FSRS like any card.
//!
//! Drafts are not stored.
//!
//! Privacy: the cards are made by the engine chosen for "Cards and quiz
//! questions" (AUD-22), the local model by default. An external engine
//! only runs after the consent sheet (AUD-20), and `#private` notes never
//! reach one.

use serde::{Deserialize, Serialize};

use super::config::Feature;
use super::model::AiError;
use super::plan::{Outcome, Plan, PlanItem, SummaryTarget, Task};
use super::{Assistant, chunk};
use crate::paths;
use crate::study::cards::{self as study_cards, CardForm};
use crate::templates::setting_json;

/// `{"perThousandWords": 8, "types": "both"}`, synced.
pub const CARDS_KEY: &str = "ai.cards";

/// Which cards to write.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum CardTypes {
    #[default]
    Both,
    /// Question and answer only.
    Questions,
    Cloze,
}

impl CardTypes {
    pub fn as_str(self) -> &'static str {
        match self {
            CardTypes::Both => "both",
            CardTypes::Questions => "questions",
            CardTypes::Cloze => "cloze",
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        match s {
            "both" => Some(CardTypes::Both),
            "questions" => Some(CardTypes::Questions),
            "cloze" => Some(CardTypes::Cloze),
            _ => None,
        }
    }
}

fn eight() -> u32 {
    8
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CardsSettings {
    /// Cards per 1,000 words: about 8.
    #[serde(default = "eight")]
    pub per_thousand_words: u32,
    #[serde(default)]
    pub types: CardTypes,
}

impl Default for CardsSettings {
    fn default() -> Self {
        CardsSettings {
            per_thousand_words: 8,
            types: CardTypes::Both,
        }
    }
}

/// How many cards a note of `words` words asks for.
pub fn card_count(words: usize, per_thousand: u32) -> u32 {
    let per = per_thousand.clamp(1, 40) as usize;
    u32::try_from((words * per).div_ceil(1000))
        .unwrap_or(u32::MAX)
        .clamp(3, 40)
}

pub fn cards_prompt(count: u32, types: CardTypes, language: &str) -> String {
    let kinds = match types {
        CardTypes::Both => "Mix question-and-answer cards and cloze cards.",
        CardTypes::Questions => "Write only question-and-answer cards.",
        CardTypes::Cloze => "Write only cloze cards.",
    };
    format!(
        "You write flashcards about the user's notes, to remember them. Use only the numbered passages you are given; every answer must be stated in them. Write {count} cards. {kinds} A question-and-answer card is two lines: \"Q: \" and the question, then \"A: \" and a short answer. A cloze card is one line: \"C: \" and a sentence from the notes with the part to remember in double braces, like {{{{this}}}}. End each card's last line with the numbers of the passages it comes from in square brackets, like [2]. Put a blank line between cards and write nothing else. {}",
        super::summary::language_instruction(language)
    )
}

/// A card as the model wrote it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RawCard {
    pub cloze: bool,
    /// The question, or the cloze sentence with `{{gap}}`.
    pub question: String,
    /// The answer, or the gap.
    pub answer: String,
    pub refs: Vec<u32>,
}

/// Splits `[2][5]` off the end of a line.
fn take_refs(line: &str) -> (String, Vec<u32>) {
    let mut text = line.trim_end().to_owned();
    let mut refs = Vec::new();
    while text.ends_with(']') {
        let Some(i) = text.rfind('[') else { break };
        let Ok(n) = text[i + 1..text.len() - 1].trim().parse::<u32>() else {
            break;
        };
        refs.insert(0, n);
        text.truncate(i);
        text = text.trim_end().to_owned();
    }
    (text, refs)
}

/// The cards of an answer; anything else is dropped.
pub fn parse_cards(text: &str) -> Vec<RawCard> {
    let mut out = Vec::new();
    let mut question: Option<String> = None;
    for line in text.lines().map(str::trim) {
        if let Some(q) = line.strip_prefix("Q:") {
            question = Some(q.trim().to_owned());
        } else if let Some(a) = line.strip_prefix("A:") {
            let (answer, refs) = take_refs(a.trim());
            if let Some(q) = question.take()
                && !q.is_empty()
                && !answer.is_empty()
            {
                out.push(RawCard {
                    cloze: false,
                    question: q,
                    answer,
                    refs,
                });
            }
        } else if let Some(c) = line.strip_prefix("C:") {
            let (sentence, refs) = take_refs(c.trim());
            if let (Some(i), Some(j)) = (sentence.find("{{"), sentence.find("}}"))
                && i + 2 < j
            {
                let gap = sentence[i + 2..j].trim().to_owned();
                out.push(RawCard {
                    cloze: true,
                    question: sentence.clone(),
                    answer: gap,
                    refs,
                });
            }
        }
    }
    out
}

/// A card in the draft list.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CardDraft {
    pub cloze: bool,
    /// The question, or the cloze sentence with `{{gap}}`.
    pub question: String,
    pub answer: String,
    /// Where it came from: `Biology/Cells#Nucleus`.
    pub source: String,
    /// "Cells": the label of the link back.
    pub source_label: String,
    /// The same question is in the deck already: "Already in deck",
    /// unticked.
    pub already_in_deck: bool,
    /// Ticked in the draft list.
    pub keep: bool,
}

/// The draft list: the cards, and how many were dropped because their
/// answer was not found in the note.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct CardDrafts {
    pub cards: Vec<CardDraft>,
    pub dropped: u32,
}

fn words_of(s: &str) -> Vec<String> {
    crate::text::fold(s)
        .split(|c: char| !c.is_alphanumeric())
        .filter(|w| w.chars().count() >= 3)
        .map(str::to_owned)
        .collect()
}

/// Whether `answer` is found in `source`: most of its words (all of them
/// for short answers) are there.
pub fn supported(answer: &str, source: &str) -> bool {
    let words = words_of(answer);
    if words.is_empty() {
        return crate::text::fold(source).contains(&crate::text::fold(answer.trim()));
    }
    let hay: std::collections::HashSet<String> = words_of(source).into_iter().collect();
    let found = words.iter().filter(|w| hay.contains(*w)).count();
    if words.len() <= 3 {
        found == words.len()
    } else {
        found * 10 >= words.len() * 7
    }
}

/// A question as it is compared for "Already in deck".
fn same_key(question: &str) -> String {
    // Without the link back to the source.
    let mut q = question.to_owned();
    while let Some(i) = q.find("[[") {
        let Some(j) = q[i..].find("]]") else { break };
        q.replace_range(i..i + j + 2, "");
    }
    let cleaned = q.replace("{{", "").replace("}}", "").replace("==", "");
    words_of(&cleaned).join(" ")
}

/// The card block written into a deck file, like a hand-made card: a
/// question, the `?` line and the answer, or a cloze sentence with
/// `==gap==`, then the link back to the source.
pub fn card_block(card: &CardDraft, separator: &str) -> String {
    let link = format!(
        "[[{}|Source: {}]]",
        card.source,
        card.source_label.replace(['[', ']', '|'], "")
    );
    if card.cloze {
        let sentence = card
            .question
            .replacen("{{", "==", 1)
            .replacen("}}", "==", 1);
        format!("{sentence} {link}")
    } else {
        format!(
            "{}\n{separator}\n{}\n{link}",
            card.question.trim(),
            card.answer.trim()
        )
    }
}

impl Assistant {
    pub fn cards_settings(&self) -> CardsSettings {
        setting_json(&self.lib, CARDS_KEY)
            .and_then(|v| serde_json::from_value(v).ok())
            .unwrap_or_default()
    }

    pub fn set_cards_settings(&self, settings: &CardsSettings) -> Result<(), AiError> {
        let mut s = settings.clone();
        s.per_thousand_words = s.per_thousand_words.clamp(1, 40);
        let value = serde_json::to_string(&s).map_err(|e| AiError::Invalid(e.to_string()))?;
        Ok(self.lib.set_setting(CARDS_KEY, &value)?)
    }

    /// Step one of "Make cards from this note": every source of the note.
    pub fn prepare_cards(&self, path: &str, key: Option<String>) -> Result<Plan, AiError> {
        let target = SummaryTarget::Item {
            path: path.to_owned(),
            pages: None,
        };
        let mut plan = self.prepare_summary_as(Feature::Cards, &target, None, key)?;
        let words: usize = plan.items.iter().map(|i| chunk::word_count(&i.text)).sum();
        let settings = self.cards_settings();
        plan.notices
            .retain(|n| !matches!(n, super::plan::Notice::InParts(_)));
        plan.task = Task::Cards {
            count: card_count(words, settings.per_thousand_words),
            types: settings.types,
            language: self.settings().summary_language.clone(),
        };
        Ok(plan)
    }

    /// The draft list from the answer of a cards plan. Cards whose answer
    /// is not in the passages they cite are dropped; cards whose question
    /// is in `deck_file` already are marked and unticked.
    pub fn card_drafts(
        &self,
        plan: &Plan,
        outcome: &Outcome,
        deck_file: Option<&str>,
    ) -> Result<CardDrafts, AiError> {
        if !matches!(plan.task, Task::Cards { .. }) {
            return Err(AiError::Invalid("not a cards plan".into()));
        }
        let existing: std::collections::HashSet<String> = match deck_file {
            Some(f) if !f.trim().is_empty() => {
                let rel = paths::normalize(f)?;
                let text = std::fs::read_to_string(paths::fs_path(self.lib.root(), &rel))
                    .unwrap_or_default();
                let syntax = self.lib.card_syntax();
                study_cards::parse(&rel, &text, &syntax)
                    .blocks
                    .iter()
                    .filter(|b| b.form != CardForm::Occlusion)
                    .map(|b| same_key(&b.question))
                    .collect()
            }
            _ => Default::default(),
        };
        let items: Vec<&PlanItem> = plan.items.iter().filter(|i| i.included).collect();
        let mut drafts = CardDrafts::default();
        let mut seen = std::collections::HashSet::new();
        // The answer as it arrived: `outcome.text` has the numbers checked.
        for raw in parse_cards(&outcome.text) {
            let cited: Vec<&&PlanItem> = items.iter().filter(|i| raw.refs.contains(&i.n)).collect();
            let text: String = if cited.is_empty() {
                items
                    .iter()
                    .map(|i| i.text.as_str())
                    .collect::<Vec<_>>()
                    .join("\n")
            } else {
                cited
                    .iter()
                    .map(|i| i.text.as_str())
                    .collect::<Vec<_>>()
                    .join("\n")
            };
            if !supported(&raw.answer, &text) {
                drafts.dropped += 1;
                continue;
            }
            let key = same_key(&raw.question);
            if !seen.insert(key.clone()) {
                continue;
            }
            let from = cited
                .first()
                .copied()
                .copied()
                .or_else(|| items.first().copied());
            let (source, source_label) = match from {
                Some(i) => (
                    i.anchor.link(&i.path),
                    paths::name(&i.path)
                        .trim_end_matches(".md")
                        .trim_end_matches(".ink")
                        .to_owned(),
                ),
                None => (String::new(), String::new()),
            };
            let already = existing.contains(&key);
            drafts.cards.push(CardDraft {
                cloze: raw.cloze,
                question: raw.question,
                answer: raw.answer,
                source,
                source_label,
                already_in_deck: already,
                keep: !already,
            });
        }
        Ok(drafts)
    }

    /// "Keep" in the draft list: writes the ticked cards into `deck_file`
    /// (made with the deck tag when new), like hand-made cards. Returns how
    /// many were added.
    ///
    /// Cards made from an encrypted note, a note in an encrypted folder or
    /// a locked notebook go only into a deck that is encrypted too: into a
    /// plain deck their text would leave the encryption. That needs the
    /// person's own step, `keep_cards_from_private` (refused with
    /// `Blocked` here).
    pub fn keep_cards(
        &self,
        deck_file: &str,
        deck_name: &str,
        cards: &[CardDraft],
    ) -> Result<u32, AiError> {
        if self.cards_leave_encryption(deck_file, cards) {
            return Err(AiError::Blocked(
                "These cards come from an encrypted note. Keep them in an encrypted deck, or choose to keep them in this deck anyway.".into(),
            ));
        }
        self.keep_cards_with(deck_file, deck_name, cards)
    }

    /// "Keep in this deck anyway": the person chose to write cards made
    /// from an encrypted note or a locked notebook into a plain deck.
    pub fn keep_cards_from_private(
        &self,
        deck_file: &str,
        deck_name: &str,
        cards: &[CardDraft],
    ) -> Result<u32, AiError> {
        self.keep_cards_with(deck_file, deck_name, cards)
    }

    /// True when a kept card comes from an encrypted or locked item and the
    /// deck is not encrypted.
    pub fn cards_leave_encryption(&self, deck_file: &str, cards: &[CardDraft]) -> bool {
        let deck = deck_file.trim();
        let deck_private = self.lib.hidden_from_assistant(deck)
            || self.lib.in_encrypted_folder(deck)
            || crate::vault::is_encrypted_path(deck);
        if deck_private {
            return false;
        }
        cards.iter().filter(|c| c.keep).any(|c| {
            let item = c.source.split('#').next().unwrap_or_default().trim();
            !item.is_empty()
                && (self.lib.hidden_from_assistant(item)
                    || self.lib.hidden_from_assistant(&format!("{item}.md")))
        })
    }

    fn keep_cards_with(
        &self,
        deck_file: &str,
        deck_name: &str,
        cards: &[CardDraft],
    ) -> Result<u32, AiError> {
        let kept: Vec<&CardDraft> = cards
            .iter()
            .filter(|c| c.keep && !c.question.trim().is_empty() && !c.answer.trim().is_empty())
            .collect();
        if kept.is_empty() {
            return Ok(0);
        }
        let deck = self.lib.ensure_deck(deck_file, deck_name)?;
        let separator = self.lib.card_syntax().multi;
        let blocks: Vec<String> = kept.iter().map(|c| card_block(c, &separator)).collect();
        self.lib.edit_text(&deck, |text| {
            let mut t = text.trim_end_matches('\n').to_owned();
            for b in &blocks {
                if !t.is_empty() {
                    t.push_str("\n\n");
                }
                t.push_str(b);
            }
            t.push('\n');
            Some(t)
        })?;
        Ok(u32::try_from(kept.len()).unwrap_or(u32::MAX))
    }
}
