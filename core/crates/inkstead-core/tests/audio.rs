// SPDX-License-Identifier: GPL-3.0-or-later

//! M5: audio recorded with the pen (AUD-01 to AUD-06), through the
//! library: stamps on new ink, stop and crash repair, the notebook
//! document and `r_<ULID>.json`, the trash, imports, taps, replay and
//! playback positions.

use std::fs;
use std::path::Path;
use std::sync::{Arc, Mutex};

use inkstead_core::audio::{ReplayMode, ReplaySettings, TimeLink, follow_page};
use inkstead_core::{
    Color, InkPoint, Library, Notebook, NotebookId, PageId, StrokeId, StrokeStyle, Tool,
};
use serde_json::Value;

const TONE: &[u8] = include_bytes!("fixtures/tone.aac");

struct Setup {
    dir: tempfile::TempDir,
    lib: Library,
    id: NotebookId,
    book: Arc<Mutex<Notebook>>,
    page: PageId,
}

fn setup() -> Setup {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let summary = lib.create_notebook("Biology").unwrap();
    let id = NotebookId::parse(&summary.id).unwrap();
    let book = lib.open_notebook_shared(&id).unwrap();
    let page = book.lock().unwrap().page_summaries()[0].id.clone();
    Setup {
        dir,
        lib,
        id,
        book,
        page,
    }
}

fn line(y: f64) -> Vec<InkPoint> {
    (0..20)
        .map(|i| InkPoint::new(40.0 + f64::from(i) * 5.0, y, i * 10))
        .collect()
}

fn pen() -> StrokeStyle {
    StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0)
}

impl Setup {
    fn draw(&self, y: f64) -> StrokeId {
        let editor = self.book.lock().unwrap().open_editor(&self.page).unwrap();
        let mut ed = editor.lock().unwrap();
        let view = ed.add_stroke(pen(), line(y)).unwrap();
        ed.save().unwrap();
        view.id
    }

    fn stroke_audio(&self, id: &StrokeId) -> Option<inkstead_core::audio::Stamp> {
        let editor = self.book.lock().unwrap().open_editor(&self.page).unwrap();
        let ed = editor.lock().unwrap();
        ed.stroke(id).unwrap().audio()
    }

    /// Records the fixture tone with one stroke drawn meanwhile.
    fn record(&self, title: &str) -> (inkstead_core::audio::Recording, StrokeId) {
        let start = self
            .lib
            .start_recording(&self.id, title, 64_000, Some(&self.page))
            .unwrap();
        let stroke = self.draw(100.0);
        fs::write(&start.chunk_path, TONE).unwrap();
        let done = self.lib.stop_recording().unwrap();
        assert_eq!(done.recording.id, start.id);
        (done.recording, stroke)
    }

    fn audio_dir(&self) -> std::path::PathBuf {
        self.dir.path().join("Biology.ink/audio")
    }
}

fn inkj_strokes(path: &Path) -> Vec<Value> {
    let json: Value = serde_json::from_slice(&fs::read(path).unwrap()).unwrap();
    json["strokes"].as_array().unwrap().clone()
}

