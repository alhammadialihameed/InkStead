// SPDX-License-Identifier: GPL-3.0-or-later

//! DOC-16: web pages as Markdown notes, on saved pages (no network).

use std::collections::HashMap;
use std::sync::Mutex;

use super::webnote::{Fetched, PageFetcher, absolute, check_web_url, host_of, readable};
use crate::error::Result;
use crate::library::Library;

const NEWS: &str = include_str!("fixtures/web/news.html");
const ARABIC: &str = include_str!("fixtures/web/arabic.html");
const TABLE: &str = include_str!("fixtures/web/table.html");
const SCRIPT: &str = include_str!("fixtures/web/script.html");
const PAYWALL: &str = include_str!("fixtures/web/paywall.html");

/// Saved pages by address; counts what was asked for.
struct Saved {
    pages: HashMap<String, (Vec<u8>, String)>,
    asked: Mutex<Vec<String>>,
}

impl Saved {
    fn new(pages: &[(&str, &[u8], &str)]) -> Saved {
        Saved {
            pages: pages
                .iter()
                .map(|(u, b, t)| ((*u).to_owned(), (b.to_vec(), (*t).to_owned())))
                .collect(),
            asked: Mutex::default(),
        }
    }
}

impl PageFetcher for Saved {
    fn get(&self, url: &str, _max: usize) -> Result<Fetched> {
        self.asked.lock().unwrap().push(url.to_owned());
        match self.pages.get(url) {
            Some((b, t)) => Ok(Fetched {
                bytes: b.clone(),
                content_type: t.clone(),
                url: url.to_owned(),
            }),
            None => Err(super::webnote::net("HTTP 404")),
        }
    }
}

const PNG: &[u8] = b"\x89PNG\r\n\x1a\nfake picture bytes";

fn library() -> (tempfile::TempDir, Library) {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    (dir, lib)
}

#[test]
fn the_readable_part_leaves_out_menus_ads_and_comments() {
    let a = readable(NEWS, "https://dailylab.example/science/cells").unwrap();
    assert_eq!(a.title, "How cells make energy");
    assert_eq!(a.site, "The Daily Lab");
    assert_eq!(a.author.as_deref(), Some("Mira Tan"));
    assert_eq!(a.published.as_deref(), Some("2026-10-02T08:30:00Z"));
    assert!(!a.rtl);
    assert!(!a.partial);
    assert!(a.text.contains("mitochondria"));
    assert!(a.text.contains("electron transport chain"));
    for gone in [
        "Buy the new microscope",
        "Most read",
        "Great article",
        "All rights reserved",
        "Share",
    ] {
        assert!(!a.text.contains(gone), "{gone} is in {}", a.text);
    }
}

#[test]
fn a_page_becomes_a_markdown_note_with_its_pictures() {
    let (_d, lib) = library();
    lib.create_folder("", "Reading").unwrap();
    let url = "https://dailylab.example/science/cells";
    let web = Saved::new(&[
        (url, NEWS.as_bytes(), "text/html; charset=utf-8"),
        ("https://dailylab.example/images/mito.png", PNG, "image/png"),
    ]);
    let note = lib.save_web_note(url, "Reading", true, &web).unwrap();
    assert_eq!(note.title, "How cells make energy");
    assert_eq!(note.pictures, 1);
    assert_eq!(note.missing_pictures, 0);
    assert!(note.path.starts_with("Reading/How cells make energy"));
    let text = std::fs::read_to_string(lib.root().join(&note.path)).unwrap();
    assert!(
        text.starts_with(&format!(
            "---\nsource: \"{url}\"\nsite: \"The Daily Lab\"\nsaved: "
        )),
        "{text}"
    );
    assert!(text.contains("author: \"Mira Tan\""));
    assert!(text.contains("\n# How cells make energy\n"));
    // The page's own h1 is not repeated: the title shows once, as the note's heading.
    assert_eq!(text.matches("How cells make energy").count(), 1, "{text}");
    assert!(text.contains("## The steps"));
    assert!(
        text.contains("1. Glycolysis splits glucose in the cytoplasm."),
        "{text}"
    );
    assert!(
        text.contains("[which fuel to burn](https://dailylab.example/science/fuel)"),
        "{text}"
    );
    // Pictures in order, saved next to the note.
    let pic = text
        .find("![A mitochondrion](<_media/web-")
        .expect("picture");
    assert!(text.find("electron transport chain").unwrap() < pic);
    assert!(pic < text.find("which fuel").unwrap());
    let media: Vec<_> = std::fs::read_dir(lib.root().join("Reading/_media"))
        .unwrap()
        .collect();
    assert_eq!(media.len(), 1);
    assert!(!text.contains("Great article"));
}

