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
    assert!(
        text.contains("\nengine: test\nsources: [{\"n\":1,"),
        "{text}"
    );

    let s = a.view_sources(&view).unwrap();
    assert!(!s.legend.is_empty());
    assert_eq!(s.legend[0].n, 1);
    assert_eq!(s.legend[0].path, path);
    assert!(s.legend[0].title.starts_with("Cells"), "{:?}", s.legend);
    assert!(!s.lines.is_empty());
    let body: Vec<&str> = body_of(&text).lines().collect();
    assert_eq!(body[0], "# Key points");
    for l in &s.lines {
        let line = body[l.line as usize];
        for n in &l.refs {
            assert!(line.contains(&format!("|{n}]]")), "{line}");
            assert!(s.legend.iter().any(|x| x.n == *n));
        }
    }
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
