// SPDX-License-Identifier: GPL-3.0-or-later

@testable import Inkstead
import UIKit
import XCTest

/// The page description and when VoiceOver hears about saving and sync
/// (UI-20, design/accessibility.md).
final class AccessibilityTests: XCTestCase {
    func testPageLabelHasTheNumberAndTheCount() {
        let label = PageDescription.label(number: 2, count: 5)
        XCTAssertTrue(label.contains("2") && label.contains("5"), label)
        XCTAssertFalse(PageDescription.label(number: 1, count: 1).contains("1 "), "one page has no count")
    }

    func testValueStartsWithTheStrokeCountAndAddsTheHandwriting() {
        // Compares English strings; the library can be left in another language (TestLanguage).
        TestLanguage.pinEnglish(for: self)
        let value = PageDescription.value(strokes: 12, recognized: "Shopping list\nmilk")
        XCTAssertTrue(value.hasPrefix("12 "), value)
        XCTAssertTrue(value.contains("Shopping list. milk"), value)
        // Nothing recognized, or not current: only the count.
        XCTAssertEqual(PageDescription.value(strokes: 3, recognized: nil), PageDescription.value(strokes: 3, recognized: "  \n"))
        // An empty page says so, whatever an old text file says.
        XCTAssertEqual(PageDescription.value(strokes: 0, recognized: "old"), PageDescription.value(strokes: 0, recognized: nil))
    }

    func testLongHandwritingIsCutAtAWord() {
        let text = Array(repeating: "word", count: 400).joined(separator: " ")
        let spoken = PageDescription.spoken(text, limit: 50)
        XCTAssertLessThanOrEqual(spoken.count, 51)
        XCTAssertTrue(spoken.hasSuffix("word…"), spoken)
    }

    func testSavedIsSaidAtMostOnceAMinute() {
        let now = Date()
        XCTAssertTrue(AnnouncementPolicy.announcesSaved(last: nil, now: now))
        XCTAssertFalse(AnnouncementPolicy.announcesSaved(last: now.addingTimeInterval(-10), now: now))
        XCTAssertTrue(AnnouncementPolicy.announcesSaved(last: now.addingTimeInterval(-61), now: now))
    }

    func testSyncSaysTroubleAndItsEndOnly() {
        // Every edit goes through Syncing: not news.
        XCTAssertNil(AnnouncementPolicy.sync(lastSpoken: nil, now: .sending(2)))
        XCTAssertNil(AnnouncementPolicy.sync(lastSpoken: nil, now: .upToDate))
        XCTAssertNil(AnnouncementPolicy.sync(lastSpoken: nil, now: .connecting))
        // Going offline is, once.
        XCTAssertNotNil(AnnouncementPolicy.sync(lastSpoken: nil, now: .offline(0)))
        XCTAssertNil(AnnouncementPolicy.sync(lastSpoken: .offline(0), now: .offline(3)))
        // Back up to date after trouble is.
        XCTAssertNotNil(AnnouncementPolicy.sync(lastSpoken: .offline(1), now: .upToDate))
        XCTAssertNotNil(AnnouncementPolicy.sync(lastSpoken: .attention("x"), now: .upToDate))
        // A new problem is; the same one again is not.
        XCTAssertNotNil(AnnouncementPolicy.sync(lastSpoken: .upToDate, now: .attention("Server full")))
        XCTAssertNil(AnnouncementPolicy.sync(lastSpoken: .attention("Server full"), now: .attention("Server full")))
        XCTAssertTrue(AnnouncementPolicy.sync(lastSpoken: nil, now: .attention("Server full"))?.contains("Server full") == true)
    }

    func testHeadingRotorMovesFromHeadingToHeading() {
        let headings = [NSRange(location: 0, length: 7), NSRange(location: 40, length: 9), NSRange(location: 90, length: 5)]
        XCTAssertEqual(RotorSearch.next(after: nil, forward: true, in: headings)?.location, 0)
        XCTAssertEqual(RotorSearch.next(after: nil, forward: false, in: headings)?.location, 90)
        XCTAssertEqual(RotorSearch.next(after: 0, forward: true, in: headings)?.location, 40)
        XCTAssertEqual(RotorSearch.next(after: 40, forward: false, in: headings)?.location, 0)
        XCTAssertNil(RotorSearch.next(after: 90, forward: true, in: headings))
        XCTAssertNil(RotorSearch.next(after: nil, forward: true, in: []))
    }

