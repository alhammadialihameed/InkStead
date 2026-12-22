// SPDX-License-Identifier: GPL-3.0-or-later

import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// "Add a device" (SYN-06, flow 7 Pair A1 and A2): the QR code with the
/// mark in its middle, which works once for five minutes (the ring counts
/// down), the same offer as six words for devices without a camera (Pair
/// A3), and the three steps. When a new device answers, its request shows beside the
/// code with the six digits to compare, and the person adds it or not; only
/// an added device gets the keys.
struct AddDeviceView: View {
    /// Only asks about the device that is waiting, without making an offer:
    /// for a request that came without Add a device (own cloud, SYN-29).
    var answersOnly = false

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    @State private var offer: PairingInfo?
    @State private var failure: String?
    @State private var showsWords = false
    @State private var knownDevices: Set<String> = []
    @State private var joined: SyncDevice?
    /// The request being answered; the store's goes away once answered.
    @State private var answering: PairingRequestInfo?
    /// The name of a device the person did not add; the offer is used up.
    @State private var turnedAway: String?
    @State private var answerFailure: String?
    @State private var width: CGFloat = 0
    @ScaledMetric(relativeTo: .body) private var deviceIcon: CGFloat = 36

    /// The code and the steps side by side (Pair A1); under each other in a
    /// narrow window or at the accessibility text sizes.
    @Environment(\.dynamicTypeSize) private var typeSize
    private var isWide: Bool { width >= 640 && !typeSize.isAccessibilitySize }

    private var request: PairingRequestInfo? {
        AppLockController.shared.allowsSensitiveUI ? answering ?? store.pairingRequest : nil
    }

    /// Chose "Same Wi-Fi? Scan a code instead" from the cloud steps.
    @State private var usesCode = false

