// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(InksteadCore)
import InksteadCore
import SwiftUI

struct ImportHistoryPage {
    static let size = 10
    private(set) var rows: [InksteadCore.ImportRun] = []
    private(set) var hasMore = false

    mutating func append(_ page: [InksteadCore.ImportRun]) {
        hasMore = page.count > Self.size
        // A new import can shift the offset while the picker is open.
        var seen = Set(rows.map(\.id))
        rows += page.prefix(Self.size).filter { seen.insert($0.id).inserted }
    }

    static func allowsUndo(_ state: String) -> Bool {
        ["complete", "interrupted", "undoing"].contains(state)
    }
}

private typealias Words = LumenImportStrings

struct ImportHistoryView: View {
    let library: InkLibrary
    /// The library's revision: a finished import or an undo reads the first page again. The view keeps its
    /// identity across revisions, so a report open in its sheet stays open while its undo changes the library.
    var revision = 0
    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme
    @State private var history = ImportHistoryPage()
    @State private var loading = false
    @State private var failed = false
    @State private var selected: Selection?
    @State private var generation = 0

    private struct Selection: Identifiable { let id: String }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(verbatim: Words.tr("Earlier imports")).font(.headline).accessibilityAddTraits(.isHeader)
            Text(verbatim: Words.tr("History is kept on this device only."))
                .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
            ForEach(history.rows, id: \.id) { run in
                InkTapArea { selected = Selection(id: run.id) } label: {
                    HStack {
                        let kind = LumenImportArt.history(run.source)
                        LumenSettingsTile(kind.0, hue: kind.1)
                        RunHeading(run: run)
                        Spacer()
                        Image(systemName: "chevron.forward").accessibilityHidden(true)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityElement(children: .combine)
                }
                .accessibilityIdentifier("import.history.report")
            }
            if loading {
                ProgressView()
            } else if failed {
                Text(verbatim: Words.tr("Could not load imports. Reopen the library and try again."))
                InkButton(Words.tr("Try again"), variant: .secondary) { Task { await load() } }
            } else if history.hasMore {
                InkButton(Words.tr("Show older imports"), variant: .secondary) { Task { await load() } }
            } else if history.rows.isEmpty {
                Text(verbatim: Words.tr("No imports yet")).foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .task(id: revision) {
            generation += 1
            history = ImportHistoryPage()
            loading = false
            await load()
        }
        .sheet(item: $selected) { selection in
            PastImportReport(library: library, id: selection.id) { updated in
                history.replace(updated)
            }
            .inkThemed()
        }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        let started = generation
        let offset = UInt32(history.rows.count)
        let limit = UInt32(ImportHistoryPage.size + 1)
        do {
            let page = try await Task.detached { [library] in
                try library.listImportRuns(offset: offset, limit: limit)
            }.value
            // A newer revision started over meanwhile: this page belongs to the old list.
            guard started == generation else { return }
            history.append(page)
            failed = false
        } catch {
            guard started == generation else { return }
            failed = true
        }
        loading = false
    }
}

private extension ImportHistoryPage {
    mutating func replace(_ run: InksteadCore.ImportRun) {
        if let index = rows.firstIndex(where: { $0.id == run.id }) { rows[index] = run }
    }
}

private struct RunHeading: View {
    let run: InksteadCore.ImportRun
    var showCounts = true
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: showCounts ? .leading : .center, spacing: 5) {
            Text(verbatim: Words.tr(ImportHistoryLabels.source(run.source))).font(.headline)
            Text(verbatim: Date(timeIntervalSince1970: Double(run.startedMs) / 1000)
                .formatted(.dateTime.day().month().year().hour().minute().locale(AppSettings.shared.locale)))
                .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
            Text(verbatim: Words.tr(ImportHistoryLabels.state(run.state))).font(.subheadline.weight(.medium))
            if showCounts {
                let counts = [(Words.tr("Notes"), run.notes), (Words.tr("Notebooks"), run.notebooks),
                              (Words.tr("Files"), run.files), (Words.tr("Issues"), run.issueCount)]
                    .filter { $0.1 > 0 }
                if !counts.isEmpty {
                    Text(verbatim: counts.map { $0.0 + " " + L10n.number(Int($0.1)) }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct PastImportReport: View {
    let library: InkLibrary
    let id: String
    let update: (InksteadCore.ImportRun) -> Void
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var report: ImportRunReport?
    @State private var preview: ImportUndo?
    @State private var result: ImportUndo?
    @State private var busy = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    if let failure {
                        Text(verbatim: failure)
                        InkButton(Words.tr("Try again"), variant: .secondary) { Task { await perform(.read) } }
                    }
                    if let preview {
                        undoCard(preview.decisions, previewing: true, warning: preview.otherDevices)
                        Text(verbatim: Words.tr("Folders stay. Items are checked again before moving."))
                        InkButton(variant: .danger, role: .destructive) { Task { await perform(.confirm) } } label: {
                            Text(verbatim: Words.tr("Move to Trash"))
                        }
                        .disabled(preview.moved == 0)
                        .accessibilityIdentifier("import.history.confirm")
                        InkButton(Words.tr("Cancel"), variant: .secondary) { self.preview = nil }
                    } else {
                        if let result {
                            undoCard(result.decisions, previewing: false, warning: result.otherDevices)
                                .accessibilityElement(children: .contain)
                                .accessibilityIdentifier("import.history.result")
                        }
                        if let report { details(report) }
                    }
                    if busy { ProgressView().frame(maxWidth: .infinity) }
                }
                .disabled(busy)
                .padding()
            }
            .id(preview != nil)
            .background(colors.surfaceRaised)
            .navigationTitle(Text("Import report"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Done") { dismiss() }
                        .disabled(busy)
                        .accessibilityIdentifier("import.history.done")
                }
            }
        }
        .interactiveDismissDisabled(busy)
        .task { await perform(.read) }
    }

    @ViewBuilder private func details(_ report: ImportRunReport) -> some View {
        let run = report.run
        VStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: run.state == "complete" ? "checkmark.circle.fill" : "clock.arrow.circlepath")
                .font(.largeTitle).foregroundStyle(colors.accent).accessibilityHidden(true)
            RunHeading(run: run, showCounts: false)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding()
        .background { DottedPaper(dot: colors.outline, spacing: 22) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("import.history.heading")
        if run.notes > 0 || run.notebooks > 0 || run.files > 0 ||
            [report.folders, report.pages, report.images, report.strokes, report.texts, report.relinked,
             report.unresolvedLinks].contains(where: { $0 > 0 }) {
            card("Import details") {
                count("Notes", run.notes)
                count("Notebooks", run.notebooks)
                count("Files", run.files)
                count("Folders", report.folders)
                count("Pages", report.pages)
                count("Images", report.images)
                count("Strokes", report.strokes)
                count("Text blocks", report.texts)
                count("Links repaired", report.relinked)
                count("Links without a target", report.unresolvedLinks)
            }
        }
        if result == nil, !report.outcomes.isEmpty || run.state == "undone" {
            undoCard(report.outcomes, previous: true)
        }
        if result == nil, failure == nil, ImportHistoryPage.allowsUndo(run.state) {
            InkButton(Words.tr("Review undo"), variant: .secondary) { Task { await perform(.preview) } }
                .accessibilityIdentifier("import.history.preview")
        }
        if report.issues.values.contains(where: { $0 > 0 }) {
            card("Issues") {
                ForEach(report.issues.keys.filter { (report.issues[$0] ?? 0) > 0 }.sorted(), id: \.self) { key in
                    if let format = NotebookImportReport.issueKey(key), let number = report.issues[key] {
                        Text(verbatim: NotebookImportL10n.format(format, Int(number)))
                    } else {
                        count(ImportHistoryLabels.issue(key), report.issues[key])
                    }
                }
            }
        }
    }

    private func undoCard(_ values: [String: UInt32], previewing: Bool = false,
                          warning: Bool = false, previous: Bool = false) -> some View {
        card(previewing ? "Undo this import?" : previous ? "Previous undo" : "Undo result") {
            count(previewing ? "Eligible for Trash" : "Moved to Trash", values["moved"])
            count("Changed since import", values["changed"])
            count("In use", values["used"])
            count("Could not be verified", values["uncertain"])
            count("No longer found", values["missing"])
            count("Changed during undo. Check Trash for these items.", values["changed_in_trash"])
            if warning {
                Label(Words.tr("Other devices may have offline links to these items that have not synced yet."),
                      systemImage: "exclamationmark.triangle")
            }
        }
    }

    private func card(_ key: String.LocalizationValue, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(verbatim: Words.tr(key)).font(.headline).accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding()
        .background(scheme == .light ? colors.surfaceSunken : colors.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder private func count(_ key: String.LocalizationValue, _ number: UInt32?) -> some View {
        if (number ?? 0) > 0 {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: Words.tr(key))
                Spacer()
                Text(verbatim: (number ?? 0).formatted(.number.locale(AppSettings.shared.locale)))
                    .monospacedDigit().fixedSize()
            }
            .accessibilityElement(children: .combine)
        }
    }

    private enum Action { case read, preview, confirm }

    private func perform(_ action: Action) async {
        guard !busy else { return }
        if action != .read {
            guard let report, ImportHistoryPage.allowsUndo(report.run.state), result == nil,
                  (action == .confirm) == (preview != nil) else { return }
            if action == .confirm, preview?.moved == 0 { return }
        }
        busy = true
        failure = nil
        defer { busy = false }
        do {
            if action == .preview {
                preview = try await Task.detached { [library, id] in try library.previewImportUndo(id: id) }.value
                return
            }
            if action == .confirm {
                defer { store.changed() }
                result = try await Task.detached { [library, id] in try library.undoImport(id: id) }.value
                preview = nil
            }
            let fresh = try await Task.detached { [library, id] in try library.importRunReport(id: id) }.value
            report = fresh
            update(fresh.run)
        } catch {
            preview = nil
            if case InksteadError.ImportUndoUnavailable = error {
                failure = error.userMessage
            } else if action == .confirm && result == nil {
                failure = Words.tr("Could not finish undo. Reopen the report to check what changed.")
            } else {
                failure = Words.tr("Could not load imports. Reopen the library and try again.")
            }
        }
    }
}

extension ImportUndo {
    var decisions: [String: UInt32] {
        ["moved": moved, "changed": changed, "missing": missing, "used": used,
         "uncertain": uncertain, "changed_in_trash": changedInTrash]
    }
}
#endif
