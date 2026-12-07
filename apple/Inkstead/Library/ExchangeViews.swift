// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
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
    /// The export that is running; Cancel forgets it, so its files are not
    /// offered when it ends. An import can't stop halfway.
    private var exporting: UUID?
    var canCancel: Bool { exporting != nil }
    var picking: Picking?
    var share: SharedFiles?
    var report: ImportReport?
    var showingEncryptedExport = false
    var encryptedImport: PendingEncryptedImport?
    /// Where a pick from `picking` goes, and what it is; kept after the
    /// picker clears `picking`.
    private var parent = ""
    private var pending = Picking.archive

    nonisolated static func contentTypes(_ kind: Picking) -> [UTType] {
        switch kind {
        case .vault, .niman: [.folder]
        case .archive: [.zip] + ["age"].compactMap { UTType(filenameExtension: $0) }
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

    /// `withHistory`: each note's history goes along (Settings › Backup and
    /// export › Export the whole library, flow 8).
    func export(_ path: String, as format: ExportFormat, withHistory: Bool = false, store: LibraryStore) {
        guard let backend = store.backend as? ExchangeBackend, busy == nil else { return }
        busy = "Exporting…"
        let token = UUID()
        exporting = token
        Task {
            let result: Result<[URL], Error> = await Task.detached(priority: .userInitiated) {
                do {
                    let dir = FileManager.default.temporaryDirectory
                        .appendingPathComponent("export-\(UUID().uuidString)", isDirectory: true)
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let files = try backend.export(path, as: format, to: dir.path(percentEncoded: false), dpi: 300, withHistory: withHistory)
                    return .success(files.map { URL(fileURLWithPath: $0) })
                } catch {
                    return .failure(error)
                }
            }.value
            // Cancelled: the files are left in the temporary folder, unused.
            guard exporting == token else { return }
            exporting = nil
            busy = nil
            switch result {
            case .success(let urls): share = SharedFiles(urls: urls)
            case .failure(let error): store.errorMessage = error.localizedDescription
            }
        }
    }

    /// Exports the whole library as a password-encrypted `.zip.age` archive
    /// (flow 8) and opens the share sheet when App Lock allows it.
    func exportEncrypted(withHistory: Bool = true, password: String, store: LibraryStore) {
        guard AppLockController.shared.allowsSensitiveUI,
              let backend = store.backend as? ExchangeBackend,
              busy == nil else { return }
        if let invalid = EncryptedArchiveHelper.validate(password: password, confirmation: password) {
            store.errorMessage = invalid.message
            return
        }
        busy = "Exporting…"
        let token = UUID()
        exporting = token
        Task {
            let result: Result<[URL], Error> = await Task.detached(priority: .userInitiated) {
                do {
                    let dir = FileManager.default.temporaryDirectory
                        .appendingPathComponent("export-\(UUID().uuidString)", isDirectory: true)
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let file = try backend.exportEncryptedLibrary(
                        to: dir.path(percentEncoded: false), withHistory: withHistory, password: password
                    )
                    return .success([URL(fileURLWithPath: file)])
                } catch {
                    return .failure(error)
                }
            }.value
            guard exporting == token else { return }
            exporting = nil
            busy = nil
            switch result {
            case .success(let urls):
                guard AppLockController.shared.allowsSensitiveUI else { return }
                share = SharedFiles(urls: urls)
            case .failure(let error):
                store.errorMessage = EncryptionFailure(error).message
            }
        }
    }

    /// Stops waiting for the export: the card goes and nothing is shared.
    func cancel() {
        guard exporting != nil else { return }
        exporting = nil
        busy = nil
    }

    func picked(_ url: URL, store: LibraryStore) {
        guard let backend = store.backend as? ExchangeBackend else { return }
        let parent = parent
        let kind = pending
        if kind == .archive, EncryptedArchiveHelper.isEncryptedArchive(url) {
            encryptedImport = PendingEncryptedImport(url: url, parent: parent)
            return
        }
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
            case .success(let report):
                self.report = report
            case .failure(let error):
                if kind == .archive, EncryptionFailure(error) == .locked {
                    encryptedImport = PendingEncryptedImport(url: url, parent: parent)
                } else {
                    store.errorMessage = error.userMessage
                }
            }
        }
    }

    /// Imports an encrypted `.zip.age` archive with the entered password.
    /// Returns a user-facing error message when the password is wrong or
    /// empty; returns `nil` after a successful import.
    func importEncrypted(_ pending: PendingEncryptedImport, password: String, store: LibraryStore) async -> String? {
        guard let backend = store.backend as? ExchangeBackend else { return nil }
        if password.isEmpty { return EncryptedArchiveHelper.ValidationError.empty.message }
        let url = pending.url
        let parent = pending.parent
        let result: Result<ImportReport, Error> = await Task.detached(priority: .userInitiated) {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return Result {
                try backend.importEncryptedArchive(
                    at: url.path(percentEncoded: false), into: parent, password: password
                )
            }
        }.value
        switch result {
        case .success(let report):
            encryptedImport = nil
            store.changed()
            self.report = report
            return nil
        case .failure(let error):
            switch EncryptionFailure(error) {
            case .wrongPassword: return EncryptionFailure.wrongPassword.message
            case .locked: return EncryptedArchiveHelper.ValidationError.empty.message
            case .weakPassword: return EncryptionFailure.weakPassword.message
            case .other(let text): return text
            }
        }
    }
}

