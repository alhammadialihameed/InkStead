// SPDX-License-Identifier: GPL-3.0-or-later

use std::collections::BTreeMap;
use std::fs;
use std::io::{Read as _, Write as _};
use std::path::Path;

use super::*;
use crate::ids::NotebookId;
use crate::{Color, InkPoint, ItemKind, Library, SortOrder, StrokeStyle, Tool};

fn write(root: &Path, rel: &str, bytes: &[u8]) {
    let path = root.join(rel);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(path, bytes).unwrap();
}

fn notebook_with_ink(lib: &Library, title: &str) -> String {
    let summary = lib.create_notebook(title).unwrap();
    let id = NotebookId::parse(&summary.id).unwrap();
    let book = lib.open_notebook_shared(&id).unwrap();
    let book = book.lock().unwrap();
    let page = book.page_summaries()[0].id.clone();
    book.insert_page(1, "grid").unwrap();
    let editor = book.open_editor(&page).unwrap();
    let points: Vec<InkPoint> = (0..30)
        .map(|i| InkPoint::new(20.0 + f64::from(i) * 4.0, 100.0, i * 8).with_pressure(0.5))
        .collect();
    let style = StrokeStyle::for_pen(Tool::Fountain, Color::parse("#1A1A1A").unwrap(), 2.0);
    editor.lock().unwrap().add_stroke(style, points).unwrap();
    editor.lock().unwrap().save().unwrap();
    book.save().unwrap();
    lib.walk("")
        .unwrap()
        .into_iter()
        .find(|s| s.kind == ItemKind::Notebook && s.path.contains(title))
        .unwrap()
        .path
}

fn zip_names(path: &Path) -> Vec<String> {
    let mut zip = zip::ZipArchive::new(fs::File::open(path).unwrap()).unwrap();
    (0..zip.len())
        .map(|i| zip.by_index(i).unwrap().name().unwrap().into_owned())
        .collect()
}

fn png_size(png: &[u8]) -> (u32, u32) {
    (
        u32::from_be_bytes(png[16..20].try_into().unwrap()),
        u32::from_be_bytes(png[20..24].try_into().unwrap()),
    )
}

fn hashes(dir: &Path) -> BTreeMap<String, blake3::Hash> {
    fn walk(dir: &Path, rel: &str, out: &mut BTreeMap<String, blake3::Hash>) {
        for e in fs::read_dir(dir).unwrap().filter_map(|e| e.ok()) {
            let name = e.file_name().to_string_lossy().into_owned();
            let inner = if rel.is_empty() {
                name
            } else {
                format!("{rel}/{name}")
            };
            if e.file_type().unwrap().is_dir() {
                walk(&e.path(), &inner, out);
            } else {
                out.insert(inner, blake3::hash(&fs::read(e.path()).unwrap()));
            }
        }
    }
    let mut out = BTreeMap::new();
    walk(dir, "", &mut out);
    out
}

#[test]
fn formats_per_kind() {
    assert_eq!(
        export_formats(ItemKind::Notebook),
        vec![ExportFormat::Pdf, ExportFormat::Png, ExportFormat::Markdown]
    );
    assert_eq!(
        export_formats(ItemKind::Note),
        vec![ExportFormat::Pdf, ExportFormat::Markdown]
    );
    assert_eq!(export_formats(ItemKind::Folder), vec![ExportFormat::Zip]);
    assert!(export_formats(ItemKind::File).is_empty());
}

