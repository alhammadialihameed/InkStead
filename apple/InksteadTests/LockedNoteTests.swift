// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The quick note while locked (UI-26) is limited to that note: what it shows, where it saves, and what its text view
/// can do.
@MainActor
final class LockedNoteTests: XCTestCase {
    private let suite = "LockedNoteTests"
    private var defaults: UserDefaults!
    private var windows: [UIWindow] = []

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        windows.forEach { $0.isHidden = true }
        windows = []
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    // MARK: A small library that can fail

    /// One document. As in the core, it keeps its path after its file was deleted.
    private final class Doc {
        var path: String
        var text: String
        init(_ path: String, _ text: String) { self.path = path; self.text = text }
    }

    private final class Disk {
        var docs: [String: Doc] = [:]
        var data: [String: Data] = [:]
        var made = 0
        var failsSave = false
        var failsMake = false

        func add(_ path: String, _ text: String) {
            docs[path] = Doc(path, text)
            data[path] = Data(text.utf8)
        }

        func text(_ path: String) -> String? { data[path].map { String(decoding: $0, as: UTF8.self) } }
    }

    private final class Note: NoteBackend {
        let doc: Doc, disk: Disk
        init(_ doc: Doc, _ disk: Disk) { self.doc = doc; self.disk = disk }
        var path: String { doc.path }
        var title: String { LibraryPath.stem(doc.path) }
        func text() -> String { doc.text }
        func replace(start: Int, length: Int, with text: String) throws {
            doc.text = (doc.text as NSString).replacingCharacters(in: NSRange(location: start, length: length), with: text)
        }
        func setText(_ text: String) throws { doc.text = text }
        func undo() throws -> Bool { false }
        func redo() throws -> Bool { false }
        func canUndo() -> Bool { false }
        func canRedo() -> Bool { false }
        func save() throws {
            if disk.failsSave { throw LockedNoteProblem() }
            disk.data[doc.path] = Data(doc.text.utf8)
        }
        func takeRemoteEdits() -> [RemoteTextEdit] { [] }
    }

    private func entry(_ path: String, kind: EntryKind = .note) -> LibraryEntry {
        LibraryEntry(path: path, name: LibraryPath.stem(path), kind: kind, parent: LibraryPath.parent(path),
                     modifiedMs: 0, createdMs: 0, size: 0, childCount: 0)
    }

    private func files(_ disk: Disk) -> LockedNoteFiles {
        LockedNoteFiles(open: { path in
            guard let doc = disk.docs[path] else { throw LockedNoteProblem() }
            return Note(doc, disk)
        }, data: { disk.data[$0] }, make: {
            if disk.failsMake { throw LockedNoteProblem() }
            disk.made += 1
            let path = "Inbox/New \(disk.made).md"
            disk.add(path, "# New \(disk.made)\n")
            return self.entry(path)
        })
    }

    private let path = "Inbox/Quick.md"
    private let start = "# Quick\n"

    private func library() -> Disk {
        let disk = Disk()
        disk.add(path, start)
        disk.add("Open me.md", "# Open me\n")
        disk.add("Secret.md", "# Secret\nCANARY-TEXT")
        return disk
    }

    private func lockedController(quickCapture: Bool = true) -> AppLockController {
        defaults.set(AppLockRules.json(AppLockValue(on: true, afterMinutes: 0, quickCapture: quickCapture)), forKey: AppLockRules.key)
        return AppLockController(defaults: defaults)
    }

    // MARK: Which note shows

    func testOnlyANewTypedNoteShows() throws {
        let disk = library()
        XCTAssertNoThrow(try LockedNoteModel(entry: entry(path), files: files(disk)))
        XCTAssertThrowsError(try LockedNoteModel(entry: entry("Secret.md"), files: files(disk)), "a note with text showed")
        XCTAssertThrowsError(try LockedNoteModel(entry: entry(path, kind: .notebook), files: files(disk)))
        XCTAssertThrowsError(try LockedNoteModel(entry: entry("Gone.md"), files: files(disk)))
    }

    func testTheLockAndItsSettingAreCheckedEachTime() async {
        let disk = library()
        XCTAssertFalse(lockedController(quickCapture: false).showCapture(entry(path), files: files(disk)))

        let controller = lockedController()
        XCTAssertFalse(controller.showCapture(entry("Secret.md"), files: files(disk)))
        XCTAssertNil(controller.capture)
        XCTAssertFalse(controller.showCapture(entry(path, kind: .notebook), files: files(disk)))
        XCTAssertNil(controller.capture)
        XCTAssertTrue(controller.showCapture(entry(path), files: files(disk)))
        controller.closeCapture()
        XCTAssertTrue(controller.isLocked)

        UserDefaults.standard.set(true, forKey: "applock.fakeAuth")
        await controller.unlock()
        UserDefaults.standard.removeObject(forKey: "applock.fakeAuth")
        XCTAssertFalse(controller.isLocked)
        XCTAssertFalse(controller.showCapture(entry(path), files: files(disk)), "over an unlocked app")
    }

