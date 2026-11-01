// SPDX-License-Identifier: GPL-3.0-or-later

//! Libraries syncing over the local network (SYN-09), on loopback.
//!
//! Discovery is a fake adapter: every library in the test sees the others'
//! advertisements, as Bonjour or NSD would on one network. The sessions
//! themselves are real TCP connections with the Noise handshake.

use std::collections::HashMap;
use std::fs;
use std::net::TcpListener;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::{Arc, Mutex, OnceLock, Weak};
use std::time::{Duration, Instant};

use inkstead_core::{LanAdapter, Library, OpenOptions, Transport};

// The fake network.

/// A service on the network: port, TXT and the adapter that advertises it.
type Advertised = (u16, HashMap<String, String>, usize);

#[derive(Default)]
struct Net {
    /// service name to (port, TXT, the advertising adapter).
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

    /// Tells each browsing library except `from` (later, on another
    /// thread, as a real browser would).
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
        assert_eq!(txt.get("v").map(String::as_str), Some("1"));
        assert_eq!(txt.len(), 2, "only v and h: {txt:?}");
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

fn new_library() -> (Arc<Library>, tempfile::TempDir, tempfile::TempDir) {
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
    (lib, root, data)
}

fn first_device(net: &Arc<Net>, server_url: &str) -> Device {
    let (lib, root, data) = new_library();
    lib.set_lan_adapter(Some(net.adapter(&lib)));
    lib.enable_sync(server_url, "Study iPad", "ipados").unwrap();
    Device {
        lib,
        _root: root,
        _data: data,
    }
}

/// Joins `from`'s library with its QR payload and the same approval flow
/// as a server pairing.
fn join(net: &Arc<Net>, from: &Device, name: &str) -> Device {
    let offer = from.lib.pairing_offer().unwrap();
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let pending = inkstead_core::sync::start_join(
        &offer.qr_payload,
        None,
        root.path().to_str().unwrap(),
        data.path().to_str().unwrap(),
        name,
        "android",
    )
    .unwrap();
    let code = pending.confirm_code();
    wait_until("the request on the offering device", 10_000, || {
        from.lib.pairing_request().is_some()
    });
    let request = from.lib.pairing_request().unwrap();
    assert_eq!(request.confirm_code, code);
    assert_eq!(request.device_name, name);
    from.lib.answer_pairing(true).unwrap();
    let lib = pending.finish().unwrap();
    lib.set_lan_adapter(Some(net.adapter(&lib)));
    Device {
        lib,
        _root: root,
        _data: data,
    }
}

fn wait_until(what: &str, timeout_ms: u64, mut f: impl FnMut() -> bool) -> Duration {
    let start = Instant::now();
    while !f() {
        assert!(
            start.elapsed() < Duration::from_millis(timeout_ms),
            "timed out waiting for: {what}"
        );
        std::thread::sleep(Duration::from_millis(10));
    }
    start.elapsed()
}

#[test]
fn two_and_three_devices_sync_over_the_lan_without_a_server() {
    let net = Arc::new(Net::default());
    let a = first_device(&net, "");
    assert!(a.lib.sync_status().server.is_none());
    assert!(a.lib.lan_enabled());
    a.lib.create_folder("", "Biology").unwrap();
    a.lib.create_note("Biology", "Cells").unwrap();
    let offer = a.lib.pairing_offer().unwrap();
    assert!(
        offer.qr_payload.contains("s=lan") && offer.qr_payload.contains("&a="),
        "{}",
        offer.qr_payload
    );

    let b = join(&net, &a, "Galaxy Tab");
    wait_until("the note on B", 10_000, || {
        b.read("Biology/Cells.md").as_deref() == Some("# Cells\n")
    });
    wait_until("A lists B", 10_000, || a.lib.devices().len() == 2);
    let peers = a.lib.lan_peers();
    assert_eq!(peers.len(), 1);
    assert_eq!(peers[0].name, "Galaxy Tab");
    wait_until("A and B connected", 10_000, || {
        a.lib.sync_status().lan_peers == 1
            && a.lib.sync_status().transports.contains(&Transport::Lan)
    });

    // A third device; B and C find each other through discovery too.
    let c = join(&net, &a, "Phone");
    wait_until("the note on C", 10_000, || {
        c.read("Biology/Cells.md").is_some()
    });
    wait_until("B lists C", 10_000, || b.lib.devices().len() == 3);
    wait_until("B and C connected", 10_000, || {
        b.lib.sync_status().lan_peers == 2
    });

    // Live edits travel both ways.
    let note_a = a.lib.open_note("Biology/Cells.md").unwrap();
    note_a.replace(8, 0, "Mitochondria\n").unwrap();
    note_a.save().unwrap();
    let took = wait_until("the edit on C", 10_000, || {
        c.read("Biology/Cells.md").as_deref() == Some("# Cells\nMitochondria\n")
    });
    eprintln!("edit from A reached C over the LAN in {took:?}");
    c.lib.create_note("Biology", "Ribosomes").unwrap();
    wait_until("C's note on A and B", 10_000, || {
        a.read("Biology/Ribosomes.md").is_some() && b.read("Biology/Ribosomes.md").is_some()
    });

    // Turned off on B: B drops out; back on, it catches up.
    b.lib.set_lan_enabled(false).unwrap();
    assert!(!b.lib.lan_enabled());
    wait_until("B gone", 10_000, || a.lib.sync_status().lan_peers == 1);
    a.lib.create_note("Biology", "Membranes").unwrap();
    std::thread::sleep(Duration::from_millis(300));
    assert!(b.read("Biology/Membranes.md").is_none());
    b.lib.set_lan_enabled(true).unwrap();
    wait_until("B caught up", 10_000, || {
        b.read("Biology/Membranes.md").is_some()
    });

    // B may have caught up through C; wait for all three links.
    wait_until("all connected again", 15_000, || {
        a.lib.sync_status().lan_peers == 2 && b.lib.sync_status().lan_peers == 2
    });

    // Removing C: A and B rotate the key; C stops getting changes.
    let c_id = c
        .lib
        .devices()
        .into_iter()
        .find(|d| d.this_device)
        .unwrap()
        .id;
    a.lib.revoke_device(&c_id).unwrap();
    wait_until("B no longer lists C", 15_000, || b.lib.devices().len() == 2);
    a.lib.create_note("Biology", "Secret").unwrap();
    wait_until("the note on B", 10_000, || {
        b.read("Biology/Secret.md").is_some()
    });
    std::thread::sleep(Duration::from_millis(500));
    assert!(c.read("Biology/Secret.md").is_none());
}

// A server too: the same message comes both ways and is applied once.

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

#[test]
fn server_and_lan_together_without_duplicates() {
    let server = start_server();
    let net = Arc::new(Net::default());
    let a = first_device(&net, &server.url);
    assert!(
        a.lib.wait_synced_for_test(20_000),
        "{:?}",
        a.lib.sync_status()
    );
    a.lib.create_note("", "Shared").unwrap();
    let b = join(&net, &a, "Galaxy Tab");
    assert!(b.lib.wait_synced_for_test(20_000));
    wait_until("the note on B", 10_000, || b.read("Shared.md").is_some());
    wait_until("both transports on A", 10_000, || {
        let s = a.lib.sync_status();
        s.transports.contains(&Transport::Server) && s.transports.contains(&Transport::Lan)
    });

    // Every edit reaches B through the server and over the LAN; each is
    // applied once and the second copy skipped.
    let (_, skipped_before) = b.lib.sync_stats_for_test();
    let note = a.lib.open_note("Shared.md").unwrap();
    for word in ["one\n", "two\n", "three\n"] {
        let end = note.text().encode_utf16().count() as u32;
        note.replace(end, 0, word).unwrap();
        note.save().unwrap();
        std::thread::sleep(Duration::from_millis(100));
    }
    wait_until("the edits on B", 10_000, || {
        b.read("Shared.md").as_deref() == Some("# Shared\none\ntwo\nthree\n")
    });
    wait_until("the second copies skipped", 10_000, || {
        b.lib.sync_stats_for_test().1 > skipped_before
    });
    std::thread::sleep(Duration::from_millis(500));
    assert_eq!(
        b.read("Shared.md").as_deref(),
        Some("# Shared\none\ntwo\nthree\n")
    );

    // The server goes away: the LAN carries on.
    drop(server);
    a.lib.create_note("", "While the server is down").unwrap();
    wait_until("the note over the LAN", 10_000, || {
        b.read("While the server is down.md").is_some()
    });
    let s = b.lib.sync_status();
    assert!(s.transports.contains(&Transport::Lan), "{s:?}");
    assert_eq!(s.lan_peers, 1);
    assert_eq!(s.state, inkstead_core::SyncState::Online, "{s:?}");

    // LAN contact alone moves "last synced" on both devices (the sender
    // too, once the other device acknowledges) and "last seen" in the
    // device list, which otherwise comes from the server.
    std::thread::sleep(Duration::from_millis(1_500));
    let t = now_ms();
    a.lib.create_note("", "Only over the LAN").unwrap();
    wait_until("the note on B", 10_000, || {
        b.read("Only over the LAN.md").is_some()
    });
    wait_until("last synced on A", 10_000, || {
        a.lib.sync_status().last_synced_ms >= t
    });
    wait_until("last synced on B", 10_000, || {
        b.lib.sync_status().last_synced_ms >= t
    });
    for (lib, other) in [(&a.lib, "Galaxy Tab"), (&b.lib, "Study iPad")] {
        let d = lib.devices().into_iter().find(|d| d.name == other).unwrap();
        assert!(d.last_seen_ms >= t, "{d:?} {t}");
    }
}

#[test]
fn lan_contact_updates_last_synced_and_last_seen() {
    let net = Arc::new(Net::default());
    let a = first_device(&net, "");
    let b = join(&net, &a, "Galaxy Tab");
    wait_until("A and B connected", 10_000, || {
        a.lib.sync_status().lan_peers == 1 && b.lib.sync_status().lan_peers == 1
    });
    std::thread::sleep(Duration::from_millis(50));
    let t = now_ms();
    a.lib.create_note("", "Ping").unwrap();
    wait_until("the note on B", 10_000, || b.read("Ping.md").is_some());
    // B applied it; A heard B's acknowledgement.
    wait_until("last synced on B", 10_000, || {
        b.lib.sync_status().last_synced_ms >= t
    });
    wait_until("last synced on A", 10_000, || {
        a.lib.sync_status().last_synced_ms >= t
    });
    let seen = |lib: &Library, name: &str| {
        lib.devices()
            .into_iter()
            .find(|d| d.name == name)
            .map(|d| d.last_seen_ms)
            .unwrap()
    };
    assert!(seen(&a.lib, "Galaxy Tab") >= t);
    assert!(seen(&b.lib, "Study iPad") >= t);

    // After the session ends the stored time stays.
    b.lib.set_lan_enabled(false).unwrap();
    wait_until("B gone", 10_000, || a.lib.sync_status().lan_peers == 0);
    let after = now_ms();
    std::thread::sleep(Duration::from_millis(50));
    let last = seen(&a.lib, "Galaxy Tab");
    assert!(last >= t && last <= after, "{last} {t} {after}");
}

fn now_ms() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_millis() as i64
}

