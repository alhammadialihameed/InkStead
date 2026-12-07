// SPDX-License-Identifier: GPL-3.0-or-later

use std::fs;
use std::path::Path;

use inkstead_core::{
    Color, DeviceId, InkPoint, ItemKind, Library, NewStroke, NotebookId, NotebookKind, OpenOptions,
    Orientation, PaperSize, StrokeStyle, Tool,
};

fn device(name: &str) -> OpenOptions {
    OpenOptions {
        device_id: Some(DeviceId::parse(name).unwrap()),
        app_data_dir: None,
        ..Default::default()
    }
}

fn copy_dir(from: &Path, to: &Path) {
    fs::create_dir_all(to).unwrap();
    for entry in fs::read_dir(from).unwrap() {
        let entry = entry.unwrap();
        let target = to.join(entry.file_name());
        if entry.file_type().unwrap().is_dir() {
            copy_dir(&entry.path(), &target);
        } else {
            fs::copy(entry.path(), target).unwrap();
        }
    }
}

/// Simulates a folder sync of the CRDT logs: each device's log folder is
/// copied to the other library copy.
fn sync_logs(a: &Path, b: &Path) {
    let crdt = |root: &Path| root.join(".inkstead").join("crdt");
    for (from, to) in [(a, b), (b, a)] {
        for entry in fs::read_dir(crdt(from)).unwrap() {
            let entry = entry.unwrap();
            copy_dir(&entry.path(), &crdt(to).join(entry.file_name()));
        }
    }
}

fn stroke(x: f64, color: &str) -> NewStroke {
    NewStroke {
        layer: None,
        style: StrokeStyle::new(Tool::Ballpoint, Color::parse(color).unwrap(), 1.5),
        points: (0..20)
            .map(|i| {
                InkPoint::new(x + f64::from(i) * 0.75, 100.0 + f64::from(i) * 0.5, i * 8)
                    .with_pressure(0.3 + f64::from(i) / 100.0)
                    .with_altitude(55.0)
                    .with_azimuth(120.0)
            })
            .collect(),
    }
}

fn notebook_id(summary: &inkstead_core::NotebookSummary) -> NotebookId {
    NotebookId::parse(&summary.id).unwrap()
}

#[test]
fn a_library_id_that_is_not_a_plain_name_is_refused() {
    let dir = tempfile::tempdir().unwrap();
    let data = dir.path().join("app-data");
    for id in [
        "../escaped",
        "../../escaped",
        "/tmp/x",
        "a/b",
        "..",
        "",
        "x\\y",
    ] {
        let root = dir.path().join("Shared");
        fs::create_dir_all(root.join(".inkstead")).unwrap();
        fs::write(
            root.join(".inkstead/library.json"),
            serde_json::json!({"id": id, "name": "Shared", "format": 1, "created": "2026-01-01T00:00:00Z"})
                .to_string(),
        )
        .unwrap();
        let opened = Library::open_with(
            &root,
            OpenOptions {
                device_id: None,
                app_data_dir: Some(data.clone()),
                ..Default::default()
            },
        );
        assert!(opened.is_err(), "{id:?} was taken");
        // Nothing was made outside the app data's libraries folder.
        assert!(!dir.path().join("escaped").exists(), "{id:?}");
        assert!(!data.join("escaped").exists(), "{id:?}");
        fs::remove_dir_all(&root).unwrap();
    }
}

/// A second folder whose library has the id of one already on this device (a copy of the
/// folder, or a shared `library.json` naming another library's id) is refused while the first is
/// there: the two would share one cache, keys and sync settings. A library that moved takes its
/// data with it.
#[test]
fn a_library_id_in_use_by_another_folder_is_refused() {
    let dir = tempfile::tempdir().unwrap();
    let data = dir.path().join("app");
    let with_data = || OpenOptions {
        device_id: None,
        app_data_dir: Some(data.clone()),
        ..Default::default()
    };
    let first = dir.path().join("Notes");
    let lib = Library::open_with(&first, with_data()).unwrap();
    let id = lib.id().to_owned();
    drop(lib);
    // A copy of its library.json in another folder.
    let second = dir.path().join("Copy");
    fs::create_dir_all(second.join(".inkstead")).unwrap();
    fs::copy(
        first.join(".inkstead/library.json"),
        second.join(".inkstead/library.json"),
    )
    .unwrap();
    let refused = Library::open_with(&second, with_data());
    assert!(
        refused.is_err(),
        "the second folder took the first one's id"
    );
    // The first opens as before.
    assert_eq!(Library::open_with(&first, with_data()).unwrap().id(), id);
    // Moved: the first folder is gone, and the library opens where it is now.
    fs::remove_dir_all(&first).unwrap();
    assert_eq!(Library::open_with(&second, with_data()).unwrap().id(), id);
}

