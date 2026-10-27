// SPDX-License-Identifier: GPL-3.0-or-later

//! Note templates (MD-11): Obsidian's core Templates variables (`{{title}}`,
//! `{{date}}`, `{{time}}`, `{{date:FORMAT}}`, `{{time:FORMAT}}`) and
//! Inkstead's own (`{{date+7d:FORMAT}}`, `{{folder}}`, `{{cursor}}`,
//! `{{prompt:Question}}`, `{{select:Question|a,b}}`, `{{clipboard}}`,
//! `{{uuid}}`). Unknown variables and Templater code stay as written;
//! `\{{` gives a literal `{{`.
//!
//! Settings (synced, SYN-10): `templates.folder` (`Templates`),
//! `templates.dateFormat` (`YYYY-MM-DD`), `templates.timeFormat` (`HH:mm`),
//! `templates.digits` (`western` or `eastern`, for Arabic) and
//! `templates.folderDefaults` (folder path to template path). In an
//! Obsidian vault the folder and formats follow `.obsidian/templates.json`
//! while `obsidian.follow` is on (the default).
//!
//! Not to be confused with [`crate::template`], the paper templates of
//! notebook pages.

pub mod format;
pub mod obsidian;

use std::collections::HashMap;

use chrono::{DateTime, Duration, FixedOffset, Months, TimeZone};

use crate::error::{Error, Result};
use crate::library::Library;
use crate::markdown::patch;
use crate::markdown::props::front_matter;
use crate::paths;
use crate::text::{Utf16Map, utf16_to_byte};
use crate::tree::{ItemKind, LibraryItem};
use format::Locale;

pub use format::{format as format_moment, parse_date};

/// The default templates folder outside a vault.
pub const DEFAULT_FOLDER: &str = "Templates";
pub const DEFAULT_DATE_FORMAT: &str = "YYYY-MM-DD";
pub const DEFAULT_TIME_FORMAT: &str = "HH:mm";
/// Shown when a template holds Templater code.
pub const TEMPLATER_WARNING: &str =
    "This template contains Templater code that Inkstead doesn't run.";

/// A question a template asks before it can be expanded.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TemplatePrompt {
    /// Where the answer goes in [`TemplateContext::answers`].
    pub key: String,
    pub question: String,
    /// The choices of a `{{select:...}}`; empty for free text.
    pub options: Vec<String>,
}

/// What a template is expanded with.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct TemplateContext {
    /// The new note's title (for an insert, the note's title).
    pub title: String,
    /// Item path of the note's folder.
    pub folder: String,
    /// Unix milliseconds; 0 means now.
    pub now_ms: i64,
    /// App language: `en`, `nl` or `ar`.
    pub lang: String,
    pub clipboard: String,
    /// Answers to prompts, by [`TemplatePrompt::key`].
    pub answers: HashMap<String, String>,
}

/// An expanded template. While `prompts` is not empty the app asks them and
/// calls again with the answers; `text` is then not final.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct TemplateResult {
    pub text: String,
    /// Where the cursor goes (UTF-16), from `{{cursor}}`.
    pub cursor: Option<u32>,
    pub prompts: Vec<TemplatePrompt>,
    pub warning: Option<String>,
}

/// Everything [`expand`] needs.
pub struct Expand<'a> {
    pub title: &'a str,
    pub folder: &'a str,
    pub now: DateTime<FixedOffset>,
    pub locale: Locale,
    pub clipboard: &'a str,
    pub answers: &'a HashMap<String, String>,
    pub date_format: &'a str,
    pub time_format: &'a str,
    /// Daily notes (MD-12 step 5): only date variables, so two devices
    /// make the same text. `{{time}}` gives the start of the day, prompts,
    /// the clipboard and `{{uuid}}` stay as written.
    pub deterministic: bool,
}

/// The result of [`expand`]; `cursor` is a byte offset.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Expanded {
    pub text: String,
    pub cursor: Option<usize>,
    pub prompts: Vec<TemplatePrompt>,
    pub warning: Option<String>,
}

