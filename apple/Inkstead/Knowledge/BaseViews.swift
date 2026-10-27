// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import UniformTypeIdentifiers

// Database views (MD-19): a `.base` file or a `base` block shown as a
// table, a board (kanban), a list or cards. The core runs the query; a
// change here writes a note property through the core, which keeps the rest
// of the front matter as it was.

@MainActor
@Observable
final class BaseModel {
    let library: LibraryBackend
    let source: String
    var viewName = ""
    private(set) var result = BaseQueryResult.empty
    private(set) var isLoading = false
    var errorMessage: String?
    static let pageSize = 200

    init(library: LibraryBackend, source: String) {
        self.library = library
        self.source = source
    }

    var currentView: BaseViewInfo? {
        result.views.first { $0.name == viewName } ?? result.views.first
    }

    func load() async {
        guard let knowledge = library.knowledge else { return }
        isLoading = true
        let source = source, view = viewName, limit = Self.pageSize
        do {
            result = try await Task.detached { try knowledge.baseQuery(source: source, view: view, offset: 0, limit: limit) }.value
            if viewName.isEmpty, let first = result.views.first { viewName = first.name }
        } catch {
            errorMessage = error.userMessage
        }
        isLoading = false
    }

    /// Only plain note properties can be written; `file.*` and `formula.*` are computed.
    func isEditable(_ column: String) -> Bool {
        !result.readOnly && !column.hasPrefix("file.") && !column.hasPrefix("formula.") && !column.hasPrefix("this.")
    }

    func setValue(_ path: String, key: String, value: String) {
        do {
            try library.knowledge?.setNoteProperty(path, key: key, value: value)
            Task { await load() }
        } catch {
            errorMessage = error.userMessage
        }
    }

    /// Moves a card to another column of the board.
    func move(_ path: String, toGroup group: String) {
        guard let key = currentView?.groupBy else { return }
        setValue(path, key: key, value: group)
    }

    func newNote(in group: String, title: String) -> LibraryEntry? {
        do {
            let entry = try library.knowledge?.createNoteInGroup(source: source, view: currentView?.name ?? "", group: group, title: title)
            Task { await load() }
            return entry
        } catch {
            errorMessage = error.userMessage
            return nil
        }
    }
}

/// The full screen database view, for a `.base` file or a block opened large.
struct BaseScreen: View {
    let library: LibraryBackend
    let source: String
    let onOpenNote: (String) -> Void

    @Environment(\.inkColors) private var colors
    @State private var model: BaseModel?

    var body: some View {
        Group {
            if let model {
                BaseContent(model: model, compact: false, onOpenNote: onOpenNote)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(Text(verbatim: LibraryPath.stem(source.components(separatedBy: "#").first ?? source)))
        .navigationBarTitleDisplayMode(.inline)
        .background(colors.surface)
        .task {
            if model == nil { model = BaseModel(library: library, source: source) }
            await model?.load()
        }
    }
}

/// A `base` block inside a note, in live view (MD-19 step 1).
struct BaseEmbedView: View {
    let library: LibraryBackend
    let source: String
    let revision: Int
    let onOpenNote: (String) -> Void
    let onOpenFull: () -> Void
    let onEditSource: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var model: BaseModel?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "tablecells").foregroundStyle(colors.accent)
                Text(k: "Database view").font(.subheadline.weight(.semibold))
                Spacer()
                Button(action: onEditSource) { Image(systemName: "chevron.left.forwardslash.chevron.right") }
                    .accessibilityLabel(Text(k: "Edit source"))
                Button(action: onOpenFull) { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    .accessibilityLabel(Text(k: "Open full screen"))
            }
            .font(.subheadline)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(height: 36)
            Divider()
            if let model {
                BaseContent(model: model, compact: true, onOpenNote: onOpenNote)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m).strokeBorder(colors.outline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m))
        .task(id: revision) {
            if model == nil { model = BaseModel(library: library, source: source) }
            await model?.load()
        }
    }
}

