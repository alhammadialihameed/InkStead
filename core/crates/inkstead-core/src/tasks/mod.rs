// SPDX-License-Identifier: GPL-3.0-or-later

//! Tasks across the library (LRN-02, LRN-13, LRN-14): Markdown tasks in
//! notes, todo.txt lines and notebook checkboxes (read only), with dates,
//! priorities, recurrence and reminders; calendar.txt days; the agenda;
//! checklists.

pub mod calendar;
pub mod fields;
pub mod natural;
mod notebook;
pub mod recurrence;
mod steps;
pub mod todotxt;
pub use steps::{StepEdit, TaskStep, TaskSteps};

use std::collections::{HashMap, HashSet};
use std::io::{self, ErrorKind};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, OnceLock};

use chrono::{Duration, NaiveDate};

use crate::crdt::origin;
use crate::doc::note::{Note, note_doc_id};
use crate::error::{Error, IoContext, Result};
use crate::ink::inkj::InkjFile;
use crate::library::{ChangeKind, Library};
use crate::paths;
use crate::templates::{local_time, setting_bool, setting_str};
use crate::tree::{ItemKind, LibraryItem};
use fields::FieldKey;

pub use calendar::{CalendarDay, CalendarItem};
pub use natural::{NaturalDate, parse_natural_date};
pub use todotxt::TxtSpan;

/// Why part of the library's tasks couldn't be read (R-14).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum UnreadReason {
    /// A folder that couldn't be listed.
    Folder,
    /// A note, todo file or notebook that couldn't be read.
    Unreadable,
    /// A notebook with a missing page, or a page or book file that couldn't be read or parsed.
    Partial,
    /// An encrypted note or notebook: not read here, so its tasks aren't known.
    Protected,
}

/// A part of the library whose tasks couldn't be read. Its path is for matching only, never for showing.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Unread {
    /// An empty path denotes the library root and matches every reminder path in the library.
    pub path: String,
    pub reason: UnreadReason,
}

/// Tasks, with what couldn't be read. Complete when `unread` is empty.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct TaskList {
    pub tasks: Vec<TaskItem>,
    pub unread: Vec<Unread>,
}

/// Reminders, with what couldn't be read. An app keeps every planned reminder whose task is in or under an unread
/// path, and changes nothing when the call fails (R-14). An empty unread path covers the whole library.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct ReminderList {
    pub reminders: Vec<Reminder>,
    pub unread: Vec<Unread>,
}

/// The reason to report when two apply: protected, then unreadable, then partial.
fn worse(a: Option<UnreadReason>, b: UnreadReason) -> Option<UnreadReason> {
    let rank = |r: UnreadReason| match r {
        UnreadReason::Protected => 3,
        UnreadReason::Unreadable | UnreadReason::Folder => 2,
        UnreadReason::Partial => 1,
    };
    match a {
        Some(a) if rank(a) >= rank(b) => Some(a),
        _ => Some(b),
    }
}

/// A task from anywhere in the library.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct TaskItem {
    pub id: String,
    pub path: String,
    /// `markdown`, `todotxt` or `notebook`.
    pub source: String,
    /// Line index (from 0) in the file.
    pub line: u32,
    /// For notebook checkboxes: the page.
    pub page_id: Option<String>,
    /// The description, without fields.
    pub text: String,
    pub done: bool,
    /// Direct nested Markdown tasks, before filtering.
    pub steps_done: u32,
    pub steps_total: u32,
    pub due: Option<String>,
    pub scheduled: Option<String>,
    pub start: Option<String>,
    pub done_date: Option<String>,
    pub recurrence: Option<String>,
    /// `YYYY-MM-DD HH:MM[ Zone]`.
    pub reminder: Option<String>,
    /// 0 none, 1 highest to 5 lowest.
    pub priority: u8,
    pub tags: Vec<String>,
    pub projects: Vec<String>,
    pub contexts: Vec<String>,
    /// For notebook checkboxes: the checkbox object on the page, to tick
    /// it there (`InkPage::toggle_checkbox`).
    pub object_id: Option<String>,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct TaskFilter {
    /// Item paths of folders (or files); empty for all.
    pub folders: Vec<String>,
    pub tags: Vec<String>,
    pub projects: Vec<String>,
    pub contexts: Vec<String>,
    pub priorities: Vec<u8>,
    pub include_done: bool,
    /// Words that must all appear in the text.
    pub query: String,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct TaskFields {
    pub due: Option<String>,
    pub scheduled: Option<String>,
    pub start: Option<String>,
    pub recurrence: Option<String>,
    pub reminder: Option<String>,
    pub priority: u8,
}

/// An item of the agenda (calendar.txt and dated tasks).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AgendaItem {
    pub date: String,
    pub start: Option<String>,
    pub end: Option<String>,
    pub title: String,
    /// `calendar`, `markdown` or `todotxt`.
    pub source: String,
    pub path: String,
    pub line: u32,
}

/// The stable id of a task: its file, its source, its text without fields
/// and which occurrence of that text it is in the file.
pub fn task_id(path: &str, source: &str, text: &str, occurrence: usize) -> String {
    let mut h = blake3::Hasher::new();
    h.update(path.as_bytes());
    h.update(b"\0");
    h.update(source.as_bytes());
    h.update(b"\0");
    h.update(text.as_bytes());
    h.update(b"\0");
    h.update(&(occurrence as u64).to_le_bytes());
    format!("t-{}", &crate::util::hex(h.finalize().as_bytes())[..24])
}

/// The Markdown tasks of a note's text.
pub fn markdown_tasks(path: &str, text: &str) -> Vec<TaskItem> {
    parse_markdown_tasks(path, text, |_, _| {})
}

fn parse_markdown_tasks(
    path: &str,
    text: &str,
    mut child: impl FnMut(&TaskItem, &TaskItem),
) -> Vec<TaskItem> {
    let mut parents: Vec<(steps::Indent, usize)> = Vec::new();
    let mut out: Vec<TaskItem> = Vec::new();
    let mut seen: HashMap<String, usize> = HashMap::new();
    let choices = crate::study::quiz::choice_lines(text);
    let mut in_fence: Option<(char, usize)> = None;
    for (i, raw) in text.split('\n').enumerate() {
        let line = raw.trim_end_matches('\r');
        let trimmed = line.trim_start();
        let indent = steps::indent(line);
        while parents
            .last()
            .is_some_and(|(level, _)| !level.contains(indent))
        {
            parents.pop();
        }
        // Fenced code (``` or ~~~) holds no tasks.
        let fence = trimmed.chars().next().filter(|c| *c == '`' || *c == '~');
        if let Some(c) = fence {
            let n = trimmed.len() - trimmed.trim_start_matches(c).len();
            if n >= 3 {
                match in_fence {
                    None => in_fence = Some((c, n)),
                    Some((fc, fnn))
                        if fc == c
                            && n >= fnn
                            && trimmed.trim_start_matches(c).trim().is_empty() =>
                    {
                        in_fence = None
                    }
                    _ => {}
                }
                continue;
            }
        }
        if in_fence.is_some() {
            continue;
        }
        let first = trimmed.trim_start_matches('>').trim_start();
        if !(first.starts_with(['-', '*', '+']) || first.starts_with(|c: char| c.is_ascii_digit()))
        {
            continue;
        }
        let Some(t) = fields::parse_line(line) else {
            continue;
        };
        let n = seen.entry(t.description.clone()).or_insert(0);
        let occurrence = *n;
        *n += 1;
        // A hidden choice still occupies its original occurrence in saved ids.
        if t.description.is_empty() || choices.contains(&i) {
            continue;
        }
        let task = TaskItem {
            id: task_id(path, "markdown", &t.description, occurrence),
            path: path.to_owned(),
            source: "markdown".to_owned(),
            line: i as u32,
            page_id: None,
            done: t.done(),
            due: t.value(FieldKey::Due),
            scheduled: t.value(FieldKey::Scheduled),
            start: t.value(FieldKey::Start),
            done_date: t.value(FieldKey::Done),
            recurrence: t.value(FieldKey::Recurrence),
            reminder: t.value(FieldKey::Reminder),
            priority: t.priority(),
            tags: t.tags.clone(),
            projects: Vec::new(),
            contexts: Vec::new(),
            text: t.description,
            object_id: None,
            steps_done: 0,
            steps_total: 0,
        };
        if let Some(&(_, index)) = parents.last() {
            let parent = &mut out[index];
            parent.steps_total += 1;
            parent.steps_done += u32::from(task.done);
            child(parent, &task);
        }
        parents.push((indent, out.len()));
        out.push(task);
    }
    out
}

