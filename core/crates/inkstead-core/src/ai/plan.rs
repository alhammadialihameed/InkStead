// SPDX-License-Identifier: GPL-3.0-or-later

//! Requests in two steps (AUD-16, AUD-17, AUD-20). `prepare_*` gathers
//! the text and builds a [`Plan`]: the engine, every passage that would be
//! sent with its token count, and whether the user must approve it. The
//! app shows the consent sheet from the plan when `needs_consent` is set;
//! the user may uncheck passages. [`Assistant::run`] then sends it, checks
//! the source numbers in the answer and logs every external request.
//!
//! Nothing reaches an external engine without a plan that was approved
//! with [`Decision::Send`], or that the consent mode already covers.

use std::cell::RefCell;
use std::collections::{BTreeSet, HashSet};
use std::sync::Arc;

use serde_json::Value;

use super::ask::{Conversation, NOT_FOUND, WHOLE_NOTE_TOKENS};
use super::chunk::{PASSAGE_TOKENS, Passage, estimate_tokens, passages, word_count};
use super::config::{EngineConfig, EngineKind, Feature, SummaryFormat};
use super::exclude::{Exclusion, exclusion_with};
use super::http::HttpModel;
use super::index::{ChunkIndex, IndexReport, Scope};
use super::log::LogEntry;
use super::model::{
    AiError, Cancel, ChatMessage, ChatReply, ChatRequest, Finish, LanguageModel, ModelInfo,
};
use super::sources::{Anchor, ItemRef, Segment, SourceKind, gather};
use super::{Assistant, lock, summary};
use crate::paths;
use crate::tree::ItemKind;

/// One passage of a plan.
#[derive(Clone, Debug, PartialEq)]
pub struct PlanItem {
    pub id: String,
    /// The number the model cites, from 1.
    pub n: u32,
    pub path: String,
    pub kind: SourceKind,
    pub anchor: Anchor,
    /// "Biology › Cells", "Biology, page 2": for the prompt and saved
    /// chats. The apps build their own, translated, from `anchor`.
    pub label: String,
    pub text: String,
    pub tokens: u32,
    /// Unchecked passages are not sent.
    pub included: bool,
}

/// Something the app should say before or with the answer.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Notice {
    /// Under 100 words: a summary adds little (AUD-16).
    ShortText,
    /// No vectors yet: the question uses keywords only (AUD-17).
    KeywordsOnly,
    /// Passages from this many items stay on the device (`#private`,
    /// excluded folders).
    Excluded(u32),
    /// The text is longer than the context: it is summarized in parts.
    InParts(u32),
    /// The app had a picture of the selection, but the engine reads text
    /// only (AUD-24).
    TextOnly,
}

#[derive(Clone, Debug, PartialEq)]
pub(crate) enum Task {
    Summary {
        format: SummaryFormat,
        language: String,
    },
    Ask {
        question: String,
        conversation: Conversation,
    },
    /// Quiz questions from a note (LRN-08), always saved as a draft.
    Quiz { count: u32, language: String },
    /// A conversation about the note to listen to (AUD-26).
    Dialogue { language: String },
    /// Cards from a whole note (LRN-16), always a draft.
    Cards {
        count: u32,
        types: super::cards::CardTypes,
        language: String,
    },
    /// A note view (AUD-23); `version` is the note's text it is made from,
    /// `note` the item path of the note.
    View {
        spec: super::views::ViewSpec,
        language: String,
        version: String,
        note: String,
        /// A notebook's page versions, for "Page N changed".
        pages: Vec<super::view_pages::PageVersion>,
    },
}

/// A request ready to send.
pub struct Plan {
    pub feature: Feature,
    pub engine: ModelInfo,
    pub config: EngineConfig,
    pub items: Vec<PlanItem>,
    /// Items left out, with the reason.
    pub excluded: Vec<(String, Exclusion)>,
    /// Show the consent sheet first (AUD-20).
    pub needs_consent: bool,
    pub notices: Vec<Notice>,
    pub(crate) task: Task,
    pub(crate) model: Arc<dyn LanguageModel>,
    pub(crate) budget: u32,
    pub(crate) temperature: f32,
    /// Pictures sent with the question (AUD-24), only to an engine that
    /// reads them.
    pub(crate) images: Vec<super::model::ChatImage>,
}

impl std::fmt::Debug for Plan {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("Plan")
            .field("feature", &self.feature)
            .field("engine", &self.engine)
            .field("items", &self.items.len())
            .field("needs_consent", &self.needs_consent)
            .finish()
    }
}

impl Plan {
    /// Checks or unchecks a passage on the consent sheet.
    pub fn set_included(&mut self, id: &str, included: bool) {
        for item in &mut self.items {
            if item.id == id {
                item.included = included;
            }
        }
    }

    fn included(&self) -> Vec<&PlanItem> {
        self.items.iter().filter(|i| i.included).collect()
    }

    /// The question of an "Ask" plan.
    pub fn question(&self) -> Option<&str> {
        match &self.task {
            Task::Ask { question, .. } => Some(question),
            Task::Summary { .. }
            | Task::Quiz { .. }
            | Task::View { .. }
            | Task::Cards { .. }
            | Task::Dialogue { .. } => None,
        }
    }

