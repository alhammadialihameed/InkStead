// SPDX-License-Identifier: GPL-3.0-or-later

//! Two people in one library through a real inkstead-sync server (M8,
//! `docs/collaboration.md`): invites, editing the same note at the same
//! time, presence, readers, removal and sharing one folder.
//!
//! The server is started as in `tests/sync.rs`.

use std::fs;
use std::net::TcpListener;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::{Arc, OnceLock};
use std::time::{Duration, Instant};

use inkstead_core::sync::{CursorRange, MemberRole, PagePoint, PageRect};
use inkstead_core::{Library, OpenOptions, Transport};

#[path = "common/fake_lan.rs"]
mod fake_lan;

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
    _dir: tempfile::TempDir,
}

impl Drop for Server {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}

/// A server with open registration (the server's own tests cover
/// registering through a library invite on an invite-only server).
fn start_server() -> Server {
    let dir = tempfile::tempdir().unwrap();
    let port = TcpListener::bind("127.0.0.1:0")
        .unwrap()
        .local_addr()
        .unwrap()
        .port();
    let child = server_command::isolated_server_command(&server_binary())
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

fn owner(server: &Server, name: &str) -> Device {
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
    lib.enable_sync(&server.url, &format!("{name}'s iPad"), "ipados")
        .unwrap();
    assert!(lib.wait_synced_for_test(20_000), "{:?}", lib.sync_status());
    lib.set_display_name(name).unwrap();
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

/// `who` opens `link` and `admin` says yes (or the invite needs no yes).
fn join(admin: &Device, link: &str, who: &str, confirm: bool) -> Device {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let pending = inkstead_core::sync::start_invite_join(
        link,
        root.path().to_str().unwrap(),
        data.path().to_str().unwrap(),
        who,
        &format!("{who}'s tablet"),
        "android",
    )
    .unwrap();
    if confirm {
        wait_until("the join request on the admin's device", 15_000, || {
            admin.lib.check_join_requests().unwrap();
            !admin.lib.join_requests().is_empty()
        });
        let request = admin.lib.join_requests().remove(0);
        assert_eq!(request.name, who);
        assert_eq!(request.confirm_code, pending.confirm_code());
        admin.lib.answer_join_request(&request.id, true).unwrap();
        assert!(admin.lib.join_requests().is_empty());
    } else {
        // An admin device lets them in on its own.
        let _ = admin.lib.check_join_requests();
    }
    let start = Instant::now();
    let lib = loop {
        if let Some(lib) = pending.wait(1_000).unwrap() {
            break lib;
        }
        assert!(start.elapsed() < Duration::from_secs(30), "no answer");
    };
    Device {
        lib,
        _root: root,
        _data: data,
    }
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
fn two_people_edit_one_note_at_the_same_time() {
    let start = Instant::now();
    let mut last = start;
    let mut phase = |label: &str| {
        let now = Instant::now();
        eprintln!("PHASE {label} {} {}", (now-last).as_millis(), (now-start).as_millis());
        last = now;
    };
    let _bin = server_binary();
    phase("build");
    let server = start_server();
    phase("server");
    let ali = owner(&server, "Ali");
    phase("owner");
    ali.lib.create_note("", "Plan").unwrap();
    assert!(!ali.lib.is_shared());

    let invite = ali
        .lib
        .create_invite(MemberRole::Editor, true, 24, 1)
        .unwrap();
    assert!(
        invite.link.starts_with("inkstead://join?v=1&s="),
        "{}",
        invite.link
    );
    assert!(ali.lib.is_shared());
    let parsed = inkstead_core::sync::parse_invite_link(&invite.link).unwrap();
    assert_eq!(parsed.server_url, server.url);
    assert_eq!(ali.lib.invites().unwrap().len(), 1);

    phase("invite");
    let sara = join(&ali, &invite.link, "Sara", true);
    phase("join");
    wait_until("the note on Sara's device", 15_000, || {
        sara.read("Plan.md").as_deref() == Some("# Plan\n")
    });
    phase("note");
    assert_eq!(sara.lib.id(), ali.lib.id());
    assert_eq!(sara.lib.my_role(), Some(MemberRole::Editor));
    // The used invite is closed.
    assert!(ali.lib.invites().unwrap().is_empty());

    // Both people know each other by name.
    wait_until("both members on both devices", 15_000, || {
        ali.lib.refresh_members().unwrap();
        sara.lib.refresh_members().unwrap();
        let names = |d: &Device| {
            let mut n: Vec<String> = d.lib.members().into_iter().map(|m| m.name).collect();
            n.sort();
            n
        };
        names(&ali) == ["Ali", "Sara"] && names(&sara) == ["Ali", "Sara"]
    });
    phase("members");
    let members = sara.lib.members();
    assert!(members[0].this_person);
    assert_eq!(
        members.iter().find(|m| m.name == "Ali").unwrap().role,
        MemberRole::Owner
    );

    // Both type into the same note at once: Ali at the end, Sara after the
    // title, each saving after every word.
    let note_ali = ali.lib.open_note("Plan.md").unwrap();
    let note_sara = sara.lib.open_note("Plan.md").unwrap();
    std::thread::scope(|s| {
        s.spawn(|| {
            for i in 0..25 {
                let end = note_ali.text().encode_utf16().count() as u32;
                note_ali.insert(end, &format!("A{i} ")).unwrap();
                note_ali.save().unwrap();
                std::thread::sleep(Duration::from_millis(7));
            }
        });
        s.spawn(|| {
            for i in 0..25 {
                note_sara.insert(7, &format!("S{i} ")).unwrap();
                note_sara.save().unwrap();
                std::thread::sleep(Duration::from_millis(5));
            }
        });
    });
    phase("edit");
    let took = wait_until("the same text on both devices", 20_000, || {
        if note_ali.has_remote_edits() {
            note_ali.take_remote_edits().unwrap();
        }
        if note_sara.has_remote_edits() {
            note_sara.take_remote_edits().unwrap();
        }
        let a = note_ali.text();
        a == note_sara.text() && a.matches(' ').count() >= 51
    });
    eprintln!("both devices agreed {took:?} after the last word");
    let text = note_ali.text();
    for i in 0..25 {
        assert!(text.contains(&format!("A{i} ")), "{text}");
        assert!(text.contains(&format!("S{i} ")), "{text}");
    }
    assert!(text.starts_with("# Plan\n"), "{text}");
    phase("agree");
    settle(&[&ali]);
    phase("settle_ali");
    settle(&[&sara]);
    phase("settle_sara");
    assert_eq!(ali.read("Plan.md"), sara.read("Plan.md"));

    // Presence: Ali's cursor in the note, Sara's pen on a page.
    ali.lib.presence_view(Some("Plan.md"), None);
    ali.lib
        .presence_cursor(Some(CursorRange { anchor: 2, head: 6 }));
    let took = wait_until("Ali's cursor on Sara's screen", 10_000, || {
        sara.lib.peers().iter().any(|p| {
            p.name == "Ali"
                && p.item.as_deref() == Some("Plan.md")
                && p.cursor == Some(CursorRange { anchor: 2, head: 6 })
        })
    });
    eprintln!("a cursor reached the other person in {took:?}");
    phase("cursor");
    let book = sara.lib.create_notebook_in("", "Sketches").unwrap();
    sara.lib.presence_view(Some(&book.path), Some("p1"));
    sara.lib.presence_stroke_begin(0xff00_80ff, 2.5);
    for i in 0..30 {
        let f = i as f32;
        sara.lib.presence_stroke_points(&[f, f * 2.0, 0.5]);
        std::thread::sleep(Duration::from_millis(5));
    }
    wait_until("Sara's stroke in progress on Ali's screen", 10_000, || {
        ali.lib.peers().iter().any(|p| {
            p.name == "Sara"
                && p.page.as_deref() == Some("p1")
                && p.stroke
                    .as_ref()
                    .is_some_and(|s| s.points.len() == 90 && s.color == 0xff00_80ff)
                && p.pointer == Some(PagePoint { x: 29.0, y: 58.0 })
        })
    });
    phase("stroke");
    sara.lib.presence_stroke_end();
    wait_until("the stroke ends on Ali's screen", 10_000, || {
        ali.lib
            .peers()
            .iter()
            .any(|p| p.name == "Sara" && p.stroke.is_none())
    });
    // Nobody sees themselves.
    assert!(ali.lib.peers().iter().all(|p| p.name != "Ali"));
    phase("end");
    sara.lib.presence_leave();
    wait_until("Sara left Ali's screen", 10_000, || {
        ali.lib.peers().is_empty()
    });
    phase("leave");
    drop((note_ali,note_sara,sara,ali,server));
    phase("drop");
}

#[test]
fn readers_and_removed_people_change_nothing() {
    let server = start_server();
    let ali = owner(&server, "Ali");
    ali.lib.create_note("", "Notes").unwrap();

    // A reader, let in without a confirmation.
    let invite = ali
        .lib
        .create_invite(MemberRole::Reader, false, 24, 5)
        .unwrap();
    let rami = join(&ali, &invite.link, "Rami", false);
    wait_until("the note on Rami's device", 15_000, || {
        rami.read("Notes.md").is_some()
    });
    assert_eq!(rami.lib.my_role(), Some(MemberRole::Reader));
    // Ali named the reader, who can't write in the library.
    wait_until("Rami's name on Ali's device", 15_000, || {
        ali.lib.refresh_members().unwrap();
        ali.lib.members().iter().any(|m| m.name == "Rami")
    });

    // A reader's change stays on the reader's device.
    let note_rami = rami.lib.open_note("Notes.md").unwrap();
    note_rami.insert(0, "reader was here\n").unwrap();
    note_rami.save().unwrap();
    // Ali's change reaches the reader.
    let note_ali = ali.lib.open_note("Notes.md").unwrap();
    let end = note_ali.text().encode_utf16().count() as u32;
    note_ali.insert(end, "from Ali\n").unwrap();
    note_ali.save().unwrap();
    wait_until("Ali's change in Rami's open note", 15_000, || {
        if note_rami.has_remote_edits() {
            note_rami.take_remote_edits().unwrap();
        }
        note_rami.text().contains("from Ali")
    });
    std::thread::sleep(Duration::from_millis(500));
    assert!(!note_ali.text().contains("reader was here"));

    // Sara edits, is removed, and from then on is cut off both ways.
    let invite = ali
        .lib
        .create_invite(MemberRole::Editor, true, 24, 1)
        .unwrap();
    let sara = join(&ali, &invite.link, "Sara", true);
    wait_until("the note on Sara's device", 15_000, || {
        sara.read("Notes.md")
            .is_some_and(|t| t.contains("from Ali"))
    });
    let note_sara = sara.lib.open_note("Notes.md").unwrap();
    note_sara.insert(0, "Sara before\n").unwrap();
    note_sara.save().unwrap();
    wait_until("Sara's change in Ali's open note", 15_000, || {
        if note_ali.has_remote_edits() {
            note_ali.take_remote_edits().unwrap();
        }
        note_ali.text().contains("Sara before")
    });
    let sara_id = ali
        .lib
        .members()
        .into_iter()
        .find(|m| m.name == "Sara")
        .unwrap()
        .person_id;
    ali.lib.remove_member(&sara_id).unwrap();
    assert!(ali.lib.members().iter().all(|m| m.name != "Sara"));
    note_sara.insert(0, "Sara after\n").unwrap();
    note_sara.save().unwrap();
    let end = note_ali.text().encode_utf16().count() as u32;
    note_ali.insert(end, "after removal\n").unwrap();
    note_ali.save().unwrap();
    // Rami still gets Ali's changes, under the new key.
    wait_until("Ali's new change in Rami's open note", 15_000, || {
        if note_rami.has_remote_edits() {
            note_rami.take_remote_edits().unwrap();
        }
        note_rami.text().contains("after removal")
    });
    std::thread::sleep(Duration::from_millis(1000));
    for note in [&note_ali, &note_sara] {
        if note.has_remote_edits() {
            note.take_remote_edits().unwrap();
        }
    }
    assert!(!note_ali.text().contains("Sara after"));
    assert!(!note_sara.text().contains("after removal"));
}

#[test]
fn sharing_a_folder_makes_a_library_of_it() {
    let server = start_server();
    let ali = owner(&server, "Ali");
    ali.lib.create_folder("", "Biology").unwrap();
    ali.lib.create_note("Biology", "Cells").unwrap();
    ali.lib.create_notebook_in("Biology", "Sketches").unwrap();
    ali.lib.create_note("", "Private").unwrap();

    let shared_dir = tempfile::tempdir().unwrap();
    let shared_root = shared_dir.path().join("Biology");
    let shared = ali.lib.share_item("Biology", &shared_root, "Ali").unwrap();
    assert_ne!(shared.id(), ali.lib.id());
    assert!(shared_root.join("Biology/Cells.md").is_file());
    assert!(ali.read("Biology/Cells.md").is_none(), "moved to the trash");
    assert!(ali.read("Private.md").is_some());
    // In its place: a mount of the shared copy.
    let mounts = ali.lib.mounts_in("").unwrap();
    assert_eq!(mounts.len(), 1);
    assert_eq!(mounts[0].name, "Biology");
    assert_eq!(mounts[0].item, "Biology");
    assert_eq!(mounts[0].library_id, shared.id());
    assert_eq!(
        inkstead_core::sync::resolve_mount(&mounts[0], shared_dir.path().to_str().unwrap())
            .as_deref(),
        Some(shared_root.to_str().unwrap())
    );

    let invite = shared
        .create_invite(MemberRole::Editor, true, 24, 1)
        .unwrap();
    let sara = {
        let admin = Device {
            lib: Arc::clone(&shared),
            _root: tempfile::tempdir().unwrap(),
            _data: tempfile::tempdir().unwrap(),
        };
        join(&admin, &invite.link, "Sara", true)
    };
    wait_until("the shared folder on Sara's device", 15_000, || {
        sara.read("Biology/Cells.md").as_deref() == Some("# Cells\n")
    });
    assert!(sara.read("Private.md").is_none());
    assert_eq!(sara.lib.name(), "Biology");

    // Sara shows it in a folder of her own library, and the mount goes to
    // her other devices with that library's settings.
    let home_dir = tempfile::tempdir().unwrap();
    let home = Library::open_shared(home_dir.path(), OpenOptions::default()).unwrap();
    home.create_folder("", "School").unwrap();
    let m = home.add_mount("School", &sara.lib, "", None).unwrap();
    assert_eq!(m.name, "Biology");
    assert_eq!(m.kind, inkstead_core::sync::MountKind::Library);
    assert_eq!(m.library_id, ali.lib.mounts().unwrap()[0].library_id);

    // A note shared alone sits in a folder of its own.
    ali.lib.create_note("", "Recipe").unwrap();
    let note_dir = shared_dir.path().join("Recipe");
    let shared_note = ali.lib.share_item("Recipe.md", &note_dir, "Ali").unwrap();
    let m = ali
        .lib
        .mounts_in("")
        .unwrap()
        .into_iter()
        .find(|m| m.library_id == shared_note.id())
        .unwrap();
    assert_eq!(m.kind, inkstead_core::sync::MountKind::Note);
    assert!(note_dir.join(&m.item).is_file(), "{}", m.item);
}

#[test]
fn two_people_keep_working_over_the_lan_without_the_server() {
    let server = start_server();
    let net = Arc::new(fake_lan::Net::default());
    let ali = owner(&server, "Ali");
    ali.lib.create_note("", "Plan").unwrap();
    let invite = ali
        .lib
        .create_invite(MemberRole::Editor, true, 24, 1)
        .unwrap();
    let sara = join(&ali, &invite.link, "Sara", true);
    let invite = ali
        .lib
        .create_invite(MemberRole::Reader, false, 24, 1)
        .unwrap();
    let rami = join(&ali, &invite.link, "Rami", false);
    for d in [&ali, &sara, &rami] {
        wait_until("the note everywhere", 15_000, || {
            d.read("Plan.md").is_some()
        });
    }
    // Everyone knows everyone, checked from the membership log; that list
    // is what the LAN accepts.
    wait_until("all members known", 15_000, || {
        [&ali, &sara, &rami].iter().all(|d| {
            d.lib.refresh_members().unwrap();
            d.lib.members().len() == 3
        })
    });
    settle(&[&ali, &sara, &rami]);
    for d in [&ali, &sara, &rami] {
        d.lib.set_lan_adapter(Some(net.adapter(&d.lib)));
    }
    wait_until("all three connected over the LAN", 15_000, || {
        [&ali, &sara, &rami]
            .iter()
            .all(|d| d.lib.sync_status().lan_peers == 2)
    });
    assert!(ali.lib.sync_status().transports.contains(&Transport::Lan));

    // The server goes away; edits keep travelling between the two people.
    drop(server);
    let note_ali = ali.lib.open_note("Plan.md").unwrap();
    let note_sara = sara.lib.open_note("Plan.md").unwrap();
    let end = note_ali.text().encode_utf16().count() as u32;
    note_ali.insert(end, "from Ali\n").unwrap();
    note_ali.save().unwrap();
    note_sara.insert(0, "from Sara\n").unwrap();
    note_sara.save().unwrap();
    let took = wait_until("both edits on both devices", 15_000, || {
        for n in [&note_ali, &note_sara] {
            if n.has_remote_edits() {
                n.take_remote_edits().unwrap();
            }
        }
        let a = note_ali.text();
        a == note_sara.text() && a.contains("from Ali") && a.contains("from Sara")
    });
    eprintln!("edits between two people over the LAN agreed in {took:?}");
    wait_until("both edits at the reader", 15_000, || {
        rami.read("Plan.md")
            .is_some_and(|t| t.contains("from Ali") && t.contains("from Sara"))
    });

    // A reader's change stays with the reader over the LAN too.
    let note_rami = rami.lib.open_note("Plan.md").unwrap();
    note_rami.insert(0, "reader was here\n").unwrap();
    note_rami.save().unwrap();
    std::thread::sleep(Duration::from_millis(800));
    for n in [&note_ali, &note_sara] {
        if n.has_remote_edits() {
            n.take_remote_edits().unwrap();
        }
        assert!(!n.text().contains("reader was here"));
    }

    // Presence travels over the LAN: Sara's cursor reaches Ali.
    sara.lib.presence_view(Some("Plan.md"), None);
    sara.lib
        .presence_cursor(Some(CursorRange { anchor: 1, head: 3 }));
    let took = wait_until("Sara's cursor on Ali's screen over the LAN", 10_000, || {
        ali.lib
            .peers()
            .iter()
            .any(|p| p.name == "Sara" && p.cursor == Some(CursorRange { anchor: 1, head: 3 }))
    });
    eprintln!("a cursor crossed the LAN in {took:?}");
    sara.lib.presence_leave();
    wait_until("Sara left", 10_000, || ali.lib.peers().is_empty());
}

#[test]
fn following_shows_the_leaders_page_and_ends_when_they_leave() {
    let server = start_server();
    let ali = owner(&server, "Ali");
    let book = ali.lib.create_notebook_in("", "Lecture").unwrap();
    let invite = ali
        .lib
        .create_invite(MemberRole::Editor, true, 24, 1)
        .unwrap();
    let sara = join(&ali, &invite.link, "Sara", true);
    wait_until("both members known", 15_000, || {
        ali.lib.refresh_members().unwrap();
        sara.lib.refresh_members().unwrap();
        ali.lib.members().len() == 2 && sara.lib.members().len() == 2
    });
    let ali_id = ali.lib.members()[0].person_id.clone();

    // Nobody to follow yet: Ali has said nothing.
    assert!(sara.lib.follow(&ali_id).is_err());
    let me = sara.lib.members()[0].person_id.clone();
    assert!(sara.lib.follow(&me).is_err(), "not oneself");

    ali.lib.presence_view(Some(&book.path), Some("p1"));
    let view = PageRect {
        x: 0.0,
        y: 300.0,
        width: 600.0,
        height: 800.0,
    };
    ali.lib.presence_viewport(Some(view));
    wait_until("Ali here on Sara's screen", 10_000, || {
        sara.lib.peers().iter().any(|p| p.viewport == Some(view))
    });
    sara.lib.follow(&ali_id).unwrap();
    assert_eq!(sara.lib.following().as_deref(), Some(ali_id.as_str()));
    let t = sara.lib.follow_target().unwrap();
    assert_eq!(t.item.as_deref(), Some(book.path.as_str()));
    assert_eq!(t.page.as_deref(), Some("p1"));
    assert_eq!(t.viewport, Some(view));
    sara.lib.presence_view(Some(&book.path), Some("p1"));
    // The leader sees who follows them.
    wait_until("Sara follows, on Ali's screen", 10_000, || {
        ali.lib.followers().iter().any(|p| p.name == "Sara")
    });

    // Ali turns the page; the target moves with them.
    ali.lib.presence_view(Some(&book.path), Some("p2"));
    wait_until("the new page in the target", 10_000, || {
        sara.lib
            .follow_target()
            .is_some_and(|t| t.page.as_deref() == Some("p2"))
    });
    sara.lib.presence_view(Some(&book.path), Some("p2"));
    assert!(sara.lib.following().is_some(), "same page: still following");

    // Writing oneself ends following.
    sara.lib.presence_stroke_begin(0xff00_00ff, 2.0);
    assert!(sara.lib.following().is_none());
    sara.lib.presence_stroke_end();

    // Going elsewhere ends it too.
    sara.lib.follow(&ali_id).unwrap();
    sara.lib.presence_view(Some(&book.path), Some("p9"));
    assert!(sara.lib.following().is_none());

    // And the leader leaving.
    sara.lib.follow(&ali_id).unwrap();
    ali.lib.presence_leave();
    wait_until("following ends when Ali leaves", 10_000, || {
        sara.lib.follow_target().is_none()
    });
    assert!(sara.lib.following().is_none());
}

fn draw(lib: &Library, notebook_id: &str, page: &inkstead_core::PageId, x: i32) {
    let nb = inkstead_core::NotebookId::parse(notebook_id).unwrap();
    let book = lib.open_notebook_shared(&nb).unwrap();
    let editor = book.lock().unwrap().open_editor(page).unwrap();
    let mut ed = editor.lock().unwrap();
    let point = |dx: i32| inkstead_core::InkPoint {
        x: x + dx,
        y: 1000,
        pressure: 5000,
        altitude: 0,
        azimuth: 0,
        t: 10,
        roll: 0,
    };
    ed.add_stroke(
        inkstead_core::StrokeStyle::for_pen(
            inkstead_core::Tool::Ballpoint,
            inkstead_core::Color::rgba(0, 0, 0, 255),
            1.0,
        ),
        vec![point(0), point(500)],
    )
    .unwrap();
    ed.save().unwrap();
}

#[test]
fn authors_are_known_for_text_and_strokes() {
    let server = start_server();
    let ali = owner(&server, "Ali");
    ali.lib.create_note("", "Plan").unwrap();
    let book = ali.lib.create_notebook_in("", "Sketches").unwrap();
    let notebook_id = book.notebook_id.clone().unwrap();
    let invite = ali
        .lib
        .create_invite(MemberRole::Editor, true, 24, 1)
        .unwrap();
    let sara = join(&ali, &invite.link, "Sara", true);
    wait_until("the note and notebook on Sara's device", 15_000, || {
        sara.read("Plan.md").is_some() && sara.lib.root().join(&book.path).exists()
    });
    wait_until("both members known", 15_000, || {
        ali.lib.refresh_members().unwrap();
        sara.lib.refresh_members().unwrap();
        ali.lib.members().len() == 2 && sara.lib.members().len() == 2
    });
    assert!(!ali.lib.show_authors());
    ali.lib.set_show_authors(true).unwrap();
    assert!(ali.lib.show_authors());
    assert!(!sara.lib.show_authors(), "a choice of each device");

    let note = sara.lib.open_note("Plan.md").unwrap();
    let end = note.text().encode_utf16().count() as u32;
    note.insert(end, "Sara's line\n").unwrap();
    note.save().unwrap();
    let page = {
        let nb = inkstead_core::NotebookId::parse(&notebook_id).unwrap();
        let b = ali.lib.open_notebook_shared(&nb).unwrap();
        b.lock().unwrap().pages()[0].id.clone()
    };
    draw(&ali.lib, &notebook_id, &page, 1000);
    wait_until("the page on Sara's device", 15_000, || {
        sara.lib
            .stroke_authors(page.as_str())
            .is_ok_and(|s| s.len() == 1)
    });
    draw(&sara.lib, &notebook_id, &page, 3000);
    wait_until("Sara's line on Ali's device", 15_000, || {
        ali.read("Plan.md")
            .is_some_and(|t| t.contains("Sara's line"))
    });

    // On both devices the same people wrote the same parts.
    for d in [&ali, &sara] {
        let spans = d.lib.text_authors("Plan.md").unwrap();
        let names: Vec<(&str, u32, u32)> = spans
            .iter()
            .map(|s| (s.name.as_str(), s.start, s.end))
            .collect();
        assert_eq!(names, vec![("Ali", 0, 7), ("Sara", 7, 19)], "{spans:?}");
        let sara_color = d
            .lib
            .members()
            .into_iter()
            .find(|m| m.name == "Sara")
            .unwrap()
            .color;
        assert_eq!(spans[1].color, sara_color);
    }
    wait_until(
        "both strokes with their authors on Ali's device",
        15_000,
        || {
            let mut names: Vec<String> = ali
                .lib
                .stroke_authors(page.as_str())
                .unwrap()
                .into_iter()
                .map(|s| s.name)
                .collect();
            names.sort();
            names == ["Ali", "Sara"]
        },
    );
    assert!(ali.lib.stroke_authors("not a page").is_err());
}

/// A second person for trying the apps by hand: Sara makes a shared library on the server in
/// `INKSTEAD_PEER_SERVER` with a note and a notebook, writes an invite link (no confirmation) to
/// `INKSTEAD_PEER_LINK_FILE`, and then for `INKSTEAD_PEER_SECONDS` (default 600) writes into the
/// note, draws on the notebook's first page and reports where she is, with a moving viewport, so
/// an app can follow her and show the authors. Run with `--ignored --nocapture`.
#[test]
#[ignore = "manual testing: a peer for a running app; needs INKSTEAD_PEER_SERVER"]
fn sara_as_a_peer_for_manual_testing() {
    let Ok(server_url) = std::env::var("INKSTEAD_PEER_SERVER") else {
        return;
    };
    let link_file = std::env::var("INKSTEAD_PEER_LINK_FILE").expect("INKSTEAD_PEER_LINK_FILE");
    let seconds: u64 = std::env::var("INKSTEAD_PEER_SECONDS")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or(600);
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
    lib.enable_sync(&server_url, "Sara's tablet", "android")
        .unwrap();
    assert!(lib.wait_synced_for_test(20_000), "{:?}", lib.sync_status());
    lib.set_display_name("Sara").unwrap();
    lib.create_note("", "Plan").unwrap();
    let book = lib.create_notebook_in("", "Sketches").unwrap();
    let notebook_id = book.notebook_id.clone().unwrap();
    let page = {
        let nb = inkstead_core::NotebookId::parse(&notebook_id).unwrap();
        let b = lib.open_notebook_shared(&nb).unwrap();
        b.lock().unwrap().pages()[0].id.clone()
    };
    let note = lib.open_note("Plan.md").unwrap();
    let end = note.text().encode_utf16().count() as u32;
    note.insert(end, "Sara wrote this line.\n").unwrap();
    note.save().unwrap();
    draw(&lib, &notebook_id, &page, 3000);
    let invite = lib.create_invite(MemberRole::Editor, false, 24, 5).unwrap();
    fs::write(&link_file, &invite.link).unwrap();
    eprintln!("invite link in {link_file}: {}", invite.link);
    let start = Instant::now();
    let mut tick = 0u32;
    while start.elapsed() < Duration::from_secs(seconds) {
        let _ = lib.check_join_requests();
        let _ = lib.refresh_members();
        lib.presence_view(Some(&book.path), Some(page.as_str()));
        // The viewport goes down the page and back, so following shows it move.
        let y = 100.0 + f32::from(u8::try_from(tick % 6).unwrap()) * 80.0;
        lib.presence_viewport(Some(PageRect {
            x: 0.0,
            y,
            width: 420.0,
            height: 520.0,
        }));
        lib.presence_pointer(
            Some(PagePoint {
                x: 200.0,
                y: y + 150.0,
            }),
            Some("pen"),
        );
        if tick % 10 == 5 {
            draw(&lib, &notebook_id, &page, 1500 + (tick as i32 % 40) * 200);
        }
        tick += 1;
        std::thread::sleep(Duration::from_secs(2));
    }
    lib.presence_leave();
}
