// SPDX-License-Identifier: GPL-3.0-or-later

//! M9: folder colors and symbols, notebook covers and pinned items, on one
//! device and between two devices sharing a library through a cloud folder.

use std::fs;
use std::path::Path;
use std::sync::Arc;

use inkstead_core::ids::DeviceId;
use inkstead_core::{ItemKind, Library, OpenOptions, SortOrder, builtin_covers};

fn names(items: &[inkstead_core::LibraryItem]) -> Vec<&str> {
    items.iter().map(|i| i.name.as_str()).collect()
}

fn open(dir: &Path, data: &Path) -> Library {
    Library::open_with(
        dir,
        OpenOptions {
            app_data_dir: Some(data.to_owned()),
            ..Default::default()
        },
    )
    .unwrap()
}

#[test]
fn folder_colors_and_symbols() {
    let (dir, data) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let lib = open(dir.path(), data.path());
    lib.create_folder("", "Biology").unwrap();
    lib.create_note("", "Plan").unwrap();

    let item = lib.set_folder_color("Biology", Some("green")).unwrap();
    assert_eq!(item.color.as_deref(), Some("green"));
    let item = lib.set_folder_symbol("Biology", Some("science")).unwrap();
    assert_eq!(item.symbol.as_deref(), Some("science"));
    assert_eq!(item.color.as_deref(), Some("green"));

    // Only palette names and known symbols, and only on folders.
    assert!(lib.set_folder_color("Biology", Some("#FF0000")).is_err());
    assert!(lib.set_folder_symbol("Biology", Some("rocket")).is_err());
    assert!(lib.set_folder_color("Plan.md", Some("red")).is_err());
    assert!(lib.set_folder_color("", Some("red")).is_err());

    // The color follows a rename and a move.
    lib.create_folder("", "School").unwrap();
    lib.rename_item("Biology", "Bio").unwrap();
    let moved = lib.move_item("Bio", "School").unwrap();
    assert_eq!(moved.path, "School/Bio");
    assert_eq!(moved.color.as_deref(), Some("green"));
    let listed = lib.list_folder("School", SortOrder::default()).unwrap();
    assert_eq!(listed[0].symbol.as_deref(), Some("science"));

    // Removing it.
    let item = lib.set_folder_color("School/Bio", None).unwrap();
    assert_eq!(item.color, None);
    assert_eq!(item.symbol.as_deref(), Some("science"));

    // Kept when the library opens again, and nothing new on disk.
    drop(lib);
    let lib = open(dir.path(), data.path());
    assert_eq!(
        lib.item("School/Bio").unwrap().symbol.as_deref(),
        Some("science")
    );
    let mut on_disk: Vec<String> = fs::read_dir(dir.path().join("School/Bio"))
        .unwrap()
        .map(|e| e.unwrap().file_name().to_string_lossy().into_owned())
        .collect();
    on_disk.sort();
    assert!(on_disk.is_empty(), "{on_disk:?}");
}

#[test]
fn pinned_items_come_first() {
    let (dir, data) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let lib = open(dir.path(), data.path());
    lib.create_folder("", "Archive").unwrap();
    lib.create_folder("", "Courses").unwrap();
    lib.create_note("", "Alpha").unwrap();
    lib.create_note("", "Zulu").unwrap();
    lib.create_notebook_in("Courses", "Lab").unwrap();

    assert!(!lib.item("Zulu.md").unwrap().pinned);
    assert!(lib.set_pinned("Zulu.md", true).unwrap().pinned);
    lib.set_pinned("Courses", true).unwrap();
    lib.set_pinned("Courses/Lab.ink", true).unwrap();
    // Pinning again keeps the place.
    lib.set_pinned("Zulu.md", true).unwrap();
    assert!(lib.set_pinned("", true).is_err());

    let root = lib.list_folder("", SortOrder::default()).unwrap();
    assert_eq!(names(&root), ["Courses", "Zulu", "Archive", "Alpha"]);

    let pins = lib.pinned_items().unwrap();
    assert_eq!(names(&pins), ["Zulu", "Courses", "Lab"]);
    assert_eq!(pins[2].kind, ItemKind::Notebook);

    // A trashed pin leaves the home screen and comes back with the item.
    let trashed = lib.trash_item("Zulu.md").unwrap();
    assert_eq!(names(&lib.pinned_items().unwrap()), ["Courses", "Lab"]);
    lib.restore_trash(&trashed.id).unwrap();
    assert_eq!(
        names(&lib.pinned_items().unwrap()),
        ["Zulu", "Courses", "Lab"]
    );

    // A pin follows a rename.
    lib.rename_item("Courses/Lab.ink", "Chemistry lab").unwrap();
    assert_eq!(
        names(&lib.pinned_items().unwrap()),
        ["Zulu", "Courses", "Chemistry lab"]
    );

    lib.set_pinned("Courses", false).unwrap();
    let root = lib.list_folder("", SortOrder::default()).unwrap();
    assert_eq!(names(&root), ["Zulu", "Archive", "Courses", "Alpha"]);
}

