// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI
import UIKit

// The pieces of the PDF reader that float over or sit beside the pages
// (flow 4): the page strip, the pen tray, the page scrubber and the way
// back after a jump. The selection bar is in ReaderSelectionBar.swift.

// MARK: - Page strip (Read A1)

/// The thumbnails beside a wide reader, or above the page in a narrow reader.
struct PDFPageStrip: View {
    @Bindable var model: PDFReaderModel
    var horizontal = false
    var lumen = false
    var paper = ReaderPages.paper
    var expanded = false
    @State private var chapterOnly = false
    @State private var shared: SharedFile?
    @State private var filter = LumenPageFilter.all

    private var grid: Bool { lumen && !horizontal }
    private var tileWidth: CGFloat { horizontal ? 44 : grid ? 112 : 64 }

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if grid {
                InkSegmentedControl(Text("Pages"), selection: $filter, segments: LumenPageFilter.allCases.map {
                    InkSegment($0, Text(verbatim: $0.title))
                })
                .accessibilityIdentifier(expanded ? "pdf.pages.filter" : "pdf.pageFilter")
                .padding(.horizontal, 12)
                if expanded, let chapter = model.chapter(forPage: model.currentPage) {
                    InkTapArea { chapterOnly.toggle() } label: {
                        Text(verbatim: PDFReaderModel.chapterName(chapter.title))
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .inkSelected(chapterOnly, in: Capsule())
                            .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(chapterOnly ? .isSelected : [])
                    .accessibilityIdentifier("pdf.pages.chapter")
                    .padding(.horizontal, 12)
                }
            }
            LumenAnnotatedPages(model: model, active: grid && filter == .annotated) { annotated in
                let entries = grid ? filter.entries(in: model, annotated: annotated) : model.pageEntries
                if grid, expanded, chapterOnly, let chapter = model.chapter(forPage: model.currentPage) {
                    let range = model.pages(of: chapter)
                    strip(entries.filter { entry in
                        switch entry {
                        case .pdf(let page), .inserted(_, let page, _): range.contains(page)
                        }
                    })
                } else {
                    strip(entries)
                }
            }
        }
        .background(grid ? colors.surfaceRaised : colors.surface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Pages"))
        .accessibilityIdentifier("pdf.strip")
        .sheet(item: AppLockController.shared.protectedPresentation($shared, blocked: nil)) { file in
            ShareSheet(items: [file.url]).ignoresSafeArea()
        }
    }

