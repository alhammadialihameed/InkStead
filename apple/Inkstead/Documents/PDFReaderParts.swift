// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI
import UIKit

// The pieces of the PDF reader that float over or sit beside the pages
// (flow 4): the page strip, the pen tray, the selection menu, the page
// scrubber and the way back after a jump.

// MARK: - Page strip (Read A1)

/// The pages down the leading side while the sidebar is closed.
struct PDFPageStrip: View {
    @Bindable var model: PDFReaderModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: Tokens.Spacing.s4) {
                    ForEach(model.pageEntries) { entry in
                        switch entry {
                        case .pdf(let index): pdfTile(index).id(index)
                        case .inserted(let id, let after, _):
                            InsertedPageTile(model: model, id: id, after: after, width: 64).id(id)
                        }
                    }
                    // Main: "Insert a page after this one".
                    InsertPageButton(model: model)
                }
                .padding(.vertical, Tokens.Spacing.s4)
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(model.currentPage, anchor: .center) }
            .onChange(of: model.currentPage) { _, page in
                withInkAnimation(Tokens.Motion.select) { proxy.scrollTo(page, anchor: .center) }
            }
        }
        .background(colors.surface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Pages"))
        .accessibilityIdentifier("pdf.strip")
    }

    private func pdfTile(_ index: Int) -> some View {
        let current = index == model.currentPage && model.insertedPageShown == nil
        return Button {
            model.insertedPageShown = nil
            model.jump(toPage: index)
        } label: {
            VStack(spacing: Tokens.Spacing.s1) {
                PDFPageThumbnail(pdf: model.pdf, index: index)
                    .frame(width: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(current ? colors.accent : colors.outline, lineWidth: current ? 2.5 : 1)
                    )
                    .overlay(alignment: .topTrailing) {
                        if model.isBookmarked(index) {
                            BookmarkRibbon().padding(.trailing, 4)
                        } else if hasNotes(index) {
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
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Page \(index + 1)"))
        .accessibilityValue(model.isBookmarked(index) ? Text("Bookmarked") : Text(verbatim: ""))
        .accessibilityAddTraits(current ? .isSelected : [])
        .contextMenu {
            Button { model.insertPage(after: index) } label: {
                Label { Text(verbatim: CG.tr("Insert page after")) } icon: { Image(systemName: "plus.rectangle.portrait") }
            }
        }
    }

    private func hasNotes(_ index: Int) -> Bool {
        !(model.highlightsByPage[index]?.isEmpty ?? true) || model.inkedPages.contains(index)
    }
}

// MARK: - Pen tray (Read A1)

/// The pens standing in a tray at the bottom, then the active pen's colors.
struct PDFPenTray: View {
    @Bindable var model: PDFReaderModel

    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme

    private var pen: InkTool { model.tool.penTool ?? model.lastPen }
    /// The row's own width, so the tray hugs it and scrolls when the pane is narrower.
    @State private var rowWidth: CGFloat = 0

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .bottom, spacing: Tokens.Spacing.s3) {
                ForEach(InkTool.allCases) { tool in
                    trayButton(glyph: glyph(for: tool), label: Text(tool.name), id: "pdf.tool.\(tool.rawValue)",
                               color: inkColor(model.style(for: tool).color), isOn: model.tool == .pen(tool)) {
                        model.tool = model.tool == .pen(tool) ? .select : .pen(tool)
                    }
                }
                trayButton(glyph: .eraser, label: Text("Eraser"), id: "pdf.tool.eraser", color: colors.accent, isOn: model.tool == .eraser) {
                    model.tool = model.tool == .eraser ? .select : .eraser
                }
                trayButton(glyph: .lasso, label: Text("Lasso"), id: "pdf.tool.lasso", color: colors.accent, isOn: model.tool == .lasso) {
                    model.tool = model.tool == .lasso ? .select : .lasso
                }
                trayButton(glyph: .excerpt, label: Text("Excerpt pen"), id: "pdf.tool.excerpt", color: colors.accent, isOn: model.tool == .excerpt) {
                    model.tool = model.tool == .excerpt ? .select : .excerpt
                }
                Rectangle()
                    .fill(colors.outline)
                    .frame(width: 1, height: 44)
                    .padding(.bottom, Tokens.Spacing.s2)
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
            .padding(.horizontal, Tokens.Spacing.s6)
            .padding(.bottom, Tokens.Spacing.s2)
            .frame(height: 86, alignment: .bottom)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: rowWidth > 0 ? rowWidth : nil)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.10), radius: 18, y: 10)
        )
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Tools"))
        .accessibilityIdentifier("pdf.penTray")
    }

    private func glyph(for tool: InkTool) -> TrayGlyph {
        TrayGlyph(InkIcon.forTool(tool)) ?? .ballpoint
    }

    private func inkColor(_ hex: String) -> Color {
        InkColor(hex: hex)?.uiColor(scheme: scheme, colors: colors) ?? colors.onSurface
    }

    /// A pen standing in the tray; the chosen one is lifted out.
    private func trayButton(glyph: TrayGlyph, label: Text, id: String, color: Color, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            TrayObject(glyph: glyph, color: color)
                .frame(width: 34, height: 100)
                .offset(y: isOn ? 0 : 14)
                .frame(width: 34, height: 84, alignment: .top)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                .inkAnimation(Tokens.Motion.select, value: isOn)
                .frame(minWidth: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.bottom, -Tokens.Spacing.s2)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// All colors of the pen and its widths.
    private func colorWheel(style: InkStyle) -> some View {
        Menu {
            Section {
                ForEach(pen == .highlighter ? InkPalette.highlighters : InkPalette.pens) { entry in
                    Button {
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
                    Button {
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
            Circle()
                .fill(AngularGradient(
                    colors: [Tokens.Ink.inkRed, Tokens.Ink.inkOrange, Tokens.Ink.hlYellow, Tokens.Ink.inkGreen,
                             Tokens.Ink.inkLightBlue, Tokens.Ink.inkPurple, Tokens.Ink.inkRed],
                    center: .center
                ))
                .overlay(Circle().fill(colors.surfaceRaised).padding(9))
                .frame(width: 30, height: 30)
                .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                .contentShape(Circle())
        }
        .accessibilityLabel(Text("More colors"))
        .accessibilityIdentifier("pdf.tool.colors")
    }
}

// MARK: - Selection menu (Mark A1)

/// Over a text selection: the highlight colors, then Copy, Add note, Look up,
/// Clip to note, Flashcard and More.
struct SelectionMenu: View {
    @Bindable var model: PDFReaderModel
    let onLookUp: (String) -> Void
    let onFlashcard: (String, Int) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(HighlightPalette.all) { entry in
                    Button { model.highlightSelection(color: entry.hex) } label: {
                        Circle()
                            .fill(entry.color)
                            .frame(width: 26, height: 26)
                            .overlay(Circle().strokeBorder(Color.black.opacity(0.10), lineWidth: 1))
                            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("\(entry.title) highlight"))
                    .accessibilityIdentifier("pdf.highlight.\(entry.name.lowercased())")
                }
                // Mark A1: a line under or through the words instead.
                Rectangle()
                    .fill(colors.outline)
                    .frame(width: 1, height: 28)
                    .padding(.horizontal, 4)
                    .accessibilityHidden(true)
                markButton(.underline, symbol: "underline", title: CG.tr("Underline"))
                markButton(.strikethrough, symbol: "strikethrough", title: CG.tr("Strikethrough"))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Tokens.Spacing.s1)
            .padding(.bottom, Tokens.Spacing.s1)
            .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 0)], spacing: 0) {
                action("Copy", symbol: "doc.on.doc", id: "pdf.selection.copy") { model.copySelection() }
                    .disabled(!model.allowsCopying)
                action("Add note", symbol: "note.text", id: "pdf.selection.note") { model.noteOnSelection() }
                action("Look up", symbol: "book", id: "pdf.selection.lookUp") {
                    guard let text = model.textSelection?.text else { return }
                    onLookUp(text)
                }
                .disabled(!model.allowsCopying)
                action("Clip to note", symbol: "scissors", id: "pdf.selection.clip") { clip() }
                action("Flashcard", symbol: "rectangle.on.rectangle", id: "pdf.selection.flashcard") {
                    guard let selection = model.textSelection else { return }
                    onFlashcard(selection.text, selection.firstPage ?? model.currentPage)
                    cancel()
                }
                .disabled(!model.allowsCopying)
                Menu {
                    Button(action: cancel) { Label("Cancel selection", systemImage: "xmark") }
                } label: {
                    label("More", symbol: "ellipsis")
                }
                .accessibilityIdentifier("pdf.selection.more")
            }
            .padding(.top, Tokens.Spacing.s1)
        }
        .padding(Tokens.Spacing.s2)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.16), radius: 22, y: 12)
        )
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Selection"))
        .accessibilityIdentifier("pdf.selectionBar")
    }

    private func markButton(_ kind: DocMarkKind, symbol: String, title: String) -> some View {
        Button { model.markSelection(kind) } label: {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityIdentifier("pdf.mark.\(kind.rawValue)")
    }

    private func action(_ title: LocalizedStringKey, symbol: String, id: String, run: @escaping () -> Void) -> some View {
        Button(action: run) { label(title, symbol: symbol) }
            .buttonStyle(.plain)
            .accessibilityIdentifier(id)
    }

    private func label(_ title: LocalizedStringKey, symbol: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.body)
                .frame(height: 22)
                .accessibilityHidden(true)
            Text(title)
                .font(.caption.weight(.medium))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(colors.onSurface)
        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget + 8)
        .contentShape(Rectangle())
    }

    private func clip() {
        guard let part = model.textSelection?.parts.first else { return }
        model.tool = .select
        model.excerptArea = ExcerptArea(page: part.page, rect: InkGeometry.union(part.rects).insetBy(dx: -4, dy: -4))
        cancel()
    }

    private func cancel() {
        model.textSelection = nil
        model.display?.clearTextSelection()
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
            Button(action: onBack) {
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
            .buttonStyle(.plain)
            .accessibilityIdentifier("pdf.backToPage")
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Close"))
        }
        .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.12), radius: 12, y: 4))
        .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1))
    }
}