// Files over the LAN (SYN-18), without a server.

fn fixture(name: &str) -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("tests/fixtures/documents")
        .join(name)
}

/// A PDF with a highlight and ink, and an EPUB with a highlight. False
/// when this build cannot open PDFs in tests (PDFium built in but not
/// found): then the PDF has no annotations.
fn annotate(lib: &Library) -> bool {
    use inkstead_core::docann::AnnKind;
    use inkstead_core::document::DocRect;
    use inkstead_core::{Color, InkPoint, StrokeStyle, Tool};
    lib.import_file(fixture("text.pdf").to_str().unwrap(), "")
        .unwrap();
    lib.import_file(fixture("book.epub").to_str().unwrap(), "")
        .unwrap();
    annotate_epub(lib);
    let Ok(doc) = lib.open_document("text.pdf") else {
        return false;
    };
    doc.set_page_size(0, 595.28, 841.89);
    doc.add_highlight(
        AnnKind::Highlight,
        Some(0),
        &[DocRect {
            x: 72.0,
            y: 100.0,
            width: 100.0,
            height: 12.0,
        }],
        None,
        "The cell".into(),
        "yellow",
        "From A".into(),
    )
    .unwrap();
    let (book, page) = doc.ink_page(0).unwrap();
    {
        let nb = book.lock().unwrap();
        let editor = nb.open_editor(&page).unwrap();
        let mut editor = editor.lock().unwrap();
        let points: Vec<InkPoint> = (0..10)
            .map(|i| InkPoint::new(100.0 + f64::from(i) * 5.0, 300.0, i * 8))
            .collect();
        let pen = StrokeStyle::for_pen(Tool::Fountain, Color::parse("#1A1A1A").unwrap(), 2.0);
        editor.add_stroke(pen, points).unwrap();
        editor.save().unwrap();
    }
    doc.close().unwrap();
    true
}

