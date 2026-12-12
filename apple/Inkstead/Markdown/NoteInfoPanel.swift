// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The note's info panel (MD-08, MD-10): properties, tags, linked and
/// unlinked mentions, and details; and the local graph (MD-22, M9) on its
/// own tab. An inspector on iPad, a sheet on iPhone.
struct NoteInfoPanel: View {
    enum Tab: String { case info, graph }

    let model: MarkdownEditorModel
    @Binding var tab: Tab
    let onOpenNote: (String, Int?, String?) -> Void
    let onOpenGraphNode: (NoteGraphNode) -> Void
    let onExpandGraph: () -> Void
    let onClose: () -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 18

    static func stacksPanelHeader(lumen: Bool, size: DynamicTypeSize) -> Bool {
        lumen && size.isAccessibilitySize
    }

    @State private var backlinks: [Mention] = []
    @State private var unlinked: [Mention] = []
    @State private var modified: Date?
    @State private var created: Date?
    @State private var reload = 0
    @State private var addingProperty = false
    @State private var addingTag = false
    @State private var newKey = ""
    @State private var newValue = ""
    @State private var newTag = ""
    @State private var renamingTag: String?
    @State private var renameTagText = ""
    @State private var mergingTag: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            if tab == .graph {
                NoteGraphPanel(path: model.path, onOpen: onOpenGraphNode, onExpand: onExpandGraph)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                        propertiesSection
                        tagsSection
                        mentionsSection
                        unlinkedSection
                        detailsSection
                        pathBox
                    }
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .padding(.bottom, Tokens.Spacing.s4)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(colors.surface)
        .task(id: "\(model.path)|\(store.revision)|\(reload)") { await load() }
        .inkAlert(
            Text("Add property"),
            isPresented: $addingProperty,
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel) { newKey = ""; newValue = "" },
                InkAlertAction(Text("Add")) {
                    let key = newKey.trimmingCharacters(in: .whitespaces)
                    if !key.isEmpty, !key.contains(":"), !key.contains(" ") {
                        model.setProperty(key, yamlValue: NoteProperties.yaml(newValue.trimmingCharacters(in: .whitespaces)))
                    }
                    newKey = ""
                    newValue = ""
                },
            ],
            field: AnyView(VStack(spacing: Tokens.Spacing.s2) {
                InkTextField(Text("Name"), text: $newKey).textInputAutocapitalization(.never)
                InkTextField(Text("Value"), text: $newValue)
            })
        )
        .inkAlert(
            Text("Add tag"),
            isPresented: $addingTag,
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel) { newTag = "" },
                InkAlertAction(Text("Add")) {
                    model.addTag(newTag)
                    newTag = ""
                },
            ],
            field: AnyView(InkTextField(Text("Tag"), text: $newTag).textInputAutocapitalization(.never))
        )
        .inkAlert(
            Text("Rename tag"),
            isPresented: Binding(get: { renamingTag != nil }, set: { if !$0 { renamingTag = nil } }),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel) { renamingTag = nil },
                InkAlertAction(Text("Rename")) {
                    guard let oldTag = renamingTag else { return }
                    renamingTag = nil
                    model.saveNow()
                    if store.renameTag(oldTag, to: renameTagText) != nil {
                        model.reloadFromNote()
                        reload += 1
                    }
                },
            ],
            field: AnyView(
                InkTextField(Text("Tag"), text: $renameTagText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            )
        )
        .sheet(isPresented: Binding(get: { mergingTag != nil }, set: { if !$0 { mergingTag = nil } })) {
            if let sourceTag = mergingTag {
                MergeTagSheet(sourceTag: sourceTag) { destination in
                    mergingTag = nil
                    model.saveNow()
                    if store.mergeTags(from: sourceTag, into: destination) != nil {
                        model.reloadFromNote()
                        reload += 1
                    }
                }
                .environment(store)
                .inkThemed()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("markdown.infoPanel")
    }

    /// "Note info" and the close button, as flow 3 draws the panel; the
    /// local graph (M9) is the second tab beside it.
    private var sheetHeader: Bool { LumenMarkdown.isOn && sizeClass == .compact }

    private var sheetTitle: some View {
        Text("Note info").font(.headline).foregroundStyle(colors.onSurface).accessibilityAddTraits(.isHeader)
    }

    private var done: some View {
        InkTapArea(action: onClose) {
            Text("Done").font(.body.weight(.semibold)).foregroundStyle(colors.accent)
                .frame(minHeight: Tokens.Size.hitTarget)
        }
        .accessibilityIdentifier("info.done")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            if sheetHeader {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text("Done").font(.body.weight(.semibold)).hidden().accessibilityHidden(true)
                        Spacer(minLength: 0)
                        sheetTitle
                        Spacer(minLength: 0)
                        done
                    }
                    VStack { sheetTitle; done }.frame(maxWidth: .infinity)
                }
            } else {
                let stacked = Self.stacksPanelHeader(lumen: LumenMarkdown.isOn, size: typeSize)
                let layout = stacked ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 0))
                                     : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s2))
                layout {
                    (tab == .graph ? Text("Graph") : Text("Note info"))
                        // Lumen: the panel's head, bold 18 and tight (board `pn-head`).
                        .font(LumenMarkdown.isOn ? .system(size: titleSize, weight: .bold) : .headline)
                        .tracking(LumenMarkdown.isOn ? -0.3 : 0)
                        .foregroundStyle(colors.onSurface)
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: stacked ? .infinity : nil, alignment: .leading)
                    if !stacked { Spacer(minLength: 0) }
                    InkTapArea(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.body.weight(.medium))
                            .foregroundStyle(colors.onSurface)
                            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(Text("Close"))
                    .accessibilityIdentifier("info.done")
                }
            }
            HStack(spacing: 2) {
                tabButton(.info, Text("Info"))
                tabButton(.graph, Text("Graph"))
            }
            .padding(3)
            .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("info.tab")
        }
        .padding(.leading, Tokens.Spacing.s4)
        .padding(.trailing, sheetHeader ? Tokens.Spacing.s4 : Tokens.Spacing.s2)
        .padding(.top, Tokens.Spacing.s2)
        .padding(.bottom, Tokens.Spacing.s3)
    }

    private func tabButton(_ value: Tab, _ label: Text) -> some View {
        let selected = tab == value
        return InkTapArea {
            withInkAnimation(Tokens.Motion.select) { tab = value }
        } label: {
            label
                .font(.footnote.weight(.semibold))
                .foregroundStyle(selected ? colors.accent : colors.onSurface)
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(maxWidth: sheetHeader ? .infinity : nil, minHeight: sheetHeader ? Tokens.Size.hitTarget : 30)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(colors.surfaceRaised)
                            .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func load() async {
        guard let backend = store.backend else { return }
        model.saveNow()
        let path = model.path
        let result = await Task.detached(priority: .userInitiated) {
            (
                (try? backend.backlinks(path)) ?? [],
                (try? backend.unlinkedMentions(path)) ?? [],
                (try? backend.item(path))?.modified,
                (try? backend.item(path)).flatMap { $0.createdMs > 0 ? $0.created : nil }
            )
        }.value
        backlinks = result.0
        unlinked = result.1
        modified = result.2
        created = result.3
    }

    // MARK: Sections

    /// A small capital label over a group, with an optional action at its end.
    /// Lumen: a quiet section title in sentence case, semibold 13 (board `pn-sec`).
    @ViewBuilder
    private func label(_ title: Text) -> some View {
        if LumenMarkdown.isOn {
            title
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.top, Tokens.Spacing.s2)
                .accessibilityAddTraits(.isHeader)
        } else {
            title
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .kerning(0.6)
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// Rows on a raised card with 14 corners.
    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LumenMarkdown.isOn ? colors.surfaceSunken : colors.surfaceRaised))
            .overlay {
                // Lumen: flat grouped rows, no edge (board `list` in the panel).
                if !LumenMarkdown.isOn {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(NoteInfoTokens.divider(colors), lineWidth: 1)
                }
            }
    }

    /// The name in a 96 wide column, the value beside it; under each other
    /// at the accessibility sizes.
    private func row<Value: View>(_ name: Text, @ViewBuilder value: () -> Value) -> some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    name.font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                    value().font(.subheadline).foregroundStyle(colors.onSurface)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            } else {
                HStack(spacing: 10) {
                    name.font(.footnote).foregroundStyle(colors.onSurfaceMuted).frame(width: 96, alignment: .leading)
                    value().font(.subheadline).foregroundStyle(colors.onSurface).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var propertiesSection: some View {
        // "Edit as YAML" under the label at the accessibility sizes.
        let yamlBelow = typeSize.isAccessibilitySize
        let stack = yamlBelow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout())
        stack {
            label(Text("Properties"))
            if !yamlBelow { Spacer(minLength: Tokens.Spacing.s2) }
            InkTapArea {
                model.setMode(.source)
                model.reveal(NSRange(location: 0, length: 0))
                onClose()
            } label: {
                Text("Edit as YAML")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("info.editYAML")
        }
        .padding(.horizontal, 2)
        card {
            if model.properties.isEmpty {
                Text("No properties")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(minHeight: 40)
            } else {
                ForEach(model.properties) { property in
                    row(Text(verbatim: property.key)) {
                        if PropertyChip.isTags(property) {
                            Text(verbatim: property.listValues.map { $0.hasPrefix("#") ? $0 : "#" + $0 }.joined(separator: " "))
                                .foregroundStyle(colors.accent)
                        } else if property.key.lowercased() == "status" || property.key.lowercased() == "course" {
                            PropertyChip(property: property)
                        } else {
                            Text(verbatim: property.displayValue)
                        }
                    }
                }
            }
            addButton(Text("Add property"), id: "info.addProperty") { addingProperty = true }
        }
    }

    /// "+ Add property" and "+ Add tag" in the accent.
    private func addButton(_ title: Text, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Label { title } icon: { Image(systemName: "plus") }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.accent)
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
    }

    @ViewBuilder
    private var tagsSection: some View {
        let tags = Self.tags(in: model)
        label(Text("Tags"))
            .padding(.horizontal, 2)
            .padding(.top, Tokens.Spacing.s1)
        WordFlow(spacing: 6, lineSpacing: 6) {
            ForEach(tags, id: \.self) { tag in
                let cleanTag = TagActions.clean(tag)
                TagChip(tag: tag)
                    .contextMenu {
                        InkMenuItemButton {
                            renameTagText = cleanTag
                            renamingTag = cleanTag
                        } label: {
                            Label("Rename tag…", systemImage: "pencil")
                        }
                        if !TagActions.mergeTargets(for: cleanTag, from: store.tags).isEmpty {
                            InkMenuItemButton {
                                mergingTag = cleanTag
                            } label: {
                                Label("Merge tags…", systemImage: "arrow.triangle.merge")
                            }
                        }
                        Divider()
                        InkMenuItemButton(role: .destructive) {
                            model.saveNow()
                            if store.removeTag(cleanTag, fromNote: model.path) {
                                model.reloadFromNote()
                                reload += 1
                            }
                        } label: {
                            Label("Remove from this note", systemImage: "minus.circle")
                        }
                    }
            }
            addButton(Text("Add tag"), id: "info.addTag") { addingTag = true }
        }
    }

    @ViewBuilder
    private var mentionsSection: some View {
        label(Text("Linked mentions (\(backlinks.count))"))
            .padding(.horizontal, 2)
            .padding(.top, Tokens.Spacing.s1)
        if backlinks.isEmpty {
            card {
                Text("No notes link here yet")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(minHeight: 40)
            }
        } else {
            ForEach(backlinks) { mention in
                InkTapArea {
                    onClose()
                    onOpenNote(mention.sourcePath, mention.line, nil)
                } label: {
                    MentionRow(mention: mention)
                }
                .accessibilityIdentifier("info.backlink")
            }
        }
    }

    @ViewBuilder
    private var unlinkedSection: some View {
        if !unlinked.isEmpty {
            label(Text("Unlinked mentions (\(unlinked.count))"))
                .padding(.horizontal, 2)
                .padding(.top, Tokens.Spacing.s1)
            ForEach(unlinked) { mention in
                HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
                    InkTapArea {
                        onClose()
                        onOpenNote(mention.sourcePath, mention.line, nil)
                    } label: {
                        MentionRow(mention: mention)
                    }
                    InkButton("Link", variant: .secondary) {
                        if model.link(mention) {
                            store.changed()
                            reload += 1
                        }
                    }
                    .controlSize(.small)
                    .accessibilityIdentifier("info.linkMention")
                }
            }
            Text("Notes that use this note's title without linking to it.")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.horizontal, 2)
        }
    }

    @ViewBuilder
    private var detailsSection: some View {
        label(Text("Details"))
            .padding(.horizontal, 2)
            .padding(.top, Tokens.Spacing.s1)
        card {
            // Words, Created and Modified (flow 3, M7): links are counted under Linked mentions.
            row(Text("Words")) { Text(Self.wordCount(model.text), format: .number) }
            if let created {
                row(Text("Created")) { Text(created, format: .dateTime.day().month().year().hour().minute()) }
            }
            if let modified {
                row(Text("Modified")) { Text(modified, format: .dateTime.day().month().year().hour().minute()) }
            }
        }
    }

    /// The file's place in the library, in the code face on the sunken surface.
    private var pathBox: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: "folder")
                .font(.caption)
            Text(verbatim: model.path)
                .font(.system(.caption, design: .monospaced))
                .lineLimit(2)
                .truncationMode(.middle)
                .environment(\.layoutDirection, .leftToRight)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(colors.onSurfaceMuted)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(NoteInfoTokens.field(colors), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Path"))
        .accessibilityValue(Text(verbatim: model.path))
    }

    // MARK: Counts

    /// Tags from the text and from the `tags` property, without `#`, unique.
    static func tags(in model: MarkdownEditorModel) -> [String] {
        let ns = model.text as NSString
        var seen = Set<String>()
        var result: [String] = []
        func add(_ raw: String) {
            let tag = raw.hasPrefix("#") ? String(raw.dropFirst()) : raw
            guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted else { return }
            result.append(tag)
        }
        for property in model.properties where property.key == "tags" || property.key == "tag" {
            property.listValues.forEach(add)
        }
        for span in model.spans where span.kind == .tag {
            let range = NSIntersectionRange(span.range, NSRange(location: 0, length: ns.length))
            if range.length > 0 { add(ns.substring(with: range)) }
        }
        return result
    }

    /// Open and done tasks in the text, nil when there are none.
    static func taskCount(in text: String) -> (done: Int, total: Int)? {
        var done = 0, total = 0
        text.enumerateLines { line, _ in
            guard let task = TaskLine(line) else { return }
            total += 1
            if task.done { done += 1 }
        }
        return total == 0 ? nil : (done, total)
    }

    static func linkCount(in model: MarkdownEditorModel) -> Int {
        model.spans.filter { $0.kind == .wikilink || $0.kind == .link || $0.kind == .embed }.count
    }

    static func wordCount(_ text: String) -> Int {
        var count = 0
        let body = MarkdownPreview.body(text)
        body.enumerateSubstrings(in: body.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in
            count += 1
        }
        return count
    }
}

