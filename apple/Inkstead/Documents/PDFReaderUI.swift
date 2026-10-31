// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI

/// The PDF reader (flow 4): title bar with the tools, the optional sidebar,
/// the pages, and the bars for a text selection, the pen and forms.
struct PDFReaderView: View {
    @Bindable var model: PDFReaderModel
    let backTitle: Text
    let startPage: Int
    let onClose: () -> Void

    @State private var showsSidebar: Bool?
    @State private var sidebarTab: DocumentSidebarTab = .contents
    @State private var askingPage = false
    @State private var pageEntry = ""
    @State private var showsExport = false
    @State private var showsMargin = false
    @State private var showsHistory = false

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?

    private var isCompact: Bool { sizeClass == .compact }

    /// DOC-04: open by default in landscape, closed in portrait.
    private var sidebarVisible: Bool {
        showsSidebar ?? (!isCompact && verticalSizeClass == .compact)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            HStack(spacing: 0) {
                if sidebarVisible && !isCompact {
                    DocumentSidebar(model: model, tab: $sidebarTab)
                        .frame(width: 300)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    Rectangle().fill(colors.outline).frame(width: 1)
                }
                pages
            }
        }
        .background(colors.surfaceSunken)
        .sheet(isPresented: Binding(get: { sidebarVisible && isCompact }, set: { showsSidebar = $0 })) {
            NavigationStack {
                DocumentSidebar(model: model, tab: $sidebarTab)
                    .navigationTitle(Text(verbatim: model.title))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showsSidebar = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
            .inkThemed()
        }
        .sheet(item: $model.activeHighlight) { highlight in
            HighlightEditorSheet(model: model, highlight: highlight)
                .inkThemed()
        }
        .sheet(item: $model.excerptArea, onDismiss: { model.tool = model.tool == .excerpt ? .select : model.tool }) { area in
            ExcerptSheet(model: model, area: area)
                .inkThemed()
        }
        .sheet(isPresented: $showsExport) {
            PDFExportSheet(model: model)
                .inkThemed()
        }
        .sheet(isPresented: $showsMargin) {
            MarginSheet(model: model)
                .inkThemed()
        }
        .alert("Go to page", isPresented: $askingPage) {
            TextField("Page number or label", text: $pageEntry)
                .keyboardType(.numbersAndPunctuation)
            Button("Go") { goToEnteredPage() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Page \(model.currentPage + 1) of \(model.pageCount)")
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: model.errorMessage ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.saveNow() }
        }
        .onDisappear { model.saveNow() }
        .sheet(isPresented: $showsHistory) {
            if let source = DocumentVersionSource(document: model.backend) {
                VersionHistorySheet(source: source) { _ in
                    model.pullRemoteChanges()
                }
                .inkThemed()
            }
        }
        .onChange(of: model.currentPage, initial: true) { _, page in
            store?.notePosition(pageID: String(page))
        }
        .onChange(of: store?.remoteDocument) { _, change in
            guard let change else { return }
            let path = model.path
            if change.concerns(path) || change.concerns(path + ".md") || change.concerns(path + ".ink") {
                model.pullRemoteChanges()
            }
        }
        .task(id: model.toast) {
            guard model.toast != nil else { return }
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.medium)) { model.toast = nil }
        }
    }

    // MARK: Pages

    private var pages: some View {
        ZStack(alignment: .bottom) {
            PDFReaderRepresentable(model: model, startPage: startPage)
                .ignoresSafeArea(edges: .bottom)
                .accessibilityIdentifier("pdf.pages")
            VStack(spacing: Tokens.Spacing.s3) {
                if let toast = model.toast {
                    ToastBar(toast: LibraryToast(message: toast)) { model.toast = nil }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if model.textSelection != nil {
                    SelectionBar(model: model)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if case .pen(let tool) = model.tool {
                    PenBar(model: model, tool: tool)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if model.tool == .excerpt {
                    HintBar(text: Text("Drag a rectangle around the part to clip"))
                }
            }
            .padding(.bottom, Tokens.Spacing.s4)
            .animation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.medium), value: model.textSelection)
        }
        .overlay(alignment: .top) {
            if model.hasForm {
                FormBar(model: model)
                    .padding(.top, Tokens.Spacing.s2)
            }
        }
    }

    // MARK: Title bar

    private var topBar: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            DocBarButton(text: backTitle, id: "pdf.back", action: close) {
                Image(systemName: "chevron.left").font(.body.weight(.semibold))
            }
            DocBarButton(label: "Contents and pages", id: "pdf.sidebar", isOn: sidebarVisible) {
                withAnimation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.long)) {
                    showsSidebar = !sidebarVisible
                }
            } content: {
                InkIconView(icon: .sidebar, size: 20)
            }
            Button {
                pageEntry = ""
                askingPage = true
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(pageLine)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(1)
                    Text(verbatim: model.title)
                        .font(.system(.headline, design: .serif))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .buttonStyle(.plain)
            .padding(.leading, Tokens.Spacing.s1)
            .layoutPriority(1)
            .accessibilityHint(Text("Go to page"))
            .accessibilityIdentifier("pdf.pageNumber")

            Spacer(minLength: Tokens.Spacing.s2)

            toolButtons
            divider
            DocBarButton(label: "Undo", id: "pdf.undo", action: model.undo) {
                InkIconView(icon: .undo, size: 20)
            }
            .disabled(!model.canUndo)
            .keyboardShortcut("z", modifiers: .command)
            // On a phone the bar has no room for Redo and the title; Redo moves to More.
            if !isCompact {
                DocBarButton(label: "Redo", id: "pdf.redo", action: model.redo) {
                    InkIconView(icon: .redo, size: 20)
                }
                .disabled(!model.canRedo)
                .keyboardShortcut("z", modifiers: [.command, .shift])
                divider
                // On a phone Search moves to More too, so the title keeps some room.
                DocBarButton(label: "Search", id: "pdf.search", isOn: sidebarVisible && sidebarTab == .search) {
                    sidebarTab = .search
                    showsSidebar = true
                } content: {
                    Image(systemName: "magnifyingglass")
                }
                .keyboardShortcut("f", modifiers: .command)
            }
            moreMenu
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(height: 60)
        .background(colors.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(colors.outline).frame(height: 1)
        }
    }

    @ViewBuilder
    private var toolButtons: some View {
        DocBarButton(label: "Select text", id: "pdf.tool.select", isOn: model.tool == .select) {
            model.tool = .select
        } content: {
            Image(systemName: "character.cursor.ibeam")
        }
        if isCompact {
            Menu {
                ForEach(InkTool.allCases) { tool in
                    Button { model.tool = .pen(tool) } label: { Text(tool.name) }
                }
                Button { model.tool = .eraser } label: { Text("Eraser") }
                Button { model.tool = .excerpt } label: { Text("Excerpt pen") }
            } label: {
                InkIconView(icon: model.tool.drawsInk ? InkIcon.forTool(model.tool.penTool ?? .ballpoint) : .pen, size: 20)
                    .foregroundStyle(model.tool == .select ? colors.onSurface : colors.onAccentContainer)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                            .fill(model.tool == .select ? Color.clear : colors.accentContainer)
                    )
            }
            .accessibilityLabel(Text("Tools"))
            .accessibilityIdentifier("pdf.tools")
        } else {
            ForEach(InkTool.allCases) { tool in
                DocBarButton(text: Text(tool.name), id: "pdf.tool.\(tool.rawValue)", isOn: model.tool == .pen(tool)) {
                    model.tool = model.tool == .pen(tool) ? .select : .pen(tool)
                } content: {
                    InkIconView(icon: InkIcon.forTool(tool), size: 20)
                }
            }
            DocBarButton(label: "Eraser", id: "pdf.tool.eraser", isOn: model.tool == .eraser) {
                model.tool = model.tool == .eraser ? .select : .eraser
            } content: {
                InkIconView(icon: .eraser, size: 20)
            }
            DocBarButton(label: "Excerpt pen", id: "pdf.tool.excerpt", isOn: model.tool == .excerpt) {
                model.tool = model.tool == .excerpt ? .select : .excerpt
            } content: {
                Image(systemName: "scissors")
            }
        }
    }

    private var moreMenu: some View {
        Menu {
            if isCompact {
                Button(action: model.redo) { Label("Redo", systemImage: "arrow.uturn.forward") }
                    .disabled(!model.canRedo)
                Button {
                    sidebarTab = .search
                    showsSidebar = true
                } label: { Label("Search", systemImage: "magnifyingglass") }
            }
            Button { askingPage = true } label: { Label("Go to page", systemImage: "arrow.right.doc.on.clipboard") }
            Button { showsMargin = true } label: { Label("Extra margin", systemImage: "rectangle.righthalf.inset.filled") }
            Button { showsExport = true } label: { Label("Export as PDF", systemImage: "square.and.arrow.up") }
            if model.hasHistory {
                Button {
                    model.flushSaves()
                    showsHistory = true
                } label: {
                    Label { Text(history: "Version history") } icon: { Image(systemName: "clock.arrow.circlepath") }
                }
                .accessibilityIdentifier("reader.history")
            }
            if model.hasForm {
                Toggle(isOn: Binding(get: { model.showsFormFields }, set: {
                    model.showsFormFields = $0
                    model.display?.refreshOverlays(pages: nil)
                })) {
                    Label("Highlight fields", systemImage: "rectangle.and.pencil.and.ellipsis")
                }
            }
            Toggle(isOn: Binding(get: { model.fingerDraws }, set: {
                model.fingerDraws = $0
                model.display?.applyToolMode()
            })) {
                Label("Draw with finger", systemImage: "hand.draw")
            }
            if let store, let entry = try? store.backend?.item(model.path + ".md") {
                Divider()
                Button {
                    close()
                    store.open(entry, from: model.title)
                } label: {
                    Label("Open annotations", systemImage: "doc.text")
                }
            }
        } label: {
            InkIconView(icon: .more, size: 20)
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("More"))
        .accessibilityIdentifier("pdf.more")
    }

    private var divider: some View {
        Rectangle()
            .fill(colors.outline)
            .frame(width: 1, height: 24)
            .padding(.horizontal, Tokens.Spacing.s1)
    }

    private var pageLine: String {
        guard model.pageCount > 0 else { return "" }
        // A phone bar has room for the short form only.
        if isCompact { return "\(model.currentPage + 1) / \(model.pageCount)" }
        let label = model.pdf.page(at: model.currentPage)?.label
        if let label, label != String(model.currentPage + 1) {
            return L10n.tr("Page \(label) · \(model.currentPage + 1) of \(model.pageCount)")
        }
        return L10n.tr("Page \(model.currentPage + 1) of \(model.pageCount)")
    }

    /// A number, or the PDF's own page label such as "xii" (DOC-04).
    private func goToEnteredPage() {
        let entry = pageEntry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entry.isEmpty else { return }
        if let number = Int(entry), (1...max(1, model.pageCount)).contains(number) {
            model.go(toPage: number - 1)
            return
        }
        for index in 0..<model.pageCount where model.pdf.page(at: index)?.label?.caseInsensitiveCompare(entry) == .orderedSame {
            model.go(toPage: index)
            return
        }
        model.toast = L10n.tr("There is no page \(entry)")
    }

    private func close() {
        model.closeNow()
        onClose()
    }
}