#[test]
fn notebook_to_pdf_png_and_markdown() {
    let dir = tempfile::tempdir().unwrap();
    let out = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let path = notebook_with_ink(&lib, "Physics");
    let opts = ExportOptions::default();

    let pdf = lib
        .export_item(&path, ExportFormat::Pdf, out.path(), &opts)
        .unwrap();
    assert_eq!(pdf.len(), 1);
    assert!(fs::read(&pdf[0]).unwrap().starts_with(b"%PDF-"));
    assert_eq!(pdf[0].file_name().unwrap(), "Physics.pdf");
    // A taken name gets a number.
    let again = lib
        .export_item(&path, ExportFormat::Pdf, out.path(), &opts)
        .unwrap();
    assert_eq!(again[0].file_name().unwrap(), "Physics (2).pdf");

    let pngs = lib
        .export_item(&path, ExportFormat::Png, out.path(), &opts)
        .unwrap();
    assert_eq!(pngs.len(), 2);
    assert_eq!(pngs[0].file_name().unwrap(), "Physics 01.png");
    // A4 at 300 dpi is 2480 by 3508 pixels.
    let png = fs::read(&pngs[0]).unwrap();
    assert_eq!(png_size(&png), (2481, 3508));
    let small = lib
        .export_item(
            &path,
            ExportFormat::Png,
            out.path(),
            &ExportOptions {
                dpi: 72,
                ..opts.clone()
            },
        )
        .unwrap();
    assert_eq!(png_size(&fs::read(&small[0]).unwrap()), (596, 842));

    let md = lib
        .export_item(&path, ExportFormat::Markdown, out.path(), &opts)
        .unwrap();
    assert_eq!(md[0].file_name().unwrap(), "Physics.zip");
    assert_eq!(
        zip_names(&md[0]),
        vec!["Physics.md", "assets/page-01.png", "assets/page-02.png"]
    );
    let mut zip = zip::ZipArchive::new(fs::File::open(&md[0]).unwrap()).unwrap();
    let mut text = String::new();
    zip.by_name("Physics.md")
        .unwrap()
        .read_to_string(&mut text)
        .unwrap();
    assert_eq!(
        text,
        "# Physics\n\n![Page 1](assets/page-01.png)\n\n![Page 2](assets/page-02.png)\n"
    );

    assert!(
        lib.export_item(&path, ExportFormat::Zip, out.path(), &opts)
            .is_err()
    );
}

#[test]
fn note_to_markdown_with_attachments_and_handwriting() {
    let dir = tempfile::tempdir().unwrap();
    let out = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(
        root,
        "Courses/attachments/cell.png",
        &crate::render::svg_to_png(
            r#"<svg xmlns="http://www.w3.org/2000/svg" width="4" height="4"/>"#,
            1.0,
        ),
    );
    write(
        root,
        "Courses/attachments/ink1.svg",
        br##"<svg xmlns="http://www.w3.org/2000/svg" width="20pt" height="10pt" viewBox="0 0 20 10"><rect width="20" height="10" fill="#000"/></svg>"##,
    );
    write(root, "Courses/attachments/ink1.inkj", b"{}");
    write(root, "Courses/paper.pdf", b"%PDF-1.4");
    write(root, "Other.md", b"# Other\n");
    write(
        root,
        "Courses/Biology.md",
        "# Biology\n\n![[cell.png|300]]\n![[ink1.svg]]\nSee [[Other]] and [the paper](paper.pdf).\n![web](https://example.org/x.png)\n"
            .as_bytes(),
    );
    let lib = Library::open(root).unwrap();
    let opts = ExportOptions::default();
    let md = lib
        .export_item(
            "Courses/Biology.md",
            ExportFormat::Markdown,
            out.path(),
            &opts,
        )
        .unwrap();
    assert_eq!(md[0].file_name().unwrap(), "Biology.zip");
    let names = zip_names(&md[0]);
    assert_eq!(
        names,
        vec![
            "Biology.md",
            "assets/cell.png",
            "assets/ink1.png",
            "assets/paper.pdf"
        ]
    );
    let mut zip = zip::ZipArchive::new(fs::File::open(&md[0]).unwrap()).unwrap();
    let mut text = String::new();
    zip.by_name("Biology.md")
        .unwrap()
        .read_to_string(&mut text)
        .unwrap();
    assert_eq!(
        text,
        "# Biology\n\n![cell.png](assets/cell.png)\n![ink1.svg](assets/ink1.png)\nSee [[Other]] and [the paper](assets/paper.pdf).\n![web](https://example.org/x.png)\n"
    );
    let mut ink = Vec::new();
    zip.by_name("assets/ink1.png")
        .unwrap()
        .read_to_end(&mut ink)
        .unwrap();
    assert_eq!(&ink[1..4], b"PNG");

    // Without attachments it is just the note.
    let plain = lib
        .export_item("Other.md", ExportFormat::Markdown, out.path(), &opts)
        .unwrap();
    assert_eq!(plain[0].file_name().unwrap(), "Other.md");
    assert_eq!(fs::read_to_string(&plain[0]).unwrap(), "# Other\n");
}