    private func strip(_ entries: [ReaderPageEntry]) -> some View {
        ScrollViewReader { proxy in
            ScrollView(horizontal ? .horizontal : .vertical) {
                if horizontal {
                    LazyHStack(spacing: Tokens.Spacing.s3) { tiles(entries) }
                        .padding(.horizontal, Tokens.Spacing.s4)
                        .padding(.vertical, Tokens.Spacing.s2)
                } else if grid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 12)], spacing: 14) {
                        tiles(entries)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                } else {
                    LazyVStack(spacing: Tokens.Spacing.s4) { tiles(entries) }
                        .padding(.vertical, Tokens.Spacing.s4)
                }
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(model.currentPage, anchor: .center) }
            .onChange(of: filter) { _, _ in
                if let first = entries.first {
                    switch first {
                    case .pdf(let page): proxy.scrollTo(page, anchor: .top)
                    case .inserted(let id, _, _): proxy.scrollTo(id, anchor: .top)
                    }
                }
            }
            .onChange(of: model.currentPage) { _, page in
                withInkAnimation(Tokens.Motion.select) { proxy.scrollTo(page, anchor: .center) }
            }
        }
    }

    @ViewBuilder
    private func tiles(_ visible: [ReaderPageEntry]) -> some View {
        if visible.isEmpty, grid, filter != .all {
            Text(verbatim: LumenPDFStrings.tr("No matching pages"))
                .foregroundStyle(colors.onSurfaceMuted)
        }
        ForEach(visible) { entry in
            switch entry {
            case .pdf(let index):
                if grid {
                    pdfTile(index).accessibilityIdentifier("pdf.thumbnail.\(index)").id(index)
                } else {
                    pdfTile(index).id(index)
                }
            case .inserted(let id, let after, _):
                InsertedPageTile(model: model, id: id, after: after, width: tileWidth).id(id)
            }
        }
        if filter == .all {
            if lumen, paper != ReaderPages.paper {
                InkTapArea {
                    model.insertPage(after: model.insertedPageShown.flatMap(model.insertedAfterPage) ?? model.currentPage, paper: paper)
                } label: {
                    Image(systemName: "plus")
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .background(colors.accentContainer, in: Circle())
                }
                .accessibilityLabel(Text(verbatim: CG.tr("Insert a page after this one")))
                .accessibilityIdentifier("pdf.insertPage")
            } else {
                InsertPageButton(model: model)
            }
        }
    }

    private func pdfTile(_ index: Int) -> some View {
        let current = index == model.currentPage && model.insertedPageShown == nil
        return InkTapArea {
            model.insertedPageShown = nil
            model.jump(toPage: index)
        } label: {
            VStack(spacing: Tokens.Spacing.s1) {
                PDFPageThumbnail(pdf: model.pdf, index: index)
                    .frame(width: tileWidth, height: horizontal ? 60 : nil)
                    .clipShape(RoundedRectangle(cornerRadius: grid ? 4 : 3))
                    .shadow(color: grid && !current ? .black.opacity(0.12) : .clear, radius: 5, y: 3)
                    .overlay(
                        RoundedRectangle(cornerRadius: grid ? 4 : 3)
                            .strokeBorder(current ? colors.accent : (grid ? colors.outline : colors.outlineStrong), lineWidth: current ? 2.5 : 1)
                    )
                    .overlay(alignment: .topTrailing) {
                        if model.isBookmarked(index) {
                            BookmarkRibbon().padding(.trailing, 4)
                        } else if model.hasPageNotes(index) {
                            Circle().fill(colors.accent).frame(width: 7, height: 7).padding(4)
                        }
                    }
                Text(verbatim: model.pageLabel(index))
                    .font(.caption.weight(current ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(current ? colors.accent : colors.onSurfaceMuted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Page \(index + 1)"))
        .accessibilityValue(model.isBookmarked(index) ? Text("Bookmarked") : Text(verbatim: ""))
        .accessibilityAddTraits(current ? .isSelected : [])
        .contextMenu {
            if grid {
                InkMenuItemButton { model.toggleBookmark(page: index) } label: {
                    Label(model.isBookmarked(index) ? "Remove bookmark" : "Bookmark page",
                          systemImage: model.isBookmarked(index) ? "bookmark.slash" : "bookmark")
                }
                InkMenuItemButton { model.copyPageImage(index) } label: {
                    Label("Copy page as image", systemImage: "photo.on.rectangle")
                }
                InkMenuItemButton {
                    if let url = model.exportPage(index) { shared = SharedFile(url: url) }
                } label: {
                    Label("Export page…", systemImage: "square.and.arrow.up")
                }
            }
            InkMenuItemButton { model.insertPage(after: index, paper: paper) } label: {
                Label { Text(verbatim: CG.tr("Insert page after")) } icon: { Image(systemName: "plus.rectangle.portrait") }
            }
        }
    }

}

private extension PDFReaderModel {
    func hasPageNotes(_ index: Int) -> Bool {
        !(highlightsByPage[index]?.isEmpty ?? true) || inkedPages.contains(index)
    }
}

private extension ReaderTool {
    var id: String {
        switch self {
        case .pen(let pen): pen.rawValue
        case .lasso: "lasso"
        case .eraser: "eraser"
        case .excerpt: "excerpt"
        case .select: "select"
        }
    }

    var label: Text {
        switch self {
        case .pen(let pen): Text(verbatim: pen.name)
        case .lasso: Text("Lasso")
        case .eraser: Text("Eraser")
        case .excerpt: Text("Excerpt pen")
        case .select: Text("Select")
        }
    }

    var glyph: TrayGlyph {
        switch self {
        case .pen(let pen): TrayGlyph(InkIcon.forTool(pen)) ?? .ballpoint
        case .lasso: .lasso
        case .eraser: .eraser
        case .excerpt: .excerpt
        case .select: .lasso
        }
    }
}

// MARK: - Pen tray (Read A1)

/// The pens standing in a tray at the bottom, then the active pen's colors (flow 4 `tray`): the pens, the Excerpt
/// pen, the Eraser and the lasso, then the quick colors and More colors. Regular glass on iOS 26 (PLATFORM-G); on a
/// narrow screen the colors wrap to a second row.
struct PDFPenTray: View {
    @Bindable var model: PDFReaderModel
    /// Inside the Lumen pen tray (LumenFlags.pdf): the tray draws its own glass and grip, so this view leaves out
    /// its fill, edge and clip. Off, as before.
    var lumen = false
    /// Lumen, docked on a side: a rail, the pens lying with their tips toward the page.
    var vertical = false
    var dock: LumenTrayDock = .bottom
    var compact = false
    var availableLength: CGFloat = 0

    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme

    private var pen: InkTool { model.tool.penTool ?? model.lastPen }

    var body: some View {
        if lumen {
            lumenBody
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text("Tools"))
                .accessibilityIdentifier("pdf.penTray")
        } else {
            classicBody
        }
    }

    // MARK: Lumen

    @ViewBuilder private var lumenBody: some View {
        let thickness: CGFloat = compact ? 62 : 68
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        if compact {
            let favorites = Self.phoneTools(setup: DisplaySettings.shared.toolbar.tools, length: availableLength)
            layout {
                ForEach(favorites, id: \.self) { item in
                    trayButton(glyph: item.glyph, label: item.label, id: "pdf.tool." + item.id,
                               color: item.penTool.map { inkColor(model.style(for: $0).color) } ?? colors.accent,
                               isOn: model.tool == item) { toggle(item) }
                }
                Rectangle().fill(colors.outlineStrong)
                    .frame(width: vertical ? 26 : 1, height: vertical ? 1 : 26)
                    .padding(vertical ? .vertical : .horizontal, 4)
                    .accessibilityHidden(true)
                InkMenuButton {
                    ForEach(Self.availableTools.filter { !favorites.contains($0) }, id: \.self) { item in
                        InkMenuItemButton { toggle(item) } label: {
                            if item == model.tool {
                                Label { item.label } icon: { Image(systemName: "checkmark") }
                            } else {
                                item.label
                            }
                        }
                        .accessibilityIdentifier("pdf.tool." + item.id)
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.body.bold()).foregroundStyle(colors.onSurface)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text(canvas: "More tools"))
                .accessibilityIdentifier("pdf.tool.more")
                railSwatches
            }
            .frame(width: vertical ? thickness : nil, height: vertical ? nil : thickness)
        } else {
            ScrollView(vertical ? .vertical : .horizontal, showsIndicators: false) {
                layout {
                    tools(spacing: 0)
                    Rectangle().fill(colors.outlineStrong)
                        .frame(width: vertical ? 26 : 1, height: vertical ? 1 : 26)
                        .padding(vertical ? .vertical : .horizontal, 6)
                        .accessibilityHidden(true)
                    railSwatches
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: vertical ? .vertical : .horizontal)
            .frame(width: vertical ? thickness : nil, height: vertical ? nil : thickness)
            .frame(maxWidth: vertical ? nil : 585, maxHeight: vertical ? 497 : nil)
        }
    }

    private func toggle(_ tool: ReaderTool) {
        model.tool = model.tool == tool ? .select : tool
    }

    static let availableTools: [ReaderTool] = InkTool.allCases.map(ReaderTool.pen) + [.excerpt, .eraser, .lasso]

    static func phoneTools(setup: [String], length: CGFloat) -> [ReaderTool] {
        // Reserve the grip, More and three colors before fitting whole 44 pt targets.
        let room = min(length - 2 * LumenTrayLayout.margin(compact: true), 376) - 8 - 9
        let count = max(0, Int(room / Tokens.Size.hitTarget) - 5)
        let ids = LumenToolRow.favorites(compact: true, setup: setup)
        return Array(ids.compactMap { id in availableTools.first { $0.id == id } }.prefix(count))
    }

    @ViewBuilder private var railSwatches: some View {
        let style = model.style(for: pen)
        let current = InkColor.opaque(style.color)
        colorWheel(style: style, current: true)
        let swatches = LumenToolRow.swatches(current: current, recent: [], highlighter: pen == .highlighter)
        ForEach(swatches.prefix(compact || vertical ? 2 : 4), id: \.self) { hex in
            InkTapArea {
                model.setColor(hex, for: pen)
                if model.tool.penTool == nil { model.tool = .pen(pen) }
            } label: {
                LumenInkDot(ink: inkColor(hex))
            }
            .accessibilityLabel(InkPalette.title(for: hex))
            .accessibilityIdentifier("pdf.tool.quickColor")
        }
        if !vertical && !compact { colorWheel(style: style) }
    }

    // MARK: Classic

    private var classicBody: some View {
        let shape = RoundedRectangle(cornerRadius: PenTrayLayout.radius, style: .continuous)
        return Group {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: Tokens.Spacing.s3) {
                    tools(spacing: Tokens.Spacing.s3)
                    divider
                    swatches
                }
                .padding(.horizontal, PenTrayLayout.padding)
                .fixedSize()
                // Narrow (iPhone): the tools, then the colors under them.
                VStack(spacing: 0) {
                    HStack(alignment: .bottom, spacing: Tokens.Spacing.s1) { tools(spacing: Tokens.Spacing.s1) }
                    Rectangle().fill(colors.outline).frame(height: 1).accessibilityHidden(true)
                    swatches
                }
                .padding(.horizontal, Tokens.Spacing.s3)
                .fixedSize()
                // Narrower still: the two rows scroll sideways.
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(spacing: 0) {
                        HStack(alignment: .bottom, spacing: Tokens.Spacing.s1) { tools(spacing: Tokens.Spacing.s1) }
                        swatches
                    }
                    .padding(.horizontal, Tokens.Spacing.s3)
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
        }
        .padding(.bottom, Tokens.Spacing.s2)
        .clipShape(shape)
        .modifier(PenTrayGlass(shape: shape))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Tools"))
        .accessibilityIdentifier("pdf.penTray")
    }

    @ViewBuilder
    private func tools(spacing: CGFloat) -> some View {
        ForEach(InkTool.allCases) { tool in
            trayButton(glyph: glyph(for: tool), label: Text(tool.name), id: "pdf.tool.\(tool.rawValue)",
                       color: inkColor(model.style(for: tool).color), isOn: model.tool == .pen(tool)) {
                model.tool = model.tool == .pen(tool) ? .select : .pen(tool)
            }
        }
        trayButton(glyph: .excerpt, label: Text("Excerpt pen"), id: "pdf.tool.excerpt", color: colors.accent, isOn: model.tool == .excerpt) {
            model.tool = model.tool == .excerpt ? .select : .excerpt
        }
        trayButton(glyph: .eraser, label: Text("Eraser"), id: "pdf.tool.eraser", color: colors.accent, isOn: model.tool == .eraser) {
            model.tool = model.tool == .eraser ? .select : .eraser
        }
        trayButton(glyph: .lasso, label: Text("Lasso"), id: "pdf.tool.lasso", color: colors.accent, isOn: model.tool == .lasso) {
            model.tool = model.tool == .lasso ? .select : .lasso
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(colors.outline)
            .frame(width: 1, height: 44)
            .padding(.bottom, Tokens.Spacing.s2)
            .accessibilityHidden(true)
    }

    private var swatches: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            let style = model.style(for: pen)
            ForEach(InkPalette.quickColors(for: pen)) { entry in
                ColorSwatch(entry: entry, isSelected: InkColor.normalized(style.color) == entry.hex) {
                    model.setColor(entry.hex, for: pen)
                    if model.tool.penTool == nil { model.tool = .pen(pen) }
                }
            }
            colorWheel(style: style)
        }
        .frame(height: 60)
    }

    private func glyph(for tool: InkTool) -> TrayGlyph {
        TrayGlyph(InkIcon.forTool(tool)) ?? .ballpoint
    }

    private func inkColor(_ hex: String) -> Color {
        InkColor(hex: hex)?.uiColor(scheme: scheme, colors: colors) ?? colors.onSurface
    }

    /// A pen standing in the tray; the chosen one is lifted out.
    private func trayButton(glyph: TrayGlyph, label: Text, id: String, color: Color, isOn: Bool, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            if lumen {
                LumenDockTool(glyph: glyph, ink: color, dock: dock, compact: compact, selected: isOn)
            } else {
                TrayObject(glyph: glyph, color: color)
                    .frame(width: 34, height: 100)
                    .offset(y: isOn ? 0 : 14)
                    .frame(width: 34, height: 84, alignment: .top)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                    .inkAnimation(Tokens.Motion.select, value: isOn)
                    .frame(minWidth: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
        }
        .padding(.bottom, lumen ? 0 : -Tokens.Spacing.s2)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// All colors of the pen and its widths.
    private func colorWheel(style: InkStyle, current: Bool = false) -> some View {
        InkMenuButton {
            Section {
                ForEach(pen == .highlighter ? InkPalette.highlighters : InkPalette.pens) { entry in
                    InkMenuItemButton {
                        model.setColor(entry.hex, for: pen)
                        if model.tool.penTool == nil { model.tool = .pen(pen) }
                    } label: {
                        if InkColor.normalized(style.color) == entry.hex {
                            Label(entry.title, systemImage: "checkmark")
                        } else {
                            Text(verbatim: entry.title)
                        }
                    }
                }
            }
            Section("Width") {
                ForEach(pen.quickWidthsMM, id: \.self) { mm in
                    let width = Float(Units.mm(mm))
                    InkMenuItemButton {
                        model.setWidth(width, for: pen)
                    } label: {
                        let title = String(format: "%.1f mm", mm)
                        if abs(style.width - width) < 0.05 {
                            Label(title, systemImage: "checkmark")
                        } else {
                            Text(verbatim: title)
                        }
                    }
                }
            }
        } label: {
            if current {
                LumenInkDot(ink: inkColor(InkColor.opaque(style.color)), current: true)
            } else {
                Circle()
                    .fill(AngularGradient(
                        colors: [Tokens.Ink.inkRed, Tokens.Ink.inkOrange, Tokens.Ink.hlYellow, Tokens.Ink.inkGreen,
                                 Tokens.Ink.inkLightBlue, Tokens.Ink.inkPurple, Tokens.Ink.inkRed],
                        center: .center
                    ))
                    .overlay(Circle().fill(colors.surfaceRaised).padding(9))
                    .frame(width: lumen ? 21 : 30, height: lumen ? 21 : 30)
                    .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                    .contentShape(Circle())
            }
        }
        .accessibilityLabel(Text("More colors"))
        .accessibilityIdentifier(current ? "pdf.tool.current" : "pdf.tool.colors")
    }
}

/// The pen tray's measures in the design (PLATFORM-G: regular glass, radius 34, 20 pt inside).
enum PenTrayLayout {
    static let radius: CGFloat = 34
    static let padding: CGFloat = 20
}

/// Regular glass on iOS 26; the solid raised fill with its edge under Reduce Transparency, Increase Contrast, e-ink
/// and before iOS 26.
private struct PenTrayGlass: ViewModifier {
    /// The tray's own rounded rectangle. Not a generic Shape: strokeBorder needs an InsettableShape, and the generic
    /// version crashed the type checker ("failed to produce diagnostic", r20).
    let shape: RoundedRectangle

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    @Environment(\.colorScheme) private var scheme

    private var solid: Bool { reduceTransparency || eink || contrast == .increased }

    func body(content: Content) -> some View {
        if #available(iOS 26, *), !solid {
            // Dark: tinted with the solid fill, so the light glyphs keep their contrast over a white page.
            content.glassEffect(LumenGlass.glass(dark: scheme == .dark, fill: TrayDockTokens.fill(colors)), in: shape)
        } else {
            content
                .background { raisedFill }
                .overlay { edge }
        }
    }

    private var raisedFill: some View {
        shape.fill(colors.surfaceRaised).shadow(color: .black.opacity(0.10), radius: 18, y: 10)
    }

    private var edge: some View {
        shape.strokeBorder(colors.outlineStrong, lineWidth: contrast == .increased ? 2 : 1)
    }
}

// MARK: - Back to the page (Nav A4)

/// "Back to page 112" after a jump.
struct BackToPagePill: View {
    let label: String
    let onBack: () -> Void
    let onDismiss: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: 0) {
            InkTapArea(action: onBack) {
                Label {
                    Text("Back to page \(label)")
                } icon: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.accent)
                .padding(.leading, Tokens.Spacing.s4)
                .padding(.trailing, Tokens.Spacing.s2)
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("pdf.backToPage")
            InkTapArea(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("Close"))
        }
        .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.12), radius: 12, y: 4))
        .overlay(Capsule().strokeBorder(colors.outlineStrong, lineWidth: 1))
    }
}

