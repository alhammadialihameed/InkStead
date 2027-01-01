// SPDX-License-Identifier: GPL-3.0-or-later

//! People joining a library over the local network, without a server
//! (`docs/collaboration.md` 3.3), on loopback.
//!
//! Discovery is the fake adapter of the LAN tests; the join connection and
//! the sync sessions are real TCP connections with the Noise handshakes.

use std::fs;
use std::sync::Arc;
use std::time::{Duration, Instant};

use inkstead_core::sync::{InviteJoin, MemberRole};
use inkstead_core::{Library, OpenOptions, Transport};

#[path = "common/fake_lan.rs"]
mod fake_lan;

use fake_lan::Net;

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

fn wait_until(what: &str, timeout_ms: u64, mut f: impl FnMut() -> bool) {
    let start = Instant::now();
    while !f() {
        assert!(
            start.elapsed() < Duration::from_millis(timeout_ms),
            "timed out waiting for: {what}"
        );
        std::thread::sleep(Duration::from_millis(20));
    }
}

/// A library without a server, syncing over the (fake) network.
fn owner(net: &Arc<Net>, name: &str) -> Device {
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
    lib.set_lan_adapter(Some(net.adapter(&lib)));
    lib.enable_sync("", &format!("{name}'s iPad"), "ipados")
        .unwrap();
    assert!(lib.sync_status().server.is_none());
    lib.set_display_name(name).unwrap();
    Device {
        lib,
        _root: root,
        _data: data,
    }
}

struct Joining {
    join: InviteJoin,
    root: tempfile::TempDir,
    data: tempfile::TempDir,
}

fn start_join(link: &str, who: &str) -> inkstead_core::Result<Joining> {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let join = inkstead_core::sync::start_invite_join(
        link,
        root.path().join("Shared").to_str().unwrap(),
        data.path().to_str().unwrap(),
        who,
        &format!("{who}'s tablet"),
        "android",
    )?;
    Ok(Joining { join, root, data })
}

fn finish(net: &Arc<Net>, j: Joining) -> Device {
    let lib = loop {
        if let Some(lib) = j.join.wait(30_000).unwrap() {
            break lib;
        }
    };
    lib.set_lan_adapter(Some(net.adapter(&lib)));
    Device {
        lib,
        _root: j.root,
        _data: j.data,
    }
}

/// The whole join: link, request, the same 6 digits on both screens, yes.
fn join(net: &Arc<Net>, admin: &Device, link: &str, who: &str) -> Device {
    let j = start_join(link, who).unwrap();
    let code = j.join.confirm_code();
    wait_until("the request on the admin's device", 10_000, || {
        admin.lib.join_requests().iter().any(|r| r.name == who)
    });
    let request = admin
        .lib
        .join_requests()
        .into_iter()
        .find(|r| r.name == who)
        .unwrap();
    assert_eq!(request.confirm_code, code);
    assert_eq!(request.platform, "android");
    admin.lib.answer_join_request(&request.id, true).unwrap();
    finish(net, j)
}

fn role_of(lib: &Library, name: &str) -> Option<MemberRole> {
    lib.members()
        .into_iter()
        .find(|m| m.name == name)
        .map(|m| m.role)
}

fn type_at_end(lib: &Library, rel: &str, text: &str) {
    let note = lib.open_note(rel).unwrap();
    if note.has_remote_edits() {
        note.take_remote_edits().unwrap();
    }
    let len = note.text().encode_utf16().count() as u32;
    note.insert(len, text).unwrap();
    note.save().unwrap();
}

