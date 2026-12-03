// SPDX-License-Identifier: GPL-3.0-or-later

//! Tasks, reminders, todo.txt, calendar.txt, the agenda and checklists
//! (M6). Dates are `YYYY-MM-DD`; reminders `YYYY-MM-DD HH:MM[ Zone]`.

use core::tasks as t;
use inkstead_core as core;

use crate::library::LibraryItem;
use crate::{InkLibrary, InksteadError};

#[derive(Clone, Debug, Default, PartialEq, Eq, uniffi::Record)]
pub struct TaskItem {
    /// Stable while the task's text and file stay.
    pub id: String,
    pub path: String,
    /// `markdown`, `todotxt` or `notebook` (read only).
    pub source: String,
    /// Line (from 0) in the file.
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
    /// 0 none, 1 highest to 5 lowest.
    pub priority: u8,
    pub tags: Vec<String>,
    pub projects: Vec<String>,
    pub contexts: Vec<String>,
    /// For notebook checkboxes: the checkbox object, for
    /// `InkPage::toggle_checkbox`.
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
            priority: x.priority,
            tags: x.tags,
            projects: x.projects,
            contexts: x.contexts,
            object_id: x.object_id,
        }
    }
}

#[derive(Clone, Debug, Default, PartialEq, Eq, uniffi::Record)]
pub struct TaskFilter {
    pub folders: Vec<String>,
    pub tags: Vec<String>,
    pub projects: Vec<String>,
    pub contexts: Vec<String>,
    pub priorities: Vec<u8>,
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
            priorities: f.priorities,
            include_done: f.include_done,
            query: f.query,
        }
    }
}

#[derive(Clone, Debug, Default, PartialEq, Eq, uniffi::Record)]
pub struct TaskFields {
    pub due: Option<String>,
    pub scheduled: Option<String>,
    pub start: Option<String>,
    pub recurrence: Option<String>,
    pub reminder: Option<String>,
    pub priority: u8,
}

impl From<TaskFields> for t::TaskFields {
    fn from(f: TaskFields) -> Self {
        t::TaskFields {
            due: f.due,
            scheduled: f.scheduled,
            start: f.start,
            recurrence: f.recurrence,
            reminder: f.reminder,
            priority: f.priority,
        }
    }
}

/// A date found in text: replace `start..end` (UTF-16) with fields.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct NaturalDate {
    pub start: u32,
    pub end: u32,
    pub date: String,
    /// `HH:MM`.
    pub time: Option<String>,
    /// In the Tasks plugin's words (`every week`).
    pub recurrence: Option<String>,
}

/// Finds "tomorrow at 5pm", "morgen om 9 uur", "غداً الساعة 5",
/// "every Monday" and the like (English, Dutch, Arabic).
#[uniffi::export]
pub fn parse_natural_date(text: String, lang: String, now_ms: i64) -> Option<NaturalDate> {
    t::parse_natural_date(&text, &lang, now_ms).map(|d| NaturalDate {
        start: d.start,
        end: d.end,
        date: d.date,
        time: d.time,
        recurrence: d.recurrence,
    })
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct Reminder {
    /// Stable (R-15): the library, the task and the time give the same id; two libraries never share one.
    pub id: String,
    /// The id before R-15, only for the move: publish `id` first, then cancel this one.
    pub legacy_id: String,
    /// The lasting id of the library the task is in. Only the open library's reminders are planned.
    pub library_id: String,
    pub task_id: String,
    pub title: String,
    pub body: String,
    pub path: String,
    pub line: u32,
    pub fire_at_ms: i64,
}

/// A part of the library whose tasks couldn't be read (R-14). The path is for matching only, never for showing.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct UnreadPart {
    pub path: String,
    /// `folder`, `unreadable`, `partial` or `protected`.
    pub reason: String,
}

/// Reminders, with what couldn't be read: keep every planned reminder in or under an unread path (R-14).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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

/// A highlighted range of a todo.txt or calendar.txt file.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TxtSpan {
    pub start: u32,
    pub end: u32,
    /// `priority`, `project`, `context`, `keyvalue`, `date`, `due`,
    /// `overdue`, `done`, `time`, `place`, `tag`, `today`, `weekend`,
    /// `past`, `week`.
    pub kind: String,
    pub level: u8,
}

fn spans(list: Vec<t::TxtSpan>) -> Vec<TxtSpan> {
    list.into_iter()
        .map(|s| TxtSpan {
            start: s.start,
            end: s.end,
            kind: s.kind,
            level: s.level,
        })
        .collect()
}

/// Highlighting for a todo.txt text; `today` is `YYYY-MM-DD`.
#[uniffi::export]
pub fn todo_spans(text: String, today: String) -> Vec<TxtSpan> {
    spans(t::todotxt::todo_spans(&text, &today))
}

