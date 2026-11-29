// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

/// Settings › Library location (M8): where the library is, opening or
/// making one in a folder of iCloud Drive, Google Drive, OneDrive or another
/// provider, and going back to the library on this iPad.
struct LibraryLocationView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    private enum Purpose { case open, new }

    @State private var purpose: Purpose?
    @State private var isPicking = false
    @State private var parent: URL?
    @State private var isNaming = false
    @State private var newName = "Inkstead"
    @State private var confirming: LibraryFolder?
    @State private var failure: String?
    /// The folder the picker gave no access to (flow 11, Library A4).
    @State private var denied: String?

    private static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    static var onThisDevice: String { isPad ? L10n.tr("On this iPad") : L10n.tr("On this iPhone") }
    private static var useThisDevice: String {
        isPad ? L10n.tr("Use the library on this iPad") : L10n.tr("Use the library on this iPhone")
    }
    private static var staysHere: String {
        isPad ? L10n.tr("The library on this iPad stays as it is. You can switch back here.")
            : L10n.tr("The library on this iPhone stays as it is. You can switch back here.")
    }

    var body: some View {
        Form {
            Section {
                place
                if store.folderUnreachable {
                    deniedCard(LibraryPlace.folder?.name ?? "")
                }
                if let info = store.cloudFolderInfo {
                    HStack {
                        Text(verbatim: statusText(info))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityIdentifier("location.status")
                        Spacer()
                        InkButton("Check now", variant: .quiet) { store.checkFolderNow() }
                            .accessibilityIdentifier("location.checkNow")
                    }
                }
            } header: {
                Text("Your library is")
            }

            Section {
                InkButton(variant: .quiet) {
                    pick(.open)
                } label: {
                    Label("Open a library in a folder…", systemImage: "folder")
                }
                .accessibilityIdentifier("location.open")
                InkButton(variant: .quiet) {
                    pick(.new)
                } label: {
                    Label("New library in a folder…", systemImage: "folder.badge.plus")
                }
                .accessibilityIdentifier("location.new")
                if LibraryPlace.folder != nil {
                    InkButton(variant: .quiet) {
                        store.switchLibrary(to: nil)
                    } label: {
                        Label {
                            Text(verbatim: Self.useThisDevice)
                        } icon: {
                            Image(systemName: DeviceName.symbol)
                        }
                    }
                    .accessibilityIdentifier("location.device")
                }
            } footer: {
                Text("Other devices open the same folder to share this library. Edits from each device are merged; when a file was changed in two places, both versions are kept.")
            }

            if let denied {
                Section { deniedCard(denied) }
            } else if let failure {
                Section {
                    Text(verbatim: failure)
                        .foregroundStyle(colors.danger)
                }
            }
        }
        .navigationTitle(Text("Library location"))
        .onAppear {
            // UI tests: the card a folder without access shows (flow 11, StatesTasksToolsUITests).
            if STLTestState.isOn(.folderDenied), denied == nil { denied = "Obsidian vault" }
        }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder]) { result in
            picked(result)
        }
        // The Dialog element with its Text field.
        .inkAlert(
            Text("New library"),
            isPresented: $isNaming,
            message: Text("Inkstead makes a folder with this name for the library."),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel) { parent = nil },
                InkAlertAction(Text("Create"), isEnabled: !newName.trimmingCharacters(in: .whitespaces).isEmpty) { createLibrary() },
            ],
            field: AnyView(InkTextField(Text("Name"), text: $newName).accessibilityIdentifier("location.newName"))
        )
        .inkAlert(
            Text("Open this library?"),
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            message: Text(verbatim: Self.staysHere),
            actions: openActions(confirming)
        )
    }

    private var place: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: LibraryStore.isInFolder ? (LibraryPlace.folder?.provider != nil ? "icloud" : "folder") : DeviceName.symbol)
                .font(.title3)
                .foregroundStyle(colors.accent)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if LibraryStore.isInFolder, let folder = LibraryPlace.folder {
                    Text(verbatim: folder.name)
                        .font(.body.weight(.semibold))
                    if let provider = folder.provider {
                        Text(verbatim: provider)
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                } else {
                    Text(verbatim: Self.onThisDevice)
                        .font(.body.weight(.semibold))
                    (Self.isPad ? Text("Files shows it under On My iPad › Inkstead.") : Text("Files shows it under On My iPhone › Inkstead."))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("location.place")
    }

    private func statusText(_ info: CloudFolderInfo) -> String {
        if !info.waiting.isEmpty {
            return L10n.tr("Changes to check: \(info.waiting.count)")
        }
        if !info.notLocal.isEmpty {
            let provider = LibraryPlace.folder?.provider ?? L10n.tr("the provider")
            return L10n.tr("Files still to come from \(provider): \(info.notLocal.count)")
        }
        return L10n.tr("Up to date")
    }

    private func pick(_ purpose: Purpose) {
        self.purpose = purpose
        failure = nil
        denied = nil
        isPicking = true
    }

    /// The folder can't be opened: what happened, how to give access, and
    /// the picker again (flow 11, Library A4).
    private func deniedCard(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: L10n.tr("Inkstead can’t open “\(name)” yet"))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                    Text("Access to the folder wasn’t given. Nothing was changed.")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            } icon: {
                Image(systemName: "lock.trianglebadge.exclamationmark")
                    .foregroundStyle(colors.danger)
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text(verbatim: "1. " + L10n.tr("Tap Choose the folder again."))
                Text(verbatim: "2. " + L10n.tr("Open “\(name)” itself, not a file inside it."))
                Text(verbatim: "3. " + L10n.tr("Tap Open at the top of the picker."))
            }
            .font(.footnote)
            .foregroundStyle(colors.onSurface)
            InkButton("Choose the folder again") { pick(.open) }
            .accessibilityIdentifier("location.pickAgain")
        }
        .padding(.vertical, Tokens.Spacing.s1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("location.denied")
    }

    private func picked(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            switch purpose {
            case .new:
                parent = url
                newName = "Inkstead"
                isNaming = true
            default:
                do {
                    confirming = try LibraryPlace.make(from: url)
                } catch {
                    denied = url.lastPathComponent
                }
            }
        case .failure(let error):
            failure = error.userMessage
        }
    }

    /// The Dialog's actions, made while it shows: closing it clears `confirming` before an action runs.
    private func openActions(_ folder: LibraryFolder?) -> [InkAlertAction] {
        [
            InkAlertAction(Text("Cancel"), role: .cancel),
            InkAlertAction(Text("Open")) { if let folder { open(folder) } },
        ]
    }

    private func createLibrary() {
        guard let parent else { return }
        self.parent = nil
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
        guard !name.isEmpty, !name.hasPrefix(".") else { return }
        do {
            open(try LibraryPlace.make(from: parent, subpath: name))
        } catch {
            denied = parent.lastPathComponent
        }
    }

    private func open(_ folder: LibraryFolder) {
        confirming = nil
        store.switchLibrary(to: folder)
        if LibraryPlace.folder != folder {
            failure = L10n.tr("Inkstead can't open a library in this folder.")
        }
    }
}
