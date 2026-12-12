// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import UniformTypeIdentifiers

// Database views (MD-19, flow 3 Views A1 to A4): a `.base` file or a `base`
// block shown as a table, a board (kanban), a list or cards. The core runs
// the query; a change in a cell or a moved card writes the note property
// through the core, which keeps the rest of the front matter as it was.
// Sort, filters, grouping, columns and views are kept in the `.base` file
// itself (BaseFile.swift), so a base block inside a note only shows them.

@MainActor
@Observable
final class BaseModel {
    let library: LibraryBackend
    let source: String
    var viewName = ""
    var openedFromList = false
    private var loadGeneration = 0
    private(set) var result = BaseQueryResult.empty
    private(set) var isLoading = false
    var errorMessage: String?
    /// The `.base` file's text; nil for a block in a note.
    private(set) var file: BaseFile?
    /// Each row's tasks, read from its note.
    private(set) var tasks: [String: TaskProgress] = [:]
    /// The front matter keys of the notes in the view, for the columns menu.
    private(set) var properties: [String] = []
    var search = ""
    static let pageSize = 200
    /// Each column's kind and values, worked out once per query.
    @ObservationIgnored private var kinds: [String: BaseColumnKind] = [:]
    /// Whether a column is a rating (LumenRating), worked out once per query.
    @ObservationIgnored private var ratingColumns: [String: Bool] = [:]
    @ObservationIgnored private var valueLists: [String: [String]] = [:]

    init(library: LibraryBackend, source: String) {
        self.library = library
        self.source = source
    }

    var currentView: BaseViewInfo? {
        result.views.first { $0.name == viewName } ?? result.views.first
    }

    var isFileSource: Bool { source.lowercased().hasSuffix(".base") }

    /// The current view's place in the `.base` file.
    var viewIndex: Int? {
        guard let file, let view = currentView else { return nil }
        return file.viewIndex(named: view.name)
    }

    /// Sort, filters, columns and views can be changed (and stored in the file).
    var canEditView: Bool { file != nil && !result.readOnly && result.unsupported == nil && viewIndex != nil }

    func load() async {
        guard let knowledge = library.knowledge else { return }
        loadGeneration += 1
        let request = loadGeneration
        func current() -> Bool { !openedFromList || (!Task.isCancelled && request == loadGeneration) }
        isLoading = true
        defer { if request == loadGeneration { isLoading = false } }
        let source = source, view = viewName, limit = Self.pageSize
        do {
            let queried = try await Task.detached { try knowledge.baseQuery(source: source, view: view, offset: 0, limit: limit) }.value
            guard current(), !openedFromList || viewName == view else { return }
            result = queried
            kinds = [:]
            ratingColumns = [:]
            valueLists = [:]
            if viewName.isEmpty || !result.views.contains(where: { $0.name == viewName }), let first = result.views.first {
                viewName = first.name
            }
        } catch {
            guard current() else { return }
            if openedFromList { result = .empty; file = nil }
            errorMessage = error.userMessage
        }
        if isFileSource, openedFromList {
            let backend = UncheckedSendable(library)
            do {
                let text = try await Task.detached { try backend.value.openNote(source).text() }.value
                guard current() else { return }
                file = BaseFile(text: text)
            } catch { if current() { errorMessage = error.userMessage } }
        } else if isFileSource, let note = try? library.openNote(source) {
            file = BaseFile(text: note.text())
        }
        let library = UncheckedSendable(library), paths = result.rows.map(\.path)
        let read = await Task.detached(priority: .utility) { () -> ([String: TaskProgress], [String]) in
            var tasks: [String: TaskProgress] = [:]
            var keys: [String] = []
            for path in paths {
                guard let text = try? library.value.openNote(path).text() else { continue }
                tasks[path] = TaskProgress.count(in: text)
                for property in library.value.noteProperties(text) where !keys.contains(property.key) {
                    keys.append(property.key)
                }
            }
            return (tasks, keys)
        }.value
        guard current() else { return }
        kinds = [:]
        ratingColumns = [:]
        valueLists = [:]
        tasks = read.0
        properties = read.1
    }

    // MARK: Columns

    /// The view's columns, with the tasks column Inkstead adds to a table
    /// when the notes have tasks.
    var columns: [String] {
        var columns = result.columns
        if currentView?.kind ?? "table" == "table", tasks.values.contains(where: { $0.total > 0 }) {
            columns.append(BaseColumns.tasksKey)
        }
        return columns
    }

    func title(_ column: String) -> String {
        if column == BaseColumns.tasksKey { return KL.tr("Tasks") }
        guard let index = result.columns.firstIndex(of: column), index < result.titles.count else { return column }
        let title = result.titles[index]
        return title == column ? title.prefix(1).uppercased() + title.dropFirst() : title
    }

    func cell(_ row: BaseRowInfo, _ column: String) -> String {
        if column == BaseColumns.tasksKey { return tasks[row.path].map(\.label) ?? "" }
        guard let index = result.columns.firstIndex(of: column), index < row.cells.count else { return "" }
        return row.cells[index]
    }

    /// The stars of a rating cell, when the column is a rating (LumenRating): nil for any other column or value.
    func rating(_ column: String, _ value: String) -> Int? {
        let isRating = ratingColumns[column] ?? {
            let known = LumenRating.isRating(key: column, values: result.rows.map { cell($0, column) })
            ratingColumns[column] = known
            return known
        }()
        return isRating ? LumenRating.stars(value) : nil
    }

    func kind(_ column: String) -> BaseColumnKind {
        if let known = kinds[column] { return known }
        let kind = BaseColumns.kind(key: column, values: result.rows.map { cell($0, column) })
        kinds[column] = kind
        return kind
    }

    /// The distinct values of a column, as they appear in the notes.
    func values(_ column: String) -> [String] {
        if let known = valueLists[column] { return known }
        let found = distinctValues(column)
        valueLists[column] = found
        return found
    }

