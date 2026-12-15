// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The whiteboard page in Lumen (LumenFlags.whiteboard, A16; board ink/whiteboard.js): the notebook's Lumen chrome
// around it (title pill, action groups, the draggable pen tray at the core's place), and on the board itself the
// minimap, the zoom pill and the empty board. Only the chrome is new: the canvas, its touch arbiter and the strokes
// are the notebook's own, and only what the app already does is offered (the minimap, Fit, pinch to zoom).

/// The board's zoom as a whole percentage: the board area's width over the width of the page in view.
enum LumenWhiteboardZoom {
    static func scale(_ requested: CGFloat, limits: ClosedRange<CGFloat>) -> CGFloat {
        min(limits.upperBound, max(limits.lowerBound, requested))
    }

    static func percent(areaWidth: CGFloat, viewport: CGRect) -> Int? {
        guard areaWidth > 0, viewport.width > 0 else { return nil }
        return Int((areaWidth / viewport.width * 100).rounded())
    }
}

/// Leave room for the four 44 pt zoom targets and both card insets. At a narrow
/// side dock the map stacks above the controls instead of covering the pens.
struct LumenBoardCorner {
    let width: CGFloat
    let compact: Bool
    let large: Bool

    var inset: CGFloat { compact ? 12 : 24 }
    private var space: CGFloat { width - inset * 2 - (large ? 240 : 200) - 16 - 8 }
    var horizontal: Bool { space >= 88 }
    var mapWidth: CGFloat { horizontal ? min(space, 180) : min(108, max(68, width - inset * 2 - 16)) }

    /// Bottom clearance for the corner minimap and zoom pill: above a bottom pen tray,
    /// and lifted above an active tool or selection bar when it would otherwise overlap them.
    static func bottomEdge(compact: Bool, bottom: Bool, beside: Bool, selectionHeight: CGFloat = 0) -> CGFloat {
        let base: CGFloat = compact ? (bottom ? 118 : 26) : (bottom && !beside ? 120 : 24)
        guard selectionHeight > 0, compact || !beside else { return base }
        return base + selectionHeight + Tokens.Spacing.s3
    }
}

/// Keep the map opposite the zoom controls where the page has room for both.
struct LumenWhiteboardOverlay: View {
    let model: NotebookEditorModel
    /// The board area's width, for the zoom.
    let areaWidth: CGFloat
    let showsMinimap: Bool
    /// Height of the active tool or selection bar when it shares the bottom edge with the corner controls.
    var bottomBarHeight: CGFloat = 0
    @Environment(LumenTrayState.self) private var tray: LumenTrayState?
    @Environment(\.layoutDirection) private var direction
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let empty = model.strokeCount == 0 && model.boardMarkers.isEmpty
        VStack(spacing: Tokens.Spacing.s3) {
            if empty, !model.isReadOnly {
                Spacer(minLength: 0)
                LumenEmptyBoard()
                    .frame(maxWidth: .infinity)
                    .transition(.inkFade)
            }
            Spacer(minLength: 0)
            let size = tray?.traySize ?? .zero
            let compact = sizeClass == .compact || areaWidth < 600
            let side = tray?.dock.isVertical == true && tray?.folded == false
            let rail: CGFloat = side ? (compact ? 86 - 12 : 96 - 24) : 0
            let corner = LumenBoardCorner(width: areaWidth - rail, compact: compact, large: typeSize.isAccessibilitySize)
            let bottom = tray?.dock == .bottom && tray?.folded == false
            let beside = areaWidth >= max(718, size.width) + 2 * ((typeSize.isAccessibilitySize ? 240 : 196) + corner.inset + 4)
            let edge = LumenBoardCorner.bottomEdge(compact: compact, bottom: bottom, beside: beside, selectionHeight: bottomBarHeight)
            let layout = corner.horizontal ? AnyLayout(HStackLayout(alignment: .bottom, spacing: 0))
                                           : AnyLayout(VStackLayout(alignment: .trailing, spacing: 8))
            layout {
                if showsMinimap, !empty {
                    MinimapView(model: model, lumen: true, mapWidth: corner.mapWidth)
                }
                if corner.horizontal { Spacer(minLength: Tokens.Spacing.s2) }
                LumenWhiteboardZoomPill(model: model, areaWidth: areaWidth - rail)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, corner.inset)
            .padding(.bottom, edge)
            .padding((tray?.dock == .left) == (direction == .leftToRight) ? .leading : .trailing, rail)
        }
    }
}