    /// The text that will be sent, as the consent sheet shows it.
    pub fn preview(&self) -> String {
        let block = summary::passages_block(&self.included());
        match &self.task {
            Task::Summary { .. }
            | Task::Quiz { .. }
            | Task::View { .. }
            | Task::Cards { .. }
            | Task::Dialogue { .. } => block,
            Task::Ask { question, .. } if !self.images.is_empty() => format!(
                "{block}{}\n\n[{} picture of the selection]",
                question.trim(),
                self.images.len()
            ),
            Task::Ask { question, .. } => format!("{block}{}", question.trim()),
        }
    }

    /// The tokens that will be sent, for the cost estimate (AUD-15).
    pub fn tokens_to_send(&self) -> u32 {
        let items: u32 = self.included().iter().map(|i| i.tokens + 12).sum();
        let extra = match &self.task {
            Task::Summary { .. } | Task::View { .. } => {
                let parts = self
                    .notices
                    .iter()
                    .find_map(|n| match n {
                        Notice::InParts(p) => Some(*p),
                        _ => None,
                    })
                    .unwrap_or(0);
                // Each part, and the summaries of the parts once more.
                summary::PROMPT_OVERHEAD * (parts + 1) + parts * 350
            }
            Task::Quiz { .. } | Task::Cards { .. } | Task::Dialogue { .. } => {
                summary::PROMPT_OVERHEAD
            }
            Task::Ask {
                question,
                conversation,
            } => {
                estimate_tokens(question)
                    + summary::PROMPT_OVERHEAD
                    + conversation
                        .turns
                        .iter()
                        .map(|t| estimate_tokens(&t.question) + estimate_tokens(&t.outcome.text))
                        .sum::<u32>()
            }
        };
        items + extra
    }

    /// The item paths of the passages that will be sent.
    pub fn source_paths(&self) -> Vec<String> {
        let mut set = BTreeSet::new();
        for i in self.included() {
            set.insert(i.path.clone());
        }
        set.into_iter().collect()
    }
}

/// The answer on the consent sheet.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Decision {
    Send,
    Cancel,
}

/// How a line of an answer looks.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PartStyle {
    Paragraph,
    Heading,
    Bullet,
    Task,
}

