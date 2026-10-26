// SPDX-License-Identifier: GPL-3.0-or-later

import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// "Add a device" (SYN-06, flow 7): a QR code that works once for five
/// minutes, the same offer as a typed code for devices without a camera,
/// and a short how-to. Closes by itself once the new device has joined.
struct AddDeviceView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    @State private var offer: PairingInfo?
    @State private var failure: String?
    @State private var showsCode = false
    @State private var knownDevices: Set<String> = []
    @State private var joined: SyncDevice?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Tokens.Spacing.s6) {
                    if let joined {
                        joinedView(joined)
                    } else {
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

                    if let confirm = offer.confirmCode, left > 0 {
                        VStack(spacing: Tokens.Spacing.s1) {
                            Text("Check that the other device shows the same code")
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                            // Digits stay left to right in Arabic too (SYN-06).
                            Text(verbatim: confirm)
                                .font(.title.monospacedDigit().weight(.semibold))
                                .tracking(4)
                                .foregroundStyle(colors.onSurface)
                                .environment(\.layoutDirection, .leftToRight)
                                .accessibilityIdentifier("sync.confirmCode")
                        }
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
        await refresh()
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