    private func distinctValues(_ column: String) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        let lists = kind(column) == .tags
        for row in result.rows {
            let value = cell(row, column)
            for item in lists ? BaseColumns.list(value) : [value] where !item.isEmpty && seen.insert(item).inserted {
                out.append(item)
            }
        }
        return column.lowercased().hasSuffix("status") ? out.sorted { StatusTone.rank($0) < StatusTone.rank($1) } : out.sorted()
    }

    /// The rows the search lets through.
    var rows: [BaseRowInfo] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return result.rows }
        return result.rows.filter { row in
            row.cells.contains { $0.localizedCaseInsensitiveContains(query) } || row.path.localizedCaseInsensitiveContains(query)
        }
    }

    func noteTitle(_ row: BaseRowInfo) -> String {
        row.cells.first.flatMap { $0.isEmpty ? nil : $0 } ?? LibraryPath.stem(row.path)
    }

    /// The board's columns in order.
    var groups: [String] {
        BaseColumns.orderedGroups(result.groups, groupBy: currentView?.groupBy)
    }

    /// The property the board groups by, as its column calls it.
    var groupTitle: String {
        guard let key = currentView?.groupBy else { return "" }
        if let column = result.columns.first(where: { BaseColumns.plainKey($0) == BaseColumns.plainKey(key) }) { return title(column) }
        let plain = BaseColumns.plainKey(key)
        return plain.prefix(1).uppercased() + plain.dropFirst()
    }

    // MARK: Notes

    /// Only plain note properties can be written; `file.*` and `formula.*` are computed.
    func isEditable(_ column: String) -> Bool {
        !result.readOnly && column != BaseColumns.tasksKey && !column.hasPrefix("file.") && !column.hasPrefix("formula.")
            && !column.hasPrefix("this.")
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

    // MARK: The file

    private func editFile(_ change: (inout BaseFile, Int) -> Void) {
        guard var file, let index = viewIndex else { return }
        change(&file, index)
        guard file != self.file else { return }
        do {
            let note = try library.openNote(source)
            try note.setText(file.text)
            try note.save()
            self.file = file
            Task { await load() }
        } catch {
            errorMessage = error.userMessage
        }
    }

    var sort: (property: String, descending: Bool)? {
        guard let file, let index = viewIndex else { return nil }
        return file.sort(view: index)
    }

    func sort(by column: String?, descending: Bool) {
        editFile { file, index in file.setSort(view: index, property: column, descending: descending) }
    }

    /// The view's filters: nil when they are more than these screens edit.
    var filters: [String]? {
        guard let file, let index = viewIndex else { return nil }
        return file.filterExpressions(view: index)
    }

    func addFilter(_ chip: BaseFilterChip) {
        editFile { file, index in
            guard var expressions = file.filterExpressions(view: index) else { return }
            guard !expressions.contains(chip.expression) else { return }
            expressions.append(chip.expression)
            file.setFilterExpressions(view: index, expressions)
        }
    }

    func removeFilter(_ expression: String) {
        editFile { file, index in
            guard var expressions = file.filterExpressions(view: index) else { return }
            expressions.removeAll { $0 == expression }
            file.setFilterExpressions(view: index, expressions)
        }
    }

    func group(by column: String?) {
        editFile { file, index in file.setGroupBy(view: index, column.map(BaseColumns.plainKey)) }
    }

    func hide(_ column: String) {
        editFile { file, index in
            var order = file.order(view: index)
            if order.isEmpty { order = result.columns }
            order.removeAll { $0 == column }
            file.setOrder(view: index, order)
        }
    }

    func show(_ column: String) {
        editFile { file, index in
            var order = file.order(view: index)
            if order.isEmpty { order = result.columns }
            guard !order.contains(column) else { return }
            order.append(column)
            file.setOrder(view: index, order)
        }
    }

    /// The column a new board groups by: the status, else the first column with chips.
    var boardProperty: String? {
        result.columns.first { kind($0) == .status } ?? result.columns.first { kind($0) == .choice }
    }

    func addView(kind: String) {
        let base: String = switch kind {
        case "kanban": KL.tr("Kanban")
        case "list": KL.tr("List")
        case "cards": KL.tr("Cards")
        default: KL.tr("Table")
        }
        var name = base
        var n = 2
        while result.views.contains(where: { $0.name == name }) {
            name = "\(base) \(n)"
            n += 1
        }
        var pairs: [(String, BaseYAML)] = [("type", .scalar(kind)), ("name", .scalar(name))]
        if kind == "kanban", let property = boardProperty {
            pairs.append(("groupBy", .scalar(BaseColumns.plainKey(property))))
        }
        if !result.columns.isEmpty {
            pairs.append(("order", .list(result.columns.map { .scalar($0) })))
        }
        guard var file else { return }
        file.appendView(pairs)
        do {
            let note = try library.openNote(source)
            try note.setText(file.text)
            try note.save()
            self.file = file
            viewName = name
            Task { await load() }
        } catch {
            errorMessage = error.userMessage
        }
    }

    func deleteView() {
        guard result.views.count > 1 else { return }
        editFile { file, index in file.removeView(index) }
        viewName = ""
    }

    func renameView(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !result.views.contains(where: { $0.name == name }) else { return }
        editFile { file, index in file.set(view: index, key: "name", to: .scalar(name)) }
        viewName = name
    }
}

/// The full screen database view, for a `.base` file or a block opened large.
struct BaseScreen: View {
    let library: LibraryBackend
    let source: String
    var initialView: String? = nil
    var onClose: (() -> Void)? = nil
    let onOpenNote: (String) -> Void

    @Environment(\.inkColors) private var colors
    @State private var model: BaseModel?

