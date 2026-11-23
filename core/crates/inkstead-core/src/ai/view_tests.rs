// SPDX-License-Identifier: GPL-3.0-or-later

//! AUD-23: note views as Markdown files next to the note.

use std::sync::Arc;

use super::Assistant;
use super::config::{EngineConfig, EngineKind};
use super::double::{TestModel, first_sentence, passages_in};
use super::model::{AiError, Cancel};
use super::plan::Decision;
use super::switches::AiSwitch;
use super::views::{
    ViewKind, ViewSpec, ViewsSettings, action_items, owners_of, should_update, view_callout,
    views_folder,
};
use crate::library::Library;
use crate::tree::SortOrder;

const NOTE: &str = "# Cells\n\n## Nucleus\n\nThe nucleus holds the genetic material. It controls growth.\n\n## Energy\n\nMitochondria make energy for the cell. Ana must bring the microscope on Friday.\n";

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
fn a_view_is_a_markdown_file_next_to_the_note() {
    let (_d, lib, a, path) = setup();
    assert_eq!(path, "Biology/Cells.md");
    let before = read(&lib, &path);
    let view = make(&a, &path, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    assert_eq!(view, "Biology/Cells.views/Key points.md");
    let text = read(&lib, &view);
    assert!(text.starts_with("---\nview: key-points\nmade: "), "{text}");
    assert!(text.contains("\nfrom: "));
    assert!(text.contains("\nengine: test\n"));
    assert!(text.contains("# Key points\n"));
    assert!(
        text.contains("The nucleus holds the genetic material [[Biology/Cells#Nucleus|"),
        "{text}"
    );
    // The note itself is never changed.
    assert_eq!(read(&lib, &path), before);
}

#[test]
fn every_built_in_view_is_made() {
    let (_d, lib, a, path) = setup();
    for kind in ViewKind::ALL {
        let view = make(&a, &path, &ViewSpec::BuiltIn(kind));
        let text = read(&lib, &view);
        assert!(
            text.contains(&format!("view: {}", kind.as_str())),
            "{kind:?}"
        );
        assert!(text.contains(&format!("# {}", kind.file_name())));
    }
    let views = a.views_of(&path).unwrap();
    assert_eq!(views.len(), ViewKind::ALL.len());
    assert_eq!(views[0].view, "overview");
    assert_eq!(views.last().unwrap().view, "study-guide");
    assert!(views.iter().all(|v| !v.out_of_date));
}

#[test]
fn the_mind_map_keeps_its_diagram_clean() {
    let (_d, lib, a, path) = setup();
    let view = make(&a, &path, &ViewSpec::BuiltIn(ViewKind::MindMap));
    let text = read(&lib, &view);
    let fence = text.split("```").nth(1).unwrap();
    assert!(fence.starts_with("mermaid\nmindmap\n"));
    assert!(!fence.contains("[["), "{fence}");
    assert!(
        text.split("```")
            .nth(2)
            .unwrap()
            .contains("[[Biology/Cells#")
    );
}

#[test]
fn a_changed_note_makes_its_views_out_of_date() {
    let (_d, lib, a, path) = setup();
    make(&a, &path, &ViewSpec::BuiltIn(ViewKind::Overview));
    assert!(!a.views_of(&path).unwrap()[0].out_of_date);
    let note = lib.open_note(&path).unwrap();
    note.set_text(&format!("{NOTE}\nRibosomes build proteins.\n"));
    note.save().unwrap();
    assert!(a.views_of(&path).unwrap()[0].out_of_date);
    // Updating replaces the file: the later one wins.
    make(&a, &path, &ViewSpec::BuiltIn(ViewKind::Overview));
    let views = a.views_of(&path).unwrap();
    assert_eq!(views.len(), 1);
    assert!(!views[0].out_of_date);
}

#[test]
fn the_library_list_hides_a_notes_views() {
    let (_d, lib, a, path) = setup();
    make(&a, &path, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    let names: Vec<String> = lib
        .list_folder("Biology", SortOrder::default())
        .unwrap()
        .into_iter()
        .map(|i| i.path)
        .collect();
    assert_eq!(names, ["Biology/Cells.md"]);
    // Still in the tree, so it syncs like any folder.
    assert!(lib.item("Biology/Cells.views").is_ok());
    assert!(lib.item("Biology/Cells.views/Key points.md").is_ok());
    // Without its note the folder shows again.
    lib.create_folder("Biology", "Lonely.views").unwrap();
    let names: Vec<String> = lib
        .list_folder("Biology", SortOrder::default())
        .unwrap()
        .into_iter()
        .map(|i| i.path)
        .collect();
    assert!(names.contains(&"Biology/Lonely.views".to_owned()));
}

#[test]
fn own_views_are_templates_with_an_instruction() {
    let (_d, lib, a, path) = setup();
    let spec = a
        .save_custom_view("Formulas", "List every formula with what each letter means")
        .unwrap();
    let file = lib.root().join(".inkstead/ai/views/Formulas.md");
    let template = std::fs::read_to_string(&file).unwrap();
    assert!(template.contains("instruction: \"List every formula"));
    assert!(a.view_specs().contains(&spec));
    let view = make(&a, &path, &spec);
    assert_eq!(view, "Biology/Cells.views/Formulas.md");
    assert!(read(&lib, &view).contains("view: custom"));
    // A template put there by hand counts too.
    std::fs::write(
        lib.root().join(".inkstead/ai/views/Dates.md"),
        "---\ninstruction: List the dates\n---\n",
    )
    .unwrap();
    assert!(a.custom_views().iter().any(|v| v.name() == "Dates"));
    assert!(a.save_custom_view("Key points", "x").is_err());
    assert!(a.save_custom_view("a/b", "x").is_err());
    assert!(a.save_custom_view("Empty", "  ").is_err());
    a.remove_custom_view("Formulas").unwrap();
    assert!(!file.exists());
    assert!(!a.custom_views().iter().any(|v| v.name() == "Formulas"));
}

#[test]
fn views_are_made_on_this_device_only() {
    let (_d, _lib, a, path) = setup();
    let external = EngineConfig {
        engine: EngineKind::OwnServer,
        name: "Home".into(),
        base_url: "http://127.0.0.1:9/v1".into(),
        model: "m".into(),
        adapter: String::new(),
        pictures: false,
    };
    a.set_engine_config(Some(super::config::Feature::NoteViews), Some(&external))
        .unwrap();
    assert!(matches!(
        a.prepare_view(&path, &ViewSpec::BuiltIn(ViewKind::Overview)),
        Err(AiError::Blocked(_))
    ));
}

#[test]
fn views_need_their_switch() {
    let (_d, _lib, a, path) = setup();
    a.set_feature_switch(AiSwitch::NoteViews, false).unwrap();
    assert!(
        a.prepare_view(&path, &ViewSpec::BuiltIn(ViewKind::Overview))
            .is_err()
    );
    a.set_feature_switch(AiSwitch::NoteViews, true).unwrap();
    let plan = a
        .prepare_view(&path, &ViewSpec::BuiltIn(ViewKind::Overview))
        .unwrap();
    let outcome = a
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    a.set_ai_enabled(false).unwrap();
    assert!(a.save_view(&plan, &outcome).is_err());
}

#[test]
fn settings_helpers_and_copy() {
    let (_d, _lib, a, _) = setup();
    assert_eq!(a.views_settings(), ViewsSettings::default());
    assert!(a.views_settings().keep_up_to_date);
    a.set_views_settings(&ViewsSettings {
        keep_up_to_date: false,
        defaults: vec!["key-points".into(), "nonsense".into()],
    })
    .unwrap();
    assert_eq!(a.views_settings().defaults, ["key-points"]);
    assert!(should_update(true, 500, 61_000, false));
    assert!(!should_update(true, 500, 30_000, false));
    assert!(!should_update(false, 500, 61_000, true));
    assert!(!should_update(true, 25_000, 61_000, false));
    assert!(should_update(true, 25_000, 61_000, true));
    assert_eq!(
        view_callout("Key points", "- One [[A|1]]\n\n- Two"),
        "> [!note] Key points\n> - One [[A|1]]\n>\n> - Two\n"
    );
    assert_eq!(
        action_items(
            "# Action items\n- [ ] Bring the microscope [[Biology/Cells#Energy|2]]\n- Not a task\n"
        ),
        ["Bring the microscope"]
    );
    assert_eq!(views_folder("Biology/Cells.md"), "Biology/Cells.views");
    assert_eq!(views_folder("Lab.ink"), "Lab.views");
    assert_eq!(views_folder("Lecture.m4a"), "Lecture.m4a.views");
    assert_eq!(
        owners_of("Lecture.m4a.views"),
        [
            "Lecture.m4a.md",
            "Lecture.m4a.md.age",
            "Lecture.m4a.ink",
            "Lecture.m4a"
        ]
    );
    assert!(owners_of("Plain").is_empty());
}

#[test]
fn the_test_double_answers_from_the_passages() {
    let block =
        "[1] (Cells)\nThe nucleus holds DNA. More.\n\n[2] (Cells)\nMitochondria make energy.\n";
    assert_eq!(
        passages_in(block),
        [
            (1, "The nucleus holds DNA. More.".to_owned()),
            (2, "Mitochondria make energy.".to_owned())
        ]
    );
    assert_eq!(
        first_sentence("The nucleus holds DNA. More."),
        "The nucleus holds DNA"
    );
    let _ = TestModel;
}

#[test]
fn stale_views_update_by_themselves_when_the_note_is_quiet() {
    let (_d, lib, a, path) = setup();
    make(&a, &path, &ViewSpec::BuiltIn(ViewKind::KeyPoints));
    let spec = a.save_custom_view("Formulas", "List the formulas").unwrap();
    make(&a, &path, &spec);
    let note = lib.open_note(&path).unwrap();
    note.set_text(&format!("{NOTE}\nRibosomes build proteins.\n"));
    note.save().unwrap();
    assert!(a.views_of(&path).unwrap().iter().all(|v| v.out_of_date));
    // Not quiet long enough: nothing yet.
    assert_eq!(
        a.update_stale_views(&path, 30_000, false, &Cancel::new())
            .unwrap(),
        0
    );
    assert_eq!(
        a.update_stale_views(&path, 61_000, false, &Cancel::new())
            .unwrap(),
        2
    );
    assert!(a.views_of(&path).unwrap().iter().all(|v| !v.out_of_date));
    let text = read(&lib, "Biology/Cells.views/Key points.md");
    let version = a.note_version(&path).unwrap();
    assert!(text.contains(&format!("from: {version}")), "{text}");
    // Up to date now: nothing to do.
    assert_eq!(
        a.update_stale_views(&path, 61_000, false, &Cancel::new())
            .unwrap(),
        0
    );
    // The setting off: views stay as they are.
    note.set_text(&format!("{NOTE}\nGolgi packs proteins.\n"));
    note.save().unwrap();
    a.set_views_settings(&ViewsSettings {
        keep_up_to_date: false,
        defaults: Vec::new(),
    })
    .unwrap();
    assert_eq!(
        a.update_stale_views(&path, 61_000, true, &Cancel::new())
            .unwrap(),
        0
    );
    assert!(a.views_of(&path).unwrap().iter().all(|v| v.out_of_date));
}