/// One line of an answer, without its source numbers.
#[derive(Clone, Debug, PartialEq)]
pub struct Part {
    pub text: String,
    pub style: PartStyle,
    /// Valid source numbers, in order.
    pub refs: Vec<u32>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Warning {
    /// The answer names no source from the notes (AUD-17 step 6).
    NoSource,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Outcome {
    /// The answer with only valid source numbers left in.
    pub text: String,
    pub parts: Vec<Part>,
    /// The passages the answer cites.
    pub sources: Vec<PlanItem>,
    /// Source numbers the model made up, removed.
    pub dropped_refs: u32,
    /// "Not in your notes" (questions) or "no action items" (summaries).
    pub not_found: bool,
    pub warning: Option<Warning>,
    pub finish: Finish,
    pub tokens_in: u32,
    pub tokens_out: u32,
    pub engine: ModelInfo,
}

impl Outcome {
    /// The answer as plain Markdown without source numbers.
    pub fn plain_text(&self) -> String {
        self.parts
            .iter()
            .map(|p| match p.style {
                PartStyle::Heading => format!("### {}", p.text),
                PartStyle::Bullet => format!("- {}", p.text),
                PartStyle::Task => format!("- [ ] {}", p.text),
                PartStyle::Paragraph => p.text.clone(),
            })
            .collect::<Vec<_>>()
            .join("\n")
    }
}

fn digit(c: char) -> Option<u32> {
    match c {
        '0'..='9' => Some(c as u32 - '0' as u32),
        '\u{660}'..='\u{669}' => Some(c as u32 - 0x660),
        '\u{6F0}'..='\u{6F9}' => Some(c as u32 - 0x6F0),
        _ => None,
    }
}

/// A group of source numbers starting at byte `i` (`[2]`, `[2, 5]`,
/// `[2][5]`, Arabic digits too): its end and the numbers.
fn ref_group(s: &str, i: usize) -> Option<(usize, Vec<u32>)> {
    let mut chars = s[i..].char_indices().peekable();
    let mut nums = Vec::new();
    loop {
        match chars.next() {
            Some((_, '[')) => {}
            _ => return None,
        }
        loop {
            let mut n: Option<u32> = None;
            while let Some(&(_, c)) = chars.peek() {
                match digit(c) {
                    Some(d) => {
                        n = Some(n.unwrap_or(0).saturating_mul(10).saturating_add(d));
                        chars.next();
                    }
                    None => break,
                }
            }
            nums.push(n?);
            while chars.peek().is_some_and(|&(_, c)| c == ' ') {
                chars.next();
            }
            match chars.next() {
                Some((_, ',' | '،' | ';')) => {
                    while chars.peek().is_some_and(|&(_, c)| c == ' ') {
                        chars.next();
                    }
                }
                Some((j, ']')) => {
                    let end = i + j + 1;
                    let more = s[end..].starts_with('[')
                        && s[end + 1..].chars().next().and_then(digit).is_some();
                    if !more {
                        return Some((end, nums));
                    }
                    break;
                }
                _ => return None,
            }
        }
    }
}

/// Keeps only the source numbers in `valid`, written as `[a][b]`.
/// Returns the text and how many numbers were dropped.
pub fn clean_refs(text: &str, valid: &HashSet<u32>) -> (String, u32) {
    let mut out = String::with_capacity(text.len());
    let mut dropped = 0;
    let mut i = 0;
    while i < text.len() {
        let rest = &text[i..];
        if rest.starts_with('[')
            && let Some((end, nums)) = ref_group(text, i)
        {
            let mut kept: Vec<u32> = Vec::new();
            for n in nums {
                if valid.contains(&n) {
                    if !kept.contains(&n) {
                        kept.push(n);
                    }
                } else {
                    dropped += 1;
                }
            }
            if kept.is_empty() {
                while out.ends_with(' ') {
                    out.pop();
                }
            } else {
                for n in kept {
                    out.push_str(&format!("[{n}]"));
                }
            }
            i = end;
            continue;
        }
        let c = rest.chars().next().unwrap_or(' ');
        out.push(c);
        i += c.len_utf8();
    }
    (out, dropped)
}

/// A line without its source numbers, and the numbers.
fn split_refs(line: &str) -> (String, Vec<u32>) {
    let mut text = String::new();
    let mut refs = Vec::new();
    let mut i = 0;
    while i < line.len() {
        if line[i..].starts_with('[')
            && let Some((end, nums)) = ref_group(line, i)
        {
            for n in nums {
                if !refs.contains(&n) {
                    refs.push(n);
                }
            }
            while text.ends_with(' ') {
                text.pop();
            }
            i = end;
            continue;
        }
        let c = line[i..].chars().next().unwrap_or(' ');
        text.push(c);
        i += c.len_utf8();
    }
    (text.trim().to_owned(), refs)
}

fn style_of(line: &str) -> (PartStyle, &str) {
    let t = line.trim_start();
    if t.starts_with('#') {
        return (PartStyle::Heading, t.trim_start_matches('#').trim_start());
    }
    for marker in ["- [ ] ", "- [x] ", "- [X] ", "* [ ] ", "[ ] "] {
        if let Some(rest) = t.strip_prefix(marker) {
            return (PartStyle::Task, rest);
        }
    }
    for marker in ["- ", "* ", "• ", "– "] {
        if let Some(rest) = t.strip_prefix(marker) {
            return (PartStyle::Bullet, rest);
        }
    }
    let digits = t.chars().take_while(char::is_ascii_digit).count();
    if digits > 0
        && let Some(rest) = t[digits..].strip_prefix(". ")
    {
        return (PartStyle::Bullet, rest);
    }
    (PartStyle::Paragraph, t)
}

/// Lines of an answer, with their style and source numbers.
pub fn parts_of(text: &str) -> Vec<Part> {
    text.lines()
        .filter(|l| !l.trim().is_empty())
        .map(|l| {
            let (style, rest) = style_of(l);
            let (text, refs) = split_refs(&rest.replace("**", ""));
            Part { text, style, refs }
        })
        .filter(|p| !p.text.is_empty())
        .collect()
}

/// Holds back the start of an answer while it could still be `[none]`,
/// so the app never shows the marker.
struct NoneFilter<'a> {
    held: String,
    open: bool,
    out: &'a mut dyn FnMut(&str),
}

impl NoneFilter<'_> {
    fn push(&mut self, piece: &str) {
        if self.open {
            (self.out)(piece);
            return;
        }
        self.held.push_str(piece);
        let t = self.held.trim_start();
        if !(NOT_FOUND.starts_with(t) || t.starts_with(NOT_FOUND)) {
            self.open = true;
            let held = std::mem::take(&mut self.held);
            (self.out)(&held);
        }
    }
}

fn stem(path: &str) -> String {
    let name = paths::name(path);
    name.strip_suffix(".md")
        .or_else(|| name.strip_suffix(".ink"))
        .unwrap_or(name)
        .to_owned()
}

/// "Biology › Cells", "Biology, page 2", "Biology, 12:34".
pub fn label_of(path: &str, anchor: &Anchor) -> String {
    let s = stem(path);
    match anchor {
        Anchor::Line {
            heading: Some(h), ..
        } if *h != s => format!("{s} › {h}"),
        Anchor::Page { index, .. } => format!("{s}, page {}", index + 1),
        Anchor::DocPage { page, .. } => format!("{s}, page {}", page + 1),
        Anchor::Time { ms, .. } => {
            let secs = ms / 1000;
            format!("{s}, {}:{:02}", secs / 60, secs % 60)
        }
        _ => s,
    }
}

fn plan_items(list: Vec<Passage>) -> Vec<PlanItem> {
    list.into_iter()
        .enumerate()
        .map(|(i, p)| PlanItem {
            label: label_of(&p.path, &p.anchor),
            n: u32::try_from(i + 1).unwrap_or(u32::MAX),
            id: p.id,
            path: p.path,
            kind: p.kind,
            anchor: p.anchor,
            text: p.text,
            tokens: p.tokens,
            included: true,
        })
        .collect()
}

/// What to summarize.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum SummaryTarget {
    /// A note, notebook, recording or PDF; `pages` limits a notebook or
    /// PDF to a range of pages (from 0, both included), for a chapter.
    Item {
        path: String,
        pages: Option<(u32, u32)>,
    },
    /// Text the user selected in the item at `path`.
    Selection { path: String, text: String },
}

