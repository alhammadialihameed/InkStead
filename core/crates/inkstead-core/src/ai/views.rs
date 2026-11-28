// SPDX-License-Identifier: GPL-3.0-or-later

//! Note views (AUD-23, Q-AUD-15): one note seen as an overview, key
//! points, action items, a Cornell sheet, a mind map or a view of the
//! person's own, made from every source of the note (typed text,
//! recognized handwriting, OCR, transcripts, saved web pages).
//!
//! Each view is a Markdown file `<Note>.views/<View name>.md` next to the
//! note, with the properties `view`, `made`, `from` (the version of the
//! note's text it was made from) and `engine`. The folder is an ordinary
//! library folder, so views sync like notes and other apps see plain
//! Markdown; [`crate::Library::list_folder`] hides it while its note sits
//! next to it. A view never changes the note's own file.
//!
//! Own views are small templates, kept in the synced setting
//! `ai.views.custom` and mirrored to `.inkstead/ai/views/<name>.md` with an
//! `instruction:` property; files put there by hand count too.
//!
//! Views of an encrypted note (SYN-23) are encrypted notes in an encrypted
//! `.views` folder, so their text is sealed before it is written, and they
//! are only made while the encrypted notes are unlocked.
//!
//! Privacy: views are made on this device only, by the local model or the
//! system model (Apple Foundation Models, ML Kit GenAI with Gemini Nano).
//! An external engine is refused, so nothing about the note leaves the
//! device, also not when "Keep views up to date" runs on its own.

use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::chunk::{CHUNK_TOKENS, PASSAGE_TOKENS, passages};
use super::config::Feature;
use super::model::AiError;
use super::note_sources::ViewSource;
use super::plan::{Notice, Outcome, Plan, PlanItem, SummaryTarget, Task};
use super::sources::{Anchor, ItemRef, gather, markdown_segments};
use super::summary;
use super::view_pages::{PageVersion, page_versions_of, pages_property};
use super::{Assistant, switches::AiSwitch};
use crate::paths;
use crate::templates::setting_json;

/// The folder suffix: `Cells.md` has its views in `Cells.views/`.
pub const VIEWS_SUFFIX: &str = ".views";
/// `{"keepUpToDate": true, "defaults": ["key-points"]}`, synced.
pub const VIEWS_KEY: &str = "ai.views";
/// `[{"name": "Formulas", "instruction": "…"}]`, synced.
pub const CUSTOM_KEY: &str = "ai.views.custom";
/// A note this long only updates its views on its own while charging.
pub const LONG_NOTE_WORDS: usize = 20_000;
/// How long a note must be quiet before its views update on their own.
pub const QUIET_MS: u64 = 60_000;

/// The built-in views, in the order "Add view" lists them.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum ViewKind {
    Overview,
    KeyPoints,
    ActionItems,
    Cornell,
    Outline,
    Timeline,
    Glossary,
    Questions,
    /// A Mermaid mind map (MD-14).
    MindMap,
    /// A table.
    Compare,
    ProsCons,
    StudyGuide,
}

impl ViewKind {
    pub const ALL: [ViewKind; 12] = [
        ViewKind::Overview,
        ViewKind::KeyPoints,
        ViewKind::ActionItems,
        ViewKind::Cornell,
        ViewKind::Outline,
        ViewKind::Timeline,
        ViewKind::Glossary,
        ViewKind::Questions,
        ViewKind::MindMap,
        ViewKind::Compare,
        ViewKind::ProsCons,
        ViewKind::StudyGuide,
    ];

    /// The `view` property.
    pub fn as_str(self) -> &'static str {
        match self {
            ViewKind::Overview => "overview",
            ViewKind::KeyPoints => "key-points",
            ViewKind::ActionItems => "action-items",
            ViewKind::Cornell => "cornell",
            ViewKind::Outline => "outline",
            ViewKind::Timeline => "timeline",
            ViewKind::Glossary => "glossary",
            ViewKind::Questions => "questions",
            ViewKind::MindMap => "mind-map",
            ViewKind::Compare => "compare",
            ViewKind::ProsCons => "pros-cons",
            ViewKind::StudyGuide => "study-guide",
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        ViewKind::ALL.into_iter().find(|k| k.as_str() == s)
    }

