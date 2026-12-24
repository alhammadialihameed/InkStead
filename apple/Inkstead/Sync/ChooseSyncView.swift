// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// "Choose how to sync" (flow 7) for the first device, as a section of
/// Settings › Sync and devices while sync is off (`design/sync.md`): Inkstead
/// Sync, the person's own cloud (which opens to Google Drive, OneDrive and
/// Dropbox, as in the prototype), their own server, or the same Wi-Fi only,
/// with the promise under them. Each opens its own setup page.
struct SyncMethodSections: View {
    @State private var cloudOpen = false
    @Environment(\.inkColors) private var colors

    var body: some View {
        Section {
            if LumenSync.isOn {
                // Lumen (board sync.js `methodRow`): only the routes this build has, Same Wi-Fi first. The hosted
                // service is not offered while it isn't running, and the own cloud only when the build has a provider.
                lanRow
                if CloudService.allCases.contains(where: \.isOffered) { cloudRow }
                serverRow
            } else {
                // Dimmed while the hosted service isn't running, with the reason at full contrast (sync-off-dim).
                SyncOptionRow(way: .inkstead, verbatimTitle: "Inkstead Sync", detail: "Under a second · 14 days free, then from the App Store",
                              reason: "Not available yet: the hosted service isn't running.")
                .disabled(true)
                .accessibilityIdentifier("sync.choose.inkstead")
                cloudRow
                serverRow
                lanRow
            }
        } header: {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text("This is my first device")
                Text("Choose how to sync")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .textCase(nil)
                    .accessibilityAddTraits(.isHeader)
            }
        } footer: {
            Label("Every option is end-to-end encrypted. Nobody, including us, can read your notes.", systemImage: "lock.shield")
        }
    }

    private var cloudRow: some View {
        DisclosureGroup(isExpanded: $cloudOpen) {
            ForEach(CloudService.allCases) { service in
                CloudServiceRow(service: service) {
                    cloudLabel(service)
                        .opacity(service.isOffered ? 1 : 0.5)
                }
                .accessibilityIdentifier("sync.choose.\(service.rawValue)")
            }
            Text("Only Inkstead's own folder is used. It holds encrypted pieces, never readable notes.")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
        } label: {
            SyncOptionRow(way: .cloud, title: "Your own cloud", detail: "A few seconds · Free", note: "Google Drive, OneDrive, Dropbox")
        }
        .accessibilityIdentifier("sync.choose.cloud")
    }

    private func cloudLabel(_ service: CloudService) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: service.name)
                    .foregroundStyle(colors.onSurface)
                if !service.isConfigured {
                    Text(verbatim: service.unavailableText)
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
        } icon: {
            Image(systemName: service.transport.symbol)
        }
    }

    private var serverRow: some View {
        NavigationLink {
            TurnOnSyncView()
        } label: {
            SyncOptionRow(way: .server, title: "Your own server", detail: "Under a second · Free", note: "inkstead-sync, WebDAV or Nextcloud")
        }
        .accessibilityIdentifier("sync.choose.server")
    }

    private var lanRow: some View {
        NavigationLink {
            LanOnlySetupView()
        } label: {
            SyncOptionRow(way: .lan, title: "Same Wi-Fi only", detail: "Instant at home · Free", note: "No server, no account")
        }
        .accessibilityIdentifier("sync.choose.lan")
    }
}

/// A provider of the own cloud as a row of Settings that opens its setup page. While iCloud is off for Inkstead, a tap
/// on its row says what to check instead.
struct CloudServiceRow<Label: View>: View {
    let service: CloudService
    /// Made with the row, as its words change with iCloud too.
    @ViewBuilder let label: () -> Label

    @State private var showsICloudHelp = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // Read here, so the row is right when the person comes back from the Settings app.
        let _ = scenePhase
        Group {
            if service.isICloudOff {
                InkTapArea(inList: true) { showsICloudHelp = true } label: {
                    label()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
            } else {
                NavigationLink {
                    CloudSyncSetupView(service: service)
                } label: {
                    label()
                }
                .disabled(!service.isConfigured)
            }
        }
        .iCloudHelp(isPresented: $showsICloudHelp)
    }
}

