// SPDX-License-Identifier: GPL-3.0-or-later
use super::*;

#[derive(Default)]
pub struct BaseSources {
    pub sources: Vec<BaseSource>,
    pub skipped_locked: u32,
    pub skipped_unreadable: u32,
}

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
    pub fn base_sources(&self) -> Result<BaseSources> {
        let _guard = self.lock_tree();
        let tree = self.tree();
        // Resolve protection once under the tree lock. Refreshing the log
        // separately for every note dominates the first scan.
        let mut files = self.walk("")?;
        files
            .retain(|s| s.kind == ItemKind::Note || s.path.to_ascii_lowercase().ends_with(".base"));
        let known: Vec<_> = files
            .iter()
            .filter_map(|s| {
                tree.id_at(&s.path)
                    .map(|id| (s.path.as_str(), crate::doc::note::note_doc_id(id)))
            })
            .collect();
        let decisions = self
            .log()
            .classified_protections(known.iter().map(|(_, doc)| doc.as_str()))?;
        let protection: HashMap<_, _> = known
            .into_iter()
            .map(|(path, _)| path)
            .zip(decisions)
            .collect();
        let mut result = BaseSources::default();
        let mut add = |source: String, text: &str| {
            let views = parse_base(text)
                .map(|b| b.views.into_iter().map(|(v, _)| v).collect())
                .unwrap_or_default();
            result.sources.push(BaseSource { source, views });
        };
        // Keep only stamps of plain notes without base blocks. Never retain
        // text or view names. A live editor takes precedence over the file.
        let mut cache = self
            .notes_without_bases
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        let mut next = HashMap::new();
        for s in &files {
            let file = s.kind != ItemKind::Note;
            let state = protection.get(s.path.as_str()).copied();
            let encrypted =
                crate::vault::is_encrypted_path(&s.path) || self.in_encrypted_folder(&s.path);
            let stamp = if !file
                && !encrypted
                && state.is_none_or(|p| p == crate::crdt::log::Protection::Plain)
                && self.open_note_if_live(&s.path).is_none()
            {
                std::fs::metadata(paths::fs_path(self.root(), &s.path))
                    .ok()
                    .and_then(|m| Some((m.modified().ok()?, m.len())))
            } else {
                None
            };
            if let Some(stamp) = stamp
                && cache.get(&s.path) == Some(&stamp)
            {
                next.insert(s.path.clone(), stamp);
                continue;
            }
            let read = if let Some(state) = state {
                self.classified_note_snapshot(state, &s.path)
            } else if encrypted {
                Err(Error::Locked)
            } else {
                self.read_text(&s.path)
            };
            let text = match read {
                Ok(text) => text,
                Err(Error::Locked) => {
                    result.skipped_locked += 1;
                    continue;
                }
                Err(_) => {
                    result.skipped_unreadable += 1;
                    continue;
                }
            };
            if file {
                add(s.path.clone(), &text)
            } else {
                let blocks = if text.as_bytes().contains(&b'`') || text.as_bytes().contains(&b'~') {
                    base_blocks(&text)
                } else {
                    Vec::new()
                };
                if blocks.is_empty()
                    && let Some(stamp) = stamp
                {
                    next.insert(s.path.clone(), stamp);
                    continue;
                }
                for (i, block) in blocks.into_iter().enumerate() {
                    add(format!("{}#{i}", s.path), &block)
                }
            }
        }
        *cache = next;
        result.sources.sort_by(|a, b| a.source.cmp(&b.source));
        Ok(result)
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