/// The tasks of a todo.txt text (hidden `h:1` lines left out).
pub fn todo_tasks(path: &str, text: &str) -> Vec<TaskItem> {
    let mut out = Vec::new();
    let mut seen: HashMap<String, usize> = HashMap::new();
    for (i, r) in todotxt::lines(text).into_iter().enumerate() {
        let Some(t) = todotxt::parse(&text[r]) else {
            continue;
        };
        if t.key("h") == Some("1") {
            continue;
        }
        let description = t.description();
        let n = seen.entry(description.clone()).or_insert(0);
        let occurrence = *n;
        *n += 1;
        let reminder = t.key("rem").map(|r| r.replacen('T', " ", 1));
        out.push(TaskItem {
            id: task_id(path, "todotxt", &description, occurrence),
            path: path.to_owned(),
            source: "todotxt".to_owned(),
            line: i as u32,
            page_id: None,
            done: t.done,
            due: t.key("due").map(str::to_owned),
            scheduled: None,
            start: t.key("t").map(str::to_owned),
            done_date: t.completed.clone(),
            recurrence: t.key("rec").map(str::to_owned),
            reminder,
            priority: t.level(),
            tags: Vec::new(),
            projects: t.projects.clone(),
            contexts: t.contexts.clone(),
            text: description,
            object_id: None,
            steps_done: 0,
            steps_total: 0,
        });
    }
    out
}

/// Checkboxes of a notebook page file (`.inkj`), read only.
pub fn notebook_tasks(path: &str, page_id: &str, json: &[u8]) -> Vec<TaskItem> {
    notebook_page_tasks(path, page_id, json, None, None)
}

/// Checkboxes of a notebook page with their titles and dates: the title
/// is the text beside the box (a text box, or the page's recognized
/// handwriting `recognized`, the `<page>.text.json`), the date the box's
/// own due date or else `page_day` (the day of a planner day page) as the
/// scheduled date, so the box shows under that day on Today.
pub fn notebook_page_tasks(
    path: &str,
    page_id: &str,
    json: &[u8],
    page_day: Option<&str>,
    recognized: Option<&[u8]>,
) -> Vec<TaskItem> {
    let Ok(value) = serde_json::from_slice::<serde_json::Value>(json) else {
        return Vec::new();
    };
    let mut boxes = Vec::new();
    collect_checkboxes(&value, &mut boxes);
    let objects: Vec<_> = value
        .get("objects")
        .and_then(|o| o.as_array())
        .into_iter()
        .flatten()
        .filter_map(|o| o.as_object())
        .collect();
    let recognized = recognized.and_then(|bytes| serde_json::from_slice(bytes).ok());
    notebook_checkbox_tasks(
        path,
        page_id,
        boxes,
        &objects,
        page_day,
        recognized.as_ref(),
    )
}

type PageObject = serde_json::Map<String, serde_json::Value>;

fn notebook_checkbox_tasks(
    path: &str,
    page_id: &str,
    boxes: Vec<&PageObject>,
    objects: &[&PageObject],
    page_day: Option<&str>,
    recognized: Option<&serde_json::Value>,
) -> Vec<TaskItem> {
    boxes
        .into_iter()
        .map(|b| {
            let id = b.get("id").and_then(|v| v.as_str()).unwrap_or_default();
            let field = |k: &str| {
                b.get("task")
                    .and_then(|t| t.get(k))
                    .and_then(|v| v.as_str())
                    .filter(|v| !v.is_empty())
                    .map(str::to_owned)
            };
            let due = field("due");
            let priority = b
                .get("task")
                .and_then(|t| t.get("priority"))
                .and_then(|v| v.as_u64())
                .map_or(0, |p| p.min(5) as u8);
            let text = notebook::label_of(b, objects, recognized);
            TaskItem {
                id: task_id(path, "notebook", &format!("{page_id}/{id}"), 0),
                path: path.to_owned(),
                source: "notebook".to_owned(),
                line: 0,
                page_id: Some(page_id.to_owned()),
                text,
                done: b.get("checked").and_then(|v| v.as_bool()).unwrap_or(false),
                scheduled: field("scheduled")
                    .or_else(|| due.is_none().then(|| page_day.map(str::to_owned)).flatten()),
                start: field("start"),
                recurrence: field("recurrence"),
                reminder: field("reminder"),
                priority,
                due,
                object_id: (!id.is_empty()).then(|| id.to_owned()),
                ..TaskItem::default()
            }
        })
        .collect()
}

fn collect_checkboxes<'a>(v: &'a serde_json::Value, out: &mut Vec<&'a PageObject>) {
    match v {
        serde_json::Value::Object(map) => {
            if map.get("type").and_then(|t| t.as_str()) == Some("checkbox") {
                out.push(map);
                return;
            }
            for child in map.values() {
                collect_checkboxes(child, out);
            }
        }
        serde_json::Value::Array(items) => {
            for child in items {
                collect_checkboxes(child, out);
            }
        }
        _ => {}
    }
}

/// True for todo.txt files: `todo.txt` and `*.todo.txt`, any case.
pub fn is_todo_file(name: &str) -> bool {
    let n = name.to_lowercase();
    n == "todo.txt" || n.ends_with(".todo.txt")
}

/// True for calendar.txt files: `calendar.txt` and `*.calendar.txt`.
pub fn is_calendar_file(name: &str) -> bool {
    let n = name.to_lowercase();
    n == "calendar.txt" || n.ends_with(".calendar.txt")
}

#[derive(PartialEq, Eq)]
struct TaskStamp {
    modified: i64,
    size: u64,
    template: bool,
}

type FileTasks = (TaskStamp, Arc<Vec<TaskItem>>);

/// A folder setting can change a note's role without changing the file.
fn cache() -> &'static Mutex<HashMap<(String, String), FileTasks>> {
    static CACHE: OnceLock<Mutex<HashMap<(String, String), FileTasks>>> = OnceLock::new();
    CACHE.get_or_init(Mutex::default)
}

fn today_local() -> NaiveDate {
    local_time(0).date_naive()
}

fn ymd(d: NaiveDate) -> String {
    d.format("%Y-%m-%d").to_string()
}

fn matches(t: &TaskItem, f: &TaskFilter) -> bool {
    if !f.include_done && t.done {
        return false;
    }
    if !f.folders.is_empty()
        && !f
            .folders
            .iter()
            .any(|p| paths::is_within(&t.path, p.trim_matches('/')))
    {
        return false;
    }
    let has = |list: &[String], want: &[String]| {
        want.is_empty()
            || want.iter().any(|w| {
                let w = w.trim_start_matches(['#', '+', '@']).to_lowercase();
                list.iter().any(|x| {
                    let x = x.to_lowercase();
                    x == w || x.starts_with(&format!("{w}/"))
                })
            })
    };
    if !has(&t.tags, &f.tags) || !has(&t.projects, &f.projects) || !has(&t.contexts, &f.contexts) {
        return false;
    }
    if !f.priorities.is_empty() && !f.priorities.contains(&t.priority) {
        return false;
    }
    if !f.query.trim().is_empty() {
        let text = t.text.to_lowercase();
        if !f
            .query
            .split_whitespace()
            .all(|w| text.contains(&w.to_lowercase()))
        {
            return false;
        }
    }
    true
}