#[test]
fn open_creates_library_files_and_keeps_its_id() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path().join("My notes");
    let lib = Library::open(&root).unwrap();
    assert_eq!(lib.name(), "My notes");
    assert!(root.join(".inkstead/library.json").is_file());
    assert!(root.join(".inkstead/local/device.json").is_file());
    let id = lib.id().to_owned();
    let device = lib.device_id().clone();
    drop(lib);

    let again = Library::open(&root).unwrap();
    assert_eq!(again.id(), id);
    assert_eq!(again.device_id(), &device);
    assert!(again.list_notebooks().unwrap().is_empty());
}

#[test]
fn create_and_list_notebooks_and_notes() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let bio = lib.create_notebook("Biology").unwrap();
    let bio2 = lib.create_notebook("biology").unwrap();
    let note = lib.create_note("", "Lesson 1: cells").unwrap();
    assert_eq!(bio.kind, NotebookKind::Ink);
    assert_eq!(bio.title, "Biology");
    assert_eq!(bio.path, "Biology.ink");
    assert_eq!(bio2.path, "biology (2).ink");
    assert!(bio.id.starts_with("b-"));
    assert_eq!(note.kind, ItemKind::Note);
    assert_eq!(note.name, "Lesson 1\u{A789} cells");
    assert_eq!(note.path, "Lesson 1\u{A789} cells.md");
    assert_eq!(
        fs::read_to_string(dir.path().join(&note.path)).unwrap(),
        "# Lesson 1: cells\n"
    );

    // Companions, hidden entries and broken notebooks are not listed.
    fs::create_dir_all(dir.path().join("Courses/Chapter3.pdf.ink")).unwrap();
    fs::write(dir.path().join("Courses/Chapter3.pdf.md"), "x").unwrap();
    fs::write(dir.path().join("Courses/Plant cells.md"), "x").unwrap();
    fs::create_dir_all(dir.path().join(".obsidian")).unwrap();
    fs::write(dir.path().join(".obsidian/hidden.md"), "x").unwrap();
    fs::create_dir_all(dir.path().join("Broken.ink")).unwrap();
    fs::write(dir.path().join("Broken.ink/book.json"), "{").unwrap();

    let list = lib.list_notebooks().unwrap();
    let mut paths: Vec<_> = list.iter().map(|s| s.path.as_str()).collect();
    paths.sort();
    assert_eq!(
        paths,
        [
            "Biology.ink",
            "Courses/Plant cells.md",
            "Lesson 1\u{A789} cells.md",
            "biology (2).ink"
        ]
    );
    assert!(
        list.windows(2)
            .all(|w| w[0].modified_ms >= w[1].modified_ms)
    );

    let book = lib.open_notebook(&notebook_id(&bio)).unwrap();
    assert_eq!(book.title(), "Biology");
    assert_eq!(book.layers().len(), 1);
    let pages = book.pages();
    assert_eq!(pages.len(), 1);
    assert!(
        dir.path()
            .join("Biology.ink")
            .join(format!("{}.inkj", pages[0].id))
            .is_file()
    );
}