// MARK: - Page scrubber (Nav A1)

/// A handle on the trailing edge: drag it through the book, with the page
/// and its section shown beside it.
struct PageScrubber: View {
    @Bindable var model: PDFReaderModel

    @State private var dragPage: Int?
    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var direction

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
                        .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1))
                        .fixedSize()
                        .position(x: rtl ? 40 + bubbleWidth / 2 : proxy.size.width - 40 - bubbleWidth / 2, y: y)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { bubbleWidth = $0 }
                }
                Capsule()
                    .fill(colors.surfaceRaised)
                    .overlay(Capsule().strokeBorder(dragPage == nil ? colors.outline : colors.accent, lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.10), radius: 4, y: 1)
                    .frame(width: 10, height: handleHeight)
                    .frame(width: 32, height: handleHeight + 16)
                    .contentShape(Rectangle())
                    .position(x: rtl ? 16 : proxy.size.width - 16, y: y)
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
        .frame(width: dragPage == nil ? 36 : 420)
        .environment(\.layoutDirection, .leftToRight)
    }

    @State private var bubbleWidth: CGFloat = 0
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

// MARK: - Look up and flashcards

struct LookUpTerm: Identifiable {
    let id = UUID()
    let text: String
}

/// The system dictionary for a word or phrase.
struct LookUpView: UIViewControllerRepresentable {
    let term: String

    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: String(term.prefix(200)))
    }

    func updateUIViewController(_ controller: UIReferenceLibraryViewController, context: Context) {}
}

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
                    TextField("Question", text: $front, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($frontFocused)
                        .accessibilityIdentifier("flashcard.front")
                }
                Section {
                    TextField("Answer", text: $back, axis: .vertical)
                        .lineLimit(2...8)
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
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add card") {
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