/// Highlighting for a calendar.txt text.
#[uniffi::export]
pub fn calendar_spans(text: String, today: String) -> Vec<TxtSpan> {
    spans(t::calendar::calendar_spans(&text, &today))
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct CalendarItem {
    pub text: String,
    pub start: Option<String>,
    pub end: Option<String>,
    pub place: Option<String>,
    pub projects: Vec<String>,
    pub tags: Vec<String>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct CalendarDay {
    pub date: String,
    /// `w43`.
    pub week: String,
    /// `Sun`.
    pub weekday: String,
    pub line: u32,
    pub items: Vec<CalendarItem>,
    /// With `calendar.hijri` on: `1448-05-14` (Umm al-Qura).
    pub hijri: Option<String>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AgendaItem {
    pub date: String,
    pub start: Option<String>,
    pub end: Option<String>,
    pub title: String,
    pub source: String,
    pub path: String,
    pub line: u32,
}

#[uniffi::export]
impl InkLibrary {
    /// Tasks from notes, todo.txt files and notebook checkboxes.
    pub fn tasks(&self, filter: TaskFilter) -> Result<Vec<TaskItem>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .tasks(&filter.into())?
                .into_iter()
                .map(Into::into)
                .collect())
        })
    }

    /// Marks a task done or not; returns the next one of a recurring task.
    pub fn set_task_done(&self, id: String, done: bool) -> Result<Option<TaskItem>, InksteadError> {
        self.with(|lib| Ok(lib.set_task_done(&id, done)?.map(Into::into)))
    }

    pub fn set_task_fields(&self, id: String, fields: TaskFields) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.set_task_fields(&id, &fields.into())?))
    }

    /// "Later": the new reminder time goes into the file.
    pub fn snooze_task(&self, id: String, until_ms: i64) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.snooze_task(&id, until_ms)?))
    }

    /// Reminders from `from_ms` on, soonest first, at most `limit`.
    pub fn reminders(&self, from_ms: i64, limit: u32) -> Result<Vec<Reminder>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .reminders(from_ms, limit)?
                .into_iter()
                .map(|r| Reminder {
                    id: r.id,
                    legacy_id: r.legacy_id,
                    library_id: r.library_id,
                    task_id: r.task_id,
                    title: r.title,
                    body: r.body,
                    path: r.path,
                    line: r.line,
                    fire_at_ms: r.fire_at_ms,
                })
                .collect())
        })
    }

    /// Like `reminders`, with what couldn't be read (R-14). On an error, change nothing.
    pub fn reminders_checked(
        &self,
        from_ms: i64,
        limit: u32,
    ) -> Result<ReminderList, InksteadError> {
        self.with(|lib| {
            let l = lib.reminders_checked(from_ms, limit)?;
            Ok(ReminderList {
                reminders: l
                    .reminders
                    .into_iter()
                    .map(|r| Reminder {
                        id: r.id,
                        legacy_id: r.legacy_id,
                        library_id: r.library_id,
                        task_id: r.task_id,
                        title: r.title,
                        body: r.body,
                        path: r.path,
                        line: r.line,
                        fire_at_ms: r.fire_at_ms,
                    })
                    .collect(),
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

    pub fn todo_add(&self, path: String, text: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.todo_add(&path, &text)?))
    }

    pub fn todo_complete(&self, path: String, line: u32) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.todo_complete(&path, line)?))
    }

    /// Moves completed tasks to `done_path` (`""`: `done.txt` next to it).
    pub fn todo_archive(&self, path: String, done_path: String) -> Result<u32, InksteadError> {
        self.with(|lib| Ok(lib.todo_archive(&path, &done_path)?))
    }

    pub fn calendar_days(
        &self,
        path: String,
        from: String,
        to: String,
    ) -> Result<Vec<CalendarDay>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .calendar_days(&path, &from, &to)?
                .into_iter()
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
                .collect())
        })
    }

    pub fn calendar_add(
        &self,
        path: String,
        date: String,
        text: String,
    ) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.calendar_add(&path, &date, &text)?))
    }

    pub fn calendar_generate_year(&self, path: String, year: i32) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.calendar_generate_year(&path, year)?))
    }

    pub fn calendar_sort_merge(&self, path: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.calendar_sort_merge(&path)?))
    }

    /// calendar.txt items and dated tasks, for planners.
    pub fn agenda(&self, from: String, to: String) -> Result<Vec<AgendaItem>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .agenda(&from, &to)?
                .into_iter()
                .map(|a| AgendaItem {
                    date: a.date,
                    start: a.start,
                    end: a.end,
                    title: a.title,
                    source: a.source,
                    path: a.path,
                    line: a.line,
                })
                .collect())
        })
    }

    pub fn new_checklist(
        &self,
        parent: String,
        title: String,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.new_checklist(&parent, &title)?.into()))
    }

    /// Ticks or unticks line `line`; ticked items move to the bottom.
    pub fn checklist_toggle(&self, path: String, line: u32) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.checklist_toggle(&path, line)?))
    }
}
