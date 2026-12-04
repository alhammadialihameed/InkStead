// SPDX-License-Identifier: GPL-3.0-or-later

//! Tasks, reminders, todo.txt, calendar.txt, the agenda and checklists
//! (M6), the same API as the UniFFI bindings. Small numbers (priority,
//! level) are plain numbers.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use core::tasks as t;
use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::library::LibraryItem;
use crate::{InkLibrary, to_js_error};

#[napi(object)]
pub struct TaskItem {
    pub id: String,
    pub path: String,
    pub source: String,
    pub line: u32,
    pub page_id: Option<String>,
    pub text: String,
    pub done: bool,
    pub due: Option<String>,
    pub scheduled: Option<String>,
    pub start: Option<String>,
    pub done_date: Option<String>,
    pub recurrence: Option<String>,
    pub reminder: Option<String>,
    pub priority: u32,
    pub tags: Vec<String>,
    pub projects: Vec<String>,
    pub contexts: Vec<String>,
    pub object_id: Option<String>,
}

impl From<t::TaskItem> for TaskItem {
    fn from(x: t::TaskItem) -> Self {
        TaskItem {
            id: x.id,
            path: x.path,
            source: x.source,
            line: x.line,
            page_id: x.page_id,
            text: x.text,
            done: x.done,
            due: x.due,
            scheduled: x.scheduled,
            start: x.start,
            done_date: x.done_date,
            recurrence: x.recurrence,
            reminder: x.reminder,
            priority: u32::from(x.priority),
            tags: x.tags,
            projects: x.projects,
            contexts: x.contexts,
            object_id: x.object_id,
        }
    }
}

fn small(n: u32) -> u8 {
    n.min(u32::from(u8::MAX)) as u8
}

#[napi(object)]
pub struct TaskFilter {
    pub folders: Vec<String>,
    pub tags: Vec<String>,
    pub projects: Vec<String>,
    pub contexts: Vec<String>,
    pub priorities: Vec<u32>,
    pub include_done: bool,
    pub query: String,
}

impl From<TaskFilter> for t::TaskFilter {
    fn from(f: TaskFilter) -> Self {
        t::TaskFilter {
            folders: f.folders,
            tags: f.tags,
            projects: f.projects,
            contexts: f.contexts,
            priorities: f.priorities.into_iter().map(small).collect(),
            include_done: f.include_done,
            query: f.query,
        }
    }
}

#[napi(object)]
pub struct TaskFields {
    pub due: Option<String>,
    pub scheduled: Option<String>,
    pub start: Option<String>,
    pub recurrence: Option<String>,
    pub reminder: Option<String>,
    pub priority: u32,
}

impl From<TaskFields> for t::TaskFields {
    fn from(f: TaskFields) -> Self {
        t::TaskFields {
            due: f.due,
            scheduled: f.scheduled,
            start: f.start,
            recurrence: f.recurrence,
            reminder: f.reminder,
            priority: small(f.priority),
        }
    }
}

#[napi(object)]
pub struct NaturalDate {
    pub start: u32,
    pub end: u32,
    pub date: String,
    pub time: Option<String>,
    pub recurrence: Option<String>,
}

#[napi]
pub fn parse_natural_date(text: String, lang: String, now_ms: i64) -> Option<NaturalDate> {
    t::parse_natural_date(&text, &lang, now_ms).map(|d| NaturalDate {
        start: d.start,
        end: d.end,
        date: d.date,
        time: d.time,
        recurrence: d.recurrence,
    })
}

#[napi(object)]
pub struct Reminder {
    /// The scheduling id used by current clients.
    pub id: String,
    /// The id to cancel after a replacement using `scoped_id` is published.
    pub legacy_id: String,
    /// The R-15 id, scoped to the library, task and fire time.
    pub scoped_id: String,
    /// The lasting id of the library the task is in.
    pub library_id: String,
    pub task_id: String,
    pub title: String,
    pub body: String,
    pub path: String,
    pub line: u32,
    pub fire_at_ms: i64,
}

