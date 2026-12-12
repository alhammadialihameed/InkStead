// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The Lumen PDF reader's own words (table "LumenPDF"): the Read/Write switch and the inspector.
enum LumenPDFStrings {
    static let table = "LumenPDF"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

/// Read or Write (board read/pdf.js `pdf-mode`): one PDF, two ways to work on it. Write keeps the pens out like a
/// notebook; Read puts them away. It only changes what the reader shows: the ink, the annotation model and the
/// touch handling are the same in both.
enum LumenPDFMode: String, CaseIterable, Identifiable, Hashable {
    case read, write

    var id: String { rawValue }

    var title: String {
        switch self {
        case .read: LumenPDFStrings.tr("Read")
        case .write: LumenPDFStrings.tr("Write")
        }
    }
}

/// The PDF inspector (board read/pdf.js `pdfInspector`), behind `LumenFlags.pdf`: Pen, Page and Info in the
/// notebook's inspector frame. On an iPad the 340 pt panel at the page's trailing side, on an iPhone a large sheet.
/// It shows what the pen tray, the page sidebar, Extra margin and Document info already do, through the same calls.
struct LumenPDFInspector: View {
    @Bindable var model: PDFReaderModel
    @Binding var paper: String
    let isSheet: Bool
    let isWriting: Bool
    let onClose: () -> Void
    let onWrite: () -> Void

    @State private var tab: LumenInspectorTab = .pen

    var body: some View {
        LumenInspectorShell(isSheet: isSheet, tab: $tab, onClose: onClose) { tab in
            switch tab {
            case .pen: LumenPDFPenTab(model: model)
            case .page: LumenPDFPageTab(model: model, paper: $paper, isSheet: isSheet, isWriting: isWriting, onWrite: onWrite)
            case .info: LumenPDFInfoTab(model: model)
            }
        }
    }
}

// MARK: - Pen

/// The Pen tab: the PDF's tools, the pen's width and color, and Draw with finger; the same choices as the tray.
struct LumenPDFPenTab: View {
    @Bindable var model: PDFReaderModel

    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme

