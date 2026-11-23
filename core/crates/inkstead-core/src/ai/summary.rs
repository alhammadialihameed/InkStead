// SPDX-License-Identifier: GPL-3.0-or-later

//! Summaries (AUD-16): prompts per format, chunked summaries for text that
//! does not fit the context, and the Markdown that "Insert" writes.

use super::chunk::{CHUNK_OVERLAP, CHUNK_TOKENS, chunks, estimate_tokens};
use super::config::SummaryFormat;
use super::model::{AiError, ChatMessage, ChatReply, Finish};
use super::plan::{Outcome, PartStyle, PlanItem};

/// Room for the instructions and the numbering around the passages.
pub const PROMPT_OVERHEAD: u32 = 400;

/// The longest summary asked for.
pub fn max_tokens(format: SummaryFormat) -> u32 {
    match format {
        SummaryFormat::Short => 400,
        SummaryFormat::KeyPoints | SummaryFormat::ActionItems => 900,
        SummaryFormat::Detailed => 1600,
    }
}

/// The language line of the instructions.
pub fn language_instruction(language: &str) -> &'static str {
    match language {
        "nl" => "Write the summary in Dutch.",
        "en" => "Write the summary in English.",
        "ar" => "Write the summary in Arabic.",
        _ => "Write the summary in the language of the notes.",
    }
}

fn format_instruction(format: SummaryFormat) -> &'static str {
    match format {
        SummaryFormat::Short => "Write 3 to 5 sentences of plain prose.",
        SummaryFormat::KeyPoints => {
            "Write the key points as a list, one point per line, each line starting with \"- \"."
        }
        SummaryFormat::Detailed => {
            "Write a detailed summary with one section per heading of the notes. Start each section with \"## \" and the heading, then a few sentences or points."
        }
        SummaryFormat::ActionItems => {
            "List only the action items: tasks, follow-ups and things someone agreed to do. One per line, each starting with \"- [ ] \". Add the person and the date when the notes mention them. If there are none, reply with exactly: [none]"
        }
    }
}

const CITE: &str = "After every sentence or list item, cite the passages it comes from by their numbers in square brackets, like [2] or [2][5]. Use only numbers that appear before a passage. Do not add facts that are not in the passages.";

/// The passages as the model sees them: `[n] (source) text`.
pub fn passages_block(items: &[&PlanItem]) -> String {
    let mut out = String::new();
    for item in items {
        out.push_str(&format!(
            "[{}] ({})\n{}\n\n",
            item.n,
            item.label,
            item.text.trim()
        ));
    }
    out
}

pub fn system_prompt(format: SummaryFormat, language: &str) -> String {
    system_prompt_for(format_instruction(format), language)
}

/// The prompt for the whole text at once, with the instruction of a
/// summary format or a note view (AUD-23).
pub fn system_prompt_for(instruction: &str, language: &str) -> String {
    format!(
        "You summarize the user's notes. Use only the numbered passages you are given. {CITE} {instruction} {} Reply with the result only.",
        language_instruction(language)
    )
}

fn map_prompt(language: &str) -> String {
    format!(
        "You summarize one part of the user's notes as key points for a later summary. Use only the numbered passages you are given. {CITE} Write one point per line starting with \"- \". {}",
        language_instruction(language)
    )
}

fn reduce_prompt(instruction: &str, language: &str) -> String {
    format!(
        "You combine partial summaries of one set of notes into a single result. Keep the passage numbers in square brackets that support each point, and do not add numbers. {instruction} {} Reply with the result only.",
        language_instruction(language)
    )
}

/// Sends one request: messages, the longest answer, and whether the
/// answer streams to the app.
pub type SendFn<'a> = dyn FnMut(Vec<ChatMessage>, u32, bool) -> Result<ChatReply, AiError> + 'a;

/// What a summary ends with: the text, how it ended, tokens in and out.
pub type Summarized = (String, Finish, u32, u32);

/// Runs a summary of `items` with `send(messages, max_tokens, stream)`.
/// Text that fits `budget` tokens is summarized at once; longer text is
/// summarized per chunk first, then the summaries are combined, as often
/// as needed. `phase(done, total)` reports the chunk steps.
pub fn summarize(
    items: &[&PlanItem],
    format: SummaryFormat,
    language: &str,
    budget: u32,
    send: &mut SendFn<'_>,
    phase: &mut dyn FnMut(u32, u32),
) -> Result<Summarized, AiError> {
    summarize_with(
        items,
        format_instruction(format),
        max_tokens(format),
        language,
        budget,
        send,
        phase,
    )
}

