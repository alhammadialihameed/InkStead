// SPDX-License-Identifier: GPL-3.0-or-later

//! The local graph of a note (M9).

use std::fs;
use std::path::Path;
use std::time::Instant;

use inkstead_core::{GraphNodeKind, GraphOptions, Library, LocalGraph, OpenOptions};

fn write(root: &Path, rel: &str, text: &str) {
    let path = root.join(rel);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(path, text).unwrap();
}

fn paths(g: &LocalGraph) -> Vec<&str> {
    g.nodes.iter().map(|n| n.path.as_str()).collect()
}

fn edges(g: &LocalGraph) -> Vec<(&str, &str, bool)> {
    g.edges
        .iter()
        .map(|e| {
            (
                g.nodes[e.from as usize].path.as_str(),
                g.nodes[e.to as usize].path.as_str(),
                e.both,
            )
        })
        .collect()
}

fn depth(depth: u32) -> GraphOptions {
    GraphOptions {
        depth,
        ..Default::default()
    }
}

/// Cells links to Membrane and to a note that doesn't exist; Lecture and
/// Membrane link to Cells; Membrane links on to Proteins, which links to
/// Amino acids.
fn biology(root: &Path) {
    write(
        root,
        "Biology/Cells.md",
        "# Cells\n#biology\nSee [[Membrane]] and [[Organelles]].\n![[cell.png]]\n",
    );
    write(
        root,
        "Biology/Membrane.md",
        "Part of [[Cells]]. Made of [[Chemistry/Proteins|proteins]].\n#biology/cells\n",
    );
    write(
        root,
        "Chemistry/Proteins.md",
        "Chains of [[Amino acids]].\n#chemistry\n",
    );
    write(root, "Chemistry/Amino acids.md", "Small.\n");
    write(root, "Notes/Lecture.md", "Today: [[Cells#Membrane]].\n");
    write(root, "Notes/Unrelated.md", "Nothing here.\n");
    write(root, "Biology/cell.png", "png");
}

#[test]
fn depth_one_shows_links_both_ways() {
    let dir = tempfile::tempdir().unwrap();
    biology(dir.path());
    let lib = Library::open(dir.path()).unwrap();
    let g = lib.local_graph("Biology/Cells.md", &depth(1)).unwrap();
    assert_eq!(
        paths(&g),
        [
            "Biology/Cells.md",
            "Biology/Membrane.md",
            "Notes/Lecture.md",
            "Organelles"
        ]
    );
    assert_eq!(g.nodes[0].depth, 0);
    assert_eq!((g.nodes[0].x, g.nodes[0].y), (0.0, 0.0));
    assert_eq!(g.nodes[0].title, "Cells");
    assert_eq!(g.nodes[3].kind, GraphNodeKind::Missing);
    assert_eq!(g.nodes[3].title, "Organelles");
    assert_eq!(
        edges(&g),
        [
            ("Biology/Cells.md", "Biology/Membrane.md", true),
            ("Notes/Lecture.md", "Biology/Cells.md", false),
            ("Biology/Cells.md", "Organelles", false),
        ]
    );
    assert_eq!(g.nodes[0].links, 3);
    assert!(!g.truncated);
    assert_eq!(g.hidden, 0);
}

#[test]
fn deeper_graphs_follow_links_of_links() {
    let dir = tempfile::tempdir().unwrap();
    biology(dir.path());
    let lib = Library::open(dir.path()).unwrap();
    let g = lib.local_graph("Biology/Cells.md", &depth(2)).unwrap();
    assert!(paths(&g).contains(&"Chemistry/Proteins.md"));
    assert!(!paths(&g).contains(&"Chemistry/Amino acids.md"));
    let g = lib.local_graph("Biology/Cells.md", &depth(3)).unwrap();
    let amino = g
        .nodes
        .iter()
        .find(|n| n.path == "Chemistry/Amino acids.md")
        .unwrap();
    assert_eq!(amino.depth, 3);
    assert!(!paths(&g).contains(&"Notes/Unrelated.md"));
    // Depth is clamped.
    assert_eq!(lib.local_graph("Biology/Cells.md", &depth(9)).unwrap(), g);
}

