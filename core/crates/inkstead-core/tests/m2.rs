// SPDX-License-Identifier: GPL-3.0-or-later

//! M2: the library tree, trash, Markdown notes, links and the search index.

use std::fs;
use std::path::Path;

use inkstead_core::{
    ItemKind, Library, MdSpanKind, SortField, SortOrder, markdown_spans, note_properties,
};

fn names(items: &[inkstead_core::LibraryItem]) -> Vec<&str> {
    items.iter().map(|i| i.name.as_str()).collect()
}

fn by_name() -> SortOrder {
    SortOrder::default()
}

fn write(root: &Path, rel: &str, text: &str) {
    let path = root.join(rel);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(path, text).unwrap();
}

fn read(root: &Path, rel: &str) -> String {
    fs::read_to_string(root.join(rel)).unwrap()
}

fn no_database_files(root: &Path) {
    for entry in fs::read_dir(root).unwrap() {
        let entry = entry.unwrap();
        let name = entry.file_name().to_string_lossy().into_owned();
        assert!(
            !name.ends_with(".sqlite") && !name.ends_with("-wal") && !name.ends_with("-shm"),
            "database file in the library: {}",
            entry.path().display()
        );
        if entry.file_type().unwrap().is_dir() {
            no_database_files(&entry.path());
        }
    }
}

#[test]
fn folders_listing_and_sorting() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    let lib = Library::open(root).unwrap();
    let courses = lib.create_folder("", "Courses").unwrap();
    assert_eq!(courses.kind, ItemKind::Folder);
    assert_eq!(
        lib.create_folder("", "courses").unwrap().name,
        "courses (2)"
    );
    lib.create_note("Courses", "Lesson 10").unwrap();
    lib.create_note("Courses", "Lesson 2").unwrap();
    lib.create_note("Courses", "lesson 1").unwrap();
    let book = lib.create_notebook_in("Courses", "Biology: cells").unwrap();
    assert_eq!(book.kind, ItemKind::Notebook);
    assert_eq!(book.name, "Biology: cells");
    assert_eq!(book.path, "Courses/Biology\u{A789} cells.ink");
    assert!(book.notebook_id.as_deref().unwrap().starts_with("b-"));
    assert!(book.size > 0);
    lib.create_folder("Courses", "Archive").unwrap();
    write(
        root,
        "Courses/picture.png",
        "0123456789012345678901234567890123456789",
    );
    // Hidden: dot names, ignore rules, companions of a PDF next to them.
    write(root, "Courses/.hidden.md", "x");
    write(root, "Courses/Thumbs.db", "x");
    write(root, "Courses/Book.pdf", "%PDF");
    write(root, "Courses/Book.pdf.md", "notes on the PDF");
    write(root, ".inksteadignore", "*.tmp\nscratch/\n");
    write(root, "Courses/draft.tmp", "x");
    write(root, "Courses/scratch/a.md", "x");
    let lib = Library::open(root).unwrap();

    let list = lib.list_folder("Courses", by_name()).unwrap();
    assert_eq!(
        names(&list),
        [
            "Archive",
            "Biology: cells",
            "Book.pdf",
            "lesson 1",
            "Lesson 2",
            "Lesson 10",
            "picture.png"
        ]
    );
    assert_eq!(list[0].kind, ItemKind::Folder);
    assert_eq!(list[0].parent, "Courses");
    assert_eq!(list[3].path, "Courses/lesson 1.md");
    assert_eq!(list[3].kind, ItemKind::Note);
    assert_eq!(list[6].kind, ItemKind::File);
    assert_eq!(list[6].size, 40);

    let desc = lib
        .list_folder(
            "Courses",
            SortOrder {
                field: SortField::Name,
                ascending: false,
                folders_first: true,
            },
        )
        .unwrap();
    assert_eq!(desc[0].name, "Archive");
    assert_eq!(desc[1].name, "picture.png");
    let by_size = lib
        .list_folder(
            "Courses",
            SortOrder {
                field: SortField::Size,
                ascending: false,
                folders_first: false,
            },
        )
        .unwrap();
    assert_eq!(by_size[0].name, "Biology: cells");
    let by_kind = lib
        .list_folder(
            "Courses",
            SortOrder {
                field: SortField::Kind,
                ascending: true,
                folders_first: false,
            },
        )
        .unwrap();
    assert_eq!(
        by_kind.iter().map(|i| i.kind).collect::<Vec<_>>(),
        [
            ItemKind::Folder,
            ItemKind::Notebook,
            ItemKind::Note,
            ItemKind::Note,
            ItemKind::Note,
            ItemKind::File,
            ItemKind::File
        ]
    );
    for field in [SortField::Modified, SortField::Created] {
        let list = lib
            .list_folder(
                "Courses",
                SortOrder {
                    field,
                    ascending: true,
                    folders_first: false,
                },
            )
            .unwrap();
        assert_eq!(list.len(), 7);
    }

    let root_item = lib.item("").unwrap();
    assert_eq!(root_item.kind, ItemKind::Folder);
    assert_eq!(root_item.child_count, 2);
    assert_eq!(lib.item("Courses").unwrap().child_count, 7);
    assert!(lib.item("Courses/.hidden.md").is_err());
    assert!(lib.item("Courses/missing.md").is_err());
    assert!(lib.list_folder("Courses/lesson 1.md", by_name()).is_err());
    assert!(lib.list_folder("../x", by_name()).is_err());
    assert!(lib.create_note("Courses/lesson 1.md", "x").is_err());
}