    // MARK: Saving

    func testDoneSavesAndGoesBackToTheLock() {
        let disk = library(), controller = lockedController()
        XCTAssertTrue(controller.showCapture(entry(path), files: files(disk)))
        controller.capture?.edited(start + "Milk [[Secret]]")
        controller.closeCapture()
        XCTAssertNil(controller.capture)
        XCTAssertTrue(controller.isLocked)
        XCTAssertEqual(disk.text(path), start + "Milk [[Secret]]")
        XCTAssertEqual(disk.text("Secret.md"), "# Secret\nCANARY-TEXT")
        XCTAssertEqual(disk.made, 0)
    }

    func testItSavesWhenTheAppLeavesAndWhenItEnds() throws {
        for name in [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification,
                     UIApplication.willTerminateNotification] {
            let disk = library(), center = NotificationCenter()
            let model = try LockedNoteModel(entry: entry(path), files: files(disk), center: center)
            model.edited(start + "Milk")
            XCTAssertEqual(disk.text(path), start)
            // Not to the app's own observers.
            center.post(name: name, object: nil)
            XCTAssertEqual(disk.text(path), start + "Milk", name.rawValue)
        }
    }

    func testAFailedSaveKeepsTheTextAndCanBeTriedAgain() {
        let disk = library(), controller = lockedController()
        XCTAssertTrue(controller.showCapture(entry(path), files: files(disk)))
        disk.failsSave = true
        controller.capture?.edited(start + "Milk")
        controller.closeCapture()
        XCTAssertEqual(controller.capture?.failed, true, "it closed without saving")
        XCTAssertEqual(controller.capture?.text, start + "Milk")
        disk.failsSave = false
        controller.closeCapture()
        XCTAssertNil(controller.capture)
        XCTAssertEqual(disk.text(path), start + "Milk")
        XCTAssertEqual(disk.made, 0, "the same note is tried again")
    }

    /// Done twice goes back to the lock without saving: Unlock stays in reach, nothing shows the text, also not a new
    /// quick note, and it's saved once that works.
    func testANoteThatCannotBeSavedIsKeptAndNeverShownAgain() {
        let disk = library(), controller = lockedController()
        XCTAssertTrue(controller.showCapture(entry(path), files: files(disk)))
        disk.failsSave = true
        controller.capture?.edited(start + "First")
        controller.closeCapture()
        controller.closeCapture()
        XCTAssertNil(controller.capture)
        XCTAssertEqual(disk.text(path), start)

        disk.add("Inbox/Second.md", "# Second\n")
        XCTAssertTrue(controller.showCapture(entry("Inbox/Second.md"), files: files(disk)))
        XCTAssertEqual(controller.capture?.text, "# Second\n")
        disk.failsSave = false
        controller.closeCapture()
        XCTAssertEqual(disk.text(path), start + "First")
        XCTAssertEqual(disk.text("Inbox/Second.md"), "# Second\n")
    }

    func testASecondCaptureSavesTheFirstAndDoesNotShowIt() {
        let disk = library(), controller = lockedController()
        XCTAssertTrue(controller.showCapture(entry(path), files: files(disk)))
        controller.capture?.edited(start + "First")
        disk.add("Inbox/Second.md", "# Second\n")
        XCTAssertTrue(controller.showCapture(entry("Inbox/Second.md"), files: files(disk)))
        XCTAssertEqual(controller.capture?.text, "# Second\n")
        XCTAssertEqual(disk.text(path), start + "First")
    }

    // MARK: Another note, or a changed one

    /// Another note has its name, also one that is as new as this one was: it's never changed or shown.
    func testANoteWithTheSameNameIsNeverOverwritten() throws {
        for other in ["# Secret\nCANARY-TEXT", start] {
            let disk = library()
            let model = try LockedNoteModel(entry: entry(path), files: files(disk))
            disk.add(path, other)
            model.edited(start + "Mine")
            XCTAssertTrue(model.save())
            XCTAssertEqual(disk.text(path), other)
            XCTAssertEqual(disk.docs[path]?.text, other)
            XCTAssertEqual(disk.text("Inbox/New 1.md"), start + "Mine")
            XCTAssertEqual(model.text, start + "Mine")
            XCTAssertTrue(model.movedToNewNote)
        }
    }

    func testADeletedNoteIsNotMadeAgain() throws {
        let disk = library()
        let model = try LockedNoteModel(entry: entry(path), files: files(disk))
        disk.docs[path] = nil
        disk.data[path] = nil
        model.edited(start + "Mine")
        XCTAssertTrue(model.save())
        XCTAssertNil(disk.data[path])
        XCTAssertEqual(disk.text("Inbox/New 1.md"), start + "Mine")
    }