    /// The cloud a device joins through when this library syncs only through a cloud folder (AddDeviceWay); nil
    /// shows the code.
    private var cloudWay: CloudService? {
        guard !usesCode, case .cloud(let cloud) = AddDeviceWay.way(for: store.syncInfo.transports) else { return nil }
        return cloud
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if let joined {
                        joinedView(joined)
                    } else if let turnedAway {
                        turnedAwayView(turnedAway)
                    } else if answersOnly {
                        if let request { requestPanel(request) }
                    } else if let cloud = cloudWay {
                        // The new device asks through the cloud; its question shows here when it comes.
                        if let request { requestPanel(request) } else { cloudSteps(cloud) }
                    } else {
                        columns
                    }
                }
                .padding(Tokens.Spacing.s6)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .background(colors.surfaceRaised)
            .navigationTitle(Text("Add a device"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The one way to close, where the system puts it.
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Done") { dismiss() }
                        .accessibilityIdentifier("sync.addDevice.close")
                }
                if showsWordsSwitch {
                    ToolbarItem(placement: .bottomBar) { wordsSwitch }
                }
            }
        }
        .presentationSizing(.page)
        // Only the question about a waiting device: half a sheet on iPhone.
        .presentationDetents(answersOnly ? [.medium, .large] : [.large])
        // A failed code or answer can also come through the store.
        .storeErrorAlert(store, showsAlert: AppLockController.shared.allowsSensitiveUI)
        .task { await start() }
        .onAppear { if !answersOnly { store.isAddDeviceOpen = true } }
        .onDisappear { if !answersOnly { store.isAddDeviceOpen = false } }
        .onChange(of: store.pairingRequest) { _, request in
            // The device gave up or its time ran out before anyone answered.
            if answersOnly, request == nil, answering == nil, joined == nil, turnedAway == nil { dismiss() }
        }
        .inkAlert(
            Text("Adding did not work"),
            isPresented: AppLockController.shared.protectedPresentation(
                Binding(get: { answerFailure != nil }, set: { if !$0 { answerFailure = nil } }), blocked: false
            ),
            message: Text(verbatim: answerFailure ?? ""),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
        .onChange(of: store.syncInfo.deviceCount) { _, _ in
            Task { await checkForNewDevice() }
        }
    }

    // MARK: Layout

    @ViewBuilder
    private var columns: some View {
        if isWide {
            HStack(alignment: .top, spacing: Tokens.Spacing.s8) {
                codeColumn
                    .frame(width: 300)
                side
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(spacing: Tokens.Spacing.s6) {
                codeColumn
                side
            }
        }
    }

    @ViewBuilder
    private var side: some View {
        if let request {
            requestPanel(request)
        } else {
            steps
        }
    }

    /// "Can't scan?" in the bottom bar (Pair A1), while the code shows.
    /// Over the LAN only the QR code works: no words there.
    private var showsWordsSwitch: Bool {
        joined == nil && turnedAway == nil && !answersOnly && request == nil && cloudWay == nil && offer?.words.isEmpty != true
    }

    private var wordsSwitch: some View {
        InkBarButton {
            withInkAnimation(Tokens.Motion.crossfade) { showsWords.toggle() }
        } label: {
            Label(
                showsWords ? LocalizedStringKey("Show the QR code") : LocalizedStringKey("Can't scan? Use six words instead"),
                systemImage: showsWords ? "qrcode" : "textformat.abc"
            )
            .labelStyle(.titleAndIcon)
        }
        .disabled(offer == nil)
        .accessibilityIdentifier("sync.showWords")
    }

    // MARK: Code

    @ViewBuilder
    private var codeColumn: some View {
        if let offer {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = max(0, offer.expires.timeIntervalSince(context.date))
                VStack(spacing: Tokens.Spacing.s4) {
                    ZStack {
                        if showsWords {
                            PairingWords(words: offer.words)
                                .opacity(left > 0 ? 1 : 0.15)
                                .transition(.inkFade)
                        } else {
                            QRCodeImage(payload: offer.qrPayload)
                                .opacity(left > 0 ? 1 : 0.15)
                                .accessibilityLabel(Text("Pairing code to scan"))
                                .accessibilityIdentifier("sync.qrCode")
                                .transition(.inkFade)
                        }
                        if left > 0 {
                            if !showsWords {
                                QRMark()
                                    .frame(width: 48, height: 48)
                            }
                        } else {
                            InkButton(variant: .primary) {
                                Task { await refresh() }
                            } label: {
                                Label("Show a new code", systemImage: "arrow.clockwise")
                            }
                        }
                    }
                    .frame(width: 220, height: 220)
                    .padding(Tokens.Spacing.s4)
                    // Lumen: the code on a 28 pt rounded tile, as the board's scan card.
                    .background(RoundedRectangle(cornerRadius: LumenSync.isOn ? 28 : Tokens.Radius.l, style: .continuous).fill(showsWords ? colors.surfaceRaised : Color.white)) // ink-content: a QR code is scanned on a white tile in every theme
                    .overlay(RoundedRectangle(cornerRadius: LumenSync.isOn ? 28 : Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
                    .shadow(color: .black.opacity(0.06), radius: 8, y: 2)

                    if left > 0 {
                        HStack(spacing: Tokens.Spacing.s3) {
                            CountdownRing(left: left, total: PairingCountdown.lifetime)
                            if LumenSync.isOn {
                                // Lumen: the wait on a line of its own, no " · " to break at the start of a line.
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Works once, for the next 5 minutes")
                                    if request == nil {
                                        Text(verbatim: LumenSyncWords.waiting(words: showsWords))
                                    }
                                }
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                                .fixedSize(horizontal: false, vertical: true)
                            } else {
                            Text(request != nil
                                 ? LocalizedStringKey("Works once, for the next 5 minutes")
                                 : showsWords
                                 ? LocalizedStringKey("Works once, for the next 5 minutes · waiting for the words…")
                                 : LocalizedStringKey("Works once, for the next 5 minutes · waiting for a scan…"))
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                                .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("sync.countdown")
                    } else {
                        Text("This code is no longer valid. Show a new code.")
                            .font(.footnote)
                            .foregroundStyle(colors.danger)
                    }

                    if showsWords {
                        wordsNote
                    }
                }
            }
        } else if let failure {
            ContentUnavailableView {
                Label("No code right now", systemImage: "qrcode")
            } description: {
                Text(verbatim: failure)
            } actions: {
                InkButton("Try again", variant: .secondary) { Task { await refresh() } }
            }
        } else {
            ProgressView()
                .frame(width: 252, height: 252)
        }
    }

    /// Under the six words: what they are for, and the server address the
    /// new device types with them (the words do not carry it).
    private var wordsNote: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            Text(LumenSyncWords.deviceWords(
                "For a tablet without a camera: type these words on the new device. They work once, for 5 minutes.",
                device: "For a device without a camera: type these words on the new device. They work once, for 5 minutes."))
                .font(.footnote)
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
            Text("Type this server address with them:")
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
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))
        .transition(.inkFade)
    }

    /// Add a device through the cloud (provisional wording, waiting for Ali; design/sync.md).
    private func cloudSteps(_ cloud: CloudService) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            Text("Add a device through \(cloud.name)")
                .font(.title2.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            Text("Your notes reach your other devices through \(cloud.name). A device joins from there, and you say yes here.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
            if cloud == .iCloud {
                PairingStep(number: 1, title: "Sign in with the same Apple ID on the other iPad or iPhone",
                            detail: "With iCloud Drive on, in the Settings app.")
            } else {
                PairingStep(number: 1, title: "Sign in to \(cloud.name) on the other device",
                            detail: "With the same account as on this one.")
            }
            PairingStep(number: 2, title: "Open Inkstead there and tap “Join through your own cloud”",
                        detail: "In Settings › Sync and devices, then choose \(cloud.name).")
            PairingStep(number: 3, title: "Tap Add here when it asks",
                        detail: "This device shows the other one's name with six digits. Check that both screens show the same digits.")
            InkButton(variant: .quiet) {
                withInkAnimation(Tokens.Motion.crossfade) { usesCode = true }
                Task { await refresh() }
            } label: {
                Text("Same Wi-Fi? Scan a code instead")
            }
            .accessibilityIdentifier("sync.addDevice.useCode")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // A container with the id: set on the stack alone, every child took it (as the PDF search's empty state).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sync.addDevice.cloudSteps")
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            LumenSyncWords.scanTitle
                .font(.title2.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            Text("Your notebooks, pens and settings come over. No account or password needed.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
            PairingStep(number: 1, title: LumenSyncWords.openOnNewStep, detail: "iPad, Android or Huawei. A phone works too.")
            PairingStep(number: 2, title: "Tap “Join a library from another device”", detail: "In Settings › Sync and devices, or From another device on its welcome screen.")
            if showsWords {
                PairingStep(number: 3, title: "Type these six words on it", detail: "Under Can't scan? Enter six words. Then check that both screens show the same six digits.")
            } else {
                PairingStep(number: 3, title: "Point the camera at this code", detail: "Then check that both screens show the same six digits.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Request

    /// Pair A2: what happened so far, the device that wants to join with the
    /// six digits both devices show, and Add or Not mine.
    private func requestPanel(_ request: PairingRequestInfo) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                if !answersOnly {
                    progressLine(Text("Code shown"), done: true)
                }
                progressLine(Text(verbatim: showsWords ? L10n.tr("\(request.deviceName) typed the words") : L10n.tr("\(request.deviceName) scanned it")), done: true)
                progressLine(Text("Waiting for you to confirm"), done: false)
            }

            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                HStack(spacing: Tokens.Spacing.s3) {
                    Image(systemName: request.device.systemImage)
                        .font(.body)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: deviceIcon, height: deviceIcon)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(colors.surfaceSunken))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: L10n.tr("\(request.deviceName) wants to join"))
                            .font(.headline)
                            .foregroundStyle(colors.onSurface)
                        Text(verbatim: L10n.tr("\(request.device.platformName) · just now"))
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                .accessibilityElement(children: .combine)
                LumenSyncWords.confirmQuestion
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                ConfirmDigits(code: request.confirmCode)
                    .accessibilityIdentifier("sync.confirmCode")
                Group {
                    if typeSize.isAccessibilitySize {
                        VStack(spacing: Tokens.Spacing.s2) { answerButtons(request) }
                    } else {
                        HStack(spacing: Tokens.Spacing.s2) { answerButtons(request) }
                    }
                }
                .disabled(answering != nil)
            }
            .padding(Tokens.Spacing.s4)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.accent, lineWidth: 1.5))

            Text(LumenSyncWords.deviceWords(
                "Nothing is shared until you tap Add. If someone photographs the code, you will see their tablet here and can refuse it.",
                device: "Nothing is shared until you tap Add. If someone photographs the code, you will see their device here and can refuse it."))
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(Tokens.Spacing.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))
        }
        .frame(maxWidth: 520, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func answerButtons(_ request: PairingRequestInfo) -> some View {
        InkButton(variant: .primary) {
            Task { await answer(request, accept: true) }
        } label: {
            HStack(spacing: Tokens.Spacing.s2) {
                if answering != nil { ProgressView() }
                Text(verbatim: L10n.tr("Add \(request.deviceName)"))
                    .lineLimit(wrappingAtLargeSizes: 1)
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("sync.acceptDevice")
        InkButton(variant: .secondary) {
            Task { await answer(request, accept: false) }
        } label: {
            Text("Not mine")
                .lineLimit(wrappingAtLargeSizes: 1)
                .fixedSize()
        }
        .accessibilityIdentifier("sync.rejectDevice")
    }

    private func progressLine(_ text: Text, done: Bool) -> some View {
        HStack(spacing: Tokens.Spacing.s2) {
            if done {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(colors.success)
                    .accessibilityHidden(true)
            } else {
                ProgressView()
                    .controlSize(.mini)
                    .frame(width: 17)
            }
            text
                .font(.subheadline)
                .foregroundStyle(done ? colors.onSurfaceMuted : colors.onSurface)
        }
        .accessibilityElement(children: .combine)
    }

    private func turnedAwayView(_ name: String) -> some View {
        VStack(spacing: Tokens.Spacing.s4) {
            Image(systemName: "xmark.circle")
                .font(.largeTitle)
                .imageScale(.large)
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
                InkButton("Done", variant: .primary) { dismiss() }
                    .controlSize(.large)
            } else {
                Text("It did not get your notes or keys. This code no longer works; show a new one to add a device.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                InkButton(variant: .primary) {
                    turnedAway = nil
                    offer = nil
                    Task { await refresh() }
                } label: {
                    Label("Show a new code", systemImage: "arrow.clockwise")
                }
                .controlSize(.large)
                .accessibilityIdentifier("sync.newCode")
            }
        }
        .frame(maxWidth: 480)
        .padding(.top, Tokens.Spacing.s12)
    }

    private func joinedView(_ device: SyncDevice) -> some View {
        VStack(spacing: Tokens.Spacing.s4) {
            Image(systemName: "checkmark.circle.fill")
                .font(.largeTitle)
                .imageScale(.large)
                .foregroundStyle(colors.accent)
                .accessibilityHidden(true)
            Text(verbatim: L10n.tr("\(device.name) joined"))
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("Your notes are on their way to it. They keep syncing from now on.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
            InkButton("Done", variant: .primary) { dismiss() }
                .controlSize(.large)
                .accessibilityIdentifier("sync.addDevice.done")
        }
        .frame(maxWidth: 480)
        .padding(.top, Tokens.Spacing.s12)
    }

    // MARK: Actions

    private func start() async {
        if let backend = store.backend {
            let devices = await Task.detached(priority: .utility) { (try? backend.devices()) ?? [] }.value
            knownDevices = Set(devices.map(\.id))
        }
        // No code over the local network while the cloud steps show: it is made when the code is asked for.
        if !answersOnly, cloudWay == nil { await refresh() }
    }

    private func refresh() async {
        guard let backend = store.backend else { return }
        failure = nil
        do {
            offer = try await Task.detached(priority: .userInitiated) { try backend.pairingOffer() }.value
        } catch {
            offer = nil
            failure = error.userMessage
        }
    }

    private func answer(_ request: PairingRequestInfo, accept: Bool) async {
        guard AppLockController.shared.allowsSensitiveUI, answering == nil else { return }
        answering = request
        do {
            let sent = try await store.answerPairing(request, accept: accept)
            withInkAnimation(Tokens.Motion.crossfade) {
                answering = nil
                guard sent else { return }
                if accept {
                    if joined == nil { joined = request.device }
                } else {
                    turnedAway = request.deviceName
                }
            }
        } catch {
            answering = nil
            answerFailure = error.userMessage
        }
    }

    private func checkForNewDevice() async {
        guard let backend = store.backend, joined == nil else { return }
        let devices = await Task.detached(priority: .utility) { (try? backend.devices()) ?? [] }.value
        if let new = devices.first(where: { !knownDevices.contains($0.id) && !$0.isThisDevice }) {
            withInkAnimation(Tokens.Motion.crossfade) { joined = new }
        }
    }

    /// "4:12".
    nonisolated static func countdown(_ seconds: TimeInterval) -> String {
        PairingCountdown.label(seconds)
    }
}

/// The pairing offer's five minutes (SYN-06), as the ring shows them.
enum PairingCountdown {
    static let lifetime: TimeInterval = 5 * 60

    /// "4:12", rounded up so the last second shows "0:01".
    static func label(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds).rounded(.up))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// How much of the ring is left, 1 when new and 0 when used up.
    static func fraction(left: TimeInterval, total: TimeInterval = lifetime) -> Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, left / total))
    }
}

