// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// "Connect to your server" (flow 7, own server): the server address and the
/// name other devices will see. On success the recovery code is shown once.
struct TurnOnSyncView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    @State private var server = ""
    @State private var deviceName = SyncIdentity.deviceName
    @State private var isConnecting = false
    @State private var recoveryCode: String?
    @FocusState private var focus: Field?

    private enum Field { case server, name }

    private var serverURL: String { SyncCodes.serverURL(server) }
    private var canConnect: Bool {
        SyncCodes.isValidServerURL(serverURL) && !deviceName.trimmingCharacters(in: .whitespaces).isEmpty && !isConnecting
    }

    var body: some View {
        // The code replaces the form instead of being pushed: turning sync on
        // swaps the Sync and devices list, which removes the link to this
        // screen, and a destination pushed from here then never settles.
        if let recoveryCode {
            RecoveryCodeView(mode: .firstTime(recoveryCode)) {
                // Back to Sync and devices, which now shows the status.
                dismiss()
            }
        } else {
            form
        }
    }

    /// Why the last try did not work, shown in the form (own-server-error).
    private var failure: String? { isConnecting ? nil : store.errorMessage }

    private var form: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Text("Connect to your server")
                        .font(.title3.weight(.semibold))
                    Text("Use the address of your inkstead-sync server. Your notes are encrypted before they leave this device.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .padding(.vertical, Tokens.Spacing.s1)
            }
            if let failure {
                Section {
                    SyncInlineError(title: "Your server can't be reached.", message: failure)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            Section {
                TextField(text: $server, prompt: Text(verbatim: "https://sync.example.org")) { // ink-native: moves focus field to field through a FocusState enum; InkTextField takes only a Bool focus
                    Text("Server address")
                }
                .textContentType(.URL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .environment(\.layoutDirection, .leftToRight)
                .focused($focus, equals: .server)
                .submitLabel(.next)
                .onSubmit { focus = .name }
                .accessibilityIdentifier("sync.server")
            } header: {
                Text("Server address")
            } footer: {
                Text("No server yet? inkstead-sync runs in one Docker container on a computer, a NAS or a small cloud server. The self-hosting steps are in its README.")
            }
            Section {
                TextField(text: $deviceName) { // ink-native: moves focus field to field through a FocusState enum; InkTextField takes only a Bool focus
                    Text("Device name")
                }
                .textInputAutocapitalization(.words)
                .focused($focus, equals: .name)
                .submitLabel(.go)
                .onSubmit(connect)
                .accessibilityIdentifier("sync.deviceName")
            } header: {
                Text("This device's name")
            } footer: {
                Text("Your other devices show this name, for example in the device list.")
            }
            Section {
                InkButton(variant: .quiet, action: connect) {
                    HStack {
                        Text(failure == nil ? LocalizedStringKey("Turn on sync") : LocalizedStringKey("Try again"))
                        Spacer()
                        if isConnecting { ProgressView() }
                    }
                }
                .disabled(!canConnect)
                .accessibilityIdentifier("sync.connect")
            } footer: {
                Text("The whole library is encrypted and sent to the server. You can keep writing while it uploads.")
            }
            Section {
                NavigationLink {
                    WebDavSyncSetupView()
                } label: {
                    Label("Use WebDAV or Nextcloud instead", systemImage: SyncTransport.webDav.symbol)
                }
                .disabled(isConnecting)
                .accessibilityIdentifier("sync.server.webdav")
            }
        }
        .navigationTitle(Text("Your own server"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if server.isEmpty { focus = .server }
            // An error from an earlier screen is not about this server.
            store.errorMessage = nil
        }
        // A server that can't be reached says so in the form, not in an alert over it.
        .storeErrorAlert(store, showsAlert: false)
    }

    private func connect() {
        guard canConnect else { return }
        focus = nil
        store.errorMessage = nil
        isConnecting = true
        let url = serverURL
        let name = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let code = await store.enableSync(serverURL: url, deviceName: name)
            isConnecting = false
            recoveryCode = code
        }
    }
}

