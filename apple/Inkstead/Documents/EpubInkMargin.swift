// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Persistent per-chapter ink notes stored in a real Inkstead notebook beside an ePub (flow 4, `epub-more`).
@MainActor
@Observable
final class EpubInkMarginController {
    enum Tool: String, CaseIterable, Identifiable {
        case pen, highlighter, eraser
        var id: String { rawValue }
    }

    let library: LibraryBackend
    let bookPath: String
    private let defaults: UserDefaults

    private(set) var notebook: NotebookBackend?
    private(set) var currentPage: PageBackend?
    private(set) var currentChapterKey: String = ""
    private(set) var currentChapterTitle: String = ""
    private(set) var strokes: [InkStroke] = []
    private(set) var canUndo = false
    private(set) var canRedo = false
    private(set) var errorMessage: String?

    var activeTool: Tool = .pen
    var activeColorHex: String = InkPalette.pens[2].hex

    init(library: LibraryBackend, bookPath: String, defaults: UserDefaults = .standard) {
        self.library = library
        self.bookPath = bookPath
        self.defaults = defaults
    }

    /// Deterministic title for the companion ink-notes notebook stored in the same library folder.
    static func notebookTitle(for bookPath: String) -> String {
        "\(LibraryPath.stem(bookPath)) — Ink notes"
    }

    /// Normalised key for an ePub chapter href.
    static func chapterKey(for href: String?) -> String {
        let trimmed = (href ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "__start__" }
        return EpubReaderModel.bare(trimmed)
    }

    private var mappingKey: String {
        "epub.inkMargin.pages.\(bookPath)"
    }

    private func loadMapping() -> [String: String] {
        (defaults.dictionary(forKey: mappingKey) as? [String: String]) ?? [:]
    }

    private func saveMapping(_ map: [String: String]) {
        defaults.set(map, forKey: mappingKey)
    }