/// The countdown ring with the time left in it (Pair A1).
struct CountdownRing: View {
    let left: TimeInterval
    let total: TimeInterval

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .caption) private var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle()
                .stroke(colors.surfaceSunken, lineWidth: 3)
            Circle()
                .trim(from: 0, to: PairingCountdown.fraction(left: left, total: total))
                .stroke(colors.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(verbatim: PairingCountdown.label(left))
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .minimumScaleFactor(0.6)
                .environment(\.layoutDirection, .leftToRight)
        }
        .frame(width: size, height: size)
    }
}

/// The mark in the middle of the QR code, on a white tile. It covers about
/// four percent of the code, well inside what error correction M repairs.
private struct QRMark: View {
    var body: some View {
        BrandMark()
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white)) // ink-content: the QR code's own white tile under the mark
            .accessibilityHidden(true)
    }
}

/// The six digits both devices show, each in its own box, left to right in
/// every language (SYN-06).
struct ConfirmDigits: View {
    let code: String

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            ForEach(Array(code.filter(\.isNumber).enumerated()), id: \.offset) { index, digit in
                if index == 3 { Spacer().frame(width: Tokens.Spacing.s2) }
                // Lumen (LumenFlags.sync): the board's large compare code, bold 34 on taller tiles.
                Text(String(digit))
                    .font(LumenSync.isOn ? .system(size: 34, weight: .bold).monospacedDigit() : .title2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(minWidth: LumenSync.isOn ? 40 : 34, minHeight: LumenSync.isOn ? 56 : 44)
                    .background(RoundedRectangle(cornerRadius: LumenSync.isOn ? 12 : Tokens.Radius.s, style: .continuous).fill(colors.surfaceSunken))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: code.map(String.init).joined(separator: " ")))
    }
}