#[test]
fn unreachable_lan_invite_skips_a_working_loopback_address() {
    let admin = owner(&Arc::new(Net::default()), "Ali");
    let invite = admin
        .lib
        .create_invite(MemberRole::Editor, true, 24, 1)
        .unwrap();
    let link = reqwest::Url::parse(&invite.link).unwrap();
    let addresses = link.query_pairs().find(|(k, _)| k == "a").unwrap().1;
    let port = addresses
        .split(',')
        .next()
        .unwrap()
        .parse::<std::net::SocketAddr>()
        .unwrap()
        .port();
    // Older links included the local listener even when the real address failed.
    let (prefix, _) = invite.link.split_once("&a=").unwrap();
    let old_link = format!("{prefix}&a=192.0.2.1:0,127.0.0.1:{port}");
    let err = start_join(&old_link, "Sara")
        .err()
        .expect("must not join via loopback");
    let message = err.to_string();
    for hint in ["same Wi-Fi", "Local Network", "Inkstead open"] {
        assert!(message.contains(hint), "{message}");
    }
    assert!(admin.lib.join_requests().is_empty());
}

#[test]
fn two_people_join_and_write_together_over_the_lan_alone() {
    let net = Arc::new(Net::default());
    let ali = owner(&net, "Ali");
    ali.lib.create_note("", "Plan").unwrap();
    assert!(!ali.lib.is_shared());

    let invite = ali
        .lib
        .create_invite(MemberRole::Editor, false, 24, 1)
        .unwrap();
    // Over the LAN an admin always confirms.
    assert!(invite.confirm);
    assert!(invite.link.contains("s=lan") && invite.link.contains("a="));
    let parsed = inkstead_core::sync::parse_invite_link(&invite.link).unwrap();
    assert!(parsed.over_lan);
    assert!(parsed.server_url.is_empty());
    assert_eq!(ali.lib.invites().unwrap().len(), 1);
    assert!(ali.lib.is_shared());

    let j = start_join(&invite.link, "Sara").unwrap();
    assert_eq!(j.join.role(), MemberRole::Editor);
    let sara_code = j.join.confirm_code();
    assert_eq!(sara_code.len(), 6);
    wait_until("Sara's request", 10_000, || {
        !ali.lib.join_requests().is_empty()
    });
    let request = ali.lib.join_requests().remove(0);
    assert_eq!(request.name, "Sara");
    assert_eq!(request.role, MemberRole::Editor);
    assert_eq!(request.confirm_code, sara_code);
    ali.lib.answer_join_request(&request.id, true).unwrap();
    assert!(ali.lib.join_requests().is_empty());
    let sara = finish(&net, j);

    assert!(sara.lib.sync_status().server.is_none());
    wait_until("the note on Sara's device", 15_000, || {
        sara.read("Plan.md").as_deref() == Some("# Plan\n")
    });
    for d in [&ali, &sara] {
        wait_until("both know both", 10_000, || d.lib.members().len() == 2);
        assert_eq!(role_of(&d.lib, "Ali"), Some(MemberRole::Owner));
        assert_eq!(role_of(&d.lib, "Sara"), Some(MemberRole::Editor));
    }
    assert_eq!(sara.lib.my_role(), Some(MemberRole::Editor));
    wait_until("connected over the LAN", 10_000, || {
        ali.lib.sync_status().transports.contains(&Transport::Lan)
            && sara.lib.members().iter().all(|m| m.online)
    });
    // The invite was for one person.
    assert!(ali.lib.invites().unwrap().is_empty());

    // Both type into the same note at once: Ali at the end, Sara after the
    // title, each saving after every word.
    let note_ali = ali.lib.open_note("Plan.md").unwrap();
    let note_sara = sara.lib.open_note("Plan.md").unwrap();
    std::thread::scope(|s| {
        s.spawn(|| {
            for i in 0..10 {
                let end = note_ali.text().encode_utf16().count() as u32;
                note_ali.insert(end, &format!("ali{i} ")).unwrap();
                note_ali.save().unwrap();
                std::thread::sleep(Duration::from_millis(7));
            }
        });
        s.spawn(|| {
            for i in 0..10 {
                note_sara.insert(7, &format!("sara{i} ")).unwrap();
                note_sara.save().unwrap();
                std::thread::sleep(Duration::from_millis(5));
            }
        });
    });
    wait_until("the same text on both", 15_000, || {
        for n in [&note_ali, &note_sara] {
            if n.has_remote_edits() {
                n.take_remote_edits().unwrap();
            }
        }
        let (a, s) = (note_ali.text(), note_sara.text());
        a == s && a.matches("ali").count() == 10 && a.matches("sara").count() == 10
    });
    note_ali.save().unwrap();
    note_sara.save().unwrap();
    drop((note_ali, note_sara));

    // Presence over the LAN.
    sara.lib.presence_view(Some("Plan.md"), None);
    wait_until("Ali sees Sara in the note", 10_000, || {
        ali.lib
            .peers()
            .iter()
            .any(|p| p.name == "Sara" && p.item.as_deref() == Some("Plan.md"))
    });
}