/// `+7d`, `-1w`, `+2M`, `-1y` (also `h` and `m`).
fn apply_offset(now: DateTime<FixedOffset>, offset: &str) -> Option<DateTime<FixedOffset>> {
    if offset.is_empty() {
        return Some(now);
    }
    let (sign, rest) = match offset.as_bytes()[0] {
        b'+' => (1i64, &offset[1..]),
        b'-' => (-1i64, &offset[1..]),
        _ => return None,
    };
    let unit = rest.chars().last()?;
    let n: i64 = rest[..rest.len() - unit.len_utf8()].trim().parse().ok()?;
    let n = n * sign;
    match unit {
        'd' => now.checked_add_signed(Duration::days(n)),
        'w' => now.checked_add_signed(Duration::weeks(n)),
        'h' => now.checked_add_signed(Duration::hours(n)),
        'm' => now.checked_add_signed(Duration::minutes(n)),
        'M' | 'y' => {
            let months = if unit == 'y' { n * 12 } else { n };
            let m = Months::new(months.unsigned_abs() as u32);
            if months >= 0 {
                now.checked_add_months(m)
            } else {
                now.checked_sub_months(m)
            }
        }
        _ => None,
    }
}

fn uuid_v4() -> String {
    let id = ulid::Ulid::generate();
    let mut bytes = id.0.to_be_bytes();
    // The time part of a ULID is not random; mix it away.
    let hash = blake3::hash(&bytes);
    bytes.copy_from_slice(&hash.as_bytes()[..16]);
    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;
    let h = crate::util::hex(&bytes);
    format!(
        "{}-{}-{}-{}-{}",
        &h[..8],
        &h[8..12],
        &h[12..16],
        &h[16..20],
        &h[20..]
    )
}

/// Expands a template's text.
pub fn expand(template: &str, e: &Expand<'_>) -> Expanded {
    let mut out = String::with_capacity(template.len());
    let mut cursor = None;
    let mut prompts: Vec<TemplatePrompt> = Vec::new();
    let warning =
        (template.contains("<%") && template.contains("%>")).then(|| TEMPLATER_WARNING.to_owned());
    let start_of_day = e
        .now
        .date_naive()
        .and_hms_opt(0, 0, 0)
        .and_then(|d| e.now.timezone().from_local_datetime(&d).single())
        .unwrap_or(e.now);
    let mut rest = template;
    while let Some(i) = rest.find("{{") {
        if i > 0 && rest.as_bytes()[i - 1] == b'\\' {
            out.push_str(&rest[..i - 1]);
            out.push_str("{{");
            rest = &rest[i + 2..];
            continue;
        }
        out.push_str(&rest[..i]);
        let after = &rest[i + 2..];
        let Some(end) = after.find("}}") else {
            out.push_str(&rest[i..]);
            rest = "";
            break;
        };
        let inner = &after[..end];
        let whole = &rest[i..i + 2 + end + 2];
        rest = &after[end + 2..];
        if inner.contains('\n') {
            out.push_str(whole);
            continue;
        }
        let trimmed = inner.trim();
        let (name, arg) = match trimmed.split_once(':') {
            Some((n, a)) => (n.trim(), Some(a)),
            None => (trimmed, None),
        };
        let lower = name.to_lowercase();
        let base: String = lower
            .chars()
            .take_while(|c| c.is_ascii_alphabetic())
            .collect();
        let offset = &name[base.len()..];
        let replacement: Option<String> = match base.as_str() {
            "title" if offset.is_empty() && arg.is_none() => Some(e.title.to_owned()),
            "date" | "time" => {
                let format =
                    arg.map(str::trim)
                        .filter(|f| !f.is_empty())
                        .unwrap_or(if base == "date" {
                            e.date_format
                        } else {
                            e.time_format
                        });
                let base_time = if e.deterministic { start_of_day } else { e.now };
                apply_offset(base_time, offset.trim()).map(|t| format::format(format, &t, e.locale))
            }
            "yesterday" | "tomorrow" if offset.is_empty() => {
                let days = if base == "yesterday" { -1 } else { 1 };
                start_of_day
                    .checked_add_signed(Duration::days(days))
                    .map(|t| format::format(arg.unwrap_or(e.date_format).trim(), &t, e.locale))
            }
            "folder" if offset.is_empty() && arg.is_none() => {
                Some(paths::name(e.folder).to_owned())
            }
            "cursor" if offset.is_empty() && arg.is_none() => {
                if cursor.is_none() {
                    cursor = Some(out.len());
                }
                Some(String::new())
            }
            "clipboard" if offset.is_empty() && arg.is_none() && !e.deterministic => {
                Some(e.clipboard.to_owned())
            }
            "uuid" if offset.is_empty() && arg.is_none() && !e.deterministic => Some(uuid_v4()),
            "prompt" | "select" if offset.is_empty() && !e.deterministic => {
                let arg = arg.unwrap_or("").trim();
                let (question, options) = if base == "select" {
                    match arg.split_once('|') {
                        Some((q, opts)) => (
                            q.trim().to_owned(),
                            opts.split(',')
                                .map(str::trim)
                                .filter(|o| !o.is_empty())
                                .map(str::to_owned)
                                .collect(),
                        ),
                        None => (arg.to_owned(), Vec::new()),
                    }
                } else {
                    (arg.to_owned(), Vec::new())
                };
                let key = format!("{base}:{question}");
                match e.answers.get(&key).or_else(|| e.answers.get(&question)) {
                    Some(answer) => Some(answer.clone()),
                    None => {
                        if !prompts.iter().any(|p| p.key == key) {
                            prompts.push(TemplatePrompt {
                                key,
                                question,
                                options,
                            });
                        }
                        Some(String::new())
                    }
                }
            }
            _ => None,
        };
        match replacement {
            Some(r) => out.push_str(&r),
            None => out.push_str(whole),
        }
    }
    out.push_str(rest);
    Expanded {
        text: out,
        cursor,
        prompts,
        warning,
    }
}

