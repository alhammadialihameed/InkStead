// SPDX-License-Identifier: GPL-3.0-or-later

//! Journeys across features: two libraries that sync through a shared
//! cloud folder (a "provider" copies files between them), taken through
//! notes, notebooks, recordings, encryption, conflicts, locking, the trash
//! and back. After every step the invariants are checked:
//!
//! - nothing of sealed content is readable in a library folder, and,
//!   while locked, nowhere in the app's data either;
//! - no stroke and no recording is lost;
//! - nothing is written outside the library and app data folders;
//! - once settled, both sides show the same items and the same text.
//!
//! Bugs between features (encryption × sync × recording) are what this
//! is for; each one it found has its own test in the file it fixed.

use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use inkstead_core::ids::DeviceId;
use inkstead_core::{
    Color, InkPoint, ItemKind, Library, NotebookId, OpenOptions, SortOrder, StrokeStyle, Tool,
};

const PASSWORD: &str = "correct horse battery staple";
const TONE: &[u8] = include_bytes!("fixtures/tone.aac");
const A: &str = "d-01JC0000000000000000000AAA";
const B: &str = "d-01JC0000000000000000000BBB";

/// One device: its library folder and app data, each inside a parent
/// folder of its own so that a file written outside them is seen.
struct Device {
    name: &'static str,
    parent: tempfile::TempDir,
    lib: Arc<Library>,
}

impl Device {
    fn new(name: &'static str, device: &str) -> Self {
        let parent = tempfile::tempdir().unwrap();
        fs::create_dir_all(parent.path().join("library")).unwrap();
        fs::create_dir_all(parent.path().join("data")).unwrap();
        let lib = Self::open(parent.path(), device);
        Device { name, parent, lib }
    }

    fn open(parent: &Path, device: &str) -> Arc<Library> {
        Library::open_shared(
            &parent.join("library"),
            OpenOptions {
                device_id: Some(DeviceId::parse(device).unwrap()),
                app_data_dir: Some(parent.join("data")),
                cloud_folder: true,
                settle_ms: Some(0),
            },
        )
        .unwrap()
    }

    fn root(&self) -> PathBuf {
        self.parent.path().join("library")
    }

    fn data(&self) -> PathBuf {
        self.parent.path().join("data")
    }
}

/// The files a provider sees in a library folder: not the device's own
/// `.inkstead/local`, not temporary files.
fn provided(root: &Path) -> std::collections::BTreeSet<String> {
    walk(root)
        .into_iter()
        .map(|p| p.strip_prefix(root).unwrap().to_string_lossy().into_owned())
        .filter(|r| !r.starts_with(".inkstead/local") && !r.ends_with(".inkstead-tmp"))
        .collect()
}

/// The provider, once each way: what one side removed since the provider
/// last looked goes on the other side too; then what changed is copied
/// (A's first, so for a file changed on both, B's copy is the one kept,
/// as a provider's "last writer wins").
fn provider(a: &Path, b: &Path, seen: &mut [std::collections::BTreeSet<String>; 2]) {
    let (now_a, now_b) = (provided(a), provided(b));
    let gone_a: Vec<String> = seen[0].difference(&now_a).cloned().collect();
    let gone_b: Vec<String> = seen[1].difference(&now_b).cloned().collect();
    for rel in &gone_a {
        let _ = fs::remove_file(b.join(rel));
    }
    for rel in &gone_b {
        let _ = fs::remove_file(a.join(rel));
    }
    let copy = |from: &Path, to: &Path, skip: &[String]| {
        for rel in provided(from) {
            if skip.contains(&rel) {
                continue;
            }
            let target = to.join(&rel);
            let bytes = fs::read(from.join(&rel)).unwrap();
            if fs::read(&target).ok().as_deref() != Some(bytes.as_slice()) {
                fs::create_dir_all(target.parent().unwrap()).unwrap();
                fs::write(&target, bytes).unwrap();
            }
        }
    };
    copy(a, b, &gone_b);
    copy(b, a, &gone_a);
    seen[0] = provided(a);
    seen[1] = provided(b);
}

fn walk(dir: &Path) -> Vec<PathBuf> {
    let mut out = Vec::new();
    let mut stack = vec![dir.to_path_buf()];
    while let Some(d) = stack.pop() {
        let Ok(entries) = fs::read_dir(&d) else {
            continue;
        };
        for e in entries.flatten() {
            let p = e.path();
            if p.is_dir() {
                stack.push(p);
            } else {
                out.push(p);
            }
        }
    }
    out
}

fn contains(hay: &[u8], needle: &[u8]) -> bool {
    hay.windows(needle.len()).any(|w| w == needle)
}