    var body: some View {
        Group {
            if let model {
                BaseContent(model: model, compact: false, onClose: onClose, onOpenNote: onOpenNote)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        // Lumen (LumenFlags.knowledge): the grouped canvas, the table and list on a card over it.
        .background(LumenKnowledge.isOn ? colors.surfaceGrouped : colors.surface)
        .editorTips()
        .task {
            if model == nil {
                model = BaseModel(library: library, source: source)
                if let initialView {
                    model?.openedFromList = true
                    model?.viewName = initialView
                }
            }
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
                InkTapArea(action: onEditSource) { headerIcon("chevron.left.forwardslash.chevron.right") }
                    .accessibilityLabel(Text(k: "Edit source"))
                InkTapArea(action: onOpenFull) { headerIcon("arrow.up.left.and.arrow.down.right") }
                    .accessibilityLabel(Text(k: "Open full screen"))
            }
            .font(.subheadline)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(height: 36)
            Divider()
            if let model {
                BaseContent(model: model, compact: true, onClose: nil, onOpenNote: onOpenNote)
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

    /// An icon of the 36 pt header in the accent, with a hit area a little taller than the bar.
    private func headerIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .foregroundStyle(colors.accent)
            .frame(minWidth: 36, minHeight: 36)
            .contentShape(Rectangle())
    }
}

// MARK: - Chips

/// A value on a chip, 24 high with 7 corners, in its status or choice tone.
struct BaseValueChip: View {
    let text: String
    let kind: BaseColumnKind

    @Environment(\.inkColors) private var colors

    private var tone: (fill: Color, text: Color, outlined: Bool) {
        switch kind {
        case .status:
            switch StatusTone.of(text) {
            case .done: return (colors.successContainer, colors.onSurface, false)
            case .open: return (colors.warningContainer, colors.warning, false)
            case .other: return (colors.surfaceSunken, colors.onSurface, false)
            }
        case .choice:
            switch BaseColumns.choiceTone(text) {
            case 0: return (colors.accentContainer, colors.onAccentContainer, false)
            case 1: return (colors.dangerContainer, colors.danger, false)
            case 2: return (colors.successContainer, colors.onSurface, false)
            default: return (colors.warningContainer, colors.warning, false)
            }
        default:
            return (colors.surfaceRaised, colors.onSurface, true)
        }
    }

    var body: some View {
        let tone = tone
        // Under LumenFlags.knowledge a status is a pill (board `kb-pill`): 28 high, semibold, fully round.
        let pill = kind == .status && LumenKnowledge.isOn
        Text(verbatim: text)
            .font(pill ? .caption.weight(.semibold) : .footnote.weight(.medium))
            .foregroundStyle(tone.text)
            .lineLimit(wrappingAtLargeSizes: 1)
            .padding(.horizontal, pill ? 10 : 9)
            .frame(minHeight: pill ? 28 : 24)
            .background(RoundedRectangle(cornerRadius: pill ? 14 : 7, style: .continuous).fill(tone.fill))
            .overlay {
                if tone.outlined { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(colors.outline, lineWidth: 1) }
            }
    }
}

/// The tasks bar with "2/4" (green when all are done).
struct BaseTasksBar: View {
    let progress: TaskProgress
    var showsLabel = true

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(colors.surfaceSunken)
                    Capsule()
                        .fill(progress.done == progress.total && progress.total > 0 ? colors.success : colors.accent)
                        .frame(width: proxy.size.width * progress.fraction)
                }
            }
            .frame(height: 4)
            if showsLabel {
                Text(verbatim: progress.label)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(k: "\(progress.done) of \(progress.total) tasks done"))
    }
}

// MARK: - The screen

/// The bar, the view switcher, the filters and the chosen layout.
private struct BaseContent: View {
    @Bindable var model: BaseModel
    let compact: Bool
    let onClose: (() -> Void)?
    let onOpenNote: (String) -> Void

    @Environment(\.inkColors) private var colors
    @State private var editing: (path: String, key: String, value: String, list: Bool)?
    @State private var editText = ""
    @State private var newCardGroup: String?
    @State private var newCardTitle = ""
    @State private var searching = false
    @State private var renaming = false
    @State private var renameText = ""
    @State private var dragPill: String?