#[test]
fn add_stroke_save_and_reload() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let id = notebook_id(&lib.create_notebook("Physics").unwrap());
    let book = lib.open_notebook(&id).unwrap();
    let second = book
        .add_page(PaperSize::A5, Orientation::Landscape)
        .unwrap();
    book.save().unwrap();

    let page = book.open_page(&book.pages()[0].id).unwrap();
    let first = page.add_stroke(stroke(10.0, "#1A1A1A")).unwrap();
    let other = page.add_stroke(stroke(50.0, "#D62828")).unwrap();
    assert!(page.has_unsaved_changes());
    page.save().unwrap();
    assert!(!page.has_unsaved_changes());
    let expected = page.strokes();
    assert_eq!(expected.len(), 2);
    assert_eq!(expected[0].id, first);
    assert_eq!(expected[1].id, other);
    assert!(expected[0].z < expected[1].z);
    assert_eq!(expected[0].author, lib.device_id().as_str());
    let inkj = fs::read_to_string(page.path()).unwrap();
    assert!(inkj.contains(first.as_str()));
    drop((page, book, lib));

    let lib = Library::open(dir.path()).unwrap();
    let book = lib.open_notebook(&id).unwrap();
    let pages = book.pages();
    assert_eq!(pages.len(), 2);
    assert_eq!(pages[1].id, second);
    assert_eq!(pages[1].size, "A5");
    assert_eq!(pages[1].orientation, Orientation::Landscape);
    let page = book.open_page(&pages[0].id).unwrap();
    assert_eq!(page.strokes(), expected);
    assert_eq!(page.width(), Some(595.28));
    let landscape = book.open_page(&second).unwrap();
    assert_eq!(landscape.width(), Some(595.28));
    assert_eq!(landscape.height(), Some(419.53));

    // Saving without changes leaves the file as it is.
    let before = fs::read(page.path()).unwrap();
    page.save().unwrap();
    assert_eq!(fs::read(page.path()).unwrap(), before);

    // Erase, recolor, move.
    assert!(page.remove_stroke(&first));
    assert!(!page.remove_stroke(&first));
    let mut style = expected[1].style.clone();
    style.color = Color::parse("#2A6F4E").unwrap();
    assert!(page.set_stroke_style(&other, &style));
    assert!(page.set_stroke_transform(&other, Some([1.0, 0.0, 0.0, 1.0, 5.0, -2.5])));
    page.save().unwrap();
    drop((page, book, lib));

    let lib = Library::open(dir.path()).unwrap();
    let book = lib.open_notebook(&id).unwrap();
    let page = book.open_page(&book.pages()[0].id).unwrap();
    let strokes = page.strokes();
    assert_eq!(strokes.len(), 1);
    assert_eq!(strokes[0].style.color.as_str(), "#2A6F4EFF");
    assert_eq!(strokes[0].transform, Some([1.0, 0.0, 0.0, 1.0, 5.0, -2.5]));
    assert_eq!(strokes[0].bbox().unwrap()[0], 55.0);
}

#[test]
fn files_are_imported_when_the_crdt_log_is_missing() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let id = notebook_id(&lib.create_notebook("Copied").unwrap());
    let book = lib.open_notebook(&id).unwrap();
    let page = book.open_page(&book.pages()[0].id).unwrap();
    page.add_stroke(stroke(10.0, "#000000")).unwrap();
    page.save().unwrap();
    let expected = page.strokes();
    let inkj = fs::read(page.path()).unwrap();
    let book_json = fs::read(dir.path().join("Copied.ink/book.json")).unwrap();
    drop((page, book, lib));

    // A copy of the library without its .inkstead folder.
    let copy = tempfile::tempdir().unwrap();
    copy_dir(
        &dir.path().join("Copied.ink"),
        &copy.path().join("Copied.ink"),
    );
    let lib = Library::open(copy.path()).unwrap();
    let book = lib.open_notebook(&id).unwrap();
    let page = book.open_page(&book.pages()[0].id).unwrap();
    assert_eq!(page.strokes(), expected);
    assert!(page.has_unsaved_changes());
    page.save().unwrap();
    book.save().unwrap();
    assert_eq!(fs::read(page.path()).unwrap(), inkj);
    assert_eq!(
        fs::read(copy.path().join("Copied.ink/book.json")).unwrap(),
        book_json
    );
}