#[test]
fn pictures_can_stay_on_the_web() {
    let (_d, lib) = library();
    let url = "https://dailylab.example/science/cells";
    let web = Saved::new(&[(url, NEWS.as_bytes(), "text/html")]);
    let note = lib.save_web_note(url, "", false, &web).unwrap();
    assert_eq!(note.pictures, 0);
    let text = std::fs::read_to_string(lib.root().join(&note.path)).unwrap();
    assert!(
        text.contains("](<https://dailylab.example/images/mito.png>)"),
        "{text}"
    );
    assert_eq!(web.asked.lock().unwrap().len(), 1);
    // A picture that fails keeps its address.
    let (_d2, lib2) = library();
    let note = lib2.save_web_note(url, "", true, &web).unwrap();
    assert_eq!(note.missing_pictures, 1);
}

#[test]
fn arabic_pages_keep_their_direction() {
    let a = readable(ARABIC, "https://ulum.example/cell").unwrap();
    assert!(a.rtl);
    assert_eq!(a.title, "الخلية ووحداتها");
    assert_eq!(a.site, "موقع العلوم");
    assert!(a.text.contains("الميتوكوندريا"));
    assert!(!a.text.contains("مقالات أخرى"));
    let (_d, lib) = library();
    let web = Saved::new(&[("https://ulum.example/cell", ARABIC.as_bytes(), "text/html")]);
    let note = lib
        .save_web_note("https://ulum.example/cell", "", true, &web)
        .unwrap();
    let text = std::fs::read_to_string(lib.root().join(&note.path)).unwrap();
    assert!(text.contains("\ndir: rtl\n"));
}

#[test]
fn tables_and_lists_are_kept() {
    let a = readable(TABLE, "https://cells.example/compare").unwrap();
    let md = super::webnote::article_markdown(&a, "https://cells.example/compare", &mut |_| None);
    assert!(md.contains("| Part | Plant cell | Animal cell |"), "{md}");
    assert!(md.contains("| Cell wall | Yes | No |"));
    assert!(md.contains("- Plant cells store water in a large vacuole."));
    assert!(md.contains("**both**"));
    assert!(!md.contains("Login"));
}

#[test]
fn a_page_of_script_has_no_readable_part() {
    assert!(readable(SCRIPT, "https://app.example/").is_none());
    let (_d, lib) = library();
    let web = Saved::new(&[("https://app.example/", SCRIPT.as_bytes(), "text/html")]);
    let err = lib
        .save_web_note("https://app.example/", "", true, &web)
        .unwrap_err();
    assert!(err.to_string().contains("no-readable-part"), "{err}");
}

#[test]
fn a_paywall_is_noticed() {
    let a = readable(PAYWALL, "https://weekly.example/nucleus").unwrap();
    assert!(a.partial);
    assert_eq!(a.title, "Inside the cell nucleus");
    assert!(!a.text.contains("Subscribe to continue"));
}

#[test]
fn refresh_reads_the_page_again() {
    let (_d, lib) = library();
    let url = "https://cells.example/compare";
    let web = Saved::new(&[(url, TABLE.as_bytes(), "text/html")]);
    let note = lib.save_web_note(url, "", true, &web).unwrap();
    let changed = TABLE.replace(
        "Animal cells use small vesicles.",
        "Animal cells use many small vesicles.",
    );
    let web2 = Saved::new(&[(url, changed.as_bytes(), "text/html")]);
    let fresh = lib.refresh_web_note(&note.path, true, &web2).unwrap();
    assert!(fresh.contains("many small vesicles"));
    // The note itself is only replaced after the comparison.
    let text = std::fs::read_to_string(lib.root().join(&note.path)).unwrap();
    assert!(!text.contains("many small vesicles"));
}