/// Files under `dir` (not under a folder named in `skip`) where `word` is
/// readable, also inside zstd frames.
fn readable(dir: &Path, word: &str, skip: &[&str]) -> Vec<PathBuf> {
    const MAGIC: [u8; 4] = [0x28, 0xb5, 0x2f, 0xfd];
    walk(dir)
        .into_iter()
        .filter(|p| {
            !p.strip_prefix(dir)
                .unwrap()
                .components()
                .any(|c| skip.iter().any(|s| c.as_os_str() == *s))
        })
        .filter(|p| {
            let Ok(bytes) = fs::read(p) else {
                return false;
            };
            contains(&bytes, word.as_bytes())
                || (0..bytes.len().saturating_sub(4))
                    .filter(|&i| bytes[i..i + 4] == MAGIC)
                    .any(|i| {
                        zstd::stream::decode_all(&bytes[i..])
                            .is_ok_and(|plain| contains(&plain, word.as_bytes()))
                    })
        })
        .collect()
}

fn pen() -> StrokeStyle {
    StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0)
}

fn line(y: f64) -> Vec<InkPoint> {
    (0..20)
        .map(|i| InkPoint::new(40.0 + f64::from(i) * 5.0, y, i * 10))
        .collect()
}

/// What a library shows: every item path, the text of each note, the
/// stroke count of each page and the recordings of each notebook.
#[derive(Debug, PartialEq, Eq, Default)]
struct Shown {
    items: Vec<String>,
    notes: BTreeMap<String, String>,
    strokes: BTreeMap<String, usize>,
    recordings: BTreeMap<String, Vec<String>>,
}

fn shown(lib: &Library) -> Shown {
    let mut out = Shown::default();
    let mut folders = vec![String::new()];
    while let Some(folder) = folders.pop() {
        for item in lib.list_folder(&folder, SortOrder::default()).unwrap() {
            out.items.push(item.path.clone());
            match item.kind {
                ItemKind::Folder => folders.push(item.path.clone()),
                ItemKind::Note => {
                    if let Ok(note) = lib.open_note(&item.path) {
                        out.notes.insert(item.path.clone(), note.text());
                    }
                }
                ItemKind::Notebook => {
                    let Some(id) = item
                        .notebook_id
                        .as_deref()
                        .and_then(|i| NotebookId::parse(i).ok())
                    else {
                        continue;
                    };
                    let Ok(book) = lib.open_notebook_shared(&id) else {
                        continue;
                    };
                    let book = book.lock().unwrap();
                    for page in book.page_summaries() {
                        let editor = book.open_editor(&page.id).unwrap();
                        let n = editor.lock().unwrap().strokes().len();
                        out.strokes.insert(format!("{}#{}", item.path, page.id), n);
                    }
                    let mut recs: Vec<String> =
                        book.recordings().into_iter().map(|r| r.id).collect();
                    recs.sort();
                    out.recordings.insert(item.path.clone(), recs);
                }
                _ => {}
            }
        }
    }
    out.items.sort();
    out
}

/// The journey: two devices, the words that must never be readable once
/// sealed, and what each side must still hold.
struct Journey {
    a: Device,
    b: Device,
    secrets: Vec<String>,
    /// Strokes and recordings made so far, which no step may lose.
    strokes: usize,
    recordings: usize,
    step: String,
    /// What the provider last saw on each side.
    seen: std::cell::RefCell<[std::collections::BTreeSet<String>; 2]>,
}

impl Journey {
    fn new() -> Self {
        Journey {
            a: Device::new("A", A),
            b: Device::new("B", B),
            secrets: Vec::new(),
            strokes: 0,
            recordings: 0,
            step: "start".into(),
            seen: Default::default(),
        }
    }

    fn step(&mut self, name: &str) {
        self.step = name.to_owned();
    }

    /// The provider copies both ways and both libraries read what came,
    /// until nothing changes.
    fn settle(&self) {
        for _ in 0..4 {
            provider(&self.a.root(), &self.b.root(), &mut self.seen.borrow_mut());
            for d in [&self.a, &self.b] {
                if let Err(e) = d.lib.rescan() {
                    panic!("[{}] {}: rescan failed: {e:?}", self.step, d.name);
                }
            }
        }
    }

    /// The invariants that hold after any step.
    fn check(&self) {
        for d in [&self.a, &self.b] {
            let step = &self.step;
            // Nothing outside the library and the app data.
            let outside: Vec<_> = fs::read_dir(d.parent.path())
                .unwrap()
                .flatten()
                .map(|e| e.file_name().to_string_lossy().into_owned())
                .filter(|n| n != "library" && n != "data")
                .collect();
            assert!(outside.is_empty(), "[{step}] {}: written outside: {outside:?}", d.name);
            if !d.lib.encryption_status().is_ok_and(|s| s.set_up) {
                continue;
            }
            let locked = !d.lib.encryption_unlocked();
            for secret in &self.secrets {
                // In the library folder never; in the app data only the
                // decrypted mirror while unlocked.
                let found = readable(&d.root(), secret, &[]);
                assert!(found.is_empty(), "[{step}] {}: {secret:?} readable in {found:?}", d.name);
                let skip: &[&str] = if locked { &[] } else { &["unlocked"] };
                let found = readable(&d.data(), secret, skip);
                assert!(found.is_empty(), "[{step}] {}: {secret:?} readable in {found:?}", d.name);
            }
        }
    }