#[test]
fn unknown_fields_survive_the_crdt() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let id = notebook_id(&lib.create_notebook("Future").unwrap());
    let book = lib.open_notebook(&id).unwrap();
    let page_id = book.pages()[0].id.clone();
    drop((book, lib));

    // A newer app wrote fields this version does not know.
    let path = dir
        .path()
        .join("Future.ink")
        .join(format!("{page_id}.inkj"));
    let text = fs::read_to_string(&path).unwrap();
    let mut value: serde_json::Value = serde_json::from_str(&text).unwrap();
    value["background"] = serde_json::json!({ "kind": "dots", "spacing": 12 });
    value["strokes"] = serde_json::json!([{
        "id": "s-future", "layer": "l-main", "z": "a0", "tool": "calligraphy",
        "brush": { "formula": 3, "nib": 45 }, "color": "#112233FF", "width": 2,
        "layout": ["x", "y", "t"], "pts": [100, 100, 0, 5, 5, 4],
        "shape": { "kind": "line" }
    }]);
    fs::write(&path, serde_json::to_string(&value).unwrap()).unwrap();
    fs::remove_dir_all(dir.path().join(".inkstead/crdt")).unwrap();

    let lib = Library::open(dir.path()).unwrap();
    let book = lib.open_notebook(&id).unwrap();
    let page = book.open_page(&page_id).unwrap();
    page.save().unwrap();
    drop((page, book, lib));

    // Reopen from the CRDT only and write the file again.
    fs::remove_file(&path).unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let book = lib.open_notebook(&id).unwrap();
    let page = book.open_page(&page_id).unwrap();
    page.save().unwrap();
    let written: serde_json::Value =
        serde_json::from_str(&fs::read_to_string(&path).unwrap()).unwrap();
    assert_eq!(written["background"]["spacing"], 12);
    let s = &written["strokes"][0];
    assert_eq!(s["tool"], "calligraphy");
    assert_eq!(s["brush"]["nib"], 45);
    assert_eq!(s["shape"]["kind"], "line");
    assert_eq!(
        s["layout"],
        serde_json::json!(["x", "y", "p", "alt", "azi", "t"])
    );
    assert_eq!(
        s["pts"],
        serde_json::json!([100, 100, -1, -1, -1, 0, 5, 5, 0, 0, 0, 4])
    );
}

#[test]
fn two_devices_edit_apart_and_merge() {
    let dir_a = tempfile::tempdir().unwrap();
    let dir_b = tempfile::tempdir().unwrap();
    let (root_a, root_b) = (dir_a.path(), dir_b.path());

    // Device A creates a notebook with one stroke; the folder syncs to B.
    let lib = Library::open_with(root_a, device("d-ipad")).unwrap();
    let id = notebook_id(&lib.create_notebook("Shared").unwrap());
    let book = lib.open_notebook(&id).unwrap();
    let page_id = book.pages()[0].id.clone();
    let page = book.open_page(&page_id).unwrap();
    let base = page.add_stroke(stroke(10.0, "#000000")).unwrap();
    page.save().unwrap();
    drop((page, book, lib));
    copy_dir(root_a, root_b);

    let lib_a = Library::open_with(root_a, device("d-ipad")).unwrap();
    let lib_b = Library::open_with(root_b, device("d-tab")).unwrap();
    let book_a = lib_a.open_notebook(&id).unwrap();
    let book_b = lib_b.open_notebook(&id).unwrap();
    let page_a = book_a.open_page(&page_id).unwrap();
    let page_b = book_b.open_page(&page_id).unwrap();

    // Offline on both devices: each writes a stroke and adds a page; A
    // recolors the shared stroke while B moves it.
    let from_a = page_a.add_stroke(stroke(100.0, "#D62828")).unwrap();
    let from_b = page_b.add_stroke(stroke(200.0, "#2A6F4E")).unwrap();
    let mut recolored = page_a.stroke(&base).unwrap().style;
    recolored.color = Color::parse("#3355FF").unwrap();
    page_a.set_stroke_style(&base, &recolored);
    page_b.set_stroke_transform(&base, Some([1.0, 0.0, 0.0, 1.0, 20.0, 0.0]));
    let page_a2 = book_a
        .add_page(PaperSize::A4, Orientation::Portrait)
        .unwrap();
    let page_b2 = book_b
        .add_page(PaperSize::Letter, Orientation::Portrait)
        .unwrap();
    book_b.set_title("Shared notes");
    for result in [page_a.save(), page_b.save(), book_a.save(), book_b.save()] {
        result.unwrap();
    }
    drop((page_a, page_b, book_a, book_b, lib_a, lib_b));

    // Logs sync in both directions; both devices reopen.
    sync_logs(root_a, root_b);
    let mut files = Vec::new();
    for (root, name) in [(root_a, "d-ipad"), (root_b, "d-tab")] {
        let lib = Library::open_with(root, device(name)).unwrap();
        let book = lib.open_notebook(&id).unwrap();
        assert_eq!(book.title(), "Shared notes");
        let pages: Vec<_> = book.pages().into_iter().map(|p| p.id).collect();
        assert_eq!(pages.len(), 3);
        assert_eq!(pages[0], page_id);
        assert!(pages.contains(&page_a2) && pages.contains(&page_b2));
        book.save().unwrap();

        let page = book.open_page(&page_id).unwrap();
        let strokes = page.strokes();
        let ids: Vec<_> = strokes.iter().map(|s| s.id.clone()).collect();
        assert_eq!(ids.len(), 3);
        assert!(ids.contains(&base) && ids.contains(&from_a) && ids.contains(&from_b));
        let shared = page.stroke(&base).unwrap();
        assert_eq!(shared.style.color.as_str(), "#3355FFFF");
        assert_eq!(shared.transform, Some([1.0, 0.0, 0.0, 1.0, 20.0, 0.0]));
        page.save().unwrap();
        // The other device's new page has its file only on that device;
        // opening it here builds it from the merged log.
        for p in [&page_a2, &page_b2] {
            book.open_page(p).unwrap().save().unwrap();
        }
        files.push((
            fs::read(root.join("Shared.ink/book.json")).unwrap(),
            fs::read(page.path()).unwrap(),
            strokes,
        ));
    }
    // Both devices end with byte-identical files.
    assert_eq!(files[0], files[1]);
}