#[test]
fn addresses() {
    let base = "https://www.example.org/a/b/page.html?x=1#top";
    assert_eq!(host_of(base), "example.org");
    assert_eq!(
        absolute(base, "/img/x.png"),
        "https://www.example.org/img/x.png"
    );
    assert_eq!(absolute(base, "c.png"), "https://www.example.org/a/b/c.png");
    assert_eq!(
        absolute(base, "../c.png"),
        "https://www.example.org/a/c.png"
    );
    assert_eq!(
        absolute(base, "//cdn.example/p.jpg"),
        "https://cdn.example/p.jpg"
    );
    assert_eq!(
        absolute(base, "https://other.example/"),
        "https://other.example/"
    );
    assert_eq!(
        absolute(base, "#part"),
        "https://www.example.org/a/b/page.html?x=1#part"
    );
}

#[test]
fn links_wait_for_the_network() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        crate::library::OpenOptions {
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    let url = "https://cells.example/compare";
    let offline = Saved::new(&[]);
    let err = lib.save_web_note(url, "", true, &offline).unwrap_err();
    assert!(err.to_string().contains("network: "));
    lib.queue_web_page(url, "").unwrap();
    lib.queue_web_page(url, "").unwrap();
    assert_eq!(lib.pending_web_pages().len(), 1);
    // Still offline: the link stays.
    assert!(
        lib.save_pending_web_pages(true, &offline)
            .unwrap()
            .is_empty()
    );
    assert_eq!(lib.pending_web_pages().len(), 1);
    let online = Saved::new(&[(url, TABLE.as_bytes(), "text/html")]);
    let saved = lib.save_pending_web_pages(true, &online).unwrap();
    assert_eq!(saved.len(), 1);
    assert!(saved[0].is_ok());
    assert!(lib.pending_web_pages().is_empty());
}

#[test]
fn pictures_are_on_by_default() {
    let (_d, lib) = library();
    assert!(lib.web_pictures());
    lib.set_web_pictures(false).unwrap();
    assert!(!lib.web_pictures());
}

/// DOC-16: a web note reaches only the public internet. A local address
/// (this device, the local network, a cloud's metadata address) is refused
/// before anything is asked for: as the page, as a picture on it, or as the
/// `source:` of a synced note being refreshed.
#[test]
fn check_web_url_refuses_local_addresses() {
    for ok in [
        "https://www.example.org/a",
        "http://news.example/x",
        "http://8.8.8.8/",
        "https://[2606:4700::1111]/",
    ] {
        assert!(check_web_url(ok).is_ok(), "{ok}");
    }
    for local in [
        "http://127.0.0.1/",
        "http://localhost:8080/admin",
        "http://router.lan/",
        "http://printer.local/",
        "http://intranet/",
        "http://10.0.0.1/",
        "http://172.16.4.2/",
        "http://192.168.1.1/",
        "http://169.254.169.254/latest/meta-data/",
        "http://100.64.0.1/",
        "http://0.0.0.0/",
        "http://2130706433/",
        "http://[::1]/",
        "http://[fd00::1]/",
        "http://[fe80::1]/",
        "http://[::ffff:127.0.0.1]/",
        "file:///etc/passwd",
        "data:text/html,<p>hi</p>",
        "ftp://files.example/x",
    ] {
        assert!(check_web_url(local).is_err(), "{local}");
    }
}

#[test]
fn only_public_addresses_are_fetched() {
    let (_dir, lib) = library();
    let page = |img: &str| {
        format!(
            "<html><head><title>Cells</title></head><body><article><h1>Cells</h1><p>{}</p>\
             <img src=\"{img}\" alt=\"x\"></article></body></html>",
            "Cells are the smallest units of life and they hold DNA in a nucleus. ".repeat(6)
        )
    };
    let local = Saved::new(&[("http://192.168.1.1/", b"<p>router</p>", "text/html")]);
    assert!(
        lib.save_web_note("http://192.168.1.1/", "", true, &local)
            .is_err()
    );
    assert!(
        local.asked.lock().unwrap().is_empty(),
        "a local page was asked for"
    );

    let html = page("http://10.0.0.7/cgi-bin/x.png");
    let web = Saved::new(&[
        ("https://cells.example/a", html.as_bytes(), "text/html"),
        ("http://10.0.0.7/cgi-bin/x.png", PNG, "image/png"),
    ]);
    let note = lib
        .save_web_note("https://cells.example/a", "", true, &web)
        .unwrap();
    assert_eq!((note.pictures, note.missing_pictures), (0, 1));
    assert_eq!(
        *web.asked.lock().unwrap(),
        vec!["https://cells.example/a".to_owned()]
    );

    // A note whose source was changed to a local address (it synced, or was imported).
    let item = lib.create_note("", "Router").unwrap();
    lib.edit_text(&item.path, |_| {
        Some("---\nsource: \"http://169.254.169.254/\"\n---\n# Router\n".into())
    })
    .unwrap();
    let meta = Saved::new(&[("http://169.254.169.254/", b"<p>secret</p>", "text/html")]);
    assert!(lib.refresh_web_note(&item.path, true, &meta).is_err());
    assert!(
        meta.asked.lock().unwrap().is_empty(),
        "the metadata address was asked for"
    );
}