extension ReaderTool {
    var penTool: InkTool? {
        if case .pen(let tool) = self { return tool }
        return nil
    }
}

// MARK: - Bars

/// The menu for a text selection: highlight colors, note, copy and clip (DOC-03).
private struct SelectionBar: View {
    @Bindable var model: PDFReaderModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            ForEach(HighlightPalette.all) { entry in
                Button { model.highlightSelection(color: entry.hex) } label: {
                    Circle()
                        .fill(entry.color)
                        .frame(width: Tokens.Size.swatch, height: Tokens.Size.swatch)
                        .overlay(Circle().strokeBorder(colors.outline, lineWidth: 1))
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(entry.title) highlight"))
                .accessibilityIdentifier("pdf.highlight.\(entry.name.lowercased())")
            }
            Rectangle().fill(colors.outline).frame(width: 1, height: 24)
            Button { model.noteOnSelection() } label: { Label("Add note", systemImage: "text.bubble") }
            Button { model.copySelection() } label: { Label("Copy", systemImage: "doc.on.doc") }
                .disabled(!model.allowsCopying)
            Button {
                guard let part = model.textSelection?.parts.first else { return }
                model.tool = .select
                model.excerptArea = ExcerptArea(page: part.page, rect: InkGeometry.union(part.rects).insetBy(dx: -4, dy: -4))
                model.textSelection = nil
                model.display?.clearTextSelection()
            } label: {
                Label("Clip to note", systemImage: "scissors")
            }
            Button {
                model.textSelection = nil
                model.display?.clearTextSelection()
            } label: {
                Label("Cancel selection", systemImage: "xmark")
            }
        }
        .labelStyle(.iconOnly)
        .font(.body)
        .foregroundStyle(colors.onSurface)
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(height: 56)
        .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.12), radius: 12, y: 4))
        .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pdf.selectionBar")
    }
}