#[test]
fn names_are_nfc() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let note = lib.create_note("", "Cafe\u{301}").unwrap();
    assert_eq!(note.path, "Caf\u{E9}.md");
    assert_eq!(lib.item("Cafe\u{301}.md").unwrap().path, "Caf\u{E9}.md");
    // A name stored decomposed on disk is still found, under its NFC path.
    write(dir.path(), "Re\u{301}sume\u{301}.md", "x");
    let list = lib.list_folder("", by_name()).unwrap();
    assert!(list.iter().any(|i| i.path == "R\u{E9}sum\u{E9}.md"));
    let opened = lib.open_note("R\u{E9}sum\u{E9}.md").unwrap();
    assert_eq!(opened.text(), "x");
    let folder = lib.create_folder("", "علم الأحياء").unwrap();
    assert_eq!(folder.name, "علم الأحياء");
}

#[test]
fn note_editing_undo_and_save() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let item = lib.create_note("", "Plan").unwrap();
    let note = lib.open_note(&item.path).unwrap();
    assert_eq!(note.title(), "Plan");
    assert_eq!(note.relative_path(), "Plan.md");
    assert_eq!(note.text(), "# Plan\n");
    assert!(!note.can_undo());
    note.replace(2, 4, "Weekly 😀").unwrap();
    assert_eq!(note.text(), "# Weekly 😀\n");
    // UTF-16: the emoji is two units.
    note.replace(9, 2, "plan").unwrap();
    assert_eq!(note.text(), "# Weekly plan\n");
    assert!(note.replace(100, 1, "x").is_err());
    note.set_text("# Weekly plan\n- pens\n");
    assert!(note.can_undo());
    assert!(note.undo());
    assert_eq!(note.text(), "# Weekly plan\n");
    assert!(note.can_redo());
    assert!(note.redo());
    assert_eq!(note.text(), "# Weekly plan\n- pens\n");
    assert!(note.undo() && note.undo() && note.undo());
    assert_eq!(note.text(), "# Plan\n");
    assert!(!note.undo());
    note.redo();
    note.redo();
    note.save().unwrap();
    assert_eq!(read(dir.path(), "Plan.md"), "# Weekly plan\n");
    // Opening again gives the same object.
    let again = lib.open_note("Plan.md").unwrap();
    assert!(std::sync::Arc::ptr_eq(&note, &again));
    drop((note, again, lib));
    let lib = Library::open(dir.path()).unwrap();
    assert_eq!(lib.open_note("Plan.md").unwrap().text(), "# Weekly plan\n");
    assert!(lib.open_note("picture.png").is_err());
}

#[test]
fn a_new_note_never_shows_an_old_one_at_the_same_path() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let first = lib.create_note("", "Plan").unwrap();
    {
        let note = lib.open_note(&first.path).unwrap();
        note.set_text("# Plan\nold secret\n");
        note.save().unwrap();
    }
    lib.trash_item("Plan.md").unwrap();
    let second = lib.create_note("", "Plan").unwrap();
    assert_eq!(second.path, "Plan.md");
    let note = lib.open_note("Plan.md").unwrap();
    assert_eq!(note.text(), "# Plan\n");
    drop(note);
    drop(lib);
    let lib = Library::open(dir.path()).unwrap();
    assert_eq!(lib.open_note("Plan.md").unwrap().text(), "# Plan\n");
}