    /// After settling, both sides show the same, and nothing made was lost.
    fn check_same(&self) {
        let step = &self.step;
        let (sa, sb) = (shown(&self.a.lib), shown(&self.b.lib));
        assert_eq!(sa, sb, "[{step}] the two sides differ");
        let strokes: usize = sa.strokes.values().sum();
        assert_eq!(strokes, self.strokes, "[{step}] strokes lost or doubled: {sa:?}");
        let recordings: usize = sa.recordings.values().map(Vec::len).sum();
        assert_eq!(recordings, self.recordings, "[{step}] recordings lost: {sa:?}");
    }

    fn draw(&mut self, lib: &Library, notebook: &str, y: f64) {
        let id = notebook_id(lib, notebook);
        let book = lib.open_notebook_shared(&id).unwrap();
        let book = book.lock().unwrap();
        let page = book.page_summaries()[0].id.clone();
        let editor = book.open_editor(&page).unwrap();
        let mut ed = editor.lock().unwrap();
        ed.add_stroke(pen(), line(y)).unwrap();
        ed.save().unwrap();
        self.strokes += 1;
    }

    fn record(&mut self, lib: &Library, notebook: &str, title: &str) {
        let id = notebook_id(lib, notebook);
        let src = tempfile::tempdir().unwrap();
        let aac = src.path().join("talk.aac");
        fs::write(&aac, TONE).unwrap();
        lib.import_recording(&id, &aac, title).unwrap();
        self.recordings += 1;
    }
}

fn notebook_id(lib: &Library, path: &str) -> NotebookId {
    let item = lib.item(path).unwrap();
    NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap()
}

fn write(lib: &Library, path: &str, f: impl FnOnce(&str) -> String) {
    let note = lib.open_note(path).unwrap();
    let new = f(&note.text());
    note.set_text(&new);
    note.save().unwrap();
}

/// The whole road once: make, record, encrypt, sync, edit both sides,
/// lock and unlock, decrypt, delete and restore.
#[test]
fn notes_notebooks_and_recordings_through_encryption_sync_and_the_trash() {
    let mut j = Journey::new();
    let (a, b) = (Arc::clone(&j.a.lib), Arc::clone(&j.b.lib));

    j.step("make on A");
    a.create_folder("", "Private").unwrap();
    let diary = a.create_note("Private", "Diary").unwrap().path;
    write(&a, &diary, |_| "# Diary\n\nSaffron lighthouse at dawn.\n".into());
    j.secrets.push("Saffron lighthouse".into());
    a.create_notebook_in("Private", "Lab").unwrap();
    j.draw(&a, "Private/Lab.ink", 100.0);
    j.record(&a, "Private/Lab.ink", "Okafor interview");
    j.check();

    j.step("first sync");
    j.settle();
    j.check();
    j.check_same();

    j.step("encrypt the folder on A");
    a.set_up_encryption(PASSWORD, false).unwrap();
    a.encrypt_item("Private").unwrap();
    j.check();
    j.settle();
    j.check();

    j.step("B unlocks with the password");
    b.unlock_encryption(PASSWORD).unwrap();
    j.settle();
    j.check();
    j.check_same();
    let diary = "Private/Diary.md.age".to_owned();

    j.step("both edit the diary at once");
    write(&a, &diary, |t| format!("{t}From A.\n"));
    write(&b, &diary, |t| t.replacen("# Diary\n", "# Diary\n\nFrom B.\n", 1));
    j.check();
    j.settle();
    j.check();
    j.check_same();
    let text = a.open_note(&diary).unwrap().text();
    assert_eq!(text.matches("From A.").count(), 1, "{text}");
    assert_eq!(text.matches("From B.").count(), 1, "{text}");

    j.step("ink and a recording on B");
    j.draw(&b, "Private/Lab.ink", 200.0);
    j.record(&b, "Private/Lab.ink", "Second session");
    j.settle();
    j.check();
    j.check_same();

    j.step("both lock");
    a.lock_encryption().unwrap();
    b.lock_encryption().unwrap();
    j.check();

    j.step("both unlock");
    a.unlock_encryption(PASSWORD).unwrap();
    b.unlock_encryption(PASSWORD).unwrap();
    j.settle();
    j.check();
    j.check_same();

    j.step("B deletes the diary, A restores it");
    b.trash_item(&diary).unwrap();
    j.settle();
    j.check();
    j.check_same();
    let entry = a
        .list_trash()
        .unwrap()
        .into_iter()
        .find(|e| e.name.starts_with("Diary"))
        .expect("the diary in A's trash");
    a.restore_trash(&entry.id).unwrap();
    j.settle();
    j.check();
    j.check_same();

    j.step("A removes the encryption");
    a.decrypt_item("Private").unwrap();
    j.secrets.clear();
    j.settle();
    j.check();
    j.check_same();
    let text = b.open_note("Private/Diary.md").unwrap().text();
    assert!(text.contains("Saffron lighthouse"), "{text}");
}