/// The view switcher and the chosen layout.
private struct BaseContent: View {
    @Bindable var model: BaseModel
    let compact: Bool
    let onOpenNote: (String) -> Void

    @Environment(\.inkColors) private var colors
    @State private var editing: (path: String, key: String, value: String)?
    @State private var editText = ""
    @State private var newCardGroup: String?
    @State private var newCardTitle = ""

    var body: some View {
        VStack(spacing: 0) {
            if model.result.views.count > 1 {
                Picker(selection: Binding(get: { model.currentView?.name ?? "" }, set: { model.viewName = $0; Task { await model.load() } })) {
                    ForEach(model.result.views) { view in
                        Label { Text(verbatim: view.name) } icon: { Image(systemName: Self.icon(view.kind)) }.tag(view.name)
                    }
                } label: { Text(k: "View") }
                .pickerStyle(.segmented)
                .padding(Tokens.Spacing.s2)
            }
            if let notice = model.result.unsupported {
                ContentUnavailableView {
                    Label { Text(k: "This view can't be shown") } icon: { Image(systemName: "exclamationmark.triangle") }
                } description: {
                    Text(verbatim: notice)
                }
            } else if model.result.rows.isEmpty, !model.isLoading {
                ContentUnavailableView {
                    Label { Text(k: "No notes match") } icon: { Image(systemName: "tablecells") }
                }
            } else {
                switch model.currentView?.kind ?? "table" {
                case "kanban": board
                case "list": list
                case "cards": cards
                default: table
                }
            }
        }
        .alert(Text(verbatim: editing?.key ?? ""), isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField(text: $editText) { Text(k: "Value") }
            Button(role: .cancel) {} label: { Text(k: "Cancel") }
            Button {
                if let editing { model.setValue(editing.path, key: editing.key, value: editText) }
            } label: { Text(k: "Save") }
        }
        .alert(Text(k: "New note"), isPresented: Binding(get: { newCardGroup != nil }, set: { if !$0 { newCardGroup = nil } })) {
            TextField(text: $newCardTitle) { Text(k: "Title") }
            Button(role: .cancel) { newCardTitle = "" } label: { Text(k: "Cancel") }
            Button {
                if let group = newCardGroup { _ = model.newNote(in: group, title: newCardTitle) }
                newCardTitle = ""
            } label: { Text(k: "Create") }
        }
        .alert(Text(k: "Something went wrong"),
               isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button(role: .cancel) {} label: { Text(k: "OK") }
        } message: {
            Text(verbatim: model.errorMessage ?? "")
        }
    }

    static func icon(_ kind: String) -> String {
        switch kind {
        case "kanban": "rectangle.split.3x1"
        case "list": "list.bullet"
        case "cards": "square.grid.2x2"
        default: "tablecells"
        }
    }

    private func title(_ row: BaseRowInfo) -> String {
        row.cells.first.flatMap { $0.isEmpty ? nil : $0 } ?? LibraryPath.stem(row.path)
    }

    private func edit(_ row: BaseRowInfo, column index: Int) {
        let key = model.result.columns[index]
        guard model.isEditable(key) else { onOpenNote(row.path); return }
        editText = index < row.cells.count ? row.cells[index] : ""
        editing = (row.path, key, editText)
    }

    // MARK: Table

    private var columnWidth: CGFloat { compact ? 140 : 180 }