#[test]
fn a_rename_can_leave_the_links_to_it_as_they_were() {
    // Flow 3, "After a rename: Update links / Don't update".
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(root, "Cells.md", "# Cells\nSee [leaf](Plants/Leaf.md).\n");
    write(root, "Plants/Leaf.md", "# Leaf\n");
    write(root, "Index.md", "[[Cells]] and [[Plants/Leaf]]\n");
    let lib = Library::open(root).unwrap();
    let renamed = lib
        .rename_item_with("Cells.md", "Cell biology", false)
        .unwrap();
    assert_eq!(renamed.path, "Cell biology.md");
    // Don't update: the other note still says Cells.
    assert_eq!(read(root, "Index.md"), "[[Cells]] and [[Plants/Leaf]]\n");
    // The renamed note's own links still work.
    assert_eq!(
        read(root, "Cell biology.md"),
        "# Cells\nSee [leaf](Plants/Leaf.md).\n"
    );
    // Update links (the default, and rename_item): the other note follows.
    lib.rename_item_with("Plants/Leaf.md", "Leaves", true)
        .unwrap();
    assert_eq!(read(root, "Index.md"), "[[Cells]] and [[Plants/Leaves]]\n");
    assert_eq!(
        read(root, "Cell biology.md"),
        "# Cells\nSee [leaf](Plants/Leaves.md).\n"
    );
    // A folder renamed without updating: links into it from outside stay; inside, they keep working.
    write(root, "Plants/Root.md", "[up](Leaves.md)\n");
    lib.rename_item_with("Plants", "Flora", false).unwrap();
    assert_eq!(read(root, "Index.md"), "[[Cells]] and [[Plants/Leaves]]\n");
    assert_eq!(read(root, "Flora/Root.md"), "[up](Leaves.md)\n");
}

#[test]
fn rename_and_move_update_links() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(root, "Biology/Cells.md", "# Cells\nSee [[Plants/Leaf]].\n");
    write(
        root,
        "Biology/Plants/Leaf.md",
        "# Leaf\nBack to [cells](../Cells.md).\n",
    );
    write(root, "Biology/img/photo.png", "png");
    write(
        root,
        "Index.md",
        "[[Cells]] [[Cells#Membrane|the membrane]] [md](Biology/Cells.md#Top) \
         [space](<Biology/Cells.md>) ![[photo.png|200]] [[Biology/Plants/Leaf]]\n\
         `[[Cells]]` stays\n",
    );
    let lib = Library::open(root).unwrap();
    let cache = tempfile::tempdir().unwrap();
    lib.attach_index(cache.path()).unwrap();
    lib.reindex().unwrap();

    // Rename a note: every form of link follows.
    let renamed = lib.rename_item("Biology/Cells.md", "Cell biology").unwrap();
    assert_eq!(renamed.path, "Biology/Cell biology.md");
    assert_eq!(renamed.name, "Cell biology");
    assert_eq!(
        read(root, "Index.md"),
        "[[Cell biology]] [[Cell biology#Membrane|the membrane]] [md](Biology/Cell%20biology.md#Top) \
         [space](<Biology/Cell biology.md>) ![[photo.png|200]] [[Biology/Plants/Leaf]]\n\
         `[[Cells]]` stays\n"
    );
    assert_eq!(
        read(root, "Biology/Plants/Leaf.md"),
        "# Leaf\nBack to [cells](../Cell%20biology.md).\n"
    );
    // The name is taken: refused.
    write(root, "Biology/Taken.md", "x");
    assert!(lib.rename_item("Biology/Cell biology.md", "taken").is_err());
    // A change of case only works.
    lib.rename_item("Biology/Taken.md", "TAKEN").unwrap();
    assert!(lib.item("Biology/TAKEN.md").is_ok());

    // Move a note: a bare wikilink still resolves; relative links are fixed,
    // both in other notes and in the moved note itself.
    lib.create_folder("", "Archive").unwrap();
    let moved = lib.move_item("Biology/Cell biology.md", "Archive").unwrap();
    assert_eq!(moved.path, "Archive/Cell biology.md");
    let index = read(root, "Index.md");
    assert!(index.starts_with("[[Cell biology]] "));
    assert!(index.contains("[md](Archive/Cell%20biology.md#Top)"));
    assert!(index.contains("[space](<Archive/Cell biology.md>)"));
    // A partial path still reaches the note, so it stays.
    assert_eq!(
        read(root, "Archive/Cell biology.md"),
        "# Cells\nSee [[Plants/Leaf]].\n"
    );
    assert_eq!(
        read(root, "Biology/Plants/Leaf.md"),
        "# Leaf\nBack to [cells](../../Archive/Cell%20biology.md).\n"
    );

    // Rename a folder: links with a path into it follow.
    lib.rename_item("Biology/Plants", "Flora").unwrap();
    assert!(read(root, "Index.md").contains("[[Biology/Flora/Leaf]]"));
    assert_eq!(
        read(root, "Archive/Cell biology.md"),
        "# Cells\nSee [[Biology/Flora/Leaf]].\n"
    );
    // Moving a folder into itself is refused; into its own parent is a no-op.
    assert!(lib.move_item("Biology", "Biology/Flora").is_err());
    assert!(lib.move_item("Biology", "Biology").is_err());
    assert_eq!(
        lib.move_item("Biology/Flora", "Biology").unwrap().path,
        "Biology/Flora"
    );
    // Moving onto a taken name adds " (2)".
    write(root, "Archive/Leaf.md", "other leaf");
    let leaf = lib.move_item("Biology/Flora/Leaf.md", "Archive").unwrap();
    assert_eq!(leaf.path, "Archive/Leaf (2).md");
    assert!(read(root, "Index.md").contains("[[Archive/Leaf (2)]]"));
    // Renaming an attachment updates embeds; the extension is kept.
    lib.rename_item("Biology/img/photo.png", "cell").unwrap();
    assert!(read(root, "Index.md").contains("![[cell.png|200]]"));
    // A notebook keeps its title in sync with its folder.
    let book = lib.create_notebook_in("", "Physics").unwrap();
    let book = lib.rename_item(&book.path, "Physics: waves").unwrap();
    assert_eq!(book.path, "Physics\u{A789} waves.ink");
    assert_eq!(book.name, "Physics: waves");
    // The index follows: backlinks are found at the new paths.
    let back = lib.backlinks("Archive/Cell biology.md").unwrap();
    assert!(
        back.iter()
            .any(|b| b.source_path == "Index.md" && b.line == 0)
    );
    assert!(
        lib.search("cells", 10)
            .unwrap()
            .iter()
            .any(|h| h.path == "Archive/Cell biology.md")
    );
    no_database_files(root);
}