extension View {
    /// What to check while iCloud is off for Inkstead: where a tap on an iCloud choice leads then. It closes when
    /// iCloud is on again.
    func iCloudHelp(isPresented: Binding<Bool>) -> some View {
        inkAlert(
            Text("iCloud is off"),
            isPresented: isPresented,
            message: Text(verbatim: CloudService.iCloudHelp),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
        .onChange(of: CloudService.iCloud.isICloudOff) { _, isOff in
            if !isOff { isPresented.wrappedValue = false }
        }
    }
}

/// One way to sync: icon, name, and speed and price in a few words. A way
/// of "Choose how to sync" has the same icon as in the first run.
struct SyncOptionRow: View {
    private let title: Text
    private let detail: Text
    /// A third line: what the way covers ("Google Drive, OneDrive, Dropbox").
    private var note: Text?
    /// Why a dimmed way can't be picked; shown at full contrast.
    private var reason: Text?
    private let systemImage: String
    private let way: SyncWay?

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @ScaledMetric(relativeTo: .body) private var box: CGFloat = 36

    init(way: SyncWay, title: LocalizedStringKey, detail: LocalizedStringKey, note: LocalizedStringKey? = nil) {
        self.title = Text(title)
        self.detail = Text(detail)
        self.note = note.map { Text($0) }
        self.systemImage = ""
        self.way = way
    }

    init(way: SyncWay, verbatimTitle: String, detail: LocalizedStringKey, reason: LocalizedStringKey? = nil) {
        self.title = Text(verbatim: verbatimTitle)
        self.detail = Text(detail)
        self.reason = reason.map { Text($0) }
        self.systemImage = ""
        self.way = way
    }

    init(verbatimTitle: String, verbatimDetail: String, systemImage: String) {
        self.title = Text(verbatim: verbatimTitle)
        self.detail = Text(verbatim: verbatimDetail)
        self.systemImage = systemImage
        self.way = nil
    }

