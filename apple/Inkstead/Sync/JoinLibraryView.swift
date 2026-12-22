// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// "Pair with your other tablet" (SYN-06, flow 7) on the new device: the
/// camera frame on one side, "Set up this tablet" and the three steps that
/// tick as they happen on the other. Without a camera, or after "Can't
/// scan?", the six words from Add a device are typed with the server
/// address (SYN-06 step 10).
/// Once the code is read, the six digits to compare show under the steps.
struct JoinLibraryView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    /// The word's number column grows with the text (UI-21).
    @ScaledMetric(relativeTo: .caption) private var numberWidth: CGFloat = 14
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var typing = !CameraAccess.hasCamera
    @State private var words = Array(repeating: "", count: 6)
    @State private var server = ""
    @State private var scanned: String?
    @State private var deviceName = SyncIdentity.deviceName
    @State private var flow = LibrarySwitchFlow()
    @State private var width: CGFloat = 0
    /// Bumped whenever the screen is ready for a new scan, so the camera
    /// reports a code it read before again.
    @State private var scanAttempt = 0
    /// A code was read before this device had a name: the name is asked for.
    @State private var needsName = false
    @FocusState private var focus: Field?

    private enum Field: Hashable { case word(Int), server, name }

    private var typedServerURL: String { SyncCodes.serverURL(server) }
    private var trimmedName: String { deviceName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canJoinTyped: Bool {
        words.allSatisfy(CoreBridge.isPairingWord) && SyncCodes.isValidServerURL(typedServerURL)
            && !trimmedName.isEmpty && !flow.isRunning
    }
    private var isWide: Bool { width >= 700 && !typeSize.isAccessibilitySize }
    /// The other device has the request and shows the same digits.
    private var waitingCode: String? { flow.waiting?.confirmCode }

    var body: some View {
        ScrollView {
            Group {
                if flow.isDone {
                    LibrarySwitchDone()
                } else if isWide {
                    HStack(alignment: .top, spacing: Tokens.Spacing.s8) {
                        leading
                            .frame(maxWidth: .infinity)
                        trailing
                            .frame(maxWidth: 400, alignment: .leading)
                    }
                } else {
                    // On a phone the camera comes first, so it is in view without scrolling (#1229).
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                        leading
                        trailing
                    }
                    .frame(maxWidth: 620, alignment: .leading)
                }
            }
            .padding(Tokens.Spacing.s6)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(colors.surface)
        .navigationTitle(Text("Join a library"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(flow.isRunning)
        .overlay {
            if flow.isRunning, flow.waiting == nil {
                LibrarySwitchProgress(isCancelling: flow.isCancelled) { flow.cancelJoin() }
            }
        }
        .libraryReplaceConfirmation(flow: $flow, store: store)
        .inkAlert(
            Text("Joining did not work"),
            // Typed words: the failure shows in the form, beside the words to check (join-words-wrong).
            isPresented: Binding(get: { flow.failure != nil && !typing }, set: { if !$0 { flow.failure = nil; readyForScan() } }),
            message: Text(verbatim: flow.failure ?? ""),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
        .onChange(of: flow.isRunning) { _, running in
            // Cancelled or failed without an alert: the camera may read the code again.
            if !running, !flow.isDone, flow.failure == nil { readyForScan() }
        }
        .onChange(of: flow.needsConfirmation) { asked, asks in
            // "This device already has notes" was cancelled: ready for a scan again.
            if asked, !asks, !flow.isRunning { readyForScan() }
        }
        .onChange(of: trimmedName.isEmpty) { _, empty in
            // Named now: the code that was held up before is read again.
            if !empty, needsName {
                needsName = false
                readyForScan()
            }
        }
    }

    private func readyForScan() {
        scanned = nil
        scanAttempt += 1
    }

    // MARK: Sides

    /// The camera, or the typed code where there is none.
    @ViewBuilder
    private var leading: some View {
        if typing {
            typedForm
                .padding(Tokens.Spacing.s4)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
        } else {
            scanner
        }
    }

    private var trailing: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            Text(waitingCode == nil ? LumenSyncWords.deviceWords("Set up this tablet", device: "Set up this device") : LocalizedStringKey("Almost done"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
            Text(LumenSyncWords.deviceWords("Pair with your other tablet", device: "Pair with your other device"))
                .font(.title2.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            Text("Your notes, pens and settings come over from it. No account or password needed.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                PairingStep(number: 1, title: LumenSyncWords.deviceWords("On your other tablet, open Settings › Sync and devices",
                                                                        device: "On your other device, open Settings › Sync and devices"),
                            detail: "Tap Add a device. A code appears there.", isDone: true)
                PairingStep(number: 2, title: typing ? LumenSyncWords.deviceWords("Type the six words from your other tablet", device: "Type the six words from your other device")
                                : "Point this camera at the code",
                            detail: typing ? "With the server address shown under them."
                                : LumenSyncWords.deviceWords("Hold the tablets about 30 cm apart.", device: "Hold the devices about 30 cm apart."),
                            isDone: waitingCode != nil, isCurrent: waitingCode == nil)
                PairingStep(number: 3, title: "Check the six digits",
                            detail: LumenSyncWords.deviceWords("Both screens show the same code. Tap Add on the other tablet.",
                                                    device: "Both screens show the same code. Tap Add on the other device."),
                            isCurrent: waitingCode != nil)
            }
            .padding(.vertical, Tokens.Spacing.s2)
            if let waitingCode {
                waiting(waitingCode)
            } else {
                nameField
            }
            switchButton
        }
    }

    /// The code is read: the digits the other device shows too, and a way out.
    private func waiting(_ code: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(LumenSyncWords.deviceWords("Your other tablet shows this code too:", device: "Your other device shows this code too:"))
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
            ConfirmDigits(code: code)
                .accessibilityIdentifier("sync.joinConfirmCode")
            HStack(spacing: Tokens.Spacing.s2) {
                ProgressView()
                    .controlSize(.small)
                Text(LumenSyncWords.deviceWords("Waiting for you to tap Add on your other tablet", device: "Waiting for you to tap Add on your other device"))
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .accessibilityElement(children: .combine)
            InkButton("Cancel", variant: .secondary, role: .cancel) { flow.cancelJoin() }
                .accessibilityIdentifier("sync.cancelJoin")
        }
        .padding(Tokens.Spacing.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.accent, lineWidth: 1.5))
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            Text("This device's name")
                .font(.caption.weight(.semibold))
                .foregroundStyle(needsName ? colors.danger : colors.onSurfaceMuted)
            TextField(text: $deviceName) { // ink-native: moves focus field to field through a FocusState enum; InkTextField takes only a Bool focus
                Text("This device's name")
            }
            .textInputAutocapitalization(.words)
            .focused($focus, equals: .name)
            .submitLabel(.done)
            .padding(Tokens.Spacing.s3)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .strokeBorder(needsName ? colors.danger : colors.outline, lineWidth: needsName ? 1.5 : 1))
            .accessibilityIdentifier("sync.joinDeviceName")
            if needsName {
                Text("Enter a name for this device first. Then hold the code up again.")
                    .font(.footnote)
                    .foregroundStyle(colors.danger)
                    .accessibilityIdentifier("sync.joinNeedsName")
            } else {
                Text("Your other devices show this name, for example in the device list.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
    }

    /// The camera in a dark frame with the finder's corners and the line
    /// under it that says what the camera is for.
    private var scanner: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            QRScannerView(resetToken: scanAttempt) { code in
                guard SyncCodes.isPairingPayload(code), scanned == nil, !flow.isRunning else { return }
                guard !trimmedName.isEmpty else {
                    // Say why nothing happens, and ask for the name; the code is read again once it is typed.
                    needsName = true
                    focus = .name
                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                    UIAccessibility.post(notification: .announcement, argument: L10n.tr("Enter a name for this device first. Then hold the code up again."))
                    return
                }
                scanned = code
                focus = nil
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                flow.request(.pairing(offer: code, serverURL: nil, deviceName: trimmedName), store: store)
            }
            .frame(height: 340)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous))
            .overlay { finder }
            .accessibilityLabel(Text("Camera, looking for the code"))
            .accessibilityIdentifier("sync.joinCamera")
            Label("The camera is only used to read the code", systemImage: "camera")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
        }
    }

    /// Yellow corners while looking, green once the code is read.
    private var finder: some View {
        let read = scanned != nil
        return VStack {
            Spacer()
            FinderCorners(color: read ? Tokens.Ink.hlGreen : Tokens.Ink.hlYellow)
                .frame(width: 180, height: 180)
                .accessibilityHidden(true)
            Spacer()
            Text(read ? LocalizedStringKey("Code read")
                 : trimmedName.isEmpty ? LocalizedStringKey("Enter a name for this device first")
                 : LumenSyncWords.deviceWords("Point at the code on your other tablet", device: "Point at the code on your other device"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 3)
                .padding(.bottom, Tokens.Spacing.s4)
        }
        .allowsHitTesting(false)
    }

    /// Pair A3 on the new device: six numbered fields in the order the other
    /// device shows them, then the server address.
    private var typedForm: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            Text(LumenSyncWords.deviceWords("On your other tablet, tap Use six words under the code. Type them here in the same order.",
                      device: "On your other device, tap Use six words under the code. Type them here in the same order."))
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
            Grid(horizontalSpacing: Tokens.Spacing.s3, verticalSpacing: Tokens.Spacing.s3) {
                ForEach(0..<3, id: \.self) { row in
                    GridRow {
                        wordField(row)
                        wordField(row + 3)
                    }
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text("Server address")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                TextField(text: $server, prompt: Text(verbatim: "https://sync.example.org")) { // ink-native: moves focus field to field through a FocusState enum; InkTextField takes only a Bool focus
                    Text("Server address")
                }
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .environment(\.layoutDirection, .leftToRight)
                .focused($focus, equals: .server)
                .submitLabel(.go)
                .onSubmit { if canJoinTyped { pair() } }
                .padding(Tokens.Spacing.s3)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))
                .accessibilityIdentifier("sync.joinServer")
            }
            if let failure = flow.failure {
                SyncInlineError(title: "Joining did not work", message: failure)
            }
            InkButton(variant: .primary) { pair() } label: {
                Text("Pair")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .disabled(!canJoinTyped)
            .accessibilityIdentifier("sync.pair")
        }
    }

    /// One numbered word. Pasting or typing several words fills the next
    /// fields too; space and return move on.
    private func wordField(_ index: Int) -> some View {
        let word = words[index]
        let isWrong = !word.isEmpty && focus != .word(index) && !CoreBridge.isPairingWord(word)
        return HStack(spacing: Tokens.Spacing.s2) {
            Text(verbatim: "\(index + 1)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(width: numberWidth, alignment: .trailing)
                .accessibilityHidden(true)
            TextField(text: Binding(get: { words[index] }, set: { setWord($0, at: index) })) { // ink-native: moves focus field to field through a FocusState enum; InkTextField takes only a Bool focus
                Text(verbatim: L10n.tr("Word \(index + 1)"))
            }
            .font(.title3.weight(.medium))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focus, equals: .word(index))
            .submitLabel(index < 5 ? .next : .done)
            .onSubmit { focus = index < 5 ? .word(index + 1) : .server }
            .accessibilityIdentifier("sync.word.\(index + 1)")
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: 48)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .strokeBorder(isWrong ? colors.danger : .clear, lineWidth: 1.5)
        )
        .accessibilityValue(isWrong ? Text("Not one of the words") : Text(verbatim: word))
    }

    private func setWord(_ value: String, at index: Int) {
        let (typed, next) = SyncCodes.typeWord(words, at: index, typed: value)
        if typed != words { flow.failure = nil }
        words = typed
        // Several words at once: on to the field after them.
        if let next { focus = next < words.count ? .word(next) : .server }
    }

    private func pair() {
        focus = nil
        flow.request(
            .pairing(offer: SyncCodes.joinedWords(words), serverURL: typedServerURL, deviceName: trimmedName),
            store: store
        )
    }

    @ViewBuilder
    private var switchButton: some View {
        if CameraAccess.hasCamera, waitingCode == nil {
            InkButton(variant: .quiet) {
                withInkAnimation(Tokens.Motion.crossfade) {
                    typing.toggle()
                    flow.failure = nil
                    readyForScan()
                }
            } label: {
                Label(typing ? LocalizedStringKey("Scan the code instead") : LocalizedStringKey("Can't scan? Enter six words"),
                      systemImage: typing ? "qrcode.viewfinder" : "textformat.abc")
            }
            .padding(.top, Tokens.Spacing.s4)
            .accessibilityIdentifier("sync.toggleTyping")
        }
    }
}

