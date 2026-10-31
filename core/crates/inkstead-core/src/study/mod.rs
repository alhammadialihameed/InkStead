// SPDX-License-Identifier: GPL-3.0-or-later

//! Study (M7): flashcards in Markdown (LRN-03), spaced repetition with
//! FSRS (LRN-04), study sessions and statistics (LRN-05).
//!
//! Cards live in plain Markdown notes, in the syntax of the Obsidian
//! Spaced Repetition plugin. Their ids live in each note's card table; the
//! review history and presets in the synced `study` document, mirrored to
//! `.inkstead/study/`. Card states are worked out from the history and kept
//! in memory while the history stays the same.

pub mod cards;
pub mod history;
mod identity;
pub mod ink;
pub mod occlusion;
pub mod quiz;
pub mod schedule;
mod session;
pub mod sr;
mod stats;
pub mod timer;
mod train;

use std::collections::HashMap;
use std::sync::{Arc, Mutex, OnceLock};

use crate::doc::note::{Note, note_doc_id};
use crate::error::{Error, Result};
use crate::library::{ChangeKind, Library};
use crate::paths;
use crate::templates::{setting_bool, setting_json, setting_str};
use crate::tree::ItemKind;

pub use cards::{
    CardForm, CardSyntax, CardWarning, ClozeGap, OcclusionMask, ParsedBlock, ParsedFile,
};
pub use history::{EventKind, Preset, ReviewEvent};
pub use schedule::{CardState, Phase};
pub use session::{DeckCount, RatingPreview, StudyOverview, StudyQueue, StudySummary};
pub use stats::StudyStats;
pub use train::TrainReport;

/// One card to review: a side of a card block.
#[derive(Clone, Debug, PartialEq)]
pub struct StudyCard {
    /// `c_…` for the first side; `c_….r` for the other way round, `c_….g<n>`
    /// for cloze group `n`.
    pub id: String,
    /// The block's id.
    pub block: String,
    pub path: String,
    /// First line of the block (from 0).
    pub line: u32,
    pub deck: String,
    pub form: CardForm,
    /// Side of the block (from 0).
    pub side: u32,
    /// Front and back, as Markdown. For an occlusion card the front is the
    /// image line and the back the asked shapes' labels.
    pub front: String,
    pub back: String,
    /// Occlusion cards (LRN-07): the image's item path, the shapes, the
    /// mode and the id of the shapes asked.
    pub image: Option<String>,
    pub masks: Vec<cards::OcclusionMask>,
    pub mode: String,
    pub asked: u32,
    /// For a card made from handwriting: the link to its page
    /// (`Biology.ink#page=p-…`).
    pub source: Option<String>,
}

/// A card block of a note, for the editor's margin (LRN-03).
#[derive(Clone, Debug, PartialEq)]
pub struct CardMark {
    pub id: String,
    /// First and last line (from 0).
    pub line: u32,
    pub end_line: u32,
    pub form: CardForm,
    pub deck: String,
    /// Cards it gives (0 without an answer).
    pub sides: u32,
    pub warning: Option<CardWarning>,
}

/// The card blocks of one note with their ids.
#[derive(Clone, Debug, Default)]
pub(crate) struct FileCards {
    pub parsed: ParsedFile,
    pub ids: Vec<identity::Assigned>,
}

/// The id of side `side` of block `block`.
pub fn side_id(block: &ParsedBlock, id: &str, side: u32) -> String {
    match block.form {
        CardForm::Cloze => {
            let groups = block.groups();
            format!(
                "{id}.g{}",
                groups.get(side as usize).copied().unwrap_or(side + 1)
            )
        }
        CardForm::Occlusion => {
            let groups = block.groups();
            format!(
                "{id}.m{}",
                groups.get(side as usize).copied().unwrap_or(side + 1)
            )
        }
        _ if side == 0 => id.to_owned(),
        _ => format!("{id}.r"),
    }
}

/// The block id of a card id.
pub fn block_of(card: &str) -> &str {
    card.split_once('.').map_or(card, |(b, _)| b)
}

type FileKey = (String, String);
type FileEntry = (i64, u64, Arc<FileCards>);

/// Parsed notes, by library and path, kept while their size and time stay.
fn catalog() -> &'static Mutex<HashMap<FileKey, FileEntry>> {
    static CACHE: OnceLock<Mutex<HashMap<FileKey, FileEntry>>> = OnceLock::new();
    CACHE.get_or_init(Mutex::default)
}

