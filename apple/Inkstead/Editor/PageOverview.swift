// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The page overview (PAG-08; flow 2 `e2-overview`, `e2-overview-select`, `e2-phone-overview`):
/// every page full screen, the current one ringed, bookmarks with their ribbon. Tap a page to go
/// there, hold one for its page menu, Select picks several for the bar at the bottom. Deleted
/// pages wait at the end for 30 days.
struct PageOverviewView: View {
    @Bindable var model: NotebookEditorModel

    @State private var selecting = false
    @State private var selected: Set<String> = []
    @State private var showsDeleted = false
    @State private var exported: SharedPDF?
    @State private var paperSheet: PaperSheet?
    /// Move to › New notebook…: the name for it.
    @State private var askingNewNotebook = false
    @State private var newNotebookName = ""

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass

    struct SharedPDF: Identifiable {
        let url: URL
        var id: String { url.path }
    }

    /// Six to a row on iPad, three on iPhone (QA-2-10: 140 and 100 pt columns).
    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: sizeClass == .compact ? 100 : 140), spacing: Tokens.Spacing.s4)]
    }

    /// The chosen pages in page order.
    private var chosen: [String] { model.pages.map(\.id).filter(selected.contains) }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: columns, spacing: Tokens.Spacing.s4) {
                        ForEach(Array(model.pages.enumerated()), id: \.element.id) { index, page in
                            OverviewTile(model: model, page: page, number: index + 1, selecting: selecting,
                                         isSelected: selected.contains(page.id), onChangePaper: { paperSheet = .change([$0]) }) {
                                if selecting {
                                    withInkAnimation(Tokens.Motion.select) { toggle(page.id) }
                                } else {
                                    model.go(toPage: page.id)
                                    dismiss()
                                }
                            }
                            .appDirection()
                            .id(page.id)
                        }
                    }
                    // Page 1 where the notebook starts, whatever the app's language.
                    .notebookPageOrder(rightToLeft: model.isRightToLeft)
                    .padding(Tokens.Spacing.s4)
                    if !model.deletedPages.isEmpty, !selecting {
                        DeletedPagesRow(count: model.deletedPages.count) { showsDeleted = true }
                            .appDirection()
                            .padding(.horizontal, Tokens.Spacing.s4)
                            .padding(.bottom, Tokens.Spacing.s4)
                    }
                    // Room for the selection bar.
                    if selecting { Color.clear.frame(height: 96) }
                }
                // The scroll view takes the notebook's direction too: a lazy grid in a scroll view
                // laid out in the app's direction kept the app's order in Arabic (page 1 on the right
                // of a left-to-right notebook, LargeTextRTL). Its tiles and rows switch back.
                .notebookPageOrder(rightToLeft: model.isRightToLeft)
                .onAppear {
                    if let id = model.currentPage?.id { proxy.scrollTo(id, anchor: .center) }
                }
            }
        }
        .background(colors.surfaceSunken)
        .overlay(alignment: .bottom) {
            VStack(spacing: Tokens.Spacing.s3) {
                // The editor's toast (Undo after Delete or Move to) shows here too, over the cover.
                if let toast = model.toast {
                    ToastView(toast: toast, actionID: "overview.toast.action") {
                        if let perform = toast.perform { perform() } else { model.redo() }
                        model.toast = nil
                    }
                    .transition(.inkSlide(.bottom, Tokens.Motion.toast))
                }
                if selecting {
                    selectionBar
                        .transition(.inkSlide(.bottom, Tokens.Motion.bar))
                }
            }
            .padding(.bottom, Tokens.Spacing.s4)
            .inkAnimation(Tokens.Motion.toast, value: model.toast)
        }
        .sheet(isPresented: $showsDeleted) {
            DeletedPagesSheet(model: model).inkThemed()
        }
        .sheet(item: $paperSheet) { sheet in
            TemplatePickerSheet(model: model, sheet: sheet, onScan: nil).inkThemed()
        }
        .sheet(item: $exported) { pdf in
            ShareSheet(items: [pdf.url])
        }
    }

    // MARK: Header (`ovHead`)

    private var header: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            if selecting {
                headerButton(Text(verbatim: selected.count == model.pages.count ? L10n.tr("Select none") : L10n.tr("Select all")),
                             id: "overview.selectAll") {
                    withInkAnimation(Tokens.Motion.select) {
                        selected = selected.count == model.pages.count ? [] : Set(model.pages.map(\.id))
                    }
                }
            } else {
                Color.clear.frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            }
            VStack(spacing: 0) {
                Text(verbatim: L10n.tr("\(model.pages.count) pages"))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                Text(verbatim: selecting ? L10n.tr("\(selected.count) selected") : model.title)
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                    .accessibilityIdentifier("overview.title")
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if !selecting {
                headerButton(Text("Select"), id: "overview.select") {
                    withInkAnimation(Tokens.Motion.bar) { selecting = true }
                }
            }
            headerButton(Text("Done").fontWeight(.semibold), id: "overview.done") {
                if selecting {
                    withInkAnimation(Tokens.Motion.bar) {
                        selecting = false
                        selected = []
                    }
                } else {
                    dismiss()
                }
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(colors.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
    }

    /// A text button in the header with a 44 pt target (HIG, Buttons).
    private func headerButton(_ title: Text, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            title
                .foregroundStyle(colors.accent)
                .padding(.horizontal, Tokens.Spacing.s2)
                .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
    }

    // MARK: Selection bar (`e2-overview-select`, icon over label)

    private var selectionBar: some View {
        let none = selected.isEmpty
        let allMarked = !none && chosen.allSatisfy { id in model.pages.first { $0.id == id }?.bookmarked == true }
        return HStack(spacing: 0) {
            // PAG-28 (`Pages: rotate`): the pages turn in place and the toast offers Undo.
            barButton("Rotate left", symbol: "rotate.left", id: "overview.rotateLeft") {
                model.rotatePages(chosen, quarters: -1)
            }
            barButton("Rotate right", symbol: "rotate.right", id: "overview.rotateRight") {
                model.rotatePages(chosen, quarters: 1)
            }
            barButton("Duplicate", symbol: "plus.square.on.square", id: "overview.duplicate") {
                model.duplicatePages(chosen)
                selected = []
            }
            barButton("Paper", symbol: "doc.richtext", id: "overview.paper") { paperSheet = .change(chosen) }
            barButton(allMarked ? "Remove bookmark" : "Bookmark", symbol: allMarked ? "bookmark.slash" : "bookmark",
                      id: "overview.bookmark") {
                model.setBookmarks(chosen, on: !allMarked)
            }
            if model.hasCanvas {
                barButton("Export", symbol: "square.and.arrow.up", id: "overview.export") {
                    let layers = model.layers.filter { !$0.isDeleted && $0.visible }.map(\.id)
                    if let url = model.exportPDF(pageIDs: chosen, layerIDs: layers, tape: true) {
                        exported = SharedPDF(url: url)
                    }
                }
            }
            moveToMenu
            barButton("Delete", symbol: "trash", id: "overview.delete", destructive: true) {
                model.deletePages(chosen)
                withInkAnimation(Tokens.Motion.bar) {
                    selected = []
                    selecting = false
                }
            }
        }
        .disabled(none)
        .padding(.horizontal, Tokens.Spacing.s2)
        .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.12), radius: 12, y: 4))
        .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview.bar")
    }

    /// Move to (`e2-overview-select`): the other notebooks, then New notebook….
    private var moveToMenu: some View {
        InkMenuButton {
            ForEach(model.otherNotebooks()) { notebook in
                InkMenuItemButton {
                    finishMove { model.movePages(chosen, to: notebook) }
                } label: {
                    Label(notebook.title, systemImage: "book.closed")
                }
            }
            Divider()
            InkMenuItemButton {
                newNotebookName = ""
                askingNewNotebook = true
            } label: {
                Label("New notebook…", systemImage: "plus")
            }
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "doc.on.clipboard").font(.body)  // neutral in either direction (Ali, A7)
                Text("Move to").font(.caption2.weight(.medium)).lineLimit(1)
            }
            .foregroundStyle(selected.isEmpty ? colors.onSurfaceDisabled : colors.onSurface)
            .frame(minWidth: 64, minHeight: 52)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("overview.moveTo")
        .inkAlert(
            Text("New notebook"),
            isPresented: $askingNewNotebook,
            message: Text("The chosen pages move to a new notebook."),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel),
                InkAlertAction(Text("Move")) {
                    let name = newNotebookName
                    finishMove { model.movePages(chosen, toNewNotebook: name) }
                },
            ],
            field: AnyView(InkTextField(Text("Name"), text: $newNotebookName).accessibilityIdentifier("overview.newNotebookName"))
        )
    }

    private func finishMove(_ move: () -> Void) {
        move()
        withInkAnimation(Tokens.Motion.bar) {
            selected = []
            selecting = false
        }
    }

    private func barButton(_ title: LocalizedStringKey, symbol: String, id: String, destructive: Bool = false,
                           action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.body)
                Text(title).font(.caption2.weight(.medium)).lineLimit(1)
            }
            // Off until a page is chosen: in its own color, never faded (#237).
            .foregroundStyle(selected.isEmpty ? colors.onSurfaceDisabled : destructive ? colors.danger : colors.onSurface)
            .frame(minWidth: 64, minHeight: 52)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
    }

    private func toggle(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }
}