    /// The file name, without `.md`. The apps show their own translated
    /// tab names from the `view` property.
    pub fn file_name(self) -> &'static str {
        match self {
            ViewKind::Overview => "Overview",
            ViewKind::KeyPoints => "Key points",
            ViewKind::ActionItems => "Action items",
            ViewKind::Cornell => "Cornell sheet",
            ViewKind::Outline => "Outline",
            ViewKind::Timeline => "Timeline",
            ViewKind::Glossary => "Glossary",
            ViewKind::Questions => "Questions to review",
            ViewKind::MindMap => "Mind map",
            ViewKind::Compare => "Compare",
            ViewKind::ProsCons => "Pros and cons",
            ViewKind::StudyGuide => "Study guide",
        }
    }

    fn instruction(self) -> &'static str {
        match self {
            ViewKind::Overview => {
                "Write an overview: a short paragraph on what the notes are about, then the main topics as a list, one per line starting with \"- \"."
            }
            ViewKind::KeyPoints => {
                "Write the key points as a list, one point per line, each line starting with \"- \"."
            }
            ViewKind::ActionItems => {
                "List only the action items: tasks, follow-ups and things someone agreed to do. One per line, each starting with \"- [ ] \". Add the person and the date when the notes mention them. If there are none, reply with exactly: [none]"
            }
            ViewKind::Cornell => {
                "Write a Cornell sheet with three sections. \"## Cues\": the questions and key words, one per line starting with \"- \". \"## Notes\": the matching notes, one per line starting with \"- \". \"## Summary\": two or three sentences."
            }
            ViewKind::Outline => {
                "Write an outline of the notes as a nested list: main topics start with \"- \", their details are indented by two spaces."
            }
            ViewKind::Timeline => {
                "Write a timeline of the dates, times and events in the notes, in order, one per line as \"- <date or time>: <event>\". If there are none, reply with exactly: [none]"
            }
            ViewKind::Glossary => {
                "Write a glossary of the terms the notes use, in alphabetical order, one per line as \"- **term**: meaning\"."
            }
            ViewKind::Questions => {
                "Write questions to review the notes with, one per line starting with \"- \", each followed by its short answer on the same line after \" — \"."
            }
            ViewKind::MindMap => {
                "Write a mind map of the notes as a Mermaid mindmap in a code block that starts with ```mermaid and the line mindmap, with the main subject as the root and at most three levels. Do not put passage numbers inside the code block; after it, list the main branches with their passage numbers, one per line starting with \"- \"."
            }
            ViewKind::Compare => {
                "Compare the things the notes compare in one Markdown table, one row per thing and one column per aspect. Cite passage numbers in the cells. If the notes compare nothing, reply with exactly: [none]"
            }
            ViewKind::ProsCons => {
                "Write the pros and cons the notes mention, as two sections \"## Pros\" and \"## Cons\", one point per line starting with \"- \"."
            }
            ViewKind::StudyGuide => {
                "Write a study guide: \"## Key ideas\" as a list, \"## Terms\" as a list of \"**term**: meaning\", and \"## Check yourself\" with three to five questions."
            }
        }
    }

    fn max_tokens(self) -> u32 {
        match self {
            ViewKind::StudyGuide | ViewKind::Cornell | ViewKind::Outline => 1600,
            ViewKind::MindMap | ViewKind::Compare => 1200,
            _ => 900,
        }
    }
}

/// What a view is: built in or the person's own.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ViewSpec {
    BuiltIn(ViewKind),
    Custom { name: String, instruction: String },
}

impl ViewSpec {
    /// The file and tab name.
    pub fn name(&self) -> String {
        match self {
            ViewSpec::BuiltIn(k) => k.file_name().to_owned(),
            ViewSpec::Custom { name, .. } => name.clone(),
        }
    }

    /// The `view` property: the built-in name, or `custom`.
    pub fn id(&self) -> &str {
        match self {
            ViewSpec::BuiltIn(k) => k.as_str(),
            ViewSpec::Custom { .. } => "custom",
        }
    }

    pub fn instruction(&self) -> String {
        match self {
            ViewSpec::BuiltIn(k) => k.instruction().to_owned(),
            ViewSpec::Custom { instruction, .. } => format!(
                "Follow this instruction from the user: {}. Use Markdown.",
                instruction.trim().trim_end_matches('.')
            ),
        }
    }

