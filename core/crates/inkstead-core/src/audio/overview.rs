// SPDX-License-Identifier: GPL-3.0-or-later

use std::{
    collections::{HashMap, HashSet},
    fs,
    path::{Path, PathBuf},
};

use super::{DIR, Recording, is_recording_id, pcm::Peaks};
use crate::{
    crdt::log::{FileStamp, Protection},
    doc::{note::note_doc_id, notebook::book_doc_id},
    error::Result,
    library::Library,
    paths,
    speech::{self, sidecar, voice, voicefile},
    tree::ItemKind,
    vault::{self, files},
};

const BARS: usize = 32;

#[derive(Default)]
pub struct RecordingPage {
    pub rows: Vec<RecordingRow>,
    pub total: u64,
    /// Protected containers at scan time, plus rows invalidated during sampling.
    pub skipped_locked: u32,
    pub skipped_unreadable: u32,
}

pub struct RecordingRow {
    pub path: String,
    pub owner: String,
    pub id: String,
    pub title: String,
    pub started_ms: i64,
    pub duration_ms: u64,
    pub has_transcript: bool,
    pub local: bool,
    pub waveform: Option<Vec<u8>>,
}

fn regular(path: &Path) -> bool {
    path.symlink_metadata().is_ok_and(|m| m.is_file())
}

fn directory(path: &Path) -> bool {
    path.symlink_metadata().is_ok_and(|m| m.is_dir())
}

#[derive(PartialEq, Eq)]
struct Source {
    doc: Option<String>,
    metadata: FileStamp,
    path: PathBuf,
    audio: Option<FileStamp>,
}

impl Source {
    fn cache_key(&self) -> Option<String> {
        let audio = self.audio.as_ref()?;
        if audio.is_empty() {
            return None;
        }
        let stamp = serde_json::to_vec(audio).ok()?;
        let mut hash = blake3::Hasher::new();
        hash.update(self.path.as_os_str().as_encoded_bytes());
        hash.update(&stamp);
        Some(format!("wave32:{}", hash.finalize()))
    }
}

impl Library {
    /// Build the page under the tree lock, then request short mono windows
    /// without holding the lock. Revalidate each source before sampling and
    /// before publishing any rows or caching their waveforms.
    pub fn recordings_overview(
        &self,
        offset: u64,
        limit: u32,
        mut decode: impl FnMut(&Path, u32) -> Vec<Vec<f32>>,
    ) -> Result<RecordingPage> {
        let guard = self.lock_tree();
        let mut page = self.recording_rows(offset, limit)?;
        let mut pending = Vec::with_capacity(page.rows.len());
        for mut row in std::mem::take(&mut page.rows) {
            let Some(source) = self.plain_source(&row) else {
                page.skipped_locked += 1;
                page.total -= 1;
                continue;
            };
            row.local = source.audio.is_some();
            let missing_key = source.cache_key().filter(|key| {
                row.waveform = self.cache.get(key).filter(|v| v.len() == BARS);
                row.waveform.is_none()
            });
            pending.push((row, source, missing_key));
        }
        drop(guard);

        pending.retain_mut(|(row, source, missing_key)| {
            if missing_key.is_none() {
                return true;
            }
            {
                let _guard = self.lock_tree();
                if self.plain_source(row).as_ref() != Some(source) {
                    page.skipped_locked += 1;
                    page.total -= 1;
                    return false;
                }
            }
            row.waveform = waveform(decode(&source.path, BARS as u32));
            true
        });

        // A later callback may have protected an earlier row, even a cache hit.
        let _guard = self.lock_tree();
        for (mut row, source, key) in pending {
            if self.plain_source(&row).as_ref() != Some(&source) {
                page.skipped_locked += 1;
                page.total -= 1;
                continue;
            }
            if let (Some(key), Some(bytes)) = (key, &row.waveform) {
                let _ = self.cache.set(&key, bytes);
            }
            row.has_transcript |= regular(&sidecar::paths_for(&source.path).0);
            page.rows.push(row);
        }
        Ok(page)
    }

