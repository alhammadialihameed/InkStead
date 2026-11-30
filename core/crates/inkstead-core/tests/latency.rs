// SPDX-License-Identifier: GPL-3.0-or-later

//! Live sync latency: how long a keystroke-sized Markdown edit and a single
//! ink stroke take from one device to the other, through a real
//! inkstead-sync server and over the LAN (loopback with the fake discovery
//! of `tests/lan.rs`), also while a large file is being transferred.
//!
//! Each test takes several samples and checks the median (and that no
//! sample is extreme), so one slow sample on a busy machine does not fail
//! it. Set `INKSTEAD_LATENCY_SAMPLES` for more samples; the numbers are
//! printed (`cargo test --test latency -- --nocapture`).

use std::collections::HashMap;
use std::fs;
use std::net::TcpListener;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::{Arc, Mutex, OnceLock, Weak};
use std::time::{Duration, Instant};

use inkstead_core::{
    Color, InkPoint, LanAdapter, Library, NotebookId, OpenOptions, StrokeStyle, Tool, Transport,
};

/// Median bound for one edit to arrive (the M2b measurement was 0.25 to
/// 0.5 s on devices; on loopback it is far below).
const MEDIAN_BOUND: Duration = Duration::from_millis(1000);
/// No single sample may take longer than this.
const MAX_BOUND: Duration = Duration::from_millis(3000);

fn samples() -> usize {
    std::env::var("INKSTEAD_LATENCY_SAMPLES")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or(10)
}

// The server, as in tests/sync.rs.

fn server_binary() -> PathBuf {
    static BIN: OnceLock<PathBuf> = OnceLock::new();
    BIN.get_or_init(|| {
        if let Some(bin) = std::env::var_os("SYNC_SERVER_BIN") {
            return PathBuf::from(bin);
        }
        let core = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let manifest = core.join("../sync-server/Cargo.toml");
        let target = core.join("target/sync-server");
        let status = Command::new(env!("CARGO"))
            .args(["build", "--quiet", "--locked", "--manifest-path"])
            .arg(&manifest)
            .arg("--target-dir")
            .arg(&target)
            .status()
            .expect("cargo runs");
        assert!(status.success(), "building the sync server failed");
        target.join("debug/inkstead-sync")
    })
    .clone()
}

struct Server {
    child: Child,
    url: String,
    _dir: tempfile::TempDir,
}

impl Drop for Server {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}

fn start_server() -> Server {
    let dir = tempfile::tempdir().unwrap();
    let port = TcpListener::bind("127.0.0.1:0")
        .unwrap()
        .local_addr()
        .unwrap()
        .port();
    let child = Command::new(server_binary())
        .env_clear()
        .env("PATH", std::env::var_os("PATH").unwrap_or_default())
        .env("INKSTEAD_LISTEN", format!("127.0.0.1:{port}"))
        .env("INKSTEAD_DATA_DIR", dir.path())
        .env("INKSTEAD_REGISTRATION", "open")
        .env("INKSTEAD_LOG", "warn")
        .stdout(Stdio::null())
        .stderr(Stdio::inherit())
        .spawn()
        .expect("the sync server starts");
    let deadline = Instant::now() + Duration::from_secs(20);
    while std::net::TcpStream::connect(("127.0.0.1", port)).is_err() {
        assert!(Instant::now() < deadline, "the sync server did not start");
        std::thread::sleep(Duration::from_millis(20));
    }
    Server {
        child,
        url: format!("http://127.0.0.1:{port}"),
        _dir: dir,
    }
}

// The fake network, as in tests/lan.rs.

type Advertised = (u16, HashMap<String, String>, usize);

#[derive(Default)]
struct Net {
    services: Mutex<HashMap<String, Advertised>>,
    browsers: Mutex<Vec<(usize, Weak<Library>)>>,
    next: Mutex<usize>,
}

struct FakeAdapter {
    net: Arc<Net>,
    id: usize,
    lib: Weak<Library>,
    mine: Mutex<Option<String>>,
}

impl Net {
    fn adapter(self: &Arc<Self>, lib: &Arc<Library>) -> Arc<dyn LanAdapter> {
        let id = {
            let mut n = self.next.lock().unwrap();
            *n += 1;
            *n
        };
        Arc::new(FakeAdapter {
            net: Arc::clone(self),
            id,
            lib: Arc::downgrade(lib),
            mine: Mutex::new(None),
        })
    }

