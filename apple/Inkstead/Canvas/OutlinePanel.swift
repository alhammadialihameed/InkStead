// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The notebook's outline (PAG-11): headings that point at a spot on a page,
/// nested, in their own order. Indents follow the layout direction, so in
/// Arabic they come from the right.
struct CanvasOutlinePanel: View {
    @Bindable var model: NotebookEditorModel

    @State private var collapsed: Set<String> = []
    @State private var editing: InkOutlineItem?
    @State private var adding = false
    @State private var title = ""
    @State private var didApplyLevels = false

    @Environment(\.inkColors) private var colors

    struct Row: Identifiable {
        var item: InkOutlineItem
        var depth: Int
        var hasChildren: Bool
        var id: String { item.id }
    }

    /// The tree flattened in display order, without the children of collapsed items.
    private var rows: [Row] {
        let byParent = Dictionary(grouping: model.outline, by: \.parent)
        let known = Set(model.outline.map(\.id))
        var result: [Row] = []
        func walk(_ parent: String, depth: Int) {
            let children = (byParent[parent] ?? []).sorted { $0.order < $1.order }
            for child in children {
                let hasChildren = !(byParent[child.id] ?? []).isEmpty
                result.append(Row(item: child, depth: depth, hasChildren: hasChildren))
                if hasChildren, !collapsed.contains(child.id) { walk(child.id, depth: depth + 1) }
            }
        }
        walk("", depth: 0)
        // Items whose parent is gone show at the top level.
        for item in model.outline where !item.parent.isEmpty && !known.contains(item.parent) {
            result.append(Row(item: item, depth: 0, hasChildren: false))
        }
        return result
    }

    var body: some View {
        if !model.hasCanvas {
            ContentUnavailableView {
                Label { Text(canvas: "The outline needs a newer core") } icon: { InkIconView(icon: .outline, size: 28) }
            }
            .frame(maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                if model.outline.isEmpty && model.handwritingHeadings.isEmpty {
                    ContentUnavailableView {
                        Label { Text(canvas: "No headings yet") } icon: { InkIconView(icon: .outline, size: 28) }
                    } description: {
                        Text(canvas: "Write a line larger or underline it, or hold it and choose Make heading. Headings group your pages here.")
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    List {
                        if !model.outline.isEmpty {
                            Section {
                                ForEach(rows) { row in
                                    rowView(row)
                                }
                            } header: {
                                if !model.handwritingHeadings.isEmpty { sectionTitle(L10n.tr("Your outline")) }
                            }
                        }
                        if !model.handwritingHeadings.isEmpty {
                            Section {
                                foundHint
                                ForEach(model.handwritingHeadings) { heading in
                                    foundRow(heading)
                                }
                            } header: {
                                if !model.outline.isEmpty { sectionTitle(L10n.tr("In your handwriting")) }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
                HStack(spacing: Tokens.Spacing.s2) {
                    InkTapArea {
                        title = ""
                        adding = true
                    } label: {
                        Label { Text(canvas: "Add heading") } icon: { Image(systemName: "plus") }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                            .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
                            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
                    }
                    .accessibilityIdentifier("outline.add")
                    InkMenuButton {
                        InkMenuItemButton(CanvasL10n.tr("Sort by page"), systemImage: "arrow.up.arrow.down") { model.sortOutline() }
                        InkMenuItemButton(CanvasL10n.tr("Expand all"), systemImage: "chevron.down") { collapsed = [] }
                        InkMenuItemButton(CanvasL10n.tr("Collapse all"), systemImage: "chevron.forward") {
                            collapsed = Set(model.outline.map(\.parent).filter { !$0.isEmpty })
                        }
                    } label: {
                        InkIconView(icon: .more, size: 20)
                            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    }
                    .accessibilityLabel(CanvasL10n.tr("Outline options"))
                }
                .padding(Tokens.Spacing.s3)
            }
            .onAppear {
                applyLevels()
                model.refreshHandwritingHeadings()
            }
            .inkAlert(
                Text(canvas: "Add heading"),
                isPresented: $adding,
                message: Text(canvas: "It points at the top of what you see now."),
                actions: [
                    InkAlertAction(Text(canvas: "Cancel"), role: .cancel),
                    InkAlertAction(Text(canvas: "Add")) {
                        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !text.isEmpty { model.addOutlineItem(title: text) }
                    },
                ],
                field: AnyView(InkTextField(Text(canvas: "Title"), text: $title))
            )
            .inkAlert(
                Text(canvas: "Rename heading"),
                isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } }),
                actions: [
                    InkAlertAction(Text(canvas: "Cancel"), role: .cancel) { editing = nil },
                    // The heading is taken when the dialog is built: closing it clears `editing` first.
                    InkAlertAction(Text(canvas: "Rename")) { [item = editing] in
                        if var item, !title.trimmingCharacters(in: .whitespaces).isEmpty {
                            item.title = title
                            model.updateOutlineItem(item)
                        }
                        editing = nil
                    },
                ],
                field: AnyView(InkTextField(Text(canvas: "Title"), text: $title))
            )
        }
    }

    private func rowView(_ row: Row) -> some View {
        let item = row.item
        let pageNumber = (model.pages.firstIndex { $0.id == item.pageID }).map { $0 + 1 }
        return HStack(spacing: Tokens.Spacing.s2) {
            if row.hasChildren {
                InkIconButton(collapsed.contains(item.id) ? CanvasL10n.tr("Expand") : CanvasL10n.tr("Collapse"),
                              systemImage: collapsed.contains(item.id) ? "chevron.forward" : "chevron.down") {
                    if collapsed.contains(item.id) { collapsed.remove(item.id) } else { collapsed.insert(item.id) }
                }
                .font(.caption.weight(.semibold))
            } else {
                Spacer().frame(width: 20)
            }
            InkTapArea(inList: true) {
                model.open(item)
            } label: {
                HStack {
                    Text(verbatim: item.title)
                        .font(row.depth == 0 ? .body.weight(.semibold) : .body)
                        .foregroundStyle(item.pageDeleted ? colors.onSurfaceMuted : colors.onSurface)
                        .strikethrough(item.pageDeleted)
                        .lineLimit(2)
                    Spacer(minLength: Tokens.Spacing.s2)
                    if let pageNumber {
                        // "p. 47", as in the Pages tab (e2-panel-outline).
                        Text(verbatim: L10n.tr("p. \(pageNumber)"))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                .contentShape(Rectangle())
            }
        }
        // Leading padding: from the right in a right-to-left layout.
        .padding(.leading, CGFloat(row.depth) * Tokens.Spacing.s4)
        .listRowBackground(Color.clear)
        .contextMenu {
            InkMenuItemButton(CanvasL10n.tr("Rename"), systemImage: "pencil") {
                title = item.title
                editing = item
            }
            if let previous = previousSibling(of: item) {
                InkMenuItemButton(CanvasL10n.tr("Indent"), systemImage: "increase.indent") {
                    var next = item
                    next.parent = previous.id
                    model.updateOutlineItem(next)
                }
            }
            if !item.parent.isEmpty {
                InkMenuItemButton(CanvasL10n.tr("Outdent"), systemImage: "decrease.indent") {
                    var next = item
                    next.parent = model.outline.first { $0.id == item.parent }?.parent ?? ""
                    model.updateOutlineItem(next)
                }
            }
            Divider()
            InkMenuItemButton(CanvasL10n.tr("Delete heading"), systemImage: "trash", role: .destructive) { model.deleteOutlineItem(item.id) }
        }
        .accessibilityIdentifier("outline.row")
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityAddTraits(.isHeader)
    }

    /// "Headings found in your handwriting. Tap one to jump there." on the
    /// accent container (flow 2, Pages A4).
    private var foundHint: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: "pencil")
                .font(.footnote.weight(.semibold))
                .accessibilityHidden(true)
            Text(verbatim: L10n.tr("Headings found in your handwriting. Tap one to jump there."))
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(colors.onAccentContainer)
        .padding(.horizontal, 10)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.accentContainer))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityIdentifier("outline.found.hint")
    }

