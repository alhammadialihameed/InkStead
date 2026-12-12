// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG && canImport(InksteadCore)
import func InksteadCore.newDeviceId
import SwiftUI
import WebKit
import XCTest
@testable import Inkstead

/// Filled comparison states. The app never gets a launch switch or sample data for these.
@MainActor
final class LumenCanvasReviewTests: XCTestCase {
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private var phone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
        super.tearDown()
    }

    private func library() throws -> CoreLibraryBackend {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try CoreLibraryBackend(path: folder.appending(path: "notes").path(percentEncoded: false),
                                      appDataDir: folder.appending(path: "data").path(percentEncoded: false),
                                      deviceID: newDeviceId())
    }

    private func capture(_ name: String, _ view: some View, area: LumenArea,
                         ready: (UIWindow) -> Bool) throws {
        guard let directory = ProcessInfo.processInfo.environment["LUMEN_SHOTS_DIR"], !directory.isEmpty else { return }
        let flags = LumenFlags.shared
        let saved = flags.saved
        let settings = AppSettings.shared
        let language = settings.language
        let theme = settings.theme
        let areas: Set<LumenArea> = area == .math ? [.math, .notebook] : [area]
        for flag in areas { flags.set(flag, true) }
        defer {
            for flag in areas { flags.set(flag, saved.contains(flag)) }
            settings.setLanguage(language)
            settings.setTheme(theme)
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let root = URL(fileURLWithPath: directory).appending(path: "canvas")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let size = phone ? CGSize(width: 402, height: 874) : CGSize(width: 1180, height: 820)
        let looks: [(String, AppTheme, AppLanguage)] = [
            ("light-en", .light, .en), ("dark-en", .dark, .en), ("light-ar", .light, .ar)
        ]
        for (look, mode, locale) in looks {
            settings.setLanguage(locale)
            settings.setTheme(mode)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(origin: .zero, size: size)
            window.overrideUserInterfaceStyle = mode == .dark ? .dark : .light
            window.rootViewController = UIHostingController(rootView: view
                .environment(\.horizontalSizeClass, phone ? .compact : .regular)
                .environment(\.layoutDirection, locale == .ar ? .rightToLeft : .leftToRight)
                .inkThemed())
            window.isHidden = false
            defer { window.isHidden = true }
            window.layoutIfNeeded()
            let until = Date().addingTimeInterval(15)
            repeat {
                RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            } while !ready(window) && Date() < until
            XCTAssertTrue(ready(window), "The content for \(name) was not ready")
            let content = try XCTUnwrap(window.rootViewController?.view)
            let image = UIGraphicsImageRenderer(bounds: content.bounds).image { _ in
                content.drawHierarchy(in: content.bounds, afterScreenUpdates: true)
            }
            let device = phone ? "iphone" : "ipad"
            try XCTUnwrap(image.pngData()).write(to: root.appending(path: "\(device)-\(look)-\(name).png"))
        }
    }

    func testBoardTrayStaysIdleDuringWritingAndDoesNotRepaintPaper() throws {
        let library = try library()
        let entry = try library.createWhiteboard(in: "", title: "Pen controls")
        let flags = LumenFlags.shared
        let saved = flags.saved.contains(.whiteboard)
        flags.set(.whiteboard, true)
        defer { flags.set(.whiteboard, saved) }
        let model = try NotebookEditorModel(library: library, notebookID: XCTUnwrap(entry.notebookID))
        let tray = LumenTrayState(store: LumenMemoryTrayStore(), classic: .floating)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let content = ZStack {
            InkCanvas(model: model, inspectorInset: .zero)
            LumenWhiteboardOverlay(model: model, areaWidth: window.bounds.width, showsMinimap: true)
            LumenTrayLayer(model: model, tray: tray, isCompact: false)
        }
        .environment(LibraryStore(backend: library))
        .inkThemed()
        window.rootViewController = UIHostingController(rootView: content)
        window.isHidden = false
        defer { window.isHidden = true }
        func settle(_ delay: TimeInterval = 0.5) { RunLoop.main.run(until: Date().addingTimeInterval(delay)) }
        settle()
        let canvas = try XCTUnwrap(model.canvas)
        let before = try XCTUnwrap(canvas.pageView.pageImage)
        let cards = EditorBodies.count(.penCard)
        model.showsPenBox = true
        settle()
        XCTAssertGreaterThan(EditorBodies.count(.penCard), cards)
        XCTAssertTrue(before === canvas.pageView.pageImage)
        let parts: [EditorBodies.Part] = [.toolRow, .penCard, .penPreview]
        let ready = parts.map { EditorBodies.count($0) }
        let samples = WetInkTests.handwriting(256)
        canvas.pageView.externalBegin(samples[0], pencil: true)
        for start in stride(from: 1, to: samples.count, by: 16) {
            canvas.pageView.externalMove(Array(samples[start..<min(start + 16, samples.count)]))
            settle(0.01)
        }
        XCTAssertEqual(ready, parts.map { EditorBodies.count($0) })
        canvas.pageView.externalEnd()
        settle()
        XCTAssertGreaterThan(model.strokeCount, 0)
        let resting = parts.map { EditorBodies.count($0) }
        canvas.scrollView.setZoomScale(1.25, animated: false)
        canvas.scrollView.contentOffset.y += 48
        settle()
        XCTAssertEqual(resting, parts.map { EditorBodies.count($0) })
        model.flushSavesForClosing()
    }

    func testThesisBoardContainsInkNotesAndAFrame() throws {
        let library = try library()
        let entry = try library.createWhiteboard(in: "", title: "Thesis plan")
        let book = try library.openNotebook(id: XCTUnwrap(entry.notebookID))
        LumenBoardPaper.initialize(book, enabled: true)
        let info = try XCTUnwrap(book.pages().first)
        let page = try book.openPage(id: info.id)
        let board = try XCTUnwrap(page as? CanvasPageBackend)
        let frame = CGRect(x: -470, y: -280, width: 760, height: 420)
        _ = try board.addObject(json: InkObject.json(type: "frame", rect: frame, extra: ["name": "Chapter 3 · Method"]))
        let notes: [(Int, Int, Int, String)] = [
            (-430, -220, 0, "Is the Carnot bound tight for a tiny engine?"),
            (-195, -220, 2, "Setup: optical trap, one bead. Heat bath + laser noise."),
            (40, -220, 3, "Data: 10⁵ cycles per run"),
            (-195, -35, 1, "Analysis: fluctuating work, efficiency at max. power"),
            (330, -35, 4, "Figures by Jan 20")
        ]
        for (x, y, colour, text) in notes {
            let rect = CGRect(x: x, y: y, width: 170, height: 130)
            let note = try board.addObject(json: InkObject.json(type: "sticky", rect: rect, extra: [
                "color": StickyNote.colors[colour], "folded": false, "children": [Any]()
            ]))
            _ = try board.editObjectText(note.id, cell: nil, start: 0, length: 0, text: text)
        }
        func end(_ x: Float, _ y: Float) -> InkConnectorEnd {
            InkConnectorEnd(objectID: nil, anchor: "", x: x, y: y)
        }
        for (from, to) in [(end(-260, -145), end(-195, -145)), (end(-25, -145), end(40, -145)),
                           (end(-110, -50), end(-110, -35)), (end(-25, 30), end(330, 30))] {
            _ = try board.connect(from: from, to: to, route: "straight", heads: "end")
        }
        let points = (0...60).map { i in
            let angle = Double(i) * .pi / 30
            return InkSample(x: -260 + 16 * Float(cos(angle)), y: 210 + 48 * Float(sin(angle)),
                             pressure: 1, altitude: 1, azimuth: 0, tMs: UInt32(i * 5))
        }
        _ = try page.addStroke(style: InkStyle(tool: .ballpoint, color: "#1B2547FF", width: 2), points: points)
        try page.save()
        XCTAssertEqual(try board.objects().filter(\.isSticky).count, 5)
        let flags = LumenFlags.shared
        let saved = flags.saved.contains(.whiteboard)
        flags.set(.whiteboard, true)
        defer { flags.set(.whiteboard, saved) }
        let model = try NotebookEditorModel(library: library, notebookID: book.id)
        XCTAssertEqual(model.boardMarkers.filter { $0.paper != nil }.count, 5)
        XCTAssertGreaterThan(model.strokeCount, 0)
        let editor = NotebookEditorView(model: model, backTitle: Text(verbatim: "Back"), onClose: {})
            .environment(LibraryStore(backend: library))
        try capture("whiteboard", editor, area: .whiteboard) { window in
            guard let canvas = model.canvas, canvas.window === window, canvas.pageView.pageImage != nil else { return false }
            if self.phone, canvas.scrollView.zoomScale == 1 {
                canvas.show(pageRect: frame.union(CGRect(x: 330, y: -35, width: 170, height: 130)), animated: false)
                return false
            }
            return true
        }
    }

    func testPreviewGridContainsFourteenAudienceSlides() throws {
        let library = try library()
        let note = try library.createNote(in: "", title: "Finite-time Carnot engines")
        let text = [
            "# Finite-time Carnot engines\n\nHow fast can a heat engine run?",
            "## Why finite time?\n\n- Heat exchange takes time\n- Real engines deliver power",
            "## The Carnot limit\n\nη = 1 − T꜀ / Tₕ",
            "## The endoreversible model\n\nExternal heat transfer limits the engine.",
            "## Heat flow on the hot side\n\nQₕ = Kₕ (Tₕ − T₁)",
            "## Power against efficiency\n\nPower vanishes at both ends.",
            "## Efficiency at maximum power\n\nη = 1 − √(T꜀ / Tₕ)",
            "## Our example\n\n| Hot | Cold |\n| --- | --- |\n| 500 K | 300 K |",
            "## Real power plants\n\n- Steam\n- Gas turbine",
            "## Where entropy is produced\n\nHeat flow needs a temperature difference.",
            "## Low-dissipation engines\n\nW = Qₕ − Q꜀",
            "## Bounds for our example\n\n0.20 ≤ η ≤ 0.25",
            "## Takeaways\n\nMore time allows smaller losses.",
            "## Questions\n\nNote: Speaker discussion"
        ].joined(separator: "\n\n---\n\n")
        let deck = try SlideSplitter.lumenDeck(notePath: note.path, text: text, mode: .dividers, knowledge: library)
        XCTAssertEqual(deck.slides.count, 14)
        XCTAssertEqual(LumenSlides.caption(try XCTUnwrap(deck.slides.last)), "Questions")
        let grid = ReviewGrid(deck: deck)
        try capture("slides", grid, area: .slides) { window in
            func webViews(_ view: UIView) -> [WKWebView] {
                if let web = view as? WKWebView { return [web] }
                return view.subviews.flatMap(webViews)
            }
            let loaded = webViews(window)
            return !loaded.isEmpty && loaded.allSatisfy { $0.url != nil && !$0.isLoading && $0.estimatedProgress == 1 }
        }
    }

    func testProblemSetUsesRealPageInk() throws {
        let library = try library()
        let item = try library.createNotebook(title: "Problem set 6")
        let book = try library.openNotebook(id: item.id)
        let info = try XCTUnwrap(book.pages().first)
        let page = try book.openPage(id: info.id)
        let style = InkStyle(tool: .ballpoint, color: "#1B2547FF", width: 1.4)
        for (i, line) in ["v = 3", "t = 2.5", "s = v × t =", "5 × 7 =", "x² − 5x + 6 = 0", "sin 30 ="].enumerated() {
            for samples in DemoContent.inkRows(line, at: CGPoint(x: 68, y: 70 + 54 * i), size: 19) {
                _ = try page.addStroke(style: style, points: samples)
            }
        }
        try page.save()
        try XCTUnwrap(book as? InkToolsNotebookBackend).setLiveMathMode(pageID: info.id, mode: .page)
        let model = try NotebookEditorModel(library: library, notebookID: item.id)
        XCTAssertGreaterThan(model.strokeCount, 0)
        let editor = NotebookEditorView(model: model, backTitle: Text(verbatim: "Back"), onClose: {})
            .environment(LibraryStore(backend: library))
        try capture("math", editor, area: .math) { window in
            model.canvas?.window === window && model.canvas?.pageView.pageImage != nil && model.liveMathMode == .page
        }
    }
}

private struct ReviewGrid: View {
    let deck: SlideDeckInfo
    @Environment(\.inkColors) private var colors
    @State private var selected: Int?

    var body: some View {
        LumenDeckGrid(title: "Finite-time Carnot engines", deck: deck, colors: colors,
                      mode: .dividers, selected: $selected, edit: {}, split: {}, export: {}, present: { _ in })
    }
}
#endif