#[test]
fn note_to_pdf() {
    let dir = tempfile::tempdir().unwrap();
    let out = tempfile::tempdir().unwrap();
    write(
        dir.path(),
        "Plan.md",
        "---\ntags: [x]\n---\n# Plan\n\nFirst *point*.\n\n- one\n- [x] done\n\n> quoted\n\n```\ncode line\n```\n\nمرحبا بالعالم\n"
            .as_bytes(),
    );
    let lib = Library::open(dir.path()).unwrap();
    let blocks =
        super::export::pdf_blocks(&lib.load_note("Plan.md").unwrap().unwrap().text(), "Plan");
    let texts: Vec<&str> = blocks.iter().map(|b| b.text.as_str()).collect();
    assert_eq!(
        texts,
        vec![
            "First point.",
            "one",
            "[x] done",
            "quoted",
            "code line",
            "مرحبا بالعالم"
        ]
    );
    let pdf = lib
        .export_item(
            "Plan.md",
            ExportFormat::Pdf,
            out.path(),
            &ExportOptions::default(),
        )
        .unwrap();
    assert!(fs::read(&pdf[0]).unwrap().starts_with(b"%PDF-"));
}

#[test]
fn folder_zip_round_trip() {
    let dir = tempfile::tempdir().unwrap();
    let out = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(root, "Courses/Biology.md", b"# Biology\n\n![[cell.png]]\n");
    write(root, "Courses/cell.png", b"png");
    write(root, "Courses/Deep/Notes.md", b"# Notes\n\n[[Biology]]\n");
    write(root, "Courses/.DS_Store", b"x");
    let lib = Library::open(root).unwrap();
    let nb = notebook_with_ink(&lib, "Physics");
    lib.move_item(&nb, "Courses").unwrap();
    let before = hashes(&root.join("Courses"));

    let zip = lib
        .export_item(
            "Courses",
            ExportFormat::Zip,
            out.path(),
            &ExportOptions::default(),
        )
        .unwrap();
    assert_eq!(zip[0].file_name().unwrap(), "Courses.zip");
    let names = zip_names(&zip[0]);
    assert!(names.contains(&EXPORT_MARKER.to_owned()));
    assert!(names.contains(&"README.txt".to_owned()));
    assert!(names.contains(&"Courses/Deep/Notes.md".to_owned()));
    assert!(names.contains(&"Courses/Physics.ink/book.json".to_owned()));
    assert!(!names.iter().any(|n| n.contains(".DS_Store")));

    // Into another library: the same folders and files.
    let other = tempfile::tempdir().unwrap();
    let lib2 = Library::open(other.path()).unwrap();
    let report = lib2.import_archive(&zip[0], "").unwrap();
    assert_eq!(report.source, ImportSource::Inkstead);
    assert_eq!(report.folder, "Courses");
    assert_eq!(
        (report.notes, report.notebooks, report.files, report.folders),
        (2, 1, 1, 1)
    );
    assert_eq!(report.issue_count, 0, "{:?}", report.issues);
    let mut after = hashes(&other.path().join("Courses"));
    let mut before = before;
    before.remove(".DS_Store");
    // Notebooks come in with new ids, so their files differ; the rest is
    // byte for byte the same.
    let ink = |m: &mut BTreeMap<String, blake3::Hash>| {
        let n = m.keys().filter(|k| k.starts_with("Physics.ink/")).count();
        m.retain(|k, _| !k.starts_with("Physics.ink/"));
        n
    };
    assert_eq!(ink(&mut before), ink(&mut after));
    assert_eq!(before, after);
    let items = lib2.list_folder("Courses", SortOrder::default()).unwrap();
    assert!(
        items
            .iter()
            .any(|i| i.kind == ItemKind::Notebook && i.notebook_id.is_some())
    );

    // Back into the library it came from: a copy with fresh ids.
    let report = lib.import_archive(&zip[0], "").unwrap();
    assert_eq!(report.folder, "Courses (2)");
    let books: Vec<_> = lib
        .list_notebooks()
        .unwrap()
        .into_iter()
        .filter(|b| b.kind == crate::NotebookKind::Ink)
        .collect();
    assert_eq!(books.len(), 2);
    assert_ne!(books[0].id, books[1].id);
    let copy = lib.item("Courses (2)/Physics.ink").unwrap();
    let id = NotebookId::parse(copy.notebook_id.as_deref().unwrap()).unwrap();
    let book = lib.open_notebook(&id).unwrap();
    assert_eq!(book.page_summaries().len(), 2);
    let original = lib.item("Courses/Physics.ink").unwrap();
    let original = lib
        .open_notebook(&NotebookId::parse(original.notebook_id.as_deref().unwrap()).unwrap())
        .unwrap();
    assert_ne!(book.page_summaries()[0].id, original.page_summaries()[0].id);
    let strokes = book
        .open_editor(&book.page_summaries()[0].id)
        .unwrap()
        .lock()
        .unwrap()
        .strokes();
    assert_eq!(strokes.len(), 1);
    // Nothing is left in the staging folder.
    let tmp = root.join(".inkstead/import-tmp");
    assert!(fs::read_dir(&tmp).map(|d| d.count()).unwrap_or(0) == 0);
}