fn annotate_epub(lib: &Library) {
    use inkstead_core::docann::AnnKind;
    let epub = lib.open_document("book.epub").unwrap();
    let locator = r#"{"href":"/OEBPS/text/ch2.xhtml","locations":{"progression":0.5},"text":{"highlight":"double layer","before":"Lipids form a ","after":"."}}"#;
    epub.add_highlight(
        AnnKind::Highlight,
        None,
        &[],
        Some(locator.into()),
        String::new(),
        "blue",
        "Over lipiden".into(),
    )
    .unwrap();
    epub.close().unwrap();
}

#[test]
fn files_travel_over_the_lan_without_a_server() {
    let net = Arc::new(Net::default());
    let a = first_device(&net, "");
    let pdf_ok = annotate(&a.lib);
    wait_until("blob references on A", 10_000, || {
        a.lib.blob_ref_for_test("text.pdf").is_some()
            && a.lib.blob_ref_for_test("book.epub").is_some()
    });
    let b = join(&net, &a, "Galaxy Tab");
    for name in ["text.pdf", "book.epub"] {
        let want = fs::read(fixture(name)).unwrap();
        wait_until(name, 20_000, || {
            fs::read(b.lib.root().join(name)).ok().as_deref() == Some(want.as_slice())
        });
    }
    wait_until("the companions on B", 10_000, || {
        b.read("book.epub.md")
            .is_some_and(|m| m.contains("Over lipiden"))
            && (!pdf_ok
                || (b.read("text.pdf.md").is_some_and(|m| m.contains("From A"))
                    && b.lib.root().join("text.pdf.ink/book.json").is_file()))
    });
    if pdf_ok {
        let doc = b.lib.open_document("text.pdf").unwrap();
        assert_eq!(doc.highlights()[0].note, "From A");
    }
    let (_, lan, cloud, _) = b.lib.blob_stats_for_test();
    assert_eq!((lan, cloud), (2, 0));

    // A file added later, on B this time, reaches A.
    let src = tempfile::tempdir().unwrap();
    let image: Vec<u8> = (0..70_000u32).map(|i| (i * 7 % 251) as u8).collect();
    fs::write(src.path().join("Diagram.png"), &image).unwrap();
    b.lib
        .import_file(src.path().join("Diagram.png").to_str().unwrap(), "")
        .unwrap();
    wait_until("the image on A", 20_000, || {
        fs::read(a.lib.root().join("Diagram.png")).ok().as_deref() == Some(image.as_slice())
    });
}