#[test]
fn open_notes_follow_a_rename() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    let lib = Library::open(root).unwrap();
    lib.create_folder("", "A").unwrap();
    lib.create_note("A", "Draft").unwrap();
    let note = lib.open_note("A/Draft.md").unwrap();
    note.replace(0, 0, "unsaved ").unwrap();
    lib.rename_item("A", "B").unwrap();
    assert_eq!(note.relative_path(), "B/Draft.md");
    assert_eq!(note.text(), "unsaved # Draft\n");
    assert!(note.can_undo());
    note.replace(0, 0, "more ").unwrap();
    note.save().unwrap();
    assert!(!root.join("A").exists());
    assert_eq!(read(root, "B/Draft.md"), "more unsaved # Draft\n");
    drop(note);
    drop(lib);
    let lib = Library::open(root).unwrap();
    assert_eq!(
        lib.open_note("B/Draft.md").unwrap().text(),
        "more unsaved # Draft\n"
    );
}

#[test]
fn trash_restore_purge() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    let lib = Library::open(root).unwrap();
    lib.create_folder("", "Old").unwrap();
    lib.create_note("Old", "Notes").unwrap();
    let book = lib.create_notebook_in("", "Sketches").unwrap();
    write(root, "Old/file.txt", "x");

    let entry = lib.trash_item("Old/Notes.md").unwrap();
    assert!(entry.id.starts_with("i-"));
    assert_eq!(entry.name, "Notes");
    assert_eq!(entry.kind, ItemKind::Note);
    assert_eq!(entry.original_parent, "Old");
    assert_eq!(entry.days_left, 30);
    assert!(!root.join("Old/Notes.md").exists());
    assert!(
        root.join(format!(".inkstead/trash/{}/Notes.md", entry.id))
            .is_file()
    );
    assert!(
        root.join(format!(".inkstead/trash/{}.json", entry.id))
            .is_file()
    );
    assert_eq!(
        names(&lib.list_folder("Old", by_name()).unwrap()),
        ["file.txt"]
    );

    // Restore to the original folder.
    let restored = lib.restore_trash(&entry.id).unwrap();
    assert_eq!(restored.path, "Old/Notes.md");
    assert!(lib.list_trash().unwrap().is_empty());

    // Restore to the root when the folder is gone.
    let note = lib.trash_item("Old/Notes.md").unwrap();
    let folder = lib.trash_item("Old").unwrap();
    assert_eq!(folder.kind, ItemKind::Folder);
    let nb = lib.trash_item(&book.path).unwrap();
    assert_eq!(nb.name, "Sketches");
    assert_eq!(nb.kind, ItemKind::Notebook);
    let list = lib.list_trash().unwrap();
    assert_eq!(list.len(), 3);
    assert_eq!(lib.restore_trash(&note.id).unwrap().path, "Notes.md");
    // A restored item is back in the recents, with its old time.
    lib.mark_opened("Notes.md").unwrap();
    let opened = lib.trash_item("Notes.md").unwrap();
    assert!(lib.recent(10).unwrap().iter().all(|i| i.path != "Notes.md"));
    lib.restore_trash(&opened.id).unwrap();
    assert_eq!(lib.recent(10).unwrap()[0].path, "Notes.md");
    // A taken name gets " (2)".
    lib.create_folder("", "Old").unwrap();
    assert_eq!(lib.restore_trash(&folder.id).unwrap().path, "Old (2)");
    // M6: `.txt` files are text items in the core (still `File` through the FFI).
    assert_eq!(lib.item("Old (2)/file.txt").unwrap().kind, ItemKind::Text);

    // Delete one, purge by age, empty.
    lib.delete_trash(&nb.id).unwrap();
    assert!(lib.delete_trash(&nb.id).is_err());
    assert!(lib.restore_trash("t-../x").is_err());
    let a = lib.trash_item("Notes.md").unwrap();
    let b = lib.trash_item("Old (2)").unwrap();
    let day = 86_400_000;
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_millis() as i64;
    lib.set_trashed_ms_for_test(&a.id, now - 31 * day).unwrap();
    lib.set_trashed_ms_for_test(&b.id, now - 7 * day - 1000)
        .unwrap();
    let list = lib.list_trash().unwrap();
    assert_eq!(list[0].id, b.id);
    assert_eq!(list[0].days_left, 23);
    assert_eq!(list[1].days_left, 0);
    assert_eq!(lib.purge_trash(30).unwrap(), 1);
    assert_eq!(lib.list_trash().unwrap().len(), 1);
    assert_eq!(lib.purge_trash(30).unwrap(), 0);
    lib.empty_trash().unwrap();
    assert!(lib.list_trash().unwrap().is_empty());
    assert!(
        fs::read_dir(root.join(".inkstead/trash"))
            .unwrap()
            .next()
            .is_none()
    );
}