#[test]
fn a_recording_stamps_new_ink_and_becomes_an_m4a() {
    let s = setup();
    let before = s.draw(50.0);
    let start = s
        .lib
        .start_recording(&s.id, "Lecture 5", 64_000, Some(&s.page))
        .unwrap();
    assert!(s.lib.start_recording(&s.id, "", 64_000, None).is_err());
    let during = s.draw(100.0);
    let editor = s.book.lock().unwrap().open_editor(&s.page).unwrap();
    let text = editor
        .lock()
        .unwrap()
        .add_object(r#"{"type":"text","x":40,"y":200,"w":150,"md":"Mitosis"}"#)
        .unwrap();
    s.lib.pause_recording().unwrap();
    let paused = s.draw(150.0);
    s.lib.resume_recording().unwrap();
    let mark = s.lib.mark_recording("Exam material").unwrap();
    s.lib.recording_route_change("built-in").unwrap();
    let status = s.lib.recording_status().unwrap();
    assert_eq!(
        (status.id.as_str(), status.paused),
        (start.id.as_str(), false)
    );

    let stamp = s.stroke_audio(&during).unwrap();
    assert_eq!(stamp.rec, start.id);
    assert!(s.stroke_audio(&before).is_none());
    assert!(s.stroke_audio(&paused).is_none());
    let items = editor.lock().unwrap().stamped_items();
    assert_eq!(items.len(), 2);
    assert!(items.iter().any(|i| i.id == text.id));

    // Half the audio in the first chunk, the rest in the next one.
    let cut = inkstead_core::audio::adts::parse(&TONE[..TONE.len() / 2], false)
        .unwrap()
        .whole;
    fs::write(&start.chunk_path, &TONE[..cut]).unwrap();
    let next = s.lib.next_recording_chunk().unwrap();
    assert!(next.ends_with(format!("{}.001.aac.part", start.id)));
    fs::write(&next, &TONE[cut..]).unwrap();
    let done = s.lib.stop_recording().unwrap();
    assert!(s.lib.recording_status().is_none());

    let r = &done.recording;
    assert_eq!(r.title, "Lecture 5");
    assert_eq!(r.file, format!("{}.m4a", r.id));
    let m4a = fs::read(s.audio_dir().join(&r.file)).unwrap();
    let info = inkstead_core::audio::mp4::probe(&m4a).unwrap();
    assert_eq!(info.duration_ms, r.duration_ms);
    assert_eq!(r.sample_rate, 48_000);
    assert_eq!(r.events[0].kind, "page");
    assert!(
        r.events
            .iter()
            .any(|e| e.kind == "marker" && e.at_ms == mark)
    );
    assert!(r.events.iter().any(|e| e.kind == "route-change"));
    assert_eq!(r.segments.len(), 2);
    let leftovers: Vec<String> = fs::read_dir(s.audio_dir())
        .unwrap()
        .map(|e| e.unwrap().file_name().to_string_lossy().into_owned())
        .filter(|n| !n.ends_with(".m4a") && !n.ends_with(".json"))
        .collect();
    assert!(leftovers.is_empty(), "{leftovers:?}");

    // r_<ULID>.json is written from the notebook document.
    let json = fs::read(s.audio_dir().join(format!("{}.json", r.id))).unwrap();
    let parsed = inkstead_core::audio::Recording::parse(&json, Path::new("r.json")).unwrap();
    assert_eq!(&parsed, r);
    assert_eq!(s.book.lock().unwrap().recordings(), vec![r.clone()]);

    // The page file has the stamp; ink without one has no audio field.
    let inkj = s.dir.path().join(format!("Biology.ink/{}.inkj", s.page));
    let strokes = inkj_strokes(&inkj);
    let find = |id: &StrokeId| {
        strokes
            .iter()
            .find(|v| v["id"] == id.as_str())
            .unwrap()
            .clone()
    };
    assert_eq!(find(&during)["audio"]["rec"], r.id.as_str());
    assert!(find(&before).get("audio").is_none());
    assert!(find(&paused).get("audio").is_none());

    // Everything is in the log: a fresh library sees the same.
    drop(editor);
    drop(s.book);
    let lib = Library::open(s.dir.path()).unwrap();
    let book = lib.open_notebook(&s.id).unwrap();
    assert_eq!(book.recordings(), vec![r.clone()]);
    let sizes = book.recording_sizes();
    assert_eq!(sizes[0].bytes, m4a.len() as u64);
    let usage = lib.audio_usage();
    assert_eq!((usage[0].recordings, usage[0].bytes), (1, m4a.len() as u64));
}

#[test]
fn strokes_without_a_stamp_keep_their_bytes() {
    let s = setup();
    s.draw(50.0);
    let inkj = s.dir.path().join(format!("Biology.ink/{}.inkj", s.page));
    let before = fs::read(&inkj).unwrap();
    s.record("Talk");
    let after = inkj_strokes(&inkj);
    let old = inkj_strokes_from(&before);
    assert_eq!(after[0], old[0]);
    let text = String::from_utf8(before).unwrap();
    assert!(!text.contains("\"audio\""));
}

fn inkj_strokes_from(bytes: &[u8]) -> Vec<Value> {
    let json: Value = serde_json::from_slice(bytes).unwrap();
    json["strokes"].as_array().unwrap().clone()
}

#[test]
fn a_notebook_copied_in_brings_its_recordings() {
    let s = setup();
    let (r, _) = s.record("Seminar");
    let other = tempfile::tempdir().unwrap();
    let to = other.path().join("Biology.ink");
    fs::create_dir_all(to.join("audio")).unwrap();
    for entry in fs::read_dir(s.dir.path().join("Biology.ink")).unwrap() {
        let entry = entry.unwrap();
        if entry.file_type().unwrap().is_file() {
            fs::copy(entry.path(), to.join(entry.file_name())).unwrap();
        }
    }
    for entry in fs::read_dir(s.audio_dir()).unwrap() {
        let entry = entry.unwrap();
        fs::copy(entry.path(), to.join("audio").join(entry.file_name())).unwrap();
    }
    let lib = Library::open(other.path()).unwrap();
    let book = lib.open_notebook(&s.id).unwrap();
    assert_eq!(book.recordings(), vec![r]);
}

#[test]
fn leftover_chunks_are_repaired_at_launch() {
    let s = setup();
    let start = s
        .lib
        .start_recording(&s.id, "Killed", 48_000, None)
        .unwrap();
    s.lib.mark_recording("Before the crash").unwrap();
    // A crash in the middle of a frame.
    fs::write(&start.chunk_path, &TONE[..TONE.len() - 40]).unwrap();
    let Setup { dir, lib, book, .. } = s;
    drop(book);
    drop(lib);

    let lib = Library::open(dir.path()).unwrap();
    let repaired = lib.repair_recordings().unwrap();
    assert_eq!(repaired.len(), 1);
    let r = &repaired[0];
    assert_eq!(r.notebook_path, "Biology.ink");
    assert_eq!(r.recording.title, "Killed");
    assert!(r.dropped_bytes > 0);
    assert!(r.recording.duration_ms > 1_800);
    assert!(
        r.recording
            .events
            .iter()
            .any(|e| e.kind == "marker" && e.detail() == "Before the crash")
    );
    assert_eq!(r.recording.events.last().unwrap().kind, "interrupted");
    let book = lib.open_notebook(&r.notebook).unwrap();
    assert_eq!(book.recordings().len(), 1);
    assert!(lib.repair_recordings().unwrap().is_empty());
}

#[test]
fn the_running_recording_is_not_repaired() {
    let s = setup();
    let start = s.lib.start_recording(&s.id, "", 64_000, None).unwrap();
    fs::write(&start.chunk_path, TONE).unwrap();
    assert!(s.lib.repair_recordings().unwrap().is_empty());
    s.lib.cancel_recording().unwrap();
    assert!(!start.chunk_path.exists());
    assert!(s.book.lock().unwrap().recordings().is_empty());
}

#[test]
fn deleted_recordings_go_to_the_trash_and_come_back() {
    let s = setup();
    let (r, stroke) = s.record("Lab meeting");
    let entry = s.lib.delete_recording(&s.id, &r.id, false).unwrap();
    assert_eq!(entry.name, "Lab meeting");
    assert_eq!(entry.original_parent, "Biology.ink");
    assert!(!s.audio_dir().join(&r.file).exists());
    assert!(!s.audio_dir().join(format!("{}.json", r.id)).exists());
    assert!(s.book.lock().unwrap().recordings().is_empty());
    assert!(s.stroke_audio(&stroke).is_some());
    assert!(s.lib.list_trash().unwrap().iter().any(|e| e.id == entry.id));

    let item = s.lib.restore_trash(&entry.id).unwrap();
    assert_eq!(item.path, "Biology.ink");
    assert!(s.audio_dir().join(&r.file).is_file());
    assert_eq!(s.book.lock().unwrap().recordings(), vec![r.clone()]);
    assert!(s.lib.list_trash().unwrap().is_empty());

    // With its timestamps: the ink forgets the recording.
    let entry = s.lib.delete_recording(&s.id, &r.id, true).unwrap();
    assert!(s.stroke_audio(&stroke).is_none());
    s.lib.delete_trash(&entry.id).unwrap();
    assert!(s.lib.list_trash().unwrap().is_empty());
    assert!(s.book.lock().unwrap().recording(&r.id).is_none());
}

#[test]
fn a_recording_deleted_from_an_encrypted_notebook_stays_encrypted() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        inkstead_core::OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    let summary = lib.create_notebook("Biology").unwrap();
    let id = NotebookId::parse(&summary.id).unwrap();
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    lib.encrypt_item("Biology.ink").unwrap();
    let src = tempfile::tempdir().unwrap();
    let aac = src.path().join("talk.aac");
    fs::write(&aac, TONE).unwrap();
    let title = "Session with Dr Okafor";
    let r = lib.import_recording(&id, &aac, title).unwrap();
    let audio = dir.path().join("Biology.ink/audio");
    assert!(audio.join(format!("{}.age", r.file)).is_file());

    let entry = lib.delete_recording(&id, &r.id, false).unwrap();
    // The audio left the notebook, and nothing in the library reads the title.
    assert!(!audio.join(format!("{}.age", r.file)).exists());
    let readable = |root: &Path| {
        fn walk(p: &Path, out: &mut Vec<std::path::PathBuf>) {
            for e in fs::read_dir(p).into_iter().flatten().flatten() {
                if e.path().is_dir() {
                    walk(&e.path(), out);
                } else {
                    out.push(e.path());
                }
            }
        }
        let mut files = Vec::new();
        walk(root, &mut files);
        files
            .into_iter()
            .filter(|f| {
                fs::read(f).is_ok_and(|b| b.windows(title.len()).any(|w| w == title.as_bytes()))
            })
            .collect::<Vec<_>>()
    };
    assert!(
        readable(dir.path()).is_empty(),
        "{:?}",
        readable(dir.path())
    );

    // It comes back whole.
    lib.restore_trash(&entry.id).unwrap();
    assert!(audio.join(format!("{}.age", r.file)).is_file());
    let book = lib.open_notebook_shared(&id).unwrap();
    assert_eq!(book.lock().unwrap().recordings().len(), 1);
}