// MARK: - Page scrubber (Nav A1)

/// A handle on the trailing edge: drag it through the book, with the page
/// and its section shown beside it.
struct PageScrubber: View {
    @Bindable var model: PDFReaderModel

    @State private var dragPage: Int?
    /// The page number beside the handle at rest, until 2 s after the page last changed (flow 4 `scrub`).
    @State private var showsNumber = true
    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let track = max(1, proxy.size.height - 2 * inset - handleHeight)
            let page = dragPage ?? model.currentPage
            let fraction = model.pageCount > 1 ? CGFloat(page) / CGFloat(model.pageCount - 1) : 0
            let y = inset + handleHeight / 2 + fraction * track
            ZStack(alignment: .topTrailing) {
                Color.clear
                if dragPage != nil {
                    Text(verbatim: bubble(page))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                        .padding(.horizontal, Tokens.Spacing.s3)
                        .padding(.vertical, Tokens.Spacing.s2)
                        .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.14), radius: 12, y: 4))
                        .overlay(Capsule().strokeBorder(colors.outlineStrong, lineWidth: 1))
                        .fixedSize()
                        .position(x: rtl ? ScrubberLayout.handleWidth + bubbleWidth / 2 : proxy.size.width - ScrubberLayout.handleWidth - bubbleWidth / 2, y: y)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { bubbleWidth = $0 }
                } else if showsNumber {
                    // At rest: "112" beside the handle.
                    Text(verbatim: model.pageLabel(page))
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                        .padding(.horizontal, Tokens.Spacing.s2)
                        .padding(.vertical, Tokens.Spacing.s1)
                        .background(Capsule().fill(colors.surfaceRaised))
                        .overlay(Capsule().strokeBorder(colors.outlineStrong, lineWidth: 1))
                        .fixedSize()
                        .position(x: rtl ? ScrubberLayout.handleWidth + numberWidth / 2 : proxy.size.width - ScrubberLayout.handleWidth - numberWidth / 2, y: y)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { numberWidth = $0 }
                        .transition(.inkFade)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
                Capsule()
                    .fill(colors.surfaceRaised)
                    .overlay(Capsule().strokeBorder(dragPage == nil ? colors.outlineStrong : colors.accent, lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.10), radius: 4, y: 1)
                    .frame(width: 10, height: handleHeight)
                    .frame(width: ScrubberLayout.handleWidth, height: ScrubberLayout.handleHeight)
                    .contentShape(Rectangle())
                    .position(x: rtl ? ScrubberLayout.handleWidth / 2 : proxy.size.width - ScrubberLayout.handleWidth / 2, y: y)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let f = (value.location.y - inset - handleHeight / 2) / track
                                dragPage = min(max(0, Int((f * CGFloat(model.pageCount - 1)).rounded())), model.pageCount - 1)
                            }
                            .onEnded { _ in
                                if let dragPage, dragPage != model.currentPage { model.jump(toPage: dragPage) }
                                dragPage = nil
                            }
                    )
                    .accessibilityElement()
                    .accessibilityLabel(Text("Page scrubber"))
                    .accessibilityValue(Text(verbatim: bubble(model.currentPage)))
                    .accessibilityAdjustableAction { adjust in
                        switch adjust {
                        case .increment: model.go(toPage: model.currentPage + 1)
                        case .decrement: model.go(toPage: model.currentPage - 1)
                        @unknown default: break
                        }
                    }
                    .accessibilityIdentifier("pdf.scrubber")
            }
        }
        .frame(width: dragPage == nil ? (showsNumber ? ScrubberLayout.restWidth : ScrubberLayout.handleWidth) : 420)
        .environment(\.layoutDirection, .leftToRight)
        .task(id: model.currentPage) {
            showsNumber = true
            try? await Task.sleep(for: .seconds(ScrubberLayout.numberHold))
            guard !Task.isCancelled else { return }
            if reduceMotion { showsNumber = false } else { withInkExit(Tokens.Motion.toast) { showsNumber = false } }
        }
    }

    @State private var bubbleWidth: CGFloat = 0
    @State private var numberWidth: CGFloat = 0
    /// The handle sits on the trailing edge, which is the left one right to left.
    private var rtl: Bool { direction == .rightToLeft }
    private let inset: CGFloat = 12
    private let handleHeight: CGFloat = 44

    /// "Page 112 · 4.2 The simple pendulum".
    private func bubble(_ page: Int) -> String {
        let line = L10n.tr("Page \(model.pageLabel(page))")
        guard let section = model.section(forPage: page) else { return line }
        return line + " · " + section.title.replacingOccurrences(of: "  ", with: " ")
    }
}