#[test]
fn links_between_the_outer_ring_are_shown() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(root, "Hub.md", "[[A]] [[B]]\n");
    write(root, "A.md", "[[B]]\n");
    write(root, "B.md", "\n");
    let lib = Library::open(root).unwrap();
    let g = lib.local_graph("Hub.md", &depth(1)).unwrap();
    assert!(
        edges(&g).contains(&("A.md", "B.md", false)),
        "{:?}",
        edges(&g)
    );
}

#[test]
fn filters_by_tag_folder_and_missing_notes() {
    let dir = tempfile::tempdir().unwrap();
    biology(dir.path());
    let lib = Library::open(dir.path()).unwrap();
    let all = lib.local_graph("Biology/Cells.md", &depth(3)).unwrap();
    assert_eq!(all.tags, ["biology", "biology/cells", "chemistry"]);
    assert_eq!(all.folders, ["Biology", "Chemistry", "Notes"]);

    let no_missing = lib
        .local_graph(
            "Biology/Cells.md",
            &GraphOptions {
                show_missing: false,
                ..depth(1)
            },
        )
        .unwrap();
    assert!(!paths(&no_missing).contains(&"Organelles"));

    // A tag keeps the items with it or a tag below it; the note itself
    // always stays.
    let tagged = lib
        .local_graph(
            "Biology/Cells.md",
            &GraphOptions {
                tags: vec!["#Biology".into()],
                show_missing: false,
                ..depth(3)
            },
        )
        .unwrap();
    assert_eq!(paths(&tagged), ["Biology/Cells.md", "Biology/Membrane.md"]);
    // Filters don't change what the menu offers.
    assert_eq!(tagged.tags, all.tags);

    // Items past a filtered-out item are not reached.
    let folder = lib
        .local_graph(
            "Biology/Cells.md",
            &GraphOptions {
                folders: vec!["Chemistry".into()],
                show_missing: false,
                ..depth(3)
            },
        )
        .unwrap();
    assert_eq!(paths(&folder), ["Biology/Cells.md"]);
    let folders = lib
        .local_graph(
            "Biology/Cells.md",
            &GraphOptions {
                folders: vec!["Chemistry".into(), "Biology".into()],
                show_missing: false,
                ..depth(3)
            },
        )
        .unwrap();
    assert_eq!(
        paths(&folders),
        [
            "Biology/Cells.md",
            "Biology/Membrane.md",
            "Chemistry/Proteins.md",
            "Chemistry/Amino acids.md"
        ]
    );
}

#[test]
fn the_layout_is_the_same_every_time() {
    let dir = tempfile::tempdir().unwrap();
    biology(dir.path());
    let lib = Library::open(dir.path()).unwrap();
    let a = lib.local_graph("Biology/Cells.md", &depth(3)).unwrap();
    drop(lib);
    let lib = Library::open(dir.path()).unwrap();
    let b = lib.local_graph("Biology/Cells.md", &depth(3)).unwrap();
    assert_eq!(a, b);
    // Not all on one spot.
    let spread = a
        .nodes
        .iter()
        .map(|n| n.x.abs() + n.y.abs())
        .fold(0.0f32, f32::max);
    assert!(spread > 50.0);
}

#[test]
fn notebooks_and_pdfs_are_nodes_but_pictures_are_not() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(
        root,
        "Reading.md",
        "[[paper.pdf]] and ![[photo.jpg]] and [[Sketches.ink]]\n",
    );
    write(root, "paper.pdf", "%PDF-1.4");
    write(root, "photo.jpg", "jpg");
    let lib = Library::open(root).unwrap();
    lib.create_notebook("Sketches").unwrap();
    lib.reindex().unwrap();
    let g = lib.local_graph("Reading.md", &depth(1)).unwrap();
    let kinds: Vec<(&str, GraphNodeKind)> =
        g.nodes.iter().map(|n| (n.path.as_str(), n.kind)).collect();
    assert_eq!(
        kinds,
        [
            ("Reading.md", GraphNodeKind::Note),
            ("Sketches.ink", GraphNodeKind::Notebook),
            ("paper.pdf", GraphNodeKind::File),
        ]
    );
}

