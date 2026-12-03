// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Adding a waiting photo to its note again. The draft goes only when the photo is proven to be on the page.
@MainActor
enum CaptureRetry {
    enum Outcome: Equatable {
        /// The photo is in this notebook now.
        case added(LibraryEntry?)
    }

    /// Adds the waiting photo where it was meant to go: Today's photo into the notebook already made for it, or a new
    /// one; the editor's photo into its notebook. A scan isn't added here: it continues in Scan.
    static func add(_ record: CaptureDraftRecord, library: LibraryBackend, drafts: CaptureDrafts = .shared,
                    open: OpenNotebooks = .shared) throws -> Outcome {
        guard record.libraryID == library.encryptionLibraryID else { throw Failure.otherLibrary }
        guard let file = record.file else { throw Failure.scan }
        let data = try drafts.data(file, in: record.id)
        drafts.beginSaving(record.id)
        do {
            let outcome: Outcome
            switch record.target {
            case .today:
                // The quick note made for it, found by its id (also after a rename or a move); when it's gone, a new one.
                // An older record has only the path: only "not found" there means the note is gone.
                var made = record.madeNotebookID
                if made == nil, let path = record.madeNotebookPath {
                    do {
                        made = try library.item(path).notebookID
                    } catch {
                        if !error.isNotFound { throw error }
                    }
                }
                // Gone (deleted): a new quick note. Any other failure to open it refuses, so no second note is made.
                var exists = false
                if let made {
                    do {
                        _ = try library.openNotebook(id: made)
                        exists = true
                    } catch {
                        if !error.isNotFound { throw error }
                    }
                }
                if let made, exists {
                    guard !open.isOpen(made) else { throw Failure.notebookOpen }
                    try PhotoCapture.add(data, ext: record.ext, toNotebook: made, pageID: nil, library: library)
                    outcome = .added(nil)
                } else {
                    do {
                        outcome = .added(try PhotoCapture.notebook(with: data, ext: record.ext, library: library))
                    } catch PhotoCapture.Failure.photoNotAdded(let entry, let underlying) {
                        try? drafts.setMadeNotebook(entry.path, notebookID: entry.notebookID, for: record.id)
                        throw underlying
                    }
                }
            case .notebook(let id, let pageID):
                // An open editor would write its own copy of the page over the photo at its next save.
                guard !open.isOpen(id) else { throw Failure.notebookOpen }
                try PhotoCapture.add(data, ext: record.ext, toNotebook: id, pageID: pageID, library: library)
                outcome = .added(nil)
            case .scan:
                throw Failure.scan
            }
            drafts.finish(record.id)
            return outcome
        } catch {
            drafts.endSaving(record.id)
            throw error
        }
    }

    enum Failure: LocalizedError {
        case otherLibrary, scan
        /// The notebook is open: adding to it now could be written over by the editor.
        case notebookOpen

        var errorDescription: String? {
            switch self {
            case .notebookOpen: CaptureDraftsL10n.tr("This notebook is open. Close it, then add the photo.")
            case .otherLibrary: CaptureDraftsL10n.tr("This photo belongs to another library. Open that library to add it.")
            case .scan: CaptureDraftsL10n.tr("Continue these pages in Scan.")
            }
        }
    }
}

/// The photos and scans of this library that aren't in a note yet: Add puts a photo where it was meant to go, Remove
/// asks first, because the item isn't in any note. Nothing here goes away on its own.
struct WaitingCapturesSheet: View {
    let library: LibraryBackend
    /// The tests pass their own.
    var store: CaptureDrafts?
    let onAdded: (LibraryEntry?) -> Void

    private var drafts: CaptureDrafts { store ?? .shared }