    pub fn max_tokens(&self) -> u32 {
        match self {
            ViewSpec::BuiltIn(k) => k.max_tokens(),
            ViewSpec::Custom { .. } => 1200,
        }
    }
}

/// "Keep views up to date" and the default views for new notes.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ViewsSettings {
    #[serde(default = "yes")]
    pub keep_up_to_date: bool,
    /// The `view` names of built-in views; none by default.
    #[serde(default)]
    pub defaults: Vec<String>,
}

fn yes() -> bool {
    true
}

impl Default for ViewsSettings {
    fn default() -> Self {
        ViewsSettings {
            keep_up_to_date: true,
            defaults: Vec::new(),
        }
    }
}

/// A view saved next to a note.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SavedView {
    pub name: String,
    /// Library path of the view's file.
    pub path: String,
    /// The `view` property.
    pub view: String,
    pub made: String,
    pub from: String,
    pub engine: String,
    /// The note changed since the view was made: "Out of date · Update".
    pub out_of_date: bool,
    /// The version of each page of a notebook when the view was made, in
    /// page order; empty for other notes and for views made before.
    pub page_versions: Vec<PageVersion>,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
struct CustomView {
    name: String,
    instruction: String,
}

/// The folder that holds the views of the item at `note_path`:
/// `Biology/Cells.md` and `Biology/Cells.ink` give `Biology/Cells.views`,
/// a recording `Lecture.m4a` gives `Lecture.m4a.views`.
pub fn views_folder(note_path: &str) -> String {
    // An encrypted note keeps its views folder: `Cells.md.age` has `Cells.views`.
    let stem = note_path
        .strip_suffix(".md.age")
        .or_else(|| note_path.strip_suffix(".md"))
        .or_else(|| note_path.strip_suffix(".ink"))
        .unwrap_or(note_path);
    format!("{stem}{VIEWS_SUFFIX}")
}

/// For a folder named `name`, the names a note it belongs to could have.
/// The library list hides the folder while one of them exists.
pub fn owners_of(name: &str) -> Vec<String> {
    match name.strip_suffix(VIEWS_SUFFIX) {
        Some(stem) if !stem.is_empty() => {
            let mut out = vec![
                format!("{stem}.md"),
                format!("{stem}.md.age"),
                format!("{stem}.ink"),
            ];
            if stem.contains('.') {
                out.push(stem.to_owned());
            }
            out
        }
        _ => Vec::new(),
    }
}

/// Whether open views should update by themselves now: "Keep views up to
/// date" on, the note quiet for a minute, and long notes only while
/// charging.
pub fn should_update(keep: bool, words: usize, quiet_ms: u64, charging: bool) -> bool {
    keep && quiet_ms >= QUIET_MS && (words <= LONG_NOTE_WORDS || charging)
}

/// The version of a note's text: changes whenever any of its sources
/// does.
pub fn version_of(texts: impl IntoIterator<Item = impl AsRef<str>>) -> String {
    let mut h = blake3::Hasher::new();
    for t in texts {
        h.update(t.as_ref().as_bytes());
        h.update(&[0x1f]);
    }
    crate::util::hex(&h.finalize().as_bytes()[..8])
}

/// A safe file name for an own view.
fn valid_view_name(name: &str) -> bool {
    let n = name.trim();
    !n.is_empty()
        && n.len() <= 80
        && !n.starts_with('.')
        && !n.contains(['/', '\\', ':', '*', '?', '"', '<', '>', '|'])
        && !n.chars().any(char::is_control)
}

/// Rewrites every source number `[n]` of a model's answer with `f(n, in_code)`: `Some` puts the
/// text in its place, `None` drops it. Wiki links `[[…]]` and Markdown links `[…](…)` are left.
fn map_refs(text: &str, f: &mut dyn FnMut(u32, bool) -> Option<String>) -> String {
    let mut out = String::new();
    let mut fence = false;
    for line in text.split_inclusive('\n') {
        if line.trim_start().starts_with("```") {
            fence = !fence;
            out.push_str(line);
            continue;
        }
        let mut rest = line;
        while let Some(start) = rest.find('[') {
            out.push_str(&rest[..start]);
            let after = &rest[start + 1..];
            let digits = after.chars().take_while(char::is_ascii_digit).count();
            let closes = digits > 0 && after[digits..].starts_with(']');
            let wiki = rest[..start].ends_with('[') || after[digits..].starts_with("](");
            if closes && !wiki {
                let n: u32 = after[..digits].parse().unwrap_or(0);
                if let Some(t) = f(n, fence) {
                    out.push_str(&t);
                }
                rest = &after[digits + 1..];
            } else {
                out.push('[');
                rest = after;
            }
        }
        out.push_str(rest);
    }
    out
}