    private var table: some View {
        GeometryReader { geometry in
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(model.result.rows) { row in
                        HStack(spacing: 0) {
                            ForEach(Array(model.result.columns.indices), id: \.self) { index in
                                let value = index < row.cells.count ? row.cells[index] : ""
                                Button {
                                    if index == 0 { onOpenNote(row.path) } else { edit(row, column: index) }
                                } label: {
                                    Text(verbatim: value)
                                        .font(index == 0 ? .reading(.body, weight: .semibold) : .body)
                                        .foregroundStyle(index == 0 ? colors.accent : colors.onSurface)
                                        .lineLimit(2)
                                        .frame(width: columnWidth, alignment: .leading)
                                        .padding(.horizontal, Tokens.Spacing.s2)
                                        .frame(minHeight: Tokens.Size.hitTarget)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Divider()
                    }
                } header: {
                    HStack(spacing: 0) {
                        ForEach(Array(model.result.titles.enumerated()), id: \.offset) { _, title in
                            Text(verbatim: title)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(colors.onSurfaceMuted)
                                .frame(width: columnWidth, alignment: .leading)
                                .padding(.horizontal, Tokens.Spacing.s2)
                                .frame(height: 32)
                        }
                    }
                    .background(colors.surfaceRaised)
                }
            }
            // A short table starts at the top left, not in the middle.
            .frame(minWidth: geometry.size.width, minHeight: geometry.size.height, alignment: .topLeading)
        }
        }
    }

    // MARK: Board

    private var board: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                ForEach(model.result.groups, id: \.self) { group in
                    let rows = model.result.rows.filter { $0.group == group }
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        HStack {
                            Text(verbatim: group.isEmpty ? KL.tr("No value") : group).font(.subheadline.weight(.semibold))
                            Text(rows.count, format: .number).font(.caption).foregroundStyle(colors.onSurfaceMuted)
                            Spacer()
                            if !model.result.readOnly {
                                Button { newCardGroup = group } label: { Image(systemName: "plus") }
                                    .accessibilityLabel(Text(k: "New note"))
                            }
                        }
                        ScrollView {
                            VStack(spacing: Tokens.Spacing.s2) {
                                ForEach(rows) { row in
                                    card(row)
                                        .draggable(row.path)
                                }
                            }
                        }
                    }
                    .padding(Tokens.Spacing.s2)
                    .frame(width: compact ? 220 : 260)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surfaceSunken))
                    .dropDestination(for: String.self) { paths, _ in
                        guard !model.result.readOnly else { return false }
                        for path in paths { model.move(path, toGroup: group) }
                        return !paths.isEmpty
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(verbatim: group))
                }
            }
            .padding(Tokens.Spacing.s3)
        }
    }

    private func card(_ row: BaseRowInfo) -> some View {
        Button { onOpenNote(row.path) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title(row)).font(.reading(.body, weight: .semibold)).foregroundStyle(colors.onSurface)
                ForEach(Array(row.cells.dropFirst().prefix(3).enumerated()), id: \.offset) { _, cell in
                    if !cell.isEmpty { Text(verbatim: cell).font(.caption).foregroundStyle(colors.onSurfaceMuted).lineLimit(1) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Tokens.Spacing.s3)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.s).fill(colors.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s).strokeBorder(colors.outline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .contextMenu {
            if !model.result.readOnly {
                ForEach(model.result.groups.filter { $0 != row.group }, id: \.self) { group in
                    Button { model.move(row.path, toGroup: group) } label: {
                        Text(k: "Move to \(group.isEmpty ? KL.tr("No value") : group)")
                    }
                }
            }
        }
    }

    // MARK: List and cards

    private var list: some View {
        List(model.result.rows) { row in
            Button { onOpenNote(row.path) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title(row)).font(.reading(.body)).foregroundStyle(colors.onSurface)
                    let rest = row.cells.dropFirst().filter { !$0.isEmpty }.joined(separator: " · ")
                    if !rest.isEmpty { Text(verbatim: rest).font(.caption).foregroundStyle(colors.onSurfaceMuted).lineLimit(1) }
                }
            }
        }
        .listStyle(.plain)
    }

    private var cards: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 150 : 200), spacing: Tokens.Spacing.s3)], spacing: Tokens.Spacing.s3) {
                ForEach(model.result.rows) { row in
                    VStack(alignment: .leading, spacing: 0) {
                        if let cover = row.cover, let url = model.library.fileURL(for: cover),
                           let image = UIImage(contentsOfFile: url.path) {
                            Image(uiImage: image).resizable().scaledToFill().frame(height: 110).clipped()
                        }
                        card(row)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.s))
                }
            }
            .padding(Tokens.Spacing.s3)
        }
    }
}