#[test]
fn page_documents_merge_through_updates() {
    let dir_a = tempfile::tempdir().unwrap();
    let lib = Library::open_with(dir_a.path(), device("d-a")).unwrap();
    let id = notebook_id(&lib.create_notebook("Live").unwrap());
    let book = lib.open_notebook(&id).unwrap();
    let page_id = book.pages()[0].id.clone();
    let a = book.open_page(&page_id).unwrap();
    let b = book.open_page(&page_id).unwrap();

    let sa = a.add_stroke(stroke(1.0, "#000000")).unwrap();
    let sb = b.add_stroke(stroke(2.0, "#000000")).unwrap();
    // Both devices picked the same order key; the id breaks the tie the same
    // way on both.
    assert_eq!(a.stroke(&sa).unwrap().z, b.stroke(&sb).unwrap().z);

    let to_b = a.encode_since(&b.state_vector()).unwrap();
    let to_a = b.encode_since(&a.state_vector()).unwrap();
    a.apply_update(&to_a).unwrap();
    b.apply_update(&to_b).unwrap();
    assert_eq!(a.strokes(), b.strokes());
    assert_eq!(a.strokes().len(), 2);
    assert_eq!(a.to_inkj().to_json(), b.to_inkj().to_json());

    // Applying the same update again changes nothing.
    b.apply_update(&to_b).unwrap();
    assert_eq!(b.strokes().len(), 2);
    assert!(a.apply_update(b"not an update").is_err());
}

#[test]
fn notes_save_reload_and_merge() {
    let dir_a = tempfile::tempdir().unwrap();
    let dir_b = tempfile::tempdir().unwrap();
    let lib = Library::open_with(dir_a.path(), device("d-a")).unwrap();
    let id = lib.create_note("", "Plan").unwrap().path;
    let note = lib.open_note(&id).unwrap();
    assert_eq!(note.text(), "# Plan\n");
    note.insert(7, "Buy pens\n").unwrap();
    note.save().unwrap();
    drop((note, lib));
    copy_dir(dir_a.path(), dir_b.path());

    let lib_a = Library::open_with(dir_a.path(), device("d-a")).unwrap();
    let lib_b = Library::open_with(dir_b.path(), device("d-b")).unwrap();
    let a = lib_a.open_note(&id).unwrap();
    let b = lib_b.open_note(&id).unwrap();
    // UTF-16 offsets: "é" and "😀" count as 1 and 2 units.
    a.insert(a.len_utf16(), "Café 😀\n").unwrap();
    b.insert(2, "Weekly ").unwrap();
    b.delete(0, 2).unwrap();
    assert!(a.insert(1000, "x").is_err());
    a.save().unwrap();
    b.save().unwrap();
    drop((a, b, lib_a, lib_b));

    sync_logs(dir_a.path(), dir_b.path());
    for (root, name) in [(dir_a.path(), "d-a"), (dir_b.path(), "d-b")] {
        let lib = Library::open_with(root, device(name)).unwrap();
        let note = lib.open_note(&id).unwrap();
        assert_eq!(note.text(), "Weekly Plan\nBuy pens\nCafé 😀\n");
        assert_eq!(note.len_utf16(), 29);
        note.save().unwrap();
        assert_eq!(fs::read_to_string(note.path()).unwrap(), note.text());
    }
    let lib = Library::open(dir_a.path()).unwrap();
    assert!(lib.open_note("../outside.md").is_err());
    assert!(lib.open_note(".inkstead/x.md").is_err());
    assert!(lib.open_note("missing.md").is_err());
}