    func testTextBoxesAndImagesAreTheirOwnElements() {
        let box = PageObjectDescription(kind: .text, text: "Title\nbold", alt: nil)
        XCTAssertEqual(box?.isImage, false)
        XCTAssertTrue(box?.label.contains("Title. bold") ?? false, box?.label ?? "-")
        XCTAssertNil(PageObjectDescription(kind: .text, text: "  ", alt: nil), "an empty text box is left out")
        let image = PageObjectDescription(kind: .image, text: nil, alt: " A cat ")
        XCTAssertEqual(image?.isImage, true)
        XCTAssertTrue(image?.label.contains("A cat") ?? false)
        XCTAssertNotEqual(PageObjectDescription(kind: .image, text: nil, alt: "")?.label, image?.label)
        XCTAssertNil(PageObjectDescription(kind: .connector, text: nil, alt: nil))
    }

    func testPageObjectsReadByLineFromTheLeadingSide() {
        let frames = [
            CGRect(x: 300, y: 10, width: 100, height: 40), // top right
            CGRect(x: 20, y: 300, width: 100, height: 40), // bottom
            CGRect(x: 20, y: 20, width: 100, height: 40), // top left, a bit lower: same line
        ]
        XCTAssertEqual(PageObjectDescription.readingOrder(frames, rightToLeft: false), [2, 0, 1])
        XCTAssertEqual(PageObjectDescription.readingOrder(frames, rightToLeft: true), [0, 2, 1])
    }

    func testTheToolIsSaidWhenItChangesNotWhenTheEditorOpens() {
        XCTAssertFalse(AnnouncementPolicy.announcesTool(previous: nil, next: .pen(.ballpoint)), "the editor opening")
        XCTAssertFalse(AnnouncementPolicy.announcesTool(previous: .eraser, next: .eraser))
        XCTAssertTrue(AnnouncementPolicy.announcesTool(previous: .pen(.ballpoint), next: .eraser))
        XCTAssertTrue(AnnouncementPolicy.announcesTool(previous: .pen(.ballpoint), next: .pen(.pencil)))
    }

    func testEveryToolHasASpokenName() {
        let tools: [EditorTool] = InkTool.allCases.map { .pen($0) } + [.eraser, .lasso, .shape, .text, .laser, .space, .connector]
        let names = tools.map(\.spokenName)
        XCTAssertFalse(names.contains(where: \.isEmpty))
        XCTAssertEqual(Set(names).count, names.count, "two tools would sound the same")
        XCTAssertEqual(EditorTool.pen(.highlighter).spokenName, InkTool.highlighter.name)
    }

    func testNewContentIsSaidAtMostEveryThirtySeconds() {
        let start = Date(timeIntervalSince1970: 1000)
        XCTAssertTrue(AnnouncementPolicy.announcesRemote(last: nil, now: start))
        XCTAssertFalse(AnnouncementPolicy.announcesRemote(last: start, now: start.addingTimeInterval(29)))
        XCTAssertTrue(AnnouncementPolicy.announcesRemote(last: start, now: start.addingTimeInterval(30)))
    }

    func testNewContentNamesTheDevice() {
        XCTAssertTrue(AnnouncementPolicy.remoteContent(deviceName: "Galaxy Tab").contains("Galaxy Tab"))
        let unknown = AnnouncementPolicy.remoteContent(deviceName: " ")
        XCTAssertEqual(unknown, AnnouncementPolicy.remoteContent(deviceName: nil))
        XCTAssertFalse(unknown.contains("%@"))
        let devices = [
            SyncDevice(id: "a", name: "This iPad", platform: "ipados", lastSeenMs: 0, isThisDevice: true),
            SyncDevice(id: "b", name: " Galaxy Tab ", platform: "android", lastSeenMs: 0, isThisDevice: false),
        ]
        XCTAssertEqual(LibraryStore.deviceName("b", in: devices), "Galaxy Tab")
        XCTAssertNil(LibraryStore.deviceName("a", in: devices), "a change from this device is not news")
        XCTAssertNil(LibraryStore.deviceName("gone", in: devices))
    }

    func testTheAnnouncementSettingsFollowYouAndStartOn() {
        XCTAssertEqual(AppSettings.flagDefaults[SyncedSetting.announceToolChanges], true)
        XCTAssertEqual(AppSettings.flagDefaults[SyncedSetting.announceRemoteChanges], true)
        let defaults = UserDefaults(suiteName: "a11y-announce-\(UUID().uuidString)")!
        let settings = AppSettings(defaults: defaults)
        XCTAssertTrue(settings.announceToolChanges)
        XCTAssertTrue(settings.announceRemoteChanges)
        settings.setFlag(SyncedSetting.announceRemoteChanges, false)
        XCTAssertFalse(AppSettings(defaults: defaults).announceRemoteChanges, "kept on this device")
    }
}