/// The paper of every notebook page, whiteboards and handwriting in Markdown included. Pages stay white in the dark
/// theme, with the ink exactly as written, also when Pages in dark theme is Dark: that choice applies to PDF and ePub.
/// Train 5 tinted only the page being edited while its ink stayed as written and the pages around it came from the
/// core's page pictures on white paper: faint ink on a dark page above a white one. Ink colors are never adjusted
/// here; a rule about ink color belongs in the core.
enum NotebookPageLook {
    static func page(_ theme: Tokens.Color, darkPages: Bool) -> Color { theme.page }
    static func templateLine(_ theme: Tokens.Color, darkPages: Bool) -> Color { theme.templateLine }
    /// The text drawn straight on the paper (a notebook's or board's title): the light palette in either theme, as the
    /// paper is light; the increased-contrast and e-ink palettes keep theirs.
    static func text(contrast: ColorSchemeContrast, eink: Bool) -> Tokens.Color {
        eink ? Tokens.eink : contrast == .increased ? Tokens.hcLight : Tokens.light
    }
}

/// The colors for text drawn on the board's page rather than on the app's surfaces. The dark theme keeps pages light
/// unless Dark pages is on, so the page, not the theme, decides: the theme's own colors when they suit its brightness,
/// else the light or dark theme's.
enum LumenBoardInk {
    static func colors(page: Color, theme: Tokens.Color) -> Tokens.Color {
        let pageIsLight = luminance(page) > 0.5
        if (luminance(theme.surface) > 0.5) == pageIsLight { return theme }
        return pageIsLight ? Tokens.light : Tokens.dark
    }

    /// The page of the board in `theme`, as the canvas draws it.
    static func page(_ theme: Tokens.Color, darkPages: Bool) -> Color {
        NotebookPageLook.page(theme, darkPages: darkPages)
    }

    /// Relative luminance (WCAG 2), for contrast.
    static func luminance(_ color: Color) -> CGFloat {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        func lin(_ c: CGFloat) -> CGFloat { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    static func contrast(_ a: Color, _ b: Color) -> CGFloat {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}

/// Zoom around the current centre using the same limits as pinch zoom.
struct LumenWhiteboardZoomPill: View {
    let model: NotebookEditorModel
    let areaWidth: CGFloat

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 44

    private func zoom(to requested: CGFloat) {
        guard let canvas = model.canvas else { return }
        let scroll = canvas.scrollView
        let box = canvas.visiblePageRect
        let scale = LumenWhiteboardZoom.scale(requested, limits: scroll.minimumZoomScale...scroll.maximumZoomScale)
        scroll.setZoomScale(scale, animated: false)
        model.centerWhiteboard(on: CGPoint(x: box.midX, y: box.midY), animated: false)
    }

    private func step(_ up: Bool) -> some View {
        InkTapArea {
            guard let scroll = model.canvas?.scrollView else { return }
            zoom(to: scroll.zoomScale * (up ? 1.25 : 0.8))
        } label: {
            Image(systemName: up ? "plus.magnifyingglass" : "minus.magnifyingglass")
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: up ? LumenNotebookStrings.tr("Zoom in") : LumenNotebookStrings.tr("Zoom out")))
        .accessibilityIdentifier(up ? "whiteboard.zoomIn" : "whiteboard.zoomOut")
    }

    var body: some View {
        let width = model.canvas?.bounds.width ?? areaWidth
        let percent = LumenWhiteboardZoom.percent(areaWidth: width, viewport: model.viewport)
        HStack(spacing: 0) {
            step(false)
            InkMenuButton {
                ForEach([50, 100, 200], id: \.self) { value in
                    InkMenuItemButton { zoom(to: CGFloat(value) / 100) } label: {
                        Text(verbatim: "\(value)%")
                    }
                }
            } label: {
                Text(verbatim: percent.map { L10n.number($0) + "%" } ?? "–")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurface)
                    .frame(minWidth: 52, minHeight: Tokens.Size.hitTarget)
            }
            .accessibilityLabel(Text(verbatim: LumenNotebookStrings.tr("Zoom")))
            .accessibilityValue(Text(verbatim: percent.map { L10n.number($0) + "%" } ?? ""))
            .accessibilityIdentifier("whiteboard.zoom")
            step(true)
            InkTapArea {
                model.fitContent()
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.body.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: LumenNotebookStrings.tr("Fit the board")))
            .accessibilityIdentifier("canvas.fitContent")
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 4)
        .frame(minHeight: height)
        .modifier(LumenWritingSurface(shape: Capsule()))
    }
}