#[test]
fn notebook_covers() {
    let (dir, data) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let lib = open(dir.path(), data.path());
    let book = lib.create_notebook_in("", "Biology").unwrap();
    lib.create_folder("", "Folder").unwrap();
    let book_json = fs::read(dir.path().join("Biology.ink/book.json")).unwrap();

    // The default cover: the apps draw the plain color.
    assert_eq!(book.cover, None);
    assert_eq!(lib.notebook_cover(&book.path, 300), None);

    let item = lib
        .set_notebook_cover(&book.path, Some("builtin:teal-waves"))
        .unwrap();
    assert_eq!(item.cover.as_deref(), Some("builtin:teal-waves"));
    let png = lib.notebook_cover(&book.path, 300).unwrap();
    assert!(png.starts_with(b"\x89PNG"));
    assert_eq!(png, inkstead_core::builtin_cover_png("teal-waves", 300));

    // The first page.
    lib.set_notebook_cover(&book.path, Some("page")).unwrap();
    let page = lib.notebook_cover(&book.path, 200).unwrap();
    assert!(page.starts_with(b"\x89PNG"));
    assert_eq!(u32::from_be_bytes(page[16..20].try_into().unwrap()), 200);

    // A picture, stored once as an asset of the notebook.
    let picture: Vec<u8> = [b"\x89PNG\r\n\x1a\n".as_slice(), &[7u8; 64]].concat();
    let item = lib
        .set_notebook_cover_image(&book.path, &picture, "")
        .unwrap();
    let src = item.cover.unwrap();
    let asset = src.strip_prefix("image:").unwrap();
    assert!(
        asset.starts_with("assets/") && asset.ends_with(".png"),
        "{asset}"
    );
    assert_eq!(
        fs::read(dir.path().join("Biology.ink").join(asset)).unwrap(),
        picture
    );
    assert_eq!(lib.notebook_cover(&book.path, 300).unwrap(), picture);
    assert!(
        lib.set_notebook_cover_image(&book.path, b"GIF89a....", "gif")
            .is_err()
    );

    // Bad values and other kinds are refused.
    assert!(
        lib.set_notebook_cover(&book.path, Some("builtin:nope"))
            .is_err()
    );
    assert!(lib.set_notebook_cover(&book.path, Some(&src)).is_err());
    assert!(lib.set_notebook_cover("Folder", Some("page")).is_err());

    // Back to the default. The notebook's own files were never rewritten.
    let item = lib.set_notebook_cover(&book.path, None).unwrap();
    assert_eq!(item.cover, None);
    assert_eq!(
        fs::read(dir.path().join("Biology.ink/book.json")).unwrap(),
        book_json
    );
    assert_eq!(builtin_covers().len(), 12);
}

#[test]
fn encrypted_notebooks_keep_the_plain_cover() {
    inkstead_core::set_work_factor_for_test(1);
    let (dir, data) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let lib = open(dir.path(), data.path());
    let book = lib.create_notebook_in("", "Diary").unwrap();
    lib.set_notebook_cover(&book.path, Some("builtin:kraft"))
        .unwrap();
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    lib.encrypt_item(&book.path).unwrap();

    let item = lib.item(&book.path).unwrap();
    assert!(item.encrypted);
    assert_eq!(lib.notebook_cover(&book.path, 300), None);
    assert!(lib.set_notebook_cover(&book.path, Some("page")).is_err());
    assert!(
        lib.set_notebook_cover_image(&book.path, b"\x89PNG\r\n\x1a\n", "png")
            .is_err()
    );
    // Pins and folder colors work on encrypted items.
    assert!(lib.set_pinned(&book.path, true).unwrap().pinned);
    lib.create_folder("", "Private").unwrap();
    lib.encrypt_item("Private").unwrap();
    let folder = lib.set_folder_color("Private", Some("purple")).unwrap();
    assert!(folder.encrypted);
    assert_eq!(folder.color.as_deref(), Some("purple"));
}