/// A picture placed in a notebook reaches the other device over the LAN.
#[test]
fn notebook_assets_travel_over_the_lan() {
    let net = Arc::new(Net::default());
    let a = first_device(&net, "");
    let b = join(&net, &a, "Galaxy Tab");
    let summary = b.lib.create_notebook("Lab").unwrap();
    let book = b
        .lib
        .open_notebook(&inkstead_core::NotebookId::parse(&summary.id).unwrap())
        .unwrap();
    let photo: Vec<u8> = (0..50_000u32).map(|i| (i * 11 % 251) as u8).collect();
    let src = book.add_asset(&photo, "png").unwrap();
    b.lib.sync_now();
    wait_until("the picture on A", 20_000, || {
        fs::read(a.lib.root().join("Lab.ink").join(&src))
            .ok()
            .as_deref()
            == Some(photo.as_slice())
    });
    let (_, lan, _, _) = a.lib.blob_stats_for_test();
    assert_eq!(lan, 1);
}

/// A recording in a notebook reaches the other device over the LAN.
#[test]
fn recordings_travel_over_the_lan() {
    let net = Arc::new(Net::default());
    let a = first_device(&net, "");
    let b = join(&net, &a, "Galaxy Tab");
    let summary = b.lib.create_notebook("Lab").unwrap();
    let id = inkstead_core::NotebookId::parse(&summary.id).unwrap();
    let src = tempfile::tempdir().unwrap();
    let file = src.path().join("interview.aac");
    fs::write(&file, include_bytes!("fixtures/tone.aac")).unwrap();
    let r = b.lib.import_recording(&id, &file, "").unwrap();
    b.lib.sync_now();
    let rel = format!("Lab.ink/audio/{}", r.file);
    wait_until("the recording on A", 20_000, || {
        fs::read(a.lib.root().join(&rel)).ok().as_deref()
            == Some(include_bytes!("fixtures/tone.aac").as_slice())
    });
    let on_a = a.lib.open_notebook(&id).unwrap().recordings();
    assert_eq!(on_a, vec![r]);
}