impl Assistant {
    /// The engine `feature` uses on this device. `key` comes from the
    /// device's secure storage.
    pub fn resolve_model(
        &self,
        feature: Feature,
        key: Option<String>,
    ) -> Result<(EngineConfig, Arc<dyn LanguageModel>), AiError> {
        self.check_feature(feature)?;
        let config = self.engine_config(Some(feature));
        let model = self.model_for(&config, key)?;
        Ok((config, model))
    }

    /// The engine for `config`.
    pub fn model_for(
        &self,
        config: &EngineConfig,
        key: Option<String>,
    ) -> Result<Arc<dyn LanguageModel>, AiError> {
        let read = |slot: &super::ModelSlot| slot.read().unwrap_or_else(|e| e.into_inner()).clone();
        match config.engine {
            EngineKind::Off => Err(AiError::NotAvailable("AI features are off".into())),
            EngineKind::Local => read(&self.local_model).ok_or_else(|| {
                AiError::NotAvailable(
                    "Not available on this device; use your own server or API key".into(),
                )
            }),
            EngineKind::System => read(&self.system_model)
                .ok_or_else(|| AiError::NotAvailable("this device has no system model".into())),
            EngineKind::OpenaiCompatible | EngineKind::OwnServer => {
                if !self.external_allowed() {
                    return Err(AiError::Blocked(
                        "external engines are turned off on this device".into(),
                    ));
                }
                let spec = self.adapter(&config.adapter)?;
                Ok(Arc::new(HttpModel::new(config, spec, key)?))
            }
        }
    }

    pub(crate) fn budget(&self, info: &ModelInfo) -> u32 {
        if info.external {
            info.context_tokens
        } else {
            info.context_tokens
                .min(self.settings().context_tokens)
                .max(2048)
        }
    }

    pub(crate) fn keeps_local(&self, external: bool) -> bool {
        external || !self.settings().private_local
    }

    pub(crate) fn consent_needed(&self, external: bool, paths: &[String]) -> bool {
        if !external {
            return false;
        }
        let mode = self.settings().consent;
        !lock(&self.consent).covers(mode, paths)
    }

    pub(crate) fn item_ref(&self, path: &str) -> Result<ItemRef, AiError> {
        let rel = paths::normalize(path)?;
        let item = self.lib.item(&rel)?;
        Ok(ItemRef {
            path: item.path,
            kind: item.kind,
        })
    }

    /// Step one of "Summarize" (AUD-16).
    pub fn prepare_summary(
        &self,
        target: &SummaryTarget,
        format: Option<SummaryFormat>,
        key: Option<String>,
    ) -> Result<Plan, AiError> {
        self.prepare_summary_as(Feature::Summarize, target, format, key)
    }

    /// [`Self::prepare_summary`] for another feature that reads a whole
    /// item the same way (quiz questions, cards, note views), so its own
    /// switch and engine apply.
    pub(crate) fn prepare_summary_as(
        &self,
        feature: Feature,
        target: &SummaryTarget,
        format: Option<SummaryFormat>,
        key: Option<String>,
    ) -> Result<Plan, AiError> {
        self.prepare_summary_inner(feature, target, format, key, false)
    }

    /// [`Assistant::prepare_summary_as`]; with `allow_empty` a note without
    /// text of its own gives a plan without passages, for a caller that
    /// adds more (a view adds recordings, pictures and web pages).
    pub(crate) fn prepare_summary_inner(
        &self,
        feature: Feature,
        target: &SummaryTarget,
        format: Option<SummaryFormat>,
        key: Option<String>,
        allow_empty: bool,
    ) -> Result<Plan, AiError> {
        let settings = self.settings();
        let format = format.unwrap_or(settings.summary_format);
        let (config, model) = self.resolve_model(feature, key)?;
        let info = model.info();
        let (path, segments) = match target {
            SummaryTarget::Item { path, pages } => {
                let item = self.item_ref(path)?;
                let sources = self
                    .sources
                    .read()
                    .unwrap_or_else(|e| e.into_inner())
                    .clone();
                let mut segs = gather(&self.lib, &sources, &item)?;
                if let Some((from, to)) = pages {
                    segs.retain(|s| s.anchor.page().is_none_or(|p| (*from..=*to).contains(&p)));
                }
                (item.path, segs)
            }
            SummaryTarget::Selection { path, text } => (
                paths::normalize(path)?,
                vec![Segment {
                    text: text.clone(),
                    kind: SourceKind::Selection,
                    anchor: Anchor::Selection,
                }],
            ),
        };
        if !allow_empty && segments.iter().all(|s| s.text.trim().is_empty()) {
            return Err(AiError::NoText("No text found to summarize.".into()));
        }
        if self.keeps_local(info.external)
            && !path.is_empty()
            && let Ok(item) = self.item_ref(&path)
            && let Some(why) = self.exclusion(&item)
        {
            return Err(AiError::Blocked(if info.external {
                format!(
                    "This note is {}, so it stays on this device. Summarize it with the local model instead.",
                    why.describe()
                )
            } else {
                "Private notes are not used by AI on this device (Settings)".into()
            }));
        }
        let words: usize = segments.iter().map(|s| word_count(&s.text)).sum();
        let items = plan_items(passages(&path, &segments, PASSAGE_TOKENS));
        let budget = self.budget(&info);
        let mut notices = Vec::new();
        if words < 100 {
            notices.push(Notice::ShortText);
        }
        let total: u32 = items.iter().map(|i| i.tokens + 12).sum();
        if total + summary::PROMPT_OVERHEAD > budget {
            let size = super::chunk::CHUNK_TOKENS;
            notices.push(Notice::InParts(total.div_ceil(size).max(2)));
        }
        let paths = vec![path];
        Ok(Plan {
            feature,
            needs_consent: self.consent_needed(info.external, &paths),
            engine: info,
            config,
            items,
            excluded: Vec::new(),
            notices,
            task: Task::Summary {
                format,
                language: settings.summary_language.clone(),
            },
            model,
            budget,
            temperature: settings.temperature,
            images: Vec::new(),
        })
    }

