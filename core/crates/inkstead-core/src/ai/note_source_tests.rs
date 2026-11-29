// SPDX-License-Identifier: GPL-3.0-or-later

//! Flow 14 (S5): the sources of a note's views and the legend of a view.

use std::collections::HashMap;
use std::sync::{Arc, Mutex};

use super::Assistant;
use super::model::{AiError, Cancel};
use super::note_sources::{NoteSourceKind, sources_folder, strip_web_pictures};
use super::plan::Decision;
use super::views::{ViewKind, ViewSpec, body_of};
use crate::Result;
use crate::document::webnote::{Fetched, PageFetcher};
use crate::library::Library;

const NOTE: &str = "# Cells\n\n## Nucleus\n\nThe nucleus holds the genetic material. It controls growth.\n\n## Energy\n\nMitochondria make energy for the cell.\n";
const NEWS: &[u8] = include_bytes!("../document/fixtures/web/news.html");
const URL: &str = "https://dailylab.example/science/cells";

struct Pages {
    pages: HashMap<String, Vec<u8>>,
    asked: Mutex<Vec<String>>,
}

impl Pages {
    fn news() -> Pages {
        Pages {
            pages: HashMap::from([(URL.to_owned(), NEWS.to_vec())]),
            asked: Mutex::default(),
        }
    }

    fn asked(&self) -> Vec<String> {
        self.asked.lock().unwrap().clone()
    }
}

impl PageFetcher for Pages {
    fn get(&self, url: &str, _max: usize) -> Result<Fetched> {
        self.asked.lock().unwrap().push(url.to_owned());
        match self.pages.get(url) {
            Some(b) => Ok(Fetched {
                bytes: b.clone(),
                content_type: "text/html; charset=utf-8".into(),
                url: url.to_owned(),
            }),
            None => Err(crate::Error::InvalidArgument("network: HTTP 404".into())),
        }
    }
}

fn setup() -> (tempfile::TempDir, Arc<Library>, Assistant, String) {
    let dir = tempfile::tempdir().unwrap();
    let lib = Arc::new(Library::open(dir.path()).unwrap());
    lib.create_folder("", "Biology").unwrap();
    let item = lib.create_note("Biology", "Cells").unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text(NOTE);
    note.save().unwrap();
    let a = Assistant::new(Arc::clone(&lib));
    a.use_test_model().unwrap();
    a.set_ai_enabled(true).unwrap();
    (dir, lib, a, item.path)
}

fn make(a: &Assistant, path: &str, spec: &ViewSpec) -> String {
    let plan = a.prepare_view(path, spec).unwrap();
    let outcome = a
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    a.save_view(&plan, &outcome).unwrap()
}

fn read(lib: &Library, path: &str) -> String {
    std::fs::read_to_string(crate::paths::fs_path(lib.root(), path)).unwrap()
}

#[test]
fn a_note_is_its_own_source() {
    let (_d, _lib, a, path) = setup();
    let list = a.note_sources(&path).unwrap();
    assert_eq!(list.len(), 1);
    assert_eq!(list[0].id, "note");
    assert_eq!(list[0].kind, NoteSourceKind::Note);
    assert_eq!(list[0].kind.as_str(), "note");
    assert_eq!(list[0].title, "Cells");
    assert_eq!(list[0].path, path);
    assert_eq!(list[0].url, None);
}

#[test]
fn a_notebook_has_a_source_per_page() {
    let (_d, lib, a, _) = setup();
    let item = lib.create_notebook_in("Biology", "Lab").unwrap();
    let id = crate::ids::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap();
    let first = {
        let book = lib.open_notebook_shared(&id).unwrap();
        let b = super::lock(&book);
        b.pages()[0].id.as_str().to_owned()
    };
    let list = a.note_sources(&item.path).unwrap();
    assert_eq!(list[0].id, format!("page:{first}"));
    assert_eq!(list[0].kind, NoteSourceKind::Page);
    assert_eq!(list[0].title, "Page 1");
    assert_eq!(list[0].page_id.as_deref(), Some(first.as_str()));
    assert_eq!(list[0].path, item.path);
}