/// Setting keys (synced, JSON values).
pub mod keys {
    pub const DECK_TAG: &str = "study.deckTag";
    pub const FOLDER_DECKS: &str = "study.folderDecks";
    pub const CLOZE_HIGHLIGHT: &str = "study.cloze.highlight";
    pub const CLOZE_BRACES: &str = "study.cloze.braces";
    pub const CLOZE_BOLD: &str = "study.cloze.bold";
    /// `{"inline":"::","inlineBoth":":::","multi":"?","multiBoth":"??"}`.
    pub const SEPARATORS: &str = "study.separators";
    /// `plugin` (only in vaults with the Spaced Repetition plugin) or
    /// `never`.
    pub const WRITE_SR: &str = "study.writeSr";
    /// Hour a study day starts, 0 to 23.
    pub const DAY_START: &str = "study.dayStart";
    /// Cards a day, 0 for none.
    pub const DAILY_GOAL: &str = "study.dailyGoal";
}

impl Library {
    /// The card syntax of this library (LRN-03 settings).
    pub fn card_syntax(&self) -> CardSyntax {
        let mut s = CardSyntax::default();
        if let Some(tag) = setting_str(self, keys::DECK_TAG) {
            let tag = tag.trim().trim_start_matches('#');
            if !tag.is_empty() {
                s.deck_tag = tag.to_owned();
            }
        }
        s.folder_decks = setting_bool(self, keys::FOLDER_DECKS, false);
        s.cloze_highlight = setting_bool(self, keys::CLOZE_HIGHLIGHT, true);
        s.cloze_braces = setting_bool(self, keys::CLOZE_BRACES, true);
        s.cloze_bold = setting_bool(self, keys::CLOZE_BOLD, false);
        if let Some(serde_json::Value::Object(m)) = setting_json(self, keys::SEPARATORS) {
            let get = |k: &str, into: &mut String| {
                if let Some(v) = m.get(k).and_then(|v| v.as_str()).map(str::trim)
                    && !v.is_empty()
                {
                    *into = v.to_owned();
                }
            };
            get("inline", &mut s.inline);
            get("inlineBoth", &mut s.inline_both);
            get("multi", &mut s.multi);
            get("multiBoth", &mut s.multi_both);
        }
        s
    }

    /// True when ratings write `<!--SR:…-->` comments into the notes: the
    /// setting allows it and the library is a vault with the Obsidian
    /// Spaced Repetition plugin (LRN-03).
    pub fn writes_sr_comments(&self) -> bool {
        setting_str(self, keys::WRITE_SR).as_deref() != Some("never")
            && sr::plugin_present(self.root())
    }

    pub(crate) fn study_days(&self) -> schedule::Days {
        let hour = setting_json(self, keys::DAY_START)
            .and_then(|v| v.as_u64())
            .unwrap_or(4)
            .min(23) as u32;
        schedule::Days::local(hour)
    }

    /// The card blocks of a note with their ids. New cards get an id in
    /// the note's card table here.
    pub(crate) fn file_cards(&self, rel: &str) -> Result<Arc<FileCards>> {
        let live = self.open_note_if_live(rel);
        let abs = paths::fs_path(self.root(), rel);
        let stamp = std::fs::metadata(&abs)
            .map(|m| (crate::util::mtime_ms(&m), m.len()))
            .unwrap_or((0, 0));
        let key = (self.id().to_owned(), rel.to_owned());
        if live.is_none()
            && let Some((t, s, cards)) = catalog()
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .get(&key)
            && (*t, *s) == stamp
        {
            return Ok(Arc::clone(cards));
        }
        let text = match &live {
            Some(n) => n.text(),
            None => std::fs::read_to_string(&abs).unwrap_or_default(),
        };
        let syntax = self.card_syntax();
        let parsed = cards::parse(rel, &text, &syntax);
        let ids = if parsed.blocks.is_empty() {
            Vec::new()
        } else {
            self.assign_ids(rel, &text, &parsed, live.as_ref())?
        };
        let cards = Arc::new(FileCards { parsed, ids });
        if live.is_none() {
            catalog()
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .insert(key, (stamp.0, stamp.1, Arc::clone(&cards)));
        }
        Ok(cards)
    }

    fn assign_ids(
        &self,
        rel: &str,
        text: &str,
        parsed: &ParsedFile,
        live: Option<&Arc<Note>>,
    ) -> Result<Vec<identity::Assigned>> {
        let id = self
            .item_id(rel)
            .ok_or_else(|| Error::NotFound(format!("note {rel}")))?;
        let doc_id = note_doc_id(&id);
        let fresh;
        let note: &Note = match live {
            Some(n) => n,
            None => {
                fresh = Note::open(
                    Arc::clone(self.log()),
                    doc_id.clone(),
                    rel.to_owned(),
                    paths::fs_path(self.root(), rel),
                    None,
                )?;
                &fresh
            }
        };
        // The document may hold a newer text than the file (not saved yet);
        // anchors are offsets in the document's text.
        let doc_text = note.text();
        let map = crate::text::Utf16Map::new(text);
        let same = doc_text == text;
        let mut anchors = note.card_anchors();
        if !same {
            // Offsets in the document do not fit this text: match on the
            // questions only.
            for a in &mut anchors {
                a.at = None;
            }
        }
        let keys: Vec<identity::BlockKey<'_>> = parsed
            .blocks
            .iter()
            .map(|b| identity::BlockKey {
                start: map.at(b.range.start),
                end: map.at(b.range.end),
                question: b.question.as_str(),
            })
            .collect();
        let assigned = identity::assign(&doc_id, &keys, &anchors);
        if same {
            let new: Vec<(String, u32, String)> = assigned
                .iter()
                .zip(&keys)
                .filter(|(a, _)| a.new)
                .map(|(a, k)| (a.id.clone(), k.start, k.question.to_owned()))
                .collect();
            if !new.is_empty() {
                let update = note.add_card_anchors(&new)?;
                if live.is_none()
                    && let Some(open) = self.open_note_if_live(rel)
                {
                    open.apply_own_update(&update)?;
                }
            }
        }
        Ok(assigned)
    }