#[test]
fn the_welcome_notebook_can_be_added_again_to_an_open_library() {
    let dir = tempfile::tempdir().unwrap();
    let lib = inkstead_core::Library::open(dir.path()).unwrap();
    let sample = include_str!("fixtures/sample-notebook.json");
    let first = lib.add_sample_notebook("", sample).unwrap();
    assert_eq!(first.path, "Welcome to Inkstead.ink");
    let second = lib.add_sample_notebook("", sample).unwrap();
    assert_eq!(second.path, "Welcome to Inkstead (2).ink");
    let (a, b) = (first.notebook_id.unwrap(), second.notebook_id.unwrap());
    assert_ne!(a, b, "each copy gets its own ids");
    let book = lib
        .open_notebook(&inkstead_core::NotebookId::parse(&b).unwrap())
        .unwrap();
    assert_eq!(book.page_ids().len(), 4);
    assert!(lib.add_sample_notebook("", "{}").is_err());
}

#[test]
fn the_page_flow_is_a_notebook_setting_that_syncs() {
    use inkstead_core::pageflow::FlowDirection;
    let dir_a = tempfile::tempdir().unwrap();
    let dir_b = tempfile::tempdir().unwrap();
    let lib_a = Library::open_with(dir_a.path(), device("d-a")).unwrap();
    let id = notebook_id(&lib_a.create_notebook("Book").unwrap());
    let a = lib_a.open_notebook(&id).unwrap();
    a.set_open_in_read(true).unwrap();
    copy_dir(dir_a.path(), dir_b.path());
    let lib_b = Library::open_with(dir_b.path(), device("d-b")).unwrap();
    let b = lib_b.open_notebook(&id).unwrap();

    // Vertical by default; horizontal is `view.layout: "paged"`, next to
    // the other view settings.
    assert_eq!(a.page_flow(), FlowDirection::Vertical);
    a.set_page_flow(FlowDirection::Horizontal).unwrap();
    assert_eq!(a.page_flow(), FlowDirection::Horizontal);
    assert!(a.open_in_read());
    let json = fs::read_to_string(a.dir().join("book.json")).unwrap();
    assert!(json.contains("\"layout\": \"paged\""), "{json}");

    // The other device gets it.
    b.apply_update(&a.encode_since(&b.state_vector()).unwrap())
        .unwrap();
    assert_eq!(b.page_flow(), FlowDirection::Horizontal);

    // Back to vertical leaves the default: no `layout`.
    a.set_page_flow(FlowDirection::Vertical).unwrap();
    assert_eq!(a.page_flow(), FlowDirection::Vertical);
    let json = fs::read_to_string(a.dir().join("book.json")).unwrap();
    assert!(!json.contains("\"layout\""), "{json}");
    assert!(a.open_in_read());
}

