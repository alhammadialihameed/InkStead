// SPDX-License-Identifier: GPL-3.0-or-later

//! Libraries syncing through a real inkstead-sync server (M2b).
//!
//! The server is the `inkstead-sync` binary from `../sync-server`, started
//! on a free port for each test. It is built into `core/target/sync-server`
//! the first time, or taken from `SYNC_SERVER_BIN`. (The server can't be a
//! dev-dependency: it links a second copy of SQLite.)

use std::fs;
use std::net::TcpListener;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::{Arc, OnceLock};
use std::time::{Duration, Instant};

use inkstead_core::sync::SyncState;
use inkstead_core::{Library, OpenOptions, PairingState};

#[path = "common/server_command.rs"]
mod server_command;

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
    port: u16,
    dir: tempfile::TempDir,
}

impl Drop for Server {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}

fn spawn_server(port: u16, dir: &Path) -> Child {
    let child = server_command::isolated_server_command(&server_binary())
        .env("INKSTEAD_LISTEN", format!("127.0.0.1:{port}"))
        .env("INKSTEAD_DATA_DIR", dir)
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
    child
}

fn start_server() -> Server {
    let dir = tempfile::tempdir().unwrap();
    let port = TcpListener::bind("127.0.0.1:0")
        .unwrap()
        .local_addr()
        .unwrap()
        .port();
    Server {
        child: spawn_server(port, dir.path()),
        url: format!("http://127.0.0.1:{port}"),
        port,
        dir,
    }
}

impl Server {
    /// Stops the server for `down`, then starts it again on the same port
    /// and data.
    fn restart(&mut self, down: Duration) {
        let _ = self.child.kill();
        let _ = self.child.wait();
        std::thread::sleep(down);
        self.child = spawn_server(self.port, self.dir.path());
    }
}

/// A device: its library folder and its app data folder.
struct Device {
    lib: Arc<Library>,
    _root: tempfile::TempDir,
    _data: tempfile::TempDir,
}

impl Device {
    fn root(&self) -> &Path {
        self.lib.root()
    }

    fn read(&self, rel: &str) -> Option<String> {
        fs::read_to_string(self.root().join(rel)).ok()
    }
}

fn first_device(server: &Server) -> Device {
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
    lib.enable_sync(&server.url, "Study iPad", "ipados")
        .unwrap();
    assert!(lib.wait_synced_for_test(20_000), "{:?}", lib.sync_status());
    Device {
        lib,
        _root: root,
        _data: data,
    }
}