    var body: some View {
        VStack(spacing: 0) {
            if !compact {
                header
                toolbar
                if searching { searchField }
                filtersLine
                Divider()
            } else if model.result.views.count > 1 {
                HStack {
                    viewSwitcher
                    Spacer(minLength: 0)
                }
                .padding(Tokens.Spacing.s2)
            }
            if let notice = model.result.unsupported {
                ContentUnavailableView {
                    Label { Text(k: "This view can't be shown") } icon: { Image(systemName: "exclamationmark.triangle") }
                } description: {
                    Text(verbatim: notice)
                }
            } else if model.result.rows.isEmpty, !model.isLoading, model.currentView?.kind != "kanban" {
                ContentUnavailableView {
                    Label { Text(k: "No notes match") } icon: { Image(systemName: "tablecells") }
                }
            } else {
                switch model.currentView?.kind ?? "table" {
                case "kanban":
                    BaseBoard(model: model, compact: compact, onOpenNote: onOpenNote, onNew: { newCardGroup = $0 }, pill: $dragPill)
                case "list": lumenCard(list)
                case "cards": cards
                default: lumenCard(table)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let dragPill {
                Text(verbatim: dragPill)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(colors.surface)
                    .padding(.horizontal, 14)
                    .padding(.vertical, Tokens.Spacing.s2)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.onSurface))
                    .padding(.bottom, Tokens.Spacing.s6)
                    .allowsHitTesting(false)
                    .transition(.inkFade)
                    .accessibilityIdentifier("base.dropPill")
            }
        }
        .background(alignment: .bottom) {
            Color.clear.frame(height: 1).padding(.bottom, Tokens.Spacing.s4).tipAnchor(InkTip.baseCells.anchorID)
        }
        // The dialog clears `editing` and `newCardGroup` (its isPresented) before an action runs, so the actions
        // keep the values they were drawn with.
        .inkAlert(
            Text(verbatim: editing.map { model.title($0.key) } ?? ""),
            isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } }),
            message: editing?.list == true ? Text(k: "Separate the values with commas.") : nil,
            actions: [
                InkAlertAction(Text(k: "Cancel"), role: .cancel),
                InkAlertAction(Text(k: "Save")) { [editing] in
                    if let editing {
                        model.setValue(editing.path, key: editing.key, value: editing.list ? BaseColumns.listInput(editText) : editText)
                    }
                },
            ],
            field: AnyView(InkTextField(Text(k: "Value"), text: $editText))
        )
        .inkAlert(
            Text(k: "New note"),
            isPresented: Binding(get: { newCardGroup != nil }, set: { if !$0 { newCardGroup = nil } }),
            actions: [
                InkAlertAction(Text(k: "Cancel"), role: .cancel) { newCardTitle = "" },
                InkAlertAction(Text(k: "Create")) { [newCardGroup] in
                    if let group = newCardGroup { _ = model.newNote(in: group, title: newCardTitle) }
                    newCardTitle = ""
                },
            ],
            field: AnyView(InkTextField(Text(k: "Title"), text: $newCardTitle))
        )
        .inkAlert(
            Text(k: "Rename view"),
            isPresented: $renaming,
            actions: [
                InkAlertAction(Text(k: "Cancel"), role: .cancel),
                InkAlertAction(Text(k: "Rename")) { model.renameView(renameText) },
            ],
            field: AnyView(InkTextField(Text(k: "Name"), text: $renameText))
        )
        .inkAlert(
            Text(k: "Something went wrong"),
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }),
            message: Text(verbatim: model.errorMessage ?? ""),
            actions: [InkAlertAction(Text(k: "OK"), role: .cancel)]
        )
        .onChange(of: model.currentView?.kind) { _, kind in showTip(kind) }
        .onChange(of: model.result.rows.count) { _, _ in showTip(model.currentView?.kind) }
    }

    private func showTip(_ kind: String?) {
        guard !compact, kind ?? "table" == "table", !model.result.rows.isEmpty,
              model.result.columns.contains(where: model.isEditable) else { return }
        Tips.shared.show(.baseCells)
    }

    // MARK: Bar

    /// "School / Lab notes" over the base's name.
    private var folderLine: String {
        let file = model.source.components(separatedBy: "#").first ?? model.source
        let parent = LibraryPath.parent(file)
        return model.isFileSource
            ? (parent.isEmpty ? KL.tr("Library") : parent.replacingOccurrences(of: "/", with: " / "))
            : LibraryPath.stem(file)
    }

    private var baseName: String {
        LibraryPath.stem(model.source.components(separatedBy: "#").first ?? model.source)
    }

    private var header: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            if let onClose {
                InkTapArea(action: onClose) {
                    Image(systemName: "chevron.backward")
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(k: "Back"))
                .accessibilityIdentifier("base.back")
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: folderLine)
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(wrappingAtLargeSizes: 1)
                Text(verbatim: baseName)
                    .font(lumen ? .title2.weight(.bold) : .reading(.headline, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(wrappingAtLargeSizes: 1)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.leading, onClose == nil ? Tokens.Spacing.s2 : 0)
            Spacer(minLength: Tokens.Spacing.s2)
            barButton("magnifyingglass", label: "Search", id: "base.search") {
                withInkAnimation(Tokens.Motion.popover) { searching.toggle() }
                if !searching { model.search = "" }
            }
            if model.isFileSource, let url = model.library.fileURL(for: model.source) {
                ShareLink(item: url) {
                    Image(systemName: "square.and.arrow.up")
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(k: "Share"))
            }
            if model.canEditView {
                InkMenuButton {
                    InkMenuItemButton {
                        renameText = model.currentView?.name ?? ""
                        renaming = true
                    } label: { KLabel("Rename view", systemImage: "pencil") }
                    if model.result.views.count > 1 {
                        InkMenuItemButton(role: .destructive) { model.deleteView() } label: { KLabel("Delete view", systemImage: "trash") }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(k: "More"))
                .accessibilityIdentifier("base.more")
            }
        }
        .foregroundStyle(colors.onSurface)
        .padding(.horizontal, Tokens.Spacing.s2)
        .frame(minHeight: Tokens.Size.toolbarHeight)
        .background(lumen ? Color.clear : colors.surface)
    }

    /// Lumen (LumenFlags.knowledge, off by default): the board's look on the same controls.
    private var lumen: Bool { LumenKnowledge.isOn }

    /// The table or list on the board's rounded card (`kb-table`, 18) with Lumen; as it was otherwise.
    @ViewBuilder
    private func lumenCard<Content: View>(_ content: Content) -> some View {
        if lumen, !compact {
            content
                .scrollContentBackground(.hidden)
                .background(colors.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.horizontal, Tokens.Spacing.s4)
                .padding(.bottom, Tokens.Spacing.s4)
        } else {
            content
        }
    }

    private func barButton(_ symbol: String, label: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Image(systemName: symbol)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(k: label))
        .accessibilityIdentifier(id)
    }

    private var searchField: some View {
        InkSearchField(Text(k: "Search in this view"), text: $model.search, cancelLabel: Text(k: "Cancel"),
                       fieldIdentifier: "base.searchField")
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.bottom, Tokens.Spacing.s2)
    }

    // MARK: View switcher and tools

    static func icon(_ kind: String) -> String {
        switch kind {
        case "kanban": "rectangle.split.3x1"
        case "list": "list.bullet"
        case "cards": "square.grid.2x2"
        default: "tablecells"
        }
    }

    /// The views on a sunken track, the open one raised in the accent. Lumen: a pill per view, the open one tinted.
    @ViewBuilder
    private var viewSwitcher: some View {
        if lumen {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Spacing.s2) {
                    ForEach(model.result.views) { view in
                        let selected = view.name == model.currentView?.name
                        InkTapArea {
                            model.viewName = view.name
                            Task { await model.load() }
                        } label: {
                            LumenToolPill(isOn: selected) {
                                Label { Text(verbatim: view.name) } icon: { Image(systemName: Self.icon(view.kind)) }
                                    .lineLimit(wrappingAtLargeSizes: 1)
                            }
                            .frame(minHeight: Tokens.Size.hitTarget)
                        }
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("base.view.\(view.name)")
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            classicViewSwitcher
        }
    }

    private var classicViewSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(model.result.views) { view in
                let selected = view.name == model.currentView?.name
                InkTapArea {
                    model.viewName = view.name
                    Task { await model.load() }
                } label: {
                    Label { Text(verbatim: view.name) } icon: { Image(systemName: Self.icon(view.kind)) }
                        .font(.footnote.weight(.semibold))
                        .lineLimit(wrappingAtLargeSizes: 1)
                        .foregroundStyle(selected ? colors.accent : colors.onSurface)
                        .padding(.horizontal, Tokens.Spacing.s3)
                        .frame(minHeight: 32)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(colors.surfaceRaised)
                                    .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("base.view.\(view.name)")
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(colors.surfaceSunken))
    }

    private var toolbar: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            viewSwitcher
            if model.canEditView {
                InkMenuButton {
                    InkMenuItemButton { model.addView(kind: "table") } label: { KLabel("Table", systemImage: "tablecells") }
                    if model.boardProperty != nil {
                        InkMenuItemButton { model.addView(kind: "kanban") } label: { KLabel("Kanban", systemImage: "rectangle.split.3x1") }
                    }
                    InkMenuItemButton { model.addView(kind: "list") } label: { KLabel("List", systemImage: "list.bullet") }
                    InkMenuItemButton { model.addView(kind: "cards") } label: { KLabel("Cards", systemImage: "square.grid.2x2") }
                } label: {
                    Image(systemName: "plus")
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(k: "New view"))
                .accessibilityIdentifier("base.newView")
            }
            Spacer(minLength: Tokens.Spacing.s2)
            if model.currentView?.kind == "kanban", model.currentView?.groupBy != nil {
                groupedByChip
            }
            if model.canEditView {
                filterMenu
                sortMenu
                columnsMenu
            }
            if !model.result.readOnly {
                InkTapArea { newCardGroup = "" } label: {
                    ViewThatFits(in: .horizontal) {
                        Label { Text(k: "New note") } icon: { Image(systemName: "plus") }
                            .padding(.horizontal, Tokens.Spacing.s4)
                            .fixedSize(horizontal: true, vertical: false)
                        // Distinguish this action from the plus that adds a view.
                        Image(systemName: "square.and.pencil")
                            .frame(width: Tokens.Size.hitTarget)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onAccent)
                    .frame(minHeight: 40)
                    .background(RoundedRectangle(cornerRadius: lumen ? 20 : 12, style: .continuous).fill(colors.accent))
                }
                .accessibilityLabel(Text(k: "New note"))
                .padding(.leading, Tokens.Spacing.s1)
                .accessibilityIdentifier("base.newNote")
            }
        }
        .foregroundStyle(colors.onSurface)
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.bottom, Tokens.Spacing.s2)
    }

    /// "Grouped by Status": the board's property, changeable when the file allows.
    @ViewBuilder
    private var groupedByChip: some View {
        let label = HStack(spacing: Tokens.Spacing.s1) {
            Image(systemName: "rectangle.split.3x1").font(.caption)
            Text(k: "Grouped by \(model.groupTitle)")
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(colors.onSurface)
        .padding(.horizontal, 9)
        .frame(minHeight: 28)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
        .accessibilityIdentifier("base.groupedBy")
        if model.canEditView {
            InkMenuButton {
                ForEach(model.result.columns.filter { [.status, .choice, .text].contains(model.kind($0)) && model.isEditable($0) }, id: \.self) { column in
                    InkMenuItemButton { model.group(by: column) } label: { Text(verbatim: model.title(column)) }
                }
            } label: { label }
            .padding(.trailing, Tokens.Spacing.s1)
        } else {
            label.padding(.trailing, Tokens.Spacing.s1)
        }
    }

    private func toolIcon(_ symbol: String, active: Bool) -> some View {
        Image(systemName: symbol)
            .foregroundStyle(active ? colors.accent : colors.onSurface)
            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
    }

    /// Columns a filter can be made for.
    private var filterColumns: [String] {
        model.result.columns.filter { column in
            let kind = model.kind(column)
            return kind != .name && kind != .tasks && BaseFilterChip.canFilter(column) && !model.values(column).isEmpty
        }
    }

    @ViewBuilder
    private func filterItems(_ column: String) -> some View {
        let values = model.values(column)
        if model.kind(column) == .tags {
            ForEach(values, id: \.self) { value in
                InkMenuItemButton { model.addFilter(BaseFilterChip(property: column, operation: .contains, value: value)) } label: {
                    Text(verbatim: "#" + value)
                }
                .accessibilityIdentifier("base.filter.value.\(value)")
            }
        } else {
            ForEach(values, id: \.self) { value in
                InkMenuItemButton { model.addFilter(BaseFilterChip(property: column, operation: .equals, value: value)) } label: {
                    Text(verbatim: value)
                }
                .accessibilityIdentifier("base.filter.value.\(value)")
            }
            InkMenuButton {
                ForEach(values, id: \.self) { value in
                    InkMenuItemButton { model.addFilter(BaseFilterChip(property: column, operation: .notEquals, value: value)) } label: {
                        Text(verbatim: value)
                    }
                }
            } label: { Text(k: "Is not") }
        }
    }

    private var filterMenu: some View {
        InkMenuButton {
            if model.filters != nil {
                ForEach(filterColumns, id: \.self) { column in
                    InkMenuButton { filterItems(column) } label: { Text(verbatim: model.title(column)) }
                }
            }
        } label: {
            toolIcon("line.3.horizontal.decrease", active: !(model.filters ?? []).isEmpty)
        }
        .accessibilityLabel(Text(k: "Filter"))
        .accessibilityIdentifier("base.filter")
        .disabled(model.filters == nil || filterColumns.isEmpty)
    }

    private var sortMenu: some View {
        InkMenuButton {
            ForEach(model.result.columns.filter(BaseFilterChip.canFilter), id: \.self) { column in
                InkMenuButton {
                    InkMenuItemButton { model.sort(by: column, descending: false) } label: { KLabel("Sort A to Z", systemImage: "arrow.up") }
                    InkMenuItemButton { model.sort(by: column, descending: true) } label: { KLabel("Sort Z to A", systemImage: "arrow.down") }
                } label: {
                    if model.sort?.property == column {
                        Label { Text(verbatim: model.title(column)) } icon: { Image(systemName: "checkmark") }
                    } else {
                        Text(verbatim: model.title(column))
                    }
                }
            }
            if model.sort != nil {
                Divider()
                InkMenuItemButton { model.sort(by: nil, descending: false) } label: { KLabel("Clear sort", systemImage: "xmark") }
            }
        } label: {
            toolIcon("arrow.up.arrow.down", active: model.sort != nil)
        }
        .accessibilityLabel(Text(k: "Sort"))
        .accessibilityIdentifier("base.sort")
    }

    /// Which properties show as columns.
    private var columnsMenu: some View {
        let shown = Set(model.result.columns)
        let candidates = model.result.columns + (["file.name"] + model.properties).filter { !shown.contains($0) && BaseFilterChip.canFilter($0) }
        return InkMenuButton {
            ForEach(Array(NSOrderedSet(array: candidates)) as? [String] ?? candidates, id: \.self) { column in
                let visible = shown.contains(column)
                InkMenuItemButton {
                    if visible { model.hide(column) } else { model.show(column) }
                } label: {
                    if visible {
                        Label { Text(verbatim: model.title(column)) } icon: { Image(systemName: "checkmark") }
                    } else {
                        Text(verbatim: column == "file.name" ? KL.tr("Name") : column)
                    }
                }
                .disabled(visible && shown.count == 1)
            }
        } label: {
            toolIcon("eye", active: false)
        }
        .accessibilityLabel(Text(k: "Visible columns"))
        .accessibilityIdentifier("base.columns")
    }

    // MARK: Filters line

    @ViewBuilder
    private var filtersLine: some View {
        if let filters = model.filters, !filters.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Spacing.s2) {
                    Text(k: "Filters")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                    ForEach(filters, id: \.self) { expression in
                        filterChip(expression)
                    }
                    InkMenuButton {
                        ForEach(filterColumns, id: \.self) { column in
                            InkMenuButton { filterItems(column) } label: { Text(verbatim: model.title(column)) }
                        }
                    } label: {
                        Label { Text(k: "Add filter") } icon: { Image(systemName: "plus") }
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(colors.accent)
                            .frame(minHeight: 28)
                    }
                    .accessibilityIdentifier("base.filter.add")
                    Spacer(minLength: Tokens.Spacing.s4)
                    Text(verbatim: LibraryPath.lastComponent(model.source))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(wrappingAtLargeSizes: 1)
                }
                .padding(.horizontal, Tokens.Spacing.s4)
                .frame(minHeight: 40)
            }
            .background(colors.surface)
        }
    }

    private func chipLabel(_ chip: BaseFilterChip) -> (String, String) {
        let title = model.title(chip.property)
        let column = model.result.columns.first { $0 == chip.property }
        let value = column.map { model.kind($0) } == .tags ? "#" + chip.value : chip.value
        switch chip.operation {
        case .equals: return (KL.tr("\(title) is"), value)
        case .notEquals: return (KL.tr("\(title) is not"), value)
        case .contains: return (KL.tr("\(title) has"), value)
        }
    }

    private func filterChip(_ expression: String) -> some View {
        let parts = BaseFilterChip(expression: expression).map(chipLabel) ?? (expression, "")
        return HStack(spacing: Tokens.Spacing.s1) {
            Text(verbatim: parts.0).foregroundStyle(colors.onSurface)
            if !parts.1.isEmpty {
                Text(verbatim: parts.1).fontWeight(.semibold).foregroundStyle(colors.accent)
            }
            InkTapArea { model.removeFilter(expression) } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(k: "Remove filter"))
            .accessibilityIdentifier("base.filter.remove")
        }
        .font(.footnote)
        .lineLimit(wrappingAtLargeSizes: 1)
        .padding(.leading, 9)
        .padding(.trailing, 2)
        .frame(minHeight: 28)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: parts.0 + " " + parts.1))
        .accessibilityIdentifier("base.filter.chip")
    }

    // MARK: Table

    private func width(_ kind: BaseColumnKind) -> CGFloat {
        switch kind {
        case .name: compact ? 180 : 200
        case .tags: 150
        case .tasks: 120
        case .date: 96
        default: compact ? 120 : 128
        }
    }

    private func edit(_ row: BaseRowInfo, column: String) {
        Tips.shared.dismiss(.baseCells)
        guard model.isEditable(column) else { onOpenNote(row.path); return }
        let kind = model.kind(column)
        let value = model.cell(row, column)
        editText = kind == .tags ? BaseColumns.list(value).joined(separator: ", ") : value
        editing = (row.path, column, editText, kind == .tags)
    }

    private var table: some View {
        let columns = model.columns
        let kinds = columns.map { model.kind($0) }
        let rows = model.rows
        let grouped = model.currentView?.groupBy != nil
        return GeometryReader { geometry in
            ScrollView([.horizontal, .vertical]) {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            if grouped, index == 0 || rows[index - 1].group != row.group {
                                groupHeader(row.group, count: rows.filter { $0.group == row.group }.count)
                            }
                            HStack(spacing: 0) {
                                ForEach(Array(columns.enumerated()), id: \.offset) { offset, column in
                                    tableCell(row, column: column, kind: kinds[offset])
                                }
                            }
                            .background(colors.surfaceRaised)
                            Rectangle().fill(colors.outline).frame(height: 1)
                        }
                        if !model.result.readOnly, !compact {
                            InkTapArea { newCardGroup = "" } label: {
                                Label { Text(k: "New note") } icon: { Image(systemName: "plus") }
                                    .font(.subheadline)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                    .padding(.horizontal, Tokens.Spacing.s3)
                                    .frame(minHeight: Tokens.Size.hitTarget)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .background(colors.surfaceRaised)
                            .accessibilityIdentifier("base.newRow")
                        }
                        summaryRow(columns: columns, kinds: kinds, rows: rows)
                    } header: {
                        HStack(spacing: 0) {
                            ForEach(Array(columns.enumerated()), id: \.offset) { offset, column in
                                columnHeader(column, kind: kinds[offset])
                            }
                        }
                        .background(colors.surface)
                        .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
                    }
                }
                .frame(minWidth: geometry.size.width, alignment: .topLeading)
                // A short table starts at the top left, not in the middle.
                .frame(minWidth: geometry.size.width, minHeight: geometry.size.height, alignment: .topLeading)
            }
        }
    }

    private func groupHeader(_ group: String, count: Int) -> some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Text(verbatim: group.isEmpty ? KL.tr("No value") : group).font(.subheadline.weight(.semibold))
            Text(count, format: .number).font(.caption).foregroundStyle(colors.onSurfaceMuted)
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: 36)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.surfaceSunken)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func columnHeader(_ column: String, kind: BaseColumnKind) -> some View {
        let sorted = model.sort?.property == column ? model.sort : nil
        let label = HStack(spacing: Tokens.Spacing.s1) {
            Image(systemName: kind.systemImage)
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
            Text(verbatim: model.title(column))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(1)
            if let sorted {
                Image(systemName: sorted.descending ? "arrow.down" : "arrow.up")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(colors.accent)
            }
        }
        .frame(width: width(kind), alignment: .leading)
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: 38)
        .contentShape(Rectangle())
        if model.canEditView, column != BaseColumns.tasksKey {
            InkMenuButton {
                columnMenu(column, kind: kind)
            } label: { label }
            .accessibilityLabel(Text(verbatim: model.title(column)))
            .accessibilityHint(Text(k: "Sort, filter, group or hide this column"))
            .accessibilityIdentifier("base.column.\(column)")
        } else {
            label
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// The column menu (Views A3): sort, filter, group and hide.
    @ViewBuilder
    private func columnMenu(_ column: String, kind: BaseColumnKind) -> some View {
        let title = model.title(column)
        InkMenuItemButton { model.sort(by: column, descending: false) } label: { KLabel("Sort A to Z", systemImage: "arrow.up") }
            .accessibilityIdentifier("base.column.sortAscending")
        InkMenuItemButton { model.sort(by: column, descending: true) } label: { KLabel("Sort Z to A", systemImage: "arrow.down") }
            .accessibilityIdentifier("base.column.sortDescending")
        if kind != .name, BaseFilterChip.canFilter(column), model.filters != nil, !model.values(column).isEmpty {
            InkMenuButton { filterItems(column) } label: {
                Label { Text(k: "Filter by \(title)") } icon: { Image(systemName: "line.3.horizontal.decrease") }
            }
            .accessibilityIdentifier("base.column.filter")
        }
        if [.status, .choice, .text].contains(kind), model.isEditable(column) {
            if model.currentView?.groupBy.map(BaseColumns.plainKey) == BaseColumns.plainKey(column) {
                if model.currentView?.kind != "kanban" {
                    InkMenuItemButton { model.group(by: nil) } label: { KLabel("Stop grouping", systemImage: "rectangle.grid.1x2") }
                }
            } else {
                InkMenuItemButton { model.group(by: column) } label: {
                    Label { Text(k: "Group by \(title)") } icon: { Image(systemName: "rectangle.grid.1x2") }
                }
                .accessibilityIdentifier("base.column.group")
            }
        }
        if kind != .name, model.result.columns.count > 1 {
            Divider()
            InkMenuItemButton { model.hide(column) } label: { KLabel("Hide column", systemImage: "eye.slash") }
                .accessibilityIdentifier("base.column.hide")
        }
    }

    @ViewBuilder
    private func tableCell(_ row: BaseRowInfo, column: String, kind: BaseColumnKind) -> some View {
        let value = model.cell(row, column)
        let content = Group {
            // Under LumenFlags.knowledge a rating column (whole numbers 0 to 5 only) shows stars (board `kb-stars`).
            if LumenKnowledge.isOn, let stars = model.rating(column, value) {
                LumenRatingStars(value: stars)
            } else {
                cellContent(row, value: value, kind: kind)
            }
        }
            .frame(width: width(kind), alignment: .leading)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        let editable = model.isEditable(column)
        let choices = model.values(column)
        if editable, kind == .status || kind == .choice, !choices.isEmpty {
            InkMenuButton {
                ForEach(choices, id: \.self) { choice in
                    InkMenuItemButton { model.setValue(row.path, key: column, value: choice) } label: {
                        if choice == value {
                            Label { Text(verbatim: choice) } icon: { Image(systemName: "checkmark") }
                        } else {
                            Text(verbatim: choice)
                        }
                    }
                }
                Divider()
                InkMenuItemButton { edit(row, column: column) } label: { KLabel("Other value…", systemImage: "pencil") }
                if !value.isEmpty {
                    InkMenuItemButton(role: .destructive) { model.setValue(row.path, key: column, value: "") } label: {
                        KLabel("Clear", systemImage: "xmark")
                    }
                }
            } label: { content }
            .simultaneousGesture(TapGesture().onEnded { Tips.shared.dismiss(.baseCells) })
            .accessibilityLabel(Text(verbatim: model.title(column) + ": " + (value.isEmpty ? KL.tr("Empty") : value)))
        } else {
            InkTapArea {
                if kind == .name || kind == .tasks { onOpenNote(row.path) } else { edit(row, column: column) }
            } label: { content }
            .accessibilityLabel(Text(verbatim: model.title(column) + ": " + (value.isEmpty ? KL.tr("Empty") : value)))
            .accessibilityIdentifier(kind == .name ? "base.row" : "base.cell")
        }
    }

    @ViewBuilder
    private func cellContent(_ row: BaseRowInfo, value: String, kind: BaseColumnKind) -> some View {
        switch kind {
        case .name:
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "doc.text").font(.caption).foregroundStyle(colors.onSurfaceMuted)
                Text(verbatim: model.noteTitle(row))
                    .font(.reading(.body, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)
            }
        case .tasks:
            if let progress = model.tasks[row.path], progress.total > 0 {
                BaseTasksBar(progress: progress)
            } else {
                emptyCell
            }
        case _ where value.isEmpty:
            emptyCell
        case .status, .choice:
            BaseValueChip(text: value, kind: kind)
        case .tags:
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(BaseColumns.list(value).prefix(3), id: \.self) { TagChip(tag: $0).font(.footnote) }
            }
            .lineLimit(1)
        case .date:
            Text(verbatim: BaseColumns.dateLabel(value, locale: AppSettings.shared.locale))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(colors.onSurface)
        default:
            Text(verbatim: value)
                .font(.subheadline)
                .foregroundStyle(colors.onSurface)
                .lineLimit(2)
        }
    }

    private var emptyCell: some View {
        Text(k: "Empty").font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
    }

    private func summaryRow(columns: [String], kinds: [BaseColumnKind], rows: [BaseRowInfo]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(columns.enumerated()), id: \.offset) { offset, column in
                let line = BaseColumns.summary(
                    kind: kinds[offset], values: rows.map { model.cell($0, column) },
                    tasks: rows.compactMap { model.tasks[$0.path] }, locale: AppSettings.shared.locale
                )
                Text(verbatim: line ?? "")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: width(kinds[offset]), alignment: .leading)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .frame(minHeight: 38)
                    .accessibilityIdentifier(kinds[offset] == .name ? "base.summary.count" : "base.summary")
            }
        }
        .background(colors.surface)
        .overlay(alignment: .top) { Rectangle().fill(colors.outline).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(k: "Summary"))
    }

    // MARK: List and cards

    private var list: some View {
        List(model.rows) { row in
            InkTapArea(inList: true) { onOpenNote(row.path) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: model.noteTitle(row)).font(.reading(.body)).foregroundStyle(colors.onSurface)
                    let rest = row.cells.dropFirst().filter { !$0.isEmpty }.joined(separator: " · ")
                    if !rest.isEmpty { Text(verbatim: rest).font(.caption).foregroundStyle(colors.onSurfaceMuted).lineLimit(wrappingAtLargeSizes: 1) }
                }
            }
        }
        .listStyle(.plain)
    }

    private var cards: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 150 : 200), spacing: Tokens.Spacing.s3)], spacing: Tokens.Spacing.s3) {
                ForEach(model.rows) { row in
                    VStack(alignment: .leading, spacing: 0) {
                        if let cover = row.cover, let url = model.library.fileURL(for: cover),
                           let image = UIImage(contentsOfFile: url.path) {
                            Image(uiImage: image).resizable().scaledToFill().frame(height: 110).clipped()
                        }
                        BaseCard(model: model, row: row, groupColumn: nil)
                            .onTapGesture { onOpenNote(row.path) }
                            .accessibilityAddTraits(.isButton)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(Tokens.Spacing.s3)
        }
    }
}