#[test]
fn locking_never_loses_a_recording_in_an_encrypted_notebook() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        inkstead_core::OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    let summary = lib.create_notebook("Biology").unwrap();
    let id = NotebookId::parse(&summary.id).unwrap();
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    lib.encrypt_item("Biology.ink").unwrap();
    // Locks as soon as the app goes to the background.
    lib.set_encryption_auto_lock(0).unwrap();

    let start = lib.start_recording(&id, "Lecture", 64_000, None).unwrap();
    fs::write(&start.chunk_path, TONE).unwrap();
    // A lecture goes on in the background: auto-lock waits for it.
    assert!(!lib.lock_encryption_if_idle(true).unwrap());
    assert!(lib.encryption_unlocked());
    assert!(start.chunk_path.exists());
    assert!(lib.recording_status().is_some());

    // Locking by hand ends the recording first and keeps it, encrypted.
    lib.lock_encryption().unwrap();
    assert!(!lib.encryption_unlocked());
    assert!(lib.recording_status().is_none());
    let audio = dir.path().join("Biology.ink/audio");
    let files: Vec<String> = fs::read_dir(&audio)
        .unwrap()
        .flatten()
        .map(|e| e.file_name().to_string_lossy().into_owned())
        .collect();
    assert!(
        files
            .iter()
            .any(|f| f.starts_with(&start.id) && f.ends_with(".m4a.age")),
        "{files:?}"
    );
}