#[test]
fn a_declined_request_keeps_nothing_and_a_wrong_link_gets_nowhere() {
    let net = Arc::new(Net::default());
    let ali = owner(&net, "Ali");
    ali.lib.create_note("", "Plan").unwrap();
    let invite = ali
        .lib
        .create_invite(MemberRole::Editor, true, 24, 2)
        .unwrap();

    // A link with another secret (someone who guessed the address): the
    // handshake fails, nothing reaches the admin.
    let forged = {
        let k = invite
            .link
            .split('&')
            .find(|p| p.starts_with("k="))
            .unwrap()
            .to_owned();
        invite
            .link
            .replace(&k, "k=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA")
    };
    assert!(start_join(&forged, "Eve").is_err());
    assert!(ali.lib.join_requests().is_empty());

    // Two people ask at once: each request has its own code.
    let eve = start_join(&invite.link, "Eve").unwrap();
    let sara = start_join(&invite.link, "Sara").unwrap();
    assert_ne!(eve.join.confirm_code(), sara.join.confirm_code());
    wait_until("both requests", 10_000, || {
        ali.lib.join_requests().len() == 2
    });
    let requests = ali.lib.join_requests();
    let by = |name: &str| requests.iter().find(|r| r.name == name).unwrap().clone();
    assert_eq!(by("Eve").confirm_code, eve.join.confirm_code());
    assert_eq!(by("Sara").confirm_code, sara.join.confirm_code());

    // The codes on Ali's screen don't match what Eve says: Ali says no.
    ali.lib.answer_join_request(&by("Eve").id, false).unwrap();
    let declined = eve.join.wait(10_000);
    assert!(
        declined
            .as_ref()
            .is_err_and(|e| e.to_string().contains("declined")),
        "{:?}",
        declined.map(|l| l.is_some())
    );
    assert!(!eve.root.path().join("Shared").exists());
    assert_eq!(ali.lib.members().len(), 1);
    // A no uses nothing up: Sara gets in.
    ali.lib.answer_join_request(&by("Sara").id, true).unwrap();
    let sara = finish(&net, sara);
    wait_until("the note on Sara's device", 15_000, || {
        sara.read("Plan.md").is_some()
    });
    assert_eq!(ali.lib.members().len(), 2);
    assert_eq!(ali.lib.invites().unwrap()[0].uses, 1);

    // The second use; then the invite is used up and nobody answers.
    let _rami = join(&net, &ali, &invite.link, "Rami");
    assert!(ali.lib.invites().unwrap().is_empty());
    let again = start_join(&invite.link, "Nour");
    assert!(again.is_err());
    // A revoked invite is closed too.
    let other = ali
        .lib
        .create_invite(MemberRole::Reader, true, 24, 5)
        .unwrap();
    ali.lib.revoke_invite(&other.id).unwrap();
    assert!(start_join(&other.link, "Nour").is_err());
}

