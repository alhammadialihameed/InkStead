// SPDX-License-Identifier: GPL-3.0-or-later

import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// "Add a device" (SYN-06, flow 7): a QR code that works once for five
/// minutes, the same offer as a typed code for devices without a camera,
/// and a short how-to. When a new device answers, the person compares its
/// code and adds it or not; only an added device gets the keys.
struct AddDeviceView: View {
    /// Only asks about the device that is waiting, without making an offer:
    /// for a request that came without Add a device (own cloud, SYN-29).
    var answersOnly = false

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    @State private var offer: PairingInfo?
    @State private var failure: String?
    @State private var showsCode = false
    @State private var knownDevices: Set<String> = []
    @State private var joined: SyncDevice?
    /// The request being answered; the store's goes away once answered.
    @State private var answering: PairingRequestInfo?
    /// The name of a device the person did not add; the offer is used up.
    @State private var turnedAway: String?
    @State private var answerFailure: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Tokens.Spacing.s6) {
                    if let joined {
                        joinedView(joined)
                    } else if let turnedAway {
                        turnedAwayView(turnedAway)
                    } else if let request = answering ?? store.pairingRequest {
                        requestView(request)
                    } else if !answersOnly {
                        codeArea
                        steps
                    }
                }
                .padding(Tokens.Spacing.s6)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background(colors.surface)
            .navigationTitle(Text("Add a device"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task { await start() }
        .onAppear { if !answersOnly { store.isAddDeviceOpen = true } }
        .onDisappear { if !answersOnly { store.isAddDeviceOpen = false } }
        .onChange(of: store.pairingRequest) { _, request in
            // The device gave up or its time ran out before anyone answered.
            if answersOnly, request == nil, answering == nil, joined == nil, turnedAway == nil { dismiss() }
        }
        .alert(
            Text("Adding did not work"),
            isPresented: Binding(get: { answerFailure != nil }, set: { if !$0 { answerFailure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: answerFailure ?? "")
        }
        .onChange(of: store.syncInfo.deviceCount) { _, _ in
            Task { await checkForNewDevice() }
        }
    }

    // MARK: Code

    @ViewBuilder
    private var codeArea: some View {
        if let offer {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = max(0, offer.expires.timeIntervalSince(context.date))
                VStack(spacing: Tokens.Spacing.s4) {
                    ZStack {
                        QRCodeImage(payload: offer.qrPayload)
                            .opacity(left > 0 ? 1 : 0.15)
                            .accessibilityLabel(Text("Pairing code to scan"))
                        if left == 0 {
                            Button {
                                Task { await refresh() }
                            } label: {
                                Label("Show a new code", systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .frame(width: 260, height: 260)
                    .padding(Tokens.Spacing.s4)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))

                    if left > 0 {
                        VStack(spacing: Tokens.Spacing.s1) {
                            Text(verbatim: Self.countdown(left))
                                .font(.title2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(colors.onSurface)
                                .environment(\.layoutDirection, .leftToRight)
                            Text("Works once, for the next 5 minutes · waiting for a scan…")
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                                .multilineTextAlignment(.center)
                        }
                    } else {
                        Text("This code is no longer valid. Show a new code.")
                            .font(.footnote)
                            .foregroundStyle(colors.danger)
                    }

                    typedCode(offer.code, valid: left > 0)
                }
            }
        } else if let failure {
            ContentUnavailableView {
                Label("No code right now", systemImage: "qrcode")
            } description: {
                Text(verbatim: failure)
            } actions: {
                Button("Try again") { Task { await refresh() } }
            }
        } else {
            ProgressView()
                .frame(height: 300)
        }
    }

    private func typedCode(_ code: String, valid: Bool) -> some View {
        VStack(spacing: Tokens.Spacing.s3) {
            Button {
                withAnimation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.medium)) { showsCode.toggle() }
            } label: {
                Text(showsCode ? LocalizedStringKey("Hide the typed code") : LocalizedStringKey("Can't scan? Use a typed code instead"))
                    .font(.subheadline.weight(.medium))
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("sync.showTypedCode")
            if showsCode {
                VStack(spacing: Tokens.Spacing.s2) {
                    Text(verbatim: code)
                        .font(.system(.title3, design: .monospaced).weight(.medium))
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                        .foregroundStyle(valid ? colors.onSurface : colors.onSurfaceMuted)
                        .environment(\.layoutDirection, .leftToRight)
                        .accessibilityIdentifier("sync.typedCode")
                    Text("Type it on the new device under Join a library, together with this server's address.")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .multilineTextAlignment(.center)
                    if let host = store.syncInfo.server {
                        Text(verbatim: host)
                            .font(.footnote.monospaced())
                            .foregroundStyle(colors.onSurface)
                            .textSelection(.enabled)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
                .padding(Tokens.Spacing.s4)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
                .transition(.opacity)
            }
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            Text("Scan this code with your other device")
                .font(.headline)
            Text("Your notebooks, pens and settings come over. No account or password needed.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
            PairingStep(number: 1, title: "Open Inkstead on the new device", detail: "iPad, Android or HarmonyOS. A phone works too.")
            PairingStep(number: 2, title: "Go to Settings › Sync and devices", detail: "Choose Join a library from another device.")
            PairingStep(number: 3, title: "Point the camera at this code", detail: "The library comes over and keeps syncing.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Request

    /// "Add Pixel Tablet?" with the code both devices show.
    private func requestView(_ request: PairingRequestInfo) -> some View {
        VStack(spacing: Tokens.Spacing.s4) {
            Image(systemName: request.device.systemImage)
                .font(.system(size: 44))
                .foregroundStyle(colors.accent)
                .accessibilityHidden(true)
            Text(verbatim: L10n.tr("Add \(request.deviceName)?"))
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
            // Digits stay left to right in Arabic too (SYN-06).
            Text(verbatim: SyncCodes.formattedConfirmCode(request.confirmCode))
                .font(.system(size: 52, weight: .semibold).monospacedDigit())
                .foregroundStyle(colors.onSurface)
                .environment(\.layoutDirection, .leftToRight)
                .padding(.vertical, Tokens.Spacing.s2)
                .accessibilityLabel(Text(verbatim: request.confirmCode.map(String.init).joined(separator: " ")))
                .accessibilityIdentifier("sync.confirmCode")
            Text(verbatim: L10n.tr("Add it only if \(request.deviceName) shows the same code."))
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
            VStack(spacing: Tokens.Spacing.s2) {
                Button {
                    Task { await answer(request, accept: true) }
                } label: {
                    HStack(spacing: Tokens.Spacing.s2) {
                        if answering != nil { ProgressView() }
                        Text("Add")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("sync.acceptDevice")
                Button {
                    Task { await answer(request, accept: false) }
                } label: {
                    Text("Don't add")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityIdentifier("sync.rejectDevice")
            }
            .disabled(answering != nil)
            .frame(maxWidth: 360)
        }
        .padding(.top, Tokens.Spacing.s8)
    }

    private func turnedAwayView(_ name: String) -> some View {
        VStack(spacing: Tokens.Spacing.s4) {
            Image(systemName: "xmark.circle")
                .font(.system(size: 56))
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
            Text(verbatim: L10n.tr("\(name) was not added"))
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
            if answersOnly {
                Text("It did not get your notes or keys.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            } else {
                Text("It did not get your notes or keys. This code no longer works; show a new one to add a device.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                Button {
                    turnedAway = nil
                    offer = nil
                    Task { await refresh() }
                } label: {
                    Label("Show a new code", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("sync.newCode")
            }
        }
        .padding(.top, Tokens.Spacing.s12)
    }

    private func joinedView(_ device: SyncDevice) -> some View {
        VStack(spacing: Tokens.Spacing.s4) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(colors.accent)
                .accessibilityHidden(true)
            Text(verbatim: L10n.tr("\(device.name) joined"))
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("Your notes are on their way to it. They keep syncing from now on.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(.top, Tokens.Spacing.s12)
    }

    // MARK: Actions

    private func start() async {
        if let backend = store.backend {
            let devices = await Task.detached(priority: .utility) { (try? backend.devices()) ?? [] }.value
            knownDevices = Set(devices.map(\.id))
        }
        if !answersOnly { await refresh() }
    }

    private func refresh() async {
        guard let backend = store.backend else { return }
        failure = nil
        do {
            offer = try await Task.detached(priority: .userInitiated) { try backend.pairingOffer() }.value
        } catch {
            offer = nil
            failure = error.localizedDescription
        }
    }

    private func answer(_ request: PairingRequestInfo, accept: Bool) async {
        guard answering == nil else { return }
        answering = request
        do {
            try await store.answerPairing(accept: accept)
            withAnimation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.long)) {
                answering = nil
                if accept {
                    if joined == nil { joined = request.device }
                } else {
                    turnedAway = request.deviceName
                }
            }
        } catch {
            answering = nil
            answerFailure = error.localizedDescription
        }
    }

    private func checkForNewDevice() async {
        guard let backend = store.backend, joined == nil else { return }
        let devices = await Task.detached(priority: .utility) { (try? backend.devices()) ?? [] }.value
        if let new = devices.first(where: { !knownDevices.contains($0.id) && !$0.isThisDevice }) {
            withAnimation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.long)) { joined = new }
        }
    }

    /// "4:12".
    nonisolated static func countdown(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// A numbered step of a how-to.
struct PairingStep: View {
    let number: Int
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Text(number, format: .number)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onAccentContainer)
                .frame(width: 28, height: 28)
                .background(Circle().fill(colors.accentContainer))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A QR code for `payload`, black on white, drawn without smoothing.
struct QRCodeImage: View {
    let payload: String

    var body: some View {
        if let image = QRCode.image(for: payload) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: "qrcode")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.secondary)
        }
    }
}

enum QRCode {
    /// A QR code with error correction M (SYN-06), one pixel per module.
    static func image(for payload: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let context = CIContext(options: [.useSoftwareRenderer: false])
        guard let cgImage = context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// Asks about a device that wants to be added while Add a device is closed:
/// a join request left in the own cloud folder (SYN-29). A sheet can't be
/// presented under another one, so the screen on top asks: a covering
/// screen (settings, an editor) while one is up, else the shell.
private struct PairingRequestPrompt: ViewModifier {
    @Bindable var store: LibraryStore
    let isCovering: Bool

    @State private var asks = false

    private var isOnTop: Bool { isCovering == (store.coveringScreens > 0) }

    func body(content: Content) -> some View {
        content
            .onAppear { if isCovering { store.coveringScreens += 1 } }
            .onDisappear { if isCovering { store.coveringScreens = max(0, store.coveringScreens - 1) } }
            .onChange(of: store.pairingRequest, initial: true) { _, request in
                if request != nil, !store.isAddDeviceOpen, isOnTop { asks = true }
            }
            .sheet(isPresented: $asks) {
                AddDeviceView(answersOnly: true)
                    .environment(store)
                    .inkThemed()
            }
    }
}

extension View {
    /// See PairingRequestPrompt. `isCovering` for a sheet or cover over the shell.
    func pairingRequestPrompt(_ store: LibraryStore, isCovering: Bool = false) -> some View {
        modifier(PairingRequestPrompt(store: store, isCovering: isCovering))
    }
}
