// SPDX-License-Identifier: GPL-3.0-or-later

//! Recordings in the notebook document and on disk (AUD-01, AUD-06), and
//! the last playback positions (AUD-05).
//!
//! The notebook document has a root map `audio`: recording id to a nested
//! map with one key per top-level field of `r_<ULID>.json`, so a rename on
//! one device and a transcript added on another both survive. A deleted
//! recording keeps its entry with `deletedAt` (Unix ms) so a copy of its
//! JSON file lying around is not read in again.

use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

use serde_json::{Map, Value};
use sha2::{Digest, Sha256};
use yrs::{Any, In, Map as _, MapPrelim, Out, Transact};

use super::{DIR, Event, Recording, ReplaySettings, Stamp, adts, mp4};
use crate::crdt::{log::Protection, origin};
use crate::doc::notebook::{Notebook, book_doc_id};
use crate::error::{Error, IoContext, Result};
use crate::ids::{NotebookId, PageId};
use crate::library::{ChangeKind, INKSTEAD_DIR, Library};
use crate::trash::TrashEntry;
use crate::tree::{ItemKind, LibraryItem};
use crate::util::{any_to_json, json_to_any, now_ms, write_if_changed};
use crate::vault::{ENCRYPTED_EXT, files};

const DELETED: &str = "deletedAt";
/// Key of the replay setting in the notebook's `meta` and in `book.json`.
pub(crate) const REPLAY_KEY: &str = "audioReplay";

/// A recording and the size of its audio file on this device.
#[derive(Clone, Debug, PartialEq)]
pub struct RecordingSize {
    pub recording: Recording,
    /// 0 when the file is not on this device (yet).
    pub bytes: u64,
    pub local: bool,
}

/// A moment the page changes during playback (AUD-03, "Follow page"): a
/// `page` event or the first stamped item on another page.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PageMoment {
    pub at_ms: u64,
    pub page: PageId,
}

/// Audio on disk per notebook (AUD-06, Manage).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AudioUsage {
    pub notebook: NotebookId,
    pub path: String,
    pub recordings: u32,
    pub bytes: u64,
}

fn read_entry<T: yrs::ReadTxn>(txn: &T, value: Out) -> Option<(Recording, Option<i64>)> {
    let Out::YMap(map) = value else { return None };
    let mut obj = Map::new();
    for (key, value) in map.iter(txn) {
        if let Out::Any(any) = value {
            obj.insert(key.to_owned(), any_to_json(&any));
        }
    }
    let deleted = obj
        .remove(DELETED)
        .and_then(|v| v.as_f64())
        .map(|v| v as i64);
    let r: Recording = serde_json::from_value(Value::Object(obj)).ok()?;
    r.validate().ok()?;
    Some((r, deleted))
}

/// The page at time `t`: the last moment at or before it.
pub fn follow_page(moments: &[PageMoment], t: u64) -> Option<&PageId> {
    let n = moments.partition_point(|m| m.at_ms <= t);
    n.checked_sub(1).map(|i| &moments[i].page)
}

impl Notebook {
    /// Every recording entry, deleted ones with their time.
    pub(crate) fn recording_entries(&self) -> Vec<(Recording, Option<i64>)> {
        let txn = self.state.doc.transact();
        self.audio
            .iter(&txn)
            .filter_map(|(_, v)| read_entry(&txn, v))
            .collect()
    }

    /// The notebook's recordings, oldest first.
    pub fn recordings(&self) -> Vec<Recording> {
        let mut out: Vec<Recording> = self
            .recording_entries()
            .into_iter()
            .filter(|(_, deleted)| deleted.is_none())
            .map(|(r, _)| r)
            .collect();
        out.sort_by(|a, b| a.started.cmp(&b.started).then_with(|| a.id.cmp(&b.id)));
        out
    }

    pub fn recording(&self, id: &str) -> Option<Recording> {
        let txn = self.state.doc.transact();
        read_entry(&txn, self.audio.get(&txn, id)?)
            .filter(|(_, deleted)| deleted.is_none())
            .map(|(r, _)| r)
    }

    fn found(&self, id: &str) -> Result<Recording> {
        self.recording(id)
            .ok_or_else(|| Error::NotFound(format!("recording {id}")))
    }