#[test]
fn library_zip_with_and_without_history() {
    let dir = tempfile::tempdir().unwrap();
    let out = tempfile::tempdir().unwrap();
    write(dir.path(), "A.md", b"# A\n");
    let lib = Library::open_with(dir.path(), crate::OpenOptions::default()).unwrap();
    lib.open_note("A.md").unwrap().save().unwrap();
    let plain = lib
        .export_item("", ExportFormat::Zip, out.path(), &ExportOptions::default())
        .unwrap();
    let top = crate::util::safe_file_stem(lib.name());
    let names = zip_names(&plain[0]);
    assert!(names.contains(&format!("{top}/A.md")));
    assert!(!names.iter().any(|n| n.contains(".inkstead/")));
    let full = lib
        .export_item(
            "",
            ExportFormat::Zip,
            out.path(),
            &ExportOptions {
                with_history: true,
                ..Default::default()
            },
        )
        .unwrap();
    let names = zip_names(&full[0]);
    assert!(
        names
            .iter()
            .any(|n| n.starts_with(&format!("{top}/.inkstead/crdt/")))
    );
    assert!(!names.iter().any(|n| n.contains("library.json")));
    // History of another library is not taken over.
    let other = tempfile::tempdir().unwrap();
    let lib2 = Library::open(other.path()).unwrap();
    let report = lib2.import_archive(&full[0], "").unwrap();
    assert_eq!(report.issues[0].kind, ImportIssueKind::AppSettings);
    assert!(!other.path().join(&top).join(".inkstead").exists());
    assert_eq!(
        lib2.item(&format!("{top}/A.md")).unwrap().kind,
        ItemKind::Note
    );
}

#[test]
fn obsidian_vault_keeps_links_and_reports_the_rest() {
    let vault = tempfile::tempdir().unwrap();
    let v = vault.path().join("My Vault");
    write(&v, ".obsidian/app.json", b"{}");
    write(
        &v,
        ".obsidian/community-plugins.json",
        br#"["dataview", "obsidian-git"]"#,
    );
    write(&v, ".trash/old.md", b"old");
    write(
        &v,
        "Ideas.md",
        b"# Ideas\n\n[[Projects/Plan]] [[Plan|the plan]] ![[photo.png]] [[Missing]]\n",
    );
    write(
        &v,
        "Projects/Plan.md",
        b"# Plan\n\nBack to [[Ideas]] and [x](../Ideas.md#Top).\n",
    );
    write(&v, "attachments/photo.png", b"png");
    write(&v, "Board.canvas", b"{}");
    #[cfg(unix)]
    std::os::unix::fs::symlink("/etc/hosts", v.join("hosts.md")).unwrap();

    let dir = tempfile::tempdir().unwrap();
    // A note named like one in the vault, which would win for bare links.
    write(dir.path(), "Ideas.md", b"# Mine\n");
    write(dir.path(), "Imports/keep.md", b"x");
    let lib = Library::open(dir.path()).unwrap();
    let before = hashes(&v);
    let report = lib.import_folder(&v, "Imports").unwrap();
    assert_eq!(hashes(&v), before, "the vault is not changed");
    assert_eq!(report.source, ImportSource::Obsidian);
    assert_eq!(report.folder, "Imports/My Vault");
    assert_eq!((report.notes, report.files, report.folders), (2, 2, 2));
    assert_eq!(report.plugins, vec!["dataview", "obsidian-git"]);
    assert_eq!(report.unresolved_links, 1);
    let kinds: Vec<_> = report
        .issues
        .iter()
        .map(|i| (i.kind, i.detail.as_str()))
        .collect();
    assert!(kinds.contains(&(ImportIssueKind::UnresolvedLink, "Missing")));
    assert!(kinds.contains(&(ImportIssueKind::AppSettings, "")));
    assert!(kinds.contains(&(ImportIssueKind::Trash, "")));
    #[cfg(unix)]
    assert!(kinds.contains(&(ImportIssueKind::UnsafePath, "")));
    // `[[Ideas]]` would now reach the library's own Ideas.md, so it gets the
    // path; the other links still reach their notes and stay as written.
    let plan = fs::read_to_string(dir.path().join("Imports/My Vault/Projects/Plan.md")).unwrap();
    assert_eq!(
        plan,
        "# Plan\n\nBack to [[Imports/My Vault/Ideas]] and [x](../Ideas.md#Top).\n"
    );
    assert_eq!(report.relinked, 1);
    let ideas = lib.open_note("Imports/My Vault/Ideas.md").unwrap();
    assert!(
        ideas
            .text()
            .contains("[[Projects/Plan]] [[Plan|the plan]] ![[photo.png]]")
    );
    assert!(!dir.path().join("Imports/My Vault/.obsidian").exists());
    assert_eq!(
        lib.item("Imports/My Vault/Board.canvas").unwrap().kind,
        ItemKind::File
    );
    // Backlinks resolve in the library.
    let resolved = lib
        .resolve_link(
            "Imports/My Vault/Ideas",
            "Imports/My Vault/Projects/Plan.md",
        )
        .unwrap();
    assert_eq!(resolved.as_deref(), Some("Imports/My Vault/Ideas.md"));

    // The library cannot import itself.
    assert!(lib.import_folder(dir.path(), "").is_err());
    assert!(lib.import_folder(&dir.path().join("Imports"), "").is_err());
}

