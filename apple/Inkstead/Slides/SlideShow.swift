// SPDX-License-Identifier: GPL-3.0-or-later

import CoreText
import Observation
import PencilKit
import SwiftUI
import UIKit
import WebKit

// Slides from a Markdown note (MD-20, LRN-12): `---` between slides,
// "Note:" for speaker notes. One presentation runs at a time through
// `PresentationHost`. With an external display the audience sees the slide
// there and the iPad shows the presenter view (current, next, notes,
// timer). Ink drawn on a slide fades after a few seconds, and the laser
// pointer leaves a red trail that fades after 1.5 seconds (LRN-11). Arrow
// keys, space and Page Up/Down come from keyboards and presentation clickers.

/// How a Markdown note is split into slides (`3:md-present-split`).
enum SlideSplitMode: String, CaseIterable, Identifiable {
    case dividers
    case heading1
    case heading2
    case singleScrolling

    var id: String { rawValue }

    /// The three explicit choices offered when a note has no `---` slide dividers.
    static let choices: [SlideSplitMode] = [.heading1, .heading2, .singleScrolling]

    var titleKey: LocalizedStringKey {
        switch self {
        case .dividers: "Split at dividers (---)"
        case .heading1: "Split at level 1 headings"
        case .heading2: "Split at level 2 headings"
        case .singleScrolling: "One scrolling slide"
        }
    }

    var systemImage: String {
        switch self {
        case .dividers: "minus"
        case .heading1: "textformat.size.larger"
        case .heading2: "textformat.size"
        case .singleScrolling: "scroll"
        }
    }
}

/// Splits Markdown text into slide chunks according to `SlideSplitMode` (`3:md-present-split`).
enum SlideSplitter {
    /// Separates leading YAML front matter (`--- ... ---`) from the note body.
    static func splitFrontMatter(_ text: String) -> (frontMatter: String, body: String) {
        let lines = text.components(separatedBy: "\n")
        guard lines.first?.trimmingCharacters(in: .whitespacesAndNewlines) == "---" else {
            return ("", text)
        }
        for index in 1..<lines.count {
            if lines[index].trimmingCharacters(in: .whitespacesAndNewlines) == "---" {
                let front = lines[0...index].joined(separator: "\n") + "\n"
                let rest = index + 1 < lines.count ? lines[(index + 1)...].joined(separator: "\n") : ""
                return (front, rest)
            }
        }
        return ("", text)
    }