#[test]
fn a_folder_has_no_sources() {
    let (_d, _lib, a, _) = setup();
    assert!(matches!(
        a.note_sources("Biology"),
        Err(AiError::Invalid(_))
    ));
}

#[test]
fn a_web_page_is_kept_with_the_views_as_text() {
    let (_d, lib, a, path) = setup();
    let web = Pages::news();
    let source = a.add_web_source(&path, URL, &web).unwrap();
    assert_eq!(source.kind, NoteSourceKind::Web);
    assert_eq!(source.title, "How cells make energy");
    assert_eq!(source.url.as_deref(), Some(URL));
    assert_eq!(source.id, "web:How cells make energy");
    assert!(
        source
            .path
            .starts_with(&format!("{}/", sources_folder(&path))),
        "{}",
        source.path
    );
    assert_eq!(sources_folder(&path), "Biology/Cells.views/Sources");
    let text = read(&lib, &source.path);
    assert!(
        text.starts_with(&format!("---\nsource: {URL}\nadded: ")),
        "{text}"
    );
    assert!(text.contains("# How cells make energy\n"), "{text}");
    assert!(text.contains("mitochondria"), "{text}");
    // Text only: no picture is fetched or linked.
    assert!(!text.contains("mito.png"), "{text}");
    assert_eq!(web.asked(), vec![URL.to_owned()]);
    // The note itself is not changed.
    assert_eq!(read(&lib, &path), NOTE);

    let list = a.note_sources(&path).unwrap();
    assert_eq!(list.len(), 2);
    assert_eq!(list[1], source);
}

#[test]
fn the_same_page_twice_is_one_source() {
    let (_d, _lib, a, path) = setup();
    let web = Pages::news();
    let first = a.add_web_source(&path, URL, &web).unwrap();
    let again = a.add_web_source(&path, &format!(" {URL} "), &web).unwrap();
    assert_eq!(first, again);
    assert_eq!(web.asked().len(), 1);
    assert_eq!(a.note_sources(&path).unwrap().len(), 2);
}

#[test]
fn only_public_addresses_are_fetched() {
    let (_d, _lib, a, path) = setup();
    let web = Pages::news();
    for url in [
        "http://localhost/x",
        "http://192.168.1.4/",
        "file:///etc/hosts",
    ] {
        assert!(a.add_web_source(&path, url, &web).is_err(), "{url}");
    }
    assert!(web.asked().is_empty());
    assert_eq!(a.note_sources(&path).unwrap().len(), 1);
}

#[test]
fn a_page_that_is_not_there_adds_nothing() {
    let (_d, lib, a, path) = setup();
    let web = Pages::news();
    assert!(
        a.add_web_source(&path, "https://dailylab.example/gone", &web)
            .is_err()
    );
    assert!(lib.item(&sources_folder(&path)).is_err());
}

#[test]
fn a_web_source_is_removed_but_the_note_is_not() {
    let (_d, lib, a, path) = setup();
    let source = a.add_web_source(&path, URL, &Pages::news()).unwrap();
    assert!(matches!(
        a.remove_source(&path, "note"),
        Err(AiError::Invalid(_))
    ));
    assert!(matches!(
        a.remove_source(&path, "web:Nothing"),
        Err(AiError::Invalid(_))
    ));
    a.remove_source(&path, &source.id).unwrap();
    assert!(lib.item(&source.path).is_err());
    assert_eq!(a.note_sources(&path).unwrap().len(), 1);
    assert_eq!(read(&lib, &path), NOTE);
}