// MARK: - Board

/// A card on the board (Views A2): the title in the reading face, the first
/// chip, the date, the person's initial and the tasks bar.
struct BaseCard: View {
    let model: BaseModel
    let row: BaseRowInfo
    let groupColumn: String?

    @Environment(\.inkColors) private var colors

    private var others: [String] {
        model.result.columns.filter { column in
            guard let groupColumn else { return true }
            return BaseColumns.plainKey(column) != BaseColumns.plainKey(groupColumn)
        }
    }

    var body: some View {
        let columns = others
        let chipColumn = columns.first { [.choice, .status].contains(model.kind($0)) && !model.cell(row, $0).isEmpty }
        let dateColumn = columns.first { model.kind($0) == .date && !model.cell(row, $0).isEmpty }
        let personColumn = columns.first { model.kind($0) == .text && !model.cell(row, $0).isEmpty }
        let progress = model.tasks[row.path] ?? .none
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(verbatim: model.noteTitle(row))
                .font(.reading(.body, weight: .semibold))
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.leading)
            if chipColumn != nil || dateColumn != nil || personColumn != nil {
                HStack(spacing: Tokens.Spacing.s2) {
                    if let chipColumn { BaseValueChip(text: model.cell(row, chipColumn), kind: model.kind(chipColumn)) }
                    Spacer(minLength: 0)
                    if let dateColumn {
                        Text(verbatim: BaseColumns.dateLabel(model.cell(row, dateColumn), locale: AppSettings.shared.locale))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    if let personColumn {
                        Text(verbatim: BaseColumns.initial(model.cell(row, personColumn)))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(colors.surfaceSunken))
                            .accessibilityLabel(Text(verbatim: model.cell(row, personColumn)))
                    }
                }
            }
            if progress.total > 0 {
                BaseTasksBar(progress: progress)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Spacing.s3)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
    }
}