    var body: some View {
        // Only the icon and the title dim: the words that say why stay readable.
        let dim = isEnabled ? 1.0 : 0.5
        HStack(spacing: Tokens.Spacing.s3) {
            Group {
                if let way {
                    SyncWayIcon(way: way)
                } else {
                    Image(systemName: systemImage)
                        .font(.body)
                        .foregroundStyle(colors.onAccentContainer)
                        .frame(width: box, height: box)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.accentContainer))
                        .accessibilityHidden(true)
                }
            }
            .opacity(dim)
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.body.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .opacity(dim)
                detail
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                if let note {
                    note
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                if let reason {
                    reason
                        .font(.footnote)
                        .foregroundStyle(colors.onSurface)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// A short promise with an icon, as the setup screens list them.
struct SyncSetupPoint: View {
    let systemImage: String
    let title: LocalizedStringKey
    let detail: Text

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Image(systemName: systemImage)
                .font(.body)
                .foregroundStyle(colors.accent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                detail
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Own cloud

/// "Use your Google Drive", "Use your OneDrive" or "Use your Dropbox" (SYN-29): what Inkstead may
/// do there, then sign-in in the system browser. On the first device this
/// turns on sync and shows the recovery code; with sync already on, the
/// cloud is added next to the other ways.
struct CloudSyncSetupView: View {
    let service: CloudService

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    @State private var deviceName = SyncIdentity.deviceName
    @State private var isWorking = false
    @State private var recoveryCode: String?
    @State private var signIn = CloudSignIn()

    private var isFirstDevice: Bool { !store.syncInfo.isEnabled }
    private var canStart: Bool {
        service.isConfigured && !isWorking && (!isFirstDevice || !deviceName.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        if let recoveryCode {
            RecoveryCodeView(mode: .firstTime(recoveryCode)) { dismiss() }
        } else {
            form
        }
    }

    private var form: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Text(verbatim: L10n.tr("Use your \(service.name)"))
                        .font(.title3.weight(.semibold))
                    Text("Free sync through storage you already have. Changes arrive within a few seconds.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .padding(.vertical, Tokens.Spacing.s1)
            }

            Section {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    SyncSetupPoint(
                        systemImage: "folder", title: "Only its own folder",
                        detail: Text(verbatim: L10n.tr("\(PlacesBidi.leftToRight(service.folderPath)). Your other files stay out of reach."))
                    )
                    SyncSetupPoint(
                        systemImage: "lock", title: "Encrypted pieces",
                        detail: Text("Small locked batches, never readable notes or file names.")
                    )
                    SyncSetupPoint(
                        systemImage: "arrow.uturn.backward", title: "Easy to leave",
                        detail: Text("Disconnect any time. Delete the folder only once no device syncs through it.")
                    )
                }
                .padding(.vertical, Tokens.Spacing.s2)
            }

            if isFirstDevice {
                Section {
                    InkTextField(Text("Device name"), text: $deviceName)
                        .textInputAutocapitalization(.words)
                        .accessibilityIdentifier("sync.cloud.deviceName")
                } header: {
                    Text("This device's name")
                } footer: {
                    Text("Your other devices show this name, for example in the device list.")
                }
            }

            Section {
                InkButton(variant: .quiet, action: start) {
                    HStack {
                        Text(verbatim: service.isFolder ? L10n.tr("Use \(service.name)") : L10n.tr("Sign in to \(service.name)"))
                        Spacer()
                        if isWorking { ProgressView() }
                    }
                }
                .disabled(!canStart)
                .accessibilityIdentifier("sync.cloud.signIn")
            } footer: {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    if !service.isConfigured {
                        Text(verbatim: service.unavailableText)
                    } else if service.isFolder {
                        Text("Uses the iCloud account on this iPad. Only your iPad, iPhone and Mac can sync through iCloud.")
                    } else {
                        Text("Opens your browser. Inkstead never sees your password.")
                    }
                    Text(verbatim: service.revokeHint)
                }
            }
        }
        .navigationTitle(Text(verbatim: service.name))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isWorking)
        .onDisappear { signIn.cancel() }
        // A failed sign-in or connection says why, over the Settings sheet.
        .storeErrorAlert(store)
    }

    private func start() {
        guard canStart else { return }
        isWorking = true
        if isFirstDevice {
            SyncIdentity.deviceName = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        Task {
            let result = await store.connectCloud(service, signIn: signIn)
            isWorking = false
            switch result {
            case .done(let code):
                if let code {
                    recoveryCode = code
                } else {
                    store.show(L10n.tr("Syncing through \(service.name)"))
                    dismiss()
                }
            case .cancelled, .failed:
                break
            }
        }
    }
}

// MARK: - Same Wi-Fi only

/// "Same Wi-Fi only" (SYN-09): sync without any server or account. Devices
/// exchange changes directly whenever they share a network.
struct LanOnlySetupView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    @State private var deviceName = SyncIdentity.deviceName
    @State private var isWorking = false

    private var canStart: Bool {
        !isWorking && !deviceName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Text("Same Wi-Fi only")
                        .font(.title3.weight(.semibold))
                    Text("Your devices sync directly whenever they are on the same network, also without internet. No server and no account.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .padding(.vertical, Tokens.Spacing.s1)
            }

            Section {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    SyncSetupPoint(
                        systemImage: "house", title: "Stays in your home",
                        detail: Text("Changes go straight from device to device, encrypted. Nothing is stored anywhere else.")
                    )
                    SyncSetupPoint(
                        systemImage: "personalhotspot", title: "Hotspot works too",
                        detail: Text("Away from home, a personal hotspot from your phone is a network as well.")
                    )
                    SyncSetupPoint(
                        systemImage: "plus.circle", title: "Add more later",
                        detail: Text("Your own cloud or server can be added later, for syncing while you are apart.")
                    )
                }
                .padding(.vertical, Tokens.Spacing.s2)
            }

            Section {
                InkTextField(Text("Device name"), text: $deviceName)
                    .textInputAutocapitalization(.words)
                    .accessibilityIdentifier("sync.lan.deviceName")
            } header: {
                Text("This device's name")
            } footer: {
                Text("Your other devices show this name, for example in the device list.")
            }

            Section {
                InkButton(variant: .quiet, action: start) {
                    HStack {
                        Text("Use same Wi-Fi only")
                        Spacer()
                        if isWorking { ProgressView() }
                    }
                }
                .disabled(!canStart)
                .accessibilityIdentifier("sync.lan.start")
            } footer: {
                Text("iOS asks to let Inkstead find devices on your local network. Allow it, or devices can't see each other.")
            }
        }
        .navigationTitle(Text("Same Wi-Fi"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isWorking)
        .storeErrorAlert(store)
    }

    private func start() {
        guard canStart else { return }
        isWorking = true
        let name = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let result = await store.enableLanOnlySync(deviceName: name)
            isWorking = false
            if case .done = result {
                store.show(L10n.tr("Syncing on the same Wi-Fi"))
                dismiss()
            }
        }
    }
}