    /// The folder of the recordings, `<Name>.ink/audio/`. For an encrypted
    /// notebook it is a decrypted copy in the app's private storage, made
    /// for playback and removed when the library locks (SYN-23).
    pub fn audio_dir(&self) -> PathBuf {
        let dir = self.dir().join(DIR);
        if let Some(vault) = crate::vault::files::sealed_for(&dir.join("x"))
            && let Ok(mirror) = vault.mirror_dir(&dir)
        {
            return mirror;
        }
        dir
    }

    /// The recordings folder inside the notebook, never a copy.
    pub(crate) fn audio_dir_on_disk(&self) -> PathBuf {
        self.dir().join(DIR)
    }

    /// Writes a recording's fields that changed, then saves.
    pub(crate) fn put_recording(&self, r: &Recording) -> Result<()> {
        r.validate()?;
        self.write_fields(r, origin::LOCAL_UI);
        self.save()
    }

    fn write_fields(&self, r: &Recording, origin_name: &str) {
        let Value::Object(fields) = serde_json::to_value(r).unwrap_or(Value::Null) else {
            return;
        };
        let mut txn = self.state.doc.transact_mut_with(origin_name);
        let map = match self.audio.get(&txn, &r.id) {
            Some(Out::YMap(m)) => m,
            _ => self
                .audio
                .insert(&mut txn, r.id.as_str(), MapPrelim::default()),
        };
        let old: Vec<String> = map.keys(&txn).map(str::to_owned).collect();
        for key in old {
            if key != DELETED && !fields.contains_key(&key) {
                map.remove(&mut txn, &key);
            }
        }
        for (key, value) in &fields {
            let now = match map.get(&txn, key) {
                Some(Out::Any(a)) => Some(any_to_json(&a)),
                _ => None,
            };
            if now.as_ref() != Some(value) {
                map.insert(&mut txn, key.as_str(), In::Any(json_to_any(value)));
            }
        }
    }

    fn update_recording(&self, id: &str, f: impl FnOnce(&mut Recording)) -> Result<Recording> {
        let mut r = self.found(id)?;
        f(&mut r);
        self.put_recording(&r)?;
        Ok(r)
    }

    pub fn rename_recording(&self, id: &str, title: &str) -> Result<Recording> {
        let title = title.trim();
        if title.is_empty() {
            return Err(Error::InvalidArgument("a recording needs a title".into()));
        }
        self.update_recording(id, |r| r.title = title.to_owned())
    }

    /// Names the bookmark at `at_ms`, or adds one there.
    pub fn label_mark(&self, id: &str, at_ms: u64, label: &str) -> Result<Recording> {
        self.update_recording(id, |r| {
            match r
                .events
                .iter_mut()
                .find(|e| e.kind == "marker" && e.at_ms == at_ms)
            {
                Some(e) => {
                    e.fields
                        .insert("label".into(), Value::String(label.trim().to_owned()));
                }
                None => r.events.push(Event::marker(at_ms, label.trim())),
            }
        })
    }

