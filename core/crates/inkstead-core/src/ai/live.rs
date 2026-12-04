// SPDX-License-Identifier: GPL-3.0-or-later

//! Asking in the moment: about a selection (AUD-24) and during a recording
//! (AUD-25). Both are questions in the sense of AUD-17, with their own
//! sources and switches, and follow-ups through the same conversation, so
//! "Continue in Ask" carries on where the card left off.
//!
//! - A selection goes along as its recognized text and maths. The engines
//!   here take text only; when the app has a picture of the selection the
//!   plan says so ([`Notice::TextOnly`]), and the card can say it.
//! - During a recording the answer comes from the transcript so far and
//!   the note itself. Transcript passages carry their time, so each answer
//!   says when it was said and a tap plays from there. The questions and
//!   answers are kept in the recording's `.vtt` as a `NOTE Questions`
//!   block ([`with_questions`]); edits of the transcript keep it.
//!
//! Privacy: the plan names the engine and every passage before anything
//! is sent; an external engine needs the consent sheet (AUD-20), and a
//! `#private` note never reaches one. Nothing is stored unless the person
//! saves the chat, puts the answer on the page, or asks during a recording.

use super::chunk::{PASSAGE_TOKENS, estimate_tokens, passages};
use super::config::Feature;
use super::model::AiError;
use super::plan::{Notice, Outcome, Plan, PlanItem, Task};
use super::sources::{Anchor, ItemRef, Segment, SourceKind, gather};
use super::{Assistant, ask::Conversation};
use crate::paths;

/// The three suggestions on the "Ask" card.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Suggestion {
    Explain,
    Check,
    Summarize,
}

impl Suggestion {
    /// The question sent for a suggestion. The apps may send their own,
    /// translated, text instead; the answer follows the question's
    /// language.
    pub fn question(self) -> &'static str {
        match self {
            Suggestion::Explain => "Explain this.",
            Suggestion::Check => "Check this for mistakes, step by step.",
            Suggestion::Summarize => "Summarize this.",
        }
    }
}

/// A line of the live transcript.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TranscriptLine {
    pub start_ms: u64,
    pub end_ms: u64,
    pub text: String,
}

/// A pause this long between two words starts a new line.
const LINE_GAP_MS: u64 = 1_200;
/// A line holds at most this many words.
const LINE_WORDS: usize = 18;

/// The live transcript the core keeps while recording (AUD-08 step 8) as
/// lines: stable words grouped at pauses, then the tentative text at the
/// end of what was heard.
pub fn live_lines(live: &crate::speech::live::LiveText) -> Vec<TranscriptLine> {
    let mut out: Vec<TranscriptLine> = Vec::new();
    let mut words: Vec<&str> = Vec::new();
    let mut start = 0u64;
    let mut last = 0u64;
    for w in &live.words {
        let gap = !words.is_empty() && w.at_ms.saturating_sub(last) > LINE_GAP_MS;
        if gap || words.len() >= LINE_WORDS {
            out.push(TranscriptLine {
                start_ms: start,
                end_ms: last,
                text: words.join(" "),
            });
            words.clear();
        }
        if words.is_empty() {
            start = w.at_ms;
        }
        words.push(w.text.as_str());
        last = w.at_ms;
    }
    if !words.is_empty() {
        out.push(TranscriptLine {
            start_ms: start,
            end_ms: last,
            text: words.join(" "),
        });
    }
    if !live.tentative.trim().is_empty() {
        out.push(TranscriptLine {
            start_ms: last.max(live.heard_ms.saturating_sub(3_000)),
            end_ms: live.heard_ms,
            text: live.tentative.trim().to_owned(),
        });
    }
    out
}

/// Passages of the transcript this long, so an answer can point at a
/// moment.
const LINE_PASSAGE_TOKENS: u32 = 160;
/// The latest passages always go along: "what did she just say".
const RECENT_PASSAGES: usize = 3;

fn words(s: &str) -> std::collections::HashSet<String> {
    crate::text::fold(s)
        .split(|c: char| !c.is_alphanumeric())
        .filter(|w| w.chars().count() >= 3)
        .map(str::to_owned)
        .collect()
}

/// `m:ss` or `h:mm:ss`.
pub fn clock(ms: u64) -> String {
    crate::speech::transcript::clock(ms)
}