/// A big file cut off halfway goes on from where it stopped.
#[test]
fn a_cut_off_file_resumes() {
    // Small parts and a pause before each, so the cut comes halfway.
    Library::set_blob_parts_for_test(64 * 1024, 15);
    let net = Arc::new(Net::default());
    let a = first_device(&net, "");
    let src = tempfile::tempdir().unwrap();
    let big: Vec<u8> = (0..3_000_000u32)
        .map(|i| (i.wrapping_mul(2_654_435_761) >> 13) as u8)
        .collect();
    fs::write(src.path().join("Scan.pdf"), &big).unwrap();
    a.lib
        .import_file(src.path().join("Scan.pdf").to_str().unwrap(), "")
        .unwrap();
    let b = join(&net, &a, "Galaxy Tab");
    wait_until("part of the file on B", 20_000, || {
        b.lib.blob_partial_bytes_for_test() > 1_000_000
    });
    b.lib.set_lan_enabled(false).unwrap();
    std::thread::sleep(Duration::from_millis(300));
    let kept = b.lib.blob_partial_bytes_for_test();
    assert!(kept > 1_000_000, "{kept}");
    assert!(b.read("Scan.pdf").is_none());
    b.lib.set_lan_enabled(true).unwrap();
    wait_until("the whole file on B", 30_000, || {
        fs::read(b.lib.root().join("Scan.pdf")).ok().as_deref() == Some(big.as_slice())
    });
    Library::set_blob_parts_for_test(0, 0);
    let (_, lan, _, bytes) = b.lib.blob_stats_for_test();
    assert_eq!(lan, 1);
    // Sealed size is the file plus 44 bytes; nothing was fetched twice.
    let sealed = big.len() as u64 + 44;
    assert!(bytes < sealed + 64 * 1024, "{bytes} for {sealed}");
    assert_eq!(b.lib.blob_partial_bytes_for_test(), 0);
}

/// Files imported before sync was turned on get their blob references.
#[test]
fn files_from_before_sync_get_references() {
    let (lib, _root, _data) = new_library();
    lib.import_file(fixture("text.pdf").to_str().unwrap(), "")
        .unwrap();
    assert!(lib.blob_ref_for_test("text.pdf").is_none());
    lib.enable_sync("", "Study iPad", "ipados").unwrap();
    wait_until("the reference", 10_000, || {
        lib.blob_ref_for_test("text.pdf").is_some()
    });
    let (_, size) = lib.blob_ref_for_test("text.pdf").unwrap();
    assert_eq!(size, fs::metadata(fixture("text.pdf")).unwrap().len());
}