    /// Marks a recording deleted (`Some`) or brings it back (`None`).
    pub(crate) fn set_recording_deleted(&self, id: &str, at: Option<i64>) -> Result<()> {
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            let Some(Out::YMap(map)) = self.audio.get(&txn, id) else {
                return Err(Error::NotFound(format!("recording {id}")));
            };
            match at {
                Some(ms) => {
                    map.insert(&mut txn, DELETED, Any::from(ms));
                }
                None => {
                    map.remove(&mut txn, DELETED);
                }
            }
        }
        self.save()
    }

    /// Writes `audio/r_<ULID>.json` for every recording, and removes the
    /// files of recordings deleted on another device. Part of
    /// [`Notebook::save`].
    pub(crate) fn write_recordings(&self) -> Result<()> {
        let entries = self.recording_entries();
        if entries.is_empty() {
            return Ok(());
        }
        self.log.require_document_write(&self.state.doc_id)?;
        let dir = self.audio_dir_on_disk();
        for (r, deleted) in entries {
            let json = dir.join(format!("{}.json", r.id));
            if deleted.is_some() {
                for path in [json, dir.join(&r.file)] {
                    crate::vault::files::remove_file(&path)?;
                }
                continue;
            }
            fs::create_dir_all(&dir).at(&dir)?;
            let text = r.to_json();
            self.log
                .write_document_file(&self.state.doc_id, &json, text.as_bytes())?;
            self.log.wrote_file(&json, text.as_bytes());
        }
        Ok(())
    }

    /// Reads `audio/r_<ULID>.json` files the document does not know (a
    /// notebook copied in from elsewhere). Called when the notebook opens.
    pub(crate) fn import_recordings(&self) {
        let Ok(files) = fs::read_dir(self.audio_dir_on_disk()) else {
            return;
        };
        let known: Vec<String> = {
            let txn = self.state.doc.transact();
            self.audio.keys(&txn).map(str::to_owned).collect()
        };
        for file in files.filter_map(|f| f.ok()) {
            let path = file.path();
            let Some(id) = file
                .file_name()
                .to_str()
                .and_then(|n| n.strip_suffix(".json"))
                .map(str::to_owned)
            else {
                continue;
            };
            if !super::is_recording_id(&id) || known.contains(&id) {
                continue;
            }
            let Ok(bytes) = fs::read(&path) else { continue };
            if let Ok(r) = Recording::parse(&bytes, &path)
                && r.id == id
            {
                self.write_fields(&r, origin::IMPORT);
            }
        }
    }

    /// The recordings with the size of their file on this device.
    pub fn recording_sizes(&self) -> Vec<RecordingSize> {
        let dir = self.audio_dir_on_disk();
        self.recordings()
            .into_iter()
            .map(|recording| {
                let meta = fs::metadata(dir.join(&recording.file)).ok();
                RecordingSize {
                    bytes: meta.as_ref().map_or(0, fs::Metadata::len),
                    local: meta.is_some(),
                    recording,
                }
            })
            .collect()
    }

    /// The replay mode and its settings (AUD-03).
    pub fn audio_replay(&self) -> ReplaySettings {
        let txn = self.state.doc.transact();
        crate::doc::get_any(&self.meta, &txn, REPLAY_KEY)
            .and_then(|a| serde_json::from_value::<ReplaySettings>(any_to_json(&a)).ok())
            .unwrap_or_default()
            .clamped()
    }

    pub fn set_audio_replay(&self, settings: &ReplaySettings) -> Result<()> {
        let value = serde_json::to_value(settings.clone().clamped()).unwrap_or(Value::Null);
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.meta.insert(&mut txn, REPLAY_KEY, json_to_any(&value));
        }
        self.save()
    }

    /// Removes the stamps of recording `rec` from every page (deleting a
    /// recording with its timestamps, or cleaning up after the audio is
    /// gone, AUD-02). Deleted pages keep theirs. Returns how many items
    /// lost a stamp.
    pub fn clear_audio_stamps(&self, rec: &str) -> Result<u32> {
        let mut count = 0;
        for entry in self.pages() {
            let editor = self.open_editor(&entry.id)?;
            let mut editor = editor.lock().unwrap_or_else(|e| e.into_inner());
            let n = editor.clear_audio(rec);
            if n > 0 {
                editor.save()?;
                count += n;
            }
        }
        Ok(count)
    }

    /// When the pages change during recording `rec`, for "Follow page":
    /// from the `page` events and the stamped items of every page, sorted
    /// by time, a moment wherever the page differs from the one before.
    pub fn recording_moments(&self, rec: &str) -> Result<Vec<PageMoment>> {
        let r = self.found(rec)?;
        let mut all: Vec<(u64, u8, PageId)> = Vec::new();
        for e in &r.events {
            if e.kind == "page"
                && let Ok(page) = PageId::parse(&e.detail())
            {
                all.push((e.at_ms, 0, page));
            }
        }
        for entry in self.pages() {
            let (strokes, objects) = match self.cached_editor(&entry.id) {
                Some(ed) => {
                    let ed = ed.lock().unwrap_or_else(|e| e.into_inner());
                    (ed.page().strokes(), ed.page().objects())
                }
                None => {
                    let page = self.open_page(&entry.id)?;
                    (page.strokes(), page.objects())
                }
            };
            let stamps = strokes.iter().filter_map(|s| s.audio()).chain(
                objects
                    .iter()
                    .filter_map(|o| o.get("audio").and_then(Stamp::from_value)),
            );
            for s in stamps.filter(|s| s.rec == rec) {
                all.push((s.at, 1, entry.id.clone()));
            }
        }
        all.sort();
        let mut out: Vec<PageMoment> = Vec::new();
        for (at_ms, _, page) in all {
            if out.last().is_none_or(|m| m.page != page) {
                out.push(PageMoment { at_ms, page });
            }
        }
        Ok(out)
    }
}