fn check_task_source_siblings(
    path: &Path,
    cloud_folder: bool,
    unread: UnreadReason,
    missing: bool,
) -> std::result::Result<(), UnreadReason> {
    let parent = path.parent().ok_or(unread)?;
    let name = path
        .file_name()
        .and_then(|name| name.to_str())
        .ok_or(unread)?;
    let name = crate::text::nfc(name);
    let (stem, extension) = name.rsplit_once('.').unwrap_or((&name, ""));
    let mut offloaded = false;
    for entry in std::fs::read_dir(parent).map_err(|_| unread)? {
        let entry = entry.map_err(|_| unread)?;
        let sibling = entry.file_name();
        let Some(sibling) = sibling.to_str() else {
            continue;
        };
        if let Some(plain) = crate::vault::plain_name_of_sealed(sibling, cloud_folder) {
            let plain = crate::text::nfc(plain);
            let (plain_stem, plain_extension) = plain.rsplit_once('.').unwrap_or((&plain, ""));
            if plain_stem == stem
                && plain_extension.eq_ignore_ascii_case(extension)
                && entry.file_type().map_err(|_| unread)?.is_file()
            {
                return Err(UnreadReason::Protected);
            }
        } else if missing
            && cloud_folder
            && crate::cloudfolder::placeholder_target(sibling)
                .is_some_and(|target| crate::text::nfc(target) == name)
            && entry.file_type().map_err(|_| unread)?.is_file()
        {
            offloaded = true;
        }
    }
    if offloaded { Err(unread) } else { Ok(()) }
}

fn read_task_source(
    path: &Path,
    cloud_folder: bool,
    unread: UnreadReason,
    read: impl FnOnce() -> io::Result<Vec<u8>>,
) -> std::result::Result<Vec<u8>, UnreadReason> {
    read_task_source_if_present(path, cloud_folder, unread, read)?.ok_or(unread)
}

fn read_task_source_if_present(
    path: &Path,
    cloud_folder: bool,
    unread: UnreadReason,
    read: impl FnOnce() -> io::Result<Vec<u8>>,
) -> std::result::Result<Option<Vec<u8>>, UnreadReason> {
    check_task_source_siblings(path, cloud_folder, unread, false)?;
    let bytes = read();
    let missing = matches!(&bytes, Err(error) if error.kind() == ErrorKind::NotFound);
    // Another device or process can publish the replacement while the plain file is open.
    check_task_source_siblings(path, cloud_folder, unread, missing)?;
    if missing {
        return Ok(None);
    }
    let bytes = bytes.map_err(|_| unread)?;
    if crate::vault::has_age_header(&bytes) {
        return Err(UnreadReason::Protected);
    }
    if crate::vault::has_age_framing(&bytes) {
        return Err(unread);
    }
    Ok(Some(bytes))
}

fn read_notebook_page(
    path: &Path,
    cloud_folder: bool,
    sealed_during_walk: bool,
) -> std::result::Result<Vec<u8>, UnreadReason> {
    if sealed_during_walk {
        return Err(UnreadReason::Protected);
    }
    read_task_source(path, cloud_folder, UnreadReason::Partial, || {
        std::fs::read(path)
    })
}

#[derive(Default)]
struct NotebookSources {
    pages: Vec<(String, PathBuf)>,
    sealed_pages: HashSet<String>,
    offloaded_pages: HashSet<String>,
    unread: Option<UnreadReason>,
}

type NotebookEntry = (std::ffi::OsString, PathBuf, std::fs::FileType);

fn notebook_sources(
    entries: io::Result<impl Iterator<Item = io::Result<NotebookEntry>>>,
    cloud_folder: bool,
) -> NotebookSources {
    let mut sources = NotebookSources::default();
    let Ok(entries) = entries else {
        sources.unread = Some(UnreadReason::Unreadable);
        return sources;
    };
    for entry in entries {
        let Ok((name, path, kind)) = entry else {
            sources.unread = worse(sources.unread, UnreadReason::Partial);
            continue;
        };
        let Some(name) = name.to_str() else {
            sources.unread = worse(sources.unread, UnreadReason::Partial);
            continue;
        };
        if let Some(plain) = crate::vault::plain_name_of_sealed(name, cloud_folder) {
            if !kind.is_file() {
                continue;
            }
            if let Some((page, extension)) = plain.rsplit_once('.')
                && extension.eq_ignore_ascii_case("inkj")
            {
                sources.sealed_pages.insert(page.to_owned());
            } else {
                sources.unread = worse(sources.unread, UnreadReason::Protected);
            }
        } else if let Some(page) = name.strip_suffix(".inkj") {
            sources.pages.push((page.to_owned(), path));
        } else if cloud_folder
            && kind.is_file()
            && let Some(page) = crate::cloudfolder::placeholder_target(name)
                .and_then(|target| target.strip_suffix(".inkj"))
        {
            sources.offloaded_pages.insert(page.to_owned());
        }
    }
    sources
}

impl Library {
    /// Tasks of one file (cached while the file stays the same).
    fn file_tasks(&self, rel: &str, kind: ItemKind) -> Arc<Vec<TaskItem>> {
        self.file_tasks_with(rel, kind, || {})
    }

    fn file_tasks_with(
        &self,
        rel: &str,
        kind: ItemKind,
        before_read: impl FnOnce(),
    ) -> Arc<Vec<TaskItem>> {
        let _guard = self.lock_tree();
        before_read();
        self.file_tasks_checked(rel, kind, true, &self.template_settings().folder)
            .0
    }

