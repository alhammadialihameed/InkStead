// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct LumenTagReport {
    let matched: Int
    let pending, changed, locked, failed: [String]
    var canRemove: Bool { matched > 0 && !pending.isEmpty }

    static func scan(_ backend: LibraryBackend, tag: String, nested: Bool, preview: Bool) throws -> Self {
        #if canImport(InksteadCore)
        if let core = backend as? CoreLibraryBackend {
            let report = try core.library.removeTagEverywhere(tag: tag, includeSubtags: nested, preview: preview)
            return Self(matched: Int(report.matched), pending: report.pending, changed: report.changed,
                        locked: report.locked, failed: report.failed)
        }
        #endif
        throw LumenReadError.unavailable
    }
}

struct LumenTagRemoval: View {
    let tag: String
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var nested = false
    @State private var applying = false
    @State private var outcome: Result<LumenTagReport, Error>?
    private let tr = LumenKnowledgeStrings.tr

    var body: some View {
        NavigationStack {
            List {
                Text(verbatim: "#" + tag).font(.headline)
                if let outcome {
                    switch outcome {
                    case .success(let report):
                        summary(report)
                        paths(report.changed, title: tr("Changed"))
                        paths(report.locked, title: tr("Locked"))
                        paths(report.failed, title: tr("Failed"))
                    case .failure(let error): Text(verbatim: error.userMessage)
                    }
                } else if applying {
                    ProgressView()
                } else {
                    InkToggle(isOn: $nested) { Text(verbatim: tr("Include nested tags")) }
                        .accessibilityIdentifier("tags.includeNested")
                    let scope = nested
                    LumenLibraryRead(load: { try LumenTagReport.scan($0, tag: tag, nested: scope, preview: true) }) { report in
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                            summary(report)
                            InkButton(variant: .danger, role: .destructive) { applying = true } label: {
                                Text(verbatim: tr("Remove tag"))
                            }
                            .disabled(!report.canRemove)
                            .accessibilityIdentifier("tags.confirmRemoval")
                        }
                        ForEach(report.pending, id: \.self) { path in
                            Text(verbatim: path).font(.subheadline)
                        }
                        paths(report.locked, title: tr("Locked"))
                        paths(report.failed, title: tr("Failed"))
                    }
                    .id(scope)
                }
            }
            .navigationTitle(Text(verbatim: tr("Remove tag")))
            .toolbar {
                InkBarButton { dismiss() } label: { Text(verbatim: LumenTodayStrings.tr("Done")) }
                    .disabled(applying)
            }
        }
        .interactiveDismissDisabled(applying)
        .task(id: applying) {
            guard applying, !Task.isCancelled, let backend = store.backend else { return }
            let access = LumenAccess(store)
            guard !access.locked else { return }
            let scope = nested, name = tag
            let result = await Task.detached {
                Result { try LumenTagReport.scan(backend, tag: name, nested: scope, preview: false) }
            }.value
            if store.backend === backend { store.changed() }
            guard !Task.isCancelled, access == LumenAccess(store) else { return }
            outcome = result
            applying = false
        }
    }

    private func summary(_ report: LumenTagReport) -> some View {
        let label = outcome == nil
            ? tr("Matching notes: \(L10n.number(report.pending.count))")
            : tr("Changed notes: \(L10n.number(report.changed.count))")
        return Text(verbatim: label)
            .accessibilityIdentifier(outcome == nil ? "tags.preview" : "tags.outcome")
    }

    @ViewBuilder private func paths(_ paths: [String], title: String) -> some View {
        if !paths.isEmpty {
            Section {
                ForEach(paths, id: \.self) { path in Text(verbatim: path) }
            } header: { Text(verbatim: title) }
        }
    }
}