    fn tell(&self, from: usize, f: impl Fn(&Library) + Send + 'static) {
        let targets: Vec<Weak<Library>> = self
            .browsers
            .lock()
            .unwrap()
            .iter()
            .filter(|(id, _)| *id != from)
            .map(|(_, l)| l.clone())
            .collect();
        std::thread::spawn(move || {
            std::thread::sleep(Duration::from_millis(20));
            for t in targets {
                if let Some(lib) = t.upgrade() {
                    f(&lib);
                }
            }
        });
    }
}

impl LanAdapter for FakeAdapter {
    fn start_advertising(&self, service_name: &str, port: u16, txt: &HashMap<String, String>) {
        *self.mine.lock().unwrap() = Some(service_name.to_owned());
        self.net
            .services
            .lock()
            .unwrap()
            .insert(service_name.to_owned(), (port, txt.clone(), self.id));
        let (name, txt) = (service_name.to_owned(), txt.clone());
        self.net.tell(self.id, move |lib| {
            lib.lan_service_found(&name, "127.0.0.1", port, &txt)
        });
    }

    fn stop_advertising(&self) {
        let Some(name) = self.mine.lock().unwrap().take() else {
            return;
        };
        self.net.services.lock().unwrap().remove(&name);
        self.net
            .tell(self.id, move |lib| lib.lan_service_lost(&name));
    }

    fn start_browsing(&self) {
        {
            let mut b = self.net.browsers.lock().unwrap();
            b.retain(|(id, _)| *id != self.id);
            b.push((self.id, self.lib.clone()));
        }
        let found: Vec<(String, u16, HashMap<String, String>)> = self
            .net
            .services
            .lock()
            .unwrap()
            .iter()
            .filter(|(_, (_, _, owner))| *owner != self.id)
            .map(|(n, (p, t, _))| (n.clone(), *p, t.clone()))
            .collect();
        let lib = self.lib.clone();
        std::thread::spawn(move || {
            std::thread::sleep(Duration::from_millis(20));
            if let Some(lib) = lib.upgrade() {
                for (n, p, t) in found {
                    lib.lan_service_found(&n, "127.0.0.1", p, &t);
                }
            }
        });
    }

    fn stop_browsing(&self) {
        self.net
            .browsers
            .lock()
            .unwrap()
            .retain(|(id, _)| *id != self.id);
    }
}

// Devices.

struct Device {
    lib: Arc<Library>,
    _root: tempfile::TempDir,
    _data: tempfile::TempDir,
}

impl Device {
    fn read(&self, rel: &str) -> Option<String> {
        fs::read_to_string(self.lib.root().join(rel)).ok()
    }
}

fn wait_until(what: &str, timeout_ms: u64, mut f: impl FnMut() -> bool) -> Duration {
    let start = Instant::now();
    while !f() {
        assert!(
            start.elapsed() < Duration::from_millis(timeout_ms),
            "timed out waiting for: {what}"
        );
        std::thread::sleep(Duration::from_millis(2));
    }
    start.elapsed()
}