    /// The card blocks of a note, for the editor's margin.
    pub fn card_marks(&self, path: &str) -> Result<Vec<CardMark>> {
        let rel = paths::normalize(path)?;
        let cards = self.file_cards(&rel)?;
        Ok(cards
            .parsed
            .blocks
            .iter()
            .zip(&cards.ids)
            .map(|(b, a)| CardMark {
                id: a.id.clone(),
                line: b.lines.start,
                end_line: b.lines.end,
                form: b.form,
                deck: b.deck.clone(),
                sides: b.sides(),
                warning: b.warning,
            })
            .collect())
    }

    /// True when the note's front matter is not valid YAML (its deck tag
    /// was not read).
    pub fn card_yaml_error(&self, path: &str) -> Result<bool> {
        let rel = paths::normalize(path)?;
        Ok(self.file_cards(&rel)?.parsed.yaml_error)
    }

    /// Every note that holds cards, with its blocks.
    pub(crate) fn all_file_cards(&self) -> Result<Vec<(String, Arc<FileCards>)>> {
        let mut out = Vec::new();
        for s in self.walk("")? {
            if s.kind != ItemKind::Note {
                continue;
            }
            // A note that cannot be read holds no cards for now.
            let Ok(cards) = self.file_cards(&s.path) else {
                continue;
            };
            if !cards.parsed.blocks.is_empty() {
                out.push((s.path, cards));
            }
        }
        out.sort_by(|a, b| crate::text::natural_cmp(&a.0, &b.0));
        Ok(out)
    }

    /// Every card to review in the library, in file order, with the SM-2
    /// schedule of its comment (if any) and its aliases.
    pub(crate) fn all_cards(&self) -> Result<Vec<CardEntry>> {
        let mut out = Vec::new();
        for (path, cards) in self.all_file_cards()? {
            for (b, a) in cards.parsed.blocks.iter().zip(&cards.ids) {
                for side in 0..b.sides() {
                    let (front, back) = b.side(side);
                    let image = (b.form == CardForm::Occlusion)
                        .then(|| cards::embed_target(&b.question))
                        .flatten()
                        .map(|t| {
                            self.embed_path(&path, &t, b.question.starts_with("![["))
                                .unwrap_or(t)
                        });
                    out.push(CardEntry {
                        card: StudyCard {
                            id: side_id(b, &a.id, side),
                            block: a.id.clone(),
                            path: path.clone(),
                            line: b.lines.start,
                            deck: b.deck.clone(),
                            form: b.form,
                            side,
                            front,
                            back,
                            image,
                            masks: b.masks.clone(),
                            mode: b.mode.clone(),
                            source: b.source.clone(),
                            asked: if b.form == CardForm::Occlusion {
                                b.groups().get(side as usize).copied().unwrap_or(0)
                            } else {
                                0
                            },
                        },
                        sm2: b.schedule.get(side as usize).cloned(),
                        aliases: a.aliases.iter().map(|al| side_id(b, al, side)).collect(),
                    });
                }
            }
        }
        Ok(out)
    }

    /// Tells the apps the study state changed.
    pub(crate) fn notify_study(&self) {
        self.notify(ChangeKind::Settings, Some(history::STUDY_DOC.to_owned()));
    }

    /// An update to the study document from another device.
    pub(crate) fn apply_study_update(&self, update: &[u8]) -> Result<()> {
        let doc = self.study_doc()?;
        doc.apply_logged(update)?;
        session::forget_states(self.id());
        history::write_files(self.root(), &doc.events());
        history::write_presets_file(self.root(), &doc.presets());
        self.write_timer_mirror(&doc.timer());
        self.notify_study();
        Ok(())
    }

    pub(crate) fn study_doc(&self) -> Result<Arc<history::StudyDoc>> {
        self.study.get(self.log(), self.root())
    }
}

/// A card with what scheduling needs of its block.
#[derive(Clone, Debug)]
pub(crate) struct CardEntry {
    pub card: StudyCard,
    pub sm2: Option<sr::SrSchedule>,
    pub aliases: Vec<String>,
}

#[cfg(test)]
mod tests;
