// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// "Pair with your other device" (SYN-06, flow 7) on the new device: scan
/// the QR code from Add a device, or type its code with the server address.
struct JoinLibraryView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var typing = !CameraAccess.hasCamera
    @State private var typedCode = ""
    @State private var server = ""
    @State private var scanned: String?
    @State private var deviceName = SyncIdentity.deviceName
    @State private var flow = LibrarySwitchFlow()
    @FocusState private var focus: Field?

    private enum Field { case code, server, name }

    private var typedServerURL: String { SyncCodes.serverURL(server) }
    private var trimmedName: String { deviceName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canJoinTyped: Bool {
        SyncCodes.looksComplete(typedCode) && SyncCodes.isValidServerURL(typedServerURL) && !trimmedName.isEmpty && !flow.isRunning
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                if flow.isDone {
                    LibrarySwitchDone()
                } else {
                    header
                    nameField
                    if typing { typedForm } else { scanner }
                    switchButton
                }
            }
            .padding(Tokens.Spacing.s6)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(colors.surface)
        .navigationTitle(Text("Join a library"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(flow.isRunning)
        .overlay {
            if flow.isRunning {
                if let waiting = flow.waiting {
                    JoinConfirmProgress(code: waiting.confirmCode) { flow.cancelJoin() }
                } else {
                    LibrarySwitchProgress()
                }
            }
        }
        .libraryReplaceConfirmation(flow: $flow, store: store)
        .alert(
            Text("Joining did not work"),
            isPresented: Binding(get: { flow.failure != nil }, set: { if !$0 { flow.failure = nil; scanned = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: flow.failure ?? "")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text("Pair with your other device")
                .font(.title2.weight(.semibold))
            Text("Your notes, pens and settings come over from it. No account or password needed.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
            PairingStep(number: 1, title: "On your other device, open Settings › Sync and devices", detail: "Tap Add a device. A code appears there.")
            PairingStep(number: 2, title: "Point this camera at the code", detail: "Hold the devices about 30 cm apart.")
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            Text("This device's name")
                .font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
            TextField(text: $deviceName) {
                Text("This device's name")
            }
            .textInputAutocapitalization(.words)
            .focused($focus, equals: .name)
            .submitLabel(.done)
            .padding(Tokens.Spacing.s3)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
            .accessibilityIdentifier("sync.joinDeviceName")
            Text("Your other devices show this name, for example in the device list.")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
        }
    }

    private var scanner: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            QRScannerView { code in
                guard SyncCodes.isPairingPayload(code), scanned == nil, !flow.isRunning, !trimmedName.isEmpty else { return }
                scanned = code
                focus = nil
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                flow.request(.pairing(offer: code, serverURL: nil, deviceName: trimmedName), store: store)
            }
            .frame(height: 320)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                    .strokeBorder(colors.outline, lineWidth: 1)
            )
            .accessibilityLabel(Text("Camera, looking for the code"))
            Label("The camera is only used to read the code", systemImage: "lock")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
        }
    }

    private var typedForm: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            Text("On your other device, tap Can't scan under the code. Type the code here, with the server address shown there.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text("Code")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                TextField(text: $typedCode, prompt: Text(verbatim: "XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX"), axis: .vertical) {
                    Text("Code")
                }
                .font(.system(.body, design: .monospaced))
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .environment(\.layoutDirection, .leftToRight)
                .focused($focus, equals: .code)
                .lineLimit(2...4)
                .padding(Tokens.Spacing.s3)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
                .accessibilityIdentifier("sync.typedCodeField")
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text("Server address")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                TextField(text: $server, prompt: Text(verbatim: "https://sync.example.org")) {
                    Text("Server address")
                }
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .environment(\.layoutDirection, .leftToRight)
                .focused($focus, equals: .server)
                .padding(Tokens.Spacing.s3)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
                .accessibilityIdentifier("sync.joinServer")
            }
            Button {
                focus = nil
                let code = SyncCodes.cleaned(typedCode)
                // A pasted QR payload carries its own server.
                let serverURL = SyncCodes.isPairingPayload(code) ? nil : typedServerURL
                flow.request(.pairing(offer: code, serverURL: serverURL, deviceName: trimmedName), store: store)
            } label: {
                Text("Pair")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!(canJoinTyped || (SyncCodes.isPairingPayload(typedCode) && !trimmedName.isEmpty && !flow.isRunning)))
            .accessibilityIdentifier("sync.pair")
        }
    }

    @ViewBuilder
    private var switchButton: some View {
        if CameraAccess.hasCamera {
            Button {
                withAnimation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.medium)) {
                    typing.toggle()
                    scanned = nil
                }
            } label: {
                Text(typing ? LocalizedStringKey("Scan the code instead") : LocalizedStringKey("Can't scan? Enter the code"))
                    .font(.subheadline.weight(.medium))
            }
            .buttonStyle(.borderless)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("sync.toggleTyping")
        }
    }
}