    /// Quiz questions from a note, notebook or PDF (LRN-08, Q-LRN-12).
    /// The answer goes into a draft with [`Assistant::save_quiz_draft`];
    /// nothing reaches a deck before the user checked it.
    pub fn prepare_quiz(
        &self,
        path: &str,
        count: u32,
        key: Option<String>,
    ) -> Result<Plan, AiError> {
        let target = SummaryTarget::Item {
            path: path.to_owned(),
            pages: None,
        };
        let mut plan = self.prepare_summary_as(Feature::Quiz, &target, None, key)?;
        plan.notices.retain(|n| !matches!(n, Notice::InParts(_)));
        plan.task = Task::Quiz {
            count: count.clamp(1, 30),
            language: self.settings().summary_language.clone(),
        };
        Ok(plan)
    }

    /// Saves generated questions as a draft quiz file next to the source,
    /// `Quizzes/<title> (draft).md`, keeping only well-formed questions.
    /// Returns its item path.
    pub fn save_quiz_draft(&self, source: &str, markdown: &str) -> Result<String, AiError> {
        let body = crate::study::quiz::draft_body(markdown);
        if body.is_empty() {
            return Err(AiError::NoText("The answer held no questions.".into()));
        }
        let name = paths::name(source);
        let title = name
            .strip_suffix(".md.age")
            .or_else(|| name.strip_suffix(".md"))
            .or_else(|| name.strip_suffix(".ink"))
            .or_else(|| name.strip_suffix(".pdf"))
            .unwrap_or(name);
        if self.lib.item_id("Quizzes").is_none() {
            self.lib.create_folder("", "Quizzes")?;
        }
        let text = format!("---\ntags: [quiz]\ndraft: true\nsource: \"[[{source}]]\"\n---\n{body}");
        let sealed = self.lib.is_sealed(source);
        self.output_note("Quizzes", &format!("{title} (draft)"), sealed, &text)
    }

    /// A new note `parent/title` holding `text`. When it comes from a sealed
    /// note (encrypted, or in a locked notebook) and doesn't land in an
    /// encrypted folder, it is encrypted while still empty, so its text is
    /// never on disk in the clear. Returns its item path.
    fn output_note(
        &self,
        parent: &str,
        title: &str,
        sealed: bool,
        text: &str,
    ) -> Result<String, AiError> {
        let item = self.lib.create_note(parent, title)?;
        let mut path = item.path;
        if sealed && !self.lib.is_sealed(&path) {
            match self.lib.encrypt_item(&path) {
                Ok(encrypted) => path = encrypted.path,
                Err(e) => {
                    let _ = self.lib.trash_item(&path);
                    return Err(e.into());
                }
            }
        }
        let note = self.lib.open_note(&path)?;
        note.set_text(text);
        note.save()?;
        Ok(path)
    }

    fn with_index<T>(
        &self,
        f: impl FnOnce(&mut ChunkIndex) -> Result<T, AiError>,
    ) -> Result<T, AiError> {
        let mut slot = lock(&self.index);
        if slot.is_none() {
            let dir = self.lib.data_dir();
            *slot = Some(ChunkIndex::open(dir.as_deref())?);
        }
        match slot.as_mut() {
            Some(index) => f(index),
            None => Err(AiError::Library("the question index did not open".into())),
        }
    }

    /// Brings the question index up to date and adds missing vectors when
    /// there is a local embedding model. Blocking: run it in the
    /// background (while charging when more than 1,000 passages are new).
    pub fn update_index(&self, cancel: &Cancel) -> Result<IndexReport, AiError> {
        // The index exists for Ask: with AI features or Ask off, no note is read.
        self.check_feature(Feature::Ask)?;
        let sources = self
            .sources
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        let embedder = self
            .embedder
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        self.with_index(|index| {
            let mut report = index.refresh(&self.lib, &sources, &Scope::Library)?;
            if let Some(e) = &embedder {
                index.embed_missing(e.as_ref(), cancel, usize::MAX)?;
                report.vectors = index.vector_count(&e.info().model)?;
            }
            Ok(report)
        })
    }