#[test]
fn a_locked_note_shows_its_name_only() {
    inkstead_core::set_work_factor_for_test(10);
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(root, "Plain.md", "See [[Diary]].\n");
    write(
        root,
        "Diary.md",
        "---\ntitle: Saffron lighthouse\n---\nMeet at [[Saffron lighthouse]], see [[Plain]] and [[Hidden]].\n#secret\n",
    );
    write(root, "Hidden.md", "Only the diary links here.\n");
    let lib = Library::open_with(
        root,
        OpenOptions {
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    let diary = lib.encrypt_item("Diary.md").unwrap();
    assert_eq!(diary.path, "Diary.md.age");
    lib.lock_encryption().unwrap();
    lib.reindex().unwrap();

    let g = lib.local_graph("Plain.md", &depth(3)).unwrap();
    assert_eq!(paths(&g), ["Plain.md", "Diary.md.age"]);
    let node = &g.nodes[1];
    assert_eq!(node.title, "Diary");
    assert!(node.encrypted && node.locked);
    // Nothing the note says shows: not its links, its tags or its title.
    let all = format!("{g:?}");
    for secret in ["Saffron", "Hidden", "secret"] {
        assert!(!all.contains(secret), "{secret} leaks: {all}");
    }
    let g = lib.local_graph("Diary.md.age", &depth(1)).unwrap();
    assert_eq!(paths(&g), ["Diary.md.age", "Plain.md"]);
    assert!(g.nodes[0].locked);

    lib.unlock_encryption("correct horse battery staple")
        .unwrap();
    let g = lib.local_graph("Plain.md", &depth(2)).unwrap();
    assert_eq!(
        paths(&g),
        [
            "Plain.md",
            "Diary.md.age",
            "Hidden.md",
            "Saffron lighthouse"
        ]
    );
    assert!(g.nodes[1].encrypted && !g.nodes[1].locked);
    assert!(edges(&g).contains(&("Plain.md", "Diary.md.age", true)));
}

/// A library of `notes` notes, each linking to five others and tagged.
fn big_library(root: &Path, notes: usize) {
    for i in 0..notes {
        let mut text = format!("# Note {i}\n#topic/{}\n", i % 20);
        for k in 1..=5 {
            let j = (i * 31 + k * 977) % notes;
            text.push_str(&format!("- [[Note {j}]]\n"));
        }
        if i % 10 == 0 {
            text.push_str(&format!("- [[Missing {i}]]\n"));
        }
        write(root, &format!("Folder {}/Note {i}.md", i % 30), &text);
    }
}

#[test]
fn the_graph_stays_quick_in_a_big_library() {
    let dir = tempfile::tempdir().unwrap();
    let cache = tempfile::tempdir().unwrap();
    let notes = 4000;
    big_library(dir.path(), notes);
    let lib = Library::open(dir.path()).unwrap();
    lib.attach_index(cache.path()).unwrap();
    lib.reindex().unwrap();

    for d in 1..=3 {
        let started = Instant::now();
        let g = lib.local_graph("Folder 0/Note 0.md", &depth(d)).unwrap();
        let took = started.elapsed();
        eprintln!(
            "{notes} notes, depth {d}: {} nodes, {} edges, truncated {} in {took:?}",
            g.nodes.len(),
            g.edges.len(),
            g.truncated
        );
        assert!(g.nodes.len() <= inkstead_core::graph::DEFAULT_MAX_NODES as usize);
        assert!(g.nodes.len() > 5);
        // Generous for debug builds on a busy machine; a release build
        // takes well under a second at depth 3.
        assert!(took.as_secs_f64() < 15.0, "depth {d} took {took:?}");
    }
    let g = lib.local_graph("Folder 0/Note 0.md", &depth(3)).unwrap();
    assert!(g.truncated);
    assert!(g.hidden > 0);
}

#[test]
fn a_locked_notebook_shows_its_name_only_until_it_opens() {
    inkstead_core::set_work_factor_for_test(10);
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(root, "Reading.md", "See [[Journal.ink]].\n");
    let lib = Library::open_with(
        root,
        OpenOptions {
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    lib.create_notebook("Journal").unwrap();
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    lib.lock_notebook("Journal.ink").unwrap();
    lib.lock_notebooks().unwrap();
    lib.reindex().unwrap();
    let g = lib.local_graph("Reading.md", &depth(2)).unwrap();
    assert_eq!(paths(&g), ["Reading.md", "Journal.ink"]);
    assert!(g.nodes[1].encrypted && g.nodes[1].locked);
    assert_eq!(g.nodes[1].title, "Journal");
    lib.grant_notebook("Journal.ink").unwrap();
    let g = lib.local_graph("Reading.md", &depth(2)).unwrap();
    assert!(!g.nodes[1].locked);
}

#[test]
fn type_filters_exclude_daily_notes_handwriting_and_files() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(
        root,
        "Hub.md",
        "[[Daily notes/2026-10-25]] [[Daily notes/NotADate]] [[Regular]] [[Sketches.ink]] [[paper.pdf]] [[book.epub]] [[list.txt]] [[Unwritten]]\n",
    );
    write(root, "Daily notes/2026-10-25.md", "See [[BehindDaily]].\n");
    write(root, "BehindDaily.md", "Only linked from the daily note.\n");
    write(
        root,
        "Daily notes/NotADate.md",
        "Regular note in daily folder.\n",
    );
    write(root, "Regular.md", "Normal note.\n");
    write(root, "paper.pdf", "%PDF-1.4");
    write(root, "book.epub", "epub");
    write(root, "list.txt", "item\n");
    let lib = Library::open(root).unwrap();
    lib.create_notebook("Sketches").unwrap();
    lib.reindex().unwrap();

    // Defaults keep everything (backwards-compatible behavior).
    let all = lib.local_graph("Hub.md", &depth(2)).unwrap();
    assert!(paths(&all).contains(&"Daily notes/2026-10-25.md"));
    assert!(paths(&all).contains(&"BehindDaily.md"));
    assert!(paths(&all).contains(&"Daily notes/NotADate.md"));
    assert!(paths(&all).contains(&"Regular.md"));
    assert!(paths(&all).contains(&"Sketches.ink"));
    assert!(paths(&all).contains(&"paper.pdf"));
    assert!(paths(&all).contains(&"book.epub"));
    assert!(paths(&all).contains(&"list.txt"));
    assert!(paths(&all).contains(&"Unwritten"));

    // Excluding daily notes hides the daily note, its edges, and any orphan
    // only reachable through it, while keeping non-daily notes in the same folder.
    let no_daily = lib
        .local_graph(
            "Hub.md",
            &GraphOptions {
                show_daily_notes: false,
                ..depth(2)
            },
        )
        .unwrap();
    assert!(!paths(&no_daily).contains(&"Daily notes/2026-10-25.md"));
    assert!(!paths(&no_daily).contains(&"BehindDaily.md"));
    assert!(paths(&no_daily).contains(&"Daily notes/NotADate.md"));
    assert!(paths(&no_daily).contains(&"Sketches.ink"));
    assert!(paths(&no_daily).contains(&"paper.pdf"));
    assert_eq!(no_daily.nodes[0].links as usize, no_daily.edges.len());

    // Excluding handwriting pages hides notebooks only.
    let no_ink = lib
        .local_graph(
            "Hub.md",
            &GraphOptions {
                show_handwriting_pages: false,
                ..depth(2)
            },
        )
        .unwrap();
    assert!(!paths(&no_ink).contains(&"Sketches.ink"));
    assert!(paths(&no_ink).contains(&"Daily notes/2026-10-25.md"));
    assert!(paths(&no_ink).contains(&"paper.pdf"));
    assert!(paths(&no_ink).contains(&"book.epub"));

    // Excluding PDFs and files hides PDF, EPUB and text files, keeping notebooks and notes.
    let no_files = lib
        .local_graph(
            "Hub.md",
            &GraphOptions {
                show_pdfs_and_files: false,
                ..depth(2)
            },
        )
        .unwrap();
    assert!(!paths(&no_files).contains(&"paper.pdf"));
    assert!(!paths(&no_files).contains(&"book.epub"));
    assert!(!paths(&no_files).contains(&"list.txt"));
    assert!(paths(&no_files).contains(&"Sketches.ink"));
    assert!(paths(&no_files).contains(&"Daily notes/2026-10-25.md"));
    assert!(paths(&no_files).contains(&"Regular.md"));

    // Combining all type filters + show_missing: false leaves regular notes only.
    let combined = lib
        .local_graph(
            "Hub.md",
            &GraphOptions {
                show_missing: false,
                show_daily_notes: false,
                show_handwriting_pages: false,
                show_pdfs_and_files: false,
                ..depth(2)
            },
        )
        .unwrap();
    assert_eq!(
        paths(&combined),
        ["Hub.md", "Daily notes/NotADate.md", "Regular.md"]
    );
    assert_eq!(combined.edges.len(), 2);
}

#[test]
fn focus_item_stays_visible_when_filtered_out_by_type() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    write(
        root,
        "Daily notes/2026-10-25.md",
        "[[Daily notes/2026-10-26]] [[Regular]] [[Sketches.ink]] [[paper.pdf]]\n",
    );
    write(root, "Daily notes/2026-10-26.md", "Next day.\n");
    write(root, "Regular.md", "Normal.\n");
    write(root, "paper.pdf", "%PDF-1.4");
    let lib = Library::open(root).unwrap();
    lib.create_notebook("Sketches").unwrap();
    lib.reindex().unwrap();

    // Daily note as focus stays visible even when show_daily_notes is false;
    // other daily notes are hidden.
    let g = lib
        .local_graph(
            "Daily notes/2026-10-25.md",
            &GraphOptions {
                show_daily_notes: false,
                ..depth(1)
            },
        )
        .unwrap();
    assert_eq!(g.nodes[0].path, "Daily notes/2026-10-25.md");
    assert_eq!(g.nodes[0].depth, 0);
    assert!(!paths(&g).contains(&"Daily notes/2026-10-26.md"));
    assert!(paths(&g).contains(&"Regular.md"));

    // Notebook as focus stays visible when show_handwriting_pages is false.
    let g = lib
        .local_graph(
            "Sketches.ink",
            &GraphOptions {
                show_handwriting_pages: false,
                ..depth(1)
            },
        )
        .unwrap();
    assert_eq!(g.nodes[0].path, "Sketches.ink");
    assert!(paths(&g).contains(&"Daily notes/2026-10-25.md"));

    // PDF as focus stays visible when show_pdfs_and_files is false.
    let g = lib
        .local_graph(
            "paper.pdf",
            &GraphOptions {
                show_pdfs_and_files: false,
                ..depth(1)
            },
        )
        .unwrap();
    assert_eq!(g.nodes[0].path, "paper.pdf");
    assert!(paths(&g).contains(&"Daily notes/2026-10-25.md"));
}

#[test]
fn daily_note_filter_follows_custom_daily_settings() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    lib.set_setting("daily.folder", "\"Journal\"").unwrap();
    lib.set_setting("daily.format", "\"YYYY/MM/YYYY-MM-DD\"")
        .unwrap();
    let daily = lib.daily_note("2026-11-03").unwrap();
    assert_eq!(daily.path, "Journal/2026/11/2026-11-03.md");
    let hub = lib.create_note("", "Hub").unwrap();
    let note = lib.open_note(&hub.path).unwrap();
    note.set_text("[[Journal/2026/11/2026-11-03]] [[Other]]\n");
    note.save().unwrap();
    lib.create_note("", "Other").unwrap();
    lib.reindex().unwrap();

    let shown = lib.local_graph(&hub.path, &depth(1)).unwrap();
    assert!(paths(&shown).contains(&daily.path.as_str()));

    let hidden = lib
        .local_graph(
            &hub.path,
            &GraphOptions {
                show_daily_notes: false,
                ..depth(1)
            },
        )
        .unwrap();
    assert!(!paths(&hidden).contains(&daily.path.as_str()));
    assert!(paths(&hidden).contains(&"Other.md"));
}
