// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

/// Export and import from the library (M8, SYN-21, SYN-22, ORG-15, ORG-16):
/// the work runs off the main thread, an export ends in the share sheet, an
/// import in the report (flow 1, Report A2).
@MainActor
@Observable
final class ExchangeController {
    enum Picking: Identifiable {
        case archive, vault
        /// Exports of other note apps (ORG-19): an Evernote `.enex`, a
        /// OneNote `.one`, `.onepkg` or `.mht`, Niman's folder of Markdown
        /// notes.
        case evernote, onenote, niman
        var id: Self { self }
    }

    /// What is running, for the progress card.
    private(set) var busy: LocalizedStringKey?
    var picking: Picking?
    var share: SharedFiles?
    var report: ImportReport?
    /// Where a pick from `picking` goes, and what it is; kept after the
    /// picker clears `picking`.
    private var parent = ""
    private var pending = Picking.archive

    static func contentTypes(_ kind: Picking) -> [UTType] {
        switch kind {
        case .vault, .niman: [.folder]
        case .archive: [.zip]
        // The type the system gives the extension; without an app that
        // declares it, a dynamic type that the picker matches by extension.
        case .evernote: ["enex"].compactMap { UTType(filenameExtension: $0) }
        case .onenote: ["one", "onepkg", "mht", "mhtml"].compactMap { UTType(filenameExtension: $0) }
        }
    }

    func pick(_ kind: Picking, into folder: String) {
        parent = folder
        pending = kind
        picking = kind
    }

    func export(_ path: String, as format: ExportFormat, store: LibraryStore) {
        guard let backend = store.backend as? ExchangeBackend, busy == nil else { return }
        busy = "Exporting…"
        Task {
            let result: Result<[URL], Error> = await Task.detached(priority: .userInitiated) {
                do {
                    let dir = FileManager.default.temporaryDirectory
                        .appendingPathComponent("export-\(UUID().uuidString)", isDirectory: true)
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let files = try backend.export(path, as: format, to: dir.path(percentEncoded: false), dpi: 300, withHistory: false)
                    return .success(files.map { URL(fileURLWithPath: $0) })
                } catch {
                    return .failure(error)
                }
            }.value
            busy = nil
            switch result {
            case .success(let urls): share = SharedFiles(urls: urls)
            case .failure(let error): store.errorMessage = error.localizedDescription
            }
        }
    }

    func picked(_ url: URL, store: LibraryStore) {
        guard let backend = store.backend as? ExchangeBackend else { return }
        let parent = parent
        let kind = pending
        busy = "Importing…"
        Task {
            let result: Result<ImportReport, Error> = await Task.detached(priority: .userInitiated) {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let path = url.path(percentEncoded: false)
                    switch kind {
                    case .vault, .niman: return .success(try backend.importFolder(at: path, into: parent))
                    case .archive: return .success(try backend.importArchive(at: path, into: parent))
                    case .evernote, .onenote: return .success(try backend.importAppExport(at: path, into: parent))
                    }
                } catch {
                    return .failure(error)
                }
            }.value
            busy = nil
            store.changed()
            switch result {
            case .success(let report): self.report = report
            case .failure(let error): store.errorMessage = error.localizedDescription
            }
        }
    }
}

struct SharedFiles: Identifiable {
    let urls: [URL]
    let id = UUID()
}

extension ExportFormat {
    var menuTitle: LocalizedStringKey {
        switch self {
        case .pdf: "PDF"
        case .png: "PNG images"
        case .markdown: "Markdown"
        case .zip: ".zip archive"
        }
    }

    var systemImage: String {
        switch self {
        case .pdf: "doc.richtext"
        case .png: "photo.on.rectangle"
        case .markdown: "doc.plaintext"
        case .zip: "doc.zipper"
        }
    }
}

/// "Export" with the formats of the item, for context menus and the
/// editor's More menu.
struct ExportMenu: View {
    let path: String
    let kind: EntryKind
    let controller: ExchangeController
    /// Runs first, to save edits still in the editor.
    var beforeExport: () -> Void = {}