/// The recovery code (SYN-08): shown once when sync is turned on, and again
/// from Settings after Face ID, Touch ID or the passcode.
struct RecoveryCodeView: View {
    enum Mode: Hashable {
        case firstTime(String)
        case reveal
    }

    let mode: Mode
    var onSaved: (() -> Void)?

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var code: String?
    @State private var copied = false
    @State private var failed = false
    /// Why the code could not be read, when the core said.
    @State private var failure: String?
    /// The one-page PDF for Save as file.
    @State private var fileURL: URL?
    @State private var shareAnchor = ShareAnchor()
    /// After I saved it: two parts of the code typed back (recovery-confirm).
    @State private var check: RecoveryCheck?
    @State private var typed = ["", ""]
    @State private var checkFailed = false
    @State private var confirmsSkip = false

    init(mode: Mode, onSaved: (() -> Void)? = nil) {
        self.mode = mode
        self.onSaved = onSaved
        if case .firstTime(let code) = mode {
            _code = State(initialValue: code)
        }
    }

    var body: some View {
        ScrollView {
            if let check {
                checkForm(check)
                    .padding(Tokens.Spacing.s6)
                    .frame(maxWidth: 560, alignment: .leading)
                    .frame(maxWidth: .infinity)
            } else {
                codePage
            }
        }
        .background(colors.surface)
        .navigationTitle(Text("Recovery code"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isFirstTime)
        .interactiveDismissDisabled(isFirstTime)
        .task {
            if case .reveal = mode, code == nil { await reveal() }
        }
        // Not in the app switcher's picture while the code is on screen, with or without the app lock.
        .onAppear { AppLockController.shared.secretShown() }
        .onDisappear { AppLockController.shared.secretHidden() }
        .task(id: code) {
            guard let code else { return }
            fileURL = RecoveryCodeFile.write(code)
        }
        // The file holds the code: it leaves with the page.
        .onDisappear { if let fileURL { try? FileManager.default.removeItem(at: fileURL) } }
        .inkAlert(
            Text("Skip checking the code?"),
            isPresented: $confirmsSkip,
            message: Text("If something is written down wrong, the code won't work when you need it."),
            actions: [
                InkAlertAction(Text("Type it back"), role: .cancel),
                InkAlertAction(Text("Skip for now")) { onSaved?() },
            ]
        )
    }

    private var codePage: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Text("Your recovery code")
                    .font(.title2.weight(.semibold))
                Text("If you lose every device, this code is the only way back to your notes. Anyone with this code and your server address can read your notes, so keep it private, away from this device.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            }

            if let code {
                codeCard(code)
            } else if failed {
                ContentUnavailableView {
                    Label("The code can't be shown", systemImage: "lock")
                } description: {
                    if let failure {
                        Text(verbatim: failure)
                    } else {
                        Text("Confirm with Face ID, Touch ID or your passcode to see it.")
                    }
                } actions: {
                    InkButton("Try again", variant: .secondary) { Task { await reveal() } }
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }

            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                hint("pencil.and.list.clipboard", "Write it down and keep it with your important papers.")
                hint("key", "Or save it in your password manager.")
                hint("exclamationmark.triangle", "Anyone with this code and your server address can read your notes.")
            }

            if case .firstTime = mode {
                InkButton(variant: .primary) {
                    savedIt()
                } label: {
                    Text("I saved it")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .disabled(code == nil)
                .accessibilityIdentifier("sync.recoverySaved")
            }
        }
        .padding(Tokens.Spacing.s6)
        .frame(maxWidth: 560, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    /// I saved it asks for two parts back before closing, so a copy with a
    /// mistake shows now and not when it is needed (SYN-08).
    private func savedIt() {
        guard let code, let next = RecoveryCheck(code: code) else {
            onSaved?()
            return
        }
        typed = ["", ""]
        checkFailed = false
        withInkAnimation(Tokens.Motion.crossfade) { check = next }
    }

    private func checkForm(_ check: RecoveryCheck) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Text("Check your recovery code")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(check.isWords ? LocalizedStringKey("Type two of the words, so you know your copy is right.")
                     : LocalizedStringKey("Type two of the groups, so you know your copy is right."))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                Text(verbatim: check.isWords
                     ? L10n.tr("Words \(check.positions[0] + 1) and \(check.positions[1] + 1) of \(check.count).")
                     : L10n.tr("Groups \(check.positions[0] + 1) and \(check.positions[1] + 1) of \(check.count)."))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
            }
            ForEach(0..<2, id: \.self) { index in
                InkTextField(Text(verbatim: check.isWords
                                  ? L10n.tr("Word \(check.positions[index] + 1)") : L10n.tr("Group \(check.positions[index] + 1)")),
                             text: $typed[index], leftToRight: true)
                    .font(.system(.body, design: .monospaced))
                    .textInputAutocapitalization(check.isWords ? .never : .characters)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("sync.recoveryCheck.\(index + 1)")
            }
            if checkFailed {
                Text("That doesn't match the code. Look at your copy again.")
                    .font(.footnote)
                    .foregroundStyle(colors.danger)
                    .accessibilityIdentifier("sync.recoveryCheck.wrong")
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s2) { checkButtons(check) }
                VStack(spacing: Tokens.Spacing.s2) { checkButtons(check) }
            }
        }
    }

    @ViewBuilder
    private func checkButtons(_ check: RecoveryCheck) -> some View {
        InkButton(variant: .secondary) {
            confirmsSkip = true
        } label: {
            Text("Skip")
                .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("sync.recoveryCheck.skip")
        InkButton(variant: .primary) {
            if check.matches(typed) {
                onSaved?()
            } else {
                withInkAnimation(Tokens.Motion.crossfade) { checkFailed = true }
            }
        } label: {
            Text("Check")
                .frame(maxWidth: .infinity)
        }
        .disabled(typed.contains { $0.trimmingCharacters(in: .whitespaces).isEmpty })
        .accessibilityIdentifier("sync.recoveryCheck.done")
    }

    private var isFirstTime: Bool {
        if case .firstTime = mode { return true }
        return false
    }

    private func codeCard(_ code: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(verbatim: code)
                .font(.system(.title3, design: .monospaced).weight(.medium))
                .foregroundStyle(colors.onSurface)
                .textSelection(.enabled)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.layoutDirection, .leftToRight)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(Text(verbatim: code.map { String($0) }.joined(separator: " ")))
                .accessibilityIdentifier("sync.recoveryCode")
            HStack(spacing: Tokens.Spacing.s2) {
                InkButton(variant: .secondary) {
                    copy(code)
                } label: {
                    Label(copied ? LocalizedStringKey("Copied") : LocalizedStringKey("Copy"), systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .accessibilityIdentifier("sync.recoveryCopy")
                if let fileURL {
                    // A one-page PDF with the code and its QR code, saved where the person picks (Files, AirDrop, print).
                    InkButton(variant: .secondary) { shareAnchor.share(.secretFile(fileURL)) } label: {
                        Label("Save as file", systemImage: "square.and.arrow.down")
                    }
                    .accessibilityIdentifier("sync.recoverySaveFile")
                    .shareAnchor(shareAnchor)
                }
            }
            if copied {
                Text("Recovery code copied. The clipboard clears in 1 minute.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .transition(.inkFade)
            }
        }
        .padding(Tokens.Spacing.s4)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
    }

    private func hint(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        Label {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(colors.onSurface)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(colors.onSurfaceMuted)
        }
    }

    /// Copies for this device only, and only for a few minutes: the code
    /// should not travel to other devices through the clipboard.
    private func copy(_ code: String) {
        UIPasteboard.general.setItems(
            [[UTType.plainText.identifier: code]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(RecoveryCheck.clipboardSeconds)]
        )
        withInkAnimation(Tokens.Motion.crossfade) { copied = true }
    }

    private func reveal() async {
        failed = false
        failure = nil
        // SYN-08: only after Face ID, Touch ID or the passcode. A device without a passcode can't check who is
        // holding it, so the code waits until one is set.
        guard DeviceOwner.canConfirm else {
            failure = UIDevice.current.userInterfaceIdiom == .pad ? L10n.tr("Set a passcode for this iPad in Settings to see the recovery code.")
                : L10n.tr("Set a passcode for this iPhone in Settings to see the recovery code.")
            failed = true
            return
        }
        guard await DeviceOwner.confirm(reason: L10n.tr("Show the recovery code")) else {
            failed = true
            return
        }
        guard let backend = store.backend else { failed = true; return }
        do {
            code = try await Task.detached(priority: .userInitiated) { try backend.recoveryCode() }.value
        } catch {
            // Shown in place of the code, where the person is looking.
            failure = error.userMessage
            failed = true
        }
    }
}

/// Typing two parts of the recovery code back (flow 7, recovery-confirm):
/// which two, and whether what was typed matches.
struct RecoveryCheck: Equatable {
    /// How long a copied code stays on the clipboard (recovery-copied).
    static let clipboardSeconds: TimeInterval = 60

    let parts: [String]
    /// The two parts asked for, 0-based and in order.
    let positions: [Int]

    var count: Int { parts.count }
    /// Twelve words (decision 3) rather than groups of letters and digits.
    var isWords: Bool {
        parts.allSatisfy { $0.allSatisfy(\.isLetter) } && parts.contains { $0.contains(where: \.isLowercase) }
    }

    /// Nil for a code too short to ask two parts of.
    init?(code: String, pick: (Int) -> [Int] = RecoveryCheck.randomPair) {
        let parts = RecoveryCheck.parts(code)
        guard parts.count >= 2 else { return nil }
        let picked = pick(parts.count)
        guard picked.count == 2, picked[0] != picked[1], picked.allSatisfy({ parts.indices.contains($0) }) else { return nil }
        self.parts = parts
        positions = picked.sorted()
    }

    /// The code's parts, split at spaces, line breaks and dashes.
    static func parts(_ code: String) -> [String] {
        code.split(whereSeparator: { $0.isWhitespace || $0 == "-" }).map(String.init)
    }

    static func randomPair(_ count: Int) -> [Int] {
        Array((0..<count).shuffled().prefix(2))
    }

    /// Both typed parts match, ignoring case and spaces around them.
    func matches(_ typed: [String]) -> Bool {
        guard typed.count == 2 else { return false }
        return zip(positions, typed).allSatisfy { position, text in
            text.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(parts[position]) == .orderedSame
        }
    }
}

/// Save as file (recovery-saved): a one-page PDF with the code, its QR code
/// and what it is for, written to a temporary file the share sheet saves.
enum RecoveryCodeFile {
    static func write(_ code: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(L10n.tr("Recovery code") + ".pdf")
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 56
        let width = page.width - margin * 2
        let data = UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            context.beginPage()
            var y = margin
            func draw(_ text: String, _ font: UIFont, gap: CGFloat) {
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black] // ink-content: printed on paper
                let box = (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                         options: .usesLineFragmentOrigin, attributes: attributes, context: nil)
                (text as NSString).draw(with: CGRect(x: margin, y: y, width: width, height: box.height),
                                        options: .usesLineFragmentOrigin, attributes: attributes, context: nil)
                y += ceil(box.height) + gap
            }
            draw(L10n.tr("Inkstead recovery code"), .systemFont(ofSize: 24, weight: .semibold), gap: 12)
            draw(L10n.tr("If you lose every device, this code is the only way back to your notes. Keep it with your important papers."),
                 .systemFont(ofSize: 13), gap: 24)
            draw(RecoveryCheck.parts(code).joined(separator: "  "), .monospacedSystemFont(ofSize: 18, weight: .medium), gap: 24)
            if let qr = QRCode.image(for: code) {
                let side: CGFloat = 180
                context.cgContext.interpolationQuality = .none
                qr.draw(in: CGRect(x: margin, y: y, width: side, height: side))
                y += side + 24
            }
            draw(L10n.tr("Anyone with this code and your server address can read your notes."), .systemFont(ofSize: 13), gap: 0)
        }
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            return url
        } catch {
            return nil
        }
    }
}