#[test]
fn tag_operations_update_notes_and_the_search_index() {
    let dir = tempfile::tempdir().unwrap();
    let cache = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let path = lib.create_note("", "Lesson").unwrap().path;
    let other = lib.create_note("", "Other lesson").unwrap().path;
    let note = lib.open_note(&path).unwrap();
    let other_note = lib.open_note(&other).unwrap();
    note.set_text(concat!(
        "---\r\n# Keep this comment\r\ntags: [school, SCHOOL/Physics, other]\r\n",
        "tag: 'school/chemistry other'\r\ntitle: 'A title'\r\n---\r\n",
        "😀 #school #school/physics #schoolwork\r\n",
        "#campus #campus/physics\r\n",
        "Keep `#school` and ``code ` #school/physics`` #school/math\r\n",
        "> ~~~rust\r\n> #school\r\n> ~~~\r\n",
        "\r\n    #school\r\n",
        "\r\n```\r\n#school/physics\r\n```\r\n",
    ));
    note.save().unwrap();
    other_note.set_text("#school/physics\n");
    other_note.save().unwrap();
    lib.attach_index(cache.path()).unwrap();
    lib.reindex().unwrap();

    let report = lib.rename_tag("#School", "campus").unwrap();
    assert_eq!(report.changed_notes, 2);
    assert_eq!(report.skipped_locked_notes, 0);
    assert!(lib.search("tag:school", 10).unwrap().is_empty());
    assert_eq!(lib.search("tag:campus/physics", 10).unwrap().len(), 2);

    let renamed = note.text();
    assert_eq!(
        inkstead_core::markdown::props::tags(&renamed),
        [
            "campus",
            "campus/Physics",
            "other",
            "campus/chemistry",
            "other"
        ]
    );
    for kept in [
        "# Keep this comment\r\n",
        "title: 'A title'\r\n",
        "#schoolwork\r\n",
        "Keep `#school` and ``code ` #school/physics`` #campus/math\r\n",
        "> ~~~rust\r\n> #school\r\n> ~~~\r\n",
        "    #school\r\n",
        "```\r\n#school/physics\r\n```\r\n",
    ] {
        assert!(renamed.contains(kept), "missing {kept:?} in {renamed:?}");
    }
    assert_eq!(renamed.matches("#campus/physics").count(), 1);
    assert_eq!(note.text(), fs::read_to_string(note.path()).unwrap());

    assert!(lib.remove_tag_from_note(&path, "campus").unwrap());
    assert!(!lib.remove_tag_from_note(&path, "campus").unwrap());
    assert!(note.text().contains("#campus/physics"));
    assert!(lib.remove_tag_from_note(&path, "campus/physics").unwrap());
    assert_eq!(lib.search("tag:campus/physics", 10).unwrap().len(), 1);
    assert_eq!(other_note.text(), "#campus/physics\n");
}

#[test]
fn tag_merge_deduplicates_metadata_and_inline_tags() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let path = lib.create_note("", "Lesson").unwrap().path;
    let note = lib.open_note(&path).unwrap();
    note.set_text(concat!(
        "---\ntags:\n  - physics\n  - 'SCIENCE'\n  - physics/lab\n",
        "tag: '#science/lab science physics'\n---\n\n",
        "😀 #physics #physics/lab\nLater #Science #science/Lab #physics #other\n",
    ));
    note.save().unwrap();
    assert_eq!(
        lib.merge_tags("physics", "science").unwrap().changed_notes,
        1
    );
    assert_eq!(
        lib.merge_tags("physics", "science").unwrap().changed_notes,
        0
    );
    let merged = note.text();
    let keys: Vec<_> = inkstead_core::markdown::props::tags(&merged)
        .into_iter()
        .map(|tag| tag.to_lowercase())
        .collect();
    assert_eq!(keys, ["science", "science/lab"]);
    let inline: Vec<_> = inkstead_core::markdown::links::extract(&merged)
        .tags
        .into_iter()
        .map(|tag| tag.tag.to_lowercase())
        .collect();
    assert_eq!(inline, ["science", "science/lab", "other"]);
    assert!(lib.rename_tag("science", "science/nested").is_err());
    assert!(lib.rename_tag("science", "bad tag").is_err());
    assert!(
        lib.remove_tag_from_note("../outside.md", "science")
            .is_err()
    );
}