    /// Tasks of one file, and why they may be incomplete (R-14). Only a complete read is cached: a read error is
    /// never kept as "no tasks". Encrypted notes and notebooks aren't read here.
    fn file_tasks_checked(
        &self,
        rel: &str,
        kind: ItemKind,
        use_cache: bool,
        template_folder: &str,
    ) -> (Arc<Vec<TaskItem>>, Option<UnreadReason>) {
        let name = paths::name(rel);
        // The walk has already resolved any stand-in to its logical path.
        let protected = crate::vault::plain_name_of_sealed(name, false).is_some();
        let task_source = matches!(kind, ItemKind::Note | ItemKind::Notebook)
            || (kind == ItemKind::Text && is_todo_file(name));
        if !protected && !task_source {
            return (Arc::new(Vec::new()), None);
        }
        let abs = paths::fs_path(self.root(), rel);
        let key = (self.id().to_owned(), rel.to_owned());
        let evict = || {
            cache()
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .remove(&key);
        };
        let unread_file = |reason| {
            evict();
            (Arc::new(Vec::new()), Some(reason))
        };
        let cloud_folder = self.is_cloud_folder();
        if protected {
            return unread_file(UnreadReason::Protected);
        }
        let Ok(meta) = std::fs::metadata(&abs) else {
            return unread_file(UnreadReason::Unreadable);
        };
        let stamp = TaskStamp {
            modified: crate::util::mtime_ms(&meta),
            size: meta.len(),
            // With the library root as the templates folder every note would count as a template and the
            // task list would be empty, so the root hides nothing.
            template: kind == ItemKind::Note
                && !template_folder.is_empty()
                && paths::is_within(rel, template_folder),
        };
        if use_cache
            && matches!(kind, ItemKind::Note | ItemKind::Text)
            && let Err(reason) =
                check_task_source_siblings(&abs, cloud_folder, UnreadReason::Unreadable, false)
        {
            return unread_file(reason);
        }
        if use_cache
            && kind != ItemKind::Notebook
            && let Some((cached, tasks)) =
                cache().lock().unwrap_or_else(|e| e.into_inner()).get(&key)
            && *cached == stamp
        {
            return (Arc::clone(tasks), None);
        }
        let mut unread: Option<UnreadReason> = None;
        let tasks = match kind {
            ItemKind::Note | ItemKind::Text => {
                let source = read_task_source(&abs, cloud_folder, UnreadReason::Unreadable, || {
                    std::fs::read(&abs)
                })
                .and_then(|bytes| {
                    String::from_utf8(bytes)
                        .ok()
                        .filter(|text| kind == ItemKind::Note || !text.contains('\0'))
                        .ok_or(UnreadReason::Unreadable)
                });
                match source {
                    // Templates still go through the protection and readability checks.
                    Ok(_) if stamp.template => Vec::new(),
                    Ok(text) if kind == ItemKind::Note => markdown_tasks(rel, &text),
                    Ok(text) => todo_tasks(rel, &text),
                    Err(reason) => {
                        unread = Some(reason);
                        Vec::new()
                    }
                }
            }
            ItemKind::Notebook => {
                let mut out = Vec::new();
                let entries = std::fs::read_dir(&abs).map(|entries| {
                    entries.map(|entry| {
                        let entry = entry?;
                        Ok((entry.file_name(), entry.path(), entry.file_type()?))
                    })
                });
                let NotebookSources {
                    pages: entries,
                    sealed_pages,
                    offloaded_pages,
                    unread: source_unread,
                } = notebook_sources(entries, cloud_folder);
                unread = source_unread;
                let book_path = abs.join(crate::doc::notebook::BOOK_FILE);
                let book =
                    read_task_source(&book_path, cloud_folder, UnreadReason::Partial, || {
                        std::fs::read(&book_path)
                    })
                    .and_then(|bytes| {
                        crate::book::BookFile::parse(&bytes, &book_path)
                            .map_err(|_| UnreadReason::Partial)
                    });
                let book = match book {
                    Ok(book) => book,
                    Err(reason) => {
                        if !sealed_pages.is_empty() {
                            unread = worse(unread, UnreadReason::Protected);
                        }
                        unread = worse(unread, reason);
                        evict();
                        return (Arc::new(out), unread);
                    }
                };
                let pages: HashMap<_, _> = book
                    .pages
                    .into_iter()
                    .map(|page| (page.id.to_string(), page))
                    .collect();
                if sealed_pages.iter().any(|page| {
                    !pages
                        .get(page)
                        .is_some_and(|entry| entry.deleted_at.is_some())
                }) {
                    unread = worse(unread, UnreadReason::Protected);
                }
                if offloaded_pages.iter().any(|page| !pages.contains_key(page)) {
                    unread = worse(unread, UnreadReason::Partial);
                }
                let mut present_pages = HashSet::new();
                for (page, path) in &entries {
                    let Some(page_entry) = pages.get(page) else {
                        unread = worse(unread, UnreadReason::Partial);
                        continue;
                    };
                    if page_entry.deleted_at.is_some() {
                        continue;
                    }
                    present_pages.insert(page.as_str());
                    let bytes =
                        match read_notebook_page(path, cloud_folder, sealed_pages.contains(page)) {
                            Ok(bytes) => bytes,
                            Err(reason) => {
                                unread = worse(unread, reason);
                                continue;
                            }
                        };
                    let Ok(objects) = InkjFile::read_objects(&bytes, path, page) else {
                        unread = worse(unread, UnreadReason::Partial);
                        continue;
                    };
                    let boxes: Vec<_> = objects
                        .iter()
                        .filter(|o| o.get("type").and_then(|v| v.as_str()) == Some("checkbox"))
                        .collect();
                    if !boxes.is_empty() {
                        let suffix = crate::recognize::files::TEXT_SUFFIX;
                        let path = abs.join(format!("{page}{suffix}"));
                        let recognized = read_task_source_if_present(
                            &path,
                            cloud_folder,
                            UnreadReason::Partial,
                            || std::fs::read(&path),
                        )
                        .and_then(|bytes| {
                            bytes
                                .map(|bytes| serde_json::from_slice(&bytes))
                                .transpose()
                                .map_err(|_| UnreadReason::Partial)
                        });
                        let recognized = match recognized {
                            Ok(recognized) => recognized,
                            Err(reason) => {
                                unread = worse(unread, reason);
                                None
                            }
                        };
                        out.extend(notebook_checkbox_tasks(
                            rel,
                            page,
                            boxes,
                            &objects.iter().collect::<Vec<_>>(),
                            notebook::page_day(page_entry),
                            recognized.as_ref(),
                        ));
                    }
                }
                if pages.iter().any(|(page, entry)| {
                    entry.deleted_at.is_none() && !present_pages.contains(page.as_str())
                }) {
                    unread = worse(unread, UnreadReason::Partial);
                }
                out
            }
            _ => Vec::new(),
        };
        let tasks = Arc::new(tasks);
        if unread.is_none() {
            cache()
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .insert(key, (stamp, Arc::clone(&tasks)));
        } else {
            evict();
        }
        (tasks, unread)
    }

    /// Every task that passes `filter`, by due date (none last), then
    /// priority, then path and line. Notes and folders that couldn't be
    /// read are left out without a word: use [`Self::tasks_checked`] to
    /// know which (R-14).
    pub fn tasks(&self, filter: &TaskFilter) -> Result<Vec<TaskItem>> {
        self.tasks_checked(filter).map(|l| l.tasks)
    }

    /// Like [`Self::tasks`], with what couldn't be read (R-14).
    pub fn tasks_checked(&self, filter: &TaskFilter) -> Result<TaskList> {
        self.scan_tasks(filter, true)
    }

    fn scan_tasks(&self, filter: &TaskFilter, use_cache: bool) -> Result<TaskList> {
        self.scan_tasks_with(filter, use_cache, || {})
    }

    fn scan_tasks_with(
        &self,
        filter: &TaskFilter,
        use_cache: bool,
        before_walk: impl FnOnce(),
    ) -> Result<TaskList> {
        let roots: Vec<String> = if filter.folders.is_empty() {
            vec![String::new()]
        } else {
            filter
                .folders
                .iter()
                .map(|f| paths::normalize(f))
                .collect::<Result<_>>()?
        };
        // Encryption changes the visible names and their protection together under the tree lock.
        let guard = self.lock_tree();
        before_walk();
        let template_folder = self.template_settings().folder;
        let mut out = Vec::new();
        let mut unread = Vec::new();
        let mut seen = std::collections::HashSet::new();
        for root in roots {
            let (scanned, folders) = self.walk_checked(&root)?;
            unread.extend(folders.into_iter().map(|path| Unread {
                path,
                reason: UnreadReason::Folder,
            }));
            for s in scanned {
                if !seen.insert(s.path.clone()) {
                    continue;
                }
                let (tasks, why) =
                    self.file_tasks_checked(&s.path, s.kind, use_cache, &template_folder);
                if let Some(reason) = why {
                    unread.push(Unread {
                        path: s.path.clone(),
                        reason,
                    });
                }
                out.extend(tasks.iter().filter(|t| matches(t, filter)).cloned());
            }
        }
        drop(guard);
        out.sort_by(|a, b| {
            let due = |t: &TaskItem| t.due.clone().unwrap_or_else(|| "9999".to_owned());
            due(a)
                .cmp(&due(b))
                .then_with(|| {
                    let p = |t: &TaskItem| if t.priority == 0 { 3 } else { t.priority };
                    p(a).cmp(&p(b))
                })
                .then_with(|| a.path.cmp(&b.path))
                .then_with(|| a.line.cmp(&b.line))
        });
        Ok(TaskList { tasks: out, unread })
    }

    fn find_task(&self, id: &str) -> Result<TaskItem> {
        // Recently listed files first.
        let known: Vec<String> = cache()
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .iter()
            .filter(|((lib, _), (_, tasks))| lib == self.id() && tasks.iter().any(|t| t.id == id))
            .map(|((_, p), _)| p.clone())
            .collect();
        for p in known {
            if let Ok(item) = self.item(&p) {
                let tasks = self.file_tasks(&p, item.kind);
                if let Some(t) = tasks.iter().find(|t| t.id == id) {
                    return Ok(t.clone());
                }
            }
        }
        let all = self.tasks(&TaskFilter {
            include_done: true,
            ..TaskFilter::default()
        })?;
        all.into_iter()
            .find(|t| t.id == id)
            .ok_or_else(|| Error::NotFound(format!("task {id}")))
    }

