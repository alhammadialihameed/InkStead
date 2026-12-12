// SPDX-License-Identifier: GPL-3.0-or-later
use super::*;

pub struct BaseSource {
    pub source: String,
    /// Empty for a source the query engine cannot parse.
    pub views: Vec<BaseView>,
}

pub struct DayPreview {
    pub note_path: Option<String>,
    pub locked: bool,
    pub excerpt: String,
    pub tasks: u32,
    pub events: u32,
    pub agenda: Vec<crate::tasks::AgendaItem>,
}

impl Library {
    /// Sources use the same path or path#index accepted by base_query.
    pub fn base_sources(&self) -> Result<Vec<BaseSource>> {
        let _guard = self.lock_tree();
        let tree = self.tree();
        let mut out = vec![];
        let mut add = |source: String, text: &str| {
            let views = parse_base(text)
                .map(|b| b.views.into_iter().map(|(v, _)| v).collect())
                .unwrap_or_default();
            out.push(BaseSource { source, views });
        };
        for s in self.walk("")? {
            let file = s.path.to_ascii_lowercase().ends_with(".base");
            if !file && s.kind != ItemKind::Note {
                continue;
            }
            let text = if let Some(id) = tree.id_at(&s.path) {
                self.note_snapshot(id, &s.path)?
            } else if crate::vault::is_encrypted_path(&s.path) || self.in_encrypted_folder(&s.path)
            {
                return Err(Error::Locked);
            } else {
                self.read_text(&s.path)?
            };
            if file {
                add(s.path, &text)
            } else {
                for (i, block) in base_blocks(&text).into_iter().enumerate() {
                    add(format!("{}#{i}", s.path), &block)
                }
            }
        }
        out.sort_by(|a, b| a.source.cmp(&b.source));
        Ok(out)
    }

    /// A 160-character excerpt and the first five agenda entries. Counts
    /// include entries beyond the preview. Agenda includes dated tasks.
    pub fn day_preview(&self, date: &str) -> Result<DayPreview> {
        let rel = paths::normalize(&self.daily_path(date)?)?;
        let (note_path, excerpt, locked) = {
            let _guard = self.lock_tree();
            let tree = self.tree();
            let sealed = format!("{rel}.age");
            let path = if tree.id_at(&sealed).is_some() {
                sealed
            } else {
                rel
            };
            let abs = paths::fs_path(self.root(), &path);
            if let Some(id) = tree.id_at(&path)
                && abs
                    .try_exists()
                    .map_err(|source| Error::Io { path: abs, source })?
            {
                match self.note_snapshot(id, &path) {
                    Ok(text) => {
                        let start = props::front_matter(&text).map_or(0, |(_, b)| b.end);
                        (
                            Some(path),
                            text[start..].trim().chars().take(160).collect(),
                            false,
                        )
                    }
                    Err(Error::Locked) => (None, String::new(), true),
                    Err(Error::NotFound(_)) => (None, String::new(), false),
                    Err(e) => return Err(e),
                }
            } else {
                (None, String::new(), false)
            }
        };
        let mut agenda = self.agenda(date, date)?;
        let events = agenda.iter().filter(|a| a.source == "calendar").count() as u32;
        let tasks = agenda.len() as u32 - events;
        agenda.truncate(5);
        Ok(DayPreview {
            note_path,
            locked,
            excerpt,
            tasks,
            events,
            agenda,
        })
    }
}