    /// Opens or creates the companion notebook and selects the page for `href`.
    func selectChapter(href: String?, title: String) {
        let key = Self.chapterKey(for: href)
        currentChapterTitle = title
        if key == currentChapterKey, currentPage != nil { return }
        saveNow()
        do {
            let nb = try ensureNotebook()
            let pages = try nb.pages()
            var map = loadMapping()
            let targetPageID: String
            if let existingID = map[key], pages.contains(where: { $0.id == existingID }) {
                targetPageID = existingID
            } else if map.isEmpty, let first = pages.first {
                targetPageID = first.id
                map[key] = targetPageID
                saveMapping(map)
            } else {
                let created = try nb.addPage(at: pages.count, template: "lined")
                targetPageID = created.id
                map[key] = targetPageID
                saveMapping(map)
            }
            let page = try nb.openPage(id: targetPageID)
            currentChapterKey = key
            currentPage = page
            strokes = try page.strokes()
            canUndo = page.canUndo()
            canRedo = page.canRedo()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Opens the companion notebook if it exists in the library, otherwise creates it in the book's folder.
    private func ensureNotebook() throws -> NotebookBackend {
        if let notebook { return notebook }
        let parent = LibraryPath.parent(bookPath)
        let title = Self.notebookTitle(for: bookPath)
        if let item = (try? library.listNotebooks())?.first(where: { $0.title == title }) {
            let opened = try library.openNotebook(id: item.id)
            self.notebook = opened
            return opened
        }
        let notebookID: String
        if !parent.isEmpty, let created = try? library.createNotebook(in: parent, title: title) {
            notebookID = created.notebookID ?? created.path
        } else {
            let created = try library.createNotebook(title: title)
            notebookID = created.id
        }
        let opened = try library.openNotebook(id: notebookID)
        self.notebook = opened
        return opened
    }

    var currentStyle: InkStyle {
        switch activeTool {
        case .pen:
            InkStyle(tool: .ballpoint, color: activeColorHex, width: Float(Units.mm(0.6)))
        case .highlighter:
            InkStyle(tool: .highlighter, color: InkPalette.highlighters[0].hex, width: Float(Units.mm(4.5)))
        case .eraser:
            InkStyle(tool: .ballpoint, color: activeColorHex, width: Float(Units.mm(0.6)))
        }
    }

    func commitStroke(points: [InkSample]) {
        guard let page = currentPage, points.count >= 2 else { return }
        do {
            if activeTool == .eraser {
                let change = try page.eraseStrokes(along: points, radius: 12)
                apply(change)
            } else {
                let stroke = try page.addStroke(style: currentStyle, points: points)
                strokes.append(stroke)
            }
            canUndo = page.canUndo()
            canRedo = page.canRedo()
            try page.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func undo() {
        guard let page = currentPage, page.canUndo() else { return }
        do {
            let change = try page.undo()
            apply(change)
            canUndo = page.canUndo()
            canRedo = page.canRedo()
            try page.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func redo() {
        guard let page = currentPage, page.canRedo() else { return }
        do {
            let change = try page.redo()
            apply(change)
            canUndo = page.canUndo()
            canRedo = page.canRedo()
            try page.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveNow() {
        try? currentPage?.save()
    }

    private func apply(_ change: InkPageChange) {
        if !change.removed.isEmpty {
            let removed = Set(change.removed)
            strokes.removeAll { removed.contains($0.id) }
        }
        if !change.added.isEmpty {
            strokes.append(contentsOf: change.added)
        }
    }
}

/// Side-by-side ink notes panel shown beside an ePub on iPad (`epub-more`).
struct EpubInkMarginPanel: View {
    @Bindable var controller: EpubInkMarginController
    let onClose: () -> Void
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            toolbar
            Divider()
            if let error = controller.errorMessage {
                VStack(spacing: Tokens.Spacing.s3) {
                    Text(verbatim: error)
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(Tokens.Spacing.s4)
            } else {
                EpubInkCanvasView(controller: controller)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(colors.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("epub.inkMargin.panel")
    }

    private var header: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ink notes")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                if !controller.currentChapterTitle.isEmpty {
                    Text(verbatim: controller.currentChapterTitle)
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Tokens.Spacing.s2)
            InkIconButton(Text("Close"), systemImage: "xmark", action: onClose)
                .accessibilityIdentifier("epub.inkMargin.close")
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.vertical, Tokens.Spacing.s2)
    }

    private var toolbar: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            InkIconButton(Text("Pen"), systemImage: "pencil.tip") {
                controller.activeTool = .pen
            }
            .foregroundStyle(controller.activeTool == .pen ? colors.accent : colors.onSurface)
            .accessibilityAddTraits(controller.activeTool == .pen ? .isSelected : [])
            .accessibilityIdentifier("epub.inkMargin.pen")
            InkIconButton(Text("Highlighter"), systemImage: "highlighter") {
                controller.activeTool = .highlighter
            }
            .foregroundStyle(controller.activeTool == .highlighter ? colors.accent : colors.onSurface)
            .accessibilityAddTraits(controller.activeTool == .highlighter ? .isSelected : [])
            .accessibilityIdentifier("epub.inkMargin.highlighter")
            InkIconButton(Text("Eraser"), systemImage: "eraser") {
                controller.activeTool = .eraser
            }
            .foregroundStyle(controller.activeTool == .eraser ? colors.accent : colors.onSurface)
            .accessibilityAddTraits(controller.activeTool == .eraser ? .isSelected : [])
            .accessibilityIdentifier("epub.inkMargin.eraser")
            Spacer(minLength: Tokens.Spacing.s2)
            InkIconButton(Text("Undo"), systemImage: "arrow.uturn.backward") {
                controller.undo()
            }
            .disabled(!controller.canUndo)
            .accessibilityIdentifier("epub.inkMargin.undo")
            InkIconButton(Text("Redo"), systemImage: "arrow.uturn.forward") {
                controller.redo()
            }
            .disabled(!controller.canRedo)
            .accessibilityIdentifier("epub.inkMargin.redo")
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.vertical, Tokens.Spacing.s1)
    }
}

/// Interactive drawing canvas backed by `EpubInkMarginController` and `PageBackend`.
private struct EpubInkCanvasView: UIViewRepresentable {
    let controller: EpubInkMarginController

    func makeUIView(context: Context) -> EpubInkDrawingUIView {
        let view = EpubInkDrawingUIView()
        view.controller = controller
        return view
    }

    func updateUIView(_ uiView: EpubInkDrawingUIView, context: Context) {
        uiView.controller = controller
        uiView.strokes = controller.strokes
        uiView.setNeedsDisplay()
    }
}

private final class EpubInkDrawingUIView: UIView {
    weak var controller: EpubInkMarginController?
    var strokes: [InkStroke] = []
    private var liveSamples: [InkSample] = []
    private var strokeStartTime: TimeInterval = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear // ink-content: transparent drawing surface over margin panel
        isMultipleTouchEnabled = false
        isAccessibilityElement = true
        accessibilityIdentifier = "epub.inkMargin.canvas"
        accessibilityLabel = String(localized: "Ink notes")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        // Subtle lined notebook background for margin ink notes.
        let lineColor = UIColor.separator.withAlphaComponent(0.25) // ink-content: notebook ruling lines
        ctx.setStrokeColor(lineColor.cgColor)
        ctx.setLineWidth(0.5)
        var y: CGFloat = 28
        while y < bounds.height {
            ctx.move(to: CGPoint(x: 12, y: y))
            ctx.addLine(to: CGPoint(x: bounds.width - 12, y: y))
            y += 28
        }
        ctx.strokePath()

        for stroke in strokes where stroke.outline.count >= 6 {
            let color = InkColor(hex: stroke.style.color) ?? InkColor(red: 0, green: 0, blue: 0)
            ctx.setFillColor(UIColor(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha * Double(stroke.opacity)).cgColor) // ink-content: rendered ink stroke color
            ctx.addPath(InkGeometry.path(outline: stroke.outline))
            ctx.fillPath()
        }

        if liveSamples.count >= 2, let controller, controller.activeTool != .eraser {
            let style = controller.currentStyle
            let outline = controller.library.strokeOutline(style: style, points: liveSamples)
            if outline.count >= 6 {
                let color = InkColor(hex: style.color) ?? InkColor(red: 0, green: 0, blue: 0)
                ctx.setFillColor(UIColor(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha).cgColor) // ink-content: live ink stroke color
                ctx.addPath(InkGeometry.path(outline: outline))
                ctx.fillPath()
            }
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        strokeStartTime = touch.timestamp
        liveSamples = [sample(from: touch)]
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let coalesced = event?.coalescedTouches(for: touch) ?? [touch]
        for item in coalesced {
            liveSamples.append(sample(from: item))
        }
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first {
            liveSamples.append(sample(from: touch))
        }
        let finished = liveSamples
        liveSamples = []
        controller?.commitStroke(points: finished)
        strokes = controller?.strokes ?? strokes
        setNeedsDisplay()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        liveSamples = []
        setNeedsDisplay()
    }

    private func sample(from touch: UITouch) -> InkSample {
        let pt = touch.location(in: self)
        let pressure: Float = touch.maximumPossibleForce > 0 ? Float(touch.force / touch.maximumPossibleForce) : 0.5
        let dt = max(0, (touch.timestamp - strokeStartTime) * 1000)
        return InkSample(
            x: Float(pt.x),
            y: Float(pt.y),
            pressure: pressure,
            altitude: Float(touch.altitudeAngle),
            azimuth: Float(touch.azimuthAngle(in: self)),
            tMs: UInt32(clamping: Int64(dt))
        )
    }
}