    /// Makes sure `rel` is a text document item (a `.txt` or `.base` file
    /// recorded before M6 is converted), creating an empty file when
    /// `create` is set and there is none.
    pub(crate) fn ensure_text_item(&self, rel: &str, create: bool) -> Result<()> {
        let guard = self.lock_tree();
        let abs = paths::fs_path(self.root(), rel);
        // Only a path that's really not there is made (#1039): one whose metadata can't be read, a folder, a link or a
        // provider's stand-in is never written over.
        let missing = match std::fs::symlink_metadata(&abs) {
            Ok(meta) if meta.is_file() => false,
            Ok(_) => return Err(Error::InvalidArgument(format!("not a file: {rel}"))),
            Err(e) if e.kind() == ErrorKind::NotFound => true,
            Err(e) => return Err(e).at(&abs),
        };
        if missing {
            if !create {
                return Err(Error::NotFound(format!("file {rel}")));
            }
            let stand_in =
                abs.with_file_name(crate::cloudfolder::placeholder_name(paths::name(rel)));
            match std::fs::symlink_metadata(&stand_in) {
                Ok(_) => {
                    return Err(Error::InvalidArgument(format!(
                        "{rel} isn't on this device yet"
                    )));
                }
                Err(e) if e.kind() == ErrorKind::NotFound => {}
                Err(e) => return Err(e).at(&stand_in),
            }
            let parent = paths::parent(rel);
            if !parent.is_empty() && self.id_locked(parent).is_none() {
                return Err(Error::NotFound(format!("folder {parent}")));
            }
            // Made only when nothing is there, also if something came since the check above.
            std::fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(&abs)
                .at(&abs)?;
            // A file in a sealed notebook is written sealed; a plain empty file is left as it is.
            crate::util::write_atomic(&abs, b"")?;
            let kind = if crate::tree::is_text_name(paths::name(rel)) {
                ItemKind::Text
            } else {
                ItemKind::Note
            };
            let id = self.register_new(rel, kind, None)?;
            self.adopt_note_file(&id, rel, true)?;
            drop(guard);
            self.notify(ChangeKind::Tree, None);
            return Ok(());
        }
        let id = self
            .id_locked(rel)
            .ok_or_else(|| Error::NotFound(format!("file {rel}")))?;
        if !rel.ends_with(".md")
            && self
                .tree()
                .entry(&id)
                .is_some_and(|e| e.kind == ItemKind::File)
        {
            self.convert_to_text(&id, rel)?;
        }
        Ok(())
    }

    /// Changes a note's or text file's text through its document, so that
    /// the edit syncs and merges like typing. `f` returns the new text, or
    /// `None` to change nothing. Returns whether the text changed.
    pub(crate) fn edit_text(
        &self,
        rel: &str,
        f: impl FnOnce(&str) -> Option<String>,
    ) -> Result<bool> {
        let rel = paths::normalize(rel)?;
        self.ensure_text_item(&rel, false)?;
        let id = self
            .item_id(&rel)
            .ok_or_else(|| Error::NotFound(format!("file {rel}")))?;
        let fresh = Note::open(
            Arc::clone(self.log()),
            note_doc_id(&id),
            rel.clone(),
            paths::fs_path(self.root(), &rel),
            self.save_hook(),
        )?;
        let old = fresh.text();
        let Some(new) = f(&old) else {
            return Ok(false);
        };
        if new == old {
            return Ok(false);
        }
        let edits = crate::merge::diff(&old, &new);
        let before = fresh.state_vector();
        fresh.apply_edits(edits, origin::IMPORT)?;
        let update = fresh.encode_since(&before)?;
        fresh.save()?;
        if let Some(open) = self.open_note_if_live(&rel) {
            open.queue_remote(update);
        }
        self.notify(ChangeKind::Document, Some(rel));
        Ok(true)
    }

    /// The current text of a note or text file (the open copy when there
    /// is one).
    pub(crate) fn current_text(&self, rel: &str) -> Result<String> {
        self.read_text(rel)
    }

    /// Marks a task done or not done. Completing a recurring task makes the
    /// next one (above it in a note, at the end of todo.txt), which is
    /// returned. Notebook checkboxes are read only here.
    pub fn set_task_done(&self, id: &str, done: bool) -> Result<Option<TaskItem>> {
        let task = self.find_task(id)?;
        let today = ymd(today_local());
        let mut next_text: Option<String> = None;
        match task.source.as_str() {
            "markdown" => {
                let line_no = task.line as usize;
                self.edit_text(&task.path, |text| {
                    let mut lines: Vec<String> = text.split('\n').map(str::to_owned).collect();
                    let line = lines.get(line_no)?.clone();
                    let (body, _) = fields::split_eol(&line);
                    let t = fields::parse_line(body)?;
                    if t.done() == done {
                        return None;
                    }
                    let cr = if line.ends_with('\r') { "\r" } else { "" };
                    let body = line.trim_end_matches('\r');
                    if done {
                        let mut new = fields::set_status(body, 'x');
                        new = fields::set_fields(
                            &new,
                            &[(FieldKey::Done, Some(today.clone()))],
                            false,
                        );
                        let next = t
                            .value(FieldKey::Recurrence)
                            .and_then(|r| next_instance(body, &t, &r, today_local()));
                        lines[line_no] = format!("{new}{cr}");
                        if let Some(n) = next {
                            next_text = Some(n.clone());
                            lines.insert(line_no, format!("{n}{cr}"));
                        }
                    } else {
                        let mut new = fields::set_status(body, ' ');
                        new = fields::set_fields(&new, &[(FieldKey::Done, None)], false);
                        lines[line_no] = format!("{new}{cr}");
                    }
                    Some(lines.join("\n"))
                })?;
                Ok(next_text.and_then(|n| {
                    let t = fields::parse_line(&n)?;
                    let tasks = self.file_tasks(&task.path, ItemKind::Note);
                    tasks
                        .iter()
                        .find(|x| x.line == task.line && x.text == t.description && !x.done)
                        .cloned()
                }))
            }
            "todotxt" => {
                let line_no = task.line as usize;
                let mut appended = false;
                self.edit_text(&task.path, |text| {
                    if done {
                        let out = todotxt::complete_in(text, line_no, &today)?;
                        let count = |s: &str| {
                            todotxt::lines(s)
                                .into_iter()
                                .filter(|r| !s[r.clone()].trim().is_empty())
                                .count()
                        };
                        appended = count(&out) > count(text);
                        Some(out)
                    } else {
                        let ranges = todotxt::lines(text);
                        let r = ranges.get(line_no)?.clone();
                        let bom = if r.start == 0 && text.starts_with('\u{FEFF}') {
                            3
                        } else {
                            0
                        };
                        let line = &text[r.start + bom..r.end];
                        let new = todotxt::uncomplete(line);
                        let mut out = text.to_owned();
                        out.replace_range(r.start + bom..r.end, &new);
                        Some(out)
                    }
                })?;
                if !appended {
                    return Ok(None);
                }
                let text = self.current_text(&task.path)?;
                let tasks = todo_tasks(&task.path, &text);
                Ok(tasks.into_iter().rfind(|t| !t.done))
            }
            _ => Err(Error::InvalidArgument(
                "notebook checkboxes are changed on their page".into(),
            )),
        }
    }

    /// Sets a task's dates, recurrence, reminder and priority.
    pub fn set_task_fields(&self, id: &str, f: &TaskFields) -> Result<()> {
        let task = self.find_task(id)?;
        let line_no = task.line as usize;
        let dataview = setting_str(self, "tasks.format").as_deref() == Some("dataview");
        match task.source.as_str() {
            "markdown" => {
                self.edit_text(&task.path, |text| {
                    let mut lines: Vec<String> = text.split('\n').map(str::to_owned).collect();
                    let line = lines.get(line_no)?.clone();
                    let cr = if line.ends_with('\r') { "\r" } else { "" };
                    let body = line.trim_end_matches('\r');
                    let changes = [
                        (FieldKey::Due, clean(&f.due)),
                        (FieldKey::Scheduled, clean(&f.scheduled)),
                        (FieldKey::Start, clean(&f.start)),
                        (FieldKey::Recurrence, clean(&f.recurrence)),
                        (FieldKey::Reminder, clean(&f.reminder)),
                        (
                            FieldKey::Priority,
                            fields::priority_emoji(f.priority).map(str::to_owned),
                        ),
                    ];
                    lines[line_no] =
                        format!("{}{cr}", fields::set_fields(body, &changes, dataview));
                    Some(lines.join("\n"))
                })?;
            }
            "todotxt" => {
                self.edit_text(&task.path, |text| {
                    let ranges = todotxt::lines(text);
                    let r = ranges.get(line_no)?.clone();
                    let bom = if r.start == 0 && text.starts_with('\u{FEFF}') {
                        3
                    } else {
                        0
                    };
                    let line = &text[r.start + bom..r.end];
                    let new = todo_set_fields(line, f);
                    let mut out = text.to_owned();
                    out.replace_range(r.start + bom..r.end, &new);
                    Some(out)
                })?;
            }
            "notebook" => self.set_checkbox_fields(&task, f)?,
            _ => {
                return Err(Error::InvalidArgument(format!(
                    "unknown task source {}",
                    task.source
                )));
            }
        }
        Ok(())
    }

