// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The inspector's tabs (board pen.js `inspector`): the pen, the page and the notebook.
enum LumenInspectorTab: String, CaseIterable, Identifiable, Hashable {
    case pen, page, info

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pen: LumenNotebookStrings.tr("Pen")
        case .page: LumenNotebookStrings.tr("Page")
        case .info: LumenNotebookStrings.tr("Info")
        }
    }
}

enum InspectorPageAction: String {
    case paper, addPage, overview

    func enabled(readOnly: Bool) -> Bool { self == .overview || !readOnly }
}

/// The notebook inspector (board pen.js `inspector`), behind `LumenFlags.notebook`: Pen, Page and Info in one place.
/// On an iPad a 340 pt panel at the right of the page, 28 pt corners; on an iPhone a large sheet with Done. It shows
/// what the pen box, the page panel and Notebook info already show, through the same calls.
struct LumenNotebookInspector: View {
    @Bindable var model: NotebookEditorModel
    let isSheet: Bool
    let onClose: () -> Void
    let onChangePaper: () -> Void
    let onAddPage: () -> Void
    let onOverview: () -> Void

    @State private var tab: LumenInspectorTab = .pen
    @Environment(\.inkColors) private var colors

    /// The panel's width on an iPad (board: 340).
    static let width: CGFloat = 340

    var body: some View {
        LumenInspectorShell(isSheet: isSheet, tab: $tab, onClose: onClose) { tab in
            switch tab {
            case .pen: PenBoxView(model: model, inInspector: true)
            case .page: pageTab
            case .info: NotebookInfoPanel(model: model).padding(Tokens.Spacing.s4)
            }
        }
    }

    // MARK: Page

    private var pageTab: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            if let page = model.currentPage {
                fact(LumenNotebookStrings.tr("Page"),
                     LumenNotebookStrings.tr("\(page.index + 1) of \(model.pages.count)"))
                fact(LumenNotebookStrings.tr("Kind"),
                     page.isWhiteboard ? LumenNotebookStrings.tr("Whiteboard") : LumenNotebookStrings.tr("Paper"))
                InkToggle(isOn: Binding(get: { model.currentPage?.bookmarked == true },
                                        set: { _ in model.toggleBookmark(page.id) })) {
                    Text(verbatim: LumenNotebookStrings.tr("Bookmark this page"))
                }
                .disabled(model.isReadOnly)
                .accessibilityIdentifier("inspector.bookmark")
            }
            VStack(spacing: Tokens.Spacing.s2) {
                action(LumenNotebookStrings.tr("Change paper…"), symbol: "doc.richtext", id: .paper, run: onChangePaper)
                action(LumenNotebookStrings.tr("Add page"), symbol: "plus.square", id: .addPage, run: onAddPage)
                action(LumenNotebookStrings.tr("Page overview"), symbol: "square.grid.2x2", id: .overview, run: onOverview)
            }
        }
        .padding(Tokens.Spacing.s4)
    }

    private func fact(_ title: String, _ value: String) -> some View {
        HStack {
            Text(verbatim: title).foregroundStyle(colors.onSurface)
            Spacer(minLength: Tokens.Spacing.s3)
            Text(verbatim: value).foregroundStyle(colors.onSurfaceMuted).monospacedDigit()
        }
        .font(.body)
        .accessibilityElement(children: .combine)
    }

    private func action(_ title: String, symbol: String, id: InspectorPageAction, run: @escaping () -> Void) -> some View {
        InkButton(variant: .secondary, action: run) {
            Label(title, systemImage: symbol)
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
        }
        .disabled(!id.enabled(readOnly: model.isReadOnly))
        .accessibilityIdentifier("inspector.\(id.rawValue)")
    }
}

/// The inspector's frame (board pen.js `inspector`): the header with its close button (Done in a sheet), the Pen,
/// Page and Info tabs, and the chosen tab's content scrolling under them. The notebook and the PDF reader fill it
/// with their own tabs.
struct LumenInspectorShell<Content: View>: View {
    let isSheet: Bool
    @Binding var tab: LumenInspectorTab
    let onClose: () -> Void
    @ViewBuilder let content: (LumenInspectorTab) -> Content

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            InkSegmentedControl(Text(verbatim: LumenNotebookStrings.tr("Inspector")), selection: $tab,
                                segments: LumenInspectorTab.allCases.map { InkSegment($0, Text(verbatim: $0.title)) })
                .padding(.horizontal, Tokens.Spacing.s4)
                .padding(.bottom, Tokens.Spacing.s2)
                .accessibilityIdentifier("inspector.tabs")
            ScrollView {
                content(tab)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("inspector")
    }

    private var header: some View {
        HStack {
            Text(verbatim: LumenNotebookStrings.tr("Inspector"))
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if isSheet {
                InkButton(L10n.tr("Done"), variant: .quiet, action: onClose)
                    .accessibilityIdentifier("inspector.done")
            } else {
                InkTapArea(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(verbatim: LumenNotebookStrings.tr("Close inspector")))
                .accessibilityIdentifier("inspector.close")
            }
        }
        .padding(.leading, Tokens.Spacing.s4)
        .padding(.trailing, Tokens.Spacing.s2)
        .padding(.vertical, Tokens.Spacing.s2)
    }
}

/// The inspector's panel on an iPad: the raised surface with its card shadow and 28 pt corners, 16 pt from the
/// page's edges. A panel of content, so solid, never glass.
struct LumenInspectorPanel<Content: View>: View {
    /// Where the panel is on the screen, for the pen tray to stay clear of it.
    var onFrame: (CGRect?) -> Void = { _ in }
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(width: LumenNotebookInspector.width)
            .frame(maxHeight: .infinity)
            .lumenCard(radius: 28, padding: 0)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onFrame($0) }
            .onDisappear { onFrame(nil) }
            .padding(Tokens.Spacing.s4)
    }
}