private struct BaseFramesKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

/// The board (Views A2) with cards that lift and move (Views A4).
private struct BaseBoard: View {
    let model: BaseModel
    let compact: Bool
    let onOpenNote: (String) -> Void
    let onNew: (String) -> Void
    @Binding var pill: String?

    @Environment(\.inkColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frames: [String: CGRect] = [:]
    @State private var dragging: BaseRowInfo?
    @State private var location: CGPoint = .zero
    @State private var grab: CGSize = .zero

    private var columnWidth: CGFloat { compact ? 220 : 262 }

    private func groupLabel(_ group: String) -> String {
        group.isEmpty ? KL.tr("No value") : group
    }

    /// The column under the dragged card: the one across from the finger,
    /// however far down the board it is.
    private var target: String? {
        guard dragging != nil else { return nil }
        return model.groups.first { group in
            guard let frame = frames["column:" + group] else { return false }
            return location.x >= frame.minX && location.x <= frame.maxX
        }
    }

    var body: some View {
        GeometryReader { geometry in
        ScrollView([.horizontal, .vertical]) {
            HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                ForEach(model.groups, id: \.self) { group in
                    column(group)
                }
            }
            .padding(Tokens.Spacing.s4)
            .coordinateSpace(name: "board")
            .onPreferenceChange(BaseFramesKey.self) { frames = $0 }
            .overlay(alignment: .topLeading) {
                if let dragging, let frame = frames["card:" + dragging.path] {
                    BaseCard(model: model, row: dragging, groupColumn: model.currentView?.groupBy)
                        .frame(width: frame.width)
                        .rotationEffect(.degrees(reduceMotion ? 0 : -2))
                        .shadow(color: .black.opacity(0.18), radius: 20, y: 18)
                        .offset(x: location.x - grab.width, y: location.y - grab.height - (reduceMotion ? 0 : 4))
                        .allowsHitTesting(false)
                }
            }
            // A short board starts at the top left, not in the middle.
            .frame(minWidth: geometry.size.width, minHeight: geometry.size.height, alignment: .topLeading)
        }
        }
        .scrollDisabled(dragging != nil)
        .onChange(of: target) { _, target in
            if let target, let dragging, target != dragging.group {
                pill = KL.tr("Drop to set \(model.groupTitle) to \(groupLabel(target))")
            } else {
                pill = nil
            }
        }
    }