/// The page's label is news when the page changes, not after each stroke
/// (#200): VoiceOver and the other spoken or on-screen features stay quiet
/// while writing.
final class PageAnnouncementTests: XCTestCase {
    private var folder: URL!
    private var model: NotebookEditorModel!
    private var canvas: InkCanvasView!
    private var window: UIWindow!
    private var posts = 0

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-label-\(UUID().uuidString)", isDirectory: true)
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let item = try library.createNotebook(title: "Label")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 1376))
        canvas = InkCanvasView(frame: window.bounds)
        window.addSubview(canvas)
        canvas.pageView.postLayoutChanged = { [weak self] in self?.posts += 1 }
        model.attach(canvas, appearance: CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground))
        canvas.layoutIfNeeded()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private var summary: UIAccessibilityElement? {
        canvas.pageView.accessibilityElements?.first as? UIAccessibilityElement
    }

    private func stroke(at y: Float) {
        let samples = (0..<20).map { i in
            InkSample(x: Float(40 + i * 5), y: y, pressure: 0.5, altitude: 1, azimuth: 0, tMs: UInt32(i * 8))
        }
        let page = canvas.pageView
        page.externalBegin(samples[0], pencil: true)
        page.externalMove(Array(samples.dropFirst()))
        page.externalEnd()
    }

    func testAStrokeUpdatesTheValueWithoutALayoutChange() {
        posts = 0
        let before = summary?.accessibilityValue
        stroke(at: 100)
        stroke(at: 140)
        stroke(at: 180)
        XCTAssertEqual(posts, 0, "no layout change per stroke")
        XCTAssertNotEqual(summary?.accessibilityValue, before, "the stroke count still updates")
        XCTAssertTrue(summary?.accessibilityValue?.hasPrefix("3 ") == true, summary?.accessibilityValue ?? "")
    }

    func testANewPageChangesTheLabelAndSaysSo() {
        let first = summary?.accessibilityLabel
        posts = 0
        model.addPage(template: "blank")
        XCTAssertEqual(model.pages.count, 2)
        XCTAssertNotEqual(summary?.accessibilityLabel, first)
        XCTAssertEqual(summary?.accessibilityLabel, PageDescription.label(number: 2, count: 2))
        XCTAssertEqual(posts, 1, "one layout change for the new page")
        posts = 0
        model.go(to: 0)
        XCTAssertEqual(summary?.accessibilityLabel, PageDescription.label(number: 1, count: 2))
        XCTAssertEqual(posts, 1, "one layout change for the other page")
    }

    func testATextBoxComingIsALayoutChange() {
        posts = 0
        model.addTextBox(at: CGPoint(x: 100, y: 300), text: "milk", edit: false)
        XCTAssertEqual(posts, 1, "a new element on the page")
        // Moved, its frame changes: news too. The same box again is not.
        guard var box = model.canvasContent(for: model.currentPage!).objects.first else { return XCTFail("no text box") }
        posts = 0
        canvas.pageView.apply(InkPageChange(addedObjects: [box]))
        XCTAssertEqual(posts, 0, "unchanged")
        box.x += 40
        canvas.pageView.apply(InkPageChange(addedObjects: [box]))
        XCTAssertEqual(posts, 1, "moved")
    }

    /// The text boxes' elements are made once and again only when the page's objects change: each read
    /// laid every text box out with Core Text, and VoiceOver and the UI tests read them often.
    func testObjectElementsAreMadeAgainOnlyWhenThePageChanges() {
        model.addTextBox(at: CGPoint(x: 100, y: 300), text: "milk", edit: false)
        func milk() -> UIAccessibilityElement? {
            (canvas.pageView.accessibilityElements ?? []).compactMap { $0 as? UIAccessibilityElement }
                .first { $0.accessibilityLabel?.contains("milk") == true }
        }
        let first = try? XCTUnwrap(milk(), "the text box is not an element")
        XCTAssertTrue(first === milk(), "read again, the same element")
        guard var box = model.canvasContent(for: model.currentPage!).objects.first else { return XCTFail("no text box") }
        box.x += 40
        canvas.pageView.apply(InkPageChange(addedObjects: [box]))
        let moved = milk()
        XCTAssertFalse(first === moved, "the box moved: a new element")
        XCTAssertNotEqual(first?.accessibilityFrameInContainerSpace, moved?.accessibilityFrameInContainerSpace)
    }

    func testRecognizedHandwritingOnTheSamePageIsNoLayoutChange() {
        stroke(at: 100)
        posts = 0
        canvas.pageView.describe(number: 1, count: 1, recognized: "milk")
        XCTAssertEqual(posts, 0, "the editor says the result itself")
        XCTAssertTrue(summary?.accessibilityValue?.contains("milk") == true, summary?.accessibilityValue ?? "")
    }
}