/// Groups transcript lines into passages of about 160 tokens, each
/// anchored at its first line's time.
pub fn transcript_passages(recording: &str, lines: &[TranscriptLine]) -> Vec<PlanItem> {
    let mut out: Vec<PlanItem> = Vec::new();
    let mut text = String::new();
    let mut start: Option<u64> = None;
    let flush = |text: &mut String, start: &mut Option<u64>, out: &mut Vec<PlanItem>| {
        if let Some(ms) = start.take()
            && !text.trim().is_empty()
        {
            let n = u32::try_from(out.len() + 1).unwrap_or(u32::MAX);
            out.push(PlanItem {
                id: format!("t{ms}"),
                n,
                path: recording.to_owned(),
                kind: SourceKind::Transcript,
                anchor: Anchor::Time {
                    recording: recording.to_owned(),
                    ms: i64::try_from(ms).unwrap_or(i64::MAX),
                },
                label: clock(ms),
                tokens: estimate_tokens(text),
                text: std::mem::take(text).trim().to_owned(),
                included: true,
            });
        }
        text.clear();
    };
    for line in lines {
        if line.text.trim().is_empty() {
            continue;
        }
        if start.is_none() {
            start = Some(line.start_ms);
        }
        if !text.is_empty() {
            text.push(' ');
        }
        text.push_str(line.text.trim());
        if estimate_tokens(&text) >= LINE_PASSAGE_TOKENS {
            flush(&mut text, &mut start, &mut out);
        }
    }
    flush(&mut text, &mut start, &mut out);
    out
}

/// The time an answer refers to: the first transcript passage it cites.
pub fn answer_time(outcome: &Outcome) -> Option<u64> {
    outcome
        .parts
        .iter()
        .flat_map(|p| p.refs.iter())
        .find_map(|n| {
            outcome
                .sources
                .iter()
                .find(|s| s.n == *n)
                .and_then(|s| match &s.anchor {
                    Anchor::Time { ms, .. } => u64::try_from(*ms).ok(),
                    _ => None,
                })
        })
}

/// A question asked during a recording, kept with its transcript.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RecordingQuestion {
    pub question: String,
    pub answer: String,
    /// The moment the answer refers to.
    pub at_ms: Option<u64>,
}

const QUESTIONS_NOTE: &str = "NOTE Questions";

/// The `NOTE Questions` block of a `.vtt`: each question on a `Q:` line,
/// its answer on an `A:` line with the moment as `[12:34]`. WebVTT ignores
/// NOTE blocks, so players show the transcript as before.
pub fn questions_block(questions: &[RecordingQuestion]) -> String {
    let mut out = String::from(QUESTIONS_NOTE);
    out.push('\n');
    for q in questions {
        // A NOTE block ends at a blank line and must not hold "-->".
        let clean = |s: &str| {
            s.split_whitespace()
                .collect::<Vec<_>>()
                .join(" ")
                .replace("-->", "→")
        };
        out.push_str(&format!("Q: {}\n", clean(&q.question)));
        let at = q
            .at_ms
            .map(|ms| format!("[{}] ", crate::speech::transcript::vtt_time(ms)))
            .unwrap_or_default();
        out.push_str(&format!("A: {at}{}\n", clean(&q.answer)));
    }
    out
}

/// The questions kept in a `.vtt`.
pub fn questions_in(vtt: &str) -> Vec<RecordingQuestion> {
    let text = vtt.replace("\r\n", "\n");
    let Some(block) = text
        .split("\n\n")
        .map(|b| b.trim_matches('\n'))
        .find(|b| b.starts_with(QUESTIONS_NOTE))
    else {
        return Vec::new();
    };
    let mut out = Vec::new();
    let mut question: Option<String> = None;
    for line in block.lines().skip(1) {
        if let Some(q) = line.strip_prefix("Q: ") {
            question = Some(q.to_owned());
        } else if let Some(a) = line.strip_prefix("A: ")
            && let Some(q) = question.take()
        {
            let (at_ms, answer) = match a.strip_prefix('[').and_then(|r| r.split_once("] ")) {
                Some((t, rest)) => match crate::speech::transcript::parse_vtt_time(t) {
                    Some(ms) => (Some(ms), rest.to_owned()),
                    None => (None, a.to_owned()),
                },
                None => (None, a.to_owned()),
            };
            out.push(RecordingQuestion {
                question: q,
                answer,
                at_ms,
            });
        }
    }
    out
}

/// `vtt` with its `NOTE Questions` block replaced by `questions` (added
/// after the header block when it had none; removed when empty).
pub fn with_questions(vtt: &str, questions: &[RecordingQuestion]) -> String {
    let text = vtt.replace("\r\n", "\n");
    let mut blocks: Vec<String> = text
        .split("\n\n")
        .map(|b| b.trim_matches('\n').to_owned())
        .filter(|b| !b.is_empty() && !b.starts_with(QUESTIONS_NOTE))
        .collect();
    if !questions.is_empty() {
        let at = blocks
            .iter()
            .position(|b| b.contains("-->"))
            .unwrap_or(blocks.len())
            .max(1)
            .min(blocks.len());
        blocks.insert(at, questions_block(questions).trim_end().to_owned());
    }
    let mut out = blocks.join("\n\n");
    out.push('\n');
    out
}