/// A page can't fill the disk with pictures: at most MAX_PICTURES are saved.
#[test]
fn a_page_saves_a_bounded_number_of_pictures() {
    let (_dir, lib) = library();
    let n = 75;
    let imgs: String = (0..n)
        .map(|i| format!("<img src=\"https://cdn.example/p{i}.png\" alt=\"p{i}\">"))
        .collect();
    let html = format!(
        "<html><head><title>Many</title></head><body><article><h1>Many</h1><p>{}</p>{imgs}</article></body></html>",
        "Cells are the smallest units of life and they hold DNA in a nucleus. ".repeat(6)
    );
    let urls: Vec<String> = (0..n)
        .map(|i| format!("https://cdn.example/p{i}.png"))
        .collect();
    let bodies: Vec<Vec<u8>> = (0..n)
        .map(|i| format!("\u{89}PNG picture {i}").into_bytes())
        .collect();
    let mut pages: Vec<(&str, &[u8], &str)> =
        vec![("https://many.example/", html.as_bytes(), "text/html")];
    for (u, b) in urls.iter().zip(&bodies) {
        pages.push((u.as_str(), b.as_slice(), "image/png"));
    }
    let web = Saved::new(&pages);
    let note = lib
        .save_web_note("https://many.example/", "", true, &web)
        .unwrap();
    // MAX_PICTURES (60), written out so this test also runs against code without it.
    assert_eq!(note.pictures, 60);
    assert_eq!(note.missing_pictures as usize, n - 60);
    assert!(web.asked.lock().unwrap().len() <= 61);
}

/// "Update the note" (DOC-16): only the rewritten paragraph changes, the
/// highlight and the person's own line stay, and it is one undo step.
#[test]
fn update_the_note_merges_only_the_changed_paragraphs() {
    let (_dir, lib) = library();
    let page = |middle: &str| {
        format!(
            "<html><head><title>Cells</title></head><body><article><h1>Cells</h1>\
             <p>The nucleus holds the DNA of the cell and controls what the cell does every day.</p>\
             <p>{middle}</p>\
             <p>Ribosomes build proteins from amino acids that float in the cytoplasm of every cell.</p>\
             </article></body></html>"
        )
    };
    let old = page("Mitochondria make the energy that the cell needs to grow and divide.");
    let web = Saved::new(&[("https://cells.example/m", old.as_bytes(), "text/html")]);
    let saved = lib
        .save_web_note("https://cells.example/m", "", false, &web)
        .unwrap();

    let note = lib.open_note(&saved.path).unwrap();
    let marked = note
        .text()
        .replace("The nucleus holds", "The ==nucleus== holds")
        .replace("every cell.", "every cell.\n\nMy own line about ribosomes.");
    note.set_text(&marked);
    let before = note.text();

    let new = page("Mitochondria make most of the energy that the cell needs to grow and divide.");
    let web = Saved::new(&[("https://cells.example/m", new.as_bytes(), "text/html")]);
    let r = lib.merge_web_note(&saved.path, false, &web).unwrap();
    assert_eq!(
        (r.changed, r.added, r.kept, r.removed),
        (1, 0, 1, 0),
        "{}",
        r.text
    );
    assert_eq!(r.paragraphs_differ(), 1);
    assert!(r.text.contains("The ==nucleus== holds"));
    assert!(r.text.contains("make most of the energy"));
    assert!(r.text.contains("My own line about ribosomes."));
    // Nothing changed until the app puts the text in.
    assert_eq!(note.text(), before);

    note.set_text_in_parts(&r.text);
    assert_eq!(note.text(), r.text);
    assert!(note.undo());
    assert_eq!(note.text(), before, "not one undo step");
}

