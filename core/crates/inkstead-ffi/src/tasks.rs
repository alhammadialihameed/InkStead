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
    pub steps_done: u32,
    pub steps_total: u32,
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

#[derive(Clone, Debug, uniffi::Record)]
pub struct TaskStep {
    pub id: String,
    pub text: String,
    pub done: bool,
}

#[derive(Clone, Debug, uniffi::Record)]
pub struct TaskSteps {
    pub revision: String,
    pub steps: Vec<TaskStep>,
}

#[derive(Clone, Debug, uniffi::Enum)]
pub enum StepEdit {
    Add { text: String },
    Rename { id: String, text: String },
    SetDone { id: String, done: bool },
    Remove { id: String },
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
            steps_done: x.steps_done,
            steps_total: x.steps_total,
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
    /// The scheduling id used by current clients.
    pub id: String,
    /// The id to cancel after a replacement using `scoped_id` is published.
    pub legacy_id: String,
    /// The R-15 id, scoped to the library, task and fire time.
    pub scoped_id: String,
    /// The lasting id of the library the task is in. Only the open library's reminders are planned.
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

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum ReminderTaskState {
    Found,
    WrongLibrary,
    Gone,
    Unknown,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct ReminderTask {
    pub state: ReminderTaskState,
    /// Present only when the task was found in the open library.
    pub task: Option<TaskItem>,
}

/// A part of the library whose tasks couldn't be read (R-14). The path is for matching only, never for showing.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct UnreadPart {
    /// An empty path denotes the library root and matches every reminder path in the library.
    pub path: String,
    /// `folder`, `unreadable`, `partial` or `protected`.
    pub reason: String,
}

/// Reminders, with what couldn't be read: keep every planned reminder in or under an unread path (R-14).
/// An empty unread path covers the whole library.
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
    /// Direct children in document order. Use the Markdown task's path and id.
    pub fn task_steps(&self, path: String, task_id: String) -> Result<TaskSteps, InksteadError> {
        self.with(|lib| {
            let snapshot = lib.task_steps(&path, &task_id)?;
            Ok(TaskSteps {
                revision: snapshot.revision,
                steps: snapshot
                    .steps
                    .into_iter()
                    .map(|s| TaskStep {
                        id: s.id,
                        text: s.text,
                        done: s.done,
                    })
                    .collect(),
            })
        })
    }

