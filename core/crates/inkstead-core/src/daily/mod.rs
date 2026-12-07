// SPDX-License-Identifier: GPL-3.0-or-later

//! Daily notes (MD-12).
//!
//! A daily note is `<folder>/<date in the daily format>.md`, made from the
//! daily template the first time it is opened. Two devices that open the
//! same day offline both create it, so creation has to merge cleanly:
//!
//! - the item id and the document id are derived from the library id and
//!   the path (a ULID-shaped hash), so both devices make the same item;
//! - the first content is one Yrs update written with client id 0, built
//!   only from the date (no clock time, clipboard or questions), so both
//!   devices make the same update and the template text appears once;
//! - missing folders on the way get derived ids the same way.

use chrono::{Datelike, Duration, NaiveDate, TimeZone};
use yrs::updates::decoder::Decode;
use yrs::{Any, Doc, GetString, Map, OffsetKind, Options, ReadTxn, StateVector, Text, Transact};

use crate::crdt::{DocState, SCHEMA, origin};
use crate::doc::note::{Note, note_doc_id};
use crate::error::{Error, IoContext, Result};
use crate::ids::ItemId;
use crate::library::{ChangeKind, Library};
use crate::paths;
use crate::templates::format::Locale;
use crate::templates::{Expand, expand, local_time, obsidian, setting_json, setting_str};
use crate::tree::{ItemKind, LibraryItem};

mod lines;
pub(crate) use lines::separate_joined_lines;

/// The folder for daily notes in a library that is not a vault.
pub const DEFAULT_FOLDER: &str = "Daily notes";
/// The default name format (Moment tokens).
pub const DEFAULT_FORMAT: &str = "YYYY-MM-DD";

/// Where daily notes go and how they start.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DailySettings {
    pub folder: String,
    pub format: String,
    /// Item path of the template, `""` for none.
    pub template: String,
    /// Hours after midnight before which "today" is still the day before.
    pub day_start: u32,
    pub lang: String,
}

/// The item id derived from a library id and an item path.
pub fn derived_id(library_id: &str, rel: &str) -> ItemId {
    let mut h = blake3::Hasher::new();
    h.update(b"inkstead derived item id\0");
    h.update(library_id.as_bytes());
    h.update(b"\0");
    h.update(rel.as_bytes());
    let digest = h.finalize();
    let mut bytes = [0u8; 16];
    bytes.copy_from_slice(&digest.as_bytes()[..16]);
    let ulid = ulid::Ulid::from_bytes(bytes);
    match ItemId::parse(&format!("i-{ulid}")) {
        Ok(id) => id,
        Err(_) => ItemId::generate(),
    }
}

/// The first update of a daily note: `meta.schema` and the body, written by
/// client 0. The same text always gives the same bytes.
pub(crate) fn initial_update(text: &str) -> Vec<u8> {
    let doc = Doc::with_options(Options {
        client_id: yrs::block::ClientID::new(0),
        offset_kind: OffsetKind::Utf16,
        ..Options::default()
    });
    let body = doc.get_or_insert_text("body");
    let meta = doc.get_or_insert_map("meta");
    {
        let mut txn = doc.transact_mut();
        meta.insert(&mut txn, "schema", Any::from(SCHEMA));
        if !text.is_empty() {
            body.insert(&mut txn, 0, text);
        }
    }
    let txn = doc.transact();
    debug_assert_eq!(body.get_string(&txn), text);
    txn.encode_state_as_update_v1(&StateVector::default())
}

fn date_of(text: &str) -> Result<NaiveDate> {
    NaiveDate::parse_from_str(text.trim(), "%Y-%m-%d")
        .map_err(|_| Error::InvalidArgument(format!("{text:?} is not a date (YYYY-MM-DD)")))
}

impl Library {
    /// The daily note settings: an Obsidian vault's `daily-notes.json`
    /// while it is followed, otherwise `daily.*`.
    pub fn daily_settings(&self) -> DailySettings {
        let vault = if self.follows_obsidian() {
            obsidian::daily(self.root())
        } else {
            None
        };
        let day_start = match setting_json(self, "daily.dayStart") {
            Some(serde_json::Value::Number(n)) => n.as_u64().unwrap_or(0).min(12) as u32,
            _ => 0,
        };
        let lang = setting_str(self, "daily.lang").unwrap_or_else(|| "en".to_owned());
        let template = |t: String| {
            let t = obsidian::folder_path(&t);
            if t.is_empty() || t.ends_with(".md") {
                t
            } else {
                format!("{t}.md")
            }
        };
        match vault {
            Some(v) => DailySettings {
                folder: v.folder,
                format: v.format,
                template: template(v.template),
                day_start,
                lang,
            },
            None => DailySettings {
                folder: setting_str(self, "daily.folder")
                    .map(|f| obsidian::folder_path(&f))
                    .unwrap_or_else(|| DEFAULT_FOLDER.to_owned()),
                format: setting_str(self, "daily.format")
                    .filter(|f| !f.trim().is_empty())
                    .unwrap_or_else(|| DEFAULT_FORMAT.to_owned()),
                template: template(setting_str(self, "daily.template").unwrap_or_default()),
                day_start,
                lang,
            },
        }
    }