    /// True when the note body contains a standalone `---` slide divider outside fenced code blocks.
    static func hasDividers(in text: String) -> Bool {
        let (_, body) = splitFrontMatter(text)
        var inFence = false
        for line in body.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inFence.toggle()
                continue
            }
            if !inFence && trimmed == "---" {
                return true
            }
        }
        return false
    }

    static func previewMode(in text: String) -> SlideSplitMode? {
        if hasDividers(in: text) { return .dividers }
        if chunks(in: text, mode: .heading1).count > 1 { return .heading1 }
        if chunks(in: text, mode: .heading2).count > 1 { return .heading2 }
        return chunks(in: text, mode: .singleScrolling).isEmpty ? nil : .singleScrolling
    }

    /// Splits the note body into raw Markdown chunks for `mode`.
    static func chunks(in text: String, mode: SlideSplitMode) -> [String] {
        let (_, body) = splitFrontMatter(text)
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBody.isEmpty else { return [] }
        switch mode {
        case .singleScrolling:
            return [trimmedBody]
        case .dividers:
            return splitLines(body) { trimmed in trimmed == "---" }
        case .heading1:
            return splitAtHeading(body, prefix: "# ")
        case .heading2:
            return splitAtHeading(body, prefix: "## ")
        }
    }

    /// Builds a `SlideDeckInfo` using `mode`.
    static func deck(notePath: String, text: String, mode: SlideSplitMode, knowledge: KnowledgeBackend) throws -> SlideDeckInfo {
        if mode == .dividers {
            return try knowledge.slides(notePath: notePath, text: text)
        }
        let (frontMatter, _) = splitFrontMatter(text)
        let parts = chunks(in: text, mode: mode)
        guard !parts.isEmpty else {
            return SlideDeckInfo(aspect: "16:9", theme: "default", rtl: MarkdownStyler.startsRightToLeft(text), slides: [])
        }
        if mode != .singleScrolling, parts.count > 1 {
            let prepared = frontMatter + parts.joined(separator: "\n\n---\n\n")
            return try knowledge.slides(notePath: notePath, text: prepared)
        }
        // Single scrolling slide or a single heading section: keep all content in one slide.
        let base = try knowledge.slides(notePath: notePath, text: text)
        let source = parts[0]
        let (visible, notes) = extractSpeakerNotes(source)
        let html = knowledge.markdownHTML(visible, notePath: notePath, theme: base.theme)
            ?? StubMarkdown.html(visible, resolve: { _ in nil })
        let slide = SlideEntry(start: 0, end: (source as NSString).length, html: html, notes: notes)
        return SlideDeckInfo(aspect: base.aspect, theme: base.theme, rtl: base.rtl, slides: [slide])
    }

    // A scrollable deck must use the same note-free HTML as the audience display.
    static func scrolling(_ source: SlideDeckInfo) -> SlideDeckInfo {
        guard let first = source.slides.first, let last = source.slides.last else { return source }
        var result = source
        result.slides = [SlideEntry(start: first.start, end: last.end,
                                    html: source.slides.map(\.html).joined(separator: "<hr>"),
                                    notes: source.slides.map(\.notes).filter { !$0.isEmpty }.joined(separator: "\n\n"))]
        return result
    }

    static func lumenDeck(notePath: String, text: String, mode: SlideSplitMode, knowledge: KnowledgeBackend) throws -> SlideDeckInfo {
        let original = try knowledge.slides(notePath: notePath, text: text)
        switch mode {
        case .dividers: return original
        case .singleScrolling: return scrolling(original)
        case .heading1, .heading2:
            guard chunks(in: text, mode: mode).count > 1 else { return original }
            let split = try deck(notePath: notePath, text: text, mode: mode, knowledge: knowledge)
            // A heading inside a multiline speaker comment must not turn its tail into slide content.
            let notes = split.slides.map(\.notes).joined(separator: "\n")
            guard original.slides.allSatisfy({ $0.notes.isEmpty || notes.contains($0.notes) }) else { return original }
            return split
        }
    }

    /// Counts must take the same speaker-note guard and scrolling path as the deck.
    /// KnowledgeBackend allows background calls. Keep the four renders serial.
    static func counts(notePath: String, text: String, knowledge: KnowledgeBackend) async -> [SlideSplitMode: Int] {
        let source = UncheckedSendable(knowledge)
        let work = Task.detached(priority: .userInitiated) {
            var result: [SlideSplitMode: Int] = [:]
            for mode in SlideSplitMode.allCases {
                if Task.isCancelled { break }
                result[mode] = try? lumenDeck(notePath: notePath, text: text, mode: mode, knowledge: source.value).slides.count
            }
            return result
        }
        return await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
    }

    private static func splitLines(_ body: String, isDivider: (String) -> Bool) -> [String] {
        var result: [String] = []
        var current: [String] = []
        var inFence = false
        for line in body.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inFence.toggle()
                current.append(line)
                continue
            }
            if !inFence && isDivider(trimmed) {
                let chunk = current.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !chunk.isEmpty { result.append(chunk) }
                current = []
            } else {
                current.append(line)
            }
        }
        let tail = current.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { result.append(tail) }
        return result
    }

    private static func splitAtHeading(_ body: String, prefix: String) -> [String] {
        var result: [String] = []
        var current: [String] = []
        var inFence = false
        for line in body.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inFence.toggle()
                current.append(line)
                continue
            }
            if !inFence && trimmed.hasPrefix(prefix) {
                let chunk = current.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !chunk.isEmpty { result.append(chunk) }
                current = [line]
            } else {
                current.append(line)
            }
        }
        let tail = current.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { result.append(tail) }
        return result
    }

    private static func extractSpeakerNotes(_ chunk: String) -> (visible: String, notes: String) {
        var visible: [String] = []
        var notes: [String] = []
        var inNotes = false
        for line in chunk.components(separatedBy: "\n") {
            if line.lowercased().hasPrefix("note:") {
                inNotes = true
                notes.append(String(line.dropFirst(5)))
                continue
            }
            if inNotes { notes.append(line) } else { visible.append(line) }
        }
        return (visible.joined(separator: "\n"), notes.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// The running presentation, shared by the device's view and the external display.
@MainActor
@Observable
final class PresentationHost {
    static let shared = PresentationHost()

    var deck: SlideDeckInfo?
    var splitMode: SlideSplitMode = .dividers
    var index = 0
    var blackout = false
    /// Current ink in presenter coordinates. Classic strokes fade, Lumen keeps them until End.
    var ink = PKDrawing()
    var pen: SlidePen = .red
    var penOn = false
    var marks: [Int: SlideMark] = [:]

    func setMark(_ drawing: PKDrawing, size: CGSize) {
        ink = drawing
        inkCanvasSize = size
        marks[index] = drawing.strokes.isEmpty ? nil : SlideMark(drawing: drawing, size: size)
    }
    var inkCanvasSize = CGSize(width: 1, height: 1)
    /// The laser pointer is on: a finger or the pencil points instead of
    /// turning the slide.
    var laserOn = false
    /// The laser trail in fractions of the slide; nil separates two touches.
    var laser: [SlideLaser.Point?] = []
    /// An external display scene is connected.
    var externalConnected = false
    var colors: Tokens.Color = Tokens.light

    var isScrollingSlide: Bool { splitMode == .singleScrolling }

    var current: SlideEntry? {
        guard let deck, deck.slides.indices.contains(index) else { return nil }
        return deck.slides[index]
    }

    var next: SlideEntry? {
        guard let deck, deck.slides.indices.contains(index + 1) else { return nil }
        return deck.slides[index + 1]
    }

    func go(_ step: Int) {
        guard let deck else { return }
        let target = min(max(0, index + step), deck.slides.count - 1)
        guard target != index else { return }
        index = target
        ink = marks[index]?.drawing ?? PKDrawing()
        if let mark = marks[index] { inkCanvasSize = mark.size }
        laser = []
        blackout = false
    }

    func end() {
        penOn = false
        pen = .red
        marks = [:]
        deck = nil
        splitMode = .dividers
        index = 0
        ink = PKDrawing()
        laserOn = false
        laser = []
        blackout = false
    }
}

// MARK: - Slide page

enum SlidePage {
    /// One slide as a page; sizes are in `vw`, so the slide scales with its view.
    /// When `scrolling` is true (`SlideSplitMode.singleScrolling`), the whole note scrolls vertically.
    static func document(_ slide: SlideEntry, deck: SlideDeckInfo, colors: Tokens.Color, scrolling: Bool = false, lumenPaper: Bool = false) -> String {
        var background = ReadingPage.hex(colors.surface)
        var text = ReadingPage.hex(colors.onSurface)
        var accent = ReadingPage.hex(colors.accent)
        if lumenPaper {
            (background, text, accent) = ("#FBFAF6", "#1B1F2A", "#2F5BD3")
        }
        switch deck.theme {
        case "dark": (background, text, accent) = ("#16161a", "#f2f2f4", "#8ab4ff")
        case "contrast": (background, text, accent) = ("#000000", "#ffffff", "#ffd60a")
        default: break
        }
        let ratio = 100 / deck.aspectRatio
        let layoutCSS = scrolling
            ? """
              html, body { margin: 0; padding: 0; height: 100%; overflow-y: auto; -webkit-overflow-scrolling: touch; background: \(background); color: \(text); }
              body { display: block; }
              article { box-sizing: border-box; width: 100%; min-height: 100%; max-width: none;
                        padding: 6vw 7vw; display: block; font-size: 2.4vw; line-height: 1.5; overflow: visible; }
              """
            : """
              html, body { margin: 0; padding: 0; height: 100%; overflow: hidden; background: \(background); color: \(text); }
              body { display: flex; align-items: center; justify-content: center; }
              article { box-sizing: border-box; width: 100vw; height: \(String(format: "%.3f", ratio))vw; max-width: none;
                        padding: 5vw 6vw; display: flex; flex-direction: column; justify-content: center;
                        font-size: 2.6vw; line-height: 1.45; overflow: hidden; }
              """
        return """
        <!doctype html>
        <html dir="\(deck.rtl ? "rtl" : "ltr")">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src file: data:; font-src file:; style-src 'unsafe-inline' file:;">
        <link rel="stylesheet" href="katex/katex.min.css">
        <style>
        \(ReadingPage.css(colors))
        \(ReadingRender.css(colors))
        \(layoutCSS)
        \(lumenPaper ? "article { color: \(text); background: \(background); } article h1, article h2, article h3 { color: inherit; font-family: Georgia, serif; }" : "")
        h1 { font-size: 5vw; line-height: 1.15; } h2 { font-size: 4vw; line-height: 1.2; } h3 { font-size: 3.2vw; line-height: 1.25; }
        a { color: \(accent); }
        img, svg { max-height: 40vw; }
        pre, code { font-size: 1.9vw; }
        </style>
        </head>
        <body><article>\(slide.html)</article></body>
        </html>
        """
    }
}

/// A slide in a web view with JavaScript off.
struct SlideWebView: UIViewRepresentable {
    let html: String
    var scrollable: Bool = false

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.dataDetectorTypes = []
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.isScrollEnabled = scrollable
        view.isUserInteractionEnabled = scrollable
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        view.scrollView.isScrollEnabled = scrollable
        view.isUserInteractionEnabled = scrollable
        guard context.coordinator.loaded != html else { return }
        context.coordinator.loaded = html
        let folder = URL.cachesDirectory.appendingPathComponent("Reading", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        ReadingPage.copyFonts(to: folder)
        _ = ReadingRender.copyKatex(to: folder)
        let url = context.coordinator.file ?? folder.appendingPathComponent("slide-" + UUID().uuidString + ".html")
        context.coordinator.file = url
        if (try? Data(html.utf8).write(to: url, options: .atomic)) != nil {
            view.loadFileURL(url, allowingReadAccessTo: URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true))
        } else {
            view.loadHTMLString(html, baseURL: nil)
        }
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        if let file = coordinator.file { try? FileManager.default.removeItem(at: file) }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var loaded = ""
        var file: URL?
    }
}

/// The audience's view of the current slide, with the presenter's ink.
/// The laser pointer on slides (LRN-11): a red dot with a trail that fades
/// after `fade` seconds, drawn on the device and on an external display.
enum SlideLaser {
    struct Point {
        /// x and y in fractions of the slide.
        var at: CGPoint
        var time: TimeInterval
    }

    static let fade: TimeInterval = 1.5
    static let color = Tokens.Ink.inkRed

    /// Draws the trail of `points` at `now` into a slide of `size`.
    static func draw(_ points: [Point?], now: TimeInterval, size: CGSize, in context: inout GraphicsContext) {
        var previous: Point?
        var last: Point?
        for point in points {
            guard let point, now - point.time <= fade else {
                previous = nil
                continue
            }
            if let previous {
                let alpha = max(0, 1 - (now - point.time) / fade) * 0.8
                var path = Path()
                path.move(to: CGPoint(x: previous.at.x * size.width, y: previous.at.y * size.height))
                path.addLine(to: CGPoint(x: point.at.x * size.width, y: point.at.y * size.height))
                context.stroke(path, with: .color(color.opacity(alpha)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            }
            previous = point
            last = point
        }
        if let last, points.last.flatMap({ $0 }) != nil {
            let center = CGPoint(x: last.at.x * size.width, y: last.at.y * size.height)
            context.fill(Path(ellipseIn: CGRect(x: center.x - 12, y: center.y - 12, width: 24, height: 24)), with: .color(color.opacity(0.3)))
            context.fill(Path(ellipseIn: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10)), with: .color(color))
        }
    }
}

/// The laser's trail over a slide, redrawn every frame while it is on.
struct SlideLaserLayer: View {
    let host: PresentationHost

    var body: some View {
        if host.laserOn {
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    SlideLaser.draw(host.laser, now: timeline.date.timeIntervalSinceReferenceDate, size: size, in: &context)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

/// Takes the touches for the laser while it is on.
struct SlideLaserInput: View {
    let host: PresentationHost

    var body: some View {
        GeometryReader { geometry in
            Color.clear
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let size = geometry.size
                        let at = CGPoint(x: value.location.x / max(1, size.width), y: value.location.y / max(1, size.height))
                        let now = Date.now.timeIntervalSinceReferenceDate
                        host.laser.removeAll { $0.map { now - $0.time > SlideLaser.fade } ?? false }
                        host.laser.append(SlideLaser.Point(at: at, time: now))
                    }
                    .onEnded { _ in host.laser.append(nil) })
        }
    }
}

struct AudienceSlideView: View {
    let host: PresentationHost
    var localPen = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black // ink-content: the audience screen is black around the slide, as a projector shows it
                if let deck = host.deck, let slide = host.current, !host.blackout {
                    let size = fit(deck.aspectRatio, in: geometry.size)
                    ZStack {
                        SlideWebView(html: SlidePage.document(slide, deck: deck, colors: host.colors, scrolling: host.isScrollingSlide, lumenPaper: LumenSlides.isOn),
                                     scrollable: host.isScrollingSlide)
                        if !host.ink.strokes.isEmpty && !(localPen && host.penOn) {
                            let scale = size.width / max(1, host.inkCanvasSize.width)
                            Image(uiImage: host.ink.image(from: CGRect(origin: .zero, size: host.inkCanvasSize), scale: scale * 2))
                                .resizable()
                                .allowsHitTesting(false)
                        }
                        SlideLaserLayer(host: host)
                    }
                    .frame(width: size.width, height: size.height)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
    }

    private func fit(_ ratio: CGFloat, in size: CGSize) -> CGSize {
        size.width / size.height > ratio
            ? CGSize(width: size.height * ratio, height: size.height)
            : CGSize(width: size.width, height: size.width / ratio)
    }
}

// MARK: - The presentation screen

struct SlideShowView: View {
    let library: LibraryBackend
    let notePath: String
    let text: String
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var host = PresentationHost.shared
    @State private var splitMode: SlideSplitMode = .dividers
    @State private var choosingSplit = false
    @State private var counts: [SlideSplitMode: Int]?
    @State private var selectedSlide: Int?
    @State private var failure: String?
    @State private var started = Date()
    @Environment(\.isSceneCaptured) private var sceneCaptured
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var captured = false
    @State private var preview: SlideDeckInfo?
    @State private var choice = SlideViewChoice.automatic
    @State private var timer = SlideTimer()
    @State private var pdfPanel = false
    @State private var makingPDF = false
    @State private var exportingNotes = false
    @State private var pdfFailed = false
    @State private var confirmEnd = false
    @State private var generation = UUID()

    @State private var exporting: URL?
    @FocusState private var focused: Bool

    private var sharedScreen: Bool { captured || (LumenSlides.isOn && sceneCaptured) }
    private var showPresenter: Bool {
        (LumenSlides.isOn ? choice : .automatic).showsNotes(connected: host.externalConnected, captured: sharedScreen)
    }

    var body: some View {
        Group {
            if choosingSplit && !LumenSlides.isOn {
                classicSplitChooser
            } else if let preview, LumenSlides.isOn {
                LumenDeckGrid(title: LibraryPath.stem(notePath), deck: preview, colors: colors, mode: splitMode, selected: $selectedSlide,
                              edit: close, split: { choosingSplit = true }, export: { pdfPanel = true },
                              present: { begin(preview, at: $0) })
            } else if host.deck != nil {
                if showPresenter {
                    presenter
                } else {
                    // Mirrored or recorded (sceneCaptureState): the slide only, never the notes.
                    stage(showsControls: !sharedScreen)
                }
            } else if let failure, LumenSlides.isOn, failure == KL.tr("There are no slides in this note.") {
                // Lumen: no slides is a state of the note, not an error; the way on is the note itself.
                ScrollView {
                    LumenSlidesEmptyState(message: failure, onEditNote: close, onSplit: { choosingSplit = true })
                }
                .scrollBounceBehavior(.basedOnSize)
                .defaultScrollAnchor(.center, for: .alignment)
            } else if let failure {
                ContentUnavailableView {
                    Label { Text(k: "This note can't be shown as slides") } icon: { Image(systemName: "play.rectangle") }
                } description: {
                    Text(verbatim: failure)
                } actions: {
                    InkButton(action: close) { Text(k: "Close") }
                }
            } else {
                ProgressView()
            }
        }
        .background(Color.black) // ink-content: the presenter's stage is black, like the audience screen
        .background(SceneCaptureReader(captured: $captured))
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.rightArrow, .downArrow, .space, .pageDown, .return]) { _ in host.go(1); return .handled }
        .onKeyPress(keys: [.leftArrow, .upArrow, .pageUp, .delete]) { _ in host.go(-1); return .handled }
        .onKeyPress(keys: [.escape]) { _ in close(); return .handled }
        .onKeyPress(characters: CharacterSet(charactersIn: "bB.")) { _ in host.blackout.toggle(); return .handled }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .task {
            focused = true
            host.colors = colors
            if LumenSlides.isOn {
                let mode = await Task.detached(priority: .userInitiated) { [text] in SlideSplitter.previewMode(in: text) }.value
                guard !Task.isCancelled else { return }
                if let mode {
                    await loadDeck(mode: mode)
                } else {
                    failure = KL.tr("There are no slides in this note.")
                }
            } else if SlideSplitter.hasDividers(in: text) {
                await loadDeck(mode: .dividers)
            } else {
                choosingSplit = true
            }
        }
        .interactiveDismissDisabled(LumenSlides.isOn && !host.marks.isEmpty)
        .overlay { if makingPDF { ProgressView().padding().background(.regularMaterial, in: Capsule()) } }
        .sheet(isPresented: AppLockController.shared.protectedPresentation(
            Binding(get: { LumenSlides.isOn && choosingSplit }, set: { choosingSplit = $0 }), blocked: false
        )) {
            splitChooser
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .inkThemed()
        }
        .sheet(isPresented: AppLockController.shared.protectedPresentation($pdfPanel, blocked: false)) {
            SlidePDFPanel(hasMarks: !host.marks.isEmpty, captured: sharedScreen) { options in
                pdfPanel = false
                makePDF(options)
            }
        }
        .alert(LumenSlidesStrings.tr("Could not create the PDF."), isPresented: $pdfFailed) {}
        .confirmationDialog(LumenSlidesStrings.tr("Discard pen marks?"), isPresented: $confirmEnd, titleVisibility: .visible) {
            InkMenuItemButton(action: { pdfPanel = true }) { Text(k: "Export as PDF") }
            InkMenuItemButton(role: .destructive, action: finish) { Text(verbatim: LumenSlidesStrings.tr("End and discard")) }
        } message: {
            Text(verbatim: LumenSlidesStrings.tr("Export a copy with marks before ending the presentation."))
        }
        .sheet(item: AppLockController.shared.protectedPresentation(
            Binding(get: { exporting.map(ExportItem.init) }, set: { exporting = $0?.url }), blocked: nil
        )) { item in
            if LumenSlides.isOn {
                ShareSheet(items: [item.url]) { _ in
                    Self.removeExport(item.url)
                }
                .onDisappear { Self.removeExport(item.url) }
            } else {
                ShareSheet(items: [item.url])
            }
        }
        .onChange(of: sharedScreen) { _, captured in
            if captured && exportingNotes { exporting = nil }
        }
        .onDisappear { generation = UUID(); host.end() }
    }

    private func begin(_ deck: SlideDeckInfo, at index: Int) {
        host.splitMode = splitMode
        host.deck = deck
        host.index = index
        preview = nil
        started = Date()
        timer = SlideTimer(now: started)
    }

    private func buildDeck(_ mode: SlideSplitMode, knowledge: KnowledgeBackend) async throws -> SlideDeckInfo {
        if LumenSlides.isOn {
            let source = UncheckedSendable(knowledge)
            return try await Task.detached(priority: .userInitiated) { [notePath, text] in
                try SlideSplitter.lumenDeck(notePath: notePath, text: text, mode: mode, knowledge: source.value)
            }.value
        }
        return try SlideSplitter.deck(notePath: notePath, text: text, mode: mode, knowledge: knowledge)
    }

    private func loadDeck(mode: SlideSplitMode) async {
        generation = UUID()
        let request = generation
        selectedSlide = nil
        choosingSplit = false
        preview = nil
        splitMode = mode
        failure = nil
        do {
            guard let knowledge = library.knowledge else { return }
            let deck = try await buildDeck(mode, knowledge: knowledge)
            guard !Task.isCancelled, generation == request else { return }
            guard !deck.slides.isEmpty else { failure = KL.tr("There are no slides in this note."); return }
            if LumenSlides.isOn {
                preview = deck
            } else {
                begin(deck, at: 0)
            }
            await prerender(deck, mode: mode)
        } catch {
            guard !Task.isCancelled, generation == request else { return }
            failure = error.userMessage
        }
    }

    @ViewBuilder
    private var splitChooser: some View {
        ScrollView {
            LumenSlideSplitChooser(
                modes: SlideSplitMode.allCases, count: { counts?[$0] },
                current: preview == nil ? nil : splitMode, loading: counts == nil,
                onChoose: { mode in Task { await loadDeck(mode: mode) } },
                onCancel: { choosingSplit = false }
            )
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center, for: .alignment)
        .background(colors.surfaceGrouped.ignoresSafeArea())
        .task {
            guard counts == nil, let knowledge = library.knowledge else { return }
            let values = await SlideSplitter.counts(notePath: notePath, text: text, knowledge: knowledge)
            if !Task.isCancelled { counts = values }
        }
    }

    private var classicSplitChooser: some View {
        VStack(spacing: Tokens.Spacing.s4) {
            VStack(spacing: Tokens.Spacing.s2) {
                Text(k: "Present as slides")
                    .font(.reading(.title3, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                Text(k: "Choose how to split this note into slides.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            VStack(spacing: Tokens.Spacing.s2) {
                ForEach(SlideSplitMode.choices) { mode in
                    let count = SlideSplitter.chunks(in: text, mode: mode).count
                    InkTapArea {
                        Task { await loadDeck(mode: mode) }
                    } label: {
                        HStack(spacing: Tokens.Spacing.s3) {
                            Image(systemName: mode.systemImage)
                                .foregroundStyle(colors.accent)
                                .frame(width: 24)
                            Text(mode.titleKey, tableName: "Knowledge")
                                .font(.body.weight(.medium))
                                .foregroundStyle(colors.onSurface)
                            Spacer(minLength: Tokens.Spacing.s3)
                            Text(k: count == 1 ? "1 slide" : "\(count) slides")
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                        .padding(.horizontal, Tokens.Spacing.s4)
                        .frame(minHeight: 52)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))
                    }
                    .accessibilityIdentifier("slides.split.\(mode.rawValue)")
                }
            }
            InkButton(variant: .secondary, action: close) { Text(k: "Cancel") }
                .accessibilityIdentifier("slides.split.cancel")
        }
        .padding(Tokens.Spacing.s6)
        .frame(maxWidth: 460)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
        .padding(Tokens.Spacing.s4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("slides.splitChooser")
    }

    private var splitModeMenu: some View {
        let modes: [SlideSplitMode] = SlideSplitter.hasDividers(in: text) ? SlideSplitMode.allCases : SlideSplitMode.choices
        return InkMenuButton {
            ForEach(modes) { mode in
                InkMenuItemButton {
                    Task { await loadDeck(mode: mode) }
                } label: {
                    Label {
                        Text(mode.titleKey, tableName: "Knowledge")
                    } icon: {
                        Image(systemName: mode == splitMode ? "checkmark" : mode.systemImage)
                    }
                }
            }
        } label: {
            if LumenSlides.isOn {
                LumenSlideToolLabel(systemImage: "rectangle.split.1x2")
            } else {
                Image(systemName: "rectangle.split.1x2")
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
        }
        .accessibilityLabel(Text(k: "Slide split"))
        .accessibilityIdentifier("slides.splitMode")
    }

    private func close() {
        if LumenSlides.isOn && !host.marks.isEmpty { confirmEnd = true } else { finish() }
    }

    private func finish() {
        host.end()
        onClose()
    }

    /// Formulas and diagrams in the slides go into the render cache first,
    /// then the deck is built again so every slide shows them.
    private func prerender(_ deck: SlideDeckInfo, mode: SlideSplitMode) async {
        let request = generation
        let pending = ReadingRender.pending(in: deck.slides.map(\.html).joined())
        guard await ReadingRender.fill(pending, library: library), let knowledge = library.knowledge,
              request == generation, let fresh = try? await buildDeck(mode, knowledge: knowledge) else { return }
        guard request == generation, !fresh.slides.isEmpty else { return }
        if preview != nil { preview = fresh; return }
        guard host.deck != nil else { return }
        let index = host.index
        host.deck = fresh
        host.index = min(index, fresh.slides.count - 1)
    }

    // MARK: Stage

    private func stage(showsControls: Bool) -> some View {
        GeometryReader { geometry in
            ZStack {
                AudienceSlideView(host: host, localPen: showsControls)
                if showsControls {
                    if !host.isScrollingSlide {
                        if !LumenSlides.isOn || (host.penOn && !host.blackout) {
                            SlideInkCanvas(host: host, size: slideSize(in: geometry.size))
                                .id(LumenSlides.isOn ? host.index : 0)
                                .frame(width: slideSize(in: geometry.size).width, height: slideSize(in: geometry.size).height)
                        }
                        HStack(spacing: 0) {
                            Color.clear.contentShape(Rectangle()).onTapGesture { host.go(-1) }
                                .accessibilityLabel(Text(k: "Previous slide"))
                            Color.clear.contentShape(Rectangle()).onTapGesture { host.go(1) }
                                .accessibilityLabel(Text(k: "Next slide"))
                        }
                        .allowsHitTesting(!host.penOn)
                        .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { value in
                            let forward = value.translation.width < 0
                            host.go((forward != (host.deck?.rtl ?? false)) ? 1 : -1)
                        })
                    }
                    if host.laserOn {
                        SlideLaserInput(host: host)
                            .frame(width: slideSize(in: geometry.size).width, height: slideSize(in: geometry.size).height)
                    }
                    if LumenSlides.isOn {
                        lumenBar
                    } else {
                    VStack {
                        HStack {
                            InkIconButton(Text(k: "End presentation"), systemImage: "xmark", action: close)
                            Spacer()
                            Text(verbatim: counter).monospacedDigit()
                            Spacer()
                            splitModeMenu
                            InkToggle(isOn: Binding(get: { host.laserOn }, set: { host.laserOn = $0; host.laser = [] }), kind: .tool) {
                                Label(CanvasL10n.tr("Laser pointer"), systemImage: host.laserOn ? "smallcircle.filled.circle.fill" : "smallcircle.filled.circle")
                            }
                            .accessibilityIdentifier("slides.laser")
                            .padding(.trailing, Tokens.Spacing.s4)
                            InkIconButton(Text(k: "Export as PDF"), systemImage: "square.and.arrow.up", action: exportPDF)
                        }
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.85))
                        .padding()
                        Spacer()
                    }
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    /// Lumen (board "Slide only"): one solid bar at the slide's foot, back, where you are, forward, the tools, End.
    private var lumenBar: some View {
        let count = host.deck?.slides.count ?? 0
        return VStack {
            Spacer()
            if host.penOn { palette }
            LumenSlideControlBar(
                counter: LumenSlides.counter(index: host.index, count: count),
                canGoBack: host.index > 0,
                canGoForward: host.index < count - 1,
                onBack: { host.go(-1) },
                onForward: { host.go(1) },
                onEnd: close
            ) {
                penButton
                laserButton
                InkMenuButton {
                    InkMenuItemButton { choice = .presenter } label: {
                        Label(LumenSlidesStrings.tr("Presenter view"), systemImage: "rectangle.on.rectangle")
                    }
                    .accessibilityIdentifier("slides.view.presenter")
                    InkMenuItemButton { pdfPanel = true } label: { KLabel("Export as PDF", systemImage: "square.and.arrow.up") }
                        .accessibilityIdentifier("slides.export")
                } label: {
                    LumenSlideToolLabel(systemImage: "ellipsis")
                }
                .accessibilityLabel(Text("More"))
                .accessibilityIdentifier("slides.more")
            }
            .padding(.horizontal, Tokens.Spacing.s2)
            .padding(.bottom, Tokens.Spacing.s6)
        }
    }

    private func slideSize(in size: CGSize) -> CGSize {
        let ratio = host.deck?.aspectRatio ?? 16 / 9
        return size.width / size.height > ratio
            ? CGSize(width: size.height * ratio, height: size.height)
            : CGSize(width: size.width, height: size.width / ratio)
    }

    private var counter: String {
        "\(host.index + 1) / \(host.deck?.slides.count ?? 0)"
    }

    // MARK: Presenter view

    @ViewBuilder
    private var presenter: some View {
        if LumenSlides.isOn {
            lumenPresenter
        } else {
            classicPresenter
        }
    }

    private var palette: some View {
        SlidePalette(pen: Binding(get: { host.pen }, set: { host.pen = $0 }), hasInk: !host.ink.strokes.isEmpty) {
            host.setMark(PKDrawing(strokes: Array(host.ink.strokes.dropLast())), size: host.inkCanvasSize)
        } clear: {
            host.setMark(PKDrawing(), size: host.inkCanvasSize)
        }
    }

    @ViewBuilder private var penButton: some View {
        if !host.isScrollingSlide {
            InkTapArea {
                host.laserOn = false
                host.laser = []
                host.penOn.toggle()
            } label: { LumenSlideToolLabel(systemImage: "pencil.tip", isOn: host.penOn) }
            .accessibilityLabel(Text(verbatim: LumenSlidesStrings.tr("Pen")))
            .accessibilityAddTraits(host.penOn ? .isSelected : [])
            .accessibilityIdentifier("slides.pen")
        }
    }

    private var laserButton: some View {
        InkTapArea {
            host.penOn = false
            host.laserOn.toggle()
            host.laser = []
        } label: { LumenSlideToolLabel(systemImage: "smallcircle.filled.circle", isOn: host.laserOn) }
        .accessibilityLabel(Text(verbatim: CanvasL10n.tr("Laser pointer")))
        .accessibilityAddTraits(host.laserOn ? .isSelected : [])
        .accessibilityIdentifier("slides.laser")
    }

    private var lumenPresenter: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 850 && !typeSize.isAccessibilitySize
            let width = max(1, geometry.size.width - 32)
            ScrollView {
                VStack(spacing: Tokens.Spacing.s3) {
                    HStack {
                        InkTapArea(action: close) { LumenPresenterEndLabel() }
                            .accessibilityLabel(Text(k: "End presentation"))
                            .accessibilityIdentifier("slides.presenter.end")
                        Spacer()
                        SlideTimerControls(timer: $timer)
                    }
                    HStack {
                        Text(verbatim: LumenSlides.slideOf(index: host.index, count: host.deck?.slides.count ?? 0))
                            .font(.headline.monospacedDigit())
                        Spacer()
                        InkButton(variant: .secondary) { choice = .slide } label: {
                            Text(verbatim: LumenSlidesStrings.tr("Slide only"))
                        }
                        .accessibilityIdentifier("slides.view.slide")
                    }
                    let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 20)) : AnyLayout(VStackLayout(spacing: 16))
                    layout {
                        presenterSlide(width: wide ? width * 0.62 : width)
                        presenterDetails(wide: wide)
                    }
                }
                .padding(16)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .environment(\.inkColors, LumenPresenterLook.colors)
        .foregroundStyle(LumenPresenterLook.colors.onSurface)
    }

    private func presenterSlide(width: CGFloat) -> some View {
        VStack(spacing: Tokens.Spacing.s3) {
            if let deck = host.deck, let slide = host.current {
                let size = CGSize(width: width, height: width / deck.aspectRatio)
                ZStack {
                    SlideWebView(html: SlidePage.document(slide, deck: deck, colors: host.colors, scrolling: host.isScrollingSlide, lumenPaper: LumenSlides.isOn),
                                 scrollable: host.isScrollingSlide)
                    if !host.isScrollingSlide {
                        SlideInkCanvas(host: host, size: size)
                            .id(host.index)
                            .allowsHitTesting(host.penOn)
                    }
                    SlideLaserLayer(host: host)
                    if host.laserOn { SlideLaserInput(host: host) }
                }
                .frame(width: width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
            }
            HStack(spacing: Tokens.Spacing.s1) {
                InkIconButton(Text(k: "Previous slide"), systemImage: "chevron.backward") { host.go(-1) }
                    .disabled(host.index == 0)
                InkTapArea { host.go(1) } label: { LumenPresenterNextLabel() }
                    .disabled(host.next == nil)
                    .accessibilityLabel(Text(k: "Next slide"))
                Spacer(minLength: 0)
                if host.externalConnected {
                    InkIconButton(Text(k: host.blackout ? "Show slide" : "Black screen"), systemImage: "rectangle.fill") {
                        host.blackout.toggle()
                    }
                    .accessibilityAddTraits(host.blackout ? .isSelected : [])
                }
                laserButton
                penButton
            }
            if host.penOn { palette }
        }
        .frame(width: width)
    }

    private func presenterDetails(wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack {
                Text(k: host.next == nil ? "Last slide" : "Next").font(.subheadline.bold())
                Spacer()
                InkIconButton(Text(k: "Export as PDF"), systemImage: "square.and.arrow.up") { pdfPanel = true }
                    .accessibilityIdentifier("slides.presenter.export")
            }
            if let deck = host.deck, let next = host.next {
                SlideWebView(html: SlidePage.document(next, deck: deck, colors: host.colors, lumenPaper: LumenSlides.isOn))
                    .aspectRatio(deck.aspectRatio, contentMode: .fit)
                    .frame(maxWidth: wide ? .infinity : 180)
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
            }
            LumenPresenterNotesCard(notes: host.current?.notes ?? "")
                .frame(minHeight: wide ? 300 : 210)
        }
        .frame(maxWidth: .infinity)
    }

    private var classicPresenter: some View {
        GeometryReader { geometry in
            HStack(alignment: .top, spacing: Tokens.Spacing.s4) {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                    if let deck = host.deck, let slide = host.current {
                        let width = geometry.size.width * 0.6
                        ZStack {
                            SlideWebView(html: SlidePage.document(slide, deck: deck, colors: host.colors, scrolling: host.isScrollingSlide, lumenPaper: LumenSlides.isOn),
                                         scrollable: host.isScrollingSlide)
                            if !host.isScrollingSlide {
                                SlideInkCanvas(host: host, size: CGSize(width: width, height: width / deck.aspectRatio))
                            }
                            SlideLaserLayer(host: host)
                            if host.laserOn { SlideLaserInput(host: host) }
                        }
                        .frame(width: width, height: width / deck.aspectRatio)
                        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m))
                    }
                    HStack(spacing: Tokens.Spacing.s3) {
                        InkButton(variant: .secondary) { host.go(-1) } label: { Image(systemName: "chevron.backward").frame(width: 56, height: 44) }
                            .accessibilityLabel(Text(k: "Previous slide"))
                        InkButton(variant: .secondary) { host.go(1) } label: { Image(systemName: "chevron.forward").frame(width: 56, height: 44) }
                            .accessibilityLabel(Text(k: "Next slide"))
                        InkButton(variant: .secondary) { host.blackout.toggle() } label: {
                            KLabel(host.blackout ? "Show slide" : "Black screen", systemImage: "rectangle.fill")
                        }
                        InkToggle(isOn: Binding(get: { host.laserOn }, set: { host.laserOn = $0; host.laser = [] }), kind: .tool) {
                            Label(CanvasL10n.tr("Laser pointer"), systemImage: "smallcircle.filled.circle")
                        }
                        .accessibilityIdentifier("slides.presenter.laser")
                        Spacer()
                        Text(verbatim: counter).monospacedDigit()
                        TimelineView(.periodic(from: started, by: 1)) { context in
                            Text(verbatim: Duration.seconds(context.date.timeIntervalSince(started).rounded())
                                .formatted(.time(pattern: .minuteSecond)))
                                .monospacedDigit()
                        }
                    }
                    .font(.headline)
                }
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                    Text(k: "Next").font(.caption).foregroundStyle(.white.opacity(0.6))
                    if let deck = host.deck, let next = host.next {
                        SlideWebView(html: SlidePage.document(next, deck: deck, colors: host.colors, lumenPaper: LumenSlides.isOn))
                            .aspectRatio(deck.aspectRatio, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.s))
                    } else {
                        Text(k: "Last slide").foregroundStyle(.white.opacity(0.6))
                    }
                    Text(k: "Speaker notes").font(.caption).foregroundStyle(.white.opacity(0.6))
                    ScrollView {
                        Text(verbatim: host.current?.notes ?? "")
                            .font(.reading(.title3))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack {
                        splitModeMenu
                        Spacer()
                        InkButton(variant: .secondary, action: exportPDF) { KLabel("Export as PDF", systemImage: "square.and.arrow.up") }
                        InkButton(variant: .secondary, role: .destructive, action: close) { KLabel("End", systemImage: "xmark") }
                    }
                }
            }
            .padding(Tokens.Spacing.s6)
            .foregroundStyle(.white)
        }
    }

    private static func removeExport(_ url: URL) {
        let directory = url.deletingLastPathComponent()
        guard UUID(uuidString: directory.lastPathComponent) != nil else { return }
        try? FileManager.default.removeItem(at: directory)
    }

    private func makePDF(_ options: SlidePDFOptions) {
        guard !makingPDF, let deck = preview ?? host.deck else { return }
        makingPDF = true
        exportingNotes = options.layout == .notes
        let request = generation
        let marks = host.marks
        Task {
            let url = await SlideExport.pdf(deck, colors: host.colors, name: LibraryPath.stem(notePath),
                                            options: options, marks: marks)
            makingPDF = false
            guard generation == request, !(exportingNotes && sharedScreen) else {
                if let url { Self.removeExport(url) }
                return
            }
            exporting = url
            pdfFailed = url == nil
        }
    }

    private func exportPDF() {
        guard let deck = host.deck else { return }
        Task {
            exporting = await SlideExport.pdf(deck, colors: host.colors, name: LibraryPath.stem(notePath))
        }
    }
}

private struct ExportItem: Identifiable {
    let url: URL
    var id: URL { url }
}

struct SlideMark {
    let drawing: PKDrawing
    let size: CGSize

    func scaled(to width: CGFloat) -> PKDrawing {
        let scale = width / max(1, size.width)
        return drawing.transformed(using: CGAffineTransform(scaleX: scale, y: scale))
    }
}

// MARK: - Slide ink

/// A canvas over the slide: the pencil draws, the strokes fade after
/// `slides.inkSeconds`, and a double tap on the pencil goes to the next slide.
struct SlideInkCanvas: UIViewRepresentable {
    let host: PresentationHost
    let size: CGSize

    func makeCoordinator() -> Coordinator { Coordinator(host: host) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = .pencilOnly
        canvas.tool = PKInkingTool(.marker, color: .systemRed, width: 6)
        canvas.delegate = context.coordinator
        canvas.isScrollEnabled = false
        let pencil = UIPencilInteraction()
        pencil.delegate = context.coordinator
        canvas.addInteraction(pencil)
        context.coordinator.canvas = canvas
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        if LumenSlides.isOn {
            canvas.drawingPolicy = .anyInput
            let pen = host.pen
            if context.coordinator.pen != pen {
                context.coordinator.pen = pen
                canvas.tool = PKInkingTool(pen == .highlighter ? .marker : .pen, color: UIColor(pen.color),
                                           width: pen == .highlighter ? 18 : 3)
            }
            let coordinator = context.coordinator
            if coordinator.size != size || canvas.drawing.strokes.count != host.ink.strokes.count {
                coordinator.size = size
                canvas.drawing = host.marks[host.index]?.scaled(to: size.width) ?? PKDrawing()
            }
            return
        }
        host.inkCanvasSize = size
        if host.ink.strokes.isEmpty, !canvas.drawing.strokes.isEmpty {
            canvas.drawing = PKDrawing()
        }
    }

    @MainActor
    final class Coordinator: NSObject, PKCanvasViewDelegate, UIPencilInteractionDelegate {
        let host: PresentationHost
        weak var canvas: PKCanvasView?
        private var fade: Task<Void, Never>?

        var pen: SlidePen?
        var size: CGSize = .zero
        let index: Int

        init(host: PresentationHost) {
            self.host = host
            index = host.index
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            if LumenSlides.isOn {
                guard host.deck != nil, index == host.index, size.width > 0,
                      canvasView.drawing.strokes.count != host.ink.strokes.count else { return }
                host.setMark(canvasView.drawing, size: size)
                return
            }
            host.ink = canvasView.drawing
            fade?.cancel()
            guard !canvasView.drawing.strokes.isEmpty else { return }
            let seconds = Double(max(1, KnowledgeSettings.shared.slideInkSeconds))
            fade = Task { [weak self, weak canvasView] in
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled, let canvasView else { return }
                InkMotion.animate(Tokens.Motion.crossfade) {
                    canvasView.alpha = 0
                } completion: {
                    canvasView.drawing = PKDrawing()
                    canvasView.alpha = 1
                    self?.host.ink = PKDrawing()
                }
            }
        }

        func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
            guard KnowledgeSettings.shared.pencilDoubleTapNext else { return }
            host.go(1)
        }
    }
}

