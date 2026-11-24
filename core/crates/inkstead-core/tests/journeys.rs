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
//! is for; each one it found has its own test in the file it fixed (#540,
//! #544, #547, #556). Sharing needs the sync server and is left to the
//! collaboration tests.

use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use inkstead_core::ids::DeviceId;
use inkstead_core::{
    Color, InkPoint, ItemKind, Library, NotebookId, OpenOptions, SortOrder, StrokeStyle, Tool,
};

const PASSWORD: &str = "correct horse battery staple";
/// How long a changed file waits before it counts as an outside edit.
const SETTLE_MS: i64 = 150;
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
            parent.join("library"),
            OpenOptions {
                device_id: Some(DeviceId::parse(device).unwrap()),
                app_data_dir: Some(parent.join("data")),
                cloud_folder: true,
                settle_ms: Some(SETTLE_MS),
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

/// The files a provider sees in a library folder, with their content:
/// not the device's own `.inkstead/local`, not temporary files.
fn provided(root: &Path) -> BTreeMap<String, Vec<u8>> {
    walk(root)
        .into_iter()
        .map(|p| p.strip_prefix(root).unwrap().to_string_lossy().into_owned())
        .filter(|r| !r.starts_with(".inkstead/local") && !r.ends_with(".inkstead-tmp"))
        .filter_map(|r| fs::read(root.join(&r)).ok().map(|b| (r, b)))
        .collect()
}

/// What the provider last saw in sync on both sides.
type Seen = BTreeMap<String, Vec<u8>>;

/// The provider, once: a file added, changed or removed on one side since
/// it last looked goes to the other side. A file changed on both sides
/// keeps the newer one (a provider's "last writer wins").
fn provider(a: &Path, b: &Path, seen: &mut Seen) {
    let (now_a, now_b) = (provided(a), provided(b));
    let mut names: std::collections::BTreeSet<&String> = now_a.keys().collect();
    names.extend(now_b.keys());
    names.extend(seen.keys());
    let names: Vec<String> = names.into_iter().cloned().collect();
    for rel in names {
        let (va, vb, was) = (now_a.get(&rel), now_b.get(&rel), seen.get(&rel));
        if va == vb {
            continue;
        }
        let changed_a = va != was;
        let changed_b = vb != was;
        let from_a = match (changed_a, changed_b) {
            (true, false) => true,
            (false, true) => false,
            // Both: the newer file wins; a removal loses to an edit.
            _ => match (va, vb) {
                (Some(_), None) => true,
                (None, Some(_)) => false,
                _ => {
                    let m = |root: &Path| {
                        fs::metadata(root.join(&rel))
                            .and_then(|m| m.modified())
                            .ok()
                    };
                    m(a) >= m(b)
                }
            },
        };
        let (src, dst, value) = if from_a { (a, b, va) } else { (b, a, vb) };
        let _ = src;
        if std::env::var("JOURNEY_TRACE").is_ok() && !rel.starts_with(".inkstead") {
            eprintln!(
                "TRACE   provider {rel}: {} (changed A {changed_a}, B {changed_b})",
                if from_a { "A -> B" } else { "B -> A" }
            );
        }
        let target = dst.join(&rel);
        match value {
            Some(bytes) => {
                fs::create_dir_all(target.parent().unwrap()).unwrap();
                fs::write(&target, bytes).unwrap();
            }
            None => {
                let _ = fs::remove_file(&target);
            }
        }
    }
    *seen = provided(a);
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
    /// What the provider last saw in sync.
    seen: std::cell::RefCell<Seen>,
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
        for _ in 0..5 {
            std::thread::sleep(std::time::Duration::from_millis(SETTLE_MS as u64 + 50));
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
            assert!(
                outside.is_empty(),
                "[{step}] {}: written outside: {outside:?}",
                d.name
            );
            if !d.lib.encryption_status().is_ok_and(|s| s.set_up) {
                continue;
            }
            let locked = !d.lib.encryption_unlocked();
            for secret in &self.secrets {
                // In the library folder never; in the app data only the
                // decrypted mirror while unlocked.
                let found = readable(&d.root(), secret, &[]);
                assert!(
                    found.is_empty(),
                    "[{step}] {}: {secret:?} readable in {found:?}",
                    d.name
                );
                let skip: &[&str] = if locked { &[] } else { &["unlocked"] };
                let found = readable(&d.data(), secret, skip);
                assert!(
                    found.is_empty(),
                    "[{step}] {}: {secret:?} readable in {found:?}",
                    d.name
                );
            }
        }
    }

    /// After settling, both sides show the same, and nothing made was lost.
    fn check_same(&self) {
        let step = &self.step;
        let (sa, sb) = (shown(&self.a.lib), shown(&self.b.lib));
        assert_eq!(sa, sb, "[{step}] the two sides differ");
        let strokes: usize = sa.strokes.values().sum();
        assert_eq!(
            strokes, self.strokes,
            "[{step}] strokes lost or doubled: {sa:?}"
        );
        let recordings: usize = sa.recordings.values().map(Vec::len).sum();
        assert_eq!(
            recordings, self.recordings,
            "[{step}] recordings lost: {sa:?}"
        );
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
    write(&a, &diary, |_| {
        "# Diary\n\nSaffron lighthouse at dawn.\n".into()
    });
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
    write(&b, &diary, |t| {
        t.replacen("# Diary\n", "# Diary\n\nFrom B.\n", 1)
    });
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

/// A small xorshift generator: a journey repeats from its seed.
struct Rng(u64);

impl Rng {
    fn below(&mut self, n: usize) -> usize {
        let mut x = self.0;
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        self.0 = x;
        (x % n as u64) as usize
    }
}

/// The note's path now (it gains or loses `.age` with the encryption),
/// when it is not in the trash.
fn note_path(lib: &Library) -> Option<String> {
    ["Private/Diary.md", "Private/Diary.md.age"]
        .into_iter()
        .find(|p| lib.item(p).is_ok())
        .map(str::to_owned)
}

/// Random journeys from fixed seeds: by default seed 13, which found a lost
/// edit; `JOURNEY_FIRST=1 JOURNEY_SEEDS=22` runs every seed checked so far,
/// `JOURNEY_TRACE=1` prints each step. Edits,
/// ink and recordings on either side, syncs, locking, encrypting and
/// decrypting the folder, the trash. Every word written must end up once
/// on both sides; the invariants hold after every step.
#[test]
fn random_journeys_keep_every_invariant() {
    let seeds: u64 = std::env::var("JOURNEY_SEEDS")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or(1);
    let first: u64 = std::env::var("JOURNEY_FIRST")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or(13);
    for seed in first..first + seeds {
        random_journey(seed, 24);
    }
}

fn random_journey(seed: u64, steps: usize) {
    let mut rng = Rng(seed.wrapping_mul(0x9E37_79B9_7F4A_7C15) | 1);
    let mut j = Journey::new();
    let (a, b) = (Arc::clone(&j.a.lib), Arc::clone(&j.b.lib));
    a.create_folder("", "Private").unwrap();
    let diary = a.create_note("Private", "Diary").unwrap().path;
    write(&a, &diary, |_| "# Diary\n".into());
    a.create_notebook_in("Private", "Lab").unwrap();
    a.set_up_encryption(PASSWORD, false).unwrap();
    j.settle();
    let mut words: Vec<String> = Vec::new();
    let mut encrypted = false;
    for n in 0..steps {
        let side = rng.below(2);
        let (lib, name) = if side == 0 { (&a, "A") } else { (&b, "B") };
        let unlocked = lib.encryption_unlocked() || !encrypted;
        let op = rng.below(8);
        let label = format!("seed {seed} step {n}: {name} op {op}");
        j.step(&label);
        match op {
            // Write a word into the diary.
            0 | 1 if unlocked => {
                if let Some(path) = note_path(lib) {
                    let word = format!("Word{seed}x{n}z");
                    write(lib, &path, |t| format!("{t}{word}\n"));
                    words.push(word);
                }
            }
            2 if unlocked => j.draw(lib, "Private/Lab.ink", 50.0 + n as f64 * 10.0),
            3 if unlocked => j.record(lib, "Private/Lab.ink", &format!("Take {n}")),
            // Lock or unlock.
            4 if encrypted => {
                if lib.encryption_unlocked() {
                    lib.lock_encryption().unwrap();
                } else {
                    lib.unlock_encryption(PASSWORD).unwrap();
                }
            }
            // Encrypt or decrypt the folder (both sides unlocked, as a
            // person would do it).
            5 => {
                for l in [&a, &b] {
                    if !l.encryption_unlocked() {
                        l.unlock_encryption(PASSWORD).unwrap();
                    }
                }
                j.settle();
                if std::env::var("JOURNEY_TRACE").is_ok() {
                    for (l, nm) in [(&a, "A"), (&b, "B")] {
                        let t = note_path(l)
                            .and_then(|p| l.open_note(&p).ok())
                            .map(|n| n.text());
                        eprintln!("TRACE   before op 5, {nm}: {t:?}");
                    }
                }
                if encrypted {
                    lib.decrypt_item("Private").unwrap();
                } else {
                    lib.encrypt_item("Private").unwrap();
                }
                encrypted = !encrypted;
                // The other side has it once synced.
                j.settle();
            }
            // The diary to the trash and back on the other side.
            6 if unlocked => {
                // An edit not synced yet wins over the delete (ORG-05), so
                // the trash comes after a sync.
                for l in [&a, &b] {
                    if encrypted && !l.encryption_unlocked() {
                        l.unlock_encryption(PASSWORD).unwrap();
                    }
                }
                j.settle();
                if let Some(path) = note_path(lib) {
                    lib.trash_item(&path).unwrap();
                    j.settle();
                    let other = if side == 0 { &b } else { &a };
                    if !other.encryption_unlocked() && encrypted {
                        other.unlock_encryption(PASSWORD).unwrap();
                    }
                    let entry = other
                        .list_trash()
                        .unwrap()
                        .into_iter()
                        .find(|e| e.name.starts_with("Diary"))
                        .unwrap_or_else(|| {
                            panic!(
                                "[{label}] the diary is not in the other trash: trash {:?}, note there {:?}, encrypted {encrypted}, on this side {:?}",
                                other.list_trash().unwrap().iter().map(|e| (&e.name, &e.id)).collect::<Vec<_>>(),
                                note_path(other),
                                note_path(lib),
                            )
                        });
                    other.restore_trash(&entry.id).unwrap();
                }
            }
            _ => {}
        }
        j.secrets = if encrypted { words.clone() } else { Vec::new() };
        if std::env::var("JOURNEY_TRACE").is_ok() {
            let t = |l: &Library| {
                note_path(l)
                    .and_then(|p| l.open_note(&p).ok().map(|n| (p, n.text())))
                    .map(|(p, t)| format!("{p}: {:?}", t.replace('\n', " ")))
                    .unwrap_or_else(|| "-".into())
            };
            eprintln!(
                "TRACE {label} enc={encrypted} unlocked A={} B={} | A {} | B {}",
                a.encryption_unlocked(),
                b.encryption_unlocked(),
                t(&a),
                t(&b)
            );
        }
        j.check();
        if rng.below(3) == 0 || n + 1 == steps {
            j.step(&format!("{label}, then sync"));
            // Reading both sides needs both unlocked.
            for l in [&a, &b] {
                if encrypted && !l.encryption_unlocked() {
                    l.unlock_encryption(PASSWORD).unwrap();
                }
            }
            j.settle();
            j.check();
            j.check_same();
            let path = note_path(&a).expect("the diary is there");
            let text = a.open_note(&path).unwrap().text();
            for w in &words {
                assert_eq!(
                    text.matches(w.as_str()).count(),
                    1,
                    "[{}] {w} in {text:?}",
                    j.step
                );
            }
        }
    }
}