    /// Writes the fields of a notebook checkbox into its `task` map on the
    /// page, where every device reads them (dates, reminder, repeat and
    /// priority, as for a Markdown task).
    fn set_checkbox_fields(&self, task: &TaskItem, f: &TaskFields) -> Result<()> {
        let (Some(page), Some(object)) = (task.page_id.as_deref(), task.object_id.as_deref())
        else {
            return Err(Error::NotFound(format!("checkbox of task {}", task.id)));
        };
        let item = self.item(&task.path)?;
        let id = item
            .notebook_id
            .as_deref()
            .and_then(|n| crate::NotebookId::parse(n).ok())
            .ok_or_else(|| Error::NotFound(format!("notebook {}", task.path)))?;
        let page = crate::PageId::parse(page)
            .map_err(|e| Error::InvalidArgument(format!("page {page}: {e}")))?;
        let book = self.open_notebook(&id)?;
        let mut map = serde_json::Map::new();
        for (k, v) in [
            ("due", clean(&f.due)),
            ("scheduled", clean(&f.scheduled)),
            ("start", clean(&f.start)),
            ("recurrence", clean(&f.recurrence)),
            ("reminder", clean(&f.reminder)),
        ] {
            // A merge patch: null takes a cleared field off.
            map.insert(
                k.to_owned(),
                v.map_or(serde_json::Value::Null, serde_json::Value::String),
            );
        }
        map.insert(
            "priority".to_owned(),
            if f.priority > 0 {
                f.priority.min(5).into()
            } else {
                serde_json::Value::Null
            },
        );
        let patch = serde_json::json!({ "task": serde_json::Value::Object(map) });
        {
            let editor = book.open_editor(&page)?;
            let mut ed = editor.lock().unwrap_or_else(|e| e.into_inner());
            ed.update_object(object, &patch.to_string())?;
            ed.save()?;
        }
        book.save()?;
        Ok(())
    }

    /// "Later": writes a new reminder time into the task's file.
    pub fn snooze_task(&self, id: &str, until_ms: i64) -> Result<()> {
        let task = self.find_task(id)?;
        let at = local_time(until_ms);
        let mut value = at.format("%Y-%m-%d %H:%M").to_string();
        // Keep an explicit zone the reminder had.
        if let Some(zone) = task
            .reminder
            .as_deref()
            .and_then(|r| r.split_whitespace().nth(2))
            .and_then(|z| z.parse::<chrono_tz::Tz>().ok())
        {
            let t = chrono::TimeZone::timestamp_millis_opt(&zone, until_ms).single();
            if let Some(t) = t {
                value = format!("{} {}", t.format("%Y-%m-%d %H:%M"), zone.name());
            }
        }
        let fields = TaskFields {
            due: task.due.clone(),
            scheduled: task.scheduled.clone(),
            start: task.start.clone(),
            recurrence: task.recurrence.clone(),
            reminder: Some(value),
            priority: task.priority,
        };
        self.set_task_fields(id, &fields)
    }

    /// Adds a line to a todo.txt file (made when missing), with a creation
    /// date unless `todo.creationDate` is false.
    pub fn todo_add(&self, path: &str, text: &str) -> Result<()> {
        let rel = paths::normalize(path)?;
        self.ensure_text_item(&rel, true)?;
        let today = ymd(today_local());
        let with_date = setting_bool(self, "todo.creationDate", true);
        let line = todotxt::new_line(text, &today, with_date);
        self.edit_text(&rel, |t| Some(todotxt::append_line(t, &line)))?;
        Ok(())
    }

    /// Completes line `line` (from 0) of a todo.txt file.
    pub fn todo_complete(&self, path: &str, line: u32) -> Result<()> {
        let rel = paths::normalize(path)?;
        let today = ymd(today_local());
        self.edit_text(&rel, |t| todotxt::complete_in(t, line as usize, &today))?;
        Ok(())
    }

    /// Moves completed tasks to `done_path` (`done.txt` next to it when
    /// empty). Returns how many moved.
    pub fn todo_archive(&self, path: &str, done_path: &str) -> Result<u32> {
        let rel = paths::normalize(path)?;
        let done_rel = if done_path.trim().is_empty() {
            paths::join(paths::parent(&rel), "done.txt")
        } else {
            paths::normalize(done_path)?
        };
        let todo = self.current_text(&rel)?;
        self.ensure_text_item(&done_rel, true)?;
        let done = self.current_text(&done_rel)?;
        let (kept, moved, n) = todotxt::archive(&todo, &done);
        if n == 0 {
            return Ok(0);
        }
        // The done file first: a crash in between leaves a copy, not a loss.
        self.edit_text(&done_rel, |_| Some(moved))?;
        self.edit_text(&rel, |_| Some(kept))?;
        Ok(n)
    }

    /// The days from `from` to `to` (`YYYY-MM-DD`) of a calendar.txt file.
    pub fn calendar_days(&self, path: &str, from: &str, to: &str) -> Result<Vec<CalendarDay>> {
        let rel = paths::normalize(path)?;
        let text = self.current_text(&rel).unwrap_or_default();
        let (from, to) = (date_arg(from)?, date_arg(to)?);
        if (to - from).num_days() > 3700 {
            return Err(Error::InvalidArgument("at most ten years at a time".into()));
        }
        Ok(calendar::days(
            &text,
            from,
            to,
            setting_bool(self, "calendar.hijri", false),
        ))
    }

    /// Adds an item to a day of a calendar.txt file (made when missing).
    pub fn calendar_add(&self, path: &str, date: &str, text: &str) -> Result<()> {
        let rel = paths::normalize(path)?;
        self.ensure_text_item(&rel, true)?;
        let date = date_arg(date)?;
        self.edit_text(&rel, |t| Some(calendar::add(t, date, text)))?;
        Ok(())
    }

    /// Adds a line for every day of `year` (made when missing).
    pub fn calendar_generate_year(&self, path: &str, year: i32) -> Result<()> {
        let rel = paths::normalize(path)?;
        self.ensure_text_item(&rel, true)?;
        self.edit_text(&rel, |t| Some(calendar::generate_year(t, year)))?;
        Ok(())
    }

    /// Sorts a calendar.txt file by date and joins days that have two lines.
    pub fn calendar_sort_merge(&self, path: &str) -> Result<()> {
        let rel = paths::normalize(path)?;
        self.edit_text(&rel, |t| Some(calendar::sort_merge(t)))?;
        Ok(())
    }

    /// calendar.txt items and dated open tasks from `from` to `to`, by date
    /// and time.
    pub fn agenda(&self, from: &str, to: &str) -> Result<Vec<AgendaItem>> {
        let (from_d, to_d) = (date_arg(from)?, date_arg(to)?);
        let (from_s, to_s) = (ymd(from_d), ymd(to_d));
        let mut out = Vec::new();
        for s in self.walk("")? {
            if s.kind == ItemKind::Text && is_calendar_file(paths::name(&s.path)) {
                let text = self.current_text(&s.path).unwrap_or_default();
                for day in calendar::days(&text, from_d, to_d, false) {
                    for item in day.items {
                        out.push(AgendaItem {
                            date: day.date.clone(),
                            start: item.start,
                            end: item.end,
                            title: item.text,
                            source: "calendar".to_owned(),
                            path: s.path.clone(),
                            line: day.line,
                        });
                    }
                }
            }
        }
        for t in self.tasks(&TaskFilter::default())? {
            let Some(date) = t.due.clone().or_else(|| t.scheduled.clone()) else {
                continue;
            };
            if date < from_s || date > to_s {
                continue;
            }
            let start = t
                .reminder
                .as_deref()
                .filter(|r| r.starts_with(&date))
                .and_then(|r| r.split_whitespace().nth(1))
                .map(str::to_owned);
            out.push(AgendaItem {
                date,
                start,
                end: None,
                title: t.text,
                source: t.source,
                path: t.path,
                line: t.line,
            });
        }
        out.sort_by(|a, b| {
            a.date
                .cmp(&b.date)
                .then_with(|| a.start.is_some().cmp(&b.start.is_some()).reverse())
                .then_with(|| a.start.cmp(&b.start))
        });
        Ok(out)
    }