/// The text of a view with its source numbers as links to the spot,
/// `[[Biology#Cells|1]]`. Inside code blocks (the mind map) numbers are
/// dropped, since they would break the diagram.
pub fn link_refs(text: &str, sources: &[PlanItem]) -> String {
    map_refs(text, &mut |n, fence| {
        if fence {
            return None;
        }
        sources
            .iter()
            .find(|s| s.n == n)
            .map(|src| format!("[[{}|{n}]]", src.anchor.link(&src.path)))
    })
}

/// A view's own numbering (flow 14, f14-views): the sources it cites become 1, 2, 3… in the
/// order the text first cites them, with no gaps, and the numbers in the text follow. Numbers
/// inside code blocks and numbers that cite nothing stay as they are (and [`link_refs`] drops
/// them).
pub fn renumber_refs(text: &str, sources: &[PlanItem]) -> (String, Vec<PlanItem>) {
    let mut order: Vec<u32> = Vec::new();
    map_refs(text, &mut |n, fence| {
        if !fence && !order.contains(&n) && sources.iter().any(|s| s.n == n) {
            order.push(n);
        }
        None
    });
    let new_of = |n: u32| {
        order
            .iter()
            .position(|m| *m == n)
            .map(|i| u32::try_from(i + 1).unwrap_or(u32::MAX))
    };
    let text = map_refs(text, &mut |n, fence| {
        let to = if fence { None } else { new_of(n) };
        Some(format!("[{}]", to.unwrap_or(n)))
    });
    let renumbered = order
        .iter()
        .filter_map(|old| sources.iter().find(|s| s.n == *old))
        .map(|s| {
            let mut s = s.clone();
            s.n = new_of(s.n).unwrap_or(s.n);
            s
        })
        .collect();
    (text, renumbered)
}

/// The Markdown of a view file, numbered by [`renumber_refs`]. The `sources` property is the
/// legend of the numbers the view cites, `[{"n":1,"title":"Cells","path":"Biology/Cells.md"}]`,
/// written only when it cites something; views made before it have none
/// and still load (their legend comes from the links). `pages` is the
/// version of each page of a notebook, for "Page N changed".
pub fn view_markdown(
    spec: &ViewSpec,
    outcome: &Outcome,
    version: &str,
    pages: &[PageVersion],
    made: &str,
) -> String {
    let (text, cited) = renumber_refs(outcome.text.trim(), &outcome.sources);
    let body = link_refs(&text, &cited);
    let legend: Vec<ViewSource> = cited.iter().map(ViewSource::of).collect();
    let sources = if legend.is_empty() {
        String::new()
    } else {
        format!(
            "sources: {}\n",
            serde_json::to_string(&legend).unwrap_or_else(|_| "[]".into())
        )
    };
    format!(
        "---\nview: {}\nmade: {made}\nfrom: {version}\nengine: {}\n{sources}{}---\n# {}\n\n{}\n",
        spec.id(),
        outcome.engine.engine,
        pages_property(pages),
        spec.name(),
        body.trim_end()
    )
}

/// The text after a front matter block, or all of it when there is none.
pub fn body_of(text: &str) -> &str {
    let Some(rest) = text
        .strip_prefix("---\n")
        .or_else(|| text.strip_prefix("---\r\n"))
    else {
        return text;
    };
    let mut at = 0;
    for line in rest.split_inclusive('\n') {
        at += line.len();
        if matches!(line.trim_end(), "---" | "...") {
            return &rest[at..];
        }
    }
    text
}

/// "Copy to notes": the view, or a part of it, as a callout, so what the
/// model wrote never mixes silently with what the person wrote.
pub fn view_callout(view_name: &str, text: &str) -> String {
    let mut out = format!("> [!note] {view_name}\n");
    for line in text.trim().lines() {
        if line.is_empty() {
            out.push_str(">\n");
        } else {
            out.push_str("> ");
            out.push_str(line);
            out.push('\n');
        }
    }
    out
}

