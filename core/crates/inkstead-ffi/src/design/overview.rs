// SPDX-License-Identifier: GPL-3.0-or-later
use crate::{InkLibrary, InksteadError, knowledge::BaseView, tasks::AgendaItem};
#[derive(uniffi::Record)]
pub struct BaseSources {
    pub sources: Vec<BaseSource>,
    pub skipped_locked: u32,
    pub skipped_unreadable: u32,
}
#[derive(uniffi::Record)]
pub struct BaseSource {
    pub source: String,
    pub views: Vec<BaseView>,
}
#[derive(uniffi::Record)]
pub struct DayPreview {
    pub note_path: Option<String>,
    pub locked: bool,
    pub excerpt: String,
    pub tasks: u32,
    pub events: u32,
    pub agenda: Vec<AgendaItem>,
}
#[uniffi::export]
impl InkLibrary {
    pub fn base_sources(&self) -> Result<BaseSources, InksteadError> {
        self.with(|lib| {
            let result = lib.base_sources()?;
            Ok(BaseSources {
                skipped_locked: result.skipped_locked,
                skipped_unreadable: result.skipped_unreadable,
                sources: result
                    .sources
                    .into_iter()
                    .map(|s| BaseSource {
                        source: s.source,
                        views: s
                            .views
                            .into_iter()
                            .map(|v| BaseView {
                                name: v.name,
                                kind: v.kind,
                                group_by: v.group_by,
                            })
                            .collect(),
                    })
                    .collect(),
            })
        })
    }
    pub fn day_preview(&self, date: String) -> Result<DayPreview, InksteadError> {
        self.with(|lib| {
            let p = lib.day_preview(&date)?;
            Ok(DayPreview {
                note_path: p.note_path,
                locked: p.locked,
                excerpt: p.excerpt,
                tasks: p.tasks,
                events: p.events,
                agenda: p
                    .agenda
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
                    .collect(),
            })
        })
    }
}
#[test]
fn views_and_day() {
    let (_dir, lib) = super::library();
    let date = "2026-03-01".to_string();
    assert!(lib.day_preview(date.clone()).unwrap().note_path.is_none());
    assert!(lib.daily_note_dates("2026-03".into()).unwrap().is_empty());
    let path = lib.daily_note(date.clone()).unwrap().path;
    let note = lib.open_note(path.clone()).unwrap();
    note.set_text(
        "Plan\n- [ ] Read [due:: 2026-03-01]\n```base\nviews: [{type: list, name: Books}]\n```"
            .into(),
    );
    note.save().unwrap();
    lib.new_base("".into(), "All".into(), "".into()).unwrap();
    let sources = lib.base_sources().unwrap().sources;
    assert_eq!(sources.len(), 2);
    assert!(
        sources
            .iter()
            .any(|s| s.source == format!("{path}#0") && s.views[0].name == "Books")
    );
    lib.calendar_add("calendar.txt".into(), date.clone(), "09:00 Seminar".into())
        .unwrap();
    let preview = lib.day_preview(date).unwrap();
    assert_eq!(preview.note_path, Some(path));
    assert_eq!(preview.tasks, 1);
    assert_eq!(preview.events, 1);
    assert_eq!(preview.agenda.len(), 2);
    assert!(preview.excerpt.starts_with("Plan"));
}

#[test]
fn missing_daily_note_keeps_the_agenda() {
    let (dir, lib) = super::library();
    let date = "2026-03-01".to_string();
    let path = lib.daily_note(date.clone()).unwrap().path;
    let other = lib.create_note(String::new(), "Tasks".into()).unwrap();
    let note = lib.open_note(other.path).unwrap();
    note.set_text("- [ ] Read [due:: 2026-03-01]".into());
    note.save().unwrap();
    lib.calendar_add("calendar.txt".into(), date.clone(), "09:00 Seminar".into())
        .unwrap();
    std::fs::remove_file(dir.path().join(&path)).unwrap();
    let preview = lib.day_preview(date).unwrap();
    assert!(!preview.locked);
    assert!(preview.note_path.is_none() && preview.excerpt.is_empty());
    assert_eq!(
        (preview.events, preview.tasks, preview.agenda.len()),
        (1, 1, 2)
    );
    assert!(!dir.path().join(path).exists());
}

#[test]
fn refresh_sources_after_live_and_external_edits() {
    let (dir, lib) = super::library();
    let path = lib.create_note(String::new(), "Views".into()).unwrap().path;
    let scan = || lib.base_sources().unwrap().sources;
    assert!(scan().is_empty());
    let note = lib.open_note(path.clone()).unwrap();
    note.set_text("```base\nviews: [{name: Draft}]\n```".into());
    assert_eq!(scan()[0].views[0].name, "Draft");
    note.save().unwrap();
    drop(note);
    assert_eq!(scan()[0].views[0].name, "Draft");
    std::fs::write(dir.path().join(path), "No more views").unwrap();
    assert!(scan().is_empty());
}