#[test]
fn a_view_reads_its_web_sources_too() {
    let (_d, lib, a, path) = setup();
    let before = make(&a, &path, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    assert!(!a.views_of(&path).unwrap()[0].out_of_date);
    let source = a.add_web_source(&path, URL, &Pages::news()).unwrap();
    // Adding a source changes what the view is made from.
    assert!(a.views_of(&path).unwrap()[0].out_of_date);

    let plan = a
        .prepare_view(&path, &ViewSpec::BuiltIn(ViewKind::KeyPoints))
        .unwrap();
    let web: Vec<_> = plan
        .items
        .iter()
        .filter(|i| i.path == source.path)
        .collect();
    assert!(!web.is_empty());
    assert!(
        web.iter()
            .all(|i| i.label.starts_with("How cells make energy"))
    );
    let ns: Vec<u32> = plan.items.iter().map(|i| i.n).collect();
    assert_eq!(
        ns,
        (1..=u32::try_from(ns.len()).unwrap()).collect::<Vec<_>>()
    );

    let view = make(&a, &path, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    assert_eq!(view, before);
    let text = read(&lib, &view);
    assert!(
        text.contains("[[Biology/Cells.views/Sources/How cells make energy"),
        "{text}"
    );
    // The Sources folder is not a view.
    let views = a.views_of(&path).unwrap();
    assert_eq!(views.len(), 1);
    assert!(!views[0].out_of_date);
}

#[test]
fn a_view_keeps_its_legend_and_the_numbers_per_line() {
    let (_d, lib, a, path) = setup();
    let view = make(&a, &path, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    let text = read(&lib, &view);
    // The legend is the view's own numbering: 1, 2, 3… in order of first use, even though
    // the note's title section (passage 1 of the plan) has nothing to cite.
    assert!(
        text.contains("\nengine: test\nsources: [{\"n\":1,"),
        "{text}"
    );

    let s = a.view_sources(&view).unwrap();
    assert!(!s.legend.is_empty());
    assert_eq!(s.legend[0].path, path);
    assert!(s.legend[0].title.starts_with("Cells"), "{:?}", s.legend);
    assert!(!s.lines.is_empty());
    let body: Vec<&str> = body_of(&text).lines().collect();
    assert_eq!(body[0], "# Key points");
    let mut cited: Vec<u32> = Vec::new();
    for l in &s.lines {
        let line = body[l.line as usize];
        for n in &l.refs {
            assert!(line.contains(&format!("|{n}]]")), "{line}");
            assert!(s.legend.iter().any(|x| x.n == *n));
            cited.push(*n);
        }
    }
    // Exactly the cited numbers, 1 to the last with no gaps, each once.
    cited.sort_unstable();
    cited.dedup();
    let legend: Vec<u32> = s.legend.iter().map(|x| x.n).collect();
    assert_eq!(legend, cited);
    assert_eq!(
        legend,
        (1..=u32::try_from(legend.len()).unwrap()).collect::<Vec<_>>()
    );
}

fn item(n: u32, heading: &str) -> super::plan::PlanItem {
    super::plan::PlanItem {
        id: format!("p{n}"),
        n,
        path: "Biology/Cells.md".into(),
        kind: super::sources::SourceKind::Note,
        anchor: super::sources::Anchor::Line {
            line: n,
            heading: Some(heading.into()),
        },
        label: format!("Cells › {heading}"),
        text: String::new(),
        tokens: 1,
        included: true,
    }
}

#[test]
fn a_view_numbers_its_sources_in_order_of_first_use() {
    let sources = [item(2, "Nucleus"), item(3, "Energy"), item(5, "Cycle")];
    let (text, cited) = super::views::renumber_refs(
        "- Energy [3] and more [3]\n- Nucleus [2]\n```mermaid\n  a [5]\n```\n- Gone [9], cycle [5]",
        &sources,
    );
    assert_eq!(
        text,
        "- Energy [1] and more [1]\n- Nucleus [2]\n```mermaid\n  a [5]\n```\n- Gone [9], cycle [3]"
    );
    let got: Vec<(u32, &str)> = cited.iter().map(|s| (s.n, s.label.as_str())).collect();
    assert_eq!(
        got,
        vec![
            (1, "Cells › Energy"),
            (2, "Cells › Nucleus"),
            (3, "Cells › Cycle")
        ]
    );
    // The links follow the new numbers; numbers in code and that cite nothing go.
    let linked = super::views::link_refs(&text, &cited);
    assert_eq!(
        linked,
        "- Energy [[Biology/Cells#Energy|1]] and more [[Biology/Cells#Energy|1]]\n- Nucleus [[Biology/Cells#Nucleus|2]]\n```mermaid\n  a \n```\n- Gone , cycle [[Biology/Cells#Cycle|3]]"
    );
}

#[test]
fn an_older_view_without_a_legend_still_loads() {
    let (_d, lib, a, path) = setup();
    let item = lib.create_folder("Biology", "Cells.views").unwrap();
    let old = lib.create_note(&item.path, "Key points").unwrap();
    let note = lib.open_note(&old.path).unwrap();
    note.set_text(
        "---\nview: key-points\nmade: 2026-11-01\nfrom: 0011\nengine: test\n---\n# Key points\n\n- The nucleus [[Biology/Cells#Nucleus|1]]\n- Energy [[Biology/Cells#Energy|2]] and again [[Biology/Cells#Nucleus|1]]\n",
    );
    note.save().unwrap();

    let views = a.views_of(&path).unwrap();
    assert_eq!(views.len(), 1);
    assert_eq!(views[0].view, "key-points");
    assert!(views[0].out_of_date);

    let s = a.view_sources(&old.path).unwrap();
    let ns: Vec<u32> = s.legend.iter().map(|x| x.n).collect();
    assert_eq!(ns, vec![1, 2]);
    assert_eq!(s.legend[0].path, path);
    assert_eq!(s.legend[0].title, "Cells");
    assert_eq!(s.legend[0].page_id, None);
    assert_eq!(s.lines.len(), 2);
    assert_eq!(s.lines[0].line, 2);
    assert_eq!(s.lines[0].refs, vec![1]);
    assert_eq!(s.lines[1].refs, vec![2, 1]);
}

#[test]
fn a_link_to_a_page_gives_its_page_id() {
    let (_d, lib, a, _) = setup();
    let book = lib.create_notebook_in("Biology", "Lab").unwrap();
    let item = lib.create_folder("Biology", "Lab.views").unwrap();
    let v = lib.create_note(&item.path, "Overview").unwrap();
    let note = lib.open_note(&v.path).unwrap();
    note.set_text(&format!(
        "---\nview: overview\n---\n# Overview\n\n- Osmosis [[{}#p-abc|1]]\n",
        book.path
    ));
    note.save().unwrap();
    let s = a.view_sources(&v.path).unwrap();
    assert_eq!(s.legend[0].path, book.path);
    assert_eq!(s.legend[0].page_id.as_deref(), Some("p-abc"));
}

#[test]
fn numbers_in_a_diagram_are_not_lines_of_the_legend() {
    let (_d, lib, a, _) = setup();
    let item = lib.create_folder("Biology", "Cells.views").unwrap();
    let v = lib.create_note(&item.path, "Mind map").unwrap();
    let note = lib.open_note(&v.path).unwrap();
    note.set_text("---\nview: mind-map\n---\n# Mind map\n\n```mermaid\nmindmap\n  [[x|1]]\n```\n- Cells [[Biology/Cells|1]]\n");
    note.save().unwrap();
    let s = a.view_sources(&v.path).unwrap();
    assert_eq!(s.lines.len(), 1);
    assert_eq!(s.lines[0].line, 6);
}

#[test]
fn pictures_from_the_web_are_left_out() {
    assert_eq!(
        strip_web_pictures(
            "A ![cell](https://x.example/c.png) and ![b](_media/b.png) [link](https://y)."
        ),
        "A  and ![b](_media/b.png) [link](https://y)."
    );
    assert_eq!(strip_web_pictures("no ![ end"), "no ![ end");
    assert_eq!(
        strip_web_pictures("x ![A mitochondrion](<https://d.example/m.png>) y"),
        "x  y"
    );
}

#[test]
fn the_body_follows_the_properties() {
    assert_eq!(body_of("---\na: 1\n---\n# T\n"), "# T\n");
    assert_eq!(body_of("# T\n"), "# T\n");
    assert_eq!(body_of("---\nnever closed\n"), "---\nnever closed\n");
}

// Copy to notes, and "Page N changed".

fn write_page_text(lib: &Library, book: &str, index: usize, text: &str) -> String {
    let item = lib.item(book).unwrap();
    let id = crate::ids::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap();
    let book = lib.open_notebook_shared(&id).unwrap();
    let (dir, page) = {
        let b = super::lock(&book);
        (b.dir(), b.pages()[index].id.clone())
    };
    let words: Vec<serde_json::Value> = text
        .split_whitespace()
        .enumerate()
        .map(|(i, w)| {
            let x = 10.0 + 60.0 * i as f64;
            serde_json::json!({"text": w, "conf": 0.9, "bbox": [x, 10.0, x + 50.0, 30.0], "line": 0})
        })
        .collect();
    std::fs::write(
        crate::recognize::files::text_path(&dir, &page),
        serde_json::json!({"format": "inkstead-text/1", "engine": "apple-vision", "engineVersion": "3", "lang": ["en"], "inkHash": text, "words": words}).to_string(),
    )
    .unwrap();
    page.as_str().to_owned()
}

fn notebook(lib: &Library) -> (String, crate::ids::NotebookId) {
    let item = lib.create_notebook_in("Biology", "Lab").unwrap();
    let id = crate::ids::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap();
    (item.path, id)
}

fn page_count(lib: &Library, id: &crate::ids::NotebookId) -> usize {
    let book = lib.open_notebook_shared(id).unwrap();
    super::lock(&book).pages().len()
}

#[test]
fn copy_to_a_note_appends_a_callout_as_one_undo_step() {
    let (_d, lib, a, path) = setup();
    let view = make(&a, &path, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    let other = lib.create_note("Biology", "Summary").unwrap();
    let note = lib.open_note(&other.path).unwrap();
    note.set_text("My summary");
    note.save().unwrap();

    let done = a.copy_view_to_note(&view, &other.path, None, None).unwrap();
    assert!(done.is_none());
    let text = note.text();
    assert!(
        text.starts_with("My summary\n\n> [!note] Key points\n> - "),
        "{text}"
    );
    assert!(!text.contains("view: key-points"), "{text}");
    assert!(!text.contains("> # Key points"), "{text}");
    assert_eq!(read(&lib, &other.path), text);
    assert!(note.undo());
    assert_eq!(note.text(), "My summary");

    a.copy_view_to_note(&view, &other.path, None, Some("Only this"))
        .unwrap();
    assert_eq!(
        note.text(),
        "My summary\n\n> [!note] Key points\n> Only this\n"
    );
}

#[test]
fn copy_to_a_notebook_without_a_page_adds_a_last_page() {
    let (_d, lib, a, path) = setup();
    let view = make(&a, &path, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    let (book, id) = notebook(&lib);
    let before = page_count(&lib, &id);
    let copy = a
        .copy_view_to_note(&view, &book, None, None)
        .unwrap()
        .unwrap();
    assert!(copy.new_page);
    assert_eq!(page_count(&lib, &id), before + 1);
    let shared = lib.open_notebook_shared(&id).unwrap();
    let last = super::lock(&shared)
        .pages()
        .last()
        .unwrap()
        .id
        .as_str()
        .to_owned();
    assert_eq!(copy.page_id, last);
    assert_eq!(copy.change.added_objects.len(), 1);
    let json = &copy.change.added_objects[0].json;
    assert!(json.contains("[!note] Key points"), "{json}");
    assert!(json.contains("\"type\":\"text\""), "{json}");
}

#[test]
fn copy_to_a_page_puts_the_box_on_that_page() {
    let (_d, lib, a, path) = setup();
    let view = make(&a, &path, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    let (book, id) = notebook(&lib);
    let shared = lib.open_notebook_shared(&id).unwrap();
    let first = super::lock(&shared).pages()[0].id.as_str().to_owned();
    let before = page_count(&lib, &id);
    let copy = a
        .copy_view_to_note(&view, &book, Some(&first), Some("- One point"))
        .unwrap()
        .unwrap();
    assert!(!copy.new_page);
    assert_eq!(copy.page_id, first);
    assert_eq!(page_count(&lib, &id), before);
    assert!(copy.change.added_objects[0].json.contains("> - One point"));
    // A folder takes no copy.
    assert!(matches!(
        a.copy_view_to_note(&view, "Biology", None, None),
        Err(AiError::Invalid(_))
    ));
}

#[test]
fn a_notebook_view_says_which_page_changed() {
    let (_d, lib, a, _) = setup();
    let (book, id) = notebook(&lib);
    let p1 = write_page_text(&lib, &book, 0, "Osmosis moves water across membranes");
    let view = make(&a, &book, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    let text = read(&lib, &view);
    assert!(
        text.contains(&format!("\npages: [{{\"id\":\"{p1}\",\"v\":\"")),
        "{text}"
    );
    let saved = a.views_of(&book).unwrap();
    assert_eq!(saved[0].page_versions.len(), 1);
    assert_eq!(saved[0].page_versions[0].page_id, p1);
    assert!(a.view_changes(&view).unwrap().is_empty());

    write_page_text(&lib, &book, 0, "Diffusion moves particles down a gradient");
    {
        let b = lib.open_notebook_shared(&id).unwrap();
        super::lock(&b).insert_page(usize::MAX, "").unwrap();
    }
    let changes = a.view_changes(&view).unwrap();
    let got: Vec<(u32, &str)> = changes
        .iter()
        .map(|c| (c.page_number, c.kind.as_str()))
        .collect();
    assert_eq!(got, vec![(1, "changed"), (2, "added")]);
    assert_eq!(changes[0].page_id, p1);
    assert!(a.views_of(&book).unwrap()[0].out_of_date);
}

#[test]
fn a_note_view_and_an_older_view_have_no_page_changes() {
    let (_d, lib, a, path) = setup();
    let view = make(&a, &path, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    assert!(!read(&lib, &view).contains("\npages:"));
    assert!(a.views_of(&path).unwrap()[0].page_versions.is_empty());
    assert!(a.view_changes(&view).unwrap().is_empty());
}

// Recordings and pictures as sources.

fn lab_with_text(lib: &Library) -> (String, crate::ids::NotebookId) {
    let (book, id) = notebook(lib);
    write_page_text(lib, &book, 0, "Osmosis moves water across membranes");
    (book, id)
}

#[test]
fn a_notebook_recording_is_a_source_and_its_transcript_feeds_the_view() {
    let (_d, lib, a, _) = setup();
    let (book, id) = lab_with_text(&lib);
    let src = tempfile::tempdir().unwrap();
    let aac = src.path().join("talk.aac");
    std::fs::write(&aac, include_bytes!("../../tests/fixtures/tone.aac")).unwrap();
    let rec = lib.import_recording(&id, &aac, "Lab talk").unwrap();
    let audio = format!("{book}/audio/{}", rec.file);
    let before = make(&a, &book, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    // No transcript yet: the recording is listed, the view is unchanged.
    assert!(!a.views_of(&book).unwrap()[0].out_of_date);
    let abs = crate::paths::fs_path(lib.root(), &audio);
    let (vtt, _) = crate::speech::sidecar::paths_for(&abs);
    std::fs::write(
        &vtt,
        "WEBVTT\n\n00:00:01.000 --> 00:00:04.000\nThe pendulum swings slowly back and forth.\n",
    )
    .unwrap();

    let list = a.note_sources(&book).unwrap();
    let r = list
        .iter()
        .find(|s| s.kind == NoteSourceKind::Recording)
        .unwrap();
    assert_eq!(r.kind.as_str(), "recording");
    assert_eq!(r.id, format!("recording:{audio}"));
    assert_eq!(r.title, "Lab talk");
    assert_eq!(r.path, audio);
    // The transcript changes what the view reads.
    assert!(a.views_of(&book).unwrap()[0].out_of_date);

    let plan = a
        .prepare_view(&book, &ViewSpec::BuiltIn(ViewKind::KeyPoints))
        .unwrap();
    let t = plan.items.iter().find(|i| i.path == audio).unwrap();
    assert_eq!(t.label, "Lab talk, 0:01");
    let view = make(&a, &book, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    assert_eq!(view, before);
    let text = read(&lib, &view);
    assert!(text.contains(&format!("[[{audio}#t=1|")), "{text}");
}

#[test]
fn a_picture_on_a_page_is_a_source_with_its_alt_text() {
    let (_d, lib, a, _) = setup();
    let (book, id) = lab_with_text(&lib);
    let page = {
        let b = lib.open_notebook_shared(&id).unwrap();
        let b = super::lock(&b);
        let page = b.pages()[0].id.clone();
        let editor = b.open_editor(&page).unwrap();
        let mut ed = editor.lock().unwrap();
        ed.add_object(r#"{"type":"image","src":"assets/cell.png","x":100,"y":200,"w":120,"h":80,"alt":"Mitochondria make the cell's ATP"}"#)
            .unwrap();
        ed.save().unwrap();
        page.as_str().to_owned()
    };
    let list = a.note_sources(&book).unwrap();
    let p = list
        .iter()
        .find(|s| s.kind == NoteSourceKind::Picture)
        .unwrap();
    assert_eq!(p.kind.as_str(), "picture");
    assert_eq!(p.path, format!("{book}/assets/cell.png"));
    assert_eq!(p.page_id.as_deref(), Some(page.as_str()));
    assert_eq!(p.title, "cell.png");

    let plan = a
        .prepare_view(&book, &ViewSpec::BuiltIn(ViewKind::KeyPoints))
        .unwrap();
    let item = plan
        .items
        .iter()
        .find(|i| i.text.contains("Mitochondria"))
        .unwrap();
    assert_eq!(item.path, book);
    assert!(
        matches!(&item.anchor, super::sources::Anchor::Page { page_id, .. } if *page_id == page)
    );
}

#[test]
fn a_picture_in_a_note_is_a_source() {
    let (_d, lib, a, path) = setup();
    let before = make(&a, &path, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    std::fs::create_dir_all(crate::paths::fs_path(lib.root(), "Biology/_media")).unwrap();
    std::fs::write(
        crate::paths::fs_path(lib.root(), "Biology/_media/cell.png"),
        b"\x89PNG\r\n\x1a\nfake",
    )
    .unwrap();
    let note = lib.open_note(&path).unwrap();
    note.set_text(&format!(
        "{NOTE}\n![A cell with its nucleus and mitochondria](_media/cell.png)\n"
    ));
    note.save().unwrap();
    let list = a.note_sources(&path).unwrap();
    let p = list
        .iter()
        .find(|s| s.kind == NoteSourceKind::Picture)
        .unwrap();
    assert_eq!(p.path, "Biology/_media/cell.png");
    assert_eq!(p.page_id, None);
    let plan = a
        .prepare_view(&path, &ViewSpec::BuiltIn(ViewKind::KeyPoints))
        .unwrap();
    let pic: Vec<_> = plan
        .items
        .iter()
        .filter(|i| i.kind == super::sources::SourceKind::Ocr)
        .collect();
    assert_eq!(pic.len(), 1);
    assert!(pic[0].text.contains("nucleus and mitochondria"));
    let again = make(&a, &path, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    assert_eq!(again, before);
}

#[test]
fn a_lecture_recording_with_no_notes_still_makes_a_view() {
    let (_d, lib, a, _) = setup();
    // A notebook with no handwriting at all.
    let (book, id) = notebook(&lib);
    let spec = ViewSpec::BuiltIn(ViewKind::KeyPoints);
    assert!(matches!(
        a.prepare_view(&book, &spec),
        Err(AiError::NoText(_))
    ));
    let src = tempfile::tempdir().unwrap();
    let aac = src.path().join("lecture.aac");
    std::fs::write(&aac, include_bytes!("../../tests/fixtures/tone.aac")).unwrap();
    let rec = lib.import_recording(&id, &aac, "Lecture 4").unwrap();
    let audio = format!("{book}/audio/{}", rec.file);
    // A recording without a transcript yet has nothing to read either.
    assert!(matches!(
        a.prepare_view(&book, &spec),
        Err(AiError::NoText(_))
    ));
    let (vtt, _) = crate::speech::sidecar::paths_for(&crate::paths::fs_path(lib.root(), &audio));
    std::fs::write(
        &vtt,
        "WEBVTT\n\n00:00:02.000 --> 00:00:06.000\nOsmosis moves water across a membrane.\n\n00:01:10.000 --> 00:01:14.000\nDiffusion moves particles down a gradient.\n",
    )
    .unwrap();
    let plan = a.prepare_view(&book, &spec).unwrap();
    assert!(!plan.items.is_empty());
    assert!(plan.items.iter().all(|i| i.path == audio));
    assert_eq!(plan.items[0].n, 1);
    let view = make(&a, &book, &spec);
    let text = read(&lib, &view);
    assert!(text.contains(&format!("[[{audio}#t=2|1]]")), "{text}");
}

#[test]
fn a_voice_note_recording_is_a_source() {
    let (_d, lib, a, _) = setup();
    lib.create_folder("", crate::speech::voice::VOICE_DIR)
        .unwrap();
    let audio_dir = format!(
        "{}/{}",
        crate::speech::voice::VOICE_DIR,
        crate::speech::voice::AUDIO_DIR
    );
    let audio = format!("{audio_dir}/2026-11-28 091402.m4a");
    let abs = crate::paths::fs_path(lib.root(), &audio);
    std::fs::create_dir_all(abs.parent().unwrap()).unwrap();
    std::fs::write(&abs, b"not really audio").unwrap();
    let (vtt, _) = crate::speech::sidecar::paths_for(&abs);
    std::fs::write(
        &vtt,
        "WEBVTT\n\n00:00:03.000 --> 00:00:07.000\nBring the microscope to the lab on Friday.\n",
    )
    .unwrap();
    let item = lib
        .create_note(crate::speech::voice::VOICE_DIR, "Lab day")
        .unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text("### Nov 28, 2026, 09:14\n![[audio/2026-11-28 091402.m4a]]\n");
    note.save().unwrap();

    let list = a.note_sources(&item.path).unwrap();
    let r = list
        .iter()
        .find(|s| s.kind == NoteSourceKind::Recording)
        .unwrap();
    assert_eq!(r.path, audio);
    assert_eq!(r.id, format!("recording:{audio}"));
    assert_eq!(r.title, "Recording 1");

    let plan = a
        .prepare_view(&item.path, &ViewSpec::BuiltIn(ViewKind::ActionItems))
        .unwrap();
    let t = plan.items.iter().find(|i| i.path == audio).unwrap();
    assert!(t.text.contains("microscope"));
    assert_eq!(t.label, "Recording 1, 0:03");
}