/// A synced setting as a string (the JSON string's value, or the JSON
/// itself for other values).
pub(crate) fn setting_str(lib: &Library, key: &str) -> Option<String> {
    let raw = lib.setting(key).ok().flatten()?;
    match serde_json::from_str::<serde_json::Value>(&raw) {
        Ok(serde_json::Value::String(s)) => Some(s),
        Ok(serde_json::Value::Null) => None,
        Ok(other) => Some(other.to_string()),
        Err(_) => Some(raw),
    }
}

/// A synced setting as JSON.
pub(crate) fn setting_json(lib: &Library, key: &str) -> Option<serde_json::Value> {
    let raw = lib.setting(key).ok().flatten()?;
    serde_json::from_str(&raw).ok()
}

/// A boolean setting with a default.
pub(crate) fn setting_bool(lib: &Library, key: &str, default: bool) -> bool {
    match setting_json(lib, key) {
        Some(serde_json::Value::Bool(b)) => b,
        _ => default,
    }
}

/// Unix milliseconds as a time in the device's zone.
pub fn local_time(ms: i64) -> DateTime<FixedOffset> {
    let ms = if ms == 0 { crate::util::now_ms() } else { ms };
    let local = chrono::Local
        .timestamp_millis_opt(ms)
        .single()
        .unwrap_or_else(chrono::Local::now);
    local.fixed_offset()
}

/// Formats Unix milliseconds (device time zone) with a Moment format in
/// `en`, `nl` or `ar` (`ar-arab` for Eastern Arabic digits).
pub fn format_date(pattern: &str, ms: i64, lang: &str) -> String {
    format::format(pattern, &local_time(ms), Locale::parse(lang))
}

/// The library's template settings, with an Obsidian vault's own.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TemplateSettings {
    pub folder: String,
    pub date_format: String,
    pub time_format: String,
    pub eastern_digits: bool,
}

impl Library {
    /// True while an Obsidian vault's settings are followed (MD-21).
    pub(crate) fn follows_obsidian(&self) -> bool {
        obsidian::is_vault(self.root()) && setting_bool(self, "obsidian.follow", true)
    }