impl From<t::Reminder> for Reminder {
    fn from(r: t::Reminder) -> Self {
        Self {
            id: r.legacy_id.clone(),
            legacy_id: r.legacy_id,
            scoped_id: r.id,
            library_id: r.library_id,
            task_id: r.task_id,
            title: r.title,
            body: r.body,
            path: r.path,
            line: r.line,
            fire_at_ms: r.fire_at_ms,
        }
    }
}

#[napi(string_enum = "camelCase")]
pub enum ReminderTaskState {
    Found,
    WrongLibrary,
    Gone,
    Unknown,
}

#[napi(object)]
pub struct ReminderTask {
    pub state: ReminderTaskState,
    /// Present only when the task was found in the open library.
    pub task: Option<TaskItem>,
}

/// A part of the library whose tasks couldn't be read (R-14). The path is for matching only, never for showing.
#[napi(object)]
pub struct UnreadPart {
    /// An empty path denotes the library root and matches every reminder path in the library.
    pub path: String,
    /// `folder`, `unreadable`, `partial` or `protected`.
    pub reason: String,
}

/// Reminders, with what couldn't be read: keep every planned reminder in or under an unread path (R-14).
/// An empty unread path covers the whole library.
#[napi(object)]
pub struct ReminderList {
    pub reminders: Vec<Reminder>,
    pub unread: Vec<UnreadPart>,
}

fn reason_text(r: t::UnreadReason) -> String {
    match r {
        t::UnreadReason::Folder => "folder",
        t::UnreadReason::Unreadable => "unreadable",
        t::UnreadReason::Partial => "partial",
        t::UnreadReason::Protected => "protected",
    }
    .to_owned()
}

#[napi(object)]
pub struct TxtSpan {
    pub start: u32,
    pub end: u32,
    pub kind: String,
    pub level: u32,
}

fn spans(list: Vec<t::TxtSpan>) -> Vec<TxtSpan> {
    list.into_iter()
        .map(|s| TxtSpan {
            start: s.start,
            end: s.end,
            kind: s.kind,
            level: u32::from(s.level),
        })
        .collect()
}

#[napi]
pub fn todo_spans(text: String, today: String) -> Vec<TxtSpan> {
    spans(t::todotxt::todo_spans(&text, &today))
}

#[napi]
pub fn calendar_spans(text: String, today: String) -> Vec<TxtSpan> {
    spans(t::calendar::calendar_spans(&text, &today))
}

#[napi(object)]
pub struct CalendarItem {
    pub text: String,
    pub start: Option<String>,
    pub end: Option<String>,
    pub place: Option<String>,
    pub projects: Vec<String>,
    pub tags: Vec<String>,
}

#[napi(object)]
pub struct CalendarDay {
    pub date: String,
    pub week: String,
    pub weekday: String,
    pub line: u32,
    pub items: Vec<CalendarItem>,
    pub hijri: Option<String>,
}

