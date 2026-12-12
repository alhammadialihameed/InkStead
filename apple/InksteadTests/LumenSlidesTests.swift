// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import PencilKit
import SwiftUI
import XCTest
#if canImport(InksteadCore)
import func InksteadCore.newDeviceId
#endif
@testable import Inkstead

/// Slides in Lumen (`LumenFlags.slides`): off by default and on with `-lumen.all`; the Lumen file only draws (no
/// presentation, export, save or key call); its words in English, Dutch and Arabic; the chooser, the bar, the presenter's
/// controls and the empty state build in both directions. With `LUMEN_SHOTS_DIR` the empty state and the presenter's
/// controls (shown only with an external display, which a simulator does not have) are written there as PNGs.
@MainActor
final class LumenSlidesTests: XCTestCase {
    private var windows: [UIWindow] = []

    override func tearDown() {
        windows.forEach { $0.isHidden = true }
        windows = []
        super.tearDown()
    }

    func testTheFlagIsOffByDefaultAndOnWithAll() throws {
        let suite = try XCTUnwrap(UserDefaults(suiteName: "LumenSlidesTests"))
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: []).slides)
        XCTAssertTrue(LumenFlags(defaults: suite, savedValues: [:], allOn: true, launched: []).slides)
        XCTAssertEqual(LumenFlags.argument(for: .slides), "-lumen.slides")
        XCTAssertEqual(LumenArea.slides.key, "lumen.slides")
        XCTAssertTrue(LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: [.slides]).slides)
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: [.markdown]).slides,
                       "Markdown in Lumen leaves the slides classic")
    }

    /// The Lumen file draws; it does not present, export, save, share or touch keys. A word from this list in it would
    /// mean the Lumen path does something the classic slide show doesn't.
    func testTheLumenFileCallsNoPresentationExportSaveOrKeyAPI() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Slides")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        let forbidden = ["PresentationHost", "SlideExport", "exportPDF", "ShareSheet", "ShareLink", "UIPrintPageRenderer",
                         "WKWebView", "UIScreen", "externalConnected", "write(to", "saveNow", "save(", "backend",
                         "Keychain", "SecretStore", "kSec", "FileManager"]
        for file in files {
            let code = try String(contentsOf: file, encoding: .utf8)
                .split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            for word in forbidden {
                XCTAssertFalse(code.contains(word), "\(file.lastPathComponent) uses \(word)")
            }
        }
    }

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Slides/LumenSlides.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
        for language in ["nl", "ar"] {
            let bundle = try XCTUnwrap(Bundle(path: XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))))
            for key in ["Split into slides", "No slides yet", "Edit the note", "Each # heading starts a new slide"] {
                XCTAssertNotEqual(bundle.localizedString(forKey: key, value: nil, table: LumenSlidesStrings.table), key,
                                  "\(language): \(key)")
            }
        }
    }

    func testEveryWayToSplitSaysWhatItDoes() {
        let details = SlideSplitMode.allCases.map(LumenSlides.detail)
        XCTAssertEqual(Set(details).count, SlideSplitMode.allCases.count)
        XCTAssertFalse(details.contains(where: \.isEmpty))
        XCTAssertEqual(SlideSplitMode.choices, [.heading1, .heading2, .singleScrolling], "the classic choices, unchanged")
    }

    #if canImport(InksteadCore)
    func testSplitInfoAndStoredSplitPatchRespectCoreAndUnknownYaml() throws {
        XCTAssertEqual(SlideSplitter.previewMode(in: "# One\n---\n# Two"), .dividers)
        XCTAssertEqual(SlideSplitter.previewMode(in: "---\nslides: h1\n---\n# A\n## B\n# C"), .heading1)
        XCTAssertEqual(SlideSplitter.previewMode(in: "---\nslides: h2\n---\n# A\n## B"), .heading2)
        XCTAssertEqual(SlideSplitter.previewMode(in: "---\nslides: scroll\n---\nA paragraph"), .singleScrolling)
        XCTAssertNil(SlideSplitter.previewMode(in: "---\ntheme: dark\n---\n"))

        let source = "---\ntitle: Talk\n---\n# Intro\n\n## One\n\n## Two\n"
        let edit = try XCTUnwrap(SlideSplitter.patch(in: source, mode: .heading2))
        let updated = SlideSplitter.applying(edit, to: source)
        XCTAssertTrue(updated.contains("title: Talk"))
        XCTAssertEqual(SlideSplitter.info(in: updated).selected, .heading2)
        XCTAssertEqual(SlideSplitter.info(in: updated).headingTwo, 3)

        let custom = "---\nslides: future\n---\n# A\n---\n# B"
        XCTAssertEqual(SlideSplitter.info(in: custom).selected, .dividers)
        XCTAssertNil(SlideSplitter.patch(in: custom, mode: .heading1), "unknown slides YAML must never be overwritten")
    }
    #endif

    func testCaptureOverridesEveryViewChoice() {
        for connected in [true, false] {
            for choice in [SlideViewChoice.automatic, .presenter, .slide] {
                XCTAssertFalse(choice.showsNotes(connected: connected, captured: true))
            }
            XCTAssertEqual(SlideViewChoice.automatic.showsNotes(connected: connected, captured: false), connected)
            XCTAssertTrue(SlideViewChoice.presenter.showsNotes(connected: connected, captured: false))
            XCTAssertFalse(SlideViewChoice.slide.showsNotes(connected: connected, captured: false))
        }
    }

    func testScrollingUsesOnlyCoreAudienceHTML() {
        let slides = [SlideEntry(start: 0, end: 9, html: "Start", notes: "Private"),
                      SlideEntry(start: 14, end: 30, html: "End", notes: "Secret")]
        let deck = SlideDeckInfo(aspect: "16:9", theme: "default", rtl: false, slides: slides)
        let result = SlideSplitter.scrolling(deck)
        XCTAssertEqual(result.slides.count, 1)
        XCTAssertEqual(result.slides.first?.html, "Start<hr>End")
        XCTAssertEqual(result.slides.first?.notes, "Private\n\nSecret")
    }

    func testCaptionUsesTheAudienceHeadingAndKeepsArabic() {
        let slide = SlideEntry(start: 0, end: 9, html: "<h2>طاقة <em>الحرارة</em> &amp; Work</h2><p>Body</p>", notes: "Private")
        XCTAssertEqual(LumenSlides.caption(slide), "طاقة الحرارة & Work")
        let deck = SlideDeckInfo(aspect: "16:9", theme: "default", rtl: true, slides: [slide])
        XCTAssertTrue(SlidePage.document(slide, deck: deck, colors: Tokens.light, lumenPaper: true).contains("#FBFAF6"))
        XCTAssertFalse(SlidePage.document(slide, deck: deck, colors: Tokens.light).contains("background: #FBFAF6"))
        XCTAssertEqual(Set(SlideSplitMode.allCases.map { LumenSlides.name($0) }).count, 4)
    }

    #if canImport(InksteadCore)
    func testEachSplitCountMatchesItsCoreDeckIncludingSpeakerNotes() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let library = try CoreLibraryBackend(path: folder.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: folder.appending(path: "data").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        let note = try library.createNote(in: "", title: "Carnot cycle")
        let text = """
        # Finite-time engines

        ## Heat flow

        Work per cycle

        ---

        # Efficiency

        Note: private speaker cue

        ---

        ## Maximum power

        ## Questions
        """
        let knowledge = try XCTUnwrap(library.knowledge)
        let counts = SlideSplitter.counts(in: text)
        XCTAssertEqual(counts[.singleScrolling], 1)
        XCTAssertEqual(counts[.dividers], 3)
        for mode in SlideSplitMode.allCases {
            let deck = try SlideSplitter.lumenDeck(notePath: note.path, text: text, mode: mode, knowledge: knowledge)
            XCTAssertEqual(counts[mode], deck.slides.count)
            XCTAssertFalse(deck.slides.map(LumenSlides.caption).joined().contains("private speaker cue"))
        }
    }
    #endif

    func testPauseResetAndResume() {
        let start = Date()
        var timer = SlideTimer(now: start)
        timer.toggle(at: start + 5)
        XCTAssertEqual(timer.elapsed(at: start + 20), 5)
        timer.toggle(at: start + 20)
        XCTAssertEqual(timer.elapsed(at: start + 22), 7)
        timer.reset(at: start + 22)
        XCTAssertEqual(timer.elapsed(at: start + 24), 2)
        timer.toggle(at: start + 24)
        timer.reset(at: start + 25)
        XCTAssertTrue(timer.paused)
        XCTAssertEqual(timer.elapsed(at: start + 30), 0)
    }

    func testMarksFollowTheSlideAndEndWithTheShow() {
        let host = PresentationHost()
        let slide = SlideEntry(start: 0, end: 1, html: "One", notes: "")
        host.deck = SlideDeckInfo(aspect: "16:9", theme: "default", rtl: false, slides: [slide, slide])
        let points = [10, 30].map { x in
            PKStrokePoint(location: CGPoint(x: x, y: 10), timeOffset: Double(x) / 100,
                          size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: 1)
        }
        let stroke = PKStroke(ink: PKInk(.pen, color: .red), path: PKStrokePath(controlPoints: points, creationDate: .now))
        host.setMark(PKDrawing(strokes: [stroke]), size: CGSize(width: 160, height: 90))
        host.go(1)
        XCTAssertTrue(host.ink.strokes.isEmpty)
        host.go(-1)
        XCTAssertEqual(host.ink.strokes.count, 1)
        host.end()
        XCTAssertTrue(host.marks.isEmpty)
    }

    func testPDFLayoutsKeepNotesPrivateUnlessChosen() async throws {
        let slides = (1...4).map { SlideEntry(start: 0, end: 1, html: "<h1>Title \($0)</h1>", notes: "Private") }
        let deck = SlideDeckInfo(aspect: "16:9", theme: "default", rtl: false, slides: slides)
        for layout in SlidePDFOptions.Layout.allCases {
            let result = await SlideExport.pdf(deck, colors: Tokens.light, name: "Layout", options: SlidePDFOptions(layout: layout))
            let url = try XCTUnwrap(result)
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            let pdf = try XCTUnwrap(PDFDocument(url: url))
            XCTAssertEqual(pdf.pageCount, layout == .handout ? 2 : 4)
            XCTAssertEqual(pdf.string?.contains("Private"), layout == .notes)
        }
    }

    func testTheCounterCountsFromOne() {
        XCTAssertEqual(LumenSlides.counter(index: 0, count: 14).filter(\.isNumber).count, 3)
        XCTAssertTrue(LumenSlides.counter(index: 2, count: 14).contains("/"))
    }

    func testTheLumenPiecesBuildInBothDirections() throws {
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let host = UIHostingController(rootView: VStack {
                LumenSlideSplitChooser(modes: SlideSplitMode.choices, count: { _ in 3 }, onChoose: { _ in }, onCancel: {})
                LumenSlideControlBar(counter: "1 / 3", canGoBack: false, canGoForward: true, onBack: {}, onForward: {}, onEnd: {}) {
                    LumenSlideToolLabel(systemImage: "smallcircle.filled.circle", isOn: true)
                }
            }
            .environment(\.layoutDirection, direction).inkThemed())
            // Its measured size, not its UIKit subviews: an iPhone's hosting view had none to count.
            let size = host.sizeThatFits(in: CGSize(width: 700, height: 2000))
            XCTAssertGreaterThan(size.height, 200, "\(direction)")
        }
    }

    /// The empty state and the presenter view's controls, drawn as the slide show draws them.
    func testTheEmptyStateAndThePresenterControlsDraw() throws {
        let dir = ProcessInfo.processInfo.environment["LUMEN_SHOTS_DIR"]
        let flags = LumenFlags.shared
        let wasOn = flags.saved.contains(.slides)
        let language = AppSettings.shared.language
        flags.set(.slides, true)
        defer {
            flags.set(.slides, wasOn)
            AppSettings.shared.setLanguage(language)
        }
        let looks: [(String, ColorScheme, LayoutDirection, AppLanguage)] = [
            ("light-en", .light, .leftToRight, .en), ("dark-en", .dark, .leftToRight, .en), ("light-ar", .light, .rightToLeft, .ar),
        ]
        for (look, scheme, direction, code) in looks {
            AppSettings.shared.setLanguage(code)
            let empty = ZStack {
                Color.black.ignoresSafeArea() // ink-content: the slide show's black stage
                LumenSlidesEmptyState(message: KL.tr("There are no slides in this note."), onEditNote: {}, onSplit: {})
            }
            let presenter = ZStack {
                Color.black.ignoresSafeArea() // ink-content: the slide show's black stage
                VStack(alignment: .leading, spacing: 24) {
                    HStack {
                        LumenPresenterEndLabel()
                        Spacer()
                        Text(verbatim: LumenSlides.slideOf(index: 0, count: 14))
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(LumenPresenterLook.colors.onSurface)
                    }
                    HStack(spacing: 12) {
                        LumenPresenterChip { Image(systemName: "chevron.backward") }
                        LumenPresenterNextLabel()
                        Spacer()
                        LumenPresenterChip(isOn: true) { Label(CanvasL10n.tr("Laser pointer"), systemImage: "smallcircle.filled.circle") }
                    }
                    LumenPresenterNotesCard(notes: "Welcome. One question for the next fifteen minutes.")
                        .frame(height: 180)
                }
                .padding(24)
            }
            for (name, view, size) in [("empty", AnyView(empty), CGSize(width: 700, height: 600)),
                                       ("presenter-controls", AnyView(presenter), CGSize(width: 900, height: 460))] {
                let window = try host(view.environment(\.colorScheme, scheme).environment(\.layoutDirection, direction),
                                      size: size, scheme: scheme)
                guard let dir, !dir.isEmpty, let root = window.rootViewController?.view else { continue }
                let image = UIGraphicsImageRenderer(bounds: root.bounds).image { _ in
                    root.drawHierarchy(in: root.bounds, afterScreenUpdates: true)
                }
                let url = URL(fileURLWithPath: dir).appendingPathComponent("ipad-\(look)-state-\(name).png")
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try XCTUnwrap(image.pngData()).write(to: url)
            }
        }
    }

    private func host(_ view: some View, size: CGSize, scheme: ColorScheme = .light) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.session.role == .windowApplication })
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
        window.rootViewController = UIHostingController(rootView: view.inkThemed())
        window.makeKeyAndVisible()
        windows.append(window)
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        return window
    }
}