    /// Step one of "Ask" (AUD-17): finds the passages for `question` in
    /// `scope`.
    pub fn prepare_ask(
        &self,
        conversation: &Conversation,
        question: &str,
        scope: &Scope,
        key: Option<String>,
    ) -> Result<Plan, AiError> {
        let question = question.trim();
        if question.is_empty() {
            return Err(AiError::Invalid("type a question".into()));
        }
        let settings = self.settings();
        let (config, model) = self.resolve_model(Feature::Ask, key)?;
        let info = model.info();
        let keep_local = self.keeps_local(info.external);
        let rules = self.exclude_rules();
        let sources = self
            .sources
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        let embedder = self
            .embedder
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        let scope = match scope {
            Scope::Item(p) => Scope::Item(paths::normalize(p)?),
            Scope::Folder(f) => Scope::Folder(paths::normalize(f)?),
            Scope::Library => Scope::Library,
        };
        let query = conversation.retrieval_query(question);
        let excluded: RefCell<Vec<(String, Exclusion)>> = RefCell::new(Vec::new());
        let lib = &self.lib;
        let allow = |path: &str| -> bool {
            if !keep_local {
                return true;
            }
            if excluded.borrow().iter().any(|(p, _)| p == path) {
                return false;
            }
            let kind = lib.item(path).map_or(ItemKind::File, |i| i.kind);
            let item = ItemRef {
                path: path.to_owned(),
                kind,
            };
            match exclusion_with(&rules, lib, &item) {
                Some(why) => {
                    excluded.borrow_mut().push((path.to_owned(), why));
                    false
                }
                None => true,
            }
        };
        let limit = settings.ask_chunks as usize;
        let mut notices = Vec::new();
        let list = self.with_index(|index| {
            index.refresh(lib, &sources, &scope)?;
            if let Scope::Item(p) = &scope {
                let all = index.item_passages(p)?;
                let total: u32 = all.iter().map(|x| x.tokens).sum();
                if total <= WHOLE_NOTE_TOKENS {
                    return Ok(if allow(p) { all } else { Vec::new() });
                }
            }
            let vector = match &embedder {
                Some(e) => {
                    let model_name = e.info().model;
                    if index.vector_count(&model_name)? == 0 {
                        None
                    } else {
                        e.embed_query(std::slice::from_ref(&query), &Cancel::new())
                            .ok()
                            .and_then(|mut v| v.pop())
                            .map(|v| (v, model_name))
                    }
                }
                None => None,
            };
            if vector.is_none() {
                notices.push(Notice::KeywordsOnly);
            }
            index.retrieve(
                &query,
                vector.as_ref().map(|(v, m)| (v.as_slice(), m.as_str())),
                &scope,
                limit,
                &allow,
            )
        })?;
        let excluded = excluded.into_inner();
        if !excluded.is_empty() {
            notices.push(Notice::Excluded(
                u32::try_from(excluded.len()).unwrap_or(u32::MAX),
            ));
        }
        let items = plan_items(list);
        let paths: Vec<String> = items
            .iter()
            .map(|i| i.path.clone())
            .collect::<BTreeSet<_>>()
            .into_iter()
            .collect();
        let needs_consent = !items.is_empty() && self.consent_needed(info.external, &paths);
        Ok(Plan {
            feature: Feature::Ask,
            budget: self.budget(&info),
            engine: info,
            config,
            items,
            excluded,
            needs_consent,
            notices,
            task: Task::Ask {
                question: question.to_owned(),
                conversation: conversation.clone(),
            },
            model,
            temperature: settings.temperature,
            images: Vec::new(),
        })
    }

    fn log_request(&self, plan: &Plan, request: &ChatRequest, result: &Result<ChatReply, AiError>) {
        let sent: u32 = request
            .messages
            .iter()
            .map(|m| estimate_tokens(&m.content))
            .sum();
        let mut e = LogEntry::now(
            &plan.engine.name,
            &plan.engine.base_url,
            plan.feature.as_str(),
        );
        e.model = Some(plan.engine.model.clone());
        e.sources = plan.source_paths();
        match result {
            Ok(reply) => {
                e.tokens_in = Some(reply.tokens_in.unwrap_or(sent));
                e.tokens_out = Some(
                    reply
                        .tokens_out
                        .unwrap_or_else(|| estimate_tokens(&reply.text)),
                );
                e.status = match reply.finish {
                    Finish::Done => Value::from(reply.status.unwrap_or(200)),
                    Finish::Stopped => Value::from("stopped"),
                    Finish::Interrupted => Value::from("incomplete"),
                };
            }
            Err(AiError::Http { status, .. }) => {
                e.tokens_in = Some(sent);
                e.status = Value::from(*status);
            }
            Err(_) => {
                e.tokens_in = Some(sent);
                e.status = Value::from("incomplete");
            }
        }
        if self.settings().log_content {
            e.content = Some(
                request
                    .messages
                    .iter()
                    .filter(|m| m.role != super::model::Role::System)
                    .map(|m| m.content.as_str())
                    .collect::<Vec<_>>()
                    .join("\n\n"),
            );
        }
        let _ = self.append_log(&e);
    }