#[napi(object)]
pub struct AgendaItem {
    pub date: String,
    pub start: Option<String>,
    pub end: Option<String>,
    pub title: String,
    pub source: String,
    pub path: String,
    pub line: u32,
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn tasks(&self, filter: TaskFilter) -> Result<Vec<TaskItem>> {
        self.with(|lib| {
            lib.tasks(&filter.into())
                .map(|l| l.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn set_task_done(&self, id: String, done: bool) -> Result<Option<TaskItem>> {
        self.with(|lib| {
            lib.set_task_done(&id, done)
                .map(|t| t.map(Into::into))
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn set_task_fields(&self, id: String, fields: TaskFields) -> Result<()> {
        self.with(|lib| {
            lib.set_task_fields(&id, &fields.into())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn snooze_task(&self, id: String, until_ms: i64) -> Result<()> {
        self.with(|lib| lib.snooze_task(&id, until_ms).map_err(to_js_error))
    }

    #[napi]
    pub fn reminders(&self, from_ms: i64, limit: u32) -> Result<Vec<Reminder>> {
        self.with(|lib| {
            lib.reminders(from_ms, limit)
                .map(|l| l.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    /// Like `reminders`, with what couldn't be read (R-14). On an error, change nothing.
    #[napi]
    pub fn reminders_checked(&self, from_ms: i64, limit: u32) -> Result<ReminderList> {
        self.with(|lib| {
            let l = lib.reminders_checked(from_ms, limit).map_err(to_js_error)?;
            Ok(ReminderList {
                reminders: l.reminders.into_iter().map(Into::into).collect(),
                unread: l
                    .unread
                    .into_iter()
                    .map(|u| UnreadPart {
                        path: u.path,
                        reason: reason_text(u.reason),
                    })
                    .collect(),
            })
        })
    }

    /// Resolves a reminder action in its owning library. Keep the reminder when its state is unknown.
    #[napi]
    pub fn reminder_task(&self, library_id: String, task_id: String) -> Result<ReminderTask> {
        self.with(|lib| {
            let outcome = lib
                .reminder_task(&library_id, &task_id)
                .map_err(to_js_error)?;
            let (state, task) = match outcome {
                t::ReminderTask::Found(task) => (ReminderTaskState::Found, Some((*task).into())),
                t::ReminderTask::WrongLibrary => (ReminderTaskState::WrongLibrary, None),
                t::ReminderTask::Gone => (ReminderTaskState::Gone, None),
                t::ReminderTask::Unknown => (ReminderTaskState::Unknown, None),
            };
            Ok(ReminderTask { state, task })
        })
    }

    #[napi]
    pub fn todo_add(&self, path: String, text: String) -> Result<()> {
        self.with(|lib| lib.todo_add(&path, &text).map_err(to_js_error))
    }

    #[napi]
    pub fn todo_complete(&self, path: String, line: u32) -> Result<()> {
        self.with(|lib| lib.todo_complete(&path, line).map_err(to_js_error))
    }

    #[napi]
    pub fn todo_archive(&self, path: String, done_path: String) -> Result<u32> {
        self.with(|lib| lib.todo_archive(&path, &done_path).map_err(to_js_error))
    }

    #[napi]
    pub fn calendar_days(
        &self,
        path: String,
        from: String,
        to: String,
    ) -> Result<Vec<CalendarDay>> {
        self.with(|lib| {
            lib.calendar_days(&path, &from, &to)
                .map(|l| {
                    l.into_iter()
                        .map(|d| CalendarDay {
                            date: d.date,
                            week: d.week,
                            weekday: d.weekday,
                            line: d.line,
                            items: d
                                .items
                                .into_iter()
                                .map(|i| CalendarItem {
                                    text: i.text,
                                    start: i.start,
                                    end: i.end,
                                    place: i.place,
                                    projects: i.projects,
                                    tags: i.tags,
                                })
                                .collect(),
                            hijri: d.hijri,
                        })
                        .collect()
                })
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn calendar_add(&self, path: String, date: String, text: String) -> Result<()> {
        self.with(|lib| lib.calendar_add(&path, &date, &text).map_err(to_js_error))
    }

    #[napi]
    pub fn calendar_generate_year(&self, path: String, year: i32) -> Result<()> {
        self.with(|lib| lib.calendar_generate_year(&path, year).map_err(to_js_error))
    }

    #[napi]
    pub fn calendar_sort_merge(&self, path: String) -> Result<()> {
        self.with(|lib| lib.calendar_sort_merge(&path).map_err(to_js_error))
    }

    #[napi]
    pub fn agenda(&self, from: String, to: String) -> Result<Vec<AgendaItem>> {
        self.with(|lib| {
            lib.agenda(&from, &to)
                .map(|l| {
                    l.into_iter()
                        .map(|a| AgendaItem {
                            date: a.date,
                            start: a.start,
                            end: a.end,
                            title: a.title,
                            source: a.source,
                            path: a.path,
                            line: a.line,
                        })
                        .collect()
                })
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn new_checklist(&self, parent: String, title: String) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.new_checklist(&parent, &title)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn checklist_toggle(&self, path: String, line: u32) -> Result<()> {
        self.with(|lib| lib.checklist_toggle(&path, line).map_err(to_js_error))
    }
}