#[test]
fn a_recording_in_an_encrypted_notebook_survives_a_crash() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let open = || {
        Library::open_with(
            dir.path(),
            inkstead_core::OpenOptions {
                device_id: None,
                app_data_dir: Some(data.path().to_owned()),
                ..Default::default()
            },
        )
        .unwrap()
    };
    let lib = open();
    let summary = lib.create_notebook("Biology").unwrap();
    let id = NotebookId::parse(&summary.id).unwrap();
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    lib.encrypt_item("Biology.ink").unwrap();
    let start = lib.start_recording(&id, "Lecture", 64_000, None).unwrap();
    fs::write(&start.chunk_path, TONE).unwrap();
    // The app is killed mid-lecture: nothing is stopped or saved.
    drop(lib);

    let lib = open();
    lib.unlock_encryption("correct horse battery staple")
        .unwrap();
    let repaired = lib.repair_recordings().unwrap();
    assert_eq!(repaired.len(), 1, "the lecture was lost");
    assert_eq!(repaired[0].recording.id, start.id);
    let audio = dir.path().join("Biology.ink/audio");
    assert!(
        audio
            .join(format!("{}.age", repaired[0].recording.file))
            .is_file()
    );
    assert!(!audio.join(&repaired[0].recording.file).exists());
    // Nothing of it is left in the app's private storage.
    assert!(lib.repair_recordings().unwrap().is_empty());
}