    /// Step two: sends the plan. For an external engine that needs consent
    /// only [`Decision::Send`] sends anything; "Cancel" sends nothing.
    /// `on_text` gets the answer as it streams in; `on_phase(done, total)`
    /// the steps of a summary in parts.
    pub fn run(
        &self,
        plan: &Plan,
        decision: Decision,
        on_text: &mut dyn FnMut(&str),
        on_phase: &mut dyn FnMut(u32, u32),
        cancel: &Cancel,
    ) -> Result<Outcome, AiError> {
        if decision == Decision::Cancel {
            return Err(AiError::NoConsent);
        }
        // The switch may have been turned off since the plan was made.
        self.check_feature(plan.feature)?;
        let _running = self.track(cancel);
        let external = plan.engine.external;
        if external {
            if !self.external_allowed() {
                return Err(AiError::Blocked(
                    "external engines are turned off on this device".into(),
                ));
            }
            // The rules may have changed since the plan was made.
            let rules = self.exclude_rules();
            for path in plan.source_paths() {
                if let Ok(item) = self.item_ref(&path)
                    && let Some(why) = exclusion_with(&rules, &self.lib, &item)
                {
                    return Err(AiError::Blocked(format!(
                        "{path} is {}, so it stays on this device",
                        why.describe()
                    )));
                }
            }
            let mode = self.settings().consent;
            lock(&self.consent).grant(mode, &plan.source_paths());
        }
        let items = plan.included();
        let valid: HashSet<u32> = items.iter().map(|i| i.n).collect();
        let send = |messages: Vec<ChatMessage>,
                    max_tokens: u32,
                    stream: bool,
                    on_text: &mut dyn FnMut(&str)|
         -> Result<ChatReply, AiError> {
            let request = ChatRequest {
                messages,
                temperature: plan.temperature,
                max_tokens,
            };
            let mut forward = |s: &str| {
                if stream {
                    on_text(s);
                }
            };
            let result = plan.model.chat(&request, &mut forward, cancel);
            if external {
                self.log_request(plan, &request, &result);
            }
            result
        };
        let (text, finish, tin, tout) = match &plan.task {
            Task::Summary { format, language } => {
                if items.is_empty() {
                    return Err(AiError::NoText("No text found to summarize.".into()));
                }
                let mut summary_send =
                    |m: Vec<ChatMessage>, t: u32, s: bool| send(m, t, s, &mut *on_text);
                summary::summarize(
                    &items,
                    *format,
                    language,
                    plan.budget,
                    &mut summary_send,
                    on_phase,
                )?
            }
            Task::View { spec, language, .. } => {
                if items.is_empty() {
                    return Err(AiError::NoText("No text found to make a view from.".into()));
                }
                let mut view_send =
                    |m: Vec<ChatMessage>, t: u32, s: bool| send(m, t, s, &mut *on_text);
                summary::summarize_with(
                    &items,
                    &spec.instruction(),
                    spec.max_tokens(),
                    language,
                    plan.budget,
                    &mut view_send,
                    on_phase,
                )?
            }
            Task::Dialogue { language } => {
                if items.is_empty() {
                    return Err(AiError::NoText("No text found to talk about.".into()));
                }
                let mut used = Vec::new();
                let mut tokens = summary::PROMPT_OVERHEAD + 1500;
                for item in &items {
                    if tokens + item.tokens + 12 > plan.budget && !used.is_empty() {
                        break;
                    }
                    tokens += item.tokens + 12;
                    used.push(*item);
                }
                let reply = send(
                    vec![
                        ChatMessage::system(super::listen::dialogue_prompt(language)),
                        ChatMessage::user(summary::passages_block(&used)),
                    ],
                    1500,
                    true,
                    &mut *on_text,
                )?;
                (
                    reply.text,
                    reply.finish,
                    reply.tokens_in.unwrap_or(0),
                    reply.tokens_out.unwrap_or(0),
                )
            }
            Task::Cards {
                count,
                types,
                language,
            } => {
                if items.is_empty() {
                    return Err(AiError::NoText("No text found to make cards from.".into()));
                }
                let mut used = Vec::new();
                let mut tokens = summary::PROMPT_OVERHEAD + 2000;
                for item in &items {
                    if tokens + item.tokens + 12 > plan.budget && !used.is_empty() {
                        break;
                    }
                    tokens += item.tokens + 12;
                    used.push(*item);
                }
                let reply = send(
                    vec![
                        ChatMessage::system(super::cards::cards_prompt(*count, *types, language)),
                        ChatMessage::user(summary::passages_block(&used)),
                    ],
                    2000,
                    true,
                    &mut *on_text,
                )?;
                (
                    reply.text,
                    reply.finish,
                    reply.tokens_in.unwrap_or(0),
                    reply.tokens_out.unwrap_or(0),
                )
            }
            Task::Quiz { count, language } => {
                if items.is_empty() {
                    return Err(AiError::NoText(
                        "No text found to make questions from.".into(),
                    ));
                }
                // As much of the note as fits; questions about the start
                // are better than none.
                let mut used = Vec::new();
                let mut tokens = summary::PROMPT_OVERHEAD + 1800;
                for item in &items {
                    if tokens + item.tokens + 12 > plan.budget && !used.is_empty() {
                        break;
                    }
                    tokens += item.tokens + 12;
                    used.push(*item);
                }
                let reply = send(
                    vec![
                        ChatMessage::system(crate::study::quiz::quiz_prompt(*count, language)),
                        ChatMessage::user(summary::passages_block(&used)),
                    ],
                    1800,
                    true,
                    &mut *on_text,
                )?;
                (
                    reply.text,
                    reply.finish,
                    reply.tokens_in.unwrap_or(0),
                    reply.tokens_out.unwrap_or(0),
                )
            }
            Task::Ask {
                question,
                conversation,
            } => {
                if items.is_empty() {
                    return Ok(self.outcome(plan, NOT_FOUND, Finish::Done, 0, 0, &valid));
                }
                let mut messages = conversation.messages(question, &items);
                if !plan.images.is_empty()
                    && let Some(last) = messages.last_mut()
                {
                    last.images = plan.images.clone();
                }
                let mut filter = NoneFilter {
                    held: String::new(),
                    open: false,
                    out: on_text,
                };
                let mut push = |s: &str| filter.push(s);
                let reply = send(messages, 800, true, &mut push)?;
                (
                    reply.text,
                    reply.finish,
                    reply.tokens_in.unwrap_or(0),
                    reply.tokens_out.unwrap_or(0),
                )
            }
        };
        Ok(self.outcome(plan, &text, finish, tin, tout, &valid))
    }