/// A paragraph the page dropped goes on update, because the stored fetch
/// shows it came from the page; a marked one stays.
#[test]
fn update_the_note_drops_unmarked_paragraphs_the_page_removed() {
    let (_dir, lib) = library();
    // Long enough that the page alone has a readable part (MIN_TEXT).
    let p1 = "The nucleus holds the DNA of the cell and controls what the cell does every day, from growth to division.";
    let p2 = "Mitochondria make the energy that the cell needs to grow and divide, and they keep their own small DNA.";
    let p3 = "Ribosomes build proteins from amino acids that float in the cytoplasm of every cell in the body.";
    let p4 = "The membrane around the cell decides what goes in and what comes out, and it keeps the inside stable.";
    let page = |ps: &[&str]| {
        let body: String = ps.iter().map(|p| format!("<p>{p}</p>")).collect();
        format!(
            "<html><head><title>Cells</title></head><body><article><h1>Cells</h1>{body}</article></body></html>"
        )
    };
    let old = page(&[p1, p2, p3, p4]);
    let web = Saved::new(&[("https://cells.example/d", old.as_bytes(), "text/html")]);
    let saved = lib
        .save_web_note("https://cells.example/d", "", false, &web)
        .unwrap();
    let note = lib.open_note(&saved.path).unwrap();
    // p3 gets a highlight; p2 stays unmarked.
    note.set_text(
        &note
            .text()
            .replace("Ribosomes build", "Ribosomes ==build=="),
    );

    // The page drops p2 and p3.
    let new = page(&[p1, p4]);
    let web = Saved::new(&[("https://cells.example/d", new.as_bytes(), "text/html")]);
    let r = lib.merge_web_note(&saved.path, false, &web).unwrap();
    assert_eq!((r.removed, r.kept), (1, 1), "{}", r.text);
    assert!(!r.text.contains("Mitochondria"));
    assert!(r.text.contains("Ribosomes ==build=="));
    assert!(r.text.contains("The membrane around the cell"));
}

/// The fetched paragraphs stay while a web note is in the trash (Restore
/// keeps them) and go when it is deleted for good.
#[test]
fn the_fetched_paragraphs_go_only_when_the_note_is_deleted_for_good() {
    let (_dir, lib) = library();
    // Long enough that the page has a readable part (MIN_TEXT).
    let html = "<html><head><title>Cells</title></head><body><article><h1>Cells</h1>\
        <p>The nucleus holds the DNA of the cell and controls what the cell does every day, from growth to division.</p>\
        <p>Mitochondria make the energy that the cell needs to grow and divide, and they keep their own small DNA.</p>\
        </article></body></html>";
    let web = Saved::new(&[("https://cells.example/t", html.as_bytes(), "text/html")]);
    let saved = lib
        .save_web_note("https://cells.example/t", "", false, &web)
        .unwrap();
    let id = lib.item_id(&saved.path).unwrap();
    let key = format!("{}{id}", super::webnote::FETCH_KEY_PREFIX);
    assert!(lib.setting(&key).unwrap().is_some());

    let entry = lib.trash_item(&saved.path).unwrap();
    assert!(lib.setting(&key).unwrap().is_some(), "gone on trash");
    let back = lib.restore_trash(&entry.id).unwrap();
    assert!(lib.setting(&key).unwrap().is_some(), "gone on restore");

    let entry = lib.trash_item(&back.path).unwrap();
    lib.delete_trash(&entry.id).unwrap();
    assert!(
        lib.setting(&key).unwrap().is_none(),
        "kept after delete forever"
    );

    // Emptying the trash too.
    let saved = lib
        .save_web_note("https://cells.example/t", "", false, &web)
        .unwrap();
    let key = format!(
        "{}{}",
        super::webnote::FETCH_KEY_PREFIX,
        lib.item_id(&saved.path).unwrap()
    );
    lib.trash_item(&saved.path).unwrap();
    lib.empty_trash().unwrap();
    assert!(
        lib.setting(&key).unwrap().is_none(),
        "kept after emptying the trash"
    );
}