/// An empty board (board `empty`): the drawing, a title and what can be done here. It lets touches through to the
/// canvas.
struct LumenEmptyBoard: View {
    @Environment(\.inkColors) private var theme

    var body: some View {
        // On the page, in the page's colors: the dark theme's light text was lost on its light page.
        let ink = LumenBoardInk.colors(page: LumenBoardInk.page(theme, darkPages: AppSettings.shared.darkPages), theme: theme)
        let title = LumenNotebookStrings.tr("An empty board")
        let message = LumenNotebookStrings.tr("Write or draw anywhere. Pinch to zoom, drag to move around.")
        let heading = Text(verbatim: title).font(.title3.bold()).foregroundStyle(ink.onSurface)
        let hint = Text(verbatim: message).font(.subheadline).foregroundStyle(ink.onSurfaceMuted)
        // The canvas must stay writable, so the hint cannot scroll over the zoom controls.
        ViewThatFits(in: .vertical) {
            VStack(spacing: 4) {
                Image(systemName: "square.dashed").font(.largeTitle).foregroundStyle(ink.onSurfaceMuted)
                    .padding(.bottom, 10)
                heading
                hint
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 4) { heading; hint }
                .fixedSize(horizontal: false, vertical: true)
            heading.fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 360)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityHint(Text(verbatim: message))
        .accessibilityIdentifier("whiteboard.empty")
    }
}

struct BoardExportOptions: Equatable, Sendable {
    enum Format: String, Sendable { case png, pdf }
    var format = Format.png
    var visibleOnly = false
    var paper = true

    func area(in viewport: CGRect) throws -> CGRect? {
        guard visibleOnly else { return nil }
        guard !viewport.isEmpty, !viewport.isInfinite else { throw CocoaError(.fileWriteUnknown) }
        return viewport
    }
}

struct LumenBoardExport: View {
    let model: NotebookEditorModel
    @Environment(LibraryStore.self) private var store: LibraryStore?
    @Environment(\.dismiss) private var dismiss
    @State private var options = BoardExportOptions()
    @State private var making = false
    @State private var file: URL?
    @State private var failure: String?

    private var available: Bool {
        AppLockController.shared.allowsSensitiveUI && !model.currentPageLocked &&
            (store == nil || store?.backend === model.library)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    InkSegmentedControl(Text(canvas: "Format"), selection: $options.format, segments: [
                        InkSegment(BoardExportOptions.Format.png, Text(verbatim: "PNG")),
                        InkSegment(BoardExportOptions.Format.pdf, Text(verbatim: "PDF"))
                    ])
                    InkToggle(isOn: $options.paper) { Text(verbatim: LumenNotebookStrings.tr("Paper colour")) }
                        .accessibilityIdentifier("board.export.paper")
                }
                Section {
                    InkSegmentedControl(Text(verbatim: LumenNotebookStrings.tr("Area")), selection: $options.visibleOnly, segments: [
                        InkSegment(false, Text(verbatim: LumenNotebookStrings.tr("Whole board"))),
                        InkSegment(true, Text(verbatim: LumenNotebookStrings.tr("Visible area")))
                    ])
                    .accessibilityIdentifier("board.export.area")
                } footer: {
                    Text(verbatim: LumenNotebookStrings.tr("Pan and zoom before exporting to choose the visible area."))
                }
                if let failure { Text(verbatim: failure) }
            }
            .disabled(making)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                LumenExportBar {
                    if making {
                        ProgressView().accessibilityLabel(Text(canvas: "Export"))
                            .task { await export() }
                    } else if let file, available {
                        LumenExportResult(urls: [file]) {
                            ShareLink(item: file) { LumenShareButtonLabel() }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("export.share")
                        }
                    } else {
                        InkButton(variant: .primary, action: { failure = nil; making = true }) {
                            Text(canvas: "Export").frame(maxWidth: .infinity)
                        }
                        .disabled(!available || (options.visibleOnly && model.viewport.isEmpty))
                        .accessibilityIdentifier("export.action")
                    }
                }
            }
            .lumenSolidHeader(true)
            .navigationTitle(LumenNotebookStrings.tr("Export board"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } } }
        }
        .lumenExportPresentation(true)
        .onChange(of: options) { file = nil; failure = nil }
        .onChange(of: available) { if !available { dismiss() } }
        .onChange(of: model.currentPage?.id) { dismiss() }
        .onChange(of: store?.encryption.isUnlocked) { dismiss() }
    }

    private func export() async {
        defer { making = false }
        guard available, let page = model.currentPage?.id else { return }
        if options.format == .png, model.strokeCount == 0, model.boardMarkers.isEmpty {
            failure = LumenNotebookStrings.tr("There’s nothing on this board to export.")
            return
        }
        let unlocked = store?.encryption.isUnlocked
        let book = UncheckedSendable(model.notebook)
        let viewport = model.viewport
        let name = model.title.replacingOccurrences(of: "/", with: "-")
        do {
            let url: URL = try await Task.detached(priority: .userInitiated) { [options] in
                #if canImport(InksteadCore)
                guard let backend = book.value as? CoreNotebookBackend else { throw CocoaError(.featureUnsupported) }
                let data = try backend.boardData(page: page, area: options.area(in: viewport), options: options)
                let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let url = directory.appendingPathComponent(name + "." + options.format.rawValue)
                try data.write(to: url, options: [.atomic, .completeFileProtection])
                return url
                #else
                throw CocoaError(.featureUnsupported)
                #endif
            }.value
            guard !Task.isCancelled, available, model.currentPage?.id == page, unlocked == store?.encryption.isUnlocked else { return }
            file = url
        } catch {
            guard !Task.isCancelled, available, model.currentPage?.id == page, unlocked == store?.encryption.isUnlocked else { return }
            failure = error.userMessage
        }
    }
}