#[test]
fn trash_entry_without_its_json_file() {
    // A crash between writing the JSON file and moving the item, or a sync
    // that lost the JSON file: the entry is still listed and restorable,
    // and the manifest still knows where it came from.
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    let lib = Library::open(root).unwrap();
    lib.create_folder("", "Old").unwrap();
    lib.create_note("Old", "Lost").unwrap();
    let entry = lib.trash_item("Old/Lost.md").unwrap();
    fs::remove_file(root.join(format!(".inkstead/trash/{}.json", entry.id))).unwrap();

    let listed = lib.list_trash().unwrap();
    assert_eq!(listed.len(), 1);
    assert_eq!(listed[0].name, "Lost");
    assert_eq!(listed[0].kind, ItemKind::Note);
    assert_eq!(listed[0].original_parent, "Old");
    let restored = lib.restore_trash(&entry.id).unwrap();
    assert_eq!(restored.path, "Old/Lost.md");
    assert_eq!(read(root, "Old/Lost.md"), "# Lost\n");
    assert!(lib.list_trash().unwrap().is_empty());
}

#[test]
fn import_files() {
    let dir = tempfile::tempdir().unwrap();
    let src = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    lib.create_folder("", "Inbox").unwrap();
    write(src.path(), "todo.txt", "buy pens\n");
    write(src.path(), "Notes.markdown", "# Notes\n");
    write(src.path(), "photo.PNG", "png");
    write(src.path(), "binary.txt", "\u{0}\u{1}");
    fs::write(src.path().join("binary.txt"), [0xff, 0xfe, 0x00]).unwrap();
    let p = |n: &str| src.path().join(n).to_string_lossy().into_owned();
    let todo = lib.import_file(&p("todo.txt"), "Inbox").unwrap();
    assert_eq!(
        (todo.path.as_str(), todo.kind),
        ("Inbox/todo.md", ItemKind::Note)
    );
    assert_eq!(lib.open_note(&todo.path).unwrap().text(), "buy pens\n");
    let again = lib.import_file(&p("todo.txt"), "Inbox").unwrap();
    assert_eq!(again.path, "Inbox/todo (2).md");
    assert_eq!(
        lib.import_file(&p("Notes.markdown"), "").unwrap().path,
        "Notes.md"
    );
    let photo = lib.import_file(&p("photo.PNG"), "Inbox").unwrap();
    assert_eq!(
        (photo.path.as_str(), photo.kind),
        ("Inbox/photo.PNG", ItemKind::File)
    );
    let binary = lib.import_file(&p("binary.txt"), "Inbox").unwrap();
    assert_eq!(binary.kind, ItemKind::File);
    assert!(
        lib.import_file(&src.path().to_string_lossy(), "Inbox")
            .is_err()
    );
    assert!(lib.import_file(&p("missing.md"), "Inbox").is_err());
}