    /// Creates a checklist note (`checklist: true` and one open item).
    pub fn new_checklist(&self, parent: &str, title: &str) -> Result<LibraryItem> {
        let item = self.create_note(parent, title)?;
        let title = title.trim();
        self.edit_text(&item.path, |_| {
            Some(format!("---\nchecklist: true\n---\n# {title}\n\n- [ ] \n"))
        })?;
        self.item(&item.path)
    }

    /// Ticks or unticks the item on line `line` of a checklist. A ticked
    /// item moves below the open items of its list; an unticked one moves
    /// back up, after the last open item.
    pub fn checklist_toggle(&self, path: &str, line: u32) -> Result<()> {
        let rel = paths::normalize(path)?;
        let today = ymd(today_local());
        let stamp = setting_bool(self, "tasks.doneDate", false);
        self.edit_text(&rel, |text| {
            checklist_toggle_text(text, line as usize, stamp.then_some(today.as_str()))
        })?;
        Ok(())
    }
}

fn clean(v: &Option<String>) -> Option<String> {
    v.as_ref()
        .map(|s| s.trim().to_owned())
        .filter(|s| !s.is_empty())
}

fn date_arg(s: &str) -> Result<NaiveDate> {
    if s.trim().is_empty() {
        return Ok(today_local());
    }
    NaiveDate::parse_from_str(s.trim(), "%Y-%m-%d")
        .map_err(|_| Error::InvalidArgument(format!("{s:?} is not a date (YYYY-MM-DD)")))
}

/// The next instance of a recurring Markdown task: dates moved by the
/// rule, open, without a done date; `None` for a rule Inkstead does not
/// understand.
pub fn next_instance(
    line: &str,
    t: &fields::MdTask,
    rule: &str,
    today: NaiveDate,
) -> Option<String> {
    let r = recurrence::parse(rule)?;
    let date = |k: FieldKey| {
        t.value(k)
            .and_then(|v| NaiveDate::parse_from_str(&v, "%Y-%m-%d").ok())
    };
    let reference = date(FieldKey::Due)
        .or_else(|| date(FieldKey::Scheduled))
        .or_else(|| date(FieldKey::Start));
    let mut changes: Vec<(FieldKey, Option<String>)> = vec![(FieldKey::Done, None)];
    match reference {
        Some(reference) => {
            let base = if r.when_done { today } else { reference };
            let next = r.next(base)?;
            let shift = next - reference;
            for k in [FieldKey::Due, FieldKey::Scheduled, FieldKey::Start] {
                if let Some(d) = date(k) {
                    changes.push((k, Some(ymd(d + shift))));
                }
            }
            if let Some(rem) = t.value(FieldKey::Reminder)
                && let Some(day) = rem.get(..10)
                && let Ok(d) = NaiveDate::parse_from_str(day, "%Y-%m-%d")
            {
                changes.push((
                    FieldKey::Reminder,
                    Some(format!("{}{}", ymd(d + shift), &rem[10..])),
                ));
            }
        }
        None => {
            changes.push((FieldKey::Due, Some(ymd(r.next(today)?))));
        }
    }
    if t.field(FieldKey::Created).is_some() {
        changes.push((FieldKey::Created, Some(ymd(today))));
    }
    let open = fields::set_status(line, ' ');
    Some(fields::set_fields(&open, &changes, false))
}

/// Sets todo.txt fields on a line: `due:`, `t:`, `rec:`, `rem:` and the
/// priority (1 → `(A)` ... 5 → `(E)`).
pub fn todo_set_fields(line: &str, f: &TaskFields) -> String {
    let Some(t) = todotxt::parse(line) else {
        return line.to_owned();
    };
    let mut words: Vec<String> = t
        .text
        .split(' ')
        .filter(|w| {
            !matches!(
                w.split_once(':').map(|(k, _)| k),
                Some("due" | "t" | "rec" | "rem")
            ) || !w.contains(':')
        })
        .map(str::to_owned)
        .collect();
    while words.last().is_some_and(|w| w.is_empty()) {
        words.pop();
    }
    if let Some(d) = clean(&f.due) {
        words.push(format!("due:{d}"));
    }
    if let Some(d) = clean(&f.start).or_else(|| clean(&f.scheduled)) {
        words.push(format!("t:{d}"));
    }
    if let Some(r) = clean(&f.recurrence) {
        words.push(format!("rec:{}", r.replace(' ', "")));
    }
    if let Some(r) = clean(&f.reminder) {
        let mut parts = r.split_whitespace();
        let day = parts.next().unwrap_or_default();
        let time = parts.next();
        words.push(match time {
            Some(t) => format!("rem:{day}T{t}"),
            None => format!("rem:{day}"),
        });
    }
    let mut out = String::new();
    if t.done {
        out.push_str("x ");
        if let Some(c) = &t.completed {
            out.push_str(c);
            out.push(' ');
        }
    } else if (1..=5).contains(&f.priority) {
        out.push_str(&format!("({}) ", (b'A' + f.priority - 1) as char));
    }
    if let Some(c) = &t.created {
        out.push_str(c);
        out.push(' ');
    }
    out.push_str(&words.join(" "));
    out
}

/// The checklist move: see [`Library::checklist_toggle`].
pub fn checklist_toggle_text(text: &str, line: usize, done_date: Option<&str>) -> Option<String> {
    let mut lines: Vec<String> = text.split('\n').map(str::to_owned).collect();
    let current = lines.get(line)?.clone();
    let cr = if current.ends_with('\r') { "\r" } else { "" };
    let body = current.trim_end_matches('\r');
    let t = fields::parse_line(body)?;
    let indent = body.len() - body.trim_start().len();
    let toggled = if t.done() {
        fields::set_fields(
            &fields::set_status(body, ' '),
            &[(FieldKey::Done, None)],
            false,
        )
    } else {
        let s = fields::set_status(body, 'x');
        match done_date {
            Some(d) => fields::set_fields(&s, &[(FieldKey::Done, Some(d.to_owned()))], false),
            None => s,
        }
    };
    let now_done = !t.done();
    // The list: neighbouring task lines with the same indent (their
    // nested lines come along).
    let is_item = |l: &str| {
        let b = l.trim_end_matches('\r');
        fields::parse_line(b).is_some() && b.len() - b.trim_start().len() == indent
    };
    let is_child = |l: &str| {
        let b = l.trim_end_matches('\r');
        !b.trim().is_empty() && b.len() - b.trim_start().len() > indent
    };
    let mut first = line;
    while first > 0 && (is_item(&lines[first - 1]) || is_child(&lines[first - 1])) {
        first -= 1;
    }
    while first < line && !is_item(&lines[first]) {
        first += 1;
    }
    let mut end = line + 1;
    while end < lines.len() && (is_item(&lines[end]) || is_child(&lines[end])) {
        end += 1;
    }
    // The toggled item with its children.
    let mut own_end = line + 1;
    while own_end < end && is_child(&lines[own_end]) {
        own_end += 1;
    }
    let mut block: Vec<String> = lines.drain(line..own_end).collect();
    block[0] = format!("{toggled}{cr}");
    let end = end - block.len();
    // Where it goes: after the last open item (with its children).
    let mut insert = first;
    let mut i = first;
    while i < end {
        let b = lines[i].trim_end_matches('\r');
        if is_item(&lines[i]) {
            let open = fields::parse_line(b).is_some_and(|x| !x.done());
            let mut j = i + 1;
            while j < end && is_child(&lines[j]) {
                j += 1;
            }
            if open {
                insert = j;
            }
            i = j;
        } else {
            i += 1;
        }
    }
    let _ = now_done;
    for (k, l) in block.into_iter().enumerate() {
        lines.insert(insert + k, l);
    }
    Some(lines.join("\n"))
}