impl Library {
    /// Every notebook not in the trash: id, library path and folder.
    pub(crate) fn notebook_dirs(&self) -> Vec<(NotebookId, String, PathBuf)> {
        let tree = self.tree();
        let mut out = Vec::new();
        for (id, path) in &tree.paths {
            let Some(entry) = tree.entry(id) else {
                continue;
            };
            if entry.kind != ItemKind::Notebook || entry.trashed_at.is_some() {
                continue;
            }
            let Some(nb) = entry
                .notebook
                .as_deref()
                .and_then(|n| NotebookId::parse(n).ok())
            else {
                continue;
            };
            out.push((nb, path.clone(), crate::paths::fs_path(self.root(), path)));
        }
        out.sort_by(|a, b| a.1.cmp(&b.1));
        out
    }

    /// The library path of a notebook.
    pub(crate) fn notebook_path(&self, id: &NotebookId) -> Option<String> {
        self.notebook_dirs()
            .into_iter()
            .find(|(nb, _, _)| nb == id)
            .map(|(_, path, _)| path)
    }

    fn notebook_item_id(&self, id: &NotebookId) -> Option<crate::ids::ItemId> {
        let tree = self.tree();
        tree.paths
            .keys()
            .find(|item| {
                tree.entry(item)
                    .is_some_and(|e| e.notebook.as_deref() == Some(id.as_str()))
            })
            .cloned()
    }

    /// Moves a recording to the library trash (AUD-06), where it stays for
    /// 30 days. With `remove_stamps` the strokes lose their timestamps
    /// too; those do not come back on restore. Other devices remove their
    /// copy and stop fetching the file.
    pub fn delete_recording(
        &self,
        notebook: &NotebookId,
        rec: &str,
        remove_stamps: bool,
    ) -> Result<TrashEntry> {
        super::check_id(rec)?;
        let doc = book_doc_id(notebook);
        self.log().require_document_write(&doc)?;
        let book = self.open_notebook_shared(notebook)?;
        let book = book.lock().unwrap_or_else(|e| e.into_inner());
        let r = book.found(rec)?;
        if remove_stamps {
            book.clear_audio_stamps(rec)?;
        }
        let trash_id = format!("a-{}", &rec[2..]);
        let into = self.trash_dir().join(&trash_id);
        fs::create_dir_all(&into).at(&into)?;
        let dir = book.audio_dir_on_disk();
        let names = [
            r.file.clone(),
            format!("{rec}.json"),
            r.transcript.clone().unwrap_or_default(),
            // A transcript still being made is not named yet.
            format!("{rec}.{}", crate::speech::sidecar::VTT_EXT),
            format!("{rec}{}", crate::speech::sidecar::JSON_SUFFIX),
        ];
        let mut first = None;
        for name in names.iter().filter(|n| !n.is_empty()) {
            let from = dir.join(name);
            let sealed = files::age_path(&from);
            let source = if sealed.is_file() { sealed } else { from };
            if source.is_file() {
                let to = files::copy_document_file(self.log(), &doc, &source, &into.join(name))?;
                first.get_or_insert(to);
            }
        }
        let first = match first {
            Some(path) => path,
            None => {
                // The recording is known from its document, but its files never arrived.
                let path = into.join(format!("{rec}.json"));
                let (protection, _) =
                    self.log()
                        .write_document_file(&doc, &path, r.to_json().as_bytes())?;
                if protection == Protection::Sealed {
                    files::age_path(&path)
                } else {
                    path
                }
            }
        };
        let path = self.notebook_path(notebook).unwrap_or_default();
        let now = now_ms();
        let mut extra = Map::new();
        extra.insert("notebook".into(), Value::String(notebook.to_string()));
        extra.insert("recording".into(), Value::String(rec.to_owned()));
        self.log().with_file_protection(&[&doc], |protection| {
            match protection {
                Protection::Plain => {
                    extra.insert("title".into(), Value::String(r.title.clone()));
                }
                Protection::Sealed if self.log().vault().is_unlocked() => {}
                _ => return Err(Error::Locked),
            }
            self.write_trash_meta(
                &trash_id,
                &first.file_name().unwrap_or_default().to_string_lossy(),
                ItemKind::File,
                &path,
                now,
                extra,
            )
        })?;
        book.set_recording_deleted(rec, Some(now))?;
        for name in names.iter().filter(|name| !name.is_empty()) {
            files::remove_file(&dir.join(name))?;
        }
        drop(book);
        if let Some(item) = self.notebook_item_id(notebook) {
            let _guard = self.lock_tree();
            let src = format!("{DIR}/{}", r.file);
            if self
                .manifest
                .set_asset_gone(&item, &src, now, origin::LOCAL_UI)
            {
                self.commit_manifest()?;
            }
        }
        self.notify(ChangeKind::Document, Some(path));
        self.notify(ChangeKind::Tree, None);
        self.trash_entry(&trash_id, now)
            .map(|(e, _)| e)
            .ok_or_else(|| Error::NotFound(format!("trash entry {trash_id}")))
    }