/// [`summarize`] with the instruction for the final result and its
/// longest answer given directly, for note views (AUD-23).
pub fn summarize_with(
    items: &[&PlanItem],
    instruction: &str,
    max_answer: u32,
    language: &str,
    budget: u32,
    send: &mut SendFn<'_>,
    phase: &mut dyn FnMut(u32, u32),
) -> Result<Summarized, AiError> {
    let key_points = format_instruction(SummaryFormat::KeyPoints);
    let total: u32 = items.iter().map(|i| i.tokens + 12).sum();
    let mut tin = 0;
    let mut tout = 0;
    if total + PROMPT_OVERHEAD <= budget {
        let reply = send(
            vec![
                ChatMessage::system(system_prompt_for(instruction, language)),
                ChatMessage::user(passages_block(items)),
            ],
            max_answer,
            true,
        )?;
        return Ok((
            reply.text,
            reply.finish,
            reply.tokens_in.unwrap_or(0),
            reply.tokens_out.unwrap_or(0),
        ));
    }
    // Chunks of about 3,000 tokens, smaller when the context is small.
    let size = CHUNK_TOKENS.min(budget.saturating_sub(PROMPT_OVERHEAD + 600).max(500));
    let owned: Vec<PlanItem> = items.iter().map(|i| (*i).clone()).collect();
    let passages: Vec<super::chunk::Passage> = owned
        .iter()
        .map(|i| super::chunk::Passage {
            id: i.id.clone(),
            path: i.path.clone(),
            kind: i.kind,
            anchor: i.anchor.clone(),
            text: i.text.clone(),
            tokens: i.tokens + 12,
        })
        .collect();
    let ranges = chunks(&passages, size, CHUNK_OVERLAP.min(size / 4));
    let steps = u32::try_from(ranges.len()).unwrap_or(u32::MAX);
    let mut partial = Vec::new();
    for (n, range) in ranges.into_iter().enumerate() {
        phase(u32::try_from(n).unwrap_or(u32::MAX), steps);
        let part: Vec<&PlanItem> = owned[range].iter().collect();
        let reply = send(
            vec![
                ChatMessage::system(map_prompt(language)),
                ChatMessage::user(passages_block(&part)),
            ],
            700,
            false,
        )?;
        tin += reply.tokens_in.unwrap_or(0);
        tout += reply.tokens_out.unwrap_or(0);
        if reply.finish != Finish::Done {
            return Ok((partial.join("\n"), reply.finish, tin, tout));
        }
        partial.push(reply.text);
    }
    phase(steps, steps);
    // Combine; when the summaries are still too long, combine in groups.
    loop {
        let joined: u32 = partial.iter().map(|p| estimate_tokens(p) + 4).sum();
        if joined + PROMPT_OVERHEAD <= budget || partial.len() <= 1 {
            let reply = send(
                vec![
                    ChatMessage::system(reduce_prompt(instruction, language)),
                    ChatMessage::user(partial.join("\n\n")),
                ],
                max_answer,
                true,
            )?;
            return Ok((
                reply.text,
                reply.finish,
                tin + reply.tokens_in.unwrap_or(0),
                tout + reply.tokens_out.unwrap_or(0),
            ));
        }
        let mut groups: Vec<Vec<String>> = vec![Vec::new()];
        let mut used = 0;
        for p in partial.drain(..) {
            let t = estimate_tokens(&p) + 4;
            if used + t + PROMPT_OVERHEAD > budget && !groups.last().is_some_and(Vec::is_empty) {
                groups.push(Vec::new());
                used = 0;
            }
            used += t;
            if let Some(g) = groups.last_mut() {
                g.push(p);
            }
        }
        for g in groups {
            let reply = send(
                vec![
                    ChatMessage::system(reduce_prompt(key_points, language)),
                    ChatMessage::user(g.join("\n\n")),
                ],
                700,
                false,
            )?;
            tin += reply.tokens_in.unwrap_or(0);
            tout += reply.tokens_out.unwrap_or(0);
            if reply.finish != Finish::Done {
                return Ok((reply.text, reply.finish, tin, tout));
            }
            partial.push(reply.text);
        }
    }
}

/// The summary as Markdown for "Insert": a `> [!summary]` callout with a
/// provenance comment above it. With `links` the source numbers become
/// wikilinks to the spot (`[[Biology#Cells|1]]`), otherwise they are left
/// out.
pub fn summary_markdown(outcome: &Outcome, title: &str, date: &str, links: bool) -> String {
    let mut out = format!(
        "<!-- inkstead:ai engine={} model={} date={date} -->\n> [!summary] {title}\n",
        outcome.engine.engine,
        if outcome.engine.model.is_empty() {
            "-"
        } else {
            outcome.engine.model.as_str()
        }
    );
    for part in &outcome.parts {
        let mut line = match part.style {
            PartStyle::Heading => format!("**{}**", part.text),
            PartStyle::Bullet => format!("- {}", part.text),
            PartStyle::Task => format!("- [ ] {}", part.text),
            PartStyle::Paragraph => part.text.clone(),
        };
        if links {
            for n in &part.refs {
                if let Some(src) = outcome.sources.iter().find(|s| s.n == *n) {
                    line.push_str(&format!(" [[{}|{n}]]", src.anchor.link(&src.path)));
                }
            }
        }
        out.push_str("> ");
        out.push_str(&line);
        out.push('\n');
    }
    out
}

/// Today's local date, `2026-10-25`, for the provenance comment.
pub fn today() -> String {
    chrono::Local::now().format("%Y-%m-%d").to_string()
}

/// Where "Insert" puts the summary in a note: after the front matter and
/// a first `# Title` line.
pub fn insert_offset(text: &str) -> usize {
    let mut offset = 0;
    let mut lines = text.split_inclusive('\n').peekable();
    if lines.peek().map(|l| l.trim_end()) == Some("---") {
        offset += lines.next().map_or(0, str::len);
        for l in lines.by_ref() {
            offset += l.len();
            if matches!(l.trim_end(), "---" | "...") {
                break;
            }
        }
    }
    if let Some(l) = lines.peek()
        && l.starts_with("# ")
    {
        offset += l.len();
    }
    offset
}