struct PendingEncryptedImport: Identifiable {
    let id = UUID()
    let url: URL
    let parent: String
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
            InkMenuButton {
                ForEach(formats) { format in
                    InkMenuItemButton {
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
            // The system's share sheet as UIKit presents it: half a sheet on
            // iPhone, a popover on iPad (not wrapped in a SwiftUI sheet).
            .background(ActivityPresenter(
                item: $controller.share, canPresent: AppLockController.shared.allowsSensitiveUI
            ).accessibilityHidden(true))
            .sheet(item: $controller.report) { report in
                ImportReportView(summary: .make(report)) { controller.report = nil }
                    .environment(store)
                    .inkThemed()
                    .presentationSizing(.form)
            }
            .sheet(isPresented: $controller.showingEncryptedExport) {
                EncryptedExportPasswordSheet { password in
                    controller.showingEncryptedExport = false
                    controller.exportEncrypted(withHistory: true, password: password, store: store)
                } onCancel: {
                    controller.showingEncryptedExport = false
                }
                .inkThemed()
                .presentationSizing(.form)
            }
            .sheet(item: $controller.encryptedImport) { pending in
                EncryptedArchivePasswordSheet(fileName: pending.url.lastPathComponent) { password in
                    await controller.importEncrypted(pending, password: password, store: store)
                } onCancel: {
                    controller.encryptedImport = nil
                }
                .inkThemed()
                .presentationSizing(.form)
            }
            // The host sits behind the screen's content, so the card goes
            // on the window, at the bottom, over the content.
            .background(
                WindowBottomCard(card: controller.busy.map { busy in
                    ExchangeProgress(message: busy, onCancel: controller.canCancel ? { controller.cancel() } : nil)
                })
            )
    }
}

/// Shows `card` at the bottom of this view's window, above everything on
/// it, while it is not nil. It never covers the rest of the screen.
private struct WindowBottomCard<Card: View>: UIViewRepresentable {
    let card: Card?

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let coordinator = context.coordinator
        let card = card.map { AnyView($0.inkThemed()) }
        // After this update: the window is known, and UIKit views are not changed inside one.
        DispatchQueue.main.async {
            guard let card, let window = view.window else {
                coordinator.remove()
                return
            }
            if let host = coordinator.host {
                host.rootView = card
                return
            }
            let host = UIHostingController(rootView: card)
            host.view.backgroundColor = .clear
            host.sizingOptions = .intrinsicContentSize
            host.view.translatesAutoresizingMaskIntoConstraints = false
            window.addSubview(host.view)
            NSLayoutConstraint.activate([
                host.view.centerXAnchor.constraint(equalTo: window.centerXAnchor),
                host.view.bottomAnchor.constraint(equalTo: window.safeAreaLayoutGuide.bottomAnchor),
                host.view.widthAnchor.constraint(lessThanOrEqualTo: window.widthAnchor),
            ])
            coordinator.host = host
            UIAccessibility.post(notification: .layoutChanged, argument: host.view)
        }
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.remove()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    final class Coordinator {
        var host: UIHostingController<AnyView>?

        func remove() {
            host?.view.removeFromSuperview()
            host = nil
        }
    }
}

/// A card at the bottom while an export or import runs. It does not block
/// the screen; an export has Cancel.
private struct ExchangeProgress: View {
    let message: LocalizedStringKey
    let onCancel: (() -> Void)?

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            InkLoader(size: 32)
                .accessibilityHidden(true)
            Text(message)
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onCancel {
                InkButton("Cancel", variant: .quiet, role: .cancel, action: onCancel)
                    .accessibilityIdentifier("exchange.cancel")
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .frame(maxWidth: 420)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l).stroke(colors.outline))
        .padding(Tokens.Spacing.s4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exchange.progress")
    }
}

/// Presents `UIActivityViewController` from UIKit when `item` is set, from
/// the middle of this view as a popover on iPad, and clears `item` when it
/// closes.
private struct ActivityPresenter: UIViewControllerRepresentable {
    @Binding var item: SharedFiles?
    let canPresent: Bool

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.isUserInteractionEnabled = false
        return controller
    }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        guard canPresent, let shared = item, context.coordinator.shown != shared.id,
              host.presentedViewController == nil else { return }
        context.coordinator.shown = shared.id
        let activity = UIActivityViewController(activityItems: shared.urls, applicationActivities: nil)
        activity.completionWithItemsHandler = { _, _, _, _ in
            context.coordinator.shown = nil
            if item?.id == shared.id { item = nil }
        }
        if let popover = activity.popoverPresentationController {
            popover.sourceView = host.view
            popover.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        // After this update, so the presentation is not started inside one.
        DispatchQueue.main.async {
            guard context.coordinator.shown == shared.id else { return }
            guard AppLockController.shared.allowsSensitiveUI, item?.id == shared.id else {
                context.coordinator.shown = nil
                return
            }
            guard host.view.window != nil else { item = nil; context.coordinator.shown = nil; return }
            host.present(activity, animated: true)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var shown: UUID?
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

/// Asks for a password and confirmation before writing an encrypted `.zip.age`
/// library export (flow 8).
struct EncryptedExportPasswordSheet: View {
    let onExport: (String) -> Void
    let onCancel: () -> Void

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .title2) private var badge: CGFloat = 56
    @State private var password = ""
    @State private var confirmation = ""
    @State private var error: String?
    @FocusState private var focused: Field?

    private enum Field { case password, confirmation }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: Tokens.Spacing.s3) {
                        Image(systemName: "lock.doc")
                            .font(.title2)
                            .foregroundStyle(colors.accent)
                            .frame(width: badge, height: badge)
                            .background(Circle().fill(colors.accentContainer))
                        Text("Export as an encrypted .zip.age")
                            .font(.headline)
                            .multilineTextAlignment(.center)
                        Text("Choose a password to protect the exported library. You will need this password to import it later.")
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Tokens.Spacing.s2)
                }
                Section {
                    InkTextField(Text("Password"), text: $password, kind: .password, leftToRight: true)
                        .textContentType(.newPassword)
                        .focused($focused, equals: .password)
                        .submitLabel(.next)
                        .onSubmit { focused = .confirmation }
                        .accessibilityIdentifier("export.encrypted.password")
                    InkTextField(Text("Confirm password"), text: $confirmation, kind: .password, leftToRight: true)
                        .textContentType(.newPassword)
                        .focused($focused, equals: .confirmation)
                        .submitLabel(.done)
                        .onSubmit(submit)
                        .accessibilityIdentifier("export.encrypted.confirm")
                } footer: {
                    if let error {
                        Text(verbatim: error)
                            .foregroundStyle(colors.danger)
                            .accessibilityIdentifier("export.encrypted.error")
                    }
                }
            }
            .navigationTitle(Text("Encrypted export"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel", action: onCancel)
                        .accessibilityIdentifier("export.encrypted.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Export", action: submit)
                        .accessibilityIdentifier("export.encrypted.submit")
                }
            }
            .onAppear { focused = .password }
            .onChange(of: password) { _, _ in error = nil }
            .onChange(of: confirmation) { _, _ in error = nil }
        }
    }

    private func submit() {
        if let invalid = EncryptedArchiveHelper.validate(password: password, confirmation: confirmation) {
            error = invalid.message
            return
        }
        onExport(password)
    }
}