/// "Restore with a recovery code" (SYN-08) for when no other device is at
/// hand: the server address and the code.
struct RecoverLibraryView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var server = ""
    @State private var code = ""
    @State private var flow = LibrarySwitchFlow()

    private var serverURL: String { SyncCodes.serverURL(server) }
    private var canRestore: Bool {
        SyncCodes.isValidServerURL(serverURL) && code.filter { $0.isLetter || $0.isNumber }.count >= 24 && !flow.isRunning
    }

    var body: some View {
        Form {
            if flow.isDone {
                Section { LibrarySwitchDone() }
            } else {
                Section {
                    Text("Use this when you have no other device with Inkstead. The library comes back from the server, and this device becomes one of your devices.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                Section {
                    TextField(text: $server, prompt: Text(verbatim: "https://sync.example.org")) {
                        Text("Server address")
                    }
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                } header: {
                    Text("Server address")
                }
                Section {
                    TextField(text: $code, prompt: Text(verbatim: "XXXX-XXXX-XXXX-…"), axis: .vertical) {
                        Text("Recovery code")
                    }
                    .font(.system(.body, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                    .lineLimit(2...5)
                    .accessibilityIdentifier("sync.recoveryField")
                } header: {
                    Text("Recovery code")
                } footer: {
                    Text("Twelve groups of four characters, from when sync was turned on.")
                }
                Section {
                    Button {
                        flow.request(.recovery(code: SyncCodes.cleaned(code), serverURL: serverURL), store: store)
                    } label: {
                        Text("Restore library")
                    }
                    .disabled(!canRestore)
                }
            }
        }
        .navigationTitle(Text("Restore"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(flow.isRunning)
        .overlay {
            if flow.isRunning { LibrarySwitchProgress() }
        }
        .libraryReplaceConfirmation(flow: $flow, store: store)
        .alert(
            Text("Restoring did not work"),
            isPresented: Binding(get: { flow.failure != nil }, set: { if !$0 { flow.failure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: flow.failure ?? "")
        }
    }
}

// MARK: - Shared

/// The steps of joining or restoring: ask first when this device has notes
/// of its own, then replace the library, then show the result.
struct LibrarySwitchFlow {
    var pending: LibrarySwitch.Source?
    var localCount = 0
    var isRunning = false
    var isDone = false
    var failure: String?
    /// A join waiting for the other device, while its code shows (SYN-06).
    var waiting: PendingJoin?
    /// The person stopped the join: no error to show.
    var isCancelled = false

    /// Starts at once, or asks first when this device has notes.
    @MainActor
    mutating func request(_ source: LibrarySwitch.Source, store: LibraryStore) {
        let local = LibrarySwitch.localItems(in: store)
        pending = source
        localCount = local.count
        if local.isEmpty {
            isRunning = true
        }
    }

    var needsConfirmation: Bool { pending != nil && localCount > 0 && !isRunning }

    /// Stops waiting for the other device; the library stays as it was.
    mutating func cancelJoin() {
        isCancelled = true
        waiting?.cancel()
    }
}

private struct LibraryReplaceConfirmation: ViewModifier {
    @Binding var flow: LibrarySwitchFlow
    let store: LibraryStore

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                Text("This device already has notes"),
                isPresented: Binding(get: { flow.needsConfirmation }, set: { if !$0, !flow.isRunning { flow.pending = nil } }),
                titleVisibility: .visible
            ) {
                Button("Join and keep them") { flow.isRunning = true }
                Button("Cancel", role: .cancel) { flow.pending = nil }
            } message: {
                Text(verbatim: L10n.tr("They move into a folder named \"\(LibrarySwitch.fromThisDeviceName)\" in the joined library and sync to your other devices."))
            }
            .task(id: flow.isRunning) {
                guard flow.isRunning, let source = flow.pending else { return }
                do {
                    try await LibrarySwitch.run(source, store: store) { pending in
                        flow.waiting = pending
                    }
                    flow.isDone = true
                } catch {
                    if !flow.isCancelled { flow.failure = error.localizedDescription }
                }
                flow.pending = nil
                flow.waiting = nil
                flow.isCancelled = false
                flow.isRunning = false
            }
    }
}

extension View {
    func libraryReplaceConfirmation(flow: Binding<LibrarySwitchFlow>, store: LibraryStore) -> some View {
        modifier(LibraryReplaceConfirmation(flow: flow, store: store))
    }
}

/// Covers the screen while the library comes over.
struct LibrarySwitchProgress: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            colors.scrim.ignoresSafeArea()
            VStack(spacing: Tokens.Spacing.s3) {
                ProgressView()
                    .controlSize(.large)
                Text("Getting your library")
                    .font(.headline)
                Text("This takes a moment. Notes keep arriving in the background afterwards.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
            }
            .padding(Tokens.Spacing.s6)
            .frame(maxWidth: 320)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Covers the screen while the new device waits for the other one to add
/// it: the code to compare, and a way out.
struct JoinConfirmProgress: View {
    let code: String
    let onCancel: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            colors.scrim.ignoresSafeArea()
            VStack(spacing: Tokens.Spacing.s4) {
                Text("Check the code")
                    .font(.headline)
                // Digits stay left to right in Arabic too (SYN-06).
                Text(verbatim: SyncCodes.formattedConfirmCode(code))
                    .font(.system(size: 44, weight: .semibold).monospacedDigit())
                    .foregroundStyle(colors.onSurface)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityLabel(Text(verbatim: code.map(String.init).joined(separator: " ")))
                    .accessibilityIdentifier("sync.joinConfirmCode")
                Text("Your other device shows a code too. If it is the same, tap Add there.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                HStack(spacing: Tokens.Spacing.s2) {
                    ProgressView()
                    Text("Waiting for your other device…")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .accessibilityElement(children: .combine)
                Button("Cancel", role: .cancel, action: onCancel)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("sync.cancelJoin")
            }
            .padding(Tokens.Spacing.s6)
            .frame(maxWidth: 360)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
        }
    }
}

/// Shown once the library is on this device.
struct LibrarySwitchDone: View {
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: Tokens.Spacing.s4) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(colors.accent)
                .accessibilityHidden(true)
            Text("You're in")
                .font(.title2.weight(.semibold))
            Text("This device is now one of your devices. The rest of your notes arrive in the background; you can start writing now.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Tokens.Spacing.s8)
    }
}