    /// Pass the revision from task_steps and read again after editing.
    pub fn edit_task_step(
        &self,
        path: String,
        task_id: String,
        revision: String,
        edit: StepEdit,
    ) -> Result<(), InksteadError> {
        let edit = match edit {
            StepEdit::Add { text } => t::StepEdit::Add { text },
            StepEdit::Rename { id, text } => t::StepEdit::Rename { id, text },
            StepEdit::SetDone { id, done } => t::StepEdit::SetDone { id, done },
            StepEdit::Remove { id } => t::StepEdit::Remove { id },
        };
        self.with(|lib| Ok(lib.edit_task_step(&path, &task_id, &revision, edit)?))
    }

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
                .map(Into::into)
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
    pub fn reminder_task(
        &self,
        library_id: String,
        task_id: String,
    ) -> Result<ReminderTask, InksteadError> {
        self.with(|lib| {
            let (state, task) = match lib.reminder_task(&library_id, &task_id)? {
                t::ReminderTask::Found(task) => (ReminderTaskState::Found, Some((*task).into())),
                t::ReminderTask::WrongLibrary => (ReminderTaskState::WrongLibrary, None),
                t::ReminderTask::Gone => (ReminderTaskState::Gone, None),
                t::ReminderTask::Unknown => (ReminderTaskState::Unknown, None),
            };
            Ok(ReminderTask { state, task })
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn checked_reminders_expose_unread_paths_and_reasons() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path().join("Library");
        std::fs::create_dir(&root).unwrap();
        let lib = crate::open_library(root.to_string_lossy().into_owned()).unwrap();
        std::fs::create_dir(root.join("Lab.ink")).unwrap();
        std::fs::write(root.join("Broken.md"), [0xff]).unwrap();
        std::fs::write(root.join("Private.md.AGE"), b"sealed bytes").unwrap();

        let mut list = lib.reminders_checked(0, 10).unwrap();
        assert!(list.reminders.is_empty());
        list.unread.sort_by(|a, b| a.path.cmp(&b.path));
        assert_eq!(
            list.unread,
            vec![
                UnreadPart {
                    path: "Broken.md".into(),
                    reason: "unreadable".into()
                },
                UnreadPart {
                    path: "Lab.ink".into(),
                    reason: "partial".into()
                },
                UnreadPart {
                    path: "Private.md.AGE".into(),
                    reason: "protected".into()
                },
            ]
        );

        std::fs::rename(root, dir.path().join("Unavailable")).unwrap();
        let list = lib.reminders_checked(0, 10).unwrap();
        assert!(list.reminders.is_empty());
        assert_eq!(
            list.unread,
            vec![UnreadPart {
                path: String::new(),
                reason: "folder".into()
            }]
        );
    }

    #[test]
    fn step_edits_refresh_the_task_list() {
        let dir = tempfile::tempdir().unwrap();
        let lib = crate::open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let path = lib.create_note(String::new(), "Work".into()).unwrap().path;
        let note = lib.open_note(path.clone()).unwrap();
        note.set_text("- [ ] Plan".into());
        note.save().unwrap();
        let id = lib.tasks(TaskFilter::default()).unwrap().remove(0).id;
        let read = || lib.task_steps(path.clone(), id.clone()).unwrap();
        let edit = |action| {
            lib.edit_task_step(path.clone(), id.clone(), read().revision, action)
                .unwrap()
        };
        edit(StepEdit::Add {
            text: "Draft".into(),
        });
        edit(StepEdit::Rename {
            id: read().steps[0].id.clone(),
            text: "Publish".into(),
        });
        let step = read().steps.remove(0);
        assert_eq!(step.text, "Publish");
        edit(StepEdit::SetDone {
            id: step.id.clone(),
            done: true,
        });
        let parent = lib.tasks(TaskFilter::default()).unwrap().remove(0);
        assert_eq!((parent.steps_done, parent.steps_total), (1, 1));
        edit(StepEdit::Remove { id: step.id });
        assert!(read().steps.is_empty());
    }

    #[test]
    fn reminder_action_exposes_the_library_and_all_lookup_states() {
        let dir = tempfile::tempdir().unwrap();
        let lib = crate::open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let item = lib.create_note(String::new(), "Home".into()).unwrap();
        let note = lib.open_note(item.path.clone()).unwrap();
        note.set_text("- [ ] Water plants (@2030-01-01 09:00 UTC)\n".into());
        note.save().unwrap();
        drop(note);

        let r = lib.reminders_checked(0, 10).unwrap().reminders.remove(0);
        assert_eq!(r.library_id, lib.id());
        assert!(r.scoped_id.starts_with("r2-"));
        assert_eq!(r.id, r.legacy_id);
        assert_eq!(r, lib.reminders(0, 10).unwrap().remove(0));
        lib.set_task_done(r.task_id.clone(), true).unwrap();
        let found = lib
            .reminder_task(r.library_id.clone(), r.task_id.clone())
            .unwrap();
        assert_eq!(found.state, ReminderTaskState::Found);
        let task = found.task.unwrap();
        assert_eq!(task.id, r.task_id);
        assert!(task.done);

        let wrong = lib
            .reminder_task("another-library".into(), r.task_id.clone())
            .unwrap();
        assert_eq!(wrong.state, ReminderTaskState::WrongLibrary);
        assert!(wrong.task.is_none());
        let gone = lib
            .reminder_task(r.library_id.clone(), "t-gone".into())
            .unwrap();
        assert_eq!(gone.state, ReminderTaskState::Gone);
        assert!(gone.task.is_none());

        std::fs::write(dir.path().join(item.path), [0xff]).unwrap();
        let unknown = lib.reminder_task(r.library_id, r.task_id).unwrap();
        assert_eq!(unknown.state, ReminderTaskState::Unknown);
        assert!(unknown.task.is_none());
    }
}
