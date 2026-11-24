// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// Sticky notes on the iPad and iPhone (docs/spec/tools/sticky-notes.md): Insert puts a yellow
/// 60 mm note (T1), typing goes into the note (T2), a tap opens a folded note and a tap elsewhere
/// folds it back (T4), and VoiceOver reads the first line and whether it is folded (T8).
final class StickyNoteTests: XCTestCase {
    private var folder: URL!
    private var library: LibraryBackend!
    private var model: NotebookEditorModel!
    private var canvas: InkCanvasView!
    private var window: UIWindow!
    private let appearance = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground)

    override func setUpWithError() throws {
        StickySettings.startFolded = false
        StickySettings.lastColor = StickyNote.colors[0]
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-sticky-\(UUID().uuidString)", isDirectory: true)
        library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let id = try library.createNotebook(title: "Physics lab").id
        model = try NotebookEditorModel(library: library, notebookID: id)
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 1032, height: 1376)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 1376))
        }
        canvas = InkCanvasView(frame: window.bounds)
        window.addSubview(canvas)
        model.attach(canvas, appearance: appearance)
        canvas.layoutIfNeeded()
        window.isHidden = false
    }

    override func tearDownWithError() throws {
        window.isHidden = true
        StickySettings.startFolded = false
        try? FileManager.default.removeItem(at: folder)
    }

    private func current(_ id: String) -> InkObject? { canvas.pageView.object(id) }

    func testInsertPutsAYellowNoteWhereTapped() throws {
        let note = try XCTUnwrap(model.insertStickyNote(at: CGPoint(x: 300, y: 400)))
        XCTAssertTrue(note.isSticky)
        let info = try XCTUnwrap(StickyNote(note))
        XCTAssertEqual(info.color, "#FFE9A8FF", "yellow at first")
        XCTAssertFalse(info.folded)
        XCTAssertEqual(CGFloat(note.w), StickyNote.side, accuracy: 0.5)
        XCTAssertEqual(CGFloat(note.x) + StickyNote.side / 2, 300, accuracy: 0.5, "centered where tapped")
        // The last color used is the next default; "start folded" folds new notes.
        model.setStickyColor([note.id], color: StickyNote.colors[2])
        StickySettings.startFolded = true
        let next = try XCTUnwrap(model.insertStickyNote())
        let nextInfo = try XCTUnwrap(StickyNote(next))
        XCTAssertEqual(nextInfo.color, StickyNote.colors[2])
        XCTAssertTrue(nextInfo.folded)
    }

    func testTypingGoesIntoTheNote() throws {
        let note = try XCTUnwrap(model.insertStickyNote())
        model.textEdited(note.id, cell: nil, range: NSRange(location: 0, length: 0), text: "Ask Dr. Lewis:\ndoes air drag change T?")
        let typed = try XCTUnwrap(current(note.id).flatMap(StickyNote.init))
        XCTAssertEqual(typed.text, "Ask Dr. Lewis:\ndoes air drag change T?")
        XCTAssertEqual(typed.firstLine, "Ask Dr. Lewis:")
    }

    func testATapOpensAFoldedNoteAndATapOutsideFoldsIt() throws {
        StickySettings.startFolded = true
        let note = try XCTUnwrap(model.insertStickyNote())
        XCTAssertEqual(StickyNote(note)?.folded, true)
        XCTAssertTrue(model.stickyTap(objects: [note]), "a tap opens it")
        XCTAssertEqual(current(note.id).flatMap(StickyNote.init)?.folded, false)
        XCTAssertFalse(model.stickyTap(objects: []), "a tap elsewhere does nothing else")
        XCTAssertEqual(current(note.id).flatMap(StickyNote.init)?.folded, true, "and folds it back")
        // A note opened another way stays open.
        let open = try XCTUnwrap(current(note.id))
        model.setStickyFolded(open, folded: false)
        _ = model.stickyTap(objects: [])
        XCTAssertEqual(current(note.id).flatMap(StickyNote.init)?.folded, false)
    }

    /// A finger double tap on an open note types in it (T2): the note must not take the first tap
    /// for itself (#193), or the double tap never sees the touches. A folded note opens on a tap.
    func testAnOpenNoteLeavesItsTapsToTheDoubleTap() throws {
        let note = try XCTUnwrap(model.insertStickyNote(at: CGPoint(x: 300, y: 400)))
        let center = CGPoint(x: CGFloat(note.x) + StickyNote.side / 2, y: CGFloat(note.y) + StickyNote.side / 2)
        XCTAssertFalse(canvas.pageView.hasTapTarget(at: center), "an open note took the tap")
        XCTAssertTrue(model.canvasDoubleTap(at: center), "a double tap did not start typing")
        XCTAssertEqual(canvas.editingObjectID, note.id)
        canvas.endTextEditing()
        let open = try XCTUnwrap(current(note.id))
        model.setStickyFolded(open, folded: true)
        let corner = CGPoint(x: CGFloat(note.x) + 5, y: CGFloat(note.y) + 5)
        XCTAssertTrue(canvas.pageView.hasTapTarget(at: corner), "a folded note is a tap target")
    }

    /// A finger tap that is no object's still goes through the editor's tap (#423 made open notes no
    /// tap target): on another open note, or on paper, it folds back the note a tap opened (T4).
    func testAFingerTapOnPaperOrAnotherOpenNoteFoldsBackTheNoteATapOpened() throws {
        StickySettings.startFolded = true
        let opened = try XCTUnwrap(model.insertStickyNote(at: CGPoint(x: 200, y: 300)))
        XCTAssertTrue(model.stickyTap(objects: [opened]), "a tap opens the folded note")
        XCTAssertEqual(current(opened.id).flatMap(StickyNote.init)?.folded, false)
        StickySettings.startFolded = false
        let other = try XCTUnwrap(model.insertStickyNote(at: CGPoint(x: 500, y: 700)))
        let center = CGPoint(x: CGFloat(other.x) + StickyNote.side / 2, y: CGFloat(other.y) + StickyNote.side / 2)
        XCTAssertFalse(canvas.pageView.hasTapTarget(at: center), "an open note is no tap target")
        canvas.pageView.paperTap(at: center)
        XCTAssertEqual(current(opened.id).flatMap(StickyNote.init)?.folded, true, "the note a tap opened stayed open")
        XCTAssertEqual(current(other.id).flatMap(StickyNote.init)?.folded, false, "the tapped note folded")
    }

    func testVoiceOverReadsTheFirstLineAndFolded() throws {
        let note = try XCTUnwrap(model.insertStickyNote())
        model.textEdited(note.id, cell: nil, range: NSRange(location: 0, length: 0), text: "## Bring scales\nand a ruler")
        var info = try XCTUnwrap(current(note.id).flatMap(StickyNote.init))
        XCTAssertEqual(info.firstLine, "Bring scales")
        XCTAssertEqual(info.accessibilityLabel, CanvasL10n.format("Sticky note: %@, open", "Bring scales"))
        info.folded = true
        XCTAssertEqual(info.accessibilityLabel, CanvasL10n.format("Sticky note: %@, folded", "Bring scales"))
        let shown = StickyNote.shownRect(note, folded: true)
        XCTAssertEqual(shown.width, StickyNote.foldedSide, accuracy: 0.01)
    }
}
