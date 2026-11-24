// SPDX-License-Identifier: GPL-3.0-or-later

//! The actions Inkstead offers the system (ORG-20): New note, Add to a
//! note, Open a note, Find notes and Add a task, for Siri and Shortcuts
//! (App Intents), Google Assistant and Gemini (App Actions, App
//! Functions) and Celia (Intents Kit). Start a recording opens the app.
//! The apps describe the actions to their platform; the work is done here,
//! through the library, so all three behave the same.
//!
//! - "Show notes to the system assistant" (`assistant.showNotes`, on,
//!   synced): off means Find notes and Open a note find nothing.
//! - Encrypted notes and locked notebooks are never offered, found or
//!   named, whatever the other settings are.
//! - While the app is locked, Find notes shows nothing and Open a note
//!   names the note without its text (the app asks to unlock); New note,
//!   Add to a note and Add a task write only when quick capture while
//!   locked is on (UI-26).
//!
//! Privacy: the system sees titles and the first line of the notes it
//! finds, on the device, and only while the setting is on.

use crate::error::{Error, Result};
use crate::library::Library;
use crate::paths;
use crate::templates::setting_bool;
use crate::tree::{ItemKind, LibraryItem};

/// Synced: notes may be shown to the system assistant.
pub const SHOW_KEY: &str = "assistant.showNotes";
/// The file "Add a task" writes to, in the inbox folder.
pub const TASKS_FILE: &str = "Tasks.md";

/// A note as the system assistant sees it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AssistantNote {
    pub path: String,
    pub title: String,
    /// The first line of text (front matter and the title left out).
    pub first_line: String,
}

/// The first line worth showing: not front matter, not the `# title`,
/// not blank, Markdown marks left out.
pub fn first_line(text: &str) -> String {
    let mut lines = text.lines().peekable();
    if lines.peek().map(|l| l.trim_end()) == Some("---") {
        lines.next();
        for l in lines.by_ref() {
            if matches!(l.trim_end(), "---" | "...") {
                break;
            }
        }
    }
    for l in lines {
        let t = l.trim();
        if t.is_empty() || t.starts_with("# ") || t.starts_with("<!--") || t.starts_with("```") {
            continue;
        }
        let t = t
            .trim_start_matches('#')
            .trim_start_matches(['-', '*', '>'])
            .trim_start()
            .trim_start_matches("[ ] ")
            .trim_start_matches("[x] ")
            .trim();
        let clean: String = t.replace("**", "").replace("==", "").replace('`', "");
        let mut out: String = clean.chars().take(120).collect();
        if clean.chars().count() > 120 {
            out.push('…');
        }
        return out;
    }
    String::new()
}

/// A Markdown task line, `- [ ] text 📅 2026-12-01`, in the Tasks emoji
/// format Inkstead writes by default (Q-LRN-6).
pub fn task_line(text: &str, due: Option<&str>) -> String {
    let t = text.split_whitespace().collect::<Vec<_>>().join(" ");
    match due.map(str::trim).filter(|d| !d.is_empty()) {
        Some(d) => format!("- [ ] {t} 📅 {d}"),
        None => format!("- [ ] {t}"),
    }
}

impl Library {
    pub fn assistant_shows_notes(&self) -> bool {
        setting_bool(self, SHOW_KEY, true)
    }

    pub fn set_assistant_shows_notes(&self, on: bool) -> Result<()> {
        self.set_setting(SHOW_KEY, if on { "true" } else { "false" })
    }

    /// Never shown to the system: an encrypted note, a note in an
    /// encrypted folder, a locked notebook or anything inside one.
    pub fn hidden_from_assistant(&self, path: &str) -> bool {
        self.is_sealed(path)
    }

    fn assistant_note(&self, path: &str, title: &str, with_text: bool) -> AssistantNote {
        let text = if with_text && path.ends_with(".md") {
            std::fs::read_to_string(paths::fs_path(self.root(), path)).unwrap_or_default()
        } else {
            String::new()
        };
        AssistantNote {
            path: path.to_owned(),
            title: title.to_owned(),
            first_line: first_line(&text),
        }
    }

    /// Find notes (ORG-08 search): titles and first lines, best first.
    /// Nothing while the app is locked.
    pub fn assistant_find_notes(
        &self,
        query: &str,
        limit: u32,
        app_locked: bool,
    ) -> Result<Vec<AssistantNote>> {
        if app_locked {
            return Err(Error::Locked);
        }
        if !self.assistant_shows_notes() || query.trim().is_empty() {
            return Ok(Vec::new());
        }
        let hits = self.search(query, limit.saturating_mul(3).max(limit))?;
        Ok(hits
            .into_iter()
            .filter(|h| matches!(h.kind, ItemKind::Note | ItemKind::Notebook))
            .filter(|h| !self.hidden_from_assistant(&h.path))
            .take(limit as usize)
            .map(|h| self.assistant_note(&h.path, &h.title, true))
            .collect())
    }