    /// Called only under the tree lock. An absent audio blob is allowed for
    /// remote rows. Reject links and sealed siblings, and track both the
    /// owner metadata and audio so replacements invalidate the snapshot.
    fn plain_source(&self, row: &RecordingRow) -> Option<Source> {
        let path = paths::fs_path(self.root(), &row.path);
        let owner = paths::fs_path(self.root(), &row.owner);
        let vault = self.log().vault();
        if self.encryption_setting_unreadable()
            || self.in_encrypted_folder(&row.owner)
            || self.in_encrypted_folder(&row.path)
            || vault.in_sealed_dir(&path)
            || vault::is_encrypted_path(&row.owner)
            || files::age_path(&path).try_exists().ok()?
            || !self.real_directory(owner.parent()?)
        {
            return None;
        }
        let (doc, metadata) =
            if paths::parent(&row.path) == paths::join(voice::VOICE_DIR, voice::AUDIO_DIR) {
                (self.tree().id_at(&row.owner).map(note_doc_id), owner)
            } else {
                let id = self.notebook_id_at(&row.owner)?;
                if vault.is_locked_book(&id)
                    || !directory(&owner)
                    || files::has_sealed_book_file(&owner)
                {
                    return None;
                }
                (Some(format!("book:{id}")), path.with_extension("json"))
            };
        if let Some(doc) = &doc
            && self.log().protection(doc, true).ok()? != Protection::Plain
        {
            return None;
        }
        let parent = path.parent()?;
        if parent.try_exists().ok()? && !self.real_directory(parent) {
            return None;
        }
        if !regular(&metadata) || files::age_path(&metadata).try_exists().ok()? {
            return None;
        }
        let audio = match path.symlink_metadata() {
            Ok(m) if m.is_file() => Some(FileStamp::from_path(&path).ok()?),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => None,
            _ => return None,
        };
        Some(Source {
            doc,
            metadata: FileStamp::from_path(&metadata).ok()?,
            path,
            audio,
        })
    }

    fn recording_rows(&self, offset: u64, limit: u32) -> Result<RecordingPage> {
        let mut page = RecordingPage::default();
        let books = self.notebook_dirs();
        let docs: Vec<_> = books.iter().map(|(id, _, _)| book_doc_id(id)).collect();
        let states = self
            .log()
            .classified_protections(docs.iter().map(String::as_str))?;
        let vault = self.log().vault();
        for ((id, owner, dir), state) in books.into_iter().zip(states) {
            if state != Protection::Plain
                || vault.is_locked_book(id.as_str())
                || self.in_encrypted_folder(&owner)
                || files::has_sealed_book_file(&dir)
                || vault.in_sealed_dir(&dir)
                || self.encryption_setting_unreadable()
            {
                page.skipped_locked += 1;
                continue;
            }
            if !self.real_directory(&dir) {
                page.skipped_unreadable += 1;
                continue;
            }
            let audio = dir.join(DIR);
            if !directory(&audio) {
                continue;
            }
            let Ok(entries) = fs::read_dir(&audio) else {
                page.skipped_unreadable += 1;
                continue;
            };
            for entry in entries.flatten() {
                let file = entry.path();
                let Some(key) = file
                    .file_name()
                    .and_then(|n| n.to_str())
                    .and_then(|s| s.strip_suffix(".json"))
                    .filter(|s| is_recording_id(s))
                else {
                    continue;
                };
                if !regular(&file) || files::age_path(&file).exists() {
                    page.skipped_unreadable += 1;
                    continue;
                }
                let Some(r) = fs::read(&file)
                    .ok()
                    .and_then(|b| Recording::parse(&b, &file).ok())
                    .filter(|r| r.id == key)
                else {
                    page.skipped_unreadable += 1;
                    continue;
                };
                if files::age_path(&audio.join(&r.file)).exists() {
                    page.skipped_locked += 1;
                    continue;
                }
                page.rows.push(RecordingRow {
                    path: format!("{owner}/{DIR}/{}", r.file),
                    owner: owner.clone(),
                    id: r.id,
                    title: r.title,
                    started_ms: voice::parse_at(&r.started),
                    duration_ms: r.duration_ms,
                    has_transcript: false,
                    local: false,
                    waveform: None,
                });
            }
        }
        self.voice_rows(&mut page)?;
        page.rows.sort_by(|a, b| {
            b.started_ms
                .cmp(&a.started_ms)
                .then_with(|| a.path.cmp(&b.path))
                .then_with(|| a.owner.cmp(&b.owner))
                .then_with(|| a.id.cmp(&b.id))
        });
        page.total = page.rows.len() as u64;
        page.rows = page
            .rows
            .into_iter()
            .skip(offset.min(page.total) as usize)
            .take(limit.min(100) as usize)
            .collect();
        Ok(page)
    }

