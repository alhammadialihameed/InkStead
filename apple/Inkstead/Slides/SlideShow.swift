// SPDX-License-Identifier: GPL-3.0-or-later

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
    /// The fading ink, in the presenter slide's coordinates.
    var ink = PKDrawing()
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
        ink = PKDrawing()
        laser = []
        blackout = false
    }

    func end() {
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
    static func document(_ slide: SlideEntry, deck: SlideDeckInfo, colors: Tokens.Color, scrolling: Bool = false) -> String {
        var background = ReadingPage.hex(colors.surface)
        var text = ReadingPage.hex(colors.onSurface)
        var accent = ReadingPage.hex(colors.accent)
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

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black // ink-content: the audience screen is black around the slide, as a projector shows it
                if let deck = host.deck, let slide = host.current, !host.blackout {
                    let size = fit(deck.aspectRatio, in: geometry.size)
                    ZStack {
                        SlideWebView(html: SlidePage.document(slide, deck: deck, colors: host.colors, scrolling: host.isScrollingSlide),
                                     scrollable: host.isScrollingSlide)
                        if !host.ink.strokes.isEmpty {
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
    @State private var failure: String?
    @State private var started = Date()
    @State private var captured = false
    @State private var exporting: URL?
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if choosingSplit {
                splitChooser
            } else if host.deck != nil {
                if host.externalConnected && !captured {
                    presenter
                } else {
                    // Mirrored or recorded (sceneCaptureState): the slide only, never the notes.
                    stage(showsControls: !captured)
                }
            } else if let failure, LumenSlides.isOn, failure == KL.tr("There are no slides in this note.") {
                // Lumen: no slides is a state of the note, not an error; the way on is the note itself.
                LumenSlidesEmptyState(message: failure, onEditNote: close)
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
            if SlideSplitter.hasDividers(in: text) {
                await loadDeck(mode: .dividers)
            } else {
                choosingSplit = true
            }
        }
        .sheet(item: AppLockController.shared.protectedPresentation(
            Binding(get: { exporting.map(ExportItem.init) }, set: { exporting = $0?.url }), blocked: nil
        )) { item in
            ShareSheet(items: [item.url])
        }
        .onDisappear { host.end() }
    }

    private func loadDeck(mode: SlideSplitMode) async {
        choosingSplit = false
        splitMode = mode
        failure = nil
        do {
            guard let knowledge = library.knowledge else { return }
            let deck = try SlideSplitter.deck(notePath: notePath, text: text, mode: mode, knowledge: knowledge)
            guard !deck.slides.isEmpty else { failure = KL.tr("There are no slides in this note."); return }
            host.splitMode = mode
            host.deck = deck
            host.index = 0
            started = Date()
            await prerender(deck, mode: mode)
        } catch {
            failure = error.userMessage
        }
    }

    @ViewBuilder
    private var splitChooser: some View {
        if LumenSlides.isOn {
            LumenSlideSplitChooser(
                modes: SlideSplitMode.choices,
                count: { SlideSplitter.chunks(in: text, mode: $0).count },
                onChoose: { mode in Task { await loadDeck(mode: mode) } },
                onCancel: close
            )
        } else {
            classicSplitChooser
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
        host.end()
        onClose()
    }

    /// Formulas and diagrams in the slides go into the render cache first,
    /// then the deck is built again so every slide shows them.
    private func prerender(_ deck: SlideDeckInfo, mode: SlideSplitMode) async {
        let pending = ReadingRender.pending(in: deck.slides.map(\.html).joined())
        guard await ReadingRender.fill(pending, library: library), let knowledge = library.knowledge,
              let fresh = try? SlideSplitter.deck(notePath: notePath, text: text, mode: mode, knowledge: knowledge) else { return }
        let index = host.index
        host.deck = fresh
        host.index = min(index, fresh.slides.count - 1)
    }

    // MARK: Stage

    private func stage(showsControls: Bool) -> some View {
        GeometryReader { geometry in
            ZStack {
                AudienceSlideView(host: host)
                if showsControls {
                    if !host.isScrollingSlide {
                        SlideInkCanvas(host: host, size: slideSize(in: geometry.size))
                            .frame(width: slideSize(in: geometry.size).width, height: slideSize(in: geometry.size).height)
                        HStack(spacing: 0) {
                            Color.clear.contentShape(Rectangle()).onTapGesture { host.go(-1) }
                                .accessibilityLabel(Text(k: "Previous slide"))
                            Color.clear.contentShape(Rectangle()).onTapGesture { host.go(1) }
                                .accessibilityLabel(Text(k: "Next slide"))
                        }
                        .allowsHitTesting(true)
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
            LumenSlideControlBar(
                counter: LumenSlides.counter(index: host.index, count: count),
                canGoBack: host.index > 0,
                canGoForward: host.index < count - 1,
                onBack: { host.go(-1) },
                onForward: { host.go(1) },
                onEnd: close
            ) {
                splitModeMenu
                InkTapArea {
                    host.laserOn.toggle()
                    host.laser = []
                } label: {
                    LumenSlideToolLabel(systemImage: "smallcircle.filled.circle", isOn: host.laserOn)
                }
                .accessibilityLabel(Text(verbatim: CanvasL10n.tr("Laser pointer")))
                .accessibilityAddTraits(host.laserOn ? .isSelected : [])
                .accessibilityIdentifier("slides.laser")
                InkTapArea(action: exportPDF) {
                    LumenSlideToolLabel(systemImage: "square.and.arrow.up")
                }
                .accessibilityLabel(Text(k: "Export as PDF"))
                .accessibilityIdentifier("slides.export")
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

    /// Lumen (board `present`): End, where you are and the time on top; the slide as a card with Previous, Next, Black
    /// screen and the laser under it; the next slide and the speaker notes beside it. On the dark stage in every theme.
    private var lumenPresenter: some View {
        let look = LumenPresenterLook.colors
        let count = host.deck?.slides.count ?? 0
        return GeometryReader { geometry in
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                HStack(spacing: Tokens.Spacing.s3) {
                    InkTapArea(action: close) { LumenPresenterEndLabel() }
                        .accessibilityLabel(Text(k: "End presentation"))
                        .accessibilityIdentifier("slides.presenter.end")
                    Spacer()
                    Text(verbatim: LumenSlides.slideOf(index: host.index, count: count))
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                    Spacer()
                    TimelineView(.periodic(from: started, by: 1)) { context in
                        Text(verbatim: Duration.seconds(context.date.timeIntervalSince(started).rounded())
                            .formatted(.time(pattern: .minuteSecond)))
                            .font(.title.weight(.semibold))
                            .monospacedDigit()
                    }
                }
                HStack(alignment: .top, spacing: Tokens.Spacing.s5) {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                        if let deck = host.deck, let slide = host.current {
                            let width = geometry.size.width * 0.62
                            ZStack {
                                SlideWebView(html: SlidePage.document(slide, deck: deck, colors: host.colors, scrolling: host.isScrollingSlide),
                                             scrollable: host.isScrollingSlide)
                                if !host.isScrollingSlide {
                                    SlideInkCanvas(host: host, size: CGSize(width: width, height: width / deck.aspectRatio))
                                }
                                SlideLaserLayer(host: host)
                                if host.laserOn { SlideLaserInput(host: host) }
                            }
                            .frame(width: width, height: width / deck.aspectRatio)
                            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
                        }
                        HStack(spacing: Tokens.Spacing.s3) {
                            InkTapArea { host.go(-1) } label: {
                                LumenPresenterChip { Image(systemName: "chevron.backward") }
                            }
                            .accessibilityLabel(Text(k: "Previous slide"))
                            InkTapArea { host.go(1) } label: { LumenPresenterNextLabel() }
                                .accessibilityLabel(Text(k: "Next slide"))
                            Spacer()
                            InkTapArea { host.blackout.toggle() } label: {
                                LumenPresenterChip(isOn: host.blackout) {
                                    KLabel(host.blackout ? "Show slide" : "Black screen", systemImage: "rectangle.fill")
                                }
                            }
                            InkTapArea {
                                host.laserOn.toggle()
                                host.laser = []
                            } label: {
                                LumenPresenterChip(isOn: host.laserOn) {
                                    Label(CanvasL10n.tr("Laser pointer"), systemImage: "smallcircle.filled.circle")
                                }
                            }
                            .accessibilityAddTraits(host.laserOn ? .isSelected : [])
                            .accessibilityIdentifier("slides.presenter.laser")
                        }
                    }
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                        Text(k: "Next")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(look.onSurfaceMuted)
                        if let deck = host.deck, let next = host.next {
                            SlideWebView(html: SlidePage.document(next, deck: deck, colors: host.colors))
                                .aspectRatio(deck.aspectRatio, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
                        } else {
                            Text(k: "Last slide").foregroundStyle(look.onSurfaceMuted)
                        }
                        LumenPresenterNotesCard(notes: host.current?.notes ?? "")
                        HStack {
                            splitModeMenu
                            Spacer()
                            InkTapArea(action: exportPDF) {
                                LumenPresenterChip { KLabel("Export as PDF", systemImage: "square.and.arrow.up") }
                            }
                        }
                    }
                }
            }
            .padding(Tokens.Spacing.s6)
            .foregroundStyle(look.onSurface)
        }
    }

    private var classicPresenter: some View {
        GeometryReader { geometry in
            HStack(alignment: .top, spacing: Tokens.Spacing.s4) {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                    if let deck = host.deck, let slide = host.current {
                        let width = geometry.size.width * 0.6
                        ZStack {
                            SlideWebView(html: SlidePage.document(slide, deck: deck, colors: host.colors, scrolling: host.isScrollingSlide),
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
                        SlideWebView(html: SlidePage.document(next, deck: deck, colors: host.colors))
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

// MARK: - Fading ink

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

        init(host: PresentationHost) { self.host = host }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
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
    /// All slides as one PDF, one page each, through WebKit's print formatter.
    static func pdf(_ deck: SlideDeckInfo, colors: Tokens.Color, name: String) async -> URL? {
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
        UIGraphicsBeginPDFContextToData(data, page, nil)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: renderer.numberOfPages))
        for index in 0..<renderer.numberOfPages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: index, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()
        let out = FileManager.default.temporaryDirectory.appendingPathComponent((name.isEmpty ? "Slides" : name) + ".pdf")
        do {
            try (data as Data).write(to: out, options: .atomic)
            return out
        } catch {
            return nil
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