#[test]
fn search_index_and_query_syntax() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(
        root,
        "Biology/Photosynthesis.md",
        "---\ntags: [biology/plants]\naliases: [Light reactions]\n---\n# Photosynthesis\n\
         Chlorophyll absorbs light in the chloroplasts.\nThe light reaction in chloroplasts makes ATP.\n",
    );
    write(
        root,
        "Biology/Cells.md",
        "# Cells\nThe membrane is thin. #biology/cells #exam\n",
    );
    write(
        root,
        "Chemistry/Atoms.md",
        "# Atoms\nElectrons and the café. #chemistry\n",
    );
    write(root, "Arabic.md", "# مدرسة\nذهبتُ إلى المَدْرَسَة اليوم.\n");
    write(root, "Chemistry/diagram.png", "png");
    let lib = Library::open(root).unwrap();
    let book = lib.create_notebook_in("Biology", "Lab journal").unwrap();
    let cache = tempfile::tempdir().unwrap();
    // The index is refused inside the library.
    assert!(lib.attach_index(root.join("cache")).is_err());
    let status = lib.attach_index(cache.path()).unwrap();
    assert!(!status.ready);
    let status = lib.reindex().unwrap();
    assert_eq!(
        status,
        inkstead_core::IndexStatus {
            indexed: 6,
            total: 6,
            ready: true
        }
    );
    assert!(cache.path().join("index.sqlite").is_file());

    let paths = |q: &str| -> Vec<String> {
        let mut v: Vec<String> = lib
            .search(q, 50)
            .unwrap()
            .into_iter()
            .map(|h| h.path)
            .collect();
        v.sort();
        v
    };
    assert_eq!(paths("chloroplasts"), ["Biology/Photosynthesis.md"]);
    assert_eq!(paths("light chlorophyll"), ["Biology/Photosynthesis.md"]);
    assert_eq!(
        paths("\"light reaction in chloroplasts\""),
        ["Biology/Photosynthesis.md"]
    );
    assert!(paths("\"reaction light\"").is_empty());
    assert_eq!(
        paths("membrane OR electrons"),
        ["Biology/Cells.md", "Chemistry/Atoms.md"]
    );
    assert_eq!(
        paths("the -membrane"),
        ["Biology/Photosynthesis.md", "Chemistry/Atoms.md"]
    );
    assert_eq!(paths("chloro*"), ["Biology/Photosynthesis.md"]);
    assert_eq!(
        paths("tag:#biology"),
        ["Biology/Cells.md", "Biology/Photosynthesis.md"]
    );
    assert_eq!(paths("tag:biology/cells"), ["Biology/Cells.md"]);
    assert!(paths("tag:bio").is_empty());
    assert_eq!(
        paths("path:Biology the"),
        ["Biology/Cells.md", "Biology/Photosynthesis.md"]
    );
    assert_eq!(paths("kind:notebook"), [book.path.as_str()]);
    assert_eq!(paths("kind:file"), ["Chemistry/diagram.png"]);
    assert_eq!(paths("lab"), [book.path.as_str()]);
    assert_eq!(paths("title:cells"), ["Biology/Cells.md"]);
    assert_eq!(paths("title:light"), ["Biology/Photosynthesis.md"]);
    assert_eq!(paths("cafe"), ["Chemistry/Atoms.md"]);
    assert_eq!(paths("CAFÉ"), ["Chemistry/Atoms.md"]);
    // Arabic: harakat and teh marbuta do not matter.
    assert_eq!(paths("مدرسه"), ["Arabic.md"]);
    assert_eq!(paths("المدرسة"), ["Arabic.md"]);
    assert!(paths("").is_empty());
    assert!(paths("\"unclosed").is_empty() || !paths("\"unclosed").is_empty());

    let hit = &lib.search("membrane", 5).unwrap()[0];
    assert_eq!(hit.title, "Cells");
    assert_eq!(hit.kind, ItemKind::Note);
    assert_eq!(hit.line, 1);
    assert_eq!(
        hit.snippet,
        "The \u{2}membrane\u{3} is thin. #biology/cells #exam"
    );

    // Saving a note updates the index without a reindex.
    let note = lib.open_note("Chemistry/Atoms.md").unwrap();
    note.set_text("# Atoms\nProtons now.\n");
    note.save().unwrap();
    assert_eq!(paths("protons"), ["Chemistry/Atoms.md"]);
    assert!(paths("electrons").is_empty());

    // Changes made outside are picked up by a reindex.
    write(
        root,
        "Chemistry/Atoms.md",
        "# Atoms\nNeutrons, changed elsewhere.\n",
    );
    write(root, "New.md", "a fresh neutrons note\n");
    fs::remove_file(root.join("Arabic.md")).unwrap();
    let status = lib.reindex().unwrap();
    assert_eq!(status.total, 6);
    assert_eq!(paths("neutrons"), ["Chemistry/Atoms.md", "New.md"]);
    assert!(paths("مدرسه").is_empty());

    // Trashed items leave the index.
    lib.trash_item("New.md").unwrap();
    assert_eq!(paths("neutrons"), ["Chemistry/Atoms.md"]);
    no_database_files(root);

    // A second open of the same cache keeps working.
    drop(note);
    drop(lib);
    let lib = Library::open(root).unwrap();
    let status = lib.attach_index(cache.path()).unwrap();
    assert_eq!(status.indexed, 5);
    assert_eq!(lib.search("neutrons", 5).unwrap().len(), 1);
}