    private var pen: InkTool { model.tool.penTool ?? model.lastPen }
    private var style: InkStyle { model.style(for: pen) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            LumenInspectorSection(title: LumenNotebookStrings.tr("Pen")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: Tokens.Spacing.s2)], spacing: Tokens.Spacing.s2) {
                    ForEach(InkTool.allCases) { tool in
                        toolTile(icon: InkIcon.forTool(tool), title: tool.name, id: "inspector.tool.\(tool.rawValue)",
                                 isOn: model.tool == .pen(tool)) { model.tool = .pen(tool) }
                    }
                    toolTile(icon: .pen, title: L10n.tr("Excerpt pen"), id: "inspector.tool.excerpt", isOn: model.tool == .excerpt) {
                        model.tool = .excerpt
                    }
                    toolTile(icon: .eraser, title: L10n.tr("Eraser"), id: "inspector.tool.eraser", isOn: model.tool == .eraser) {
                        model.tool = .eraser
                    }
                    toolTile(icon: .lasso, title: L10n.tr("Lasso"), id: "inspector.tool.lasso", isOn: model.tool == .lasso) {
                        model.tool = .lasso
                    }
                }
            }
            LumenInspectorSection(title: LumenPDFStrings.tr("Width")) {
                HStack(spacing: Tokens.Spacing.s2) {
                    ForEach(pen.quickWidthsMM, id: \.self) { mm in widthButton(mm) }
                }
            }
            LumenInspectorSection(title: LumenPDFStrings.tr("Color")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Tokens.Size.hitTarget), spacing: Tokens.Spacing.s1)],
                          alignment: .leading, spacing: Tokens.Spacing.s1) {
                    ForEach(pen == .highlighter ? InkPalette.highlighters : InkPalette.pens) { entry in
                        ColorSwatch(entry: entry, isSelected: InkColor.normalized(style.color) == entry.hex) {
                            model.setColor(entry.hex, for: pen)
                            if model.tool.penTool == nil { model.tool = .pen(pen) }
                        }
                    }
                }
                .accessibilityIdentifier("inspector.colors")
            }
            InkToggle(isOn: Binding(get: { model.fingerDraws }, set: {
                model.fingerDraws = $0
                model.display?.applyToolMode()
            })) {
                Text(verbatim: L10n.tr("Draw with finger"))
            }
            .accessibilityIdentifier("inspector.fingerDraws")
        }
        .padding(Tokens.Spacing.s4)
    }

    private func toolTile(icon: InkIcon, title: String, id: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            VStack(spacing: Tokens.Spacing.s1) {
                InkIconView(icon: icon, size: 22)
                Text(verbatim: title)
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(isOn ? colors.accent : colors.onSurface)
            .frame(maxWidth: .infinity, minHeight: 64)
            .padding(.vertical, Tokens.Spacing.s1)
            // The selected look: the accent fill with its accent edge (DS-1).
            .inkSelected(isOn, in: RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous),
                         unselectedFill: colors.surfaceSunken)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func widthButton(_ mm: Double) -> some View {
        let points = Float(Units.mm(mm))
        let selected = abs(style.width - points) < 0.05
        let ink = InkColor(hex: style.color)?.uiColor(scheme: scheme, colors: colors) ?? colors.onSurface
        return InkTapArea {
            model.setWidth(points, for: pen)
            if model.tool.penTool == nil { model.tool = .pen(pen) }
        } label: {
            PenWave(kind: .width)
                .stroke(selected ? colors.surface : ink,
                        style: StrokeStyle(lineWidth: max(1.2, min(CGFloat(points) * 1.6, 9)), lineCap: .round))
                .frame(width: 36, height: 26)
                .frame(width: 56, height: 48)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.m + 2, style: .continuous)
                        .fill(selected ? colors.onSurface : colors.surfaceSunken)
                )
        }
        .accessibilityLabel(L10n.tr("Width \(String(format: "%.1f", mm)) mm"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Page

/// The Page tab: what this page is, the pages you add (Insert page after), Extra margin, and that the
/// file stays a PDF, with the way into Write.
struct LumenPDFPageTab: View {
    @Bindable var model: PDFReaderModel
    @Binding var paper: String
    let isSheet: Bool
    let isWriting: Bool
    let onWrite: () -> Void

    @Environment(\.inkColors) private var colors
    /// The iPhone's inspector is a sheet: Extra margin opens over it.
    @State private var showsMargin = false

    /// "PDF page 12 · your ink is bound to it", or the page of your own that is open.
    var boundLabel: String {
        if let id = model.insertedPageShown, let after = model.insertedAfterPage(id) {
            return LumenPDFStrings.tr("Your page · after PDF page \(model.pageLabel(after))")
        }
        return LumenPDFStrings.tr("PDF page \(model.pageLabel(model.currentPage)) · your ink is bound to it")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            LumenInspectorSection(title: LumenPDFStrings.tr("This page")) {
                Text(verbatim: boundLabel)
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("inspector.pageBound")
            }
            LumenInspectorSection(title: LumenPDFStrings.tr("Pages you add")) {
                InkPicker(selection: $paper, kind: .menu) {
                    ForEach(PaperTemplate.fallbackNames, id: \.self) { name in
                        Text(verbatim: PaperTemplate.title(name)).tag(name)
                    }
                } label: { Text(verbatim: LumenPDFStrings.tr("Paper")) }
                .accessibilityIdentifier("inspector.paper")
                action(LumenPDFStrings.tr("Add a page after this one"), symbol: "plus.rectangle.portrait", id: "inspector.addPage") {
                    model.insertPage(after: model.insertedPageShown.flatMap(model.insertedAfterPage) ?? model.currentPage, paper: paper)
                }
            }
            // Extra margin on iPhone too (review 2, PDF must-fix 5): beside the page on an iPad, over the inspector's
            // sheet on an iPhone.
            action(LumenPDFStrings.tr("Extra margin for ink"), symbol: "rectangle.righthalf.inset.filled", id: "inspector.margin") {
                if isSheet { showsMargin = true } else { model.showsMarginSheet = true }
            }
            .sheet(isPresented: $showsMargin) {
                MarginSheet(model: model)
                    .inkThemed()
                    .presentationDetents([.medium, .large])
            }
            LumenInspectorSection(title: LumenPDFStrings.tr("It stays a PDF")) {
                Text(verbatim: LumenPDFStrings.tr("The text stays selectable and searchable. Your writing and the pages you add are kept beside the file, so the PDF itself never changes."))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
                if !isWriting {
                    action(LumenPDFStrings.tr("Write like a notebook"), symbol: "book.closed", id: "inspector.write", run: onWrite)
                }
            }
        }
        .padding(Tokens.Spacing.s4)
    }

    private func action(_ title: String, symbol: String, id: String, run: @escaping () -> Void) -> some View {
        InkButton(variant: .secondary, action: run) {
            Label(title, systemImage: symbol)
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
        }
        .accessibilityIdentifier(id)
    }
}

// MARK: - Info

/// The Info tab: Document info's facts, then the work on this PDF (highlights, pages with ink, bookmarks).
struct LumenPDFInfoTab: View {
    let model: PDFReaderModel

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                ForEach(PDFInfoSheet(model: model).rows) { row in
                    LumenInspectorFact(title: row.label, value: row.value)
                        .accessibilityIdentifier("inspector.info.\(row.id)")
                }
            }
            LumenInspectorSection(title: LumenPDFStrings.tr("Your work on it")) {
                LumenInspectorFact(title: LumenPDFStrings.tr("Highlights"), value: L10n.number(model.highlights.count))
                LumenInspectorFact(title: LumenPDFStrings.tr("Pages with ink"), value: L10n.number(model.inkedPages.count))
                LumenInspectorFact(title: LumenPDFStrings.tr("Bookmarks"), value: L10n.number(model.bookmarks.count))
            }
        }
        .padding(Tokens.Spacing.s4)
    }
}

// MARK: - Pieces

/// A titled part of an inspector tab.
struct LumenInspectorSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(verbatim: title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// A fact in an inspector: its name, then its value.
struct LumenInspectorFact: View {
    let title: Text
    let value: String

    @Environment(\.inkColors) private var colors

    init(title: String, value: String) {
        self.title = Text(verbatim: title)
        self.value = value
    }

    init(title: LocalizedStringKey, value: String) {
        self.title = Text(title)
        self.value = value
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            title.foregroundStyle(colors.onSurface)
            Spacer(minLength: Tokens.Spacing.s3)
            Text(verbatim: value)
                .foregroundStyle(colors.onSurfaceMuted)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
        .font(.body)
        .accessibilityElement(children: .combine)
    }
}

extension PDFReaderModel {
    /// The original page remains untouched. Core stores the template on the inserted ink page.
    func insertPage(after page: Int, paper: String) {
        guard paper != ReaderPages.paper else { insertPage(after: page); return }
        do {
            let id = try backend.insertPageAfter(page, paper: paper)
            readingOrder = backend.readingOrder()
            textSelection = nil
            display?.clearTextSelection()
            insertedPageShown = id
            toast = CG.tr("Page inserted after \(pageLabel(page)). The PDF file stays the same.")
        } catch {
            errorMessage = error.userMessage
        }
    }
}