#[test]
fn zipped_vault_and_unsafe_entries() {
    let src = tempfile::tempdir().unwrap();
    let path = src.path().join("Vault export.zip");
    let mut zip = zip::ZipWriter::new(fs::File::create(&path).unwrap());
    let o = zip::write::SimpleFileOptions::default();
    for (name, body) in [
        (".obsidian/app.json", "{}"),
        ("Note.md", "# Note\n![[pic.png]]\n"),
        ("pic.png", "png"),
        ("../evil.md", "x"),
        ("/abs.md", "x"),
        ("a/../../up.md", "x"),
        ("__MACOSX/._Note.md", "x"),
    ] {
        zip.start_file(name, o).unwrap();
        zip.write_all(body.as_bytes()).unwrap();
    }
    zip.add_symlink("link.md", "/etc/passwd", o).unwrap();
    zip.finish().unwrap();

    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let report = lib.import_archive(&path, "").unwrap();
    assert_eq!(report.source, ImportSource::Obsidian);
    assert_eq!(report.folder, "Vault export");
    assert_eq!((report.notes, report.files), (1, 1));
    let unsafe_count = report
        .issues
        .iter()
        .filter(|i| i.kind == ImportIssueKind::UnsafePath)
        .count();
    assert_eq!(unsafe_count, 4);
    assert!(!dir.path().join("evil.md").exists());
    assert!(!dir.path().join("up.md").exists());
    assert!(!dir.path().join("Vault export/link.md").exists());
    assert_eq!(report.unresolved_links, 0);
}

#[test]
fn zip_bomb_and_broken_archives_leave_nothing() {
    let src = tempfile::tempdir().unwrap();
    let bomb = src.path().join("bomb.zip");
    let mut zip = zip::ZipWriter::new(fs::File::create(&bomb).unwrap());
    let o = zip::write::SimpleFileOptions::default()
        .compression_method(zip::CompressionMethod::Deflated);
    zip.start_file("zeros.bin", o).unwrap();
    let block = vec![0u8; 1 << 20];
    for _ in 0..200 {
        zip.write_all(&block).unwrap();
    }
    zip.finish().unwrap();
    let broken = src.path().join("broken.zip");
    fs::write(&broken, b"not a zip").unwrap();

    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    assert!(lib.import_archive(&bomb, "").is_err());
    assert!(lib.import_archive(&broken, "").is_err());
    assert!(
        lib.list_folder("", SortOrder::default())
            .unwrap()
            .is_empty()
    );
    let tmp = dir.path().join(".inkstead/import-tmp");
    assert_eq!(fs::read_dir(&tmp).map(|d| d.count()).unwrap_or(0), 0);
}