    /// Changed in its file, or in the app's open note (another device or window).
    func testAChangeMadeSomewhereElseIsKept() throws {
        let inFile = library()
        let first = try LockedNoteModel(entry: entry(path), files: files(inFile))
        inFile.data[path] = Data("# Quick\nTheirs".utf8)
        first.edited(start + "Mine")
        XCTAssertTrue(first.save())
        XCTAssertEqual(inFile.text(path), "# Quick\nTheirs")
        XCTAssertEqual(inFile.text("Inbox/New 1.md"), start + "Mine")

        let inNote = library()
        let second = try LockedNoteModel(entry: entry(path), files: files(inNote))
        inNote.docs[path]?.text = "# Quick\nTheirs"
        second.edited(start + "Mine")
        XCTAssertTrue(second.save())
        XCTAssertEqual(inNote.docs[path]?.text, "# Quick\nTheirs")
        XCTAssertEqual(second.text, start + "Mine")
        XCTAssertEqual(inNote.text("Inbox/New 1.md"), start + "Mine")
    }

    /// A moved note is still the same note.
    func testAMovedNoteIsSavedWhereItIs() throws {
        let disk = library()
        let model = try LockedNoteModel(entry: entry(path), files: files(disk))
        let doc = try XCTUnwrap(disk.docs.removeValue(forKey: path))
        doc.path = "Work/Quick.md"
        disk.docs[doc.path] = doc
        disk.data[doc.path] = disk.data.removeValue(forKey: path)
        model.edited(start + "Mine")
        XCTAssertTrue(model.save())
        XCTAssertNil(disk.data[path])
        XCTAssertEqual(disk.text("Work/Quick.md"), start + "Mine")
        XCTAssertEqual(disk.made, 0)
    }

    func testWhenNoNewNoteCanBeMadeTheTextStays() throws {
        let disk = library()
        let model = try LockedNoteModel(entry: entry(path), files: files(disk))
        disk.add(path, "# Secret\nCANARY-TEXT")
        disk.failsMake = true
        model.edited(start + "Mine")
        XCTAssertFalse(model.save())
        XCTAssertTrue(model.failed)
        XCTAssertEqual(model.text, start + "Mine")
        XCTAssertEqual(disk.text(path), "# Secret\nCANARY-TEXT")
        disk.failsMake = false
        XCTAssertTrue(model.save())
        XCTAssertEqual(disk.text("Inbox/New 1.md"), start + "Mine")
    }

    /// The same with the app's own library code and its stub: the note it makes shows and saves.
    func testTheAppsLibraryWorksWithIt() throws {
        let library = StubLibraryBackend()
        let made = try library.quickCapture(kind: "note", via: "test")
        let model = try LockedNoteModel(entry: made, files: LockedNoteFiles(library: library))
        let text = model.text + "Milk"
        model.edited(text)
        XCTAssertTrue(model.save())
        XCTAssertFalse(model.movedToNewNote)
        XCTAssertEqual(try library.openNote(made.path).text(), text)
        // Now it has text, so it doesn't show over the lock again.
        XCTAssertThrowsError(try LockedNoteModel(entry: made, files: LockedNoteFiles(library: library)))
    }

    // MARK: The text view

    private func find<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
        if let found = view as? T { return found }
        return view.subviews.lazy.compactMap { self.find(type, in: $0) }.first
    }

    /// What the lock shows for a quick note has one text view, limited to typing.
    func testTheTextViewIsLimitedToTyping() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.session.role == .windowApplication })
        let disk = library()
        let model = try LockedNoteModel(entry: entry(path), files: files(disk))
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: LockedNoteView(model: model) {}.inkThemed())
        window.makeKeyAndVisible()
        windows.append(window)
        window.layoutIfNeeded()
        var found: LockedNoteTextView?
        for _ in 0..<20 where found == nil {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            found = find(LockedNoteTextView.self, in: window)
        }
        let view = try XCTUnwrap(found, "no text view")
        view.text = start + "Milk [[Secret]] https://example.com"
        view.selectedRange = NSRange(location: 0, length: 5)
        for name in ["cut:", "copy:", "_lookup:", "_define:", "_translate:", "_share:", "find:", "findAndReplace:",
                     "useSelectionForFind:", "captureTextFromCamera:", "showWritingTools:", "toggleBoldface:"] {
            XCTAssertFalse(view.canPerformAction(Selector((name)), withSender: nil), name)
        }
        // The control: these are only limited by what the text view itself allows.
        XCTAssertTrue(view.canPerformAction(#selector(UIResponderStandardEditActions.selectAll(_:)), withSender: nil))
        XCTAssertEqual(view.writingToolsBehavior, .none)
        XCTAssertEqual(view.dataDetectorTypes, [])
        XCTAssertFalse(view.isFindInteractionEnabled)
        XCTAssertNotEqual(view.textDragInteraction?.isEnabled, true)
        XCTAssertNotNil(view.textDropDelegate)
    }
}