    fn real_directory(&self, dir: &Path) -> bool {
        dir.starts_with(self.root())
            && dir
                .ancestors()
                .take_while(|p| *p != self.root())
                .all(directory)
    }

    fn voice_rows(&self, page: &mut RecordingPage) -> Result<()> {
        let folder = self.root().join(voice::VOICE_DIR);
        if !directory(&folder) {
            return Ok(());
        }
        let tree = self.tree();
        let mut notes = self.read_folder(voice::VOICE_DIR)?;
        notes.retain(|(_, _, kind)| *kind == ItemKind::Note);
        // A message copied between conversations still describes one file.
        notes.sort_by(|a, b| a.0.cmp(&b.0));
        let known: Vec<_> = notes
            .iter()
            .filter_map(|(path, _, _)| tree.id_at(path).map(|id| (path.as_str(), note_doc_id(id))))
            .collect();
        let states = self
            .log()
            .classified_protections(known.iter().map(|(_, doc)| doc.as_str()))?;
        let protection: HashMap<_, _> = known
            .into_iter()
            .map(|(path, _)| path)
            .zip(states)
            .collect();
        let mut seen = HashSet::new();
        let audio_dir = paths::join(voice::VOICE_DIR, voice::AUDIO_DIR);
        for (owner, file, _) in &notes {
            let name = paths::name(owner);
            if protection
                .get(owner.as_str())
                .is_some_and(|p| *p != Protection::Plain)
                || vault::is_encrypted_path(owner)
                || self.in_encrypted_folder(owner)
                || self.encryption_setting_unreadable()
                || files::age_path(file).exists()
            {
                page.skipped_locked += 1;
                continue;
            }
            let Ok(text) = self.read_text(owner) else {
                page.skipped_unreadable += 1;
                continue;
            };
            for block in voicefile::parse(&text) {
                let Some(m) = Self::voice_block(owner, &block) else {
                    continue;
                };
                let Some(path) = m.audio else { continue };
                if paths::parent(&path) != audio_dir
                    || !speech::is_recording_path(&path)
                    || !seen.insert(path.clone())
                {
                    continue;
                }
                if self.in_encrypted_folder(&path)
                    || files::age_path(&self.root().join(&path)).exists()
                {
                    page.skipped_locked += 1;
                    continue;
                }
                page.rows.push(RecordingRow {
                    path,
                    owner: owner.clone(),
                    id: m.id,
                    title: if m.heading.is_empty() {
                        name.trim_end_matches(".md").to_owned()
                    } else {
                        m.heading
                    },
                    started_ms: m.at_ms,
                    duration_ms: m.duration_ms,
                    has_transcript: !m.text.trim().is_empty(),
                    local: false,
                    waveform: None,
                });
            }
        }
        Ok(())
    }
}