/// Colors and widths of the active pen.
private struct PenBar: View {
    @Bindable var model: PDFReaderModel
    let tool: InkTool

    @Environment(\.inkColors) private var colors

    var body: some View {
        let style = model.style(for: tool)
        HStack(spacing: Tokens.Spacing.s2) {
            ForEach(InkPalette.quickColors(for: tool) + extraColors) { entry in
                Button { model.setColor(entry.hex, for: tool) } label: {
                    Circle()
                        .fill(entry.color)
                        .frame(width: Tokens.Size.swatch, height: Tokens.Size.swatch)
                        .overlay(Circle().strokeBorder(colors.outline, lineWidth: 1))
                        .padding(3)
                        .overlay(
                            Circle().strokeBorder(InkColor.normalized(style.color) == entry.hex ? colors.accent : .clear, lineWidth: 2)
                        )
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: entry.title))
                .accessibilityAddTraits(InkColor.normalized(style.color) == entry.hex ? .isSelected : [])
            }
            Rectangle().fill(colors.outline).frame(width: 1, height: 24)
            ForEach(tool.quickWidthsMM, id: \.self) { mm in
                let width = Float(Units.mm(mm))
                Button { model.setWidth(width, for: tool) } label: {
                    Circle()
                        .fill(colors.onSurface)
                        .frame(width: min(22, max(4, CGFloat(Units.mm(mm)) * 1.6)), height: min(22, max(4, CGFloat(Units.mm(mm)) * 1.6)))
                        .frame(width: 36, height: Tokens.Size.hitTarget)
                        .background(
                            RoundedRectangle(cornerRadius: Tokens.Radius.s)
                                .fill(abs(style.width - width) < 0.05 ? colors.accentContainer : .clear)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: String(format: "%.1f mm", mm)))
            }
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(height: 56)
        .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.12), radius: 12, y: 4))
        .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pdf.penBar")
    }

    private var extraColors: [InkPalette.Entry] {
        tool == .highlighter ? Array(InkPalette.highlighters.dropFirst(3)) : [InkPalette.pens[6]]
    }
}