/// A note that mentions this one, on a card: its title and folder, then
/// the line in the reading face.
private struct MentionRow: View {
    let mention: Mention

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "doc.text")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                Text(verbatim: mention.sourceTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(wrappingAtLargeSizes: 1)
                Spacer(minLength: 0)
                Text(verbatim: LibraryPath.lastComponent(LibraryPath.parent(mention.sourcePath)))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(1)
            }
            Text(verbatim: mention.context.trimmingCharacters(in: .whitespaces))
                .font(.reading(.subheadline))
                .foregroundStyle(colors.onSurface)
                .lineLimit(3)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Lumen: a soft tile with 14 corners and no edge (board `mention`).
        .background(RoundedRectangle(cornerRadius: LumenMarkdown.isOn ? 14 : 12, style: .continuous)
            .fill(LumenMarkdown.isOn ? colors.surfaceSunken : BacklinksTokens.card(colors)))
        .overlay {
            if !LumenMarkdown.isOn {
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(BacklinksTokens.cardEdge(colors), lineWidth: 1)
            }
        }
        .contentShape(Rectangle())
    }
}

/// The note's headings; tapping one scrolls the editor to it.
struct OutlinePanel: View {
    let model: MarkdownEditorModel
    let onSelect: (NSRange) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        let headings = model.outline
        Group {
            if headings.isEmpty {
                ContentUnavailableView {
                    Label("No headings", systemImage: "list.bullet.indent")
                } description: {
                    Text("Headings you write with # show up here.")
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(headings.enumerated()), id: \.offset) { _, heading in
                            InkTapArea {
                                onSelect(heading.range)
                            } label: {
                                Text(verbatim: heading.title.isEmpty ? "#" : heading.title)
                                    .font(heading.level <= 1 ? .subheadline.weight(.semibold) : .subheadline)
                                    .foregroundStyle(heading.level <= 2 ? colors.onSurface : colors.onSurfaceMuted)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.leading, CGFloat(max(0, heading.level - 1)) * Tokens.Spacing.s3)
                                    .padding(.horizontal, Tokens.Spacing.s3)
                                    .frame(minHeight: 36)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("outline.heading")
                        }
                    }
                    .padding(.vertical, Tokens.Spacing.s2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(colors.surface)
        .accessibilityLabel(Text("Outline"))
    }
}