/// The scrubber's handle: 44 pt wide and 60 tall to touch (HIG), the page number beside it at rest.
enum ScrubberLayout {
    static let handleWidth: CGFloat = 44
    static let handleHeight: CGFloat = 60
    /// Room for the handle and a page number of up to four digits.
    static let restWidth: CGFloat = 110
    /// Seconds the number stays after the page changed.
    static let numberHold: Double = 2
}

// MARK: - Flashcards (Look up is in LookUpCard.swift)

struct FlashcardDraft: Identifiable {
    let id = UUID()
    var back: String
    var page: Int
}

/// "Make a flashcard": the selection is the back; the front is asked for.
struct FlashcardSheet: View {
    let draft: FlashcardDraft
    let source: String
    let onAdd: (String, String) -> Bool

    @State private var front = ""
    @State private var back: String
    @FocusState private var frontFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    init(draft: FlashcardDraft, source: String, onAdd: @escaping (String, String) -> Bool) {
        self.draft = draft
        self.source = source
        self.onAdd = onAdd
        _back = State(initialValue: draft.back)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Front") {
                    InkTextField(Text("Question"), text: $front, kind: .multiline, focus: $frontFocused)
                        .accessibilityIdentifier("flashcard.front")
                }
                Section {
                    InkTextField(Text("Answer"), text: $back, kind: .multiline)
                        .accessibilityIdentifier("flashcard.back")
                } header: {
                    Text("Back")
                } footer: {
                    Text("Linked to \(source)")
                }
            }
            .navigationTitle("Make a flashcard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Add card") {
                        if onAdd(front, back) { dismiss() }
                    }
                    .disabled(front.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("flashcard.add")
                }
            }
            .onAppear { frontFocused = true }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A file for the share sheet.