    /// Open a note: checks it may be named, and gives it as the system
    /// shows it. The app asks to unlock first when app lock is on; while
    /// it is locked the note is named without its first line.
    pub fn assistant_open_note(&self, path: &str, app_locked: bool) -> Result<AssistantNote> {
        if !self.assistant_shows_notes() || self.hidden_from_assistant(path) {
            return Err(Error::NotFound(path.to_owned()));
        }
        let item = self.item(path)?;
        Ok(self.assistant_note(&item.path, &item.name, !app_locked))
    }

    /// New note: a quick capture in the inbox, with `text` when given.
    /// While the app is locked only when quick capture while locked is on.
    pub fn assistant_new_note(
        &self,
        text: &str,
        app_locked: bool,
        captures_while_locked: bool,
    ) -> Result<LibraryItem> {
        if app_locked && !captures_while_locked {
            return Err(Error::Locked);
        }
        let item = self.quick_capture("note", "assistant")?;
        if !text.trim().is_empty() {
            let body = text.trim().to_owned();
            self.edit_text(&item.path, |old| {
                let mut t = old.trim_end().to_owned();
                if !t.is_empty() {
                    t.push_str("\n\n");
                }
                t.push_str(&body);
                t.push('\n');
                Some(t)
            })?;
        }
        Ok(item)
    }

    /// Add to a note: `text` as a new paragraph at the end of a Markdown
    /// note. While the app is locked only when quick capture while locked
    /// is on.
    pub fn assistant_add_to_note(
        &self,
        path: &str,
        text: &str,
        app_locked: bool,
        captures_while_locked: bool,
    ) -> Result<()> {
        if app_locked && !captures_while_locked {
            return Err(Error::Locked);
        }
        if self.hidden_from_assistant(path) {
            return Err(Error::NotFound(path.to_owned()));
        }
        let rel = paths::normalize(path)?;
        if !rel.ends_with(".md") {
            return Err(Error::InvalidArgument(
                "text can be added to a Markdown note".into(),
            ));
        }
        let body = text.trim().to_owned();
        if body.is_empty() {
            return Err(Error::InvalidArgument("there is no text to add".into()));
        }
        self.edit_text(&rel, |old| {
            let mut t = old.trim_end().to_owned();
            if !t.is_empty() {
                t.push_str("\n\n");
            }
            t.push_str(&body);
            t.push('\n');
            Some(t)
        })?;
        Ok(())
    }