    @State private var records: [CaptureDraftRecord] = []
    /// Items whose record can't be read: shown, never hidden, with Remove after a question.
    @State private var unreadable: [UUID] = []
    @State private var removing: UUID?
    @State private var problem: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    Text(verbatim: CaptureDraftsL10n.tr("These aren't in a note yet. They stay here until they are, or until you remove them."))
                        .foregroundStyle(colors.onSurfaceMuted)
                    if let problem {
                        Text(verbatim: problem)
                            .foregroundStyle(colors.danger)
                            .accessibilityIdentifier("waiting.problem")
                    }
                    ForEach(records) { record in
                        row(record)
                    }
                    ForEach(unreadable, id: \.self) { id in
                        HStack(spacing: Tokens.Spacing.s3) {
                            Text(verbatim: CaptureDraftsL10n.tr("An item that can't be read"))
                                .foregroundStyle(colors.onSurface)
                            Spacer(minLength: 0)
                            InkButton(variant: .quietDanger) { removing = id } label: {
                                Text(verbatim: CaptureDraftsL10n.tr("Remove"))
                            }
                            .accessibilityIdentifier("waiting.removeUnreadable")
                        }
                    }
                }
                .padding(Tokens.Spacing.s4)
            }
            .background(colors.surface)
            .navigationTitle(Text(verbatim: CaptureDraftsL10n.tr("Waiting photos")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkButton(variant: .quiet) { dismiss() } label: { Text(verbatim: CaptureDraftsL10n.tr("Done")) }
                }
            }
        }
        .onAppear(perform: reload)
        .inkAlert(
            Text(verbatim: CaptureDraftsL10n.tr("Remove this item?")),
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            message: Text(verbatim: removing.map { unreadable.contains($0) } == true
                ? CaptureDraftsL10n.tr("It isn't in any note yet, so this removes the only copy.") + " "
                    + CaptureDraftsL10n.tr("It may belong to another library.")
                : CaptureDraftsL10n.tr("It isn't in any note yet, so this removes the only copy.")),
            actions: [
                InkAlertAction(Text(verbatim: CaptureDraftsL10n.tr("Cancel")), role: .cancel),
                InkAlertAction(Text(verbatim: CaptureDraftsL10n.tr("Remove")), role: .destructive) {
                    if let id = removing { remove(id) }
                },
            ]
        )
    }

    private func row(_ record: CaptureDraftRecord) -> some View {
        HStack(spacing: Tokens.Spacing.s3) {
            preview(record)
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.s))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text(verbatim: title(record)).foregroundStyle(colors.onSurface)
                Text(record.created, format: .dateTime.day().month().hour().minute())
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Spacer(minLength: 0)
            if !record.isScan {
                InkButton(variant: .secondary) { add(record) } label: { Text(verbatim: CaptureDraftsL10n.tr("Add")) }
                    .accessibilityIdentifier("waiting.add")
            }
            InkButton(variant: .quietDanger) { removing = record.id } label: { Text(verbatim: CaptureDraftsL10n.tr("Remove")) }
                .accessibilityIdentifier("waiting.remove")
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func preview(_ record: CaptureDraftRecord) -> some View {
        let file = record.file ?? record.pages.first?.file
        if let file, let data = try? drafts.data(file, in: record.id), let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            colors.surfaceSunken
        }
    }

    private func title(_ record: CaptureDraftRecord) -> String {
        if record.isScan { return CaptureDraftsL10n.format("Scan, %lld pages · continue in Scan", record.pages.count) }
        if record.madeNotebookPath != nil { return CaptureDraftsL10n.tr("Photo for a quick note that was made without it") }
        return CaptureDraftsL10n.tr("Photo")
    }

    private func reload() {
        records = drafts.all(libraryID: library.encryptionLibraryID)
        unreadable = drafts.unreadable()
    }

    private func add(_ record: CaptureDraftRecord) {
        do {
            if case .added(let entry) = try CaptureRetry.add(record, library: library, drafts: drafts) {
                problem = nil
                reload()
                onAdded(entry)
            }
        } catch {
            problem = error.userMessage
            reload()
        }
    }

    private func remove(_ id: UUID) {
        removing = nil
        do {
            try drafts.remove(id)
            problem = nil
        } catch {
            problem = error.userMessage
        }
        reload()
    }
}

extension CaptureDraftsL10n {
    static func format(_ key: String, _ args: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: args)
    }
}