#[test]
fn a_locked_notebook_stays_open_while_it_records() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        inkstead_core::OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    let summary = lib.create_notebook("Biology").unwrap();
    let id = NotebookId::parse(&summary.id).unwrap();
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    lib.lock_notebook("Biology.ink").unwrap();
    lib.set_encryption_auto_lock(0).unwrap();

    let start = lib.start_recording(&id, "Lecture", 64_000, None).unwrap();
    fs::write(&start.chunk_path, TONE).unwrap();
    // In the background: the grant would end, but the lecture goes on.
    lib.lock_encryption_if_idle(true).unwrap();
    let done = lib.stop_recording().unwrap();
    assert_eq!(done.recording.id, start.id);

    // "Lock now" during a recording ends and keeps it first.
    lib.grant_notebook("Biology.ink").unwrap();
    let again = lib.start_recording(&id, "Second", 64_000, None).unwrap();
    fs::write(&again.chunk_path, TONE).unwrap();
    lib.lock_notebooks().unwrap();
    assert!(lib.recording_status().is_none());
    lib.grant_notebook("Biology.ink").unwrap();
    let book = lib.open_notebook_shared(&id).unwrap();
    let ids: Vec<String> = book
        .lock()
        .unwrap()
        .recordings()
        .into_iter()
        .map(|r| r.id)
        .collect();
    assert_eq!(ids.len(), 2, "{ids:?}");
}

#[test]
fn imports_keep_m4a_and_aac_as_they_are() {
    let s = setup();
    let src = tempfile::tempdir().unwrap();
    let aac = src.path().join("lecture.aac");
    fs::write(&aac, TONE).unwrap();
    let m4a = src.path().join("Voice memo.m4a");
    let m4a_bytes = inkstead_core::audio::mp4::mux(TONE, 48_000).unwrap();
    fs::write(&m4a, &m4a_bytes).unwrap();

    let a = s.lib.import_recording(&s.id, &aac, "").unwrap();
    assert_eq!(a.title, "lecture");
    assert_eq!(a.file, format!("{}.aac", a.id));
    assert_eq!(a.source.as_deref(), Some("import"));
    assert_eq!(a.original_name.as_deref(), Some("lecture.aac"));
    assert_eq!(fs::read(s.audio_dir().join(&a.file)).unwrap(), TONE);

    let b = s.lib.import_recording(&s.id, &m4a, "Memo").unwrap();
    assert_eq!(b.title, "Memo");
    assert_eq!(fs::read(s.audio_dir().join(&b.file)).unwrap(), m4a_bytes);
    assert_eq!(b.duration_ms, a.duration_ms);
    assert!(b.bitrate > 40_000 && b.bitrate < 60_000, "{}", b.bitrate);

    let wav = src.path().join("x.wav");
    fs::write(&wav, b"RIFF\0\0\0\0WAVEfmt ").unwrap();
    assert!(s.lib.import_recording(&s.id, &wav, "").is_err());
    assert_eq!(s.book.lock().unwrap().recordings().len(), 2);
}

#[test]
fn write_along_stamps_with_the_playback_position() {
    let s = setup();
    let src = tempfile::tempdir().unwrap();
    let aac = src.path().join("talk.aac");
    fs::write(&aac, TONE).unwrap();
    let r = s.lib.import_recording(&s.id, &aac, "").unwrap();
    s.lib.start_write_along(&s.id, &r.id, 61_000).unwrap();
    let stroke = s.draw(80.0);
    let stamp = s.stroke_audio(&stroke).unwrap();
    // The stroke took 190 ms; playback is paused at 61 s.
    assert_eq!((stamp.rec.as_str(), stamp.at), (r.id.as_str(), 60_810));
    s.lib.stop_write_along();
    assert!(s.stroke_audio(&s.draw(90.0)).is_none());
}

