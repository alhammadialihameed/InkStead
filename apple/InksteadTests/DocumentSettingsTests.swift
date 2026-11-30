// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Settings › PDF and ePub (flow 8, the owner's kept rows): the defaults, the stored choices and Restore defaults.
@MainActor
final class DocumentSettingsTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "DocumentSettingsTests"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testTheDefaultsAreTheDesigns() {
        XCTAssertEqual(DocumentSettings.newBookTextSize(defaults), 1, "100 % for new books")
        XCTAssertEqual(DocumentSettings.pageTurn(defaults), .scroll)
        XCTAssertTrue(DocumentSettings.showsStrip(defaults))
        XCTAssertTrue(DocumentSettings.offersRecognize(defaults))
        XCTAssertEqual(DocumentSettings.twoFingerTap(defaults), .nothing)
        XCTAssertEqual(DocumentSettings.newBookTextSizes, [0.9, 1, 1.15, 1.3])
    }

    func testChoicesAreReadBackAndRestoreClearsThem() {
        defaults.set(1.15, forKey: DocumentSettings.newBookTextSizeKey)
        defaults.set("pages", forKey: DocumentSettings.pageTurnKey)
        defaults.set(false, forKey: DocumentSettings.showsStripKey)
        defaults.set(false, forKey: DocumentSettings.offersRecognizeKey)
        defaults.set("strip", forKey: DocumentSettings.twoFingerTapKey)
        defaults.set(["fr"], forKey: RecognitionLanguages.key)
        XCTAssertEqual(DocumentSettings.newBookTextSize(defaults), 1.15)
        XCTAssertEqual(DocumentSettings.pageTurn(defaults), .pages)
        XCTAssertFalse(DocumentSettings.showsStrip(defaults))
        XCTAssertFalse(DocumentSettings.offersRecognize(defaults))
        XCTAssertEqual(DocumentSettings.twoFingerTap(defaults), .strip)

        DocumentSettings.restoreDefaults(defaults)
        XCTAssertEqual(DocumentSettings.newBookTextSize(defaults), 1)
        XCTAssertEqual(DocumentSettings.pageTurn(defaults), .scroll)
        XCTAssertTrue(DocumentSettings.showsStrip(defaults))
        XCTAssertTrue(DocumentSettings.offersRecognize(defaults))
        XCTAssertEqual(DocumentSettings.twoFingerTap(defaults), .nothing)
        XCTAssertNil(defaults.object(forKey: RecognitionLanguages.key))
    }

    func testAnUnknownValueFallsBackToTheDefault() {
        defaults.set("sideways", forKey: DocumentSettings.pageTurnKey)
        defaults.set("zoom", forKey: DocumentSettings.twoFingerTapKey)
        XCTAssertEqual(DocumentSettings.pageTurn(defaults), .scroll)
        XCTAssertEqual(DocumentSettings.twoFingerTap(defaults), .nothing)
    }

    // MARK: Text size for new books

    private let book = "epub.book.a.epub"

    private struct CannotRead: Error {}

    func testOnlyABookWithNothingSavedIsNew() {
        defaults.set(1.3, forKey: DocumentSettings.newBookTextSizeKey)
        defaults.set(1.5, forKey: "epub.font")
        let new = DocumentSettings.bookTextSize(book: book, defaults: defaults) { false }
        XCTAssertEqual(new.size, 1.3)
        XCTAssertTrue(new.isNew)

        let read = DocumentSettings.bookTextSize(book: book, defaults: defaults) { true }
        XCTAssertEqual(read.size, 1.5, "a book read before keeps the size it had")
        XCTAssertFalse(read.isNew)

        defaults.removeObject(forKey: "epub.font")
        XCTAssertEqual(DocumentSettings.bookTextSize(book: book, defaults: defaults) { true }.size, 1, "100 % without any pick")
    }

    func testABookWhoseStateCannotBeReadIsNotNew() {
        defaults.set(1.3, forKey: DocumentSettings.newBookTextSizeKey)
        defaults.set(1.5, forKey: "epub.font")
        let unread = DocumentSettings.bookTextSize(book: book, defaults: defaults) { throw CannotRead() }
        XCTAssertEqual(unread.size, 1.5)
        XCTAssertFalse(unread.isNew)

        defaults.set("big", forKey: book + ".font")
        let damaged = DocumentSettings.bookTextSize(book: book, defaults: defaults) { false }
        XCTAssertEqual(damaged.size, 1.5, "a saved size that can't be read")
        XCTAssertFalse(damaged.isNew)

        defaults.set(0.9, forKey: book + ".font")
        XCTAssertEqual(DocumentSettings.bookTextSize(book: book, defaults: defaults) { throw CannotRead() }.size, 0.9, "its own size")
    }

    /// Opens a book of its own in the reader's model, with this test's defaults. The stub keeps each document's state
    /// for the run, so reopening the same path reads what was saved.
    private func reader(_ entry: LibraryEntry, in library: StubLibraryBackend) throws -> EpubReaderModel {
        let backend = try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path)
        return EpubReaderModel(library: library, backend: backend, fileURL: URL(fileURLWithPath: "/dev/null"),
                               appDark: false, darkPages: false, defaults: defaults)
    }

    private func newBook() throws -> (StubLibraryBackend, LibraryEntry) {
        let library = StubLibraryBackend()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Book \(UUID().uuidString).epub")
        try DemoEpub.book().write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return (library, try library.importFile(at: url.path(percentEncoded: false), into: ""))
    }

    private func showBook(_ model: EpubReaderModel) {
        model.publicationOpened(title: "Book", toc: [], positionCount: 1, rightToLeft: false)
    }

    func testANewBookKeepsItsSizeWhenTheSettingChanges() throws {
        let (library, entry) = try newBook()
        let key = EpubReaderModel.settingsKey(entry.path) + ".font"
        defaults.set(1.3, forKey: DocumentSettings.newBookTextSizeKey)
        let first = try reader(entry, in: library)
        XCTAssertEqual(first.fontScale, 1.3)
        XCTAssertNil(defaults.object(forKey: key), "nothing is saved before the book opens")
        showBook(first)
        XCTAssertEqual(defaults.object(forKey: key) as? Double, 1.3, "saved as soon as the book opens")
        XCTAssertNil(defaults.object(forKey: "epub.font"), "not the size of other books")

        defaults.set(0.9, forKey: DocumentSettings.newBookTextSizeKey)
        XCTAssertEqual(try reader(entry, in: library).fontScale, 1.3)
    }

    func testTheSizeIsSavedBeforeTheFirstPosition() throws {
        let (library, entry) = try newBook()
        defaults.set(1.3, forKey: DocumentSettings.newBookTextSizeKey)
        // Readium may report a place before the reader hears that the book opened.
        try reader(entry, in: library).locationChanged(
            EpubPosition(href: "OEBPS/ch1.xhtml", cfi: "", progression: 0), page: 1, chapter: nil)
        defaults.set(0.9, forKey: DocumentSettings.newBookTextSizeKey)
        XCTAssertEqual(try reader(entry, in: library).fontScale, 1.3)
    }

    func testABookThatFailsToOpenStaysNew() throws {
        let (library, entry) = try newBook()
        defaults.set(1.3, forKey: DocumentSettings.newBookTextSizeKey)
        try reader(entry, in: library).publicationFailed(.damaged)
        defaults.set(0.9, forKey: DocumentSettings.newBookTextSizeKey)
        XCTAssertEqual(try reader(entry, in: library).fontScale, 0.9)
    }

    /// The update: books opened with the version before the setting, which saved no size unless one was picked. Each
    /// saved thing alone, here or from another device, makes the book one that isn't new.
    func testBooksOpenedBeforeTheUpdateKeepTheirSize() throws {
        let states: [(String, (DocumentBackend) throws -> Void)] = [
            ("position", { try $0.setEpubPosition(EpubPosition(href: "OEBPS/ch1.xhtml", cfi: "", progression: 0)) }),
            ("highlight", { _ = try $0.addHighlight(page: nil, rects: [], cfi: "{}", quote: "clock",
                                                   color: HighlightPalette.defaultHex, note: "") }),
            ("bookmark", { _ = try $0.addBookmark(page: nil, href: "OEBPS/ch1.xhtml", title: "One") }),
        ]
        let picks: [(Double?, Double)] = [(1.5, 1.5), (nil, 1)]
        for (name, save) in states {
            for (picked, size) in picks {
                let (library, entry) = try newBook()
                let key = EpubReaderModel.settingsKey(entry.path) + ".font"
                try save(try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path))
                if let picked { defaults.set(picked, forKey: "epub.font") } else { defaults.removeObject(forKey: "epub.font") }
                for setting in [1.3, 0.9] {
                    defaults.set(setting, forKey: DocumentSettings.newBookTextSizeKey)
                    let model = try reader(entry, in: library)
                    XCTAssertEqual(model.fontScale, size, "\(name), the setting at \(setting)")
                    showBook(model)
                    XCTAssertNil(defaults.object(forKey: key), "\(name): nothing is saved for a book that isn't new")
                }
            }
        }
    }

    func testScrollingInANewBookDoesNotResizeBooksOpenedBefore() throws {
        let (oldLibrary, old) = try newBook()
        try XCTUnwrap((oldLibrary as LibraryBackend).documents).openDocument(old.path)
            .setEpubPosition(EpubPosition(href: "OEBPS/ch1.xhtml", cfi: "", progression: 0))
        defaults.set(1.3, forKey: DocumentSettings.newBookTextSizeKey)

        let (library, entry) = try newBook()
        let model = try reader(entry, in: library)
        showBook(model)
        model.scroll.toggle()
        XCTAssertEqual(try reader(old, in: oldLibrary).fontScale, 1, "the new book's size reached a book opened before")
        XCTAssertEqual(try reader(entry, in: library).fontScale, 1.3)
    }

    func testASizePickedInANewBookStays() throws {
        let (library, entry) = try newBook()
        defaults.set(1.3, forKey: DocumentSettings.newBookTextSizeKey)
        let model = try reader(entry, in: library)
        model.fontScale = 2
        showBook(model)
        XCTAssertEqual(try reader(entry, in: library).fontScale, 2)
    }

    // MARK: Recognition languages

    func testRecognitionLanguagesStartWithEnglishAndKeepAtLeastOne() {
        XCTAssertTrue(RecognitionLanguages.chosen(defaults).contains("en"), "English is in the first choice")
        RecognitionLanguages.set(["ar", "nl"], defaults)
        XCTAssertEqual(RecognitionLanguages.chosen(defaults), ["ar", "nl"])
        RecognitionLanguages.set([], defaults)
        XCTAssertEqual(RecognitionLanguages.chosen(defaults), ["ar", "nl"], "none chosen is not kept")
        RecognitionLanguages.set(["xx", "de"], defaults)
        XCTAssertEqual(RecognitionLanguages.chosen(defaults), ["de"], "only offered languages are kept")
    }

    func testRecognitionTagsAreTheRecognizersTags() {
        RecognitionLanguages.set(["en", "ar", "fr"], defaults)
        XCTAssertEqual(Set(RecognitionLanguages.tags(defaults)), ["en-US", "ar-SA", "fr-FR"])
    }
}