    /// Puts a recording from the trash back into its notebook.
    pub(crate) fn restore_recording(&self, trash_id: &str) -> Result<LibraryItem> {
        let extra = self
            .trash_extra(trash_id)
            .ok_or_else(|| Error::NotFound(format!("trash entry {trash_id}")))?;
        let field = |k: &str| extra.get(k).and_then(Value::as_str).unwrap_or_default();
        let notebook = NotebookId::parse(field("notebook"))
            .map_err(|_| Error::NotFound(format!("trash entry {trash_id}")))?;
        let rec = field("recording").to_owned();
        super::check_id(&rec)?;
        let path = self
            .notebook_path(&notebook)
            .ok_or_else(|| Error::NotFound("the recording's notebook is gone".into()))?;
        let doc = book_doc_id(&notebook);
        self.log().require_document_write(&doc)?;
        let book = self.open_notebook_shared(&notebook)?;
        let book = book.lock().unwrap_or_else(|e| e.into_inner());
        let from = self.trash_dir().join(trash_id);
        let dir = book.audio_dir_on_disk();
        fs::create_dir_all(&dir).at(&dir)?;
        let mut file = None;
        for entry in fs::read_dir(&from).at(&from)?.filter_map(|e| e.ok()) {
            let name = entry.file_name().to_string_lossy().into_owned();
            if !name.starts_with(&rec) {
                continue;
            }
            let plain = name.strip_suffix(ENCRYPTED_EXT).unwrap_or(&name);
            if super::id_of_file(plain).is_some() {
                file = Some(plain.to_owned());
            }
            let source = entry.path();
            // The encrypted version takes precedence if a prior attempt left both.
            if name == plain && files::age_path(&source).is_file() {
                continue;
            }
            files::copy_document_file(self.log(), &doc, &source, &dir.join(plain))?;
        }
        book.set_recording_deleted(&rec, None)?;
        drop(book);
        if let (Some(item), Some(file)) = (self.notebook_item_id(&notebook), file) {
            let _guard = self.lock_tree();
            if self
                .manifest
                .clear_asset(&item, &format!("{DIR}/{file}"), origin::LOCAL_UI)
            {
                self.commit_manifest()?;
            }
        }
        self.remove_trash_entry(trash_id)?;
        self.notify(ChangeKind::Document, Some(path.clone()));
        self.notify(ChangeKind::Tree, None);
        self.item(&path)
    }

    /// Adds an M4A or ADTS-AAC file to a notebook as it is (AUD-06). Other
    /// formats need converting first; the apps do that with the system's
    /// encoder.
    pub fn import_recording(
        &self,
        notebook: &NotebookId,
        file: &Path,
        title: &str,
    ) -> Result<Recording> {
        self.track_import("recording", || {
            self.import_recording_inner(notebook, file, title)
        })
    }