/// A numbered step of a how-to. Done shows a check instead of the number,
/// and the step that is happening now is ringed in the accent (Join).
struct PairingStep: View {
    let number: Int
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    var isDone = false
    var isCurrent = false

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .subheadline) private var circle: CGFloat = 28

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            ZStack {
                Circle().fill(isDone ? colors.accent : colors.accentContainer)
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(colors.onAccent)
                } else {
                    Text(number, format: .number)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onAccentContainer)
                }
            }
            .frame(width: circle, height: circle)
            .overlay(Circle().strokeBorder(colors.accent, lineWidth: isCurrent ? 1.5 : 0))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(isDone ? Text("Done") : Text(verbatim: ""))
    }
}

/// The six words of a pairing offer (flow 7 Pair A3), numbered in two
/// columns and always left to right, as the new device asks for them.
struct PairingWords: View {
    let words: [String]
    @Environment(\.inkColors) private var colors
    /// The word's number column grows with the text (UI-21).
    @ScaledMetric(relativeTo: .caption) private var numberWidth: CGFloat = 14

    var body: some View {
        Grid(horizontalSpacing: Tokens.Spacing.s2, verticalSpacing: Tokens.Spacing.s2) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<2, id: \.self) { column in
                        let index = column * 3 + row
                        if index < words.count {
                            tile(number: index + 1, word: words[index])
                        }
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Six words"))
        .accessibilityValue(Text(verbatim: words.enumerated().map { "\($0.offset + 1) \($0.element)" }.joined(separator: ", ")))
        .accessibilityIdentifier("sync.words")
    }