#[test]
fn a_dropped_connection_ends_the_request_and_joining_again_works() {
    let net = Arc::new(Net::default());
    let ali = owner(&net, "Ali");
    ali.lib.create_note("", "Plan").unwrap();
    let invite = ali
        .lib
        .create_invite(MemberRole::Editor, true, 24, 1)
        .unwrap();

    // Sara gives up while she waits: the request goes from Ali's screen.
    let first = start_join(&invite.link, "Sara").unwrap();
    wait_until("the request", 10_000, || ali.lib.join_requests().len() == 1);
    let stale = ali.lib.join_requests().remove(0);
    first.join.cancel();
    assert!(first.join.wait(1_000).is_err());
    wait_until("the request gone", 10_000, || {
        ali.lib.join_requests().is_empty()
    });
    assert!(ali.lib.answer_join_request(&stale.id, true).is_err());

    // Ali's app goes to the background while Sara waits: Sara hears the
    // connection is gone.
    let second = start_join(&invite.link, "Sara").unwrap();
    wait_until("the request", 10_000, || ali.lib.join_requests().len() == 1);
    ali.lib.pause().unwrap();
    let mut lost = None;
    for _ in 0..30 {
        match second.join.wait(500) {
            Ok(None) => {}
            Ok(Some(_)) => panic!("joined while the admin was away"),
            Err(e) => {
                lost = Some(e);
                break;
            }
        }
    }
    let lost = lost.expect("the drop was noticed");
    assert!(lost.to_string().contains("lost"), "{lost}");
    assert_eq!(ali.lib.members().len(), 1);

    // Back: the invite (still unused) works, with the addresses of now.
    ali.lib.resume().unwrap();
    wait_until("the request gone", 10_000, || {
        ali.lib.join_requests().is_empty()
    });
    let link = ali.lib.invites().unwrap()[0].link.clone();
    let sara = join(&net, &ali, &link, "Sara");
    wait_until("the note on Sara's device", 15_000, || {
        sara.read("Plan.md").is_some()
    });

    // Sara drops off; Ali writes; Sara comes back and catches up.
    sara.lib.pause().unwrap();
    type_at_end(&ali.lib, "Plan.md", "while Sara was away\n");
    std::thread::sleep(Duration::from_millis(300));
    assert!(!sara.read("Plan.md").unwrap().contains("away"));
    sara.lib.resume().unwrap();
    wait_until("Sara caught up", 15_000, || {
        sara.read("Plan.md").unwrap().contains("away")
    });

    // Sara's app restarts: the library opens with the members it kept and
    // finds Ali again.
    let root = sara.lib.root().to_owned();
    let data = sara._data.path().to_owned();
    drop(sara.lib);
    let reopened = Library::open_shared(
        &root,
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data),
            ..Default::default()
        },
    )
    .unwrap();
    reopened.set_lan_adapter(Some(net.adapter(&reopened)));
    assert_eq!(reopened.members().len(), 2);
    type_at_end(&ali.lib, "Plan.md", "after the restart\n");
    wait_until("the restarted device caught up", 15_000, || {
        fs::read_to_string(root.join("Plan.md"))
            .unwrap_or_default()
            .contains("after the restart")
    });
}