    pub fn template_settings(&self) -> TemplateSettings {
        let vault = if self.follows_obsidian() {
            obsidian::templates(self.root())
        } else {
            None
        };
        let vault = vault.unwrap_or_default();
        TemplateSettings {
            folder: vault
                .folder
                .or_else(|| {
                    setting_str(self, "templates.folder").map(|f| obsidian::folder_path(&f))
                })
                .unwrap_or_else(|| DEFAULT_FOLDER.to_owned()),
            date_format: vault
                .date_format
                .or_else(|| setting_str(self, "templates.dateFormat"))
                .unwrap_or_else(|| DEFAULT_DATE_FORMAT.to_owned()),
            time_format: vault
                .time_format
                .or_else(|| setting_str(self, "templates.timeFormat"))
                .unwrap_or_else(|| DEFAULT_TIME_FORMAT.to_owned()),
            eastern_digits: setting_str(self, "templates.digits").as_deref() == Some("eastern"),
        }
    }

    pub(crate) fn template_locale(&self, lang: &str) -> Locale {
        let mut locale = Locale::parse(lang);
        if locale.lang == format::Lang::Ar && self.template_settings().eastern_digits {
            locale.arabic_digits = true;
        }
        locale
    }

    /// The notes in the templates folder, by name. Empty when the folder
    /// does not exist.
    pub fn templates(&self) -> Result<Vec<LibraryItem>> {
        let folder = self.template_settings().folder;
        if !folder.is_empty() && self.item(&folder).is_err() {
            return Ok(Vec::new());
        }
        let mut out: Vec<LibraryItem> = self
            .walk(&folder)?
            .into_iter()
            .filter(|s| s.kind == ItemKind::Note)
            .filter_map(|s| self.item(&s.path).ok())
            .collect();
        out.sort_by(|a, b| {
            crate::text::natural_cmp(&a.name, &b.name).then_with(|| a.path.cmp(&b.path))
        });
        Ok(out)
    }

    pub(crate) fn read_text(&self, rel: &str) -> Result<String> {
        if let Some(note) = self.open_note_if_live(rel) {
            return Ok(note.text());
        }
        let abs = paths::fs_path(self.root(), rel);
        std::fs::read_to_string(&abs).map_err(|_| Error::NotFound(format!("note {rel}")))
    }

    fn expand_with(&self, template: &str, ctx: &TemplateContext, deterministic: bool) -> Expanded {
        let settings = self.template_settings();
        let answers = ctx.answers.clone();
        expand(
            template,
            &Expand {
                title: &ctx.title,
                folder: &ctx.folder,
                now: local_time(ctx.now_ms),
                locale: self.template_locale(&ctx.lang),
                clipboard: &ctx.clipboard,
                answers: &answers,
                date_format: &settings.date_format,
                time_format: &settings.time_format,
                deterministic,
            },
        )
    }

    /// Expands the template at `template_path`. When it asks questions,
    /// `prompts` lists them: ask the user and call again with the answers.
    pub fn expand_template(
        &self,
        template_path: &str,
        ctx: &TemplateContext,
    ) -> Result<TemplateResult> {
        let rel = paths::normalize(template_path)?;
        let template = self.read_text(&rel)?;
        let e = self.expand_with(&template, ctx, false);
        Ok(to_result(e))
    }

    /// The default template of a folder (`templates.folderDefaults`), the
    /// nearest folder above counting too.
    pub fn folder_template(&self, folder: &str) -> Option<String> {
        let Some(serde_json::Value::Object(map)) = setting_json(self, "templates.folderDefaults")
        else {
            return None;
        };
        let mut f = folder.trim_matches('/').to_owned();
        loop {
            if let Some(t) = map
                .get(&f)
                .and_then(|v| v.as_str())
                .filter(|t| !t.is_empty())
            {
                return Some(t.to_owned());
            }
            if f.is_empty() {
                return None;
            }
            f = paths::parent(&f).to_owned();
        }
    }

    /// Sets (or with `""` clears) a folder's default template.
    pub fn set_folder_template(&self, folder: &str, template_path: &str) -> Result<()> {
        let mut map = match setting_json(self, "templates.folderDefaults") {
            Some(serde_json::Value::Object(m)) => m,
            _ => serde_json::Map::new(),
        };
        let folder = folder.trim_matches('/').to_owned();
        if template_path.is_empty() {
            map.remove(&folder);
        } else {
            map.insert(folder, serde_json::Value::String(template_path.to_owned()));
        }
        self.set_setting(
            "templates.folderDefaults",
            &serde_json::Value::Object(map).to_string(),
        )
    }