    private func tile(number: Int, word: String) -> some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Text(verbatim: "\(number)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(width: numberWidth, alignment: .trailing)
            Text(verbatim: word)
                .font(.title3.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Spacing.s2)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))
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
                .foregroundStyle(.inkMuted)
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
    @State private var waitsForUnlock = false

    private var isOnTop: Bool { isCovering == (store.coveringScreens > 0) }

    private func askIfWaiting() {
        if AppLockController.shared.allowsSensitiveUI, store.pairingRequest != nil,
           !store.isAddDeviceOpen, isOnTop {
            asks = true
        }
    }

    func body(content: Content) -> some View {
        content
            .onAppear { if isCovering { store.coveringScreens += 1 } }
            .onDisappear { if isCovering { store.coveringScreens = max(0, store.coveringScreens - 1) } }
            .onChange(of: store.pairingRequest, initial: true) { _, request in
                if AppLockController.shared.allowsSensitiveUI {
                    askIfWaiting()
                } else {
                    waitsForUnlock = request != nil
                    if request == nil { asks = false }
                }
            }
            .onChange(of: AppLockController.shared.allowsSensitiveUI) { _, unlocked in
                guard unlocked, waitsForUnlock else { return }
                waitsForUnlock = false
                askIfWaiting()
            }
            .sheet(isPresented: AppLockController.shared.protectedPresentation($asks, blocked: false)) {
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