#[test]
fn readers_admins_and_removed_people_without_a_server() {
    let net = Arc::new(Net::default());
    let ali = owner(&net, "Ali");
    ali.lib.create_note("", "Plan").unwrap();
    let link = ali
        .lib
        .create_invite(MemberRole::Editor, true, 24, 1)
        .unwrap()
        .link;
    let sara = join(&net, &ali, &link, "Sara");

    // Sara becomes an admin and invites Rami as a reader herself. Ali's
    // device learns of Rami from Sara's and lets him connect.
    let sara_id = ali
        .lib
        .members()
        .into_iter()
        .find(|m| m.name == "Sara")
        .unwrap()
        .person_id;
    ali.lib
        .set_member_role(&sara_id, MemberRole::Admin)
        .unwrap();
    wait_until("Sara is an admin on her device", 10_000, || {
        sara.lib.my_role() == Some(MemberRole::Admin)
    });
    let link = sara
        .lib
        .create_invite(MemberRole::Reader, true, 24, 1)
        .unwrap()
        .link;
    let rami = join(&net, &sara, &link, "Rami");
    wait_until("Rami on all three", 15_000, || {
        [&ali, &sara, &rami]
            .iter()
            .all(|d| d.lib.members().len() == 3)
    });
    assert_eq!(rami.lib.my_role(), Some(MemberRole::Reader));
    wait_until("Rami connected to Ali", 15_000, || {
        ali.lib
            .members()
            .iter()
            .any(|m| m.name == "Rami" && m.online)
    });
    // Sara can't remove the owner; an editor-turned-reader can't invite.
    let ali_id = sara
        .lib
        .members()
        .into_iter()
        .find(|m| m.name == "Ali")
        .unwrap()
        .person_id;
    assert!(sara.lib.remove_member(&ali_id).is_err());
    assert!(
        rami.lib
            .create_invite(MemberRole::Editor, true, 24, 1)
            .is_err()
    );

    // A reader's change stays with the reader.
    wait_until("the note on Rami's device", 15_000, || {
        rami.read("Plan.md").is_some()
    });
    type_at_end(&rami.lib, "Plan.md", "rami was here\n");
    type_at_end(&ali.lib, "Plan.md", "from ali\n");
    wait_until("Ali's line on Rami's device", 15_000, || {
        rami.read("Plan.md").unwrap().contains("from ali")
    });
    std::thread::sleep(Duration::from_millis(500));
    assert!(!ali.read("Plan.md").unwrap().contains("rami"));
    assert!(!sara.read("Plan.md").unwrap().contains("rami"));

    // Ali removes Sara: a new key for Ali and Rami only.
    ali.lib.remove_member(&sara_id).unwrap();
    wait_until("Sara gone everywhere", 15_000, || {
        [&ali, &rami].iter().all(|d| d.lib.members().len() == 2)
    });
    wait_until("Sara knows", 15_000, || {
        sara.lib
            .sync_status()
            .message
            .is_some_and(|m| m.contains("removed"))
    });
    type_at_end(&ali.lib, "Plan.md", "after sara left\n");
    wait_until("Rami reads the new key's change", 15_000, || {
        rami.read("Plan.md").unwrap().contains("after sara left")
    });
    std::thread::sleep(Duration::from_millis(500));
    assert!(!sara.read("Plan.md").unwrap().contains("after sara left"));
    // Sara keeps her copy.
    assert!(sara.read("Plan.md").unwrap().contains("from ali"));
}

/// Adds a device of the same person over the LAN (SYN-09 pairing).
fn pair(net: &Arc<Net>, from: &Device, name: &str) -> Device {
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
    wait_until("the pairing request", 10_000, || {
        from.lib.pairing_request().is_some()
    });
    let request = from.lib.pairing_request().unwrap();
    from.lib.answer_pairing(&request.id, true).unwrap();
    let lib = pending.finish().unwrap();
    lib.set_lan_adapter(Some(net.adapter(&lib)));
    Device {
        lib,
        _root: root,
        _data: data,
    }
}

#[test]
fn a_new_device_of_a_member_learns_the_members_from_its_own_devices() {
    let net = Arc::new(Net::default());
    let ali = owner(&net, "Ali");
    ali.lib.create_note("", "Plan").unwrap();
    let link = ali
        .lib
        .create_invite(MemberRole::Editor, true, 24, 1)
        .unwrap()
        .link;
    let sara = join(&net, &ali, &link, "Sara");
    wait_until("the note on Sara's device", 15_000, || {
        sara.read("Plan.md").is_some()
    });

    // Ali's phone, added after Sara joined: it knows Sara from Ali's iPad
    // and syncs with her.
    let phone = pair(&net, &ali, "Ali's phone");
    wait_until("the phone knows both people", 15_000, || {
        phone.lib.members().len() == 2
    });
    assert_eq!(phone.lib.my_role(), Some(MemberRole::Owner));
    // Sara's new tablet, the same way.
    let tablet = pair(&net, &sara, "Sara's tablet");
    wait_until("the tablet knows both people", 15_000, || {
        tablet.lib.members().len() == 2
    });
    assert_eq!(tablet.lib.my_role(), Some(MemberRole::Editor));
    // With the iPads gone, the phone and the tablet still sync.
    ali.lib.pause().unwrap();
    sara.lib.pause().unwrap();
    wait_until("the phone has the note", 15_000, || {
        phone.read("Plan.md").is_some()
    });
    wait_until("the tablet has the note", 15_000, || {
        tablet.read("Plan.md").is_some()
    });
    type_at_end(&tablet.lib, "Plan.md", "from the tablet\n");
    wait_until("the phone gets the tablet's line", 15_000, || {
        phone
            .read("Plan.md")
            .is_some_and(|t| t.contains("from the tablet"))
    });
}