/// The action items of a view, for "Make a task" (LRN-02): the text of
/// every `- [ ]` line, without source links.
pub fn action_items(view_text: &str) -> Vec<String> {
    view_text
        .lines()
        .filter_map(|l| l.trim_start().strip_prefix("- [ ] "))
        .map(|t| {
            let mut t = t.to_owned();
            while let Some(i) = t.find("[[") {
                let Some(j) = t[i..].find("]]") else { break };
                t.replace_range(i..i + j + 2, "");
            }
            t.trim().to_owned()
        })
        .filter(|t| !t.is_empty())
        .collect()
}

/// The `key: value` properties of a front matter block.
pub(super) fn properties(text: &str) -> Vec<(String, String)> {
    let mut lines = text.lines();
    if lines.next().map(str::trim_end) != Some("---") {
        return Vec::new();
    }
    let mut out = Vec::new();
    for l in lines {
        if matches!(l.trim_end(), "---" | "...") {
            break;
        }
        if let Some((k, v)) = l.split_once(':') {
            out.push((k.trim().to_owned(), v.trim().trim_matches('"').to_owned()));
        }
    }
    out
}

pub(super) fn property(props: &[(String, String)], key: &str) -> String {
    props
        .iter()
        .find(|(k, _)| k == key)
        .map(|(_, v)| v.clone())
        .unwrap_or_default()
}

impl Assistant {
    pub fn views_settings(&self) -> ViewsSettings {
        setting_json(&self.lib, VIEWS_KEY)
            .and_then(|v| serde_json::from_value(v).ok())
            .unwrap_or_default()
    }

    pub fn set_views_settings(&self, settings: &ViewsSettings) -> Result<(), AiError> {
        let mut s = settings.clone();
        s.defaults.retain(|d| ViewKind::parse(d).is_some());
        let value = serde_json::to_string(&s).map_err(|e| AiError::Invalid(e.to_string()))?;
        Ok(self.lib.set_setting(VIEWS_KEY, &value)?)
    }

    fn custom_dir(&self) -> std::path::PathBuf {
        self.lib
            .root()
            .join(crate::library::INKSTEAD_DIR)
            .join("ai")
            .join("views")
    }

    fn stored_custom(&self) -> Vec<CustomView> {
        match setting_json(&self.lib, CUSTOM_KEY) {
            Some(Value::Array(items)) => items
                .into_iter()
                .filter_map(|v| serde_json::from_value::<CustomView>(v).ok())
                .filter(|c| valid_view_name(&c.name))
                .collect(),
            _ => Vec::new(),
        }
    }

    /// The person's own views: from the synced setting, then templates put
    /// in `.inkstead/ai/views/` by hand.
    pub fn custom_views(&self) -> Vec<ViewSpec> {
        let mut list = self.stored_custom();
        if let Ok(entries) = std::fs::read_dir(self.custom_dir()) {
            let mut files: Vec<_> = entries.filter_map(|e| e.ok()).map(|e| e.path()).collect();
            files.sort();
            for path in files {
                let Some(name) = path
                    .file_name()
                    .and_then(|n| n.to_str())
                    .and_then(|n| n.strip_suffix(".md"))
                else {
                    continue;
                };
                if list.iter().any(|c| c.name == name) || !valid_view_name(name) {
                    continue;
                }
                if let Ok(text) = std::fs::read_to_string(&path) {
                    let instruction = property(&properties(&text), "instruction");
                    if !instruction.is_empty() {
                        list.push(CustomView {
                            name: name.to_owned(),
                            instruction,
                        });
                    }
                }
            }
        }
        list.into_iter()
            .map(|c| ViewSpec::Custom {
                name: c.name,
                instruction: c.instruction,
            })
            .collect()
    }

    /// The built-in views, then the person's own: what "Add view" lists.
    pub fn view_specs(&self) -> Vec<ViewSpec> {
        let mut out: Vec<ViewSpec> = ViewKind::ALL.into_iter().map(ViewSpec::BuiltIn).collect();
        out.extend(self.custom_views());
        out
    }