/// Reads the scene's capture state (AirPlay mirroring, screen recording).
struct SceneCaptureReader: UIViewRepresentable {
    @Binding var captured: Bool

    func makeUIView(context: Context) -> CaptureView {
        let view = CaptureView()
        view.onChange = { value in
            DispatchQueue.main.async { if captured != value { captured = value } }
        }
        return view
    }

    func updateUIView(_ view: CaptureView, context: Context) {}

    final class CaptureView: UIView {
        var onChange: (Bool) -> Void = { _ in }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            registerForTraitChanges([UITraitSceneCaptureState.self]) { (view: CaptureView, _: UITraitCollection) in
                view.report()
            }
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        func report() {
            onChange(traitCollection.sceneCaptureState == .active)
        }
    }
}

// MARK: - External display

/// The scene for an external display: the audience view of the running presentation.
final class ExternalDisplaySceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var lockCover: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        MainActor.assumeIsolated {
            let host = PresentationHost.shared
            host.externalConnected = KnowledgeSettings.shared.presentOnExternal != "never"
            window.rootViewController = UIHostingController(rootView: ExternalDisplayRoot(host: host))
            let cover = UIWindow(windowScene: windowScene)
            AppLockController.shared.installExternalCover(cover)
            lockCover = cover
        }
        window.isHidden = false
        self.window = window
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        MainActor.assumeIsolated { PresentationHost.shared.externalConnected = false }
        window = nil
        lockCover = nil
    }
}