/// Sara for clicking through an app over the LAN, without a server. With
/// a link in `INKSTEAD_PEER_LINK_FILE` she asks to join that library;
/// without one she makes a library of her own ("Biology", a note "Plan")
/// and writes an invite link into the file, letting in whoever asks. The
/// 6-digit code goes into `<file>.code`. Then, for `INKSTEAD_PEER_SECONDS`
/// (default 600), she adds a line to "Plan.md" now and then and says she
/// has it open. Run with `--ignored --nocapture`.
#[test]
#[ignore = "manual testing: a peer on the LAN for a running app; needs INKSTEAD_PEER_LINK_FILE"]
fn sara_over_the_lan_for_manual_testing() {
    let Ok(link_file) = std::env::var("INKSTEAD_PEER_LINK_FILE") else {
        return;
    };
    let seconds: u64 = std::env::var("INKSTEAD_PEER_SECONDS")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or(600);
    let code_file = format!("{link_file}.code");
    let link = fs::read_to_string(&link_file).unwrap_or_default();
    let (lib, _keep) = if link.trim().is_empty() {
        let net = Arc::new(Net::default());
        let sara = owner(&net, "Sara");
        sara.lib.create_note("", "Plan").unwrap();
        let invite = sara
            .lib
            .create_invite(MemberRole::Admin, true, 24, 5)
            .unwrap();
        fs::write(&link_file, &invite.link).unwrap();
        eprintln!("invite link in {link_file}: {}", invite.link);
        let lib = Arc::clone(&sara.lib);
        (lib, Some(sara))
    } else {
        let j = start_join(link.trim(), "Sara").unwrap();
        fs::write(&code_file, j.join.confirm_code()).unwrap();
        eprintln!("asked to join, code {}", j.join.confirm_code());
        let lib = loop {
            if let Some(lib) = j.join.wait(5_000).unwrap() {
                break lib;
            }
        };
        eprintln!("joined {}", lib.root().display());
        std::mem::forget(j.root);
        std::mem::forget(j.data);
        (lib, None)
    };
    let start = Instant::now();
    let mut tick = 0u32;
    while start.elapsed() < Duration::from_secs(seconds) {
        for r in lib.join_requests() {
            fs::write(&code_file, &r.confirm_code).unwrap();
            eprintln!(
                "{} asks to join, code {}; letting in",
                r.name, r.confirm_code
            );
            if let Err(e) = lib.answer_join_request(&r.id, true) {
                eprintln!("letting in failed: {e}");
            }
        }
        if lib.root().join("Plan.md").exists() {
            lib.presence_view(Some("Plan.md"), None);
            if tick % 5 == 4 {
                type_at_end(
                    &lib,
                    "Plan.md",
                    &format!("Sara over the LAN, line {}\n", tick / 5),
                );
            }
        }
        if tick.is_multiple_of(5) {
            let people: Vec<String> = lib
                .members()
                .iter()
                .map(|m| {
                    format!(
                        "{} ({:?}{})",
                        m.name,
                        m.role,
                        if m.online { ", online" } else { "" }
                    )
                })
                .collect();
            eprintln!("members: {}", people.join(", "));
        }
        tick += 1;
        std::thread::sleep(Duration::from_secs(2));
    }
    lib.presence_leave();
}