    /// Creates a note `<title>.md` in `parent` from a template (`""` for
    /// the folder's default; with none the note starts with its title as
    /// a heading). Fails with `InvalidArgument` while prompts are
    /// unanswered.
    pub fn create_note_from_template(
        &self,
        parent: &str,
        title: &str,
        template_path: &str,
        ctx: &TemplateContext,
    ) -> Result<LibraryItem> {
        let parent = paths::normalize(parent)?;
        let template = if template_path.is_empty() {
            self.folder_template(&parent)
        } else {
            Some(paths::normalize(template_path)?)
        };
        let Some(template) = template else {
            return self.create_note(&parent, title);
        };
        let mut ctx = ctx.clone();
        ctx.title = title.trim().to_owned();
        ctx.folder = parent.clone();
        let text = self.read_text(&template)?;
        let e = self.expand_with(&text, &ctx, false);
        if !e.prompts.is_empty() {
            return Err(Error::InvalidArgument(
                "the template asks questions; answer them first".into(),
            ));
        }
        let item = self.create_note(&parent, title)?;
        let note = self.open_note(&item.path)?;
        note.set_text(&e.text);
        note.save()?;
        self.item(&item.path)
    }

    /// Inserts a template into a note at `at` (UTF-16): the text goes at
    /// that place and its properties are merged into the note's front
    /// matter. The note is not changed: `text` is the note's whole new
    /// text (apply it with `InkNote.setText`, one undo step) and `cursor`
    /// the new cursor position.
    pub fn insert_template(
        &self,
        note_path: &str,
        at: u32,
        template_path: &str,
        ctx: &TemplateContext,
    ) -> Result<TemplateResult> {
        let rel = paths::normalize(note_path)?;
        let note_text = self.read_text(&rel)?;
        let template = self.read_text(&paths::normalize(template_path)?)?;
        let mut ctx = ctx.clone();
        if ctx.title.is_empty() {
            let name = paths::name(&rel);
            ctx.title = name.strip_suffix(".md").unwrap_or(name).to_owned();
        }
        if ctx.folder.is_empty() {
            ctx.folder = paths::parent(&rel).to_owned();
        }
        let e = self.expand_with(&template, &ctx, false);
        if !e.prompts.is_empty() {
            return Ok(TemplateResult {
                text: note_text,
                cursor: Some(at),
                prompts: e.prompts,
                warning: e.warning,
            });
        }
        let (text, cursor) = insert_expanded(&note_text, at, &e);
        let map = Utf16Map::new(&text);
        Ok(TemplateResult {
            cursor: Some(map.at(cursor)),
            text,
            prompts: Vec::new(),
            warning: e.warning,
        })
    }
}

/// Puts an expanded template into `note` at UTF-16 offset `at`: the body
/// at that place (after the front matter when `at` is inside it), the
/// properties merged. Returns the text and the cursor (bytes).
pub(crate) fn insert_expanded(note: &str, at: u32, e: &Expanded) -> (String, usize) {
    let (props_part, body, body_start) = match front_matter(&e.text) {
        Some((_, block)) => (&e.text[..block.end], &e.text[block.end..], block.end),
        None => ("", e.text.as_str(), 0),
    };
    let mut at_byte = utf16_to_byte(note, at).unwrap_or(note.len());
    if let Some((_, block)) = front_matter(note)
        && at_byte < block.end
    {
        at_byte = block.end;
    }
    let mut text = String::with_capacity(note.len() + e.text.len());
    text.push_str(&note[..at_byte]);
    text.push_str(body);
    text.push_str(&note[at_byte..]);
    let mut cursor = at_byte
        + match e.cursor {
            Some(c) if c >= body_start => c - body_start,
            _ => body.len(),
        };
    if !props_part.is_empty() {
        let before = text.len();
        text = patch::merge_front_matter(&text, props_part);
        cursor += text.len() - before;
    }
    (text, cursor)
}

fn to_result(e: Expanded) -> TemplateResult {
    let cursor = e.cursor.map(|c| Utf16Map::new(&e.text).at(c));
    TemplateResult {
        text: e.text,
        cursor,
        prompts: e.prompts,
        warning: e.warning,
    }
}

#[cfg(test)]
mod tests;