/// "This PDF has a form" with the Highlight fields switch (DOC-15).
private struct FormBar: View {
    @Bindable var model: PDFReaderModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: "rectangle.and.pencil.and.ellipsis")
                .foregroundStyle(colors.accent)
            Text("This PDF has a form")
                .font(.subheadline)
                .foregroundStyle(colors.onSurface)
            Toggle(isOn: Binding(get: { model.showsFormFields }, set: {
                model.showsFormFields = $0
                model.display?.refreshOverlays(pages: nil)
            })) {
                Text("Highlight fields")
                    .font(.subheadline)
            }
            .fixedSize()
            .accessibilityIdentifier("pdf.form.highlight")
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.08), radius: 8, y: 2))
        .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1))
    }
}

struct HintBar: View {
    let text: Text

    @Environment(\.inkColors) private var colors

    var body: some View {
        text
            .font(.subheadline)
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.vertical, Tokens.Spacing.s3)
            .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.08), radius: 8, y: 2))
            .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1))
    }
}

/// A 44 pt title bar button, highlighted when on (as in the notebook editor).
struct DocBarButton<Label: View>: View {
    let label: Text
    let id: String
    var isOn = false
    let action: () -> Void
    @ViewBuilder let content: () -> Label

    init(label: LocalizedStringKey, id: String, isOn: Bool = false, action: @escaping () -> Void, @ViewBuilder content: @escaping () -> Label) {
        self.init(text: Text(label), id: id, isOn: isOn, action: action, content: content)
    }

    init(text: Text, id: String, isOn: Bool = false, action: @escaping () -> Void, @ViewBuilder content: @escaping () -> Label) {
        self.label = text
        self.id = id
        self.isOn = isOn
        self.action = action
        self.content = content
    }

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            content()
                .foregroundStyle(isOn ? colors.onAccentContainer : (isEnabled ? colors.onSurface : colors.onSurfaceMuted.opacity(0.5)))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                        .fill(isOn ? colors.accentContainer : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