/// Asks for the password of an encrypted `.zip.age` archive before importing it
/// (flow 1 & flow 8). Stays open with an error message when the password is wrong.
struct EncryptedArchivePasswordSheet: View {
    let fileName: String
    var initialError: String? = nil
    let onSubmit: (String) async -> String?
    let onCancel: () -> Void
    var onSkip: (() -> Void)? = nil

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .title2) private var badge: CGFloat = 56
    @State private var password = ""
    @State private var isChecking = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: Tokens.Spacing.s3) {
                        Image(systemName: "lock.fill")
                            .font(.title2)
                            .foregroundStyle(colors.accent)
                            .frame(width: badge, height: badge)
                            .background(Circle().fill(colors.accentContainer))
                        Text("This archive is encrypted")
                            .font(.headline)
                        Text(verbatim: fileName)
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Tokens.Spacing.s2)
                }
                Section {
                    InkTextField(Text("Password"), text: $password, kind: .password, leftToRight: true)
                        .textContentType(.password)
                        .focused($focused)
                        .submitLabel(.go)
                        .onSubmit(submit)
                        .accessibilityIdentifier("import.encrypted.password")
                } footer: {
                    if let error {
                        Text(verbatim: error)
                            .foregroundStyle(colors.danger)
                            .accessibilityIdentifier("import.encrypted.error")
                    }
                }
                if let onSkip {
                    Section {
                        InkButton("I don't know it", variant: .quiet) {
                            onSkip()
                        }
                        .disabled(isChecking)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("import.encrypted.skip")
                    } footer: {
                        Text("Skips this archive and continues importing the rest.")
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
            }
            .navigationTitle(Text("Encrypted archive"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel", action: onCancel)
                        .disabled(isChecking)
                        .accessibilityIdentifier("import.encrypted.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(action: submit) {
                        if isChecking {
                            HStack(spacing: Tokens.Spacing.s2) {
                                ProgressView()
                                Text("Importing…")
                            }
                        } else {
                            Text("Import")
                        }
                    }
                    .disabled(password.isEmpty || isChecking)
                    .accessibilityIdentifier("import.encrypted.submit")
                }
            }
            .onAppear {
                error = initialError
                focused = true
            }
            .onChange(of: password) { _, _ in
                if !password.isEmpty { error = nil }
            }
        }
    }

    private func submit() {
        guard !isChecking else { return }
        if password.isEmpty {
            error = EncryptedArchiveHelper.ValidationError.empty.message
            return
        }
        isChecking = true
        error = nil
        let secret = password
        Task {
            let failure = await onSubmit(secret)
            isChecking = false
            if let failure {
                error = failure
                password = ""
                focused = true
            }
        }
    }
}