/// Black until a presentation runs, then the slide.
private struct ExternalDisplayRoot: View {
    let host: PresentationHost

    var body: some View {
        if host.deck != nil {
            AudienceSlideView(host: host)
        } else {
            Color.black.ignoresSafeArea() // ink-content: the audience screen stays black until the deck opens
        }
    }
}

// MARK: - PDF export

@MainActor
enum SlideExport {
    /// WebKit prints the slide bodies. The PDF context adds optional ink, numbers and notes.
    static func pdf(_ deck: SlideDeckInfo, colors: Tokens.Color, name: String,
                    options: SlidePDFOptions? = nil, marks: [Int: SlideMark] = [:]) async -> URL? {
        let pageWidth: CGFloat = 960
        let pageHeight = pageWidth / deck.aspectRatio
        let pages = deck.slides.map { slide in
            "<section class=\"slide\">\(slide.html)</section>"
        }.joined()
        var html = SlidePage.document(SlideEntry(start: 0, end: 0, html: pages, notes: ""), deck: deck, colors: colors)
        html = html.replacingOccurrences(of: "</style>", with: """
        html, body { height: auto; overflow: visible; display: block; }
        article { width: auto; height: auto; padding: 0; display: block; font-size: 25px; }
        h1 { font-size: 48px; } h2 { font-size: 38px; } h3 { font-size: 31px; } pre, code { font-size: 18px; }
        .slide { box-sizing: border-box; width: \(Int(pageWidth))px; height: \(Int(pageHeight))px; padding: 48px 58px;
                 display: flex; flex-direction: column; justify-content: center; overflow: hidden; page-break-after: always; }
        </style>
        """)
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
        let loader = PDFLoadWaiter()
        view.navigationDelegate = loader
        let folder = URL.cachesDirectory.appendingPathComponent("Reading", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        ReadingPage.copyFonts(to: folder)
        _ = ReadingRender.copyKatex(to: folder)
        let file = folder.appendingPathComponent("export-" + UUID().uuidString + ".html")
        guard (try? Data(html.utf8).write(to: file)) != nil else { return nil }
        defer { try? FileManager.default.removeItem(at: file) }
        await loader.load(file, in: view)

        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(view.viewPrintFormatter(), startingAtPageAt: 0)
        let page = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        renderer.setValue(NSValue(cgRect: page), forKey: "paperRect")
        renderer.setValue(NSValue(cgRect: page), forKey: "printableRect")
        let data = NSMutableData()
        let sheet = options?.layout == .handout || options?.layout == .notes
            ? CGRect(x: 0, y: 0, width: 720, height: 1018) : page
        let count = renderer.numberOfPages
        guard count > 0, options == nil || count == deck.slides.count else { return nil }
        UIGraphicsBeginPDFContextToData(data, sheet, nil)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: count))
        for index in 0..<count {
            guard let options else {
                UIGraphicsBeginPDFPage()
                renderer.drawPage(at: index, in: page)
                continue
            }
            let handout = options.layout == .handout
            if !handout || index % 3 == 0 { UIGraphicsBeginPDFPage() }
            let row = CGFloat(index % 3) * 326
            let width: CGFloat = switch options.layout {
            case .slides: page.width
            case .notes: sheet.width - 64
            case .handout: 360
            }
            let scale = width / page.width
            let rect = CGRect(x: handout && deck.rtl ? 328 : (options.layout == .slides ? 0 : 32),
                              y: handout ? row + 40 : (options.layout == .slides ? 0 : 32),
                              width: width, height: page.height * scale)
            guard let context = UIGraphicsGetCurrentContext() else { continue }
            context.saveGState()
            context.translateBy(x: rect.minX, y: rect.minY)
            context.scaleBy(x: scale, y: scale)
            context.clip(to: page)
            renderer.drawPage(at: index, in: page)
            if options.marks, let mark = marks[index] {
                mark.drawing.image(from: CGRect(origin: .zero, size: mark.size),
                                   scale: 2 * width / max(1, mark.size.width)).draw(in: page)
            }
            if options.numbers {
                let badge = CGRect(x: deck.rtl ? 16 : page.maxX - 88, y: page.maxY - 44, width: 72, height: 32)
                UIColor.black.setFill() // ink-content: the printed slide number badge
                UIBezierPath(roundedRect: badge, cornerRadius: 16).fill()
                let style = NSMutableParagraphStyle()
                style.alignment = .center
                (L10n.number(index + 1) as NSString).draw(in: badge.offsetBy(dx: 0, dy: 3), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor.white, .paragraphStyle: style, // ink-content: white number on the printed black badge
                ])
            }
            context.restoreGState()
            if handout {
                let x: CGFloat = deck.rtl ? 32 : 420
                context.setStrokeColor(UIColor.lightGray.cgColor)
                for line in 1...5 {
                    let y = rect.minY + CGFloat(line) * rect.height / 5
                    context.move(to: CGPoint(x: x, y: y))
                    context.addLine(to: CGPoint(x: x + 268, y: y))
                }
                context.strokePath()
            } else if options.layout == .notes {
                drawNotes(deck.slides[index].notes, below: rect.maxY + 28, sheet: sheet)
            }
        }
        UIGraphicsEndPDFContext()
        let folderURL = FileManager.default.temporaryDirectory
        let destination = options == nil ? folderURL : folderURL.appendingPathComponent(UUID().uuidString)
        let out = destination.appendingPathComponent((name.isEmpty ? "Slides" : name) + ".pdf")
        do {
            if options != nil { try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true) }
            try (data as Data).write(to: out, options: .atomic)
            return out
        } catch {
            return nil
        }
    }

    // Draw notes as text in the PDF, never in the slide HTML or its web cache.
    private static func drawNotes(_ notes: String, below top: CGFloat, sheet: CGRect) {
        let text = NSAttributedString(string: notes, attributes: [.font: UIFont.systemFont(ofSize: 18),
                                                                  .foregroundColor: UIColor.black]) // ink-content: notes on white PDF paper
        let setter = CTFramesetterCreateWithAttributedString(text)
        var offset = 0
        while offset < text.length {
            if offset > 0 { UIGraphicsBeginPDFPage() }
            let area = CGRect(x: 32, y: 32, width: sheet.width - 64, height: sheet.height - 32 - (offset == 0 ? top : 32))
            let frame = CTFramesetterCreateFrame(setter, CFRange(location: offset, length: 0), CGPath(rect: area, transform: nil), nil)
            let length = CTFrameGetVisibleStringRange(frame).length
            guard length > 0, let context = UIGraphicsGetCurrentContext() else { return }
            context.saveGState()
            context.textMatrix = .identity
            context.translateBy(x: 0, y: sheet.height)
            context.scaleBy(x: 1, y: -1)
            CTFrameDraw(frame, context)
            context.restoreGState()
            offset += length
        }
    }

}

@MainActor
private final class PDFLoadWaiter: NSObject, WKNavigationDelegate {
    private var continuation: CheckedContinuation<Void, Never>?

    func load(_ file: URL, in view: WKWebView) async {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            view.loadFileURL(file, allowingReadAccessTo: URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true))
        }
    }

    private func finish() {
        continuation?.resume()
        continuation = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish() }
}