    /// Add a task: a task line in `Tasks.md` in the inbox folder, made
    /// when missing. `due` is `YYYY-MM-DD`. Returns the file's path. While
    /// the app is locked only when quick capture while locked is on.
    pub fn assistant_add_task(
        &self,
        text: &str,
        due: Option<&str>,
        app_locked: bool,
        captures_while_locked: bool,
    ) -> Result<String> {
        if app_locked && !captures_while_locked {
            return Err(Error::Locked);
        }
        if text.trim().is_empty() {
            return Err(Error::InvalidArgument("the task has no text".into()));
        }
        if let Some(d) = due.filter(|d| !d.trim().is_empty())
            && chrono::NaiveDate::parse_from_str(d.trim(), "%Y-%m-%d").is_err()
        {
            return Err(Error::InvalidArgument(format!("{d} is not a date")));
        }
        let folder = crate::templates::setting_str(self, "quickCapture.folder")
            .map(|f| f.trim().trim_matches('/').to_owned())
            .filter(|f| !f.is_empty())
            .unwrap_or_else(|| crate::capture::DEFAULT_FOLDER.to_owned());
        let folder = paths::normalize(&folder)?;
        if self.item(&folder).is_err() {
            self.create_folder(paths::parent(&folder), paths::name(&folder))?;
        }
        let file = paths::join(&folder, TASKS_FILE);
        let path = match self.item(&file) {
            Ok(i) => i.path,
            Err(_) => self.create_note(&folder, "Tasks")?.path,
        };
        let line = task_line(text, due);
        self.edit_text(&path, |old| {
            let mut t = old.trim_end().to_owned();
            if !t.is_empty() {
                t.push('\n');
            }
            t.push_str(&line);
            t.push('\n');
            Some(t)
        })?;
        Ok(path)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn library() -> (tempfile::TempDir, Library) {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        (dir, lib)
    }

    fn note(lib: &Library, title: &str, text: &str) -> String {
        let item = lib.create_note("", title).unwrap();
        let n = lib.open_note(&item.path).unwrap();
        n.set_text(text);
        n.save().unwrap();
        item.path
    }

    #[test]
    fn first_lines() {
        assert_eq!(
            first_line("---\ntags: [a]\n---\n# Cells\n\nThe **nucleus** holds DNA.\n"),
            "The nucleus holds DNA."
        );
        assert_eq!(first_line("- [ ] Buy milk\n"), "Buy milk");
        assert_eq!(first_line("# Only a title\n"), "");
        assert!(first_line(&"word ".repeat(60)).ends_with('…'));
        assert_eq!(
            task_line("  Call   Ana ", Some("2026-12-01")),
            "- [ ] Call Ana 📅 2026-12-01"
        );
        assert_eq!(task_line("Call Ana", None), "- [ ] Call Ana");
    }

    #[test]
    fn notes_are_found_with_their_first_line() {
        let (_d, lib) = library();
        note(
            &lib,
            "Cells",
            "# Cells\n\nMitochondria make energy for the cell.\n",
        );
        lib.reindex().unwrap();
        let found = lib.assistant_find_notes("mitochondria", 5, false).unwrap();
        assert_eq!(found.len(), 1, "{found:?}");
        assert_eq!(found[0].title, "Cells");
        assert_eq!(
            found[0].first_line,
            "Mitochondria make energy for the cell."
        );
        lib.set_assistant_shows_notes(false).unwrap();
        assert!(
            lib.assistant_find_notes("mitochondria", 5, false)
                .unwrap()
                .is_empty()
        );
        assert!(lib.assistant_open_note("Cells.md", false).is_err());
    }

    #[test]
    fn adding_to_a_note_and_the_lock() {
        let (_d, lib) = library();
        let path = note(&lib, "Lab", "# Lab\n\nFirst.\n");
        lib.assistant_add_to_note(&path, "Second.", false, false)
            .unwrap();
        let text = std::fs::read_to_string(lib.root().join(&path)).unwrap();
        assert_eq!(text, "# Lab\n\nFirst.\n\nSecond.\n");
        assert!(matches!(
            lib.assistant_add_to_note(&path, "x", true, false),
            Err(Error::Locked)
        ));
        lib.assistant_add_to_note(&path, "Third.", true, true)
            .unwrap();
        assert!(
            lib.assistant_add_to_note(&path, "  ", false, false)
                .is_err()
        );
        assert!(
            lib.assistant_add_to_note("Secret.md.age", "x", false, false)
                .is_err()
        );
        assert!(lib.hidden_from_assistant("Secret.md.age"));
        assert!(!lib.hidden_from_assistant(&path));
    }

    #[test]
    fn new_notes_and_tasks_go_to_the_inbox() {
        let (_d, lib) = library();
        let item = lib
            .assistant_new_note("Remember the microscope", false, false)
            .unwrap();
        assert!(item.path.starts_with("Inbox/"));
        let text = std::fs::read_to_string(lib.root().join(&item.path)).unwrap();
        assert!(text.trim_end().ends_with("Remember the microscope"));
        let tasks = lib
            .assistant_add_task("Call Ana", Some("2026-12-01"), false, false)
            .unwrap();
        lib.assistant_add_task("Buy slides", None, false, false)
            .unwrap();
        assert_eq!(tasks, "Inbox/Tasks.md");
        let text = std::fs::read_to_string(lib.root().join(&tasks)).unwrap();
        assert!(
            text.ends_with("- [ ] Call Ana 📅 2026-12-01\n- [ ] Buy slides\n"),
            "{text}"
        );
        assert!(
            lib.assistant_add_task("x", Some("tomorrow"), false, false)
                .is_err()
        );
        // The task list sees them.
        let all = lib.tasks(&Default::default()).unwrap();
        assert!(all.iter().any(|t| t.text.contains("Call Ana")), "{all:?}");
    }

    #[test]
    fn while_the_app_is_locked_nothing_is_read_and_writes_follow_quick_capture() {
        let (_d, lib) = library();
        let path = note(&lib, "Diary", "# Diary\n\nMet Sam at the clinic.\n");
        lib.reindex().unwrap();

        // Find notes finds nothing to show: no titles, no first lines.
        assert!(matches!(
            lib.assistant_find_notes("clinic", 5, true),
            Err(Error::Locked)
        ));
        assert_eq!(
            lib.assistant_find_notes("clinic", 5, false).unwrap().len(),
            1
        );
        // Open a note names it (the app asks to unlock), without its text.
        let open = lib.assistant_open_note(&path, true).unwrap();
        assert_eq!(open.title, "Diary");
        assert_eq!(open.first_line, "");
        assert_eq!(
            lib.assistant_open_note(&path, false).unwrap().first_line,
            "Met Sam at the clinic."
        );

        // New note and Add a task, like Add to a note: only with quick
        // capture while locked on.
        assert!(matches!(
            lib.assistant_new_note("x", true, false),
            Err(Error::Locked)
        ));
        assert!(matches!(
            lib.assistant_add_task("x", None, true, false),
            Err(Error::Locked)
        ));
        assert!(lib.item("Inbox").is_err(), "nothing was written");
        lib.assistant_new_note("Buy film", true, true).unwrap();
        lib.assistant_add_task("Call Ana", None, true, true)
            .unwrap();
    }
}