// Two devices with their own copy of a cloud folder.

fn open_cloud(root: &Path, data: &Path, device: &str) -> Arc<Library> {
    Library::open_shared(
        root,
        OpenOptions {
            device_id: Some(DeviceId::parse(device).unwrap()),
            app_data_dir: Some(data.to_path_buf()),
            cloud_folder: true,
            settle_ms: Some(0),
        },
    )
    .unwrap()
}

/// Copies every file under `from` to `to`, as a cloud drive would.
fn provider(from: &Path, to: &Path) {
    fn walk(base: &Path, dir: &Path, out: &mut Vec<String>) {
        for e in fs::read_dir(dir).unwrap().flatten() {
            let p = e.path();
            if p.is_dir() {
                walk(base, &p, out);
            } else {
                out.push(p.strip_prefix(base).unwrap().to_string_lossy().into_owned());
            }
        }
    }
    let mut files = Vec::new();
    walk(from, from, &mut files);
    for rel in files {
        if rel.ends_with(".inkstead-tmp") || rel.starts_with(".inkstead/local") {
            continue;
        }
        let target = to.join(&rel);
        fs::create_dir_all(target.parent().unwrap()).unwrap();
        let bytes = fs::read(from.join(&rel)).unwrap();
        if fs::read(&target).ok().as_deref() != Some(bytes.as_slice()) {
            fs::write(&target, bytes).unwrap();
        }
    }
}

const A: &str = "d-01JC0000000000000000000AAA";
const B: &str = "d-01JC0000000000000000000BBB";

#[test]
fn looks_sync_between_two_devices_and_merge() {
    let (fa, fb) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let (da, db) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let a = open_cloud(fa.path(), da.path(), A);
    a.create_folder("", "Biology").unwrap();
    a.create_note("", "Plan").unwrap();
    let book = a.create_notebook_in("", "Lab").unwrap();
    provider(fa.path(), fb.path());
    let b = open_cloud(fb.path(), db.path(), B);
    assert_eq!(b.item("Biology").unwrap().color, None);

    // Different looks of the same folder on each device, at once.
    a.set_folder_color("Biology", Some("teal")).unwrap();
    b.set_folder_symbol("Biology", Some("science")).unwrap();
    a.set_pinned("Plan.md", true).unwrap();
    b.set_pinned("Biology", true).unwrap();
    let picture: Vec<u8> = [b"\xFF\xD8\xFF".as_slice(), &[3u8; 200]].concat();
    b.set_notebook_cover_image(&book.path, &picture, "jpg")
        .unwrap();

    provider(fa.path(), fb.path());
    provider(fb.path(), fa.path());
    a.rescan().unwrap();
    b.rescan().unwrap();

    for lib in [&a, &b] {
        let folder = lib.item("Biology").unwrap();
        assert_eq!(folder.color.as_deref(), Some("teal"));
        assert_eq!(folder.symbol.as_deref(), Some("science"));
        assert!(folder.pinned);
        let pins = lib.pinned_items().unwrap();
        assert_eq!(pins.len(), 2, "{:?}", names(&pins));
        assert_eq!(lib.notebook_cover(&book.path, 300).unwrap(), picture);
    }
    // Both devices list the pins in the same order.
    assert_eq!(
        names(&a.pinned_items().unwrap()),
        names(&b.pinned_items().unwrap())
    );

    // A color set on one device and removed on the other: the later change wins.
    b.set_folder_color("Biology", Some("red")).unwrap();
    provider(fb.path(), fa.path());
    a.rescan().unwrap();
    assert_eq!(a.item("Biology").unwrap().color.as_deref(), Some("red"));
    a.set_folder_color("Biology", None).unwrap();
    a.set_pinned("Plan.md", false).unwrap();
    provider(fa.path(), fb.path());
    b.rescan().unwrap();
    assert_eq!(b.item("Biology").unwrap().color, None);
    assert_eq!(names(&b.pinned_items().unwrap()), ["Biology"]);
}