/// Keeps the `NOTE Questions` of the file being replaced in its new text.
pub fn keep_questions(old_vtt: &str, new_vtt: &str) -> String {
    let questions = questions_in(old_vtt);
    if questions.is_empty() || !questions_in(new_vtt).is_empty() {
        return new_vtt.to_owned();
    }
    with_questions(new_vtt, &questions)
}

impl Assistant {
    /// "Ask" on a selection (AUD-24): `text` is the selection's recognized
    /// text and maths, and its picture (PNG or JPEG), which goes along
    /// only to an engine that reads pictures. The
    /// answer cites the selection as [1].
    pub fn prepare_ask_selection(
        &self,
        conversation: &Conversation,
        path: &str,
        text: &str,
        picture: Option<Vec<u8>>,
        question: &str,
        key: Option<String>,
    ) -> Result<Plan, AiError> {
        let question = question.trim();
        if question.is_empty() {
            return Err(AiError::Invalid("type a question".into()));
        }
        let (config, model) = self.resolve_model(Feature::AskSelection, key)?;
        let info = model.info();
        let has_picture = picture.is_some();
        // The picture goes along only to an engine that reads pictures.
        let images: Vec<super::model::ChatImage> = picture
            .filter(|_| model.reads_pictures())
            .and_then(super::model::ChatImage::from_bytes)
            .into_iter()
            .collect();
        if text.trim().is_empty() && images.is_empty() {
            return Err(AiError::NoText(
                "Only text can be read here. A drawing needs an engine that reads pictures.".into(),
            ));
        }
        let rel = if path.is_empty() {
            String::new()
        } else {
            paths::normalize(path)?
        };
        if !rel.is_empty() {
            self.refuse_private(&rel, info.external)?;
        }
        let text = if text.trim().is_empty() {
            "(a picture: see the attached picture)"
        } else {
            text
        };
        let item = PlanItem {
            id: "selection".into(),
            n: 1,
            path: rel.clone(),
            kind: SourceKind::Selection,
            anchor: Anchor::Selection,
            label: "Selection".into(),
            tokens: estimate_tokens(text),
            text: text.trim().to_owned(),
            included: true,
        };
        let mut notices = Vec::new();
        if has_picture && images.is_empty() {
            notices.push(Notice::TextOnly);
        }
        let paths = vec![rel];
        Ok(Plan {
            feature: Feature::AskSelection,
            needs_consent: self.consent_needed(info.external, &paths),
            budget: self.budget(&info),
            engine: info,
            config,
            items: vec![item],
            excluded: Vec::new(),
            notices,
            task: Task::Ask {
                question: question.to_owned(),
                conversation: conversation.clone(),
            },
            model,
            temperature: self.settings().temperature,
            images,
        })
    }

