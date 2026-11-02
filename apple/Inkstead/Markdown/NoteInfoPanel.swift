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

    @State private var backlinks: [Mention] = []
    @State private var unlinked: [Mention] = []
    @State private var modified: Date?
    @State private var reload = 0

    var body: some View {
        NavigationStack {
            Group {
                if tab == .graph {
                    NoteGraphPanel(path: model.path, onOpen: onOpenGraphNode, onExpand: onExpandGraph)
                } else {
                    List {
                        propertiesSection
                        tagsSection
                        mentionsSection
                        unlinkedSection
                        detailsSection
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .background(colors.surface)
            .navigationTitle(tab == .graph ? Text("Graph") : Text("Note info"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker(selection: $tab) {
                        Text("Info").tag(Tab.info)
                        Text("Graph").tag(Tab.graph)
                    } label: {
                        Text("Show")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 160)
                    .accessibilityIdentifier("info.tab")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onClose)
                        .accessibilityIdentifier("info.done")
                }
            }
        }
        .task(id: "\(model.path)|\(store.revision)|\(reload)") { await load() }
        .accessibilityIdentifier("markdown.infoPanel")
    }

    private func load() async {
        guard let backend = store.backend else { return }
        model.saveNow()
        let path = model.path
        let result = await Task.detached(priority: .userInitiated) {
            (
                (try? backend.backlinks(path)) ?? [],
                (try? backend.unlinkedMentions(path)) ?? [],
                (try? backend.item(path))?.modified
            )
        }.value
        backlinks = result.0
        unlinked = result.1
        modified = result.2
    }

    // MARK: Sections

    @ViewBuilder
    private var propertiesSection: some View {
        Section {
            if model.properties.isEmpty {
                Text("No properties")
                    .foregroundStyle(colors.onSurfaceMuted)
            } else {
                ForEach(model.properties) { property in
                    LabeledContent {
                        Text(verbatim: property.displayValue)
                            .foregroundStyle(colors.onSurface)
                            .multilineTextAlignment(.trailing)
                    } label: {
                        Text(verbatim: property.key)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    .font(.subheadline)
                }
            }
            Button {
                model.setMode(.source)
                model.reveal(NSRange(location: 0, length: 0))
                onClose()
            } label: {
                Label("Edit as YAML", systemImage: "chevron.left.forwardslash.chevron.right")
            }
            .accessibilityIdentifier("info.editYAML")
        } header: {
            Text("Properties")
        }
        .listRowBackground(colors.surfaceRaised)
    }

    @ViewBuilder
    private var tagsSection: some View {
        let tags = Self.tags(in: model)
        if !tags.isEmpty {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        ForEach(tags, id: \.self) { tag in
                            Text(verbatim: "#" + tag)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(colors.onAccentContainer)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: Tokens.Radius.s).fill(colors.accentContainer))
                        }
                    }
                }
            } header: {
                Text("Tags")
            }
            .listRowBackground(colors.surfaceRaised)
        }
    }

    @ViewBuilder
    private var mentionsSection: some View {
        Section {
            if backlinks.isEmpty {
                Text("No notes link here yet")
                    .foregroundStyle(colors.onSurfaceMuted)
            } else {
                ForEach(backlinks) { mention in
                    Button {
                        onClose()
                        onOpenNote(mention.sourcePath, mention.line, nil)
                    } label: {
                        MentionRow(mention: mention)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("info.backlink")
                }
            }
        } header: {
            Text("Linked mentions (\(backlinks.count))")
        }
        .listRowBackground(colors.surfaceRaised)
    }

    @ViewBuilder
    private var unlinkedSection: some View {
        if !unlinked.isEmpty {
            Section {
                ForEach(unlinked) { mention in
                    HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
                        Button {
                            onClose()
                            onOpenNote(mention.sourcePath, mention.line, nil)
                        } label: {
                            MentionRow(mention: mention)
                        }
                        .buttonStyle(.plain)
                        Button("Link") {
                            if model.link(mention) {
                                store.changed()
                                reload += 1
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .accessibilityIdentifier("info.linkMention")
                    }
                }
            } header: {
                Text("Unlinked mentions (\(unlinked.count))")
            } footer: {
                Text("Notes that use this note's title without linking to it.")
            }
            .listRowBackground(colors.surfaceRaised)
        }
    }

    @ViewBuilder
    private var detailsSection: some View {
        Section {
            if let modified {
                LabeledContent {
                    Text(modified, format: .dateTime.day().month().year().hour().minute())
                } label: {
                    Text("Modified")
                }
            }
            LabeledContent {
                Text(Self.linkCount(in: model), format: .number)
            } label: {
                Text("Links out")
            }
            LabeledContent {
                Text(Self.wordCount(model.text), format: .number)
            } label: {
                Text("Words")
            }
            LabeledContent {
                Text(verbatim: model.path)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .environment(\.layoutDirection, .leftToRight)
            } label: {
                Text("Path")
            }
        } header: {
            Text("Details")
        }
        .font(.subheadline)
        .foregroundStyle(colors.onSurface)
        .listRowBackground(colors.surfaceRaised)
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

/// A note that mentions this one: its title and the line.
private struct MentionRow: View {
    let mention: Mention

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: mention.sourceTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(wrappingAtLargeSizes: 1)
            Text(verbatim: mention.context.trimmingCharacters(in: .whitespaces))
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                            Button {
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
                            .buttonStyle(.plain)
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