/// The four corners of the camera's finder.
private struct FinderCorners: View {
    let color: Color

    var body: some View {
        Canvas { context, size in
            let length = min(size.width, size.height) * 0.22
            let w = size.width, h = size.height
            var path = Path()
            path.move(to: CGPoint(x: 0, y: length)); path.addLine(to: .zero); path.addLine(to: CGPoint(x: length, y: 0))
            path.move(to: CGPoint(x: w - length, y: 0)); path.addLine(to: CGPoint(x: w, y: 0)); path.addLine(to: CGPoint(x: w, y: length))
            path.move(to: CGPoint(x: w, y: h - length)); path.addLine(to: CGPoint(x: w, y: h)); path.addLine(to: CGPoint(x: w - length, y: h))
            path.move(to: CGPoint(x: length, y: h)); path.addLine(to: CGPoint(x: 0, y: h)); path.addLine(to: CGPoint(x: 0, y: h - length))
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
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
                    InkTextField(Text("Server address"), text: $server, prompt: Text(verbatim: "https://sync.example.org"), leftToRight: true)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Server address")
                }
                Section {
                    InkTextField(Text("Recovery code"), text: $code, prompt: Text(verbatim: "XXXX-XXXX-XXXX-…"), kind: .multiline,
                                 leftToRight: true)
                        .font(.system(.body, design: .monospaced))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("sync.recoveryField")
                } header: {
                    Text("Recovery code")
                } footer: {
                    Text("Twelve groups of four characters, from when sync was turned on.")
                }
                if let failure = flow.failure {
                    // In place, with the code still there to check (restore-failed).
                    Section {
                        SyncInlineError(title: "Restoring did not work", message: failure)
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                Section {
                    InkButton(variant: .quiet) {
                        flow.failure = nil
                        flow.request(.recovery(code: SyncCodes.cleaned(code), serverURL: serverURL), store: store)
                    } label: {
                        Text("Restore library")
                    }
                    .disabled(!canRestore)
                    .accessibilityIdentifier("sync.restore")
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

    /// Stops the join; the library stays as it was. Before the other
    /// device was reached, the join is stopped as soon as it starts waiting.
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
            // The dialog closes itself before an action runs: closing must not clear the join, so only Cancel does
            // (Escape runs Cancel too).
            .inkAlert(
                Text("This device already has notes"),
                isPresented: Binding(get: { flow.needsConfirmation }, set: { _ in }),
                message: Text(verbatim: L10n.tr("They move into a folder named \"\(LibrarySwitch.fromThisDeviceName)\" in the joined library and sync to your other devices.")),
                actions: [
                    InkAlertAction(Text("Cancel"), role: .cancel) { flow.pending = nil },
                    InkAlertAction(Text("Join and keep them")) { flow.isRunning = true },
                ]
            )
            .task(id: flow.isRunning) {
                guard flow.isRunning, let source = flow.pending else { return }
                do {
                    try await LibrarySwitch.run(source, store: store) { pending in
                        flow.waiting = pending
                        // Cancel was tapped while the join was still being set up.
                        if flow.isCancelled { pending.cancel() }
                    }
                    flow.isDone = true
                } catch {
                    if !flow.isCancelled { flow.failure = error.userMessage }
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

/// Covers the screen while the library comes over. A join can still be
/// stopped (Cancel) until the other device answers; a restore can't.
struct LibrarySwitchProgress: View {
    var isCancelling = false
    var onCancel: (() -> Void)?

    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            colors.scrim.ignoresSafeArea()
            VStack(spacing: Tokens.Spacing.s3) {
                ProgressView()
                    .controlSize(.large)
                Text(isCancelling ? LocalizedStringKey("Stopping…") : LocalizedStringKey("Getting your library"))
                    .font(.headline)
                Text("This takes a moment. Notes keep arriving in the background afterwards.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                if let onCancel {
                    InkButton("Cancel", variant: .secondary, role: .cancel, action: onCancel)
                        .disabled(isCancelling)
                        .accessibilityIdentifier("sync.cancelGetting")
                }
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
                    .font(.system(.largeTitle, design: .default, weight: .semibold).monospacedDigit())
                    // One line at every text size: a code broken over two lines reads as two (Phase 5, AX5).
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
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
                InkButton("Cancel", variant: .secondary, role: .cancel, action: onCancel)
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
                .font(.largeTitle)
                .imageScale(.large)
                .foregroundStyle(colors.accent)
                .accessibilityHidden(true)
            Text("You're in")
                .font(.title2.weight(.semibold))
            Text("This device is now one of your devices. The rest of your notes arrive in the background; you can start writing now.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
            InkButton("Open my library", variant: .primary) { dismiss() }
                .controlSize(.large)
                .accessibilityIdentifier("sync.openLibrary")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Tokens.Spacing.s8)
    }
}