    /// "New view": saves an own view as a small Markdown template.
    pub fn save_custom_view(&self, name: &str, instruction: &str) -> Result<ViewSpec, AiError> {
        let name = name.trim();
        if !valid_view_name(name) || ViewKind::ALL.iter().any(|k| k.file_name() == name) {
            return Err(AiError::Invalid("choose another name for the view".into()));
        }
        let instruction = instruction.trim();
        if instruction.is_empty() {
            return Err(AiError::Invalid("write what the view should show".into()));
        }
        let mut list = self.stored_custom();
        list.retain(|c| c.name != name);
        list.push(CustomView {
            name: name.to_owned(),
            instruction: instruction.to_owned(),
        });
        self.store_custom(&list)?;
        Ok(ViewSpec::Custom {
            name: name.to_owned(),
            instruction: instruction.to_owned(),
        })
    }

    pub fn remove_custom_view(&self, name: &str) -> Result<(), AiError> {
        let mut list = self.stored_custom();
        list.retain(|c| c.name != name);
        self.store_custom(&list)?;
        if valid_view_name(name) {
            let _ = std::fs::remove_file(self.custom_dir().join(format!("{name}.md")));
        }
        Ok(())
    }

    fn store_custom(&self, list: &[CustomView]) -> Result<(), AiError> {
        let value = serde_json::to_string(list).map_err(|e| AiError::Invalid(e.to_string()))?;
        self.lib.set_setting(CUSTOM_KEY, &value)?;
        let dir = self.custom_dir();
        let _ = std::fs::create_dir_all(&dir);
        for c in list {
            let text = format!(
                "---\ninstruction: {}\n---\n",
                serde_json::to_string(&c.instruction).unwrap_or_default()
            );
            let _ =
                crate::util::write_if_changed(&dir.join(format!("{}.md", c.name)), text.as_bytes());
        }
        Ok(())
    }

    pub(super) fn sources_of(&self, path: &str) -> Result<(ItemRef, Vec<super::Segment>), AiError> {
        let rel = paths::normalize(path)?;
        let item = self.lib.item(&rel)?;
        let item = ItemRef {
            path: item.path,
            kind: item.kind,
        };
        let sources = self
            .sources
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        let segs = gather(&self.lib, &sources, &item)?;
        Ok((item, segs))
    }

    /// Whether the note is encrypted; fails while it is locked, since views
    /// of an encrypted note are only made while it is unlocked.
    pub(super) fn check_unlocked_for(&self, note: &str) -> Result<bool, AiError> {
        let rel = paths::normalize(note)?;
        let encrypted = self.lib.is_encrypted(&rel)? || self.lib.in_encrypted_folder(&rel);
        if encrypted && !self.lib.encryption_unlocked() {
            return Err(AiError::Blocked(
                "Unlock the encrypted notes to make or update their views.".into(),
            ));
        }
        Ok(encrypted)
    }

    /// The version of the note's text now, to compare with a view's
    /// `from`. Web sources added to the views count too; a note without
    /// them keeps the version it always had.
    pub fn note_version(&self, path: &str) -> Result<String, AiError> {
        let (item, segs) = self.sources_of(path)?;
        let media = self
            .lib
            .item(&item.path)
            .map(|i| self.media_of(&i))
            .unwrap_or_default();
        let web = self.web_source_texts(&item.path);
        Ok(version_of(
            segs.iter()
                .map(|s| s.text.as_str())
                .chain(
                    media
                        .iter()
                        .flat_map(|m| m.segments.iter().map(|s| s.text.as_str())),
                )
                .chain(web.iter().map(|w| w.text.as_str())),
        ))
    }

    /// Step one of a view: gathers every source of the note. Only an
    /// engine on this device makes views.
    pub fn prepare_view(&self, path: &str, spec: &ViewSpec) -> Result<Plan, AiError> {
        let target = SummaryTarget::Item {
            path: path.to_owned(),
            pages: None,
        };
        self.check_unlocked_for(path)?;
        // The note's own text may be empty: a lecture recording or a scan
        // with few notes still makes a view from its transcript or pictures.
        let mut plan = self.prepare_summary_inner(Feature::NoteViews, &target, None, None, true)?;
        if plan.engine.external {
            return Err(AiError::Blocked(
                "Note views are made on this device only. Choose the local or the system model for note views."
                    .into(),
            ));
        }
        let note = paths::normalize(path)?;
        let note = self.lib.item(&note)?.path;
        self.add_web_items(&mut plan, &note);
        if plan.items.iter().all(|i| i.text.trim().is_empty()) {
            return Err(AiError::NoText("No text found to summarize.".into()));
        }
        let version = self.note_version(&note)?;
        let pages = self.page_versions(&note)?;
        plan.task = Task::View {
            spec: spec.clone(),
            language: self.settings().summary_language.clone(),
            version,
            note,
            pages,
        };
        Ok(plan)
    }