/// Two devices of one library. With a server and `lan` false, LAN sync is
/// off on both (the server path only); with `lan` they also find each
/// other on the fake LAN.
fn pair_with(server: Option<&Server>, lan: bool) -> (Device, Device, Arc<Net>) {
    let net = Arc::new(Net::default());
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_shared(
        root.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    if lan {
        lib.set_lan_adapter(Some(net.adapter(&lib)));
    } else {
        lib.set_lan_enabled(false).unwrap();
    }
    lib.enable_sync(
        server.map_or("", |s| s.url.as_str()),
        "Study iPad",
        "ipados",
    )
    .unwrap();
    if server.is_some() {
        assert!(lib.wait_synced_for_test(20_000), "{:?}", lib.sync_status());
    }
    let a = Device {
        lib,
        _root: root,
        _data: data,
    };

    let offer = a.lib.pairing_offer().unwrap();
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let pending = inkstead_core::sync::start_join(
        &offer.qr_payload,
        None,
        root.path().to_str().unwrap(),
        data.path().to_str().unwrap(),
        "Galaxy Tab",
        "android",
    )
    .unwrap();
    wait_until("the request on A", 10_000, || {
        a.lib.pairing_request().is_some()
    });
    let request = a.lib.pairing_request().unwrap();
    a.lib.answer_pairing(&request.id, true).unwrap();
    let lib = pending.finish().unwrap();
    if lan {
        lib.set_lan_adapter(Some(net.adapter(&lib)));
    } else {
        lib.set_lan_enabled(false).unwrap();
    }
    let b = Device {
        lib,
        _root: root,
        _data: data,
    };
    if lan {
        wait_until("A and B connected", 15_000, || {
            a.lib.sync_status().lan_peers == 1 && b.lib.sync_status().lan_peers == 1
        });
    }
    if server.is_some() {
        assert!(b.lib.wait_synced_for_test(20_000));
        let s = a.lib.sync_status();
        assert_eq!(s.transports.contains(&Transport::Lan), lan, "{s:?}");
    }
    (a, b, net)
}

fn pair(server: Option<&Server>) -> (Device, Device, Arc<Net>) {
    pair_with(server, server.is_none())
}

fn stats(label: &str, mut v: Vec<Duration>) -> (Duration, Duration) {
    v.sort();
    let median = v[v.len() / 2];
    let max = *v.last().unwrap();
    let ms: Vec<String> = v.iter().map(|d| format!("{}", d.as_millis())).collect();
    eprintln!(
        "LATENCY {label}: median {} ms, min {} ms, max {} ms, samples [{}]",
        median.as_millis(),
        v[0].as_millis(),
        max.as_millis(),
        ms.join(", ")
    );
    (median, max)
}

fn check(label: &str, v: Vec<Duration>) {
    let (median, max) = stats(label, v);
    assert!(
        median < MEDIAN_BOUND,
        "{label}: median {median:?} is over {MEDIAN_BOUND:?}"
    );
    assert!(max < MAX_BOUND, "{label}: a sample took {max:?}");
}

/// Keystroke-sized edits: one character appended on A, saved as the app
/// does, until B's file has it.
fn markdown_samples(a: &Device, b: &Device, n: usize) -> Vec<Duration> {
    a.lib.create_note("", "Latency").unwrap();
    wait_until("the note on B", 20_000, || b.read("Latency.md").is_some());
    let note = a.lib.open_note("Latency.md").unwrap();
    let mut out = Vec::new();
    for i in 0..n {
        std::thread::sleep(Duration::from_millis(150));
        let ch = char::from(b'a' + (i % 26) as u8).to_string();
        let start = Instant::now();
        let end = note.len_utf16();
        note.replace(end, 0, &ch).unwrap();
        note.save().unwrap();
        let expected = note.text();
        let mut last = Instant::now();
        loop {
            if b.read("Latency.md").as_deref() == Some(expected.as_str()) {
                break;
            }
            assert!(
                start.elapsed() < Duration::from_secs(30),
                "edit {i} never arrived: {:?} / {:?}",
                b.read("Latency.md"),
                b.lib.sync_status()
            );
            if last.elapsed() > Duration::from_secs(5) {
                eprintln!("  still waiting for edit {i}: {:?}", b.lib.sync_status());
                last = Instant::now();
            }
            std::thread::sleep(Duration::from_millis(1));
        }
        out.push(start.elapsed());
    }
    out
}

/// One stroke at a time on A's open page, until B's open page has it.
fn ink_samples(a: &Device, b: &Device, n: usize) -> Vec<Duration> {
    let book = a.lib.create_notebook_in("", "Sketches").unwrap();
    let nb = NotebookId::parse(book.notebook_id.as_deref().unwrap()).unwrap();
    wait_until("the notebook on B", 20_000, || {
        b.lib.root().join(&book.path).join("book.json").is_file()
    });
    let book_a = a.lib.open_notebook_shared(&nb).unwrap();
    let page = book_a.lock().unwrap().pages()[0].id.clone();
    let book_b = b.lib.open_notebook_shared(&nb).unwrap();
    let editor_b = book_b.lock().unwrap().open_editor(&page).unwrap();
    let editor_a = book_a.lock().unwrap().open_editor(&page).unwrap();
    let mut out = Vec::new();
    for i in 0..n {
        std::thread::sleep(Duration::from_millis(150));
        let x = 1000 + 200 * i as i32;
        let start = Instant::now();
        {
            let mut ed = editor_a.lock().unwrap();
            ed.add_stroke(
                StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0),
                vec![
                    InkPoint {
                        x,
                        y: 1000,
                        pressure: 5000,
                        altitude: 0,
                        azimuth: 0,
                        t: 10,
                        roll: 0,
                    },
                    InkPoint {
                        x: x + 100,
                        y: 2000,
                        pressure: 5000,
                        altitude: 0,
                        azimuth: 0,
                        t: 20,
                        roll: 0,
                    },
                ],
            )
            .unwrap();
            ed.save().unwrap();
        }
        loop {
            if editor_b.lock().unwrap().has_remote_change() {
                break;
            }
            assert!(
                start.elapsed() < Duration::from_secs(30),
                "stroke {i} never arrived: {:?}",
                b.lib.sync_status()
            );
            std::thread::sleep(Duration::from_millis(1));
        }
        out.push(start.elapsed());
        let change = editor_b.lock().unwrap().take_remote_change().unwrap();
        assert_eq!(change.added.len(), 1);
    }
    out
}