/// Only geometry and paper colours travel to the map. Text and attachments stay on the canvas.
struct LumenBoardMarker: Identifiable, Equatable {
    let id: String
    let rect: CGRect
    let layer: String
    let paper: String?

    init(_ object: InkObject) {
        id = object.id
        rect = object.bounds
        layer = object.layer
        paper = StickyNote(object)?.color
    }
}

enum LumenBoardTools {
    static func pens(compact: Bool) -> [String] {
        compact ? ["fountain", "highlighter", "eraser"] : ["fountain", "ballpoint", "highlighter", "eraser"]
    }

    static func swatches(current: String, pen: InkTool, presets: [InkPreset], recent: [String]) -> [String] {
        let saved = presets.map(\.style).filter {
            $0.tool != .tape && ($0.tool == .highlighter) == (pen == .highlighter)
        }.map(\.color)
        let defaults = InkPalette.quickColors(for: pen) + InkPalette.colors(for: pen)
        var seen = Set([InkColor.opaque(current)])
        return (saved + recent + defaults.map(\.hex)).map(InkColor.opaque).filter { seen.insert($0).inserted }
    }
}

struct LumenBoardButton: View {
    let symbol: String
    let title: String
    let id: String
    var selected = false
    let action: () -> Void
    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(selected ? colors.accent : colors.onSurface)
                .frame(width: 38, height: 38)
                .inkSelected(selected, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Only this label and the zoom controls follow the viewport.
struct LumenBoardTitle: View {
    let model: NotebookEditorModel
    let compact: Bool
    @Environment(\.inkColors) private var colors
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let count = model.boardMarkers.lazy.filter { $0.paper != nil }.count
        // On the board's light paper on a phone, in the bar's glass group wider, as LumenNotebookTitle.
        let paper = compact ? NotebookPageLook.text(contrast: contrast, eink: eink) : colors
        VStack(alignment: compact ? .center : .leading, spacing: 1) {
            Text(verbatim: model.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(paper.onSurface)
                .accessibilityIdentifier("editor.title")
            HStack(spacing: 4) {
                if !compact {
                    Text(canvas: "Whiteboard")
                    if count > 0 {
                        Text(verbatim: "·")
                        Label(L10n.number(count), systemImage: "note.text")
                            .accessibilityLabel(CanvasL10n.tr("Sticky note") + " " + L10n.number(count))
                    }
                }
                LumenBoardScaleLabel(model: model, compact: compact)
            }
            .font(.caption.weight(.medium).monospacedDigit())
            .foregroundStyle(paper.onSurfaceMuted)
        }
        .lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityShowsLargeContentViewer { Text(verbatim: model.title) }
    }
}

private struct LumenBoardScaleLabel: View {
    let model: NotebookEditorModel
    let compact: Bool

    var body: some View {
        if let zoom = LumenWhiteboardZoom.percent(areaWidth: model.canvas?.bounds.width ?? 0, viewport: model.viewport) {
            Text(verbatim: (compact ? "" : "· ") + L10n.number(zoom) + "%")
        }
    }
}