#[test]
fn imported_obsidian_note_links_resolve_render_and_backlink() {
    let vault = tempfile::tempdir().unwrap();
    let v = vault.path().join("SyntheticVault");
    write(&v, ".obsidian/app.json", b"{}");
    write(
        &v,
        "Source.md",
        b"# Source\n\n[[Target]]\n\n[[Target|alias]]\n\n[Target](Target.md)\n",
    );
    write(&v, "Target.md", b"# Target\n\nDestination content.\n");

    let dir = tempfile::tempdir().unwrap();
    let cache = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    // Attach the SQLite index and reindex just like Android/Apple do at startup.
    lib.attach_index(cache.path()).unwrap();
    lib.reindex().unwrap();
    let report = lib.import_folder(&v, "").unwrap();
    assert_eq!(report.source, ImportSource::Obsidian);
    assert_eq!(report.folder, "SyntheticVault");
    assert_eq!(report.notes, 2);
    assert_eq!(report.unresolved_links, 0);

    let source_path = "SyntheticVault/Source.md";
    let target_path = "SyntheticVault/Target.md";
    let source = lib.open_note(source_path).unwrap();
    let text = source.text();

    let html = lib.markdown_html(&text, source_path).unwrap();
    let html_themed = lib
        .markdown_html_themed(&text, source_path, "light")
        .unwrap();

    let expected_href = "href=\"inkstead://open?path=SyntheticVault%2FTarget.md\"";
    assert_eq!(
        html.matches(expected_href).count(),
        3,
        "expected all 3 links to resolve to Target.md in markdown_html, got:\n{html}"
    );
    assert_eq!(
        html_themed.matches(expected_href).count(),
        3,
        "expected all 3 links to resolve to Target.md in markdown_html_themed, got:\n{html_themed}"
    );
    assert!(
        !html.contains("unresolved"),
        "unexpected unresolved link:\n{html}"
    );
    assert!(!html.contains("create="), "unexpected create link:\n{html}");

    assert_eq!(
        lib.resolve_link("Target", source_path).unwrap().as_deref(),
        Some(target_path)
    );
    assert_eq!(
        lib.resolve_link("Target|alias", source_path)
            .unwrap()
            .as_deref(),
        Some(target_path)
    );
    assert_eq!(
        lib.resolve_link("Target.md", source_path)
            .unwrap()
            .as_deref(),
        Some(target_path)
    );

    let back = lib.backlinks(target_path).unwrap();
    assert!(
        back.iter().any(|r| r.source_path == source_path),
        "expected Source.md in Target.md backlinks, got: {back:?}"
    );
    assert_eq!(
        back.len(),
        3,
        "expected all 3 link lines in backlinks: {back:?}"
    );

    // Verify spaces, URL-encoding, CRLF, subfolders, and collision with an existing root note.
    let vault2 = tempfile::tempdir().unwrap();
    let v2 = vault2.path().join("My Vault");
    write(&v2, ".obsidian/app.json", b"{}");
    write(
        &v2,
        "Sub/Source.md",
        b"# Source\r\n\r\n[[Target Note]]\r\n\r\n[[Target Note|alias]]\r\n\r\n[Target](Target%20Note.md)\r\n\r\n[Rel](../Target%20Note.md)\r\n",
    );
    write(&v2, "Target Note.md", b"# Target Note\r\n\r\nBody.\r\n");

    write(dir.path(), "Target Note.md", b"# Root Target\n");
    lib.create_folder("", "Imports").unwrap();
    lib.reindex().unwrap();

    let report2 = lib.import_folder(&v2, "Imports").unwrap();
    assert_eq!(report2.source, ImportSource::Obsidian);
    assert_eq!(report2.folder, "Imports/My Vault");
    assert_eq!(report2.unresolved_links, 0);

    let src2 = "Imports/My Vault/Sub/Source.md";
    let dst2 = "Imports/My Vault/Target Note.md";
    let text2 = lib.open_note(src2).unwrap().text();
    let html2 = lib.markdown_html_themed(&text2, src2, "light").unwrap();
    let expected2 = "href=\"inkstead://open?path=Imports%2FMy%20Vault%2FTarget%20Note.md\"";
    assert_eq!(
        html2.matches(expected2).count(),
        4,
        "expected all 4 links to resolve to imported Target Note.md, got:\n{html2}"
    );
    let back2 = lib.backlinks(dst2).unwrap();
    assert_eq!(
        back2.len(),
        4,
        "expected all 4 link lines in backlinks: {back2:?}"
    );
    assert!(back2.iter().all(|r| r.source_path == src2));
}