    /// The passages of the note's recordings, pictures and web sources,
    /// numbered after the note's own; a web page has its title as label.
    fn add_web_items(&self, plan: &mut Plan, note: &str) {
        let mut n = u32::try_from(plan.items.len()).unwrap_or(u32::MAX);
        let mut added = false;
        // Recordings and pictures first, in the note's own order.
        let media = self
            .lib
            .item(note)
            .map(|i| self.media_of(&i))
            .unwrap_or_default();
        for m in media {
            for p in passages(&m.path, &m.segments, PASSAGE_TOKENS) {
                n = n.saturating_add(1);
                let label = match &p.anchor {
                    Anchor::Time { ms, .. } => format!(
                        "{}, {}",
                        m.title,
                        super::live::clock(u64::try_from(*ms).unwrap_or(0))
                    ),
                    _ => super::plan::label_of(&p.path, &p.anchor),
                };
                plan.items.push(PlanItem {
                    id: p.id,
                    n,
                    path: p.path,
                    kind: p.kind,
                    anchor: p.anchor,
                    label,
                    text: p.text,
                    tokens: p.tokens,
                    included: true,
                });
                added = true;
            }
        }
        for web in self.web_source_texts(note) {
            for p in passages(&web.path, &markdown_segments(&web.text), PASSAGE_TOKENS) {
                n = n.saturating_add(1);
                let label = match &p.anchor {
                    Anchor::Line {
                        heading: Some(h), ..
                    } if *h != web.title => format!("{} › {h}", web.title),
                    _ => web.title.clone(),
                };
                plan.items.push(PlanItem {
                    id: p.id,
                    n,
                    path: p.path,
                    kind: p.kind,
                    anchor: p.anchor,
                    label,
                    text: p.text,
                    tokens: p.tokens,
                    included: true,
                });
                added = true;
            }
        }
        if added {
            let words: usize = plan
                .items
                .iter()
                .map(|i| super::chunk::word_count(&i.text))
                .sum();
            if words >= 100 {
                plan.notices.retain(|x| !matches!(x, Notice::ShortText));
            } else if !plan.notices.contains(&Notice::ShortText) {
                plan.notices.push(Notice::ShortText);
            }
            let total: u32 = plan.items.iter().map(|i| i.tokens + 12).sum();
            plan.notices.retain(|x| !matches!(x, Notice::InParts(_)));
            if total + summary::PROMPT_OVERHEAD > plan.budget {
                plan.notices
                    .push(Notice::InParts(total.div_ceil(CHUNK_TOKENS).max(2)));
            }
        }
    }

    /// The views folder of `note`, made when missing and encrypted when the
    /// note is, before anything is written into it.
    pub(super) fn ensure_views_folder(
        &self,
        note: &str,
        encrypted: bool,
    ) -> Result<String, AiError> {
        let folder = views_folder(note);
        if self.lib.item(&folder).is_err() {
            let parent = paths::parent(&folder);
            self.lib.create_folder(parent, paths::name(&folder))?;
        }
        // The folder is encrypted before any view is written into it, so a
        // new view is sealed from its first byte.
        if encrypted && !self.lib.in_encrypted_folder(&folder) {
            self.lib.encrypt_item(&folder)?;
        }
        Ok(folder)
    }

    /// Writes the view of `plan`, after [`Assistant::run`], into
    /// `<Note>.views/<View name>.md`, replacing an older one (the later
    /// one wins). Returns the view's path. The note itself is not touched.
    pub fn save_view(&self, plan: &Plan, outcome: &Outcome) -> Result<String, AiError> {
        let Task::View {
            spec,
            version,
            note,
            pages,
            ..
        } = &plan.task
        else {
            return Err(AiError::Invalid("not a note view".into()));
        };
        self.check_switch(AiSwitch::NoteViews)?;
        if outcome.text.trim().is_empty() {
            return Err(AiError::NoText("The view came back empty.".into()));
        }
        let encrypted = self.check_unlocked_for(note)?;
        let folder = self.ensure_views_folder(note, encrypted)?;
        let text = view_markdown(spec, outcome, version, pages, &summary::today());
        let plain = paths::join(&folder, &format!("{}.md", spec.name()));
        let sealed = format!("{plain}{}", crate::vault::ENCRYPTED_EXT);
        let path = match self.lib.item(&sealed).or_else(|_| self.lib.item(&plain)) {
            Ok(item) => item.path,
            Err(_) => self.lib.create_note(&folder, &spec.name())?.path,
        };
        if encrypted && !path.ends_with(crate::vault::ENCRYPTED_EXT) {
            return Err(AiError::Blocked(
                "The view would not be encrypted, so it was not saved.".into(),
            ));
        }
        let note = self.lib.open_note(&path)?;
        note.set_text(&text);
        note.save()?;
        Ok(path)
    }

