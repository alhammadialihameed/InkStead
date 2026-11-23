// SPDX-License-Identifier: GPL-3.0-or-later

//! A test double for CI (AUD-23): a model on this device that answers
//! from the numbered passages it is given, the same way every time,
//! without a language model. Each passage gives one line made of its first
//! sentence, cited with its number; the shape follows the instruction
//! (list, tasks, Cornell sheet, table, Mermaid mind map, cards). Tests on
//! every platform use it through `AiAssistant::use_test_model`, so the
//! whole pipeline runs without a model download or a network.

use super::model::{
    AiError, Cancel, ChatMessage, ChatReply, ChatRequest, Finish, LanguageModel, ModelInfo, Role,
};

/// See the module documentation.
#[derive(Clone, Debug, Default)]
pub struct TestModel;

/// The engine name the double reports.
pub const TEST_ENGINE: &str = "test";

/// The passages of a request: `[n] (label)` then the text, as
/// [`super::summary::passages_block`] writes them.
pub fn passages_in(text: &str) -> Vec<(u32, String)> {
    let mut out: Vec<(u32, String)> = Vec::new();
    for line in text.lines() {
        if let Some(rest) = line.strip_prefix('[')
            && let Some((n, after)) = rest.split_once(']')
            && let Ok(n) = n.parse::<u32>()
            && after.trim_start().starts_with('(')
        {
            out.push((n, String::new()));
            continue;
        }
        // Headings name the passage; they are not its text.
        if line.trim_start().starts_with('#') {
            continue;
        }
        if let Some((_, body)) = out.last_mut() {
            if !body.is_empty() {
                body.push(' ');
            }
            body.push_str(line.trim());
        }
    }
    for (_, b) in &mut out {
        *b = b.trim().to_owned();
    }
    out.retain(|(_, b)| !b.is_empty());
    out
}

/// The first sentence of `text`, at most 20 words.
pub fn first_sentence(text: &str) -> String {
    let t = text.trim();
    let end = t
        .char_indices()
        .find(|(i, c)| {
            matches!(c, '.' | '!' | '?' | '؟') && t[i + c.len_utf8()..].starts_with([' ', '\n'])
        })
        .map(|(i, c)| i + c.len_utf8())
        .unwrap_or(t.len());
    let words: Vec<&str> = t[..end].split_whitespace().take(20).collect();
    words
        .join(" ")
        .trim_end_matches(['.', '!', '?', '؟'])
        .to_owned()
}

fn answer(system: &str, user: &str) -> String {
    let passages = passages_in(user);
    if passages.is_empty() {
        // A combining step: the partial results are already lines.
        return user.trim().to_owned();
    }
    let lines = |prefix: &str| -> String {
        passages
            .iter()
            .map(|(n, t)| format!("{prefix}{} [{n}]", first_sentence(t)))
            .collect::<Vec<_>>()
            .join("\n")
    };
    if system.contains("mindmap") {
        let branches: String = passages
            .iter()
            .map(|(_, t)| {
                let first = first_sentence(t);
                let words: Vec<&str> = first.split_whitespace().take(3).collect();
                format!("    {}\n", words.join(" "))
            })
            .collect();
        return format!(
            "```mermaid\nmindmap\n  root((Notes))\n{branches}```\n\n{}",
            lines("- ")
        );
    }
    if system.contains("Cornell") {
        let cues: String = passages
            .iter()
            .map(|(n, t)| {
                let first = first_sentence(t);
                let w: Vec<&str> = first.split_whitespace().take(2).collect();
                format!("- {} [{n}]\n", w.join(" "))
            })
            .collect();
        return format!(
            "## Cues\n{cues}\n## Notes\n{}\n\n## Summary\nThese notes cover {} points [1].",
            lines("- "),
            passages.len()
        );
    }
    if system.contains("Markdown table") {
        let rows: String = passages
            .iter()
            .map(|(n, t)| format!("| {} [{n}] |\n", first_sentence(t)))
            .collect();
        return format!("| Point |\n| --- |\n{rows}");
    }
    if system.contains("conversation between two people") {
        return passages
            .iter()
            .enumerate()
            .map(|(i, (_, t))| {
                let who = if i % 2 == 0 { "A" } else { "B" };
                format!("{who}: {}.", first_sentence(t))
            })
            .collect::<Vec<_>>()
            .join("\n");
    }
    if system.contains("flashcards") {
        // Question-and-answer cards, and cloze cards from every other
        // passage when cloze cards are asked for.
        let cloze = !system.contains("only question-and-answer");
        let only_cloze = system.contains("only cloze");
        return passages
            .iter()
            .enumerate()
            .map(|(i, (n, t))| {
                let s = first_sentence(t);
                if only_cloze || (cloze && i % 2 == 1) {
                    let words: Vec<&str> = s.split_whitespace().collect();
                    let k = words
                        .iter()
                        .position(|w| w.chars().count() > 4)
                        .unwrap_or(0);
                    let sentence: Vec<String> = words
                        .iter()
                        .enumerate()
                        .map(|(j, w)| {
                            if j == k {
                                format!("{{{{{w}}}}}")
                            } else {
                                (*w).to_owned()
                            }
                        })
                        .collect();
                    format!("C: {} [{n}]", sentence.join(" "))
                } else {
                    format!("Q: What does the note say about this?\nA: {s} [{n}]")
                }
            })
            .collect::<Vec<_>>()
            .join("\n\n");
    }
    if system.contains("\"- [ ] \"") {
        return lines("- [ ] ");
    }
    if system.contains("3 to 5 sentences") {
        return passages
            .iter()
            .map(|(n, t)| format!("{}. [{n}]", first_sentence(t)))
            .collect::<Vec<_>>()
            .join(" ");
    }
    lines("- ")
}

impl LanguageModel for TestModel {
    fn info(&self) -> ModelInfo {
        ModelInfo {
            engine: TEST_ENGINE.into(),
            name: "Test model".into(),
            base_url: String::new(),
            model: "test-double".into(),
            external: false,
            context_tokens: 8192,
        }
    }

    fn chat(
        &self,
        request: &ChatRequest,
        on_text: &mut dyn FnMut(&str),
        cancel: &Cancel,
    ) -> Result<ChatReply, AiError> {
        let text_of = |role: Role| -> String {
            request
                .messages
                .iter()
                .filter(|m: &&ChatMessage| m.role == role)
                .map(|m| m.content.as_str())
                .collect::<Vec<_>>()
                .join("\n")
        };
        let text = answer(&text_of(Role::System), &text_of(Role::User));
        let mut sent = String::new();
        for piece in text.split_inclusive('\n') {
            if cancel.is_cancelled() {
                return Ok(ChatReply {
                    text: sent,
                    tokens_in: None,
                    tokens_out: None,
                    finish: Finish::Stopped,
                    status: None,
                });
            }
            on_text(piece);
            sent.push_str(piece);
        }
        Ok(ChatReply {
            text: sent,
            tokens_in: None,
            tokens_out: None,
            finish: Finish::Done,
            status: None,
        })
    }
}