    /// A heading found in the handwriting: its text in Caveat as on the
    /// board, indented by level, with its page number. The open page's top
    /// heading is raised in the accent.
    private func foundRow(_ heading: HandwritingHeadingInfo) -> some View {
        let current = heading.level == 0 && model.currentPage?.id == heading.pageID
        return InkTapArea(inList: true) {
            model.open(heading)
        } label: {
            HStack(spacing: Tokens.Spacing.s2) {
                Text(verbatim: heading.title)
                    .font(.custom("Caveat-Medium", size: heading.level == 0 ? 22 : 20, relativeTo: .body))
                    .foregroundStyle(current ? colors.accent : colors.onSurface)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: L10n.tr("p. \(heading.pageIndex + 1)"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .padding(.leading, 12 + CGFloat(heading.level) * 20)
            .padding(.trailing, 12)
            .frame(minHeight: 40)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(current ? colors.surfaceRaised : Color.clear))
            .contentShape(Rectangle())
        }
        .listRowInsets(EdgeInsets(top: 1, leading: Tokens.Spacing.s3, bottom: 1, trailing: Tokens.Spacing.s3))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel(Text(verbatim: L10n.tr("\(heading.title), page \(heading.pageIndex + 1)")))
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("outline.found")
    }

    private func previousSibling(of item: InkOutlineItem) -> InkOutlineItem? {
        model.outline
            .filter { $0.parent == item.parent && $0.order < item.order }
            .max { $0.order < $1.order }
    }

    /// Opens the levels the setting asks for, the first time.
    private func applyLevels() {
        guard !didApplyLevels else { return }
        didApplyLevels = true
        let levels = CanvasSettings.shared.outlineLevels
        var depth: [String: Int] = [:]
        func level(_ item: InkOutlineItem) -> Int {
            if let known = depth[item.id] { return known }
            var value = 0
            var parent = item.parent
            var guardCount = 0
            while !parent.isEmpty, guardCount < 32, let up = model.outline.first(where: { $0.id == parent }) {
                value += 1
                parent = up.parent
                guardCount += 1
            }
            depth[item.id] = value
            return value
        }
        collapsed = Set(model.outline.filter { level($0) + 1 >= levels }.map(\.id))
    }
}