    fn outcome(
        &self,
        plan: &Plan,
        text: &str,
        finish: Finish,
        tokens_in: u32,
        tokens_out: u32,
        valid: &HashSet<u32>,
    ) -> Outcome {
        let not_found = text.trim_start().starts_with(NOT_FOUND);
        let (clean, dropped) = if not_found {
            (String::new(), 0)
        } else {
            clean_refs(text.trim(), valid)
        };
        let parts = parts_of(&clean);
        let cited: BTreeSet<u32> = parts.iter().flat_map(|p| p.refs.iter().copied()).collect();
        let sources: Vec<PlanItem> = plan
            .items
            .iter()
            .filter(|i| cited.contains(&i.n))
            .cloned()
            .collect();
        let warning = (plan.feature == Feature::Ask
            && !not_found
            && finish == Finish::Done
            && sources.is_empty())
        .then_some(Warning::NoSource);
        Outcome {
            text: clean,
            parts,
            sources,
            dropped_refs: dropped,
            not_found,
            warning,
            finish,
            tokens_in,
            tokens_out,
            engine: plan.engine.clone(),
        }
    }

    /// "Test connection": one short prompt, logged like any request.
    pub fn test_connection(
        &self,
        config: &EngineConfig,
        key: Option<String>,
    ) -> Result<String, AiError> {
        config.validate()?;
        let model = self.model_for(config, key)?;
        let info = model.info();
        let request = ChatRequest {
            messages: vec![ChatMessage::user("Reply with OK")],
            temperature: 0.0,
            max_tokens: 16,
        };
        let result = model.chat(&request, &mut |_| {}, &Cancel::new());
        if info.external {
            let plan = Plan {
                feature: Feature::Test,
                engine: info,
                config: config.clone(),
                items: Vec::new(),
                excluded: Vec::new(),
                needs_consent: false,
                notices: Vec::new(),
                task: Task::Summary {
                    format: SummaryFormat::Short,
                    language: String::new(),
                },
                model,
                budget: 0,
                temperature: 0.0,
                images: Vec::new(),
            };
            self.log_request(&plan, &request, &result);
        }
        Ok(result?.text.trim().to_owned())
    }

    /// "Insert" (AUD-16 step 7): puts the summary at the top of the note
    /// at `note_path`, after its front matter and title.
    pub fn insert_summary(&self, note_path: &str, markdown: &str) -> Result<(), AiError> {
        let note = self.lib.open_note(note_path)?;
        let text = note.text();
        let at = summary::insert_offset(&text);
        let mut block = String::new();
        if at > 0 && !text[..at].ends_with('\n') {
            block.push('\n');
        }
        if at > 0 {
            block.push('\n');
        }
        block.push_str(markdown.trim_end());
        block.push_str("\n\n");
        let offset = crate::text::Utf16Map::new(&text).at(at);
        note.replace(offset, 0, &block)?;
        note.save()?;
        Ok(())
    }

    /// "Insert as new note": a note next to the source that links to it.
    /// Returns its item path.
    pub fn summary_note(
        &self,
        source_path: &str,
        title: &str,
        markdown: &str,
    ) -> Result<String, AiError> {
        let source = paths::normalize(source_path)?;
        let parent = paths::parent(&source).to_owned();
        let link = source.strip_suffix(".md").unwrap_or(&source);
        let text = format!(
            "# {}\n\n[[{link}]]\n\n{}\n",
            title.trim(),
            markdown.trim_end()
        );
        self.output_note(&parent, title, self.lib.is_sealed(&source), &text)
    }

    /// Saves a chat as a note in `AI chats/` (AUD-17 step 8). Returns its
    /// item path.
    pub fn save_chat(
        &self,
        conversation: &Conversation,
        title: &str,
        not_found: &str,
    ) -> Result<String, AiError> {
        let folder = "AI chats";
        if self.lib.item(folder).is_err() {
            self.lib.create_folder("", folder)?;
        }
        let date = crate::util::rfc3339_utc(crate::util::now_ms());
        let text = conversation.markdown(title.trim(), &date[..10], not_found);
        // A chat that quotes a sealed note is sealed too.
        let sealed = conversation
            .turns
            .iter()
            .flat_map(|t| &t.outcome.sources)
            .any(|s| self.lib.is_sealed(&s.path));
        self.output_note(folder, title, sealed, &text)
    }
}