/// A reminder the apps schedule as a local notification.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Reminder {
    /// Stable (R-15): `r2-` and a hash of the library's lasting id, the task id and the time. Two libraries, or two
    /// identical tasks in one note, never share one.
    /// Editing a notebook checkbox's label keeps this id when the fire time stays the same. Replace the scheduled
    /// request's content under the same id.
    pub id: String,
    /// The id this reminder had before R-15 (`r-`). The bindings still expose it as the scheduling id.
    /// To migrate, publish the new one first, then cancel the old one, saving the state after each step.
    pub legacy_id: String,
    /// The lasting id of the library the task is in (`Library::id`), never a path or a name. An app only plans the
    /// reminders of the open library, and keeps the others.
    pub library_id: String,
    pub task_id: String,
    pub title: String,
    pub body: String,
    pub path: String,
    pub line: u32,
    pub fire_at_ms: i64,
}

/// When a reminder value (`YYYY-MM-DD[ HH:MM][ Zone]`) fires. A zone is an
/// IANA name, `UTC` or an offset (`+01:00`); without one the device's
/// zone counts. Without a time, `default_time` is used.
pub fn reminder_time(value: &str, default_time: &str) -> Option<i64> {
    let mut parts = value.split_whitespace();
    let day = NaiveDate::parse_from_str(parts.next()?, "%Y-%m-%d").ok()?;
    let mut time = default_time.to_owned();
    let mut zone: Option<&str> = None;
    for p in parts {
        if p.contains(':') && p.len() <= 5 && p.chars().next().is_some_and(|c| c.is_ascii_digit()) {
            time = p.to_owned();
        } else {
            zone = Some(p);
        }
    }
    let t = chrono::NaiveTime::parse_from_str(&time, "%H:%M").ok()?;
    let naive = day.and_time(t);
    use chrono::TimeZone;
    match zone {
        Some("UTC" | "Z") => Some(chrono::Utc.from_utc_datetime(&naive).timestamp_millis()),
        Some(z) if z.starts_with(['+', '-']) => {
            let sign = if z.starts_with('-') { -1 } else { 1 };
            let digits: String = z[1..].chars().filter(char::is_ascii_digit).collect();
            let (h, m) = (
                digits.get(..2)?.parse::<i32>().ok()?,
                digits.get(2..4).unwrap_or("0").parse::<i32>().ok()?,
            );
            let off = chrono::FixedOffset::east_opt(sign * (h * 3600 + m * 60))?;
            off.from_local_datetime(&naive)
                .single()
                .map(|d| d.timestamp_millis())
        }
        Some(z) => {
            let tz: chrono_tz::Tz = z.parse().ok()?;
            tz.from_local_datetime(&naive)
                .earliest()
                .map(|d| d.timestamp_millis())
        }
        None => chrono::Local
            .from_local_datetime(&naive)
            .earliest()
            .map(|d| d.timestamp_millis()),
    }
}

/// The stable id of a reminder (R-15): the library, the task and the time.
pub fn reminder_id(library_id: &str, task_id: &str, fire_at_ms: i64) -> String {
    let mut h = blake3::Hasher::new();
    h.update(library_id.as_bytes());
    h.update(b"\0");
    h.update(task_id.as_bytes());
    h.update(b"\0");
    h.update(&fire_at_ms.to_le_bytes());
    format!("r2-{}", &crate::util::hex(h.finalize().as_bytes())[..24])
}

/// The id a reminder had before R-15, only for the apps' move to [`reminder_id`].
pub fn legacy_reminder_id(path: &str, text: &str, fire_at_ms: i64) -> String {
    let mut h = blake3::Hasher::new();
    h.update(path.as_bytes());
    h.update(b"\0");
    h.update(text.as_bytes());
    h.update(b"\0");
    h.update(&fire_at_ms.to_le_bytes());
    format!("r-{}", &crate::util::hex(h.finalize().as_bytes())[..24])
}

impl Library {
    /// Reminders that fire at or after `from_ms`, soonest first, at most
    /// `limit` (iOS keeps 64 pending notifications). Open tasks with a
    /// reminder count; with `tasks.dueReminder` set (`09:00`), so do open
    /// tasks that are due. Notes and folders that couldn't be read are left
    /// out without a word, so an app must never cancel reminders from this
    /// list: use [`Self::reminders_checked`] (R-14).
    pub fn reminders(&self, from_ms: i64, limit: u32) -> Result<Vec<Reminder>> {
        self.reminders_checked(from_ms, limit).map(|l| l.reminders)
    }

    /// Like [`Self::reminders`], with what couldn't be read (R-14). An app keeps every planned reminder whose task
    /// is in or under an unread path, and never cancels on a failed call.
    pub fn reminders_checked(&self, from_ms: i64, limit: u32) -> Result<ReminderList> {
        let due_time = setting_str(self, "tasks.dueReminder").filter(|t| !t.is_empty());
        let mut out = Vec::new();
        let list = self.scan_tasks(&TaskFilter::default(), false)?;
        for t in list.tasks {
            let value = match (&t.reminder, &t.due, &due_time) {
                (Some(r), _, _) => r.clone(),
                (None, Some(d), Some(time)) => format!("{d} {time}"),
                _ => continue,
            };
            let Some(at) = reminder_time(&value, due_time.as_deref().unwrap_or("09:00")) else {
                continue;
            };
            if at < from_ms {
                continue;
            }
            let name = paths::name(&t.path);
            let body = name.strip_suffix(".md").unwrap_or(name).to_owned();
            out.push(Reminder {
                id: reminder_id(self.id(), &t.id, at),
                legacy_id: legacy_reminder_id(&t.path, &t.text, at),
                library_id: self.id().to_owned(),
                task_id: t.id.clone(),
                title: t.text.clone(),
                body,
                path: t.path.clone(),
                line: t.line,
                fire_at_ms: at,
            });
        }
        out.sort_by(|a, b| {
            a.fire_at_ms
                .cmp(&b.fire_at_ms)
                // Preserve which tied reminders are selected at the limit until clients migrate.
                .then_with(|| a.legacy_id.cmp(&b.legacy_id))
        });
        out.truncate(limit as usize);
        Ok(ReminderList {
            reminders: out,
            unread: list.unread,
        })
    }
}

/// What a reminder's task is now, for its Done, Later and Open (R-15).
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ReminderTask {
    /// The task, in the open library.
    Found(Box<TaskItem>),
    /// The reminder belongs to another library than the open one: nothing is done here.
    WrongLibrary,
    /// The task is gone or changed. Only a complete read gives this.
    Gone,
    /// The task wasn't found, but part of the library couldn't be read (R-14): it may be there. An app treats this
    /// like a failed read and changes nothing: the reminder is kept.
    Unknown,
}

impl Library {
    /// The task of a reminder from `library_id`. Another library's reminder is never acted on in this one by
    /// guessing (R-15).
    pub fn reminder_task(&self, library_id: &str, task_id: &str) -> Result<ReminderTask> {
        if library_id != self.id() {
            return Ok(ReminderTask::WrongLibrary);
        }
        let filter = TaskFilter {
            include_done: true,
            ..TaskFilter::default()
        };
        // Permissions can change without changing the file's cached time or size.
        let list = self.scan_tasks(&filter, false)?;
        if let Some(task) = list.tasks.into_iter().find(|t| t.id == task_id) {
            return Ok(ReminderTask::Found(Box::new(task)));
        }
        Ok(if list.unread.is_empty() {
            ReminderTask::Gone
        } else {
            ReminderTask::Unknown
        })
    }
}

/// Today plus `days` as `YYYY-MM-DD` (used by tests and apps' defaults).
pub fn date_after(days: i64) -> String {
    ymd(today_local() + Duration::days(days))
}

#[cfg(test)]
mod tests;
