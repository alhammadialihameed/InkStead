// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Security
import SwiftUI

/// Strings of the AI screens, in Resources/AI.xcstrings (English, Dutch,
/// Arabic).
enum AIL10n {
    static let table = "AI"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    /// Why AI can't answer here: the switch is off (AUD-22), or no engine is chosen.
    static func offText(_ service: AIService) -> String {
        service.aiState.enabled
            ? tr("AI is off. Choose an engine in Settings › Speech and AI.")
            : tr("AI is off. Turn on AI features in Settings › Speech and AI.")
    }

    /// A key with `%@` or `%lld` placeholders, filled in the app's locale.
    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension Text {
    /// An AI string as a `Text`.
    init(ai key: String) {
        self.init(verbatim: AIL10n.tr(key))
    }
}

/// API keys in the Keychain (AUD-15): this device only, readable while
/// the device is unlocked, never synced and never written by the core.
enum AIKeyStore {
    private static let service = "org.inkstead.app.ai"

    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
        ]
    }

    static func key(for id: String) -> String? {
        var q = query(id)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func hasKey(for id: String) -> Bool {
        !(key(for: id) ?? "").isEmpty
    }

    @discardableResult
    static func setKey(_ key: String?, for id: String) -> Bool {
        SecItemDelete(query(id) as CFDictionary)
        guard let key, !key.isEmpty, let data = key.data(using: .utf8) else { return true }
        var q = query(id)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
}

/// The managed setting (AUD-20): a school or company can turn off external
/// engines with the managed app configuration key `disableExternalAI`.
enum AIManaged {
    static let key = "com.apple.configuration.managed"

    /// Why external engines are off, if they are.
    enum Restriction {
        case none
        /// The school or company turned them off.
        case organization
        /// This start has an argument for the managed settings, which would hide the real ones. They are off until a
        /// start without it. Nothing is saved: the core keeps the switch only while the app runs.
        case argument

        /// The reason as the AI settings show it; nil when external engines are on.
        var text: String? {
            switch self {
            case .none: nil
            case .organization: AIL10n.tr("Your organization turned off external engines on this device.")
            case .argument: AIL10n.tr("External engines are off because Inkstead was started with special settings. Close Inkstead and open it normally to use them.")
            }
        }
    }

    static var restriction: Restriction { restriction(in: .standard) }

    /// Use the full defaults search because the system may keep managed settings outside the saved domain.
    static func restriction(in defaults: UserDefaults) -> Restriction {
        if ProtectedSettings.ignoresArgument(for: key) { return .argument }
        guard let raw = defaults.object(forKey: key) else { return .none }
        guard let managed = raw as? [String: Any] else { return .organization }
        return disables(managed["disableExternalAI"]) ? .organization : .none
    }

    /// Whether a managed `disableExternalAI` value turns external AI off. On: true, 1 or "true". Off: false, 0 or
    /// "false", or no value. Any other value that is there restricts: the organization meant something, so the safe
    /// side.
    static func disables(_ value: Any?) -> Bool {
        switch value {
        case nil: false
        case let flag as Bool: flag
        case let number as NSNumber: number.doubleValue != 0
        case let text as String:
            text.lowercased() != "false" && text != "0"
        default: true
        }
    }

    static var externalDisabled: Bool { restriction != .none }
}

extension AIEngineKind {
    var title: String {
        switch self {
        case .local: AIL10n.tr("Local model")
        case .system: AIL10n.tr("System model")
        case .openaiCompatible: AIL10n.tr("Own API key")
        case .ownServer: AIL10n.tr("Own server")
        case .off: AIL10n.tr("Off")
        }
    }

    var hint: String {
        switch self {
        case .local: AIL10n.tr("Runs on this device and works offline.")
        case .system: AIL10n.tr("The model of the operating system. Results may differ per device.")
        case .openaiCompatible: AIL10n.tr("Any provider with your own key. Text is sent only after you agree.")
        case .ownServer: AIL10n.tr("An OpenAI-compatible server on your own network, such as the llama.cpp server.")
        case .off: AIL10n.tr("All AI features are hidden.")
        }
    }
}

extension AIConsentMode {
    var title: String {
        switch self {
        case .request: AIL10n.tr("Ask on every request")
        case .session: AIL10n.tr("Ask once per session")
        case .note: AIL10n.tr("Ask once per note")
        }
    }
}

extension AISummaryFormat {
    var title: String {
        switch self {
        case .short: AIL10n.tr("Short")
        case .keyPoints: AIL10n.tr("Key points")
        case .detailed: AIL10n.tr("Detailed")
        case .actionItems: AIL10n.tr("Action items")
        }
    }
}

extension AIScope {
    var title: String {
        switch self {
        case .note: AIL10n.tr("This note")
        case .folder: AIL10n.tr("This folder")
        case .library: AIL10n.tr("Everything")
        }
    }
}

enum AILanguageChoice {
    static let all = ["source", "nl", "en", "ar"]

    static func title(_ code: String) -> String {
        switch code {
        case "nl": AIL10n.tr("Dutch")
        case "en": AIL10n.tr("English")
        case "ar": AIL10n.tr("Arabic")
        default: AIL10n.tr("Same as source")
        }
    }
}

extension AIFailure {
    /// The text to show.
    var message: String {
        switch self {
        case .noConsent: AIL10n.tr("Nothing was sent.")
        case .http(let status, let detail): AIL10n.format("The engine answered with error %lld: %@", Int(status), detail)
        case .network(let detail): AIL10n.format("Can't reach the engine: %@", detail)
        case .notAvailable(let detail), .blocked(let detail), .noText(let detail), .other(let detail): detail
        }
    }
}

extension AIPassage {
    /// "Biology › Cells", "Lab, page 2", "Lecture, 12:34", in the app's
    /// language.
    var displayLabel: String {
        let name = LibraryPath.stem(path)
        switch anchor.kind {
        case .line:
            if let heading = anchor.heading, heading != name { return "\(name) › \(heading)" }
            return name
        case .page, .docPage:
            return AIL10n.format("%@, page %lld", name, Int(anchor.page) + 1)
        case .time:
            return "\(name), \(AudioTime.clock(UInt64(max(0, anchor.atMs))))"
        case .selection:
            return name
        }
    }

    var symbol: String {
        switch kind {
        case .note, .selection: "doc.text"
        case .handwriting: "pencil.and.scribble"
        case .pdf, .ocr: "doc.richtext"
        case .transcript: "waveform"
        }
    }
}

extension String {
    /// Right-to-left when most letters are Arabic or Hebrew (AUD-16, RTL).
    var isMostlyRightToLeft: Bool {
        var rtl = 0
        var ltr = 0
        for scalar in unicodeScalars where CharacterSet.letters.contains(scalar) {
            switch scalar.value {
            case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF: rtl += 1
            default: ltr += 1
            }
        }
        return rtl > ltr
    }
}