    /// "Ask" during a recording (AUD-25): from the transcript so far
    /// (`lines`, of the recording at `recording`) and the note at
    /// `note_path`. The latest part of the transcript always goes along;
    /// the rest is picked by the words of the question, as fits.
    pub fn prepare_ask_recording(
        &self,
        conversation: &Conversation,
        note_path: &str,
        recording: &str,
        lines: &[TranscriptLine],
        question: &str,
        key: Option<String>,
    ) -> Result<Plan, AiError> {
        let question = question.trim();
        if question.is_empty() {
            return Err(AiError::Invalid("type a question".into()));
        }
        let (config, model) = self.resolve_model(Feature::AskRecording, key)?;
        let info = model.info();
        let note = if note_path.is_empty() {
            String::new()
        } else {
            paths::normalize(note_path)?
        };
        if !note.is_empty() {
            self.refuse_private(&note, info.external)?;
        }
        let transcript = transcript_passages(recording, lines);
        let mut note_items: Vec<PlanItem> = Vec::new();
        if !note.is_empty()
            && let Ok(item) = self.lib.item(&note)
        {
            let sources = self
                .sources
                .read()
                .unwrap_or_else(|e| e.into_inner())
                .clone();
            let item = ItemRef {
                path: item.path,
                kind: item.kind,
            };
            let segs: Vec<Segment> = gather(&self.lib, &sources, &item)
                .unwrap_or_default()
                .into_iter()
                // The live transcript is the newer copy of the recording.
                .filter(|s| s.kind != SourceKind::Transcript)
                .collect();
            for p in passages(&item.path, &segs, PASSAGE_TOKENS) {
                note_items.push(PlanItem {
                    label: super::plan::label_of(&p.path, &p.anchor),
                    n: 0,
                    id: p.id,
                    path: p.path,
                    kind: p.kind,
                    anchor: p.anchor,
                    text: p.text,
                    tokens: p.tokens,
                    included: true,
                });
            }
        }
        if transcript.is_empty() && note_items.is_empty() {
            return Err(AiError::NoText("Nothing has been said yet.".into()));
        }
        // What fits: the latest of the transcript, then the best matches.
        let budget = self.budget(&info).saturating_sub(1200);
        let q = words(&conversation.retrieval_query(question));
        let recent_from = transcript.len().saturating_sub(RECENT_PASSAGES);
        let mut chosen: Vec<PlanItem> = Vec::new();
        let mut used = 0u32;
        for p in &transcript[recent_from..] {
            used += p.tokens + 12;
            chosen.push(p.clone());
        }
        let mut rest: Vec<(usize, PlanItem)> = transcript[..recent_from]
            .iter()
            .chain(note_items.iter())
            .map(|p| (words(&p.text).intersection(&q).count(), p.clone()))
            .collect();
        rest.sort_by_key(|r| std::cmp::Reverse(r.0));
        for (score, p) in rest {
            if score == 0 && used > budget / 2 {
                continue;
            }
            if used + p.tokens + 12 > budget {
                continue;
            }
            used += p.tokens + 12;
            chosen.push(p);
        }
        // In order: the note, then the transcript by time.
        chosen.sort_by_key(|p| match &p.anchor {
            Anchor::Time { ms, .. } => (1, *ms),
            _ => (0, 0),
        });
        for (i, p) in chosen.iter_mut().enumerate() {
            p.n = u32::try_from(i + 1).unwrap_or(u32::MAX);
        }
        let paths: Vec<String> = [note.clone()]
            .into_iter()
            .filter(|p| !p.is_empty())
            .collect();
        Ok(Plan {
            feature: Feature::AskRecording,
            needs_consent: self.consent_needed(info.external, &paths),
            budget: self.budget(&info),
            engine: info,
            config,
            items: chosen,
            excluded: Vec::new(),
            notices: Vec::new(),
            task: Task::Ask {
                question: question.to_owned(),
                conversation: conversation.clone(),
            },
            model,
            temperature: self.settings().temperature,
            images: Vec::new(),
        })
    }

    /// "Ask" during a recording from the live transcript the core keeps
    /// while recording, so the apps pass no lines. Fails when no live
    /// transcript is running: "Ask" then offers to turn it on (AUD-25 edge
    /// case).
    pub fn prepare_ask_live(
        &self,
        conversation: &Conversation,
        note_path: &str,
        recording: &str,
        question: &str,
        key: Option<String>,
    ) -> Result<Plan, AiError> {
        let live = self.lib.live_transcript().ok_or_else(|| {
            AiError::NotAvailable("The live transcript is off. Turn it on to ask.".into())
        })?;
        if live.paused && live.words.is_empty() {
            return Err(AiError::NotAvailable(
                "The live transcript is paused for low battery.".into(),
            ));
        }
        let lines = live_lines(&live);
        self.prepare_ask_recording(conversation, note_path, recording, &lines, question, key)
    }

    /// Keeps the questions of a recording in its transcript file (the
    /// `.vtt` at `transcript_path`), replacing the ones kept before.
    pub fn save_recording_questions(
        &self,
        transcript_path: &str,
        questions: &[RecordingQuestion],
    ) -> Result<(), AiError> {
        let rel = paths::normalize(transcript_path)?;
        let abs = paths::fs_path(self.lib.root(), &rel);
        let old = crate::vault::files::read_to_string(&abs)
            .map_err(|e| AiError::Library(e.to_string()))?;
        let new = with_questions(&old, questions);
        crate::util::write_if_changed(&abs, new.as_bytes())?;
        Ok(())
    }

    /// The questions kept in a recording's transcript file.
    pub fn recording_questions(&self, transcript_path: &str) -> Vec<RecordingQuestion> {
        paths::normalize(transcript_path)
            .ok()
            .and_then(|rel| {
                crate::vault::files::read_to_string(&paths::fs_path(self.lib.root(), &rel)).ok()
            })
            .map(|t| questions_in(&t))
            .unwrap_or_default()
    }

    fn refuse_private(&self, rel: &str, external: bool) -> Result<(), AiError> {
        if !self.keeps_local(external) {
            return Ok(());
        }
        if let Ok(item) = self.item_ref(rel)
            && let Some(why) = self.exclusion(&item)
        {
            return Err(AiError::Blocked(if external {
                format!(
                    "This note is {}, so it stays on this device. Ask with the local model instead.",
                    why.describe()
                )
            } else {
                "Private notes are not used by AI on this device (Settings)".into()
            }));
        }
        Ok(())
    }
}
