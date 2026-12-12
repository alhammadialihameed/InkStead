// SPDX-License-Identifier: GPL-3.0-or-later

use std::{
    collections::{HashMap, HashSet},
    fs,
    path::Path,
};

use super::{DIR, Recording, is_recording_id, pcm::Peaks};
use crate::{
    crdt::log::Protection,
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
    /// Containers, since counting messages would require decrypting notes.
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

impl Library {
    /// The decoder supplies one short mono window per bar. It must not
    /// reenter the library while the tree is held stable for the scan.
    pub fn recordings_overview(
        &self,
        offset: u64,
        limit: u32,
        mut decode: impl FnMut(&Path, u32) -> Vec<Vec<f32>>,
    ) -> Result<RecordingPage> {
        let _guard = self.lock_tree();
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
        for row in &mut page.rows {
            let path = paths::fs_path(self.root(), &row.path);
            let (vtt, _) = sidecar::paths_for(&path);
            if path.parent().is_some_and(directory) {
                row.has_transcript |= regular(&vtt);
                row.local = regular(&path);
                if row.local {
                    row.waveform = self.waveform(&path, &mut decode);
                }
            }
        }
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

    fn waveform(
        &self,
        path: &Path,
        decode: &mut impl FnMut(&Path, u32) -> Vec<Vec<f32>>,
    ) -> Option<Vec<u8>> {
        let meta = path.symlink_metadata().ok()?;
        let modified = meta
            .modified()
            .ok()?
            .duration_since(std::time::UNIX_EPOCH)
            .ok()?;
        if meta.len() == 0 {
            return None;
        }
        let key = format!(
            "wave32:{}:{}:{}",
            blake3::hash(path.as_os_str().as_encoded_bytes()),
            meta.len(),
            modified.as_nanos()
        );
        if let Some(bytes) = self.cache.get(&key).filter(|v| v.len() == BARS) {
            return Some(bytes);
        }
        let windows = decode(path, BARS as u32);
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
        let _ = self.cache.set(&key, &bytes);
        Some(bytes)
    }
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