#[test]
fn search_without_an_attached_index() {
    let dir = tempfile::tempdir().unwrap();
    write(dir.path(), "a.md", "hello world\n");
    let lib = Library::open(dir.path()).unwrap();
    assert_eq!(lib.search("hello", 5).unwrap().len(), 1);
    no_database_files(dir.path());
}

#[test]
fn quick_switcher_and_recents() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(root, "Courses/Biology chapter 3.md", "x");
    write(root, "Courses/Biology chapter 10.md", "x");
    write(root, "Chemistry.md", "x");
    write(root, "Plan.md", "x");
    let lib = Library::open(root).unwrap();
    let found = lib.quick_switch("biochap3", 10).unwrap();
    assert_eq!(found[0].name, "Biology chapter 3");
    assert!(found.iter().all(|i| i.name != "Chemistry"));
    assert_eq!(lib.quick_switch("plan", 1).unwrap()[0].path, "Plan.md");

    assert!(lib.recent(10).unwrap().is_empty());
    lib.mark_opened("Plan.md").unwrap();
    std::thread::sleep(std::time::Duration::from_millis(5));
    lib.mark_opened("Chemistry.md").unwrap();
    assert!(lib.mark_opened("missing.md").is_err());
    let recent = lib.recent(10).unwrap();
    assert_eq!(names(&recent), ["Chemistry", "Plan"]);
    assert_eq!(
        names(&lib.quick_switch(" ", 10).unwrap()),
        ["Chemistry", "Plan"]
    );
    assert_eq!(names(&lib.recent(1).unwrap()), ["Chemistry"]);
    // Recents follow renames and drop trashed items, and survive attaching
    // an index.
    lib.rename_item("Plan.md", "Plans").unwrap();
    lib.trash_item("Chemistry.md").unwrap();
    let cache = tempfile::tempdir().unwrap();
    lib.attach_index(cache.path()).unwrap();
    assert_eq!(names(&lib.recent(10).unwrap()), ["Plans"]);
    lib.mark_opened("Courses/Biology chapter 10.md").unwrap();
    assert_eq!(lib.recent(10).unwrap()[0].name, "Biology chapter 10");
    drop(lib);
    let lib = Library::open(root).unwrap();
    lib.attach_index(cache.path()).unwrap();
    assert_eq!(
        names(&lib.recent(10).unwrap()),
        ["Biology chapter 10", "Plans"]
    );
}

#[test]
fn backlinks_mentions_tags_and_resolution() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(
        root,
        "Biology/Cells.md",
        "---\naliases: [Cell theory]\n---\n# Cells\n#biology/cells\n",
    );
    write(
        root,
        "Notes/Lecture.md",
        "Intro\nWe saw [[Cells#Membrane]] today.\nCells are small.\n```\nCells in code\n```\n\
         Also ![[Cells]] and [x](../Biology/Cells.md).\nThe cell theory matters. #biology #Biology/Plants\n",
    );
    write(root, "Notes/Other.md", "No links. Multicells. #chemistry\n");
    write(
        root,
        "Cells.md",
        "A second note named Cells, in the root.\n",
    );
    let lib = Library::open(root).unwrap();

    assert_eq!(
        lib.resolve_link("Cells", "Notes/Lecture.md")
            .unwrap()
            .as_deref(),
        Some("Cells.md")
    );
    assert_eq!(
        lib.resolve_link("Cells#Membrane|alias", "Biology/x.md")
            .unwrap()
            .as_deref(),
        Some("Biology/Cells.md")
    );
    assert_eq!(
        lib.resolve_link("Biology/Cells", "Notes/Lecture.md")
            .unwrap()
            .as_deref(),
        Some("Biology/Cells.md")
    );
    assert_eq!(
        lib.resolve_link("Nothing", "Notes/Lecture.md").unwrap(),
        None
    );

    let back = lib.backlinks("Biology/Cells.md").unwrap();
    let lines: Vec<(&str, u32)> = back
        .iter()
        .map(|b| (b.source_path.as_str(), b.line))
        .collect();
    assert_eq!(lines, [("Notes/Lecture.md", 6)]);
    assert_eq!(back[0].source_title, "Lecture");
    assert_eq!(back[0].context, "Also Cells and x.");
    let back = lib.backlinks("Cells.md").unwrap();
    let lines: Vec<u32> = back.iter().map(|b| b.line).collect();
    assert_eq!(lines, [1, 6]);

    let mentions = lib.unlinked_mentions("Biology/Cells.md").unwrap();
    let lines: Vec<(&str, u32)> = mentions
        .iter()
        .map(|m| (m.source_path.as_str(), m.line))
        .collect();
    assert_eq!(
        lines,
        [
            ("Cells.md", 0),
            ("Notes/Lecture.md", 2),
            ("Notes/Lecture.md", 7)
        ]
    );
    assert_eq!(mentions[1].context, "Cells are small.");

    let tags = lib.tags().unwrap();
    let pairs: Vec<(&str, u32)> = tags.iter().map(|t| (t.tag.as_str(), t.count)).collect();
    assert_eq!(
        pairs,
        [
            ("biology", 2),
            ("biology/cells", 1),
            ("biology/Plants", 1),
            ("chemistry", 1)
        ]
    );
    assert_eq!(
        names(&lib.items_with_tag("#biology").unwrap()),
        ["Cells", "Lecture"]
    );
    assert_eq!(
        names(&lib.items_with_tag("Biology/plants").unwrap()),
        ["Lecture"]
    );
    assert!(lib.items_with_tag("bio").unwrap().is_empty());
}