    @Environment(LibraryStore.self) private var store

    var body: some View {
        let formats = ExportFormat.formats(for: kind)
        if !formats.isEmpty, store.backend is ExchangeBackend {
            Menu {
                ForEach(formats) { format in
                    Button {
                        beforeExport()
                        controller.export(path, as: format, store: store)
                    } label: {
                        Label(format.menuTitle, systemImage: format.systemImage)
                    }
                    .accessibilityIdentifier("export.\(format.rawValue)")
                }
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            }
            .accessibilityIdentifier("item.export")
        }
    }
}

/// The progress card, share sheet and report of a controller. The screen
/// presents the picker itself (see `FolderScreen`), since SwiftUI shows only
/// one fileImporter per screen.
struct ExchangeHost: View {
    @Bindable var controller: ExchangeController

    @Environment(LibraryStore.self) private var store

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .sheet(item: $controller.share) { shared in
                ShareSheet(items: shared.urls)
                    .ignoresSafeArea()
            }
            .sheet(item: $controller.report) { report in
                ImportReportSheet(report: report)
                    .environment(store)
                    .inkThemed()
            }
            .overlay {
                if let busy = controller.busy {
                    ExchangeProgress(message: busy)
                }
            }
    }
}

/// A small card while an export or import runs.
private struct ExchangeProgress: View {
    let message: LocalizedStringKey

    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            colors.scrim.opacity(0.4).ignoresSafeArea()
            HStack(spacing: Tokens.Spacing.s3) {
                InkLoader(size: 32)
                Text(message)
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
            }
            .padding(.horizontal, Tokens.Spacing.s6)
            .padding(.vertical, Tokens.Spacing.s4)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.l).fill(colors.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l).stroke(colors.outline))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("exchange.progress")
    }
}

/// The import report (ORG-15 step 7, ORG-16 step 8): what came in, and the
/// things that need a look.
struct ImportReportSheet: View {
    let report: ImportReport

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var savedReport: SharedFiles?