/// With a server and the LAN, a file is downloaded once (whichever
/// transport has it first), and the server gets it for devices that only
/// use the server.
#[test]
fn files_with_server_and_lan_download_once() {
    let server = start_server();
    let net = Arc::new(Net::default());
    let a = first_device(&net, &server.url);
    assert!(a.lib.wait_synced_for_test(20_000));
    annotate(&a.lib);
    let b = join(&net, &a, "Galaxy Tab");
    for name in ["text.pdf", "book.epub"] {
        let want = fs::read(fixture(name)).unwrap();
        wait_until(name, 20_000, || {
            fs::read(b.lib.root().join(name)).ok().as_deref() == Some(want.as_slice())
        });
    }
    std::thread::sleep(Duration::from_millis(1_000));
    let (server_n, lan_n, cloud_n, _) = b.lib.blob_stats_for_test();
    assert_eq!(
        server_n + lan_n + cloud_n,
        2,
        "{server_n} {lan_n} {cloud_n}"
    );

    // A device that only uses the server (no LAN discovery) gets the
    // files from there.
    let offer = a.lib.pairing_offer().unwrap();
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let pending = inkstead_core::sync::start_join(
        &offer.qr_payload,
        None,
        root.path().to_str().unwrap(),
        data.path().to_str().unwrap(),
        "Phone",
        "android",
    )
    .unwrap();
    wait_until("the request", 10_000, || a.lib.pairing_request().is_some());
    a.lib.answer_pairing(true).unwrap();
    let c = pending.finish().unwrap();
    c.set_lan_enabled(false).unwrap();
    let want = fs::read(fixture("text.pdf")).unwrap();
    wait_until("the PDF on C", 30_000, || {
        fs::read(c.root().join("text.pdf")).ok().as_deref() == Some(want.as_slice())
    });
    assert!(c.blob_stats_for_test().0 >= 1);
}

/// M9: folder colors and symbols, covers and pins reach the other device,
/// and changes made on both devices at once all apply.
#[test]
fn folder_looks_and_pins_travel_over_the_lan() {
    let net = Arc::new(Net::default());
    let a = first_device(&net, "");
    a.lib.create_folder("", "Biology").unwrap();
    a.lib.create_note("", "Plan").unwrap();
    let book = a.lib.create_notebook_in("", "Lab").unwrap();
    let b = join(&net, &a, "Galaxy Tab");
    wait_until("the folder on B", 10_000, || b.lib.item("Biology").is_ok());
    wait_until("the notebook on B", 10_000, || {
        b.lib.item(&book.path).is_ok()
    });

    a.lib.set_folder_color("Biology", Some("orange")).unwrap();
    a.lib.set_pinned("Plan.md", true).unwrap();
    b.lib.set_folder_symbol("Biology", Some("science")).unwrap();
    let picture: Vec<u8> = [b"\x89PNG\r\n\x1a\n".as_slice(), &[5u8; 4000]].concat();
    b.lib
        .set_notebook_cover_image(&book.path, &picture, "png")
        .unwrap();
    a.lib.sync_now();
    b.lib.sync_now();

    for (name, lib) in [("A", &a.lib), ("B", &b.lib)] {
        wait_until(&format!("the folder looks on {name}"), 20_000, || {
            let folder = lib.item("Biology").unwrap();
            folder.color.as_deref() == Some("orange") && folder.symbol.as_deref() == Some("science")
        });
        wait_until(&format!("the pin on {name}"), 20_000, || {
            lib.pinned_items()
                .unwrap()
                .iter()
                .map(|i| i.path.clone())
                .collect::<Vec<_>>()
                == ["Plan.md"]
        });
        wait_until(&format!("the cover on {name}"), 20_000, || {
            lib.notebook_cover(&book.path, 300).as_deref() == Some(picture.as_slice())
        });
    }
}