    pub(crate) fn daily_locale(&self, s: &DailySettings) -> Locale {
        self.template_locale(&s.lang)
    }

    /// Today's date for daily notes, `YYYY-MM-DD`.
    pub fn daily_today(&self) -> String {
        let s = self.daily_settings();
        let now = local_time(0) - Duration::hours(i64::from(s.day_start));
        now.date_naive().format("%Y-%m-%d").to_string()
    }

    /// The item path of the daily note of `date`.
    pub fn daily_path(&self, date: &str) -> Result<String> {
        let s = self.daily_settings();
        let day = date_of(date)?;
        Ok(self.daily_path_with(&s, day))
    }

    fn daily_path_with(&self, s: &DailySettings, day: NaiveDate) -> String {
        let midnight = local_midnight(day);
        let name = crate::templates::format::format(&s.format, &midnight, self.daily_locale(s));
        let name = name
            .split('/')
            .map(crate::util::safe_file_stem)
            .collect::<Vec<_>>()
            .join("/");
        paths::join(&s.folder, &format!("{name}.md"))
    }

    /// Opens or creates the daily note of `date` (`YYYY-MM-DD`, `""` for
    /// today) and returns it.
    pub fn daily_note(&self, date: &str) -> Result<LibraryItem> {
        let date = if date.trim().is_empty() {
            self.daily_today()
        } else {
            date.trim().to_owned()
        };
        let s = self.daily_settings();
        let day = date_of(&date)?;
        let rel = paths::normalize(&self.daily_path_with(&s, day))?;
        self.open_or_create_derived_note(&rel, || self.daily_text(&s, day, &rel))
    }

    /// Creates a deterministic note directly in the form required by the document's protection.
    pub(crate) fn open_or_create_derived_note(
        &self,
        rel: &str,
        text: impl FnOnce() -> String,
    ) -> Result<LibraryItem> {
        let encrypted_path = format!("{rel}{}", crate::vault::ENCRYPTED_EXT);
        let existing = || self.item(&encrypted_path).or_else(|_| self.item(rel));
        let guard = self.lock_tree();
        if let Ok(item) = existing() {
            return Ok(item);
        }
        // Another device may already have registered the note and only the file is missing.
        if self.tree().id_at(rel).is_some() || self.tree().id_at(&encrypted_path).is_some() {
            let _ = self.apply_tree(&Default::default());
            if let Ok(item) = existing() {
                return Ok(item);
            }
        }
        self.make_derived_folders(paths::parent(rel))?;
        let id = derived_id(self.id(), rel);
        let doc = note_doc_id(&id);
        let vault = self.log().vault();
        if self.in_encrypted_folder(rel) {
            vault.add_sealed(id.as_str());
        }
        let rel = match self.log().protection(&doc, true)? {
            crate::crdt::log::Protection::Plain => rel,
            crate::crdt::log::Protection::Sealed if vault.is_unlocked() => {
                if self.manifest.entry(&id).is_none() {
                    crate::vault::marks::mark_sealed(self.log(), &[id.as_str()])?;
                }
                &encrypted_path
            }
            _ => return Err(Error::Locked),
        };
        let state = DocState::load(self.log(), doc.clone(), |doc| {
            doc.get_or_insert_text("body");
            doc.get_or_insert_map("meta");
        })?;
        let update =
            yrs::Update::decode_v1(&initial_update(&text())).map_err(|error| Error::Crdt {
                doc: doc.clone(),
                message: format!("cannot decode the first update: {error}"),
            })?;
        state
            .doc
            .transact_mut_with(origin::IMPORT)
            .apply_update(update)
            .map_err(|error| Error::Crdt {
                doc: doc.clone(),
                message: format!("cannot apply the first update: {error}"),
            })?;
        state.flush(self.log())?;
        let abs = paths::fs_path(self.root(), rel);
        let note = Note::open(
            std::sync::Arc::clone(self.log()),
            doc,
            rel.to_owned(),
            abs,
            self.save_hook(),
        )?;
        note.save()?;
        self.register_new_with_id(rel, ItemKind::Note, &id)?;
        drop(guard);
        self.index_refresh(&[rel]);
        self.notify(ChangeKind::Tree, None);
        self.item(rel)
    }