    private func toneColor(_ group: String) -> Color {
        guard let key = model.currentView?.groupBy, BaseColumns.plainKey(key).lowercased() == "status" else {
            return colors.outlineStrong
        }
        switch StatusTone.of(group) {
        case .done: return colors.success
        case .open: return StatusTone.rank(group) == 3 ? colors.success : colors.warning
        case .other: return colors.outlineStrong
        }
    }

    private func column(_ group: String) -> some View {
        let rows = model.rows.filter { $0.group == group }
        let isTarget = target == group && dragging?.group != group
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s2) {
                Circle().fill(toneColor(group)).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(verbatim: groupLabel(group)).font(.subheadline.weight(.semibold)).foregroundStyle(colors.onSurface)
                Text(rows.count, format: .number).font(.caption).foregroundStyle(colors.onSurfaceMuted)
                Spacer()
                if !model.result.readOnly {
                    InkTapArea { onNew(group) } label: {
                        Image(systemName: "plus")
                            .foregroundStyle(colors.onSurfaceMuted)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(Text(k: "New note in \(groupLabel(group))"))
                }
            }
            .accessibilityElement(children: .combine)
            .padding(.horizontal, Tokens.Spacing.s1)
            VStack(spacing: Tokens.Spacing.s2) {
                ForEach(rows) { row in
                    card(row)
                }
            }
            .padding(2)
        }
        .padding(Tokens.Spacing.s2)
        .frame(width: columnWidth)
        .frame(minHeight: 120, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(colors.surfaceSunken))
        .overlay {
            if isTarget {
                RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(colors.accent, lineWidth: 2)
            }
        }
        .background(GeometryReader { proxy in
            Color.clear.preference(key: BaseFramesKey.self, value: ["column:" + group: proxy.frame(in: .named("board"))])
        })
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: groupLabel(group)))
    }

    @ViewBuilder
    private func card(_ row: BaseRowInfo) -> some View {
        let lifted = dragging?.path == row.path
        let others = model.groups.filter { $0 != row.group }
        BaseCard(model: model, row: row, groupColumn: model.currentView?.groupBy)
            .opacity(lifted ? 0 : 1)
            .overlay {
                if lifted {
                    // The dashed place the card came from.
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(colors.outline, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.surface))
                }
            }
            .background(GeometryReader { proxy in
                Color.clear.preference(key: BaseFramesKey.self, value: ["card:" + row.path: proxy.frame(in: .named("board"))])
            })
            .contentShape(Rectangle())
            .onTapGesture { onOpenNote(row.path) }
            // Hold and drag moves the card (Views A4); VoiceOver has "Move to" actions.
            .gesture(dragGesture(row), including: model.result.readOnly ? .none : .all)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("base.card")
            .accessibilityActions {
                if !model.result.readOnly {
                    ForEach(others, id: \.self) { group in
                        Button { model.move(row.path, toGroup: group) } label: { // ink-native: VoiceOver custom actions are read from Button views themselves
                            Text(k: "Move to \(groupLabel(group))")
                        }
                    }
                }
            }
    }

    private func dragGesture(_ row: BaseRowInfo) -> some Gesture {
        LongPressGesture(minimumDuration: 0.3)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("board")))
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if dragging == nil {
                    let frame = frames["card:" + row.path] ?? .zero
                    let start = drag?.startLocation ?? CGPoint(x: frame.midX, y: frame.midY)
                    grab = CGSize(width: start.x - frame.minX, height: start.y - frame.minY)
                    location = start
                    withInkAnimation(Tokens.Motion.popover) { dragging = row }
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }
                if let drag { location = drag.location }
            }
            .onEnded { _ in
                let destination = target
                if let destination, destination != row.group {
                    model.move(row.path, toGroup: destination)
                }
                withInkAnimation(Tokens.Motion.popover) { dragging = nil }
                pill = nil
            }
    }
}