    private var folderName: String { LibraryPath.lastComponent(report.folder) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                    header
                    stats
                    findings
                }
                .padding(Tokens.Spacing.s6)
            }
            actions
        }
        .background(colors.surface)
        .presentationDetents([.large])
        .sheet(item: $savedReport) { shared in
            ShareSheet(items: shared.urls).ignoresSafeArea()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(alignment: .top) {
                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.title)
                    .foregroundStyle(colors.accent)
                    .accessibilityHidden(true)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                }
                .accessibilityLabel(Text("Close"))
                .accessibilityIdentifier("report.close")
            }
            Text("\(folderName) is in your library")
                .font(.reading(.title2, weight: .semibold))
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("report.title")
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
        }
    }

    private var subtitle: LocalizedStringKey {
        let folder = report.folder
        switch report.source {
        case .obsidian: return "Imported from an Obsidian vault into the folder \(folder)."
        case .inkstead: return "Imported from an Inkstead export into the folder \(folder)."
        case .folder: return "Imported into the folder \(folder)."
        case .evernote: return "Imported from Evernote into the folder \(folder)."
        case .onenote: return "Imported from OneNote into the folder \(folder)."
        }
    }

    private var stats: some View {
        var tiles: [(Int, LocalizedStringKey)] = [(report.notes, "Notes")]
        if report.notebooks > 0 { tiles.append((report.notebooks, "Notebooks")) }
        tiles.append((report.files, "Pictures and files"))
        if report.relinked > 0 { tiles.append((report.relinked, "Links updated")) }
        return LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 104), spacing: Tokens.Spacing.s3, alignment: .top)],
            alignment: .leading,
            spacing: Tokens.Spacing.s3
        ) {
            statTiles(tiles)
        }
    }

    private func statTiles(_ tiles: [(Int, LocalizedStringKey)]) -> some View {
        ForEach(Array(tiles.enumerated()), id: \.offset) { _, tile in
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text(tile.0, format: .number)
                    .font(.system(.title, design: .rounded).weight(.bold))
                    .foregroundStyle(colors.onSurface)
                    .contentTransition(.numericText())
                Text(tile.1)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
            .padding(Tokens.Spacing.s4)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surfaceSunken))
            .accessibilityElement(children: .combine)
        }
    }

    private var findings: some View {
        let list = ImportFinding.list(report)
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            if list.isEmpty {
                Label("Everything came over. Nothing needs a look.", systemImage: "checkmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            } else {
                Text("Things to look at")
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(list) { finding in
                        FindingRow(finding: finding)
                        if finding.id != list.last?.id {
                            Rectangle().fill(colors.outline).frame(height: 1)
                        }
                    }
                }
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m).stroke(colors.outline))
            }
        }
    }

    private var actions: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Button("Save full report") { saveReport() }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("report.save")
            Spacer()
            Button("Show in library") {
                store.folderRequest = report.folder
                dismiss()
            }
            .buttonStyle(.inkProminent)
            .tint(colors.accent)
            .accessibilityIdentifier("report.show")
        }
        .controlSize(.large)
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s3)
        .background(colors.surface)
        .overlay(alignment: .top) { Rectangle().fill(colors.outline).frame(height: 1) }
    }

    /// The report as a text file, every finding with its entries.
    private func saveReport() {
        var lines = [L10n.tr("\(folderName) is in your library"), ""]
        lines.append("\(L10n.tr("Notes")): \(report.notes)")
        lines.append("\(L10n.tr("Notebooks")): \(report.notebooks)")
        lines.append("\(L10n.tr("Pictures and files")): \(report.files)")
        lines.append("\(L10n.tr("Links updated")): \(report.relinked)")
        for finding in ImportFinding.list(report) {
            lines.append("")
            lines.append(L10n.tr(finding.titleText))
            lines.append(contentsOf: finding.entries.map { "  \($0)" })
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(L10n.tr("Import report") + " " + folderName + ".txt")
        do {
            try Data(lines.joined(separator: "\n").utf8).write(to: url)
            savedReport = SharedFiles(urls: [url])
        } catch {
            store.errorMessage = error.localizedDescription
        }
    }
}

/// One group of issues in the report.
struct ImportFinding: Identifiable {
    let id: String
    let icon: String
    /// The title as a localization key with the count in it.
    let titleText: String.LocalizationValue
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    /// The entries, as lines for the saved report and the first few rows.
    let entries: [String]