#[test]
fn tag_operations_skip_locked_notes_and_keep_unlocked_notes_encrypted() {
    inkstead_core::set_work_factor_for_test(10);
    let dir = tempfile::tempdir().unwrap();
    let cache = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let private = lib.create_note("", "Private").unwrap().path;
    let note = lib.open_note(&private).unwrap();
    note.set_text("---\ntags: [private]\n---\nsensitive text #private\n");
    note.save().unwrap();
    drop(note);
    let public = lib.create_note("", "Public").unwrap().path;
    let note = lib.open_note(&public).unwrap();
    note.set_text("#private\n");
    note.save().unwrap();

    let password = "test password for this fixture";
    lib.set_up_encryption(password, false).unwrap();
    let sealed = lib.encrypt_item(&private).unwrap().path;
    let sealed_file = dir.path().join(&sealed);
    lib.attach_index(cache.path()).unwrap();
    lib.reindex().unwrap();
    lib.lock_encryption().unwrap();
    let before = fs::read(&sealed_file).unwrap();

    let report = lib.rename_tag("private", "renamed").unwrap();
    assert_eq!((report.changed_notes, report.skipped_locked_notes), (1, 1));
    let report = lib.merge_tags("renamed", "joined").unwrap();
    assert_eq!((report.changed_notes, report.skipped_locked_notes), (1, 1));
    assert!(matches!(
        lib.remove_tag_from_note(&sealed, "private"),
        Err(inkstead_core::Error::Locked)
    ));
    assert_eq!(fs::read(&sealed_file).unwrap(), before);
    assert!(!dir.path().join(&private).exists());

    lib.unlock_encryption(password).unwrap();
    let report = lib.rename_tag("private", "renamed").unwrap();
    assert_eq!((report.changed_notes, report.skipped_locked_notes), (1, 0));
    assert!(lib.search("tag:renamed", 10).unwrap().is_empty());
    assert!(lib.search("sensitive", 10).unwrap().is_empty());
    assert!(lib.open_note(&sealed).unwrap().text().contains("#renamed"));
    assert!(lib.remove_tag_from_note(&sealed, "renamed").unwrap());
    assert!(!lib.open_note(&sealed).unwrap().text().contains("renamed"));
    assert!(
        !fs::read(&sealed_file)
            .unwrap()
            .windows(14)
            .any(|s| s == b"sensitive text")
    );
    assert!(!dir.path().join(&private).exists());
}

#[test]
fn saved_searches_survive_reopen_and_sync_independent_changes() {
    use inkstead_core::SavedSearch;

    let a = tempfile::tempdir().unwrap();
    let b = tempfile::tempdir().unwrap();
    let lib = Library::open_with(a.path(), device("d-a")).unwrap();
    assert!(lib.list_saved_searches().unwrap().is_empty());
    assert!(lib.save_search(SavedSearch::default()).is_err());
    assert!(lib.delete_saved_search("not/an/id").is_err());
    let path = lib.create_note("", "Plan").unwrap().path;
    let before = fs::read(a.path().join(&path)).unwrap();
    let shared = lib
        .save_search(SavedSearch {
            name: "Physics".into(),
            query: "\"light reaction\"".into(),
            folder: Some("Courses/Term 1".into()),
            tag: Some("school/physics".into()),
            kind: Some("note".into()),
            ..Default::default()
        })
        .unwrap();
    let to_delete = lib
        .save_search(SavedSearch {
            name: "Delete me".into(),
            ..Default::default()
        })
        .unwrap();
    assert!(!shared.id.is_empty());
    assert_ne!(shared.id, to_delete.id);
    drop(lib);
    copy_dir(a.path(), b.path());

    let lib_a = Library::open_with(a.path(), device("d-a")).unwrap();
    let lib_b = Library::open_with(b.path(), device("d-b")).unwrap();
    assert!(lib_a.list_saved_searches().unwrap().contains(&shared));
    assert!(lib_b.list_saved_searches().unwrap().contains(&to_delete));
    let updated = lib_a
        .save_search(SavedSearch {
            name: "Updated".into(),
            ..shared
        })
        .unwrap();
    lib_b.delete_saved_search(&to_delete.id).unwrap();
    lib_b.delete_saved_search(&to_delete.id).unwrap();
    let independent = lib_b
        .save_search(SavedSearch {
            name: "Added on B".into(),
            ..Default::default()
        })
        .unwrap();
    assert_eq!(fs::read(a.path().join(&path)).unwrap(), before);
    assert_eq!(fs::read(b.path().join(&path)).unwrap(), before);
    drop((lib_a, lib_b));

    sync_logs(a.path(), b.path());
    for (root, id) in [(a.path(), "d-a"), (b.path(), "d-b")] {
        let lib = Library::open_with(root, device(id)).unwrap();
        assert_eq!(
            lib.list_saved_searches().unwrap(),
            [independent.clone(), updated.clone()]
        );
        assert_eq!(fs::read(root.join(&path)).unwrap(), before);
    }
}