fn waveform(windows: Vec<Vec<f32>>) -> Option<Vec<u8>> {
    if windows.len() != BARS || windows.iter().all(Vec::is_empty) {
        return None;
    }
    let mut peaks = Peaks::new();
    for (i, samples) in windows.iter().enumerate() {
        if samples.len() > 2048 || samples.iter().any(|s| !s.is_finite()) {
            return None;
        }
        peaks.add(i as i64, samples);
    }
    let bytes: Vec<_> = peaks
        .bars(BARS, BARS as i64)
        .iter()
        .map(|v| (v * 255.).round() as u8)
        .collect();
    Some(bytes)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::library::OpenOptions;
    use std::time::Instant;

    fn library() -> (tempfile::TempDir, Library) {
        let d = tempfile::tempdir().unwrap();
        let lib = Library::open_with(
            d.path().join("notes"),
            OpenOptions {
                app_data_dir: Some(d.path().join("private")),
                ..Default::default()
            },
        )
        .unwrap();
        (d, lib)
    }

    fn book(lib: &Library, count: i64) -> String {
        let owner = lib.create_notebook_in("", "Lecture").unwrap().path;
        let dir = lib.root().join(&owner).join(DIR);
        fs::create_dir_all(&dir).unwrap();
        for i in 0..count {
            let mut r = Recording::new(super::super::new_id(), "Lecture", 64000, i);
            r.duration_ms = 5000;
            fs::write(dir.join(format!("{}.json", r.id)), r.to_json()).unwrap();
            fs::write(dir.join(r.file), [1, 2, 3]).unwrap();
        }
        owner
    }

    fn silent(_: &Path, _: u32) -> Vec<Vec<f32>> {
        panic!("unexpected decoder call")
    }

    fn voice(lib: &Library) -> String {
        let path = lib.voice_inbox().unwrap();
        let note = lib.open_note(&path).unwrap();
        note.set_text("<!-- inkstead:voice id=v_1 at=2026-10-25T09:14:02.120Z dur=42.3 -->\n### Morning\n![[audio/morning.m4a]]\n\nTranscript\n");
        note.save().unwrap();
        path
    }

    #[test]
    fn empty_missing_and_mixed_recordings() {
        let (_d, lib) = library();
        let start = Instant::now();
        assert_eq!(lib.recordings_overview(0, 10, silent).unwrap().total, 0);
        eprintln!("empty {:?}", start.elapsed());
        assert!(!lib.root().join(voice::VOICE_DIR).exists());
        voice(&lib);
        let start = Instant::now();
        let page = lib.recordings_overview(0, 10, silent).unwrap();
        eprintln!("missing audio {:?}", start.elapsed());
        assert_eq!(page.total, 1);
        let r = &page.rows[0];
        assert!(!r.local && r.waveform.is_none() && r.has_transcript);
        assert_eq!((&*r.title, r.duration_ms), ("Morning", 42300));
        book(&lib, 1);
        let page = lib
            .recordings_overview(0, 10, |_, n| vec![vec![0.5]; n as usize])
            .unwrap();
        assert_eq!(page.total, 2);
        let r = &page.rows[1];
        assert!(r.local && !r.has_transcript);
        assert_eq!(r.waveform.as_deref(), Some([255; BARS].as_slice()));
        let path = lib.root().join(&r.path);
        fs::write(path.with_extension("vtt"), "WEBVTT\n").unwrap();
        assert!(lib.recordings_overview(1, 1, silent).unwrap().rows[0].has_transcript);
        fs::write(path, [4, 5]).unwrap();
        let page = lib.recordings_overview(1, 1, |_, _| vec![]).unwrap();
        assert!(page.rows[0].waveform.is_none());
    }

    #[test]
    fn encrypted_sources_never_reach_sampler_even_with_a_grant() {
        let (_d, lib) = library();
        let path = book(&lib, 1);
        let note = voice(&lib);
        lib.set_up_encryption("correct horse battery staple", false)
            .unwrap();
        lib.encrypt_item(&note).unwrap();
        lib.lock_notebook(&path).unwrap();
        lib.grant_notebook(&path).unwrap();
        for locked in [false, true] {
            if locked {
                lib.lock_encryption().unwrap();
            }
            let start = Instant::now();
            let page = lib.recordings_overview(0, 10, silent).unwrap();
            eprintln!("locked={locked} {:?}", start.elapsed());
            assert!(page.rows.is_empty());
            assert_eq!((page.total, page.skipped_locked), (0, 2));
        }
    }

    #[test]
    fn decoder_runs_without_the_tree_lock() {
        let (_d, lib) = library();
        book(&lib, 1);
        let page = lib
            .recordings_overview(0, 1, |_, count| {
                assert!(!lib.tree_is_locked());
                vec![vec![0.4]; count as usize]
            })
            .unwrap();
        assert!(page.rows[0].waveform.is_some());
    }

    fn cached_waves(lib: &Library) -> u32 {
        lib.cache
            .conn()
            .query_row(
                "SELECT count(*) FROM meta WHERE key LIKE 'wave32:%'",
                [],
                |row| row.get(0),
            )
            .unwrap()
    }

    #[test]
    fn encrypting_the_conversation_during_sampling_hides_still_plain_audio() {
        let (_d, lib) = library();
        let owner = voice(&lib);
        let audio = lib.root().join("Voice notes/audio/morning.m4a");
        fs::create_dir_all(audio.parent().unwrap()).unwrap();
        fs::write(&audio, [1, 2, 3]).unwrap();
        lib.set_up_encryption("correct horse battery staple", false)
            .unwrap();
        let page = lib
            .recordings_overview(0, 1, |_, count| {
                assert!(!lib.tree_is_locked());
                lib.encrypt_item(&owner).unwrap();
                assert!(regular(&audio));
                vec![vec![0.4]; count as usize]
            })
            .unwrap();
        assert!(page.rows.is_empty());
        assert_eq!((page.total, page.skipped_locked), (0, 1));
        assert_eq!(cached_waves(&lib), 0);
    }

    #[test]
    fn changed_and_empty_files_do_not_supply_waveforms() {
        let (_d, lib) = library();
        book(&lib, 1);
        let page = lib
            .recordings_overview(0, 1, |path, count| {
                fs::write(path, []).unwrap();
                vec![vec![0.4]; count as usize]
            })
            .unwrap();
        assert!(page.rows.is_empty());
        assert_eq!(cached_waves(&lib), 0);
        let page = lib.recordings_overview(0, 1, silent).unwrap();
        assert!(page.rows[0].local && page.rows[0].waveform.is_none());
    }

    #[test]
    fn protecting_a_book_discards_prior_windows_and_skips_later_decodes() {
        let (_d, lib) = library();
        let owner = book(&lib, 3);
        lib.set_up_encryption("correct horse battery staple", false)
            .unwrap();
        let mut calls = 0;
        let page = lib
            .recordings_overview(0, 3, |_, count| {
                assert!(!lib.tree_is_locked());
                calls += 1;
                if calls == 2 {
                    lib.lock_notebook(&owner).unwrap();
                }
                vec![vec![0.4]; count as usize]
            })
            .unwrap();
        assert_eq!(calls, 2);
        assert!(page.rows.is_empty());
        assert_eq!((page.total, page.skipped_locked), (0, 3));
        assert_eq!(cached_waves(&lib), 0);
    }

    #[test]
    fn two_thousand_recordings_only_sample_the_page_once() {
        let (_d, lib) = library();
        book(&lib, 2000);
        let start = Instant::now();
        let mut calls = 0;
        let page = lib
            .recordings_overview(0, 25, |_, n| {
                calls += 1;
                (0..n).map(|i| vec![i as f32 / n as f32; 2048]).collect()
            })
            .unwrap();
        eprintln!("2000 cold {:?}", start.elapsed());
        assert_eq!((page.total, calls, page.rows.len()), (2000, 25, 25));
        let start = Instant::now();
        let warm = lib.recordings_overview(0, 25, silent).unwrap();
        eprintln!("2000 warm {:?}", start.elapsed());
        assert_eq!(warm.rows[0].waveform, page.rows[0].waveform);
        assert_eq!(warm.rows[0].started_ms, 1999);
        let tail = lib.recordings_overview(1999, 25, |_, _| vec![]).unwrap();
        assert_eq!(tail.rows.len(), 1);
        assert_eq!(tail.rows[0].started_ms, 0);
        assert!(
            lib.recordings_overview(u64::MAX, 25, silent)
                .unwrap()
                .rows
                .is_empty()
        );
    }
}