#[test]
fn taps_replay_and_follow_page() {
    let s = setup();
    let (r, stroke) = s.record("Lecture");
    let stamp = s.stroke_audio(&stroke).unwrap();
    let editor = s.book.lock().unwrap().open_editor(&s.page).unwrap();
    let mut ed = editor.lock().unwrap();
    let hit = ed.audio_hit(60.0, 108.0, 2_000).unwrap();
    assert_eq!(hit.id, stroke.as_str());
    assert_eq!(hit.at_ms, stamp.at);
    assert!(ed.audio_hit(60.0, 140.0, 2_000).is_none());

    let build = ReplaySettings {
        mode: ReplayMode::BuildUp,
        ..ReplaySettings::default()
    };
    let before = ed.audio_replay(&r.id, 0, &build);
    let after = ed.audio_replay(&r.id, stamp.at + 10_000, &build);
    let state = |list: &[inkstead_core::audio::ItemReplay]| {
        list.iter()
            .find(|i| i.id == stroke.as_str())
            .unwrap()
            .clone()
    };
    if stamp.at > 0 {
        assert!(!state(&before).visible);
    }
    assert!(state(&after).visible);
    drop(ed);

    let moments = s.book.lock().unwrap().recording_moments(&r.id).unwrap();
    assert_eq!(follow_page(&moments, stamp.at), Some(&s.page));

    let link = TimeLink {
        notebook: "Biology.ink".into(),
        rec: r.id.clone(),
        ext: "m4a".into(),
        at_ms: 754_120,
    };
    let text = link.to_markdown().unwrap();
    assert_eq!(
        TimeLink::parse(&text).unwrap().file_path(),
        format!("Biology.ink/audio/{}", r.file)
    );

    // The replay setting is a field of book.json and the document.
    let dim = ReplaySettings {
        mode: ReplayMode::DimFuture,
        follow_page: false,
        ..ReplaySettings::default()
    };
    s.book.lock().unwrap().set_audio_replay(&dim).unwrap();
    let book_json: Value =
        serde_json::from_slice(&fs::read(s.dir.path().join("Biology.ink/book.json")).unwrap())
            .unwrap();
    assert_eq!(book_json["audioReplay"]["mode"], "dimFuture");
    assert_eq!(book_json["audioReplay"]["followPage"], false);
    let lib = Library::open(s.dir.path()).unwrap();
    assert_eq!(lib.open_notebook(&s.id).unwrap().audio_replay(), dim);
}

#[test]
fn renaming_and_labels_stay_in_the_document() {
    let s = setup();
    let (r, _) = s.record("Draft");
    let book = s.book.lock().unwrap();
    book.rename_recording(&r.id, "Final").unwrap();
    book.label_mark(&r.id, 500, "Key point").unwrap();
    let again = book.recording(&r.id).unwrap();
    assert_eq!(again.title, "Final");
    assert!(again.events.iter().any(|e| e.detail() == "Key point"));
    let json = fs::read_to_string(s.audio_dir().join(format!("{}.json", r.id))).unwrap();
    assert!(json.contains("\"title\": \"Final\""));
    assert!(book.rename_recording(&r.id, " ").is_err());
}

#[test]
fn playback_positions_are_settings_with_a_readable_copy() {
    let s = setup();
    let (r, _) = s.record("Lecture");
    assert_eq!(s.lib.playback_position(&r.id).unwrap(), None);
    s.lib.set_playback_position(&r.id, 754_120).unwrap();
    assert_eq!(s.lib.playback_position(&r.id).unwrap(), Some(754_120));
    let copy: Value = serde_json::from_slice(
        &fs::read(s.dir.path().join(".inkstead/state/playback.json")).unwrap(),
    )
    .unwrap();
    assert_eq!(copy[&r.id], 754_120);
    assert!(s.lib.set_playback_position("r_x", 1).is_err());
    let lib = Library::open(s.dir.path()).unwrap();
    assert_eq!(lib.playback_position(&r.id).unwrap(), Some(754_120));
}
