// SPDX-License-Identifier: GPL-3.0-or-later

//! The PDF export as the HarmonyOS app asks for it (src/pdf_options.rs), on the host: the library itself needs
//! HarmonyOS to link N-API.

#[path = "../src/pdf_options.rs"]
mod pdf_options;

use inkstead_core::pdf::notebook::PdfOptions;
use inkstead_core::{LayerId, Library, NotebookId, PageId};
use pdf_options::{PdfSwitches, chosen, plain};

fn switches(on: [bool; 5]) -> PdfSwitches {
    PdfSwitches {
        tape: on[0],
        template: on[1],
        bookmarks: on[2],
        links: on[3],
        recognized_text: on[4],
    }
}

fn on(o: &PdfOptions) -> [bool; 5] {
    [o.tape, o.template, o.bookmarks, o.links, o.recognized_text]
}

#[test]
fn every_option_reaches_the_core() {
    let page = PageId::generate();
    let (pages, layers) = ([page.to_string()], ["l-main".to_owned()]);
    for i in 0..5 {
        let mut want = [false; 5];
        want[i] = true;
        let o = chosen(&pages, &layers, switches(want)).unwrap();
        assert_eq!(on(&o), want);
        assert_eq!(o.pages, [page.clone()]);
        assert_eq!(o.layers, [LayerId::main()]);
    }
    // The old call: the template and the bookmarks, as before there were options.
    let o = plain(&pages, &layers, true).unwrap();
    assert_eq!(on(&o), [true, true, true, false, false]);
    assert_eq!((o.pages, o.layers), (vec![page], vec![LayerId::main()]));

    let wrong = ["../page".to_owned()];
    assert!(plain(&wrong, &[], false).is_err());
    assert!(plain(&[], &wrong, false).is_err());
    assert!(chosen(&wrong, &[], switches([true; 5])).is_err());
    assert!(chosen(&[], &wrong, switches([true; 5])).is_err());
}

/// The old call and the options, to the file: no private name or path in it.
#[test]
fn exports_have_links_only_when_asked_and_never_private_ones() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let summary = lib.create_notebook("Links").unwrap();
    let shared = lib
        .open_notebook_shared(&NotebookId::parse(&summary.id).unwrap())
        .unwrap();
    let book = shared.lock().unwrap();
    let first = book.pages()[0].id.clone();
    let second = book.insert_page(1, "blank").unwrap().id;
    let editor = book.open_editor(&first).unwrap();
    {
        let mut ed = editor.lock().unwrap();
        let page_link = format!("[[School/Therapy.ink#page={second}]]");
        let targets = [
            "HTTPS://example.org/a",
            page_link.as_str(),
            "[[School/Therapy]]",
            "file:///Users/me/Therapy.pdf",
            "JavaScript:app.alert('Therapy')",
            "https://example.org/\\nTherapy",
        ];
        for (i, target) in targets.iter().enumerate() {
            let y = 50 + i * 50;
            ed.add_object(&format!(
                r#"{{"type":"link","x":50,"y":{y},"w":200,"h":30,"link":"{target}"}}"#
            ))
            .unwrap();
        }
        ed.save().unwrap();
    }
    let links = |options: PdfOptions| {
        let pdf = book.pdf_bytes(&options).unwrap();
        let text = String::from_utf8_lossy(&pdf).into_owned();
        for private in ["Therapy", "School", "Users", "file:", "Script:"] {
            assert!(!text.contains(private), "{private}");
        }
        let count = |what: &str| text.matches(what).count();
        (count("/Subtype /Link"), count("/URI ("), count("/Dest ["))
    };
    let all = |links| switches([true, true, true, links, true]);
    assert_eq!(links(plain(&[], &[], true).unwrap()), (0, 0, 0));
    assert_eq!(links(chosen(&[], &[], all(false)).unwrap()), (0, 0, 0));
    assert_eq!(links(chosen(&[], &[], all(true)).unwrap()), (2, 1, 1));
    let only = [first.to_string()];
    assert_eq!(links(chosen(&only, &[], all(true)).unwrap()), (1, 1, 0));
}
