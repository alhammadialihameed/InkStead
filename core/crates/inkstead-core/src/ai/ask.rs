// SPDX-License-Identifier: GPL-3.0-or-later

//! Questions about your notes (AUD-17): the prompt, the conversation for
//! follow-up questions and saving a chat as a note.

use super::model::ChatMessage;
use super::plan::{Outcome, PlanItem};
use super::summary::passages_block;

/// What the model answers when the passages do not hold the answer.
pub const NOT_FOUND: &str = "[none]";
/// Notes of this size are sent whole when asking about one note.
pub const WHOLE_NOTE_TOKENS: u32 = 6000;

pub fn system_prompt() -> String {
    format!(
        "You answer questions about the user's notes. Answer only from the numbered passages you are given, never from what you know otherwise. Cite the passages you use by their numbers in square brackets, like [3] or [3][7]. Use only numbers that appear before a passage. If the passages do not contain the answer, reply with exactly: {NOT_FOUND}. Answer in the language of the question, briefly."
    )
}

/// One question and its answer.
#[derive(Clone, Debug, PartialEq)]
pub struct Turn {
    pub question: String,
    pub outcome: Outcome,
}

/// A chat: earlier turns are the context of a follow-up question. "New
/// chat" starts a new one.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Conversation {
    pub turns: Vec<Turn>,
}

impl Conversation {
    /// The messages for `question` with `items`, after the earlier turns.
    /// Earlier answers go without their source numbers, which belong to
    /// other passages.
    pub fn messages(&self, question: &str, items: &[&PlanItem]) -> Vec<ChatMessage> {
        let mut out = vec![ChatMessage::system(system_prompt())];
        for t in self.turns.iter().rev().take(6).rev() {
            out.push(ChatMessage::user(t.question.clone()));
            let answer = if t.outcome.not_found {
                NOT_FOUND.to_owned()
            } else {
                t.outcome.plain_text()
            };
            out.push(ChatMessage::assistant(answer));
        }
        out.push(ChatMessage::user(format!(
            "Passages:\n\n{}Question: {}",
            passages_block(items),
            question.trim()
        )));
        out
    }

    /// The text searched for: the question, with the one before it for a
    /// short follow-up ("and in 2024?").
    pub fn retrieval_query(&self, question: &str) -> String {
        match self.turns.last() {
            Some(t) if question.split_whitespace().count() <= 6 => {
                format!("{} {}", t.question, question)
            }
            _ => question.to_owned(),
        }
    }

    pub fn push(&mut self, question: &str, outcome: Outcome) {
        self.turns.push(Turn {
            question: question.trim().to_owned(),
            outcome,
        });
    }

    pub fn clear(&mut self) {
        self.turns.clear();
    }

    /// The chat as Markdown, with the sources of each answer as wikilinks
    /// (saved in `AI chats/`). `not_found` is the app's sentence for an
    /// answer that is not in the notes.
    pub fn markdown(&self, title: &str, date: &str, not_found: &str) -> String {
        let mut out = format!("---\ncreated: {date}\n---\n# {title}\n");
        for t in &self.turns {
            out.push_str(&format!("\n## {}\n\n", t.question.replace('\n', " ")));
            if t.outcome.not_found {
                out.push_str(not_found);
                out.push('\n');
                continue;
            }
            out.push_str(t.outcome.plain_text().trim());
            out.push('\n');
            if !t.outcome.sources.is_empty() {
                out.push('\n');
                for s in &t.outcome.sources {
                    out.push_str(&format!(
                        "{}. [[{}|{}]]\n",
                        s.n,
                        s.anchor.link(&s.path),
                        s.label
                    ));
                }
            }
        }
        out
    }
}