    fn import_recording_inner(
        &self,
        notebook: &NotebookId,
        file: &Path,
        title: &str,
    ) -> Result<Recording> {
        let size = fs::metadata(file).at(file)?.len();
        if size > super::MAX_IMPORT_BYTES {
            return Err(Error::InvalidArgument(
                "the file is larger than 2 GB".into(),
            ));
        }
        let mut bytes = fs::read(file).at(file)?;
        let (ext, rate, channels, duration) = if adts::looks_like_adts(&bytes) {
            let stream = adts::parse(&bytes, false)?;
            let Some(c) = stream.config else {
                return Err(Error::InvalidArgument("the file holds no audio".into()));
            };
            bytes.truncate(stream.whole);
            ("aac", c.rate, c.channels, stream.duration_ms())
        } else {
            let info = mp4::probe(&bytes)?;
            if info.object_type != 2 {
                return Err(Error::InvalidArgument(
                    "only AAC-LC audio is kept as it is; convert the file first".into(),
                ));
            }
            ("m4a", info.rate, info.channels, info.duration_ms)
        };
        if duration == 0 {
            return Err(Error::InvalidArgument("the file holds no audio".into()));
        }
        if duration > super::MAX_IMPORT_MS {
            return Err(Error::InvalidArgument(
                "the file is longer than 12 hours".into(),
            ));
        }
        let original = file
            .file_name()
            .map(|n| crate::text::nfc(&n.to_string_lossy()))
            .unwrap_or_default();
        let stem = original
            .rsplit_once('.')
            .map_or(original.as_str(), |(s, _)| s);
        let title = if title.trim().is_empty() { stem } else { title };
        let now = now_ms();
        let bitrate = (bytes.len() as u64 * 8 * 1000 / duration) as u32;
        let mut r = Recording::new(super::new_id(), title, bitrate, now);
        r.file = format!("{}.{ext}", r.id);
        r.sha256 = crate::util::hex(&Sha256::digest(&bytes));
        r.sample_rate = rate;
        r.channels = channels;
        r.duration_ms = duration;
        r.segments = vec![super::Segment {
            wall_start: r.started.clone(),
            from_ms: 0,
            to_ms: duration,
        }];
        r.source = Some("import".into());
        r.original_name = Some(original);
        let doc = book_doc_id(notebook);
        self.log().require_document_write(&doc)?;
        let dir = self.notebook_dir(notebook)?.join(DIR);
        fs::create_dir_all(&dir).at(&dir)?;
        let audio = dir.join(&r.file);
        let (protection, _) = self.log().write_document_file(&doc, &audio, &bytes)?;
        let stored = |path: PathBuf| {
            if protection == Protection::Sealed {
                crate::vault::files::age_path(&path)
            } else {
                path
            }
        };
        self.imported_bundle(&stored(audio), &r.file, "recording")?;
        self.save_recording(notebook, &r)?;
        let name = format!("{}.json", r.id);
        let metadata = stored(dir.join(&name));
        if metadata.is_file() {
            self.imported_bundle(&metadata, &name, "recording")?;
        }
        Ok(r)
    }

    /// How much audio each notebook holds on this device, largest first.
    pub fn audio_usage(&self) -> Vec<AudioUsage> {
        let mut out: Vec<AudioUsage> = self
            .notebook_dirs()
            .into_iter()
            .filter_map(|(notebook, path, dir)| {
                let files = fs::read_dir(dir.join(DIR)).ok()?;
                let mut usage = AudioUsage {
                    notebook,
                    path,
                    recordings: 0,
                    bytes: 0,
                };
                for f in files.filter_map(|f| f.ok()) {
                    if f.file_name().to_str().and_then(super::id_of_file).is_some() {
                        usage.recordings += 1;
                        usage.bytes += f.metadata().map_or(0, |m| m.len());
                    }
                }
                (usage.recordings > 0).then_some(usage)
            })
            .collect();
        out.sort_by(|a, b| b.bytes.cmp(&a.bytes).then_with(|| a.path.cmp(&b.path)));
        out
    }

    /// The last playback position of a recording, from any device (AUD-05).
    pub fn playback_position(&self, rec: &str) -> Result<Option<u64>> {
        Ok(self.playback_positions()?.get(rec).copied())
    }

    /// Every recording's last playback position.
    pub fn playback_positions(&self) -> Result<BTreeMap<String, u64>> {
        Ok(self.settings()?.playback())
    }

    /// Remembers where playback of a recording stopped. It syncs with the
    /// settings, so another device can continue from there.
    pub fn set_playback_position(&self, rec: &str, at_ms: u64) -> Result<()> {
        super::check_id(rec)?;
        self.settings()?.set_playback(self.log(), rec, at_ms)?;
        self.write_playback_mirror();
        Ok(())
    }

    /// `.inkstead/state/playback.json`, a read-only copy for other tools.
    pub(crate) fn write_playback_mirror(&self) {
        let Ok(positions) = self.playback_positions() else {
            return;
        };
        if positions.is_empty() {
            return;
        }
        let dir = self.root().join(INKSTEAD_DIR).join("state");
        let value = serde_json::to_value(&positions).unwrap_or(Value::Null);
        if fs::create_dir_all(&dir).is_ok() {
            let _ = write_if_changed(
                &dir.join("playback.json"),
                crate::util::to_pretty_json(&value).as_bytes(),
            );
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn follow_page_takes_the_last_moment() {
        let a = PageId::generate();
        let b = PageId::generate();
        let moments = vec![
            PageMoment {
                at_ms: 0,
                page: a.clone(),
            },
            PageMoment {
                at_ms: 5_000,
                page: b.clone(),
            },
        ];
        assert_eq!(follow_page(&moments, 4_999), Some(&a));
        assert_eq!(follow_page(&moments, 5_000), Some(&b));
        assert_eq!(follow_page(&moments[1..], 10), None);
    }
}