struct SharedFile: Identifiable {
    let url: URL
    var id: String { url.path(percentEncoded: false) }
}

/// The red ribbon on a bookmarked page (Read A1, Nav A2).
struct BookmarkRibbon: View {
    var width: CGFloat = 10

    @Environment(\.inkColors) private var colors

    var body: some View {
        RibbonShape()
            .fill(colors.danger)
            .frame(width: width, height: width * 1.5)
            .accessibilityHidden(true)
    }

    private struct RibbonShape: Shape {
        func path(in rect: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - rect.width * 0.4))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.closeSubpath()
            return p
        }
    }
}

enum LumenPageFilter: CaseIterable {
    case all, annotated, bookmarked

    @MainActor
    func entries(in model: PDFReaderModel, annotated: LumenPageMarks = LumenPageMarks()) -> [ReaderPageEntry] {
        guard self != .all else { return model.pageEntries }
        return model.pageEntries.filter { entry in
            switch entry {
            case .pdf(let index):
                return self == .bookmarked ? model.isBookmarked(index) : annotated.pdf.contains(index)
            case .inserted(let id, _, _):
                return self == .annotated && annotated.inserted.contains(id)
            }
        }
    }

    var title: String {
        switch self {
        case .all: LumenPDFStrings.tr("All")
        case .annotated: LumenPDFStrings.tr("Annotated")
        case .bookmarked: LumenPDFStrings.tr("Bookmarked")
        }
    }

    var symbol: String {
        switch self {
        case .all: "square.grid.2x2"
        case .annotated: "pencil"
        case .bookmarked: "bookmark"
        }
    }
}