    /// The views saved next to the note at `path`, with whether each is
    /// out of date.
    pub fn views_of(&self, path: &str) -> Result<Vec<SavedView>, AiError> {
        let rel = paths::normalize(path)?;
        let folder = views_folder(&rel);
        let Ok(items) = self
            .lib
            .list_folder(&folder, crate::tree::SortOrder::default())
        else {
            return Ok(Vec::new());
        };
        let current = self.note_version(&rel).ok();
        let mut out = Vec::new();
        for item in items {
            let file_name = paths::name(&item.path).to_owned();
            let Some(name) = file_name
                .strip_suffix(".md.age")
                .or_else(|| file_name.strip_suffix(".md"))
                .map(str::to_owned)
            else {
                continue;
            };
            // A locked view shows by name only.
            let text = self
                .lib
                .open_note(&item.path)
                .map(|n| n.text())
                .unwrap_or_default();
            let props = properties(&text);
            let from = property(&props, "from");
            out.push(SavedView {
                name,
                path: item.path.clone(),
                view: property(&props, "view"),
                made: property(&props, "made"),
                out_of_date: !from.is_empty() && current.as_deref().is_some_and(|c| c != from),
                from,
                engine: property(&props, "engine"),
                page_versions: page_versions_of(&text),
            });
        }
        // Built-in views in their own order, then own views by name.
        let rank = |v: &SavedView| {
            ViewKind::parse(&v.view)
                .and_then(|k| ViewKind::ALL.iter().position(|x| *x == k))
                .unwrap_or(ViewKind::ALL.len())
        };
        out.sort_by(|a, b| rank(a).cmp(&rank(b)).then_with(|| a.name.cmp(&b.name)));
        Ok(out)
    }

    /// "Keep views up to date" (AUD-23 step 4): updates the views of the
    /// note at `path` that are out of date, when the setting is on, the
    /// note has been quiet for `quiet_ms` (at least a minute) and, for a
    /// note over 20,000 words, the device is `charging`. Blocking: the apps
    /// call it in the background. Returns how many views were updated.
    pub fn update_stale_views(
        &self,
        path: &str,
        quiet_ms: u64,
        charging: bool,
        cancel: &super::Cancel,
    ) -> Result<u32, AiError> {
        let settings = self.views_settings();
        if !settings.keep_up_to_date || !self.feature_on(AiSwitch::NoteViews) {
            return Ok(0);
        }
        let stale: Vec<SavedView> = self
            .views_of(path)?
            .into_iter()
            .filter(|v| v.out_of_date && !v.view.is_empty())
            .collect();
        if stale.is_empty() {
            return Ok(0);
        }
        let (_, segs) = self.sources_of(path)?;
        let words: usize = segs.iter().map(|s| super::chunk::word_count(&s.text)).sum();
        if !should_update(true, words, quiet_ms, charging) {
            return Ok(0);
        }
        let customs = self.custom_views();
        let mut done = 0;
        for v in stale {
            if cancel.is_cancelled() {
                break;
            }
            let spec = match ViewKind::parse(&v.view) {
                Some(k) => ViewSpec::BuiltIn(k),
                None => match customs.iter().find(|c| c.name() == v.name) {
                    Some(c) => c.clone(),
                    None => continue,
                },
            };
            let plan = self.prepare_view(path, &spec)?;
            let outcome = self.run(
                &plan,
                super::Decision::Send,
                &mut |_| {},
                &mut |_, _| {},
                cancel,
            )?;
            if outcome.finish != super::Finish::Done {
                break;
            }
            self.save_view(&plan, &outcome)?;
            done += 1;
        }
        Ok(done)
    }
}