/// A file of `mb` megabytes that does not compress.
fn big_file(dir: &Path, mb: usize) -> PathBuf {
    let path = dir.join("lecture.bin");
    let mut bytes = vec![0u8; mb * 1024 * 1024];
    let mut x: u64 = 0x9e37_79b9_7f4a_7c15;
    for chunk in bytes.chunks_mut(8) {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        chunk.copy_from_slice(&x.to_le_bytes()[..chunk.len()]);
    }
    fs::write(&path, &bytes).unwrap();
    path
}

/// A library like a student's after a term: folders of notes, notebooks
/// with ink, documents (two of them several megabytes), a trash.
fn populate(lib: &Library, tmp: &Path) {
    let body = "Lorem ipsum dolor sit amet, consectetur adipiscing elit. ".repeat(30);
    for f in 0..8 {
        let folder = format!("Course {f}");
        lib.create_folder("", &folder).unwrap();
        for n in 0..30 {
            let item = lib.create_note(&folder, &format!("Lecture {n}")).unwrap();
            let note = lib.open_note(&item.path).unwrap();
            note.replace(note.len_utf16(), 0, &body).unwrap();
            note.save().unwrap();
        }
    }
    for b in 0..6 {
        let book = lib
            .create_notebook_in("", &format!("Notebook {b}"))
            .unwrap();
        let nb = NotebookId::parse(book.notebook_id.as_deref().unwrap()).unwrap();
        let shared = lib.open_notebook_shared(&nb).unwrap();
        let page = shared.lock().unwrap().pages()[0].id.clone();
        let editor = shared.lock().unwrap().open_editor(&page).unwrap();
        let mut ed = editor.lock().unwrap();
        for s in 0..40 {
            let points: Vec<InkPoint> = (0..60)
                .map(|i| InkPoint {
                    x: 100 * s + i,
                    y: 1000 + 10 * i,
                    pressure: 5000,
                    altitude: 0,
                    azimuth: 0,
                    t: i,
                    roll: 0,
                })
                .collect();
            ed.add_stroke(
                StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0),
                points,
            )
            .unwrap();
        }
        ed.save().unwrap();
    }
    for t in 0..10 {
        lib.trash_item(&format!("Course 0/Lecture {t}.md")).unwrap();
    }
    let docs = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/documents");
    lib.import_file(docs.join("text.pdf").to_str().unwrap(), "")
        .unwrap();
    lib.import_file(docs.join("book.epub").to_str().unwrap(), "")
        .unwrap();
    for (i, mb) in [4usize, 3].iter().enumerate() {
        let dir = tmp.join(format!("d{i}"));
        fs::create_dir_all(&dir).unwrap();
        lib.import_file(big_file(&dir, *mb).to_str().unwrap(), "Course 1")
            .unwrap();
    }
}

/// Waits until B has A's library (the notes and the documents).
fn wait_full(b: &Device) {
    wait_until("the library on B", 180_000, || {
        b.read("Course 7/Lecture 29.md")
            .is_some_and(|t| t.contains("Lorem"))
            && b.lib.root().join("Course 1/lecture.bin").is_file()
            && b.lib.root().join("text.pdf").is_file()
    });
}