/// Joins `from`'s library: the new device starts, `from` sees the same
/// code and adds it.
fn join(from: &Device, offer: &str, server_url: Option<&str>, name: &str) -> Device {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let pending = inkstead_core::sync::start_join(
        offer,
        server_url,
        root.path().to_str().unwrap(),
        data.path().to_str().unwrap(),
        name,
        "android",
    )
    .unwrap();
    let code = pending.confirm_code();
    assert_eq!(code.len(), 6, "{code}");
    wait_until("the request on the offering device", 10_000, || {
        from.lib.pairing_request().is_some()
    });
    let request = from.lib.pairing_request().unwrap();
    assert_eq!(request.confirm_code, code);
    assert_eq!(request.device_name, name);
    from.lib.answer_pairing(&request.id, true).unwrap();
    let lib = pending.finish().unwrap();
    wait_until("the request cleared", 5_000, || {
        from.lib.pairing_request().is_none()
    });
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

fn settle(devices: &[&Device]) {
    for d in devices {
        assert!(
            d.lib.wait_synced_for_test(20_000),
            "{:?}",
            d.lib.sync_status()
        );
    }
}

#[test]
fn two_and_three_devices_sync_live() {
    let server = start_server();
    let a = first_device(&server);
    a.lib.create_folder("", "Biology").unwrap();
    a.lib.create_note("Biology", "Cells").unwrap();
    let book = a.lib.create_notebook_in("Biology", "Sketches").unwrap();
    a.lib.set_setting("theme", "\"dark\"").unwrap();
    let comfort = inkstead_core::display::EyeComfort {
        on: true,
        strength: 0.6,
        ..Default::default()
    };
    a.lib.set_eye_comfort(&comfort).unwrap();
    let code = a.lib.recovery_code().unwrap();
    assert_eq!(code.len(), 59);

    // Second device with the QR payload.
    let offer = a.lib.pairing_offer().unwrap();
    assert!(offer.qr_payload.starts_with("inkstead://pair?v=1&s="));
    let b = join(&a, &offer.qr_payload, None, "Galaxy Tab");
    wait_until("the note on B", 10_000, || {
        b.read("Biology/Cells.md").as_deref() == Some("# Cells\n")
    });
    wait_until("the notebook on B", 10_000, || {
        b.root().join(&book.path).join("book.json").is_file()
    });
    wait_until("the setting on B", 5_000, || {
        b.lib.setting("theme").unwrap().as_deref() == Some("\"dark\"")
    });
    assert_eq!(b.lib.eye_comfort().unwrap(), comfort);
    wait_until("both devices listed", 10_000, || a.lib.devices().len() == 2);
    let names: Vec<String> = a.lib.devices().into_iter().map(|d| d.name).collect();
    assert!(names.contains(&"Galaxy Tab".to_owned()), "{names:?}");
    assert_eq!(b.lib.recovery_code().unwrap(), code);

    // Third device with the typed code, reaching the server by another
    // address than A (an emulator on A's machine): it keeps its own.
    let offer = a.lib.pairing_offer().unwrap();
    let c_url = server.url.replace("127.0.0.1", "localhost");
    let c = join(&a, &offer.code, Some(&c_url), "Phone");
    wait_until("the note on C", 10_000, || {
        c.read("Biology/Cells.md").is_some()
    });
    assert_eq!(c.lib.sync_status().server.as_deref(), Some(c_url.as_str()));

    // Live edits: an open note on B gets them as text edits.
    let note_b = b.lib.open_note("Biology/Cells.md").unwrap();
    let note_a = a.lib.open_note("Biology/Cells.md").unwrap();
    note_a.replace(8, 0, "Mitochondria\n").unwrap();
    note_a.save().unwrap();
    let took = wait_until("the edit on B", 5_000, || note_b.has_remote_edits());
    eprintln!("edit from A reached B in {took:?}");
    let edits = note_b.take_remote_edits().unwrap();
    assert!(!edits.is_empty());
    assert_eq!(note_b.text(), "# Cells\nMitochondria\n");
    // The open note's file has the edit too, for other apps.
    assert_eq!(
        b.read("Biology/Cells.md").as_deref(),
        Some("# Cells\nMitochondria\n")
    );
    wait_until("the edit on C's file", 5_000, || {
        c.read("Biology/Cells.md").as_deref() == Some("# Cells\nMitochondria\n")
    });

    // A rename on C reaches A and B; the open note follows.
    c.lib
        .rename_item("Biology/Cells.md", "Cell biology")
        .unwrap();
    wait_until("the rename on A", 5_000, || {
        a.read("Biology/Cell biology.md").is_some()
    });
    wait_until("the rename on B", 5_000, || {
        note_b.relative_path() == "Biology/Cell biology.md"
    });
    assert!(a.read("Biology/Cells.md").is_none());
    // A's device list was fetched before C first connected; C's live edit
    // shows A that C is online.
    let phone = a
        .lib
        .devices()
        .into_iter()
        .find(|d| d.name == "Phone")
        .unwrap();
    assert!(phone.last_seen_ms > 0, "{phone:?}");

    // Handoff: A opens a note; B sees it.
    a.lib.set_position("Biology/Cell biology.md", None).unwrap();
    wait_until("the handoff on B", 5_000, || {
        b.lib
            .handoff()
            .unwrap()
            .is_some_and(|h| h.path == "Biology/Cell biology.md" && h.device_name == "Study iPad")
    });

    // Ink: a stroke added on A shows on B's open page.
    let nb_id = inkstead_core::NotebookId::parse(book.notebook_id.as_deref().unwrap()).unwrap();
    let book_a = a.lib.open_notebook_shared(&nb_id).unwrap();
    let page = book_a.lock().unwrap().pages()[0].id.clone();
    let book_b = b.lib.open_notebook_shared(&nb_id).unwrap();
    let editor_b = book_b.lock().unwrap().open_editor(&page).unwrap();
    {
        let editor_a = book_a.lock().unwrap().open_editor(&page).unwrap();
        let mut ed = editor_a.lock().unwrap();
        ed.add_stroke(
            inkstead_core::StrokeStyle::for_pen(
                inkstead_core::Tool::Ballpoint,
                inkstead_core::Color::rgba(0, 0, 0, 255),
                1.0,
            ),
            vec![
                inkstead_core::InkPoint {
                    x: 1000,
                    y: 1000,
                    pressure: 5000,
                    altitude: 0,
                    azimuth: 0,
                    t: 10,
                    roll: 0,
                },
                inkstead_core::InkPoint {
                    x: 2000,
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
    wait_until("the stroke on B", 5_000, || {
        editor_b.lock().unwrap().has_remote_change()
    });
    let change = editor_b.lock().unwrap().take_remote_change().unwrap();
    assert_eq!(change.added.len(), 1);
    assert_eq!(a.lib.sync_status().state, SyncState::Online);
    settle(&[&a, &b, &c]);
}

#[test]
fn offline_edits_merge() {
    let server = start_server();
    let a = first_device(&server);
    a.lib.create_folder("", "X").unwrap();
    a.lib.create_folder("", "Y").unwrap();
    a.lib.create_note("", "Plan").unwrap();
    a.lib.create_note("", "Old").unwrap();
    let b = join(&a, &a.lib.pairing_offer().unwrap().qr_payload, None, "Tab");
    wait_until("B has everything", 10_000, || {
        b.read("Plan.md").is_some() && b.read("Old.md").is_some() && b.root().join("Y").is_dir()
    });
    settle(&[&a, &b]);

    a.lib.set_online(false);
    b.lib.set_online(false);
    wait_until("both offline", 5_000, || {
        a.lib.sync_status().state == SyncState::Offline
            && b.lib.sync_status().state == SyncState::Offline
    });
    // Both edit the same note; B also renames it.
    let pa = a.lib.open_note("Plan.md").unwrap();
    pa.replace(pa.len_utf16(), 0, "from A\n").unwrap();
    pa.save().unwrap();
    drop(pa);
    let pb = b.lib.open_note("Plan.md").unwrap();
    pb.replace(0, 0, "B was here\n").unwrap();
    pb.save().unwrap();
    drop(pb);
    b.lib.rename_item("Plan.md", "Plan 2026").unwrap();
    // A move cycle: X into Y on A, Y into X on B.
    a.lib.move_item("X", "Y").unwrap();
    b.lib.move_item("Y", "X").unwrap();
    // Delete on A, edit on B: the edit wins (ORG-05).
    a.lib.trash_item("Old.md").unwrap();
    let ob = b.lib.open_note("Old.md").unwrap();
    ob.replace(ob.len_utf16(), 0, "still needed\n").unwrap();
    ob.save().unwrap();
    drop(ob);
    // An edit made outside Inkstead on A while offline.
    fs::write(a.root().join("Old2.md"), "made in another app\n").unwrap();
    a.lib.resume().unwrap();

    a.lib.set_online(true);
    b.lib.set_online(true);
    settle(&[&a, &b]);
    let merged = "B was here\n# Plan\nfrom A\n";
    for d in [&a, &b] {
        wait_until("the merged note", 10_000, || {
            d.read("Plan 2026.md").as_deref() == Some(merged)
        });
        assert!(d.read("Plan.md").is_none());
        wait_until("the edited note back from the trash", 10_000, || {
            d.read("Old.md").is_some_and(|t| t.contains("still needed"))
        });
        wait_until("the file made outside", 10_000, || {
            d.read("Old2.md").is_some()
        });
    }
    // One of the two folders went back to the top level; both devices agree.
    let layout = |d: &Device| {
        (
            d.root().join("X").is_dir(),
            d.root().join("Y").is_dir(),
            d.root().join("Y/X").is_dir(),
            d.root().join("X/Y").is_dir(),
        )
    };
    wait_until("the same folders", 10_000, || layout(&a) == layout(&b));
    let (x, y, yx, xy) = layout(&a);
    assert!(
        (x && xy && !y && !yx) || (y && yx && !x && !xy),
        "{:?}",
        layout(&a)
    );
}

#[test]
fn revoke_and_recover() {
    let server = start_server();
    let a = first_device(&server);
    a.lib.create_note("", "Secret").unwrap();
    let b = join(
        &a,
        &a.lib.pairing_offer().unwrap().qr_payload,
        None,
        "Lost phone",
    );
    wait_until("B has the note", 10_000, || b.read("Secret.md").is_some());
    settle(&[&a, &b]);

    let b_id = a
        .lib
        .devices()
        .into_iter()
        .find(|d| !d.this_device)
        .unwrap()
        .id;
    a.lib.revoke_device(&b_id).unwrap();
    wait_until("B is revoked", 10_000, || {
        b.lib.sync_status().state == SyncState::Error
    });
    wait_until("A has one device", 10_000, || a.lib.devices().len() == 1);
    a.lib.create_note("", "After").unwrap();
    settle(&[&a]);
    std::thread::sleep(Duration::from_millis(500));
    assert!(b.read("After.md").is_none());

    // A new device with the recovery code gets everything, in the new
    // key epoch too.
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let d = inkstead_core::sync::recover_library(
        &a.lib.recovery_code().unwrap(),
        &server.url,
        root.path().to_str().unwrap(),
        data.path().to_str().unwrap(),
        "New iPad",
        "ipados",
    )
    .unwrap();
    wait_until("the recovered library", 10_000, || {
        root.path().join("Secret.md").is_file() && root.path().join("After.md").is_file()
    });
    let note = d.open_note("After.md").unwrap();
    note.replace(0, 0, "x").unwrap();
    note.save().unwrap();
    wait_until("D's edit on A", 10_000, || {
        a.read("After.md")
            .is_some_and(|t| t.starts_with("x# After"))
    });
}

/// Turning sync off forgets the server's device list with the keys. Before,
/// the list stayed: once sync was on again without a server, this device's
/// old key showed as another device, and adding the same server failed with
/// "device already registered".
#[test]
fn turning_sync_off_forgets_the_device_list() {
    let server = start_server();
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let a = Library::open_shared(
        root.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    a.enable_sync("", "Study iPad", "ipados").unwrap();
    a.move_sync_server(&server.url, None, false).unwrap();
    assert!(a.wait_synced_for_test(20_000), "{:?}", a.sync_status());

    a.disable_sync().unwrap();
    a.enable_sync("", "Study iPad", "ipados").unwrap();
    let devices = a.devices();
    assert_eq!(devices.len(), 1, "{devices:?}");
    assert!(devices[0].this_device);
    let again = a.move_sync_server(&server.url, None, false);
    assert!(again.is_ok(), "{again:?}");
    assert!(a.wait_synced_for_test(20_000), "{:?}", a.sync_status());
}

/// A library without a server (Same Wi-Fi only) has a recovery code, but no
/// server holds the copy it opens, so it brings nothing back. Adding a server
/// (Move to another server, from no server) uploads that copy, and from then
/// on the same code recovers the library. The apps offer the code only while
/// a server is set up.
#[test]
fn a_recovery_code_works_once_a_server_is_added() {
    let server = start_server();
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let a = Library::open_shared(
        root.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    a.enable_sync("", "Study iPad", "ipados").unwrap();
    a.create_note("", "Kept").unwrap();
    let code = a.recovery_code().unwrap();
    assert_eq!(a.sync_status().server, None);

    // Nothing on the server yet: the code finds no library.
    let early_root = tempfile::tempdir().unwrap();
    let early_data = tempfile::tempdir().unwrap();
    assert!(
        inkstead_core::sync::recover_library(
            &code,
            &server.url,
            early_root.path().to_str().unwrap(),
            early_data.path().to_str().unwrap(),
            "New iPad",
            "ipados",
        )
        .is_err()
    );

    // Adding a server: a move from no server.
    let moved = a.move_sync_server(&server.url, None, false).unwrap();
    assert_eq!(moved.previous_server, None);
    assert_eq!(a.recovery_code().unwrap(), code);
    assert!(a.wait_synced_for_test(20_000), "{:?}", a.sync_status());
    // Same Wi-Fi stays on next to the new server.
    assert!(a.lan_enabled());
    let ways = a.configured_transports();
    assert!(ways.contains(&inkstead_core::Transport::Server), "{ways:?}");
    assert!(ways.contains(&inkstead_core::Transport::Lan), "{ways:?}");

    let new_root = tempfile::tempdir().unwrap();
    let new_data = tempfile::tempdir().unwrap();
    let _d = inkstead_core::sync::recover_library(
        &code,
        &server.url,
        new_root.path().to_str().unwrap(),
        new_data.path().to_str().unwrap(),
        "New iPad",
        "ipados",
    )
    .unwrap();
    wait_until("the recovered library", 10_000, || {
        new_root.path().join("Kept.md").is_file()
    });
}

#[test]
fn files_travel_as_blobs() {
    let server = start_server();
    let a = first_device(&server);
    let src = tempfile::tempdir().unwrap();
    let image: Vec<u8> = (0..70_000u32).map(|i| (i * 7 % 251) as u8).collect();
    fs::write(src.path().join("Diagram.png"), &image).unwrap();
    a.lib
        .import_file(src.path().join("Diagram.png").to_str().unwrap(), "")
        .unwrap();
    let b = join(
        &a,
        &a.lib.pairing_offer().unwrap().qr_payload,
        None,
        "Phone",
    );
    wait_until("the file on B", 15_000, || {
        fs::read(b.root().join("Diagram.png")).ok().as_deref() == Some(image.as_slice())
    });

    // A file added later arrives too.
    fs::write(src.path().join("Notes.pdf"), b"%PDF-1.7 tiny").unwrap();
    a.lib
        .import_file(src.path().join("Notes.pdf").to_str().unwrap(), "")
        .unwrap();
    wait_until("the second file on B", 15_000, || {
        fs::read(b.root().join("Notes.pdf")).ok().as_deref() == Some(b"%PDF-1.7 tiny".as_slice())
    });
    settle(&[&a, &b]);
}

/// A and B with the same `Notes.pdf`, over a server.
fn two_devices_with_a_pdf(server: &Server) -> (Device, Device) {
    let a = first_device(server);
    let src = tempfile::tempdir().unwrap();
    fs::write(src.path().join("Notes.pdf"), b"%PDF-1.7 first").unwrap();
    a.lib
        .import_file(src.path().join("Notes.pdf").to_str().unwrap(), "")
        .unwrap();
    let b = join(
        &a,
        &a.lib.pairing_offer().unwrap().qr_payload,
        None,
        "Phone",
    );
    wait_until("the file on B", 15_000, || {
        read_pdf(&b) == b"%PDF-1.7 first"
    });
    // The next pass writes down that B has it.
    b.lib.sync_now();
    wait_until("B's record of the file", 10_000, || {
        held_record(&b).is_some_and(|p| fs::read_to_string(p).unwrap().contains("\"size\":14"))
    });
    settle(&[&a, &b]);
    (a, b)
}

/// The record of the file contents a device has, in its app data.
fn held_record(d: &Device) -> Option<PathBuf> {
    fs::read_dir(d._data.path().join("libraries"))
        .ok()?
        .flatten()
        .map(|e| e.path().join("files.json"))
        .find(|p| p.is_file())
}

fn read_pdf(d: &Device) -> Vec<u8> {
    fs::read(d.root().join("Notes.pdf")).unwrap_or_default()
}

/// Another app saves `Notes.pdf` again.
fn save_pdf(d: &Device, bytes: &[u8]) {
    std::thread::sleep(Duration::from_millis(20));
    fs::write(d.root().join("Notes.pdf"), bytes).unwrap();
    d.lib.rescan().unwrap();
}

/// The contents of the conflict copies of `Notes.pdf`, sorted.
fn conflict_copies(d: &Device) -> Vec<Vec<u8>> {
    let mut out: Vec<Vec<u8>> = fs::read_dir(d.root())
        .unwrap()
        .flatten()
        .filter(|e| {
            let name = e.file_name().to_string_lossy().into_owned();
            name.starts_with("Notes (conflict") && name.ends_with(".pdf")
        })
        .map(|e| fs::read(e.path()).unwrap())
        .collect();
    out.sort();
    out
}

/// A file that changes on one device (a PDF saved again, a picture edited)
/// reaches the other with its new content, and back again.
#[test]
fn a_changed_file_reaches_the_other_device() {
    let server = start_server();
    let (a, b) = two_devices_with_a_pdf(&server);

    save_pdf(&a, b"%PDF-1.7 second, longer");
    wait_until("the new content on B", 20_000, || {
        read_pdf(&b) == b"%PDF-1.7 second, longer"
    });
    assert_eq!(read_pdf(&a), b"%PDF-1.7 second, longer");

    save_pdf(&b, b"%PDF-1.7 third, from the phone");
    wait_until("the third content on A", 20_000, || {
        read_pdf(&a) == b"%PDF-1.7 third, from the phone"
    });

    // Back to what it was: also a change.
    save_pdf(&a, b"%PDF-1.7 first");
    wait_until("the first content on B again", 20_000, || {
        read_pdf(&b) == b"%PDF-1.7 first"
    });
    settle(&[&a, &b]);
    assert_eq!(read_pdf(&a), b"%PDF-1.7 first");
    assert!(conflict_copies(&a).is_empty() && conflict_copies(&b).is_empty());
}

/// A file that changed several times while the other device was away: it
/// gets the last content, without a conflict copy.
#[test]
fn a_device_that_was_away_gets_the_last_content() {
    let server = start_server();
    let (a, b) = two_devices_with_a_pdf(&server);
    b.lib.pause().unwrap();
    for n in 0..4 {
        let bytes = format!("%PDF-1.7 version {n}");
        let before = a.lib.blob_ref_for_test("Notes.pdf");
        save_pdf(&a, bytes.as_bytes());
        wait_until("the new reference", 10_000, || {
            a.lib.blob_ref_for_test("Notes.pdf") != before
        });
    }
    settle(&[&a]);
    b.lib.resume().unwrap();
    wait_until("the last content on B", 20_000, || {
        read_pdf(&b) == b"%PDF-1.7 version 3"
    });
    assert!(conflict_copies(&b).is_empty());
}

/// Changed on both devices while they could not reach each other: one
/// content stays the file, the other is a conflict copy, on both devices.
#[test]
fn a_file_changed_on_both_devices_keeps_both_contents() {
    let mut server = start_server();
    let (a, b) = two_devices_with_a_pdf(&server);
    let before = a.lib.blob_ref_for_test("Notes.pdf");
    let _ = server.child.kill();
    let _ = server.child.wait();
    save_pdf(&a, b"%PDF-1.7 from the iPad");
    save_pdf(&b, b"%PDF-1.7 from the phone");
    for d in [&a, &b] {
        wait_until("the change is referred to", 10_000, || {
            d.lib.blob_ref_for_test("Notes.pdf") != before
        });
    }
    server.restart(Duration::ZERO);
    a.lib.sync_now();
    b.lib.sync_now();

    let both = |d: &Device| {
        let mut all = conflict_copies(d);
        all.push(read_pdf(d));
        all.sort();
        all
    };
    let expected: Vec<Vec<u8>> = vec![
        b"%PDF-1.7 from the iPad".to_vec(),
        b"%PDF-1.7 from the phone".to_vec(),
    ];
    // An upload that failed is tried again after half a minute, and a file
    // the server does not have yet is asked for less and less often.
    wait_until("both contents on both devices", 120_000, || {
        both(&a) == expected && both(&b) == expected
    });
    assert_eq!(read_pdf(&a), read_pdf(&b));
    // And it stays that way: no copies of copies.
    std::thread::sleep(Duration::from_secs(3));
    assert_eq!(both(&a), expected);
    assert_eq!(both(&b), expected);
}

/// A content put back on one device while the other changes the file: an
/// older content is a change like any other, so both stay.
#[test]
fn an_older_content_put_back_is_kept_beside_a_change_made_meanwhile() {
    let mut server = start_server();
    let (a, b) = two_devices_with_a_pdf(&server);
    save_pdf(&a, b"%PDF-1.7 second, longer");
    wait_until("the new content on B", 20_000, || {
        read_pdf(&b) == b"%PDF-1.7 second, longer"
    });
    settle(&[&a, &b]);
    let before = a.lib.blob_ref_for_test("Notes.pdf");
    let _ = server.child.kill();
    let _ = server.child.wait();
    save_pdf(&a, b"%PDF-1.7 first");
    save_pdf(&b, b"%PDF-1.7 third, from the phone");
    for d in [&a, &b] {
        wait_until("the change is referred to", 10_000, || {
            d.lib.blob_ref_for_test("Notes.pdf") != before
        });
    }
    server.restart(Duration::ZERO);
    a.lib.sync_now();
    b.lib.sync_now();
    let both = |d: &Device| {
        let mut all = conflict_copies(d);
        all.push(read_pdf(d));
        all.sort();
        all
    };
    let expected: Vec<Vec<u8>> = vec![
        b"%PDF-1.7 first".to_vec(),
        b"%PDF-1.7 third, from the phone".to_vec(),
    ];
    wait_until("both contents on both devices", 120_000, || {
        both(&a) == expected && both(&b) == expected
    });
}

/// A file that can't be replaced gets no copy at every try.
#[cfg(unix)]
#[test]
fn a_file_that_cannot_be_replaced_gets_no_copies() {
    use std::os::unix::fs::PermissionsExt;
    let server = start_server();
    let (a, b) = two_devices_with_a_pdf(&server);
    // A change B has not read in, in a folder nothing can be written to.
    fs::write(b.root().join("Notes.pdf"), b"%PDF-1.7 not seen yet").unwrap();
    fs::set_permissions(b.root(), fs::Permissions::from_mode(0o555)).unwrap();
    save_pdf(&a, b"%PDF-1.7 second, longer");
    std::thread::sleep(Duration::from_secs(4));
    for _ in 0..3 {
        b.lib.sync_now();
        std::thread::sleep(Duration::from_millis(500));
    }
    let copies = conflict_copies(&b).len();
    fs::set_permissions(b.root(), fs::Permissions::from_mode(0o755)).unwrap();
    assert_eq!(copies, 0);
    assert_eq!(read_pdf(&b), b"%PDF-1.7 not seen yet");
    b.lib.sync_now();
    wait_until("both contents on B", 60_000, || {
        read_pdf(&b) == b"%PDF-1.7 second, longer"
            && conflict_copies(&b) == [b"%PDF-1.7 not seen yet".to_vec()]
    });
}

/// Sync turned off and on again makes new keys: files get references of the
/// new space, also those that were in the trash meanwhile.
#[test]
fn files_get_new_references_in_a_new_sync_space() {
    let server = start_server();
    let a = first_device(&server);
    let src = tempfile::tempdir().unwrap();
    for name in ["Kept.pdf", "Trashed.pdf"] {
        fs::write(src.path().join(name), b"%PDF-1.7 first").unwrap();
        a.lib
            .import_file(src.path().join(name).to_str().unwrap(), "")
            .unwrap();
    }
    wait_until("the references", 10_000, || {
        a.lib.blob_ref_for_test("Trashed.pdf").is_some()
            && held_record(&a).is_some_and(|p| {
                fs::read_to_string(p)
                    .unwrap()
                    .matches("\"mine\":true")
                    .count()
                    == 2
            })
    });
    let old = a.lib.blob_ref_for_test("Kept.pdf").unwrap();
    let trashed = a.lib.trash_item("Trashed.pdf").unwrap();
    a.lib.disable_sync().unwrap();
    a.lib
        .enable_sync(&server.url, "Study iPad", "ipados")
        .unwrap();
    wait_until("a new reference", 20_000, || {
        a.lib
            .blob_ref_for_test("Kept.pdf")
            .is_some_and(|r| r != old)
    });
    a.lib.restore_trash(&trashed.id).unwrap();
    wait_until("a new reference for the restored file", 20_000, || {
        a.lib.blob_ref_for_test("Trashed.pdf") == a.lib.blob_ref_for_test("Kept.pdf")
    });
}

/// The same without the record, as after an update from an older version
/// while sync was off, and for the pictures in a notebook: a device that
/// joins the new space gets them.
#[test]
fn a_new_sync_space_sends_files_and_pictures_without_a_record() {
    let server = start_server();
    let a = first_device(&server);
    fs::write(a.root().join("Notes.pdf"), b"%PDF-1.7 first").unwrap();
    a.lib.rescan().unwrap();
    let summary = a.lib.create_notebook("Lab").unwrap();
    let photo = vec![7u8; 5_000];
    let src = a
        .lib
        .open_notebook(&inkstead_core::NotebookId::parse(&summary.id).unwrap())
        .unwrap()
        .add_asset(&photo, "png")
        .unwrap();
    a.lib.sync_now();
    wait_until("the record", 20_000, || held_record(&a).is_some());
    wait_until("the uploads", 20_000, || a.lib.sync_status().pending == 0);
    a.lib.disable_sync().unwrap();
    fs::remove_file(held_record(&a).unwrap()).unwrap();
    a.lib
        .enable_sync(&server.url, "Study iPad", "ipados")
        .unwrap();
    wait_until("the new space", 20_000, || a.lib.pairing_offer().is_ok());
    let b = join(
        &a,
        &a.lib.pairing_offer().unwrap().qr_payload,
        None,
        "Phone",
    );
    wait_until("the file on B", 30_000, || {
        read_pdf(&b) == b"%PDF-1.7 first"
    });
    wait_until("the picture on B", 30_000, || {
        fs::read(b.root().join("Lab.ink").join(&src)).is_ok_and(|p| p == photo)
    });
}

/// A change the library has not read in yet is not written over.
#[test]
fn a_change_not_read_in_yet_is_kept_when_a_new_content_arrives() {
    let server = start_server();
    let (a, b) = two_devices_with_a_pdf(&server);
    fs::write(b.root().join("Notes.pdf"), b"%PDF-1.7 not seen yet").unwrap();
    save_pdf(&a, b"%PDF-1.7 second, longer");
    wait_until("the new content on B", 20_000, || {
        read_pdf(&b) == b"%PDF-1.7 second, longer" || read_pdf(&a) == b"%PDF-1.7 not seen yet"
    });
    wait_until("both contents on B", 20_000, || {
        let mut all = conflict_copies(&b);
        all.push(read_pdf(&b));
        all.contains(&b"%PDF-1.7 not seen yet".to_vec())
            && all.contains(&b"%PDF-1.7 second, longer".to_vec())
    });
}

/// A device without a record of what it held (just updated): the reference
/// says it came after the bytes here, so they are written over without a
/// conflict copy.
#[test]
fn a_device_without_a_record_follows_a_newer_reference() {
    let server = start_server();
    let (a, b) = two_devices_with_a_pdf(&server);
    b.lib.pause().unwrap();
    let before = a.lib.blob_ref_for_test("Notes.pdf");
    save_pdf(&a, b"%PDF-1.7 second, longer");
    wait_until("the new reference", 10_000, || {
        a.lib.blob_ref_for_test("Notes.pdf") != before
    });
    settle(&[&a]);
    fs::remove_file(held_record(&b).unwrap()).unwrap();
    b.lib.resume().unwrap();
    wait_until("the new content on B", 20_000, || {
        read_pdf(&b) == b"%PDF-1.7 second, longer"
    });
    assert!(conflict_copies(&b).is_empty());
}

/// Pictures and sticker art in a notebook (`Name.ink/assets/`) travel as
/// blobs too, and one picture in two notebooks is fetched once.
#[test]
fn notebook_assets_travel_as_blobs() {
    let server = start_server();
    let a = first_device(&server);
    let summary = a.lib.create_notebook("Pictures").unwrap();
    let book = a
        .lib
        .open_notebook(&inkstead_core::NotebookId::parse(&summary.id).unwrap())
        .unwrap();
    let photo: Vec<u8> = (0..90_000u32).map(|i| (i * 13 % 251) as u8).collect();
    let before = book.add_asset(&photo, "jpg").unwrap();
    let b = join(
        &a,
        &a.lib.pairing_offer().unwrap().qr_payload,
        None,
        "Phone",
    );
    wait_until("the asset from before pairing on B", 20_000, || {
        fs::read(b.root().join("Pictures.ink").join(&before))
            .ok()
            .as_deref()
            == Some(photo.as_slice())
    });

    // One added later arrives too, and the same bytes in a second notebook
    // need no second download.
    let art = b"<svg xmlns='http://www.w3.org/2000/svg'/>".to_vec();
    let later = book.add_asset(&art, "svg").unwrap();
    let other = a.lib.create_notebook("Copies").unwrap();
    let copies = a
        .lib
        .open_notebook(&inkstead_core::NotebookId::parse(&other.id).unwrap())
        .unwrap();
    assert_eq!(copies.add_asset(&photo, "jpg").unwrap(), before);
    a.lib.sync_now();
    wait_until("the later asset and the copy on B", 20_000, || {
        fs::read(b.root().join("Pictures.ink").join(&later))
            .ok()
            .as_deref()
            == Some(art.as_slice())
            && fs::read(b.root().join("Copies.ink").join(&before))
                .ok()
                .as_deref()
                == Some(photo.as_slice())
    });
    let (server_fetches, _, _, _) = b.lib.blob_stats_for_test();
    assert_eq!(server_fetches, 2, "the photo is fetched once");
    settle(&[&a, &b]);
}

#[test]
fn retries_pending_notebook_asset_reference_when_gap_fills() {
    use yrs::updates::decoder::Decode;
    use yrs::{Doc, Map, MapPrelim, Out, Transact, Update};

    let source = Doc::with_client_id(1);
    let entries = source.get_or_insert_map("entries");
    let (pictures, initial) = {
        let mut txn = source.transact_mut();
        let pictures = entries.insert(&mut txn, "Pictures", MapPrelim::default());
        pictures.insert(&mut txn, "asset:photo.jpg", "photo blob");
        (pictures, txn.encode_update_v1())
    };
    let (copies, create_copies) = {
        let mut txn = source.transact_mut();
        let copies = entries.insert(&mut txn, "Copies", MapPrelim::default());
        copies.insert(&mut txn, "kind", "notebook");
        (copies, txn.encode_update_v1())
    };
    let add_svg = {
        let mut txn = source.transact_mut();
        pictures.insert(&mut txn, "asset:art.svg", "svg blob");
        txn.encode_update_v1()
    };
    let reference_photo = {
        let mut txn = source.transact_mut();
        copies.insert(&mut txn, "asset:photo.jpg", "photo blob");
        txn.encode_update_v1()
    };
    let assets = yrs::merge_updates_v1([add_svg, reference_photo]).unwrap();

    let receiver = Doc::with_client_id(2);
    let entries = receiver.get_or_insert_map("entries");
    // The SVG can integrate immediately, but the photo reference needs the
    // missing notebook creation. Its arrival must retry the pending reference.
    for update in [&initial, &assets, &create_copies] {
        receiver
            .transact_mut()
            .apply_update(Update::decode_v1(update).unwrap())
            .unwrap();
    }

    let txn = receiver.transact();
    let Some(Out::YMap(pictures)) = entries.get(&txn, "Pictures") else {
        panic!("Pictures notebook missing");
    };
    assert!(pictures.get(&txn, "asset:art.svg").is_some());
    let Some(Out::YMap(copies)) = entries.get(&txn, "Copies") else {
        panic!("Copies notebook missing");
    };
    assert!(
        copies.get(&txn, "asset:photo.jpg").is_some(),
        "pending photo reference did not resolve after the gap was filled"
    );
}

#[test]
fn loads_note_state_and_sync_update_written_by_yrs_0_28_0() {
    use yrs::updates::{decoder::Decode, encoder::Encode};
    use yrs::{Doc, GetString, Transact, Update};

    // Yrs 0.28.0 wrote the full V1 state of a note, then replaced its heading
    // and encoded the transaction as V2 through the same conversion as sync.
    let state_v1 = include_bytes!("fixtures/yrs-0.28.0-note-v1.bin");
    let update_v2 = include_bytes!("fixtures/yrs-0.28.0-note-update-v2.bin");
    let doc = Doc::new();
    let body = doc.get_or_insert_text("body");

    doc.transact_mut()
        .apply_update(Update::decode_v1(state_v1).unwrap())
        .unwrap();
    assert_eq!(body.get_string(&doc.transact()), "# Notes\n");

    let update_v1 = Update::decode_v2(update_v2).unwrap().encode_v1();
    doc.transact_mut()
        .apply_update(Update::decode_v1(&update_v1).unwrap())
        .unwrap();
    assert_eq!(body.get_string(&doc.transact()), "# Sketches 🖋\n");
}

/// Recognized text (M5) travels with its page or file, and a page
/// recognized again on the other device replaces the older result.
#[test]
fn recognized_text_travels_as_blobs() {
    let server = start_server();
    let a = first_device(&server);
    let summary = a.lib.create_notebook("Biology").unwrap();
    let book = a
        .lib
        .open_notebook(&inkstead_core::NotebookId::parse(&summary.id).unwrap())
        .unwrap();
    let page = book.pages()[0].id.clone();
    let text_name = format!("{}.text.json", page.as_str());
    let first = "{\"format\": \"inkstead-text/1\", \"words\": [\"celkern\"]}\n";
    fs::write(book.dir().join(&text_name), first).unwrap();
    let src = tempfile::tempdir().unwrap();
    fs::write(src.path().join("Scan.pdf"), b"%PDF-1.7 scan").unwrap();
    a.lib
        .import_file(src.path().join("Scan.pdf").to_str().unwrap(), "")
        .unwrap();
    let ocr = "{\"format\": \"inkstead-ocr/1\", \"pages\": []}\n";
    fs::write(a.root().join("Scan.pdf.ocr.json"), ocr).unwrap();

    let b = join(
        &a,
        &a.lib.pairing_offer().unwrap().qr_payload,
        None,
        "Phone",
    );
    let b_text = b.root().join("Biology.ink").join(&text_name);
    wait_until("the recognized page and scan on B", 20_000, || {
        fs::read_to_string(&b_text).ok().as_deref() == Some(first)
            && fs::read_to_string(b.root().join("Scan.pdf.ocr.json"))
                .ok()
                .as_deref()
                == Some(ocr)
    });

    // B recognizes the page again: A gets the newer result.
    let second = "{\"format\": \"inkstead-text/1\", \"words\": [\"celkern\", \"wand\"]}\n";
    fs::write(&b_text, second).unwrap();
    b.lib.sync_now();
    wait_until("the newer result on A", 20_000, || {
        a.lib.sync_now();
        fs::read_to_string(book.dir().join(&text_name))
            .ok()
            .as_deref()
            == Some(second)
    });
    settle(&[&a, &b]);
}

/// A handwriting block in a note: its page syncs as a document and its
/// `.svg` as a file, so the note on the other device shows the drawing.
/// A recording (AUD-01): the stamps of ink drawn while recording reach
/// the other device at once, the audio after stop as a blob, the metadata
/// with the notebook; a deleted recording leaves the other device too.
#[test]
fn recordings_travel_as_blobs() {
    use inkstead_core::{Color, InkPoint, NotebookId, StrokeStyle, Tool};
    let server = start_server();
    let a = first_device(&server);
    let b = join(
        &a,
        &a.lib.pairing_offer().unwrap().qr_payload,
        None,
        "Phone",
    );
    let summary = a.lib.create_notebook("Lectures").unwrap();
    let id = NotebookId::parse(&summary.id).unwrap();
    let book = a.lib.open_notebook_shared(&id).unwrap();
    let page = book.lock().unwrap().page_summaries()[0].id.clone();
    let start = a
        .lib
        .start_recording(&id, "Week 1", 64_000, Some(&page))
        .unwrap();
    {
        let editor = book.lock().unwrap().open_editor(&page).unwrap();
        let mut ed = editor.lock().unwrap();
        let points = (0..20)
            .map(|i| InkPoint::new(40.0 + 10.0 * f64::from(i), 80.0, i * 8))
            .collect();
        ed.add_stroke(
            StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0),
            points,
        )
        .unwrap();
        ed.save().unwrap();
    }
    a.lib.sync_now();
    let inkj = b.root().join(format!("Lectures.ink/{page}.inkj"));
    wait_until("the stamped stroke on B", 20_000, || {
        fs::read_to_string(&inkj).is_ok_and(|t| t.contains(&start.id))
    });

    fs::write(&start.chunk_path, include_bytes!("fixtures/tone.aac")).unwrap();
    let done = a.lib.stop_recording().unwrap().recording;
    a.lib.sync_now();
    let rel = format!("Lectures.ink/audio/{}", done.file);
    let m4a = fs::read(a.root().join(&rel)).unwrap();
    let json = b
        .root()
        .join(format!("Lectures.ink/audio/{}.json", done.id));
    wait_until("the recording on B", 30_000, || {
        fs::read(b.root().join(&rel)).ok() == Some(m4a.clone()) && json.is_file()
    });
    let on_b = b.lib.open_notebook(&id).unwrap().recordings();
    assert_eq!(on_b, vec![done.clone()]);

    a.lib.delete_recording(&id, &done.id, false).unwrap();
    a.lib.sync_now();
    wait_until("the recording gone from B", 20_000, || {
        !b.root().join(&rel).exists() && !json.exists()
    });
    settle(&[&a, &b]);
    assert!(
        !b.root().join(&rel).exists(),
        "B fetched the deleted recording again"
    );
}

#[test]
fn handwriting_blocks_reach_the_other_device() {
    use inkstead_core::{Color, InkPoint, StrokeStyle, Tool};
    let server = start_server();
    let a = first_device(&server);
    let b = join(
        &a,
        &a.lib.pairing_offer().unwrap().qr_payload,
        None,
        "Phone",
    );
    a.lib.create_note("", "Cells").unwrap();
    let info = a
        .lib
        .create_ink_block("Cells.md", 600.0, 200.0, "blank")
        .unwrap();
    {
        let editor = a.lib.open_ink_block(&info.inkj_path).unwrap();
        let mut ed = editor.lock().unwrap();
        let points = (0..20)
            .map(|i| InkPoint::new(40.0 + 10.0 * f64::from(i), 80.0, i * 8))
            .collect();
        ed.add_stroke(
            StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0),
            points,
        )
        .unwrap();
        ed.save().unwrap();
    }
    a.lib.sync_now();
    wait_until("the drawing on B", 20_000, || {
        fs::read_to_string(b.root().join(&info.svg_path)).is_ok_and(|svg| svg.contains("<path"))
    });
    settle(&[&a, &b]);
}

#[test]
fn handoff_names_a_position_from_before_sync() {
    let server = start_server();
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
    lib.create_note("", "Plans").unwrap();
    lib.set_position("Plans.md", None).unwrap();
    lib.enable_sync(&server.url, "Study iPad", "ipados")
        .unwrap();
    assert!(lib.wait_synced_for_test(20_000), "{:?}", lib.sync_status());
    let a = Device {
        lib,
        _root: root,
        _data: data,
    };

    let b = join(
        &a,
        &a.lib.pairing_offer().unwrap().qr_payload,
        None,
        "Galaxy Tab",
    );
    wait_until("the handoff on B", 10_000, || {
        b.lib
            .handoff()
            .unwrap()
            .is_some_and(|h| h.path == "Plans.md" && h.device_name == "Study iPad")
    });
    // B says it is here, without any edit; A's list fetched at pairing
    // time had B as never seen.
    wait_until("A sees B online", 5_000, || {
        a.lib
            .devices()
            .iter()
            .any(|d| d.name == "Galaxy Tab" && d.last_seen_ms > 0)
    });
    settle(&[&a, &b]);
}

#[test]
fn pairing_waits_for_the_offering_device() {
    let server = start_server();
    let a = first_device(&server);
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let offer = a.lib.pairing_offer().unwrap();
    let pending = inkstead_core::sync::start_join(
        &offer.qr_payload,
        None,
        root.path().to_str().unwrap(),
        data.path().to_str().unwrap(),
        "Stranger",
        "android",
    )
    .unwrap();
    wait_until("the request", 10_000, || a.lib.pairing_request().is_some());
    assert_eq!(
        a.lib.pairing_request().unwrap().confirm_code,
        pending.confirm_code()
    );
    // Nothing reached the server before the answer.
    assert_eq!(a.lib.devices().len(), 1);
    let request = a.lib.pairing_request().unwrap();
    a.lib.answer_pairing(&request.id, false).unwrap();
    let err = pending.finish().err().expect("refused");
    assert!(err.to_string().contains("did not add"), "{err}");
    wait_until("the request cleared", 5_000, || {
        a.lib.pairing_request().is_none()
    });
    // Answered once: the same request can't be added after all.
    assert_eq!(a.lib.pairing_state(&request.id), PairingState::Answered);
    assert!(a.lib.answer_pairing(&request.id, true).is_err());
    assert_eq!(a.lib.devices().len(), 1);
    assert!(pending.finish().is_err());
}

/// Two offers at once: the second device waits its turn. A yes for a device
/// that left adds neither it nor the one that came after it.
#[test]
fn a_yes_never_adds_another_device_than_the_one_shown() {
    let server = start_server();
    let a = first_device(&server);
    let start = |name: &str| {
        let root = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let pending = inkstead_core::sync::start_join(
            &a.lib.pairing_offer().unwrap().qr_payload,
            None,
            root.path().to_str().unwrap(),
            data.path().to_str().unwrap(),
            name,
            "android",
        )
        .unwrap();
        (Arc::new(pending), root, data)
    };
    let (first, _r1, _d1) = start("First");
    wait_until("the first request", 10_000, || {
        a.lib.pairing_request().is_some()
    });
    let shown = a.lib.pairing_request().unwrap();
    assert_eq!(shown.device_name, "First");
    let (second, _r2, _d2) = start("Second");
    std::thread::sleep(Duration::from_millis(1_500));
    assert_eq!(a.lib.pairing_request(), Some(shown.clone()));
    assert_eq!(a.lib.pairing_state(&shown.id), PairingState::Waiting);

    // The first leaves and the second takes its turn, just before the tap.
    let waiting = Arc::clone(&first);
    let finish = std::thread::spawn(move || waiting.finish());
    std::thread::sleep(Duration::from_millis(300));
    first.cancel();
    assert!(finish.join().unwrap().is_err());
    wait_until("the second request", 10_000, || {
        a.lib
            .pairing_request()
            .is_some_and(|r| r.device_name == "Second")
    });
    let now = a.lib.pairing_request().unwrap();
    assert_ne!(now.id, shown.id);
    assert_eq!(now.confirm_code, second.confirm_code());
    assert_eq!(a.lib.pairing_state(&shown.id), PairingState::Withdrawn);
    let error = a.lib.answer_pairing(&shown.id, true).unwrap_err();
    assert!(error.to_string().contains("no longer connected"), "{error}");
    assert_eq!(a.lib.pairing_request(), Some(now.clone()));
    assert_eq!(a.lib.devices().len(), 1);

    // A yes for the second adds it, and only it.
    a.lib.answer_pairing(&now.id, true).unwrap();
    let joined = second.finish().unwrap();
    wait_until("both devices", 10_000, || a.lib.devices().len() == 2);
    let names: Vec<String> = a.lib.devices().into_iter().map(|d| d.name).collect();
    assert!(names.contains(&"Second".to_owned()), "{names:?}");
    drop(joined);
}

#[test]
fn reconnects_soon_after_a_server_restart() {
    let mut server = start_server();
    let a = first_device(&server);
    let b = join(&a, &a.lib.pairing_offer().unwrap().qr_payload, None, "Tab");
    settle(&[&a, &b]);
    server.restart(Duration::from_secs(8));
    let back = Instant::now();
    a.lib.create_note("", "After restart").unwrap();
    let took = wait_until("the note on B", 10_000, || {
        b.read("After restart.md").is_some()
    });
    eprintln!(
        "reconnected and synced {:?} after the restart",
        back.elapsed()
    );
    assert!(took < Duration::from_secs(4), "{took:?}");
}

/// Starts a join with typed words on a fresh device.
fn start_words_join(
    words: &str,
    server: &Server,
    name: &str,
) -> (
    inkstead_core::Result<inkstead_core::sync::JoinPending>,
    tempfile::TempDir,
    tempfile::TempDir,
) {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let pending = inkstead_core::sync::start_join(
        words,
        Some(&server.url),
        root.path().to_str().unwrap(),
        data.path().to_str().unwrap(),
        name,
        "harmonyos",
    );
    (pending, root, data)
}

/// `words` with its last word swapped for another one on the list.
fn one_word_off(words: &[String]) -> String {
    let mut typed = words.to_vec();
    typed[5] = if typed[5] == "acid" { "zoom" } else { "acid" }.to_owned();
    typed.join(" ")
}

#[test]
fn six_words_pair_like_the_qr_code() {
    let server = start_server();
    let a = first_device(&server);
    a.lib.create_folder("", "Biology").unwrap();
    a.lib.create_note("Biology", "Cells").unwrap();
    a.lib.set_setting("theme", "\"dark\"").unwrap();

    // B scans the QR code.
    let offer = a.lib.pairing_offer().unwrap();
    assert_eq!(offer.words.len(), 6, "{:?}", offer.words);
    assert!(
        offer
            .words
            .iter()
            .all(|w| inkstead_core::sync::is_pairing_word(w))
    );
    let b = join(&a, &offer.qr_payload, None, "Galaxy Tab");

    // C types the six words of the next offer, numbered and capitalised
    // as a person might, with the server's address.
    let offer = a.lib.pairing_offer().unwrap();
    let typed: String = offer
        .words
        .iter()
        .enumerate()
        .map(|(i, w)| format!("{}. {} ", i + 1, w.to_uppercase()))
        .collect();
    let c = join(&a, &typed, Some(&server.url), "MatePad");

    // Both reach the same state.
    for (d, name) in [(&b, "B"), (&c, "C")] {
        wait_until(&format!("the note on {name}"), 10_000, || {
            d.read("Biology/Cells.md").as_deref() == Some("# Cells\n")
        });
        wait_until(&format!("the setting on {name}"), 5_000, || {
            d.lib.setting("theme").unwrap().as_deref() == Some("\"dark\"")
        });
        assert_eq!(
            d.lib.recovery_code().unwrap(),
            a.lib.recovery_code().unwrap()
        );
        assert_eq!(
            d.lib.sync_status().server.as_deref(),
            Some(server.url.as_str())
        );
    }
    wait_until("three devices on every device", 10_000, || {
        [&a, &b, &c].iter().all(|d| d.lib.devices().len() == 3)
    });
    let names: Vec<String> = c.lib.devices().into_iter().map(|d| d.name).collect();
    for name in ["Study iPad", "Galaxy Tab", "MatePad"] {
        assert!(names.contains(&name.to_owned()), "{names:?}");
    }
    // A change on C reaches B.
    c.lib.create_note("Biology", "Words").unwrap();
    wait_until("C's note on B", 10_000, || {
        b.read("Biology/Words.md").is_some()
    });
    // The words worked once.
    let (again, _r, _d) = start_words_join(&offer.words.join(" "), &server, "Again");
    assert!(again.is_err());
}

#[test]
fn wrong_words_fail_and_tries_run_out() {
    let server = start_server();
    let a = first_device(&server);

    // A typo in a word: refused, and the person types again.
    let offer = a.lib.pairing_offer().unwrap();
    let wrong = one_word_off(&offer.words);
    let (first, _r1, _d1) = start_words_join(&wrong, &server, "Typo Tab");
    let err = first.err().expect("wrong words fail").to_string();
    assert!(err.contains("do not match"), "{err}");
    assert!(a.lib.pairing_request().is_none());
    let (pending, root, data) = start_words_join(&offer.words.join(" "), &server, "Typo Tab");
    let pending = pending.unwrap();
    wait_until("the request", 10_000, || a.lib.pairing_request().is_some());
    assert_eq!(
        a.lib.pairing_request().unwrap().confirm_code,
        pending.confirm_code()
    );
    let request = a.lib.pairing_request().unwrap();
    a.lib.answer_pairing(&request.id, true).unwrap();
    let lib = pending.finish().unwrap();
    assert_eq!(lib.recovery_code().unwrap(), a.lib.recovery_code().unwrap());
    drop((lib, root, data));

    // Three wrong tries end the offer: the right words come too late.
    let offer = a.lib.pairing_offer().unwrap();
    let wrong = one_word_off(&offer.words);
    for i in 0..3 {
        let (attempt, _r, _d) = start_words_join(&wrong, &server, "Stranger");
        let err = attempt.err().expect("wrong words fail").to_string();
        assert!(err.contains("do not match"), "try {i}: {err}");
    }
    wait_until("the offer gave up", 10_000, || {
        a.lib
            .sync_status()
            .message
            .is_some_and(|m| m.contains("too often"))
    });
    let (late, _r, _d) = start_words_join(&offer.words.join(" "), &server, "Stranger");
    let err = late.err().expect("no tries left").to_string();
    assert!(err.contains("No device shows these words"), "{err}");
    assert!(a.lib.pairing_request().is_none());
    assert_eq!(a.lib.devices().len(), 2);
    // Words that are not on the list fail before the network.
    let (bad, _r, _d) = start_words_join("acid acorn mapel zone zoom acre", &server, "Nobody");
    assert!(bad.err().unwrap().to_string().contains("word 3"));
}

#[test]
fn cancelling_a_waiting_join_ends_it_on_both_devices() {
    let server = start_server();
    let a = first_device(&server);
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let pending = Arc::new(
        inkstead_core::sync::start_join(
            &a.lib.pairing_offer().unwrap().qr_payload,
            None,
            root.path().to_str().unwrap(),
            data.path().to_str().unwrap(),
            "Tab",
            "android",
        )
        .unwrap(),
    );
    wait_until("the request", 10_000, || a.lib.pairing_request().is_some());
    let waiting = Arc::clone(&pending);
    let finish = std::thread::spawn(move || waiting.finish());
    std::thread::sleep(Duration::from_millis(300));
    pending.cancel();
    let result = finish.join().unwrap();
    assert!(result.is_err(), "the join went on");
    wait_until("the request gone on A", 5_000, || {
        a.lib.pairing_request().is_none()
    });
    assert_eq!(a.lib.devices().len(), 1);
}

#[test]
fn restoring_a_version_reaches_the_other_device() {
    let server = start_server();
    let a = first_device(&server);
    let item = a.lib.create_note("", "Essay").unwrap();
    let offer = a.lib.pairing_offer().unwrap();
    let b = join(&a, &offer.qr_payload, None, "Galaxy Tab");
    wait_until("the note on B", 10_000, || b.read(&item.path).is_some());

    // A writes, closes, writes again and closes: three versions.
    let note_a = a.lib.open_note(&item.path).unwrap();
    let first = note_a.text();
    note_a.set_text("# Essay\n\nDraft one.\n");
    note_a.save().unwrap();
    a.lib.checkpoint_note(&item.path).unwrap();
    note_a.set_text("# Essay\n\nDraft two, much longer.\n");
    note_a.save().unwrap();
    a.lib.checkpoint_note(&item.path).unwrap();
    let on_a = a.lib.note_versions(&item.path).unwrap();
    assert_eq!(on_a.len(), 3);

    // B sees the same history, saved on another device. The versions can
    // arrive before the text: B must have draft two, or restoring draft one
    // there changes nothing and A never hears of it.
    wait_until("the versions on B", 10_000, || {
        b.lib.note_versions(&item.path).unwrap().len() == 3
    });
    wait_until("draft two on B", 10_000, || {
        b.read(&item.path).as_deref() == Some("# Essay\n\nDraft two, much longer.\n")
    });
    let on_b = b.lib.note_versions(&item.path).unwrap();
    let ids = |v: &[inkstead_core::NoteVersion]| v.iter().map(|v| v.id.clone()).collect::<Vec<_>>();
    assert_eq!(ids(&on_a), ids(&on_b));
    assert!(on_b.iter().all(|v| !v.this_device));
    assert_eq!(on_b[0].device_name, "Study iPad");
    let draft_one = on_b[1].id.clone();
    assert_eq!(
        b.lib.version_text(&item.path, &draft_one).unwrap(),
        "# Essay\n\nDraft one.\n"
    );

    // B restores draft one: a normal edit that reaches A's open note.
    b.lib.restore_version(&item.path, &draft_one).unwrap();
    assert_eq!(
        b.read(&item.path).as_deref(),
        Some("# Essay\n\nDraft one.\n")
    );
    wait_until("the restore on A", 10_000, || note_a.has_remote_edits());
    note_a.take_remote_edits().unwrap();
    assert_eq!(note_a.text(), "# Essay\n\nDraft one.\n");
    assert_eq!(
        a.read(&item.path).as_deref(),
        Some("# Essay\n\nDraft one.\n")
    );
    // The restore and the text before it are versions on both devices.
    wait_until("the restore's versions on A", 10_000, || {
        a.lib.note_versions(&item.path).unwrap().len() == 4
    });
    let on_a = a.lib.note_versions(&item.path).unwrap();
    assert_eq!(on_a[0].reason, inkstead_core::VersionReason::Restored);
    assert_ne!(first, note_a.text());
    settle(&[&a, &b]);
}

#[test]
fn move_to_another_server_preserves_data_keys_and_deletes_old() {
    let server_a = start_server();
    let server_b = start_server();
    let a = first_device(&server_a);

    // Pair a second device on server A before moving.
    let offer = a.lib.pairing_offer().unwrap();
    let b = join(&a, &offer.qr_payload, None, "Galaxy Tab");

    // Create a Markdown note and a binary attachment on A.
    let note_item = a.lib.create_note("", "Migration").unwrap();
    let note = a.lib.open_note(&note_item.path).unwrap();
    note.set_text("# Migration\n\nStays intact across servers.\n");
    note.save().unwrap();
    let pdf_src = a._root.path().join("..").join("sample-move.pdf");
    fs::write(&pdf_src, b"%PDF-1.4\nhello move blob\n").unwrap();
    let imported = a.lib.import_file(pdf_src.to_str().unwrap(), "").unwrap();
    let _ = fs::remove_file(&pdf_src);
    settle(&[&a, &b]);
    wait_until("note reaches B on server A", 10_000, || {
        b.read(&note_item.path).as_deref() == Some("# Migration\n\nStays intact across servers.\n")
    });

    let recovery_before = a.lib.recovery_code().unwrap();

    // Fail-closed checks: invalid URLs, same server, and unreachable server leave server A intact.
    for bad in [
        "",
        "lan",
        "not a url",
        "ftp://bad.example",
        "http://sync.example.com",
    ] {
        assert!(
            a.lib.move_sync_server(bad, None, false).is_err(),
            "accepted invalid url {bad:?}"
        );
    }
    assert!(a.lib.move_sync_server(&server_a.url, None, false).is_err());
    // Unreachable loopback port fails closed without mutating config.
    let unused_port = TcpListener::bind("127.0.0.1:0")
        .unwrap()
        .local_addr()
        .unwrap()
        .port();
    assert!(
        a.lib
            .move_sync_server(&format!("http://127.0.0.1:{unused_port}"), None, false)
            .is_err()
    );
    assert_eq!(
        a.lib.sync_status().server.as_deref(),
        Some(server_a.url.as_str())
    );
    assert!(
        a.lib
            .sync_notices()
            .iter()
            .any(|n| n.code == "move_failed" && n.level == inkstead_core::SyncNoticeLevel::Error)
    );

    // Move device A to server B (keep old server for now to test explicit deletion next).
    let moved = a.lib.move_sync_server(&server_b.url, None, false).unwrap();
    assert_eq!(
        moved.previous_server.as_deref(),
        Some(server_a.url.as_str())
    );
    assert_eq!(moved.new_server, server_b.url);
    assert!(moved.unmovable_files.is_empty());
    assert!(!moved.old_server_deleted);
    assert!(moved.old_server_delete_error.is_none());
    assert_eq!(moved.status.server.as_deref(), Some(server_b.url.as_str()));
    // Same recovery code / library keys are preserved.
    assert_eq!(a.lib.recovery_code().unwrap(), recovery_before);
    assert!(
        a.lib.wait_synced_for_test(20_000),
        "{:?}",
        a.lib.sync_status()
    );
    assert!(
        a.lib
            .sync_notices()
            .iter()
            .any(|n| n.code == "server_moved" && n.level == inkstead_core::SyncNoticeLevel::Info)
    );

    // Recover onto a brand-new device C directly from server B using the same recovery code.
    let c_root = tempfile::tempdir().unwrap();
    let c_data = tempfile::tempdir().unwrap();
    let c_lib = inkstead_core::recover_library(
        &recovery_before,
        &server_b.url,
        c_root.path().to_str().unwrap(),
        c_data.path().to_str().unwrap(),
        "Recovered Mac",
        "macos",
    )
    .unwrap();
    wait_until("recovered note on server B", 15_000, || {
        fs::read_to_string(c_root.path().join(&note_item.path))
            .ok()
            .as_deref()
            == Some("# Migration\n\nStays intact across servers.\n")
    });
    wait_until("recovered blob on server B", 15_000, || {
        fs::read(c_root.path().join(&imported.path)).ok().as_deref()
            == Some(b"%PDF-1.4\nhello move blob\n".as_slice())
    });

    // Device B moves to server B too (idempotent registration) and syncs live with A.
    let moved_b = b.lib.move_sync_server(&server_b.url, None, false).unwrap();
    assert_eq!(moved_b.new_server, server_b.url);
    assert!(
        b.lib.wait_synced_for_test(20_000),
        "{:?}",
        b.lib.sync_status()
    );
    note.set_text("# Migration\n\nEdited on server B.\n");
    note.save().unwrap();
    wait_until("live edit reaches B on server B", 15_000, || {
        b.read(&note_item.path).as_deref() == Some("# Migration\n\nEdited on server B.\n")
    });

    // Refuses to delete the current active server.
    assert!(a.lib.delete_old_sync_server(&server_b.url).is_err());

    // Deletes data from server A cleanly.
    a.lib.delete_old_sync_server(&server_a.url).unwrap();
    assert!(
        a.lib
            .sync_notices()
            .iter()
            .any(|n| n.code == "old_server_deleted"
                && n.level == inkstead_core::SyncNoticeLevel::Info)
    );
    // Server A no longer has the recovery bundle.
    let d_root = tempfile::tempdir().unwrap();
    let d_data = tempfile::tempdir().unwrap();
    assert!(
        inkstead_core::recover_library(
            &recovery_before,
            &server_a.url,
            d_root.path().to_str().unwrap(),
            d_data.path().to_str().unwrap(),
            "Too Late",
            "android",
        )
        .is_err()
    );

    // Moving with delete_from_old_server = true succeeds even when the old server is unreachable.
    let server_c = start_server();
    drop(server_b);
    let moved_again = a.lib.move_sync_server(&server_c.url, None, true).unwrap();
    assert_eq!(moved_again.new_server, server_c.url);
    assert!(!moved_again.old_server_deleted);
    assert!(moved_again.old_server_delete_error.is_some());
    assert!(
        a.lib.wait_synced_for_test(20_000),
        "{:?}",
        a.lib.sync_status()
    );
    drop(c_lib);
}

#[test]
fn device_details_and_fingerprints_match_across_devices() {
    let server = start_server();
    let a = first_device(&server);
    let offer = a.lib.pairing_offer().unwrap();
    let b = join(&a, &offer.qr_payload, None, "Galaxy Tab");

    wait_until("both devices listed on A and B", 10_000, || {
        a.lib.devices().len() == 2 && b.lib.devices().len() == 2
    });

    let a_devices = a.lib.devices();
    let b_devices = b.lib.devices();
    let a_self = a_devices.iter().find(|d| d.this_device).unwrap();
    let a_sees_b = a_devices.iter().find(|d| !d.this_device).unwrap();
    let b_self = b_devices.iter().find(|d| d.this_device).unwrap();
    let b_sees_a = b_devices.iter().find(|d| !d.this_device).unwrap();

    // Fingerprints are deterministic and match across both devices and standalone helper.
    assert_eq!(a_self.id, b_sees_a.id);
    assert_eq!(a_self.fingerprint, b_sees_a.fingerprint);
    assert_eq!(
        a_self.fingerprint,
        inkstead_core::device_fingerprint(&a_self.id).unwrap()
    );
    assert_eq!(b_self.id, a_sees_b.id);
    assert_eq!(b_self.fingerprint, a_sees_b.fingerprint);
    assert_eq!(
        b_self.fingerprint,
        inkstead_core::device_fingerprint(&b_self.id).unwrap()
    );
    assert_ne!(a_self.fingerprint, b_self.fingerprint);
    assert_eq!(a_self.fingerprint.split(' ').count(), 6);
    assert!(a_self.joined_ms > 0);
    assert!(a_sees_b.joined_ms > 0);

    // Device details include transports, join date, online state and matching fingerprint.
    let details_self = a.lib.device_details(&a_self.id).unwrap();
    assert!(details_self.this_device);
    assert_eq!(details_self.name, "Study iPad");
    assert_eq!(details_self.platform, "ipados");
    assert_eq!(details_self.fingerprint, a_self.fingerprint);
    assert!(details_self.joined_ms > 0);
    assert!(details_self.online);
    assert!(
        details_self
            .transports
            .contains(&inkstead_core::Transport::Server)
    );

    let details_other = a.lib.device_details(&a_sees_b.id).unwrap();
    assert!(!details_other.this_device);
    assert_eq!(details_other.name, "Galaxy Tab");
    assert_eq!(details_other.platform, "android");
    assert_eq!(details_other.fingerprint, b_self.fingerprint);
    assert!(
        details_other
            .transports
            .contains(&inkstead_core::Transport::Server)
    );

    assert!(a.lib.device_details("nonexistent").is_none());
    assert!(inkstead_core::device_fingerprint("not-valid").is_err());
}

#[test]
fn recent_sync_notices_cap_persist_and_clear() {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let opts = || OpenOptions {
        device_id: None,
        app_data_dir: Some(data.path().to_owned()),
        ..Default::default()
    };
    {
        let lib = Library::open_shared(root.path(), opts()).unwrap();
        assert!(lib.sync_notices().is_empty());
        for i in 0..115u32 {
            lib.record_sync_notice_for_test(
                inkstead_core::SyncNoticeLevel::Warning,
                "test_notice",
                &format!("Notice #{i}"),
                Some("detail"),
            )
            .unwrap();
        }
        let notices = lib.sync_notices();
        assert_eq!(notices.len(), inkstead_core::sync::MAX_NOTICES);
        assert_eq!(notices[0].message, "Notice #114");
        assert_eq!(
            notices[inkstead_core::sync::MAX_NOTICES - 1].message,
            "Notice #15"
        );
    }

    // Reopening the library preserves the persisted notices.
    let reopened = Library::open_shared(root.path(), opts()).unwrap();
    let notices = reopened.sync_notices();
    assert_eq!(notices.len(), inkstead_core::sync::MAX_NOTICES);
    assert_eq!(notices[0].message, "Notice #114");
    assert_eq!(notices[0].detail.as_deref(), Some("detail"));

    reopened.clear_sync_notices().unwrap();
    assert!(reopened.sync_notices().is_empty());
    drop(reopened);

    let reopened2 = Library::open_shared(root.path(), opts()).unwrap();
    assert!(reopened2.sync_notices().is_empty());
}