    static func list(_ report: ImportReport) -> [ImportFinding] {
        func issues(_ kind: ImportIssueKind) -> [ImportIssue] { report.issues.filter { $0.kind == kind } }
        var out: [ImportFinding] = []
        let links = issues(.unresolvedLink)
        if report.unresolvedLinks > 0 {
            let n = report.unresolvedLinks
            out.append(ImportFinding(
                id: "links", icon: "link.badge.plus",
                titleText: "Links that reach nothing: \(n)", title: "Links that reach nothing: \(n)",
                detail: "They pointed at notes or files that were not in the import. Tapping one creates the note.",
                entries: links.map { "\($0.path): \($0.detail)" }
            ))
        }
        let unsafe = issues(.unsafePath)
        if !unsafe.isEmpty {
            let n = unsafe.count
            out.append(ImportFinding(
                id: "unsafe", icon: "exclamationmark.shield",
                titleText: "Left out for safety: \(n)", title: "Left out for safety: \(n)",
                detail: "Their path pointed outside the folder, or they were links to other places on the device.",
                entries: unsafe.map(\.path)
            ))
        }
        let locked = issues(.encrypted)
        if !locked.isEmpty {
            let n = locked.count
            out.append(ImportFinding(
                id: "encrypted", icon: "lock",
                titleText: "Protected with a password: \(n)", title: "Protected with a password: \(n)",
                // A OneNote section is unlocked in OneNote, not unzipped.
                detail: report.source == .onenote
                    ? "Remove the password in OneNote (Review, Password), then export the section again."
                    : "Unzip them with the password in another app, then import the folder.",
                entries: locked.map(\.path)
            ))
        }
        let unreadable = issues(.unreadable)
        if !unreadable.isEmpty {
            let n = unreadable.count
            out.append(ImportFinding(
                id: "unreadable", icon: "exclamationmark.triangle",
                titleText: "Could not be read: \(n)", title: "Could not be read: \(n)",
                detail: "The files may be damaged or still downloading.",
                entries: unreadable.map(\.path)
            ))
        }
        let encryptedText = issues(.encryptedText)
        if !encryptedText.isEmpty {
            let n = encryptedText.count
            out.append(ImportFinding(
                id: "encryptedText", icon: "lock",
                titleText: "Encrypted text left out: \(n)", title: "Encrypted text left out: \(n)",
                detail: "Decrypt the text in Evernote and export the note again to bring it over.",
                entries: encryptedText.map(\.path)
            ))
        }
        let missing = issues(.missingAttachment)
        if !missing.isEmpty {
            let n = missing.count
            out.append(ImportFinding(
                id: "missing", icon: "photo.badge.exclamationmark",
                titleText: "Pictures or files missing from the export: \(n)", title: "Pictures or files missing from the export: \(n)",
                detail: "The note showed them, but the export did not contain them.",
                entries: missing.map(\.path)
            ))
        }
        let unsupported = issues(.unsupported)
        if !unsupported.isEmpty {
            let n = unsupported.count
            out.append(ImportFinding(
                id: "unsupported", icon: "square.dashed",
                titleText: "Embedded content left out: \(n)", title: "Embedded content left out: \(n)",
                detail: "Frames and embedded objects do not come over. The rest of the note does.",
                entries: unsupported.map { "\($0.path): \($0.detail)" }
            ))
        }
        let appLinks = issues(.appLink)
        if !appLinks.isEmpty {
            let n = appLinks.count
            out.append(ImportFinding(
                id: "appLinks", icon: "link",
                titleText: "Links to notes outside the export: \(n)", title: "Links to notes outside the export: \(n)",
                detail: "They still open the other app. Export those notes too to link them here.",
                entries: appLinks.map { "\($0.path): \($0.detail)" }
            ))
        }
        if !issues(.appSettings).isEmpty {
            out.append(ImportFinding(
                id: "settings", icon: "gearshape",
                titleText: "Settings of the other app stay there", title: "Settings of the other app stay there",
                detail: "Inkstead keeps its own settings, so .obsidian and .inkstead were not copied.",
                entries: issues(.appSettings).map(\.path)
            ))
        }
        if !issues(.trash).isEmpty {
            out.append(ImportFinding(
                id: "trash", icon: "trash",
                titleText: "Obsidian's trash was left out", title: "Obsidian's trash was left out",
                detail: "Notes you deleted in Obsidian stay deleted.",
                entries: []
            ))
        }
        if !report.plugins.isEmpty {
            let names = report.plugins.joined(separator: ", ")
            out.append(ImportFinding(
                id: "plugins", icon: "puzzlepiece.extension",
                titleText: "Plugins Inkstead does not run", title: "Plugins Inkstead does not run",
                detail: "\(names). Their blocks show as plain text or code.",
                entries: report.plugins
            ))
        }
        return out
    }
}

private struct FindingRow: View {
    let finding: ImportFinding

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Image(systemName: finding.icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.warning)
                .frame(width: 32, height: 32)
                .background(Circle().fill(colors.warningContainer))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text(finding.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                Text(finding.detail)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
                // The plugin names are already in the detail line.
                ForEach(finding.id == "plugins" ? [] : Array(finding.entries.prefix(3)), id: \.self) { entry in
                    Text(verbatim: entry)
                        .font(.footnote.monospaced())
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Tokens.Spacing.s4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("report.finding.\(finding.id)")
    }
}
