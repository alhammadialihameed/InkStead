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
        /// As in the core: a document that's open again gives back the same note.
        var notes: [ObjectIdentifier: Note] = [:]

        func note(_ doc: Doc) -> Note {
            if let open = notes[ObjectIdentifier(doc)] { return open }
            let open = Note(doc, self)
            notes[ObjectIdentifier(doc)] = open
            return open
        }

        func add(_ path: String, _ text: String) {
            docs[path] = Doc(path, text)
            data[path] = Data(text.utf8)
        }

        func text(_ path: String) -> String? { data[path].map { String(decoding: $0, as: UTF8.self) } }
    }

    private final class Note: NoteBackend {
        let doc: Doc
        unowned let disk: Disk
        /// Edits from another device, waiting as in the core until the note's editor takes them.
        var waitingEdits: [RemoteTextEdit] = []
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
        func takeRemoteEdits() -> [RemoteTextEdit] {
            defer { waitingEdits = [] }
            return waitingEdits
        }
        func hasRemoteEdits() -> Bool { !waitingEdits.isEmpty }
    }

    private func entry(_ path: String, kind: EntryKind = .note) -> LibraryEntry {
        LibraryEntry(path: path, name: LibraryPath.stem(path), kind: kind, parent: LibraryPath.parent(path),
                     modifiedMs: 0, createdMs: 0, size: 0, childCount: 0)
    }

    private func files(_ disk: Disk) -> LockedNoteFiles {
        LockedNoteFiles(open: { path in
            guard let doc = disk.docs[path] else { throw LockedNoteProblem() }
            return disk.note(doc)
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

    private func lockedController(quickCapture: Bool = true, afterMinutes: Int = 0) -> AppLockController {
        defaults.set(AppLockRules.json(AppLockValue(on: true, afterMinutes: afterMinutes, quickCapture: quickCapture)),
                     forKey: AppLockRules.key)
        return AppLockController(defaults: defaults)
    }

    // MARK: Encrypted notes

    /// An encrypted quick note changed elsewhere before Done: its sealed bytes on disk show the change, so the text
    /// goes to a new note instead of over the other change.
    @MainActor
    func testAnEncryptedNoteChangedElsewhereIsNotWrittenOver() throws {
        let disk = Disk()
        let secret = "Inbox/Quick.md.age"
        disk.add(secret, start)
        let base = files(disk)
        // As in the core: opening it again gives back the note that's open, with its own text, so only the sealed
        // bytes on disk can show a change made elsewhere.
        let encrypted = LockedNoteFiles(open: base.open, fileURL: { URL(fileURLWithPath: "/made-up/" + $0) }, make: base.make,
                                        read: { url in disk.data[String(url.path(percentEncoded: false).dropFirst("/made-up/".count))] })
        let model = try LockedNoteModel(entry: entry(secret), files: encrypted, center: NotificationCenter())
        // Another device's save: new sealed bytes; the open note's text is the same as before.
        disk.data[secret] = Data("made-up sealed bytes 2".utf8)
        XCTAssertTrue(try encrypted.open(secret) as AnyObject === encrypted.open(secret) as AnyObject)
        XCTAssertEqual(try encrypted.open(secret).text(), start)
        model.edited("# Quick\nmade-up typed text")
        XCTAssertTrue(model.save())
        XCTAssertEqual(disk.data[secret], Data("made-up sealed bytes 2".utf8), "the encrypted note was written over")
        XCTAssertTrue(model.movedToNewNote)
    }

    /// An edit from another device that waits in the open note, with the file not yet written: the text goes to a new
    /// note, and the waiting edit stays for the note's editor.
    @MainActor
    func testAnEncryptedNoteWithAnEditWaitingFromElsewhereIsNotWrittenOver() throws {
        let disk = Disk()
        let secret = "Inbox/Quick.md.age"
        disk.add(secret, start)
        let encrypted = encryptedFiles(disk)
        let model = try LockedNoteModel(entry: entry(secret), files: encrypted, center: NotificationCenter())
        let sealed = disk.data[secret]
        let open = try XCTUnwrap(try encrypted.open(secret) as? Note)
        open.waitingEdits = [RemoteTextEdit(start: start.utf16.count, length: 0, text: "made-up edit from elsewhere")]
        model.edited("# Quick\nmade-up typed text")
        XCTAssertTrue(model.save())
        XCTAssertEqual(disk.data[secret], sealed, "the encrypted note was written over")
        XCTAssertEqual(open.text(), start)
        XCTAssertTrue(model.movedToNewNote)
        XCTAssertEqual(open.waitingEdits.count, 1, "the waiting edit was taken")
    }

    /// The sealed bytes can't be read any more: that counts as changed, so nothing is written over.
    @MainActor
    func testAnEncryptedNoteThatCantBeReadIsNotWrittenOver() throws {
        let disk = Disk()
        let secret = "Inbox/Quick.md.age"
        disk.add(secret, start)
        var unreadable = false
        let base = files(disk)
        let encrypted = LockedNoteFiles(open: base.open, fileURL: { URL(fileURLWithPath: "/made-up/" + $0) }, make: base.make,
                                        read: { url in
                                            let path = String(url.path(percentEncoded: false).dropFirst("/made-up/".count))
                                            return unreadable && path == secret ? nil : disk.data[path]
                                        })
        let model = try LockedNoteModel(entry: entry(secret), files: encrypted, center: NotificationCenter())
        let sealed = disk.data[secret]
        unreadable = true
        model.edited("# Quick\nmade-up typed text")
        XCTAssertTrue(model.save())
        XCTAssertEqual(disk.data[secret], sealed, "the encrypted note was written over")
        XCTAssertEqual(try encrypted.open(secret).text(), start)
        XCTAssertTrue(model.movedToNewNote)
    }

    /// Files for an encrypted note, read through the app's own disk check, as in the app.
    private func encryptedFiles(_ disk: Disk) -> LockedNoteFiles {
        let base = files(disk)
        return LockedNoteFiles(open: base.open, fileURL: { URL(fileURLWithPath: "/made-up/" + $0) }, make: base.make,
                               read: { url in disk.data[String(url.path(percentEncoded: false).dropFirst("/made-up/".count))] })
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

    func testTheSwitcherShieldsTheQuickNoteUntilReturn() throws {
        let disk = library(), controller = lockedController(afterMinutes: 5)
        controller.setScenePhase(.foregroundActive, for: "capture")
        XCTAssertTrue(controller.showCapture(entry(path), files: files(disk)))
        let capture = try XCTUnwrap(controller.capture)
        capture.edited(start + "Milk")
        XCTAssertFalse(controller.showsShield(in: "capture"))

        controller.setScenePhase(.foregroundInactive, for: "capture")
        XCTAssertTrue(controller.showsShield(in: "capture"))
        XCTAssertTrue(controller.covers)
        controller.setScenePhase(.background, for: "capture")
        XCTAssertTrue(controller.showsShield(in: "capture"))
        XCTAssertTrue(controller.covers)

        controller.setScenePhase(.foregroundActive, for: "capture")
        XCTAssertTrue(controller.isLocked)
        XCTAssertFalse(controller.showsShield(in: "capture"))
        XCTAssertTrue(controller.capture === capture)
        XCTAssertEqual(controller.capture?.text, start + "Milk")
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

    /// A save that works in between, or more typing, starts again: the next failed Done stays open.
    func testTheFirstFailedDoneStaysOpenAgainAfterMoreTyping() {
        let disk = library(), controller = lockedController()
        XCTAssertTrue(controller.showCapture(entry(path), files: files(disk)))
        disk.failsSave = true
        controller.capture?.edited(start + "One")
        controller.closeCapture()
        disk.failsSave = false
        XCTAssertEqual(controller.capture?.save(), true)
        disk.failsSave = true
        controller.capture?.edited(start + "One two")
        controller.closeCapture()
        XCTAssertNotNil(controller.capture, "it closed on the first failed Done")
        controller.capture?.edited(start + "One two three")
        controller.closeCapture()
        XCTAssertNotNil(controller.capture, "it closed on the first failed Done")
        controller.closeCapture()
        XCTAssertNil(controller.capture)
    }

    func testTurningQuickCaptureOffClosesTheNote() async {
        let disk = library(), controller = lockedController()
        XCTAssertTrue(controller.showCapture(entry(path), files: files(disk)))
        controller.capture?.edited(start + "Milk")
        UserDefaults.standard.set(true, forKey: "applock.fakeAuth")
        defer { UserDefaults.standard.removeObject(forKey: "applock.fakeAuth") }
        await controller.setQuickCapture(false)
        XCTAssertNil(controller.capture)
        XCTAssertEqual(disk.text(path), start + "Milk")
        await controller.unlock()
        XCTAssertFalse(controller.isLocked, "Unlock did nothing")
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

    // MARK: The real core

    /// A library of the real core in a folder of its own, and a quick note in it.
    private func realLibrary() throws -> (library: LibraryBackend, root: URL, note: LibraryEntry) {
        try XCTSkipUnless(CoreBridge.isLinked, "needs the core")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("locked-note-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let library = try CoreBridge.openLibrary(path: root.path(percentEncoded: false))
        XCTAssertFalse(library.isStub)
        let note = try XCTUnwrap(library.knowledge).quickCapture(kind: "note", via: "test")
        return (library, root, note)
    }

    /// The text of each note under `root`, by its path in the library; not what the core keeps for itself.
    private func notes(in root: URL) throws -> [String: String] {
        let base = root.resolvingSymlinksInPath().path(percentEncoded: false)
        let found = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles))
        var texts: [String: String] = [:]
        for case let url as URL in found where url.pathExtension == "md" {
            let path = url.resolvingSymlinksInPath().path(percentEncoded: false).dropFirst(base.count)
            texts[String(path.drop { $0 == "/" })] = try String(contentsOf: url, encoding: .utf8)
        }
        return texts
    }

    /// Normal saves are never taken for someone else's change, also after a restart: one note, with the exact text.
    func testTheRealCoreSavesAgainAndAgainInOneNote() throws {
        let root: URL, note: LibraryEntry
        var text: String
        // In a scope of its own, so the library closes before it's opened again.
        do {
            let made = try realLibrary()
            root = made.root
            note = made.note
            let model = try LockedNoteModel(entry: note, files: LockedNoteFiles(library: made.library))
            text = model.text
            for part in ["Milk", " and café ☕️", "\n\nحليب [[Secret]]", "\n- [ ] done", "\r\nlast"] {
                text += part
                model.edited(text)
                XCTAssertTrue(model.save(), part)
                XCTAssertFalse(model.movedToNewNote, "its own save was taken for a change")
                XCTAssertEqual(try notes(in: root), [note.path: text])
            }
            // Shorter again, as after Select all and Delete.
            text = "Short"
            model.edited(text)
            XCTAssertTrue(model.save())
            XCTAssertEqual(try notes(in: root), [note.path: text])
        }
        let again = try CoreBridge.openLibrary(path: root.path(percentEncoded: false))
        XCTAssertEqual(try again.openNote(note.path).text(), text)
        XCTAssertEqual(try notes(in: root), [note.path: text])
    }

    func testTheRealCoreNeverBringsBackADeletedNote() throws {
        let (library, root, note) = try realLibrary()
        let model = try LockedNoteModel(entry: note, files: LockedNoteFiles(library: library))
        let text = model.text + "Mine"
        let trashed = try library.trash(note.path)
        model.edited(text)
        XCTAssertTrue(model.save())
        XCTAssertTrue(model.movedToNewNote)
        XCTAssertEqual(Array(try notes(in: root).values), [text], "not exactly one note with the text")
        XCTAssertEqual(try library.listTrash().map(\.id), [trashed.id])
        XCTAssertNotEqual(try library.openNote(library.restoreTrash(id: trashed.id).path).text(), text)
    }

    func testTheRealCoreFollowsAMovedNote() throws {
        let (library, root, note) = try realLibrary()
        let model = try LockedNoteModel(entry: note, files: LockedNoteFiles(library: library))
        let text = model.text + "Mine"
        _ = try library.createFolder(in: "", name: "Work")
        let moved = try library.move(note.path, to: "Work")
        model.edited(text)
        XCTAssertTrue(model.save())
        XCTAssertFalse(model.movedToNewNote)
        XCTAssertEqual(try notes(in: root), [moved.path: text])
    }

    /// Another note takes the name of the deleted one: with text, and just as new as this one was.
    func testTheRealCoreNeverOverwritesANoteWithTheSameName() throws {
        for other in ["# Secret\nCANARY-TEXT\n", nil] {
            let (library, root, note) = try realLibrary()
            let model = try LockedNoteModel(entry: note, files: LockedNoteFiles(library: library))
            let text = model.text + "Mine"
            _ = try library.trash(note.path)
            let taken = try library.createNote(in: note.parent, title: note.name)
            XCTAssertEqual(taken.path, note.path, "the control: not the same name")
            let open = try library.openNote(taken.path)
            if let other {
                try open.setText(other)
                try open.save()
            }
            let before = open.text()
            model.edited(text)
            XCTAssertTrue(model.save())
            XCTAssertTrue(model.movedToNewNote)
            let after = try notes(in: root)
            XCTAssertEqual(after[taken.path], before)
            XCTAssertEqual(open.text(), before)
            XCTAssertEqual(after.count, 2)
            XCTAssertEqual(after.filter { $0.key != taken.path }.map(\.value), [text])
        }
    }

    func testTheRealCoreKeepsAChangeMadeOutsideInTheFile() throws {
        let (library, root, note) = try realLibrary()
        let model = try LockedNoteModel(entry: note, files: LockedNoteFiles(library: library))
        let text = model.text + "Mine"
        let theirs = model.text + "Theirs"
        try theirs.write(to: root.appendingPathComponent(note.path), atomically: true, encoding: .utf8)
        model.edited(text)
        XCTAssertTrue(model.save())
        XCTAssertTrue(model.movedToNewNote)
        let after = try notes(in: root)
        XCTAssertEqual(after[note.path], theirs)
        XCTAssertEqual(after.filter { $0.key != note.path }.map(\.value), [text])
        // And again in the new note, as a normal save.
        model.edited(text + " too")
        XCTAssertTrue(model.save())
        XCTAssertEqual(try notes(in: root).filter { $0.key != note.path }.map(\.value), [text + " too"])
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
        // UIKit decides whether to offer each permitted action in the current editing context.
        XCTAssertEqual(LockedNoteTextView.allowedActions, [
            #selector(UIResponderStandardEditActions.paste(_:)),
            #selector(UIResponderStandardEditActions.select(_:)),
            #selector(UIResponderStandardEditActions.selectAll(_:)),
            #selector(UIResponderStandardEditActions.delete(_:)),
            Selector(("undo:")), Selector(("redo:")),
        ])
        XCTAssertEqual(view.writingToolsBehavior, .none)
        XCTAssertEqual(view.dataDetectorTypes, [])
        XCTAssertFalse(view.isFindInteractionEnabled)
        XCTAssertNotEqual(view.textDragInteraction?.isEnabled, true)
        XCTAssertNotNil(view.textDropDelegate)
    }
}