/// A page in the overview: its thumbnail, ringed when current, the bookmark ribbon and its number;
/// a tick when selecting.
private struct OverviewTile: View {
    let model: NotebookEditorModel
    let page: InkPageInfo
    let number: Int
    let selecting: Bool
    let isSelected: Bool
    let onChangePaper: (String) -> Void
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    private var isCurrent: Bool { model.currentPage?.id == page.id }

    var body: some View {
        InkTapArea(action: action) {
            VStack(spacing: Tokens.Spacing.s1) {
                PageThumbnail(model: model, page: page)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(isCurrent || isSelected ? colors.accent : colors.outline,
                                          lineWidth: isCurrent || isSelected ? 2.5 : 1)
                    )
                    .overlay(alignment: .topTrailing) {
                        if page.bookmarked {
                            Image(systemName: "bookmark.fill")
                                .font(.footnote)
                                .foregroundStyle(Tokens.Ink.inkRed)
                                .padding(.trailing, Tokens.Spacing.s2)
                                .offset(y: -2)
                                .accessibilityHidden(true)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if selecting {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(isSelected ? colors.accent : colors.onSurfaceMuted)
                                .background(Circle().fill(colors.surface).padding(2))
                                .padding(Tokens.Spacing.s2)
                                .transition(.scale.combined(with: .opacity))
                                .accessibilityHidden(true)
                        }
                    }
                Text(verbatim: "\(number)")
                    .font(.caption.weight(isCurrent ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isCurrent ? colors.accent : colors.onSurfaceMuted)
            }
        }
        .accessibilityLabel(Text("Page \(number)"))
        .accessibilityValue(page.bookmarked ? Text("Bookmarked") : Text(verbatim: ""))
        .accessibilityAddTraits(selecting ? (isSelected ? [.isSelected, .isToggle] : .isToggle) : (isCurrent ? .isSelected : []))
        .accessibilityIdentifier("overview.page.\(number)")
        // Hold a page for its page menu: a sheet on an iPhone (`e2-phone-page-menu`).
        .modifier(PageMenuPresentation(model: model, page: page, number: number, onChangePaper: onChangePaper, isOn: !selecting))
    }
}