#[test]
fn server_path_latency_in_a_full_library() {
    let server = start_server();
    let (a, b, _net) = pair(Some(&server));
    let tmp = tempfile::tempdir().unwrap();
    let t = Instant::now();
    populate(&a.lib, tmp.path());
    eprintln!("populated in {:?}", t.elapsed());
    wait_full(&b);
    eprintln!("on B after {:?}", t.elapsed());
    let n = samples();
    check(
        "server markdown (full library)",
        markdown_samples(&a, &b, n),
    );
    check("server ink (full library)", ink_samples(&a, &b, n));
}

#[test]
fn lan_path_latency_in_a_full_library() {
    let (a, b, _net) = pair(None);
    let tmp = tempfile::tempdir().unwrap();
    let t = Instant::now();
    populate(&a.lib, tmp.path());
    eprintln!("populated in {:?}", t.elapsed());
    wait_full(&b);
    eprintln!("on B after {:?}", t.elapsed());
    let n = samples();
    check("lan markdown (full library)", markdown_samples(&a, &b, n));
    check("lan ink (full library)", ink_samples(&a, &b, n));
}

#[test]
fn server_path_latency() {
    let server = start_server();
    let (a, b, _net) = pair(Some(&server));
    let n = samples();
    check("server markdown", markdown_samples(&a, &b, n));
    check("server ink", ink_samples(&a, &b, n));
}

/// With both, each change comes twice and is applied once, as fast.
#[test]
fn server_and_lan_together_latency() {
    let server = start_server();
    let (a, b, _net) = pair_with(Some(&server), true);
    let (_, skipped) = b.lib.sync_stats_for_test();
    let n = samples();
    check("server+lan markdown", markdown_samples(&a, &b, n));
    check("server+lan ink", ink_samples(&a, &b, n));
    wait_until("the second copies skipped", 10_000, || {
        b.lib.sync_stats_for_test().1 > skipped
    });
}

#[test]
fn lan_path_latency() {
    let (a, b, _net) = pair(None);
    let n = samples();
    check("lan markdown", markdown_samples(&a, &b, n));
    check("lan ink", ink_samples(&a, &b, n));
}

/// Edits keep arriving quickly while a large file goes to the other device
/// over the LAN, on a network as slow as a busy Wi-Fi (3 MB/s).
#[test]
fn lan_latency_during_a_large_transfer() {
    Library::set_lan_bandwidth_for_test(3_000_000);
    let (a, b, _net) = pair(None);
    let tmp = tempfile::tempdir().unwrap();
    a.lib
        .import_file(big_file(tmp.path(), 48).to_str().unwrap(), "")
        .unwrap();
    wait_until("the transfer under way", 30_000, || {
        b.lib.blob_stats_for_test().3 > 0
    });
    let n = samples();
    let md = markdown_samples(&a, &b, n);
    let ink = ink_samples(&a, &b, n);
    let transferring = !b.lib.root().join("lecture.bin").is_file();
    eprintln!(
        "transfer still running at the end: {transferring} ({} bytes in)",
        b.lib.blob_stats_for_test().3
    );
    Library::set_lan_bandwidth_for_test(0);
    check("lan markdown during transfer", md);
    check("lan ink during transfer", ink);
}

/// Edits keep arriving quickly through the server while a large file is
/// uploaded there and downloaded by the other device.
#[test]
fn server_latency_during_a_large_transfer() {
    let server = start_server();
    let (a, b, _net) = pair(Some(&server));
    let tmp = tempfile::tempdir().unwrap();
    a.lib
        .import_file(big_file(tmp.path(), 24).to_str().unwrap(), "")
        .unwrap();
    let n = samples();
    let md = markdown_samples(&a, &b, n);
    let ink = ink_samples(&a, &b, n);
    check("server markdown during transfer", md);
    check("server ink during transfer", ink);
    let t = Instant::now();
    wait_until("the file on B", 60_000, || {
        b.lib.root().join("lecture.bin").is_file()
    });
    eprintln!("the file was on B {:?} after the last edit", t.elapsed());
}