    /// Makes the folders on the way to `folder` with derived ids.
    pub(crate) fn make_derived_folders(&self, folder: &str) -> Result<()> {
        if folder.is_empty() {
            return Ok(());
        }
        let mut path = String::new();
        for part in folder.split('/') {
            path = paths::join(&path, part);
            let abs = paths::fs_path(self.root(), &path);
            if abs.is_dir() {
                if self.tree().id_at(&path).is_none() {
                    // A folder made outside Inkstead: read it in.
                    let _ = self.id_locked(&path);
                }
                continue;
            }
            std::fs::create_dir_all(&abs).at(&abs)?;
            let id = match self.tree().id_at(&path) {
                Some(id) => id.clone(),
                None => derived_id(self.id(), &path),
            };
            self.register_new_with_id(&path, ItemKind::Folder, &id)?;
        }
        Ok(())
    }

    /// The first text of a daily note: the template filled in from the
    /// date only, or nothing.
    fn daily_text(&self, s: &DailySettings, day: NaiveDate, rel: &str) -> String {
        if s.template.is_empty() {
            return String::new();
        }
        let Ok(template) = self.read_text(&s.template) else {
            return String::new();
        };
        let none = std::collections::HashMap::new();
        let name = paths::name(rel);
        let title = name.strip_suffix(".md").unwrap_or(name);
        let settings = self.template_settings();
        expand(
            &template,
            &Expand {
                title,
                folder: paths::parent(rel),
                now: local_midnight(day),
                locale: self.daily_locale(s),
                clipboard: "",
                answers: &none,
                date_format: &s.format,
                time_format: &settings.time_format,
                deterministic: true,
            },
        )
        .text
    }

    /// Every daily note, by date, oldest first.
    fn daily_notes(&self, s: &DailySettings) -> Vec<(NaiveDate, String)> {
        let folder = &s.folder;
        if !folder.is_empty() && self.item(folder).is_err() {
            return Vec::new();
        }
        let locale = self.daily_locale(s);
        let mut out: Vec<(NaiveDate, String)> = self
            .walk(folder)
            .unwrap_or_default()
            .into_iter()
            .filter(|x| x.kind == ItemKind::Note)
            .filter_map(|x| {
                let day = daily_note_date(&x.path, s, locale)?;
                Some((day, x.path))
            })
            .collect();
        out.sort();
        out
    }

    /// The days of `month` (`YYYY-MM`) that have a daily note, as
    /// `YYYY-MM-DD`.
    pub fn daily_note_dates(&self, month: &str) -> Result<Vec<String>> {
        let first = date_of(&format!("{}-01", month.trim()))?;
        let s = self.daily_settings();
        let mut out: Vec<String> = self
            .daily_notes(&s)
            .into_iter()
            .filter(|(d, _)| d.year() == first.year() && d.month() == first.month())
            .map(|(d, _)| d.format("%Y-%m-%d").to_string())
            .collect();
        out.dedup();
        Ok(out)
    }

    /// The daily note `step` notes after (or, negative, before) the one at
    /// `path`, skipping days without a note. `None` at either end.
    pub fn adjacent_daily(&self, path: &str, step: i32) -> Result<Option<LibraryItem>> {
        let rel = paths::normalize(path)?;
        let s = self.daily_settings();
        let notes = self.daily_notes(&s);
        let here = match notes.iter().position(|(_, p)| *p == rel) {
            Some(i) => i as i64,
            None => {
                // Not a daily note: count from the date in its name.
                let name = paths::name(&rel);
                let stem = name.strip_suffix(".md").unwrap_or(name);
                let Some(day) =
                    crate::templates::parse_date(stem, &s.format, self.daily_locale(&s))
                        .or_else(|| NaiveDate::parse_from_str(stem, "%Y-%m-%d").ok())
                else {
                    return Ok(None);
                };
                let after = notes
                    .iter()
                    .position(|(d, _)| *d > day)
                    .unwrap_or(notes.len());
                if step > 0 {
                    after as i64 - 1
                } else {
                    after as i64
                }
            }
        };
        let target = here + i64::from(step);
        if step == 0 || target < 0 || target >= notes.len() as i64 {
            return Ok(None);
        }
        Ok(self.item(&notes[target as usize].1).ok())
    }
}

/// Parses the date of `path` when it matches the library's daily note folder
/// and date format.
pub(crate) fn daily_note_date(path: &str, s: &DailySettings, locale: Locale) -> Option<NaiveDate> {
    let folder = s.folder.as_str();
    let inner = if folder.is_empty() {
        path
    } else {
        path.strip_prefix(folder)?.strip_prefix('/')?
    };
    let stem = inner
        .strip_suffix(".md.age")
        .or_else(|| inner.strip_suffix(".md"))?;
    crate::templates::parse_date(stem, &s.format, locale)
}

fn local_midnight(day: NaiveDate) -> chrono::DateTime<chrono::FixedOffset> {
    let offset = *local_time(0).offset();
    let naive = day.and_hms_opt(0, 0, 0).unwrap_or_default();
    offset
        .from_local_datetime(&naive)
        .single()
        .unwrap_or_else(|| offset.from_utc_datetime(&naive))
}

#[cfg(test)]
mod tests;