#[test]
fn reading_view_from_the_library() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(root, "img/photo.png", "png");
    write(root, "Target.md", "# Target\n");
    let lib = Library::open(root).unwrap();
    let html = lib
        .markdown_html("[[Target]] [[Nope]] ![[photo.png]] #tag", "Notes/x.md")
        .unwrap();
    assert!(html.contains("href=\"inkstead://open?path=Target.md\""));
    assert!(
        html.contains("class=\"internal-link unresolved\" href=\"inkstead://open?create=Nope\"")
    );
    let photo = root
        .join("img/photo.png")
        .to_string_lossy()
        .replace(' ', "%20");
    assert!(html.contains(&format!("src=\"file://{photo}\"")));
    assert!(html.contains("href=\"inkstead://tag/tag\""));
}

#[test]
fn markdown_functions() {
    let props = note_properties("---\nstatus: done\ntags: [a, b]\n---\ntext");
    assert_eq!(props[0].key, "status");
    assert_eq!(props[0].value, "done");
    assert_eq!(props[1].value, r#"["a","b"]"#);
    let spans = markdown_spans("# Title\n**b**");
    assert!(
        spans
            .iter()
            .any(|s| s.kind == MdSpanKind::Heading && s.level == 1)
    );
    assert!(
        spans
            .iter()
            .any(|s| s.kind == MdSpanKind::Bold && s.start == 8 && s.end == 13)
    );
}

/// Generated notes for the benchmark: words, links and tags.
fn generate(root: &Path, count: usize) {
    let words = [
        "cell",
        "membrane",
        "light",
        "energy",
        "atom",
        "river",
        "history",
        "market",
        "theory",
        "عالم",
        "مدرسة",
        "kennis",
        "boek",
        "école",
    ];
    for i in 0..count {
        let folder = format!("Folder {}", i % 50);
        let mut text = format!("# Note {i}\n\n");
        for line in 0..20 {
            for w in 0..12 {
                text.push_str(words[(i * 7 + line * 3 + w) % words.len()]);
                text.push(' ');
            }
            if line % 5 == 0 {
                text.push_str(&format!(
                    "[[Note {}]] #topic/{}",
                    (i + line) % count,
                    i % 20
                ));
            }
            text.push('\n');
        }
        write(root, &format!("{folder}/Note {i}.md"), &text);
    }
}

/// Indexes 10,000 generated notes and prints the time. Run with
/// `cargo test --release -p inkstead-core --test m2 -- --ignored --nocapture`.
#[test]
#[ignore = "release timing: indexes 10,000 notes; run with --release -- --ignored --nocapture"]
fn bench_index_10000_notes() {
    let dir = tempfile::tempdir().unwrap();
    let cache = tempfile::tempdir().unwrap();
    generate(dir.path(), 10_000);
    let lib = Library::open(dir.path()).unwrap();
    lib.attach_index(cache.path()).unwrap();
    let start = std::time::Instant::now();
    let status = lib.reindex().unwrap();
    let full = start.elapsed();
    assert_eq!(status.total, 10_000);
    let start = std::time::Instant::now();
    lib.reindex().unwrap();
    let again = start.elapsed();
    let start = std::time::Instant::now();
    let hits = lib.search("membrane energy", 50).unwrap();
    let search = start.elapsed();
    let start = std::time::Instant::now();
    let switch = lib.quick_switch("note 99", 20).unwrap();
    let switch_time = start.elapsed();
    let start = std::time::Instant::now();
    let back = lib.backlinks("Folder 1/Note 1.md").unwrap();
    let back_time = start.elapsed();
    let text = fs::read_to_string(dir.path().join("Folder 1/Note 1.md"))
        .unwrap()
        .repeat(40);
    let start = std::time::Instant::now();
    let spans = markdown_spans(&text);
    let spans_time = start.elapsed();
    println!(
        "10,000 notes: full index {full:?}, unchanged reindex {again:?}, search {search:?} ({} hits), \
         quick switch {switch_time:?} ({} items), backlinks {back_time:?} ({}), \
         spans for {} KB {spans_time:?} ({} spans)",
        hits.len(),
        switch.len(),
        back.len(),
        text.len() / 1024,
        spans.len()
    );
}
