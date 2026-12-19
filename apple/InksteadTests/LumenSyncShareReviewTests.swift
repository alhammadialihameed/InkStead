// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// Design review 2, Sync and Share must-fixes: the state words and colours, the iPhone words, the Key missing card,
/// the export sheets' frame, and the sync states drawn for the review. With `LUMEN_SHOTS_DIR` set
/// (`TEST_RUNNER_LUMEN_SHOTS_DIR`) the states are written there as PNGs: Synced, Problem, Offline and Key missing in
/// English light and dark and in Arabic. The app shows them from `SyncInfo`; the UI tests cannot reach Problem or Key
/// missing on a simulator without touching keys, which the Lumen path must never do.
@MainActor
final class LumenSyncShareReviewTests: XCTestCase {
    private var windows: [UIWindow] = []

    override func tearDown() {
        windows.forEach { $0.isHidden = true }
        windows = []
        super.tearDown()
    }

    // MARK: Contrast

    /// "OFFLINE" and "KEY MISSING" are the warning token's text on the card: AA (4.5:1) in every theme, on the raised
    /// card and on the grouped page.
    func testTheWarningWordsPassAAOnTheirSurfaces() {
        for (name, theme) in [("light", Tokens.light), ("dark", Tokens.dark), ("paper", Tokens.paper),
                              ("hcLight", Tokens.hcLight), ("hcDark", Tokens.hcDark), ("eink", Tokens.eink)] {
            for (surfaceName, surface) in [("raised", theme.surfaceRaised), ("grouped", theme.surfaceGrouped)] {
                let ratio = Self.contrast(theme.warning, surface)
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(name) warning on \(surfaceName): \(ratio)")
            }
        }
        XCTAssertEqual(SyncHealth.offline(3).tint(Tokens.light), Tokens.light.warning, "Offline is the warning token")
    }

    func testTheGroupedCanvasIsTheSystemsGroupedGreyInLight() {
        XCTAssertEqual(Self.hex(Tokens.light.surfaceGrouped), 0xF2F2F7)
        XCTAssertNotEqual(Self.hex(Tokens.light.surfaceGrouped), Self.hex(Tokens.light.surfaceRaised),
                          "rows stand apart from the page")
    }

    // MARK: Words

    func testAnIPhoneSaysOtherDeviceInLumen() {
        XCTAssertTrue(LumenSyncWords.usesDevice(lumen: true, idiom: .phone))
        XCTAssertFalse(LumenSyncWords.usesDevice(lumen: true, idiom: .pad), "an iPad keeps the tablet words")
        XCTAssertFalse(LumenSyncWords.usesDevice(lumen: false, idiom: .phone), "the classic words stay with the flag off")
    }

    func testJoinALibrarySaysDeviceOnAnIPhone() throws {
        XCTAssertEqual(LumenSyncWords.deviceWords("Set up this tablet", device: "Set up this device", usesDevice: false),
                       LocalizedStringKey("Set up this tablet"), "an iPad keeps the tablet words")
        XCTAssertEqual(LumenSyncWords.deviceWords("Set up this tablet", device: "Set up this device", usesDevice: true),
                       LocalizedStringKey(LumenSyncStrings.tr("Set up this device")))
        let keys = ["Set up this device", "Pair with your other device", "On your other device, open Settings › Sync and devices",
                    "Type the six words from your other device", "Hold the devices about 30 cm apart.",
                    "Both screens show the same code. Tap Add on the other device.", "Your other device shows this code too:",
                    "Waiting for you to tap Add on your other device", "Point at the code on your other device",
                    "On your other device, tap Use six words under the code. Type them here in the same order.",
                    "For a device without a camera: type these words on the new device. They work once, for 5 minutes.",
                    "Nothing is shared until you tap Add. If someone photographs the code, you will see their device here and can refuse it."]
        for language in ["en", "nl", "ar"] {
            let bundle = try XCTUnwrap(Bundle(path: XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))))
            for key in keys {
                let text = bundle.localizedString(forKey: key, value: nil, table: LumenSyncStrings.table)
                if language != "en" { XCTAssertNotEqual(text, key, "\(language): \(key)") }
                XCTAssertFalse(text.localizedCaseInsensitiveContains("tablet"), "\(language): \(key)")
                XCTAssertFalse(text.contains("اللوحي"), "\(language): \(key)")
            }
        }
    }

    func testTheCountdownWaitIsALineOfItsOwn() throws {
        for language in ["en", "nl", "ar"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            for key in ["Waiting for a scan…", "Waiting for the words…", "Scan this code with your other device",
                        "Does the other device show this code?", "Key missing", "Open Inkstead on the new device"] {
                let text = bundle.localizedString(forKey: key, value: nil, table: LumenSyncStrings.table)
                XCTAssertFalse(text.hasPrefix("·"), "\(language): \(key)")
                XCTAssertFalse(text.contains(" · "), "\(language): \(key)")
                if language != "en" { XCTAssertNotEqual(text, key, "\(language): \(key)") }
            }
        }
        let arabic = try XCTUnwrap(Bundle(path: XCTUnwrap(Bundle.main.path(forResource: "ar", ofType: "lproj"))))
        XCTAssertFalse(arabic.localizedString(forKey: "Scan this code with your other device", value: nil,
                                              table: LumenSyncStrings.table).contains("اللوحي"), "no tablet on iPhone")
        XCTAssertFalse(arabic.localizedString(forKey: "Open Inkstead on the new device", value: nil,
                                              table: LumenSyncStrings.table).contains("اللوحي"), "no new tablet on iPhone")
    }

    // MARK: Views

    func testSafeModePromptUsesThePresentedThemeWithoutStartingCrashCapture() throws {
        let center = CrashCenter()
        center.safeModeShown = true
        for scheme in [ColorScheme.light, .dark] {
            let window = try host(CrashPromptView(center: center), width: 390, scheme: scheme)
            let view = try XCTUnwrap(window.rootViewController?.view)
            XCTAssertNil(center.backend)
            XCTAssertEqual(view.traitCollection.userInterfaceStyle, scheme == .dark ? .dark : .light)
            if let dir = ProcessInfo.processInfo.environment["LUMEN_SHOTS_DIR"], !dir.isEmpty {
                let folder = URL(fileURLWithPath: dir, isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let picture = UIGraphicsImageRenderer(bounds: view.bounds).image { _ in
                    view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
                }
                let name = scheme == .dark ? "safe-mode-dark.png" : "safe-mode-light.png"
                try XCTUnwrap(picture.pngData()).write(to: folder.appendingPathComponent(name))
            }
        }
    }

    func testTheKeyMissingCardAndTheExportFrameBuild() throws {
        let window = try host(NavigationStack {
            List {
                LumenSyncKeyMissingCard()
                Text(verbatim: "Restore")
            }
            .lumenSyncCanvas()
            .lumenSolidHeader(true)
        }, width: 390)
        XCTAssertGreaterThan(window.rootViewController?.view.subviews.count ?? 0, 0)
        let bar = UIHostingController(rootView: LumenExportBar { Text(verbatim: "Export") }.lumenExportPresentation(true).inkThemed())
        let size = bar.sizeThatFits(in: CGSize(width: 390, height: 400))
        XCTAssertGreaterThan(size.height, 30, "the bar has the action's height")
    }

    /// The four states of the review, drawn as the page draws them; written as PNGs with `LUMEN_SHOTS_DIR`.
    func testTheSyncStatesDraw() throws {
        let now = Int64(Date.now.timeIntervalSince1970 * 1000)
        var synced = SyncInfo(phase: .online, server: "https://sync.example.org", pending: 0,
                              lastSyncedMs: now - 120_000, deviceCount: 3, message: nil)
        synced.transports = []
        var problem = synced
        problem.phase = .error
        problem.message = "The server refused the connection."
        var offline = synced
        offline.phase = .offline
        offline.pending = 10
        let states: [(String, SyncInfo?)] = [("synced", synced), ("problem", problem), ("offline", offline), ("keymissing", nil)]
        let looks: [(String, ColorScheme, LayoutDirection, String)] = [
            ("dark-nl", .dark, .leftToRight, "nl"),
            ("light-en", .light, .leftToRight, "en"), ("dark-en", .dark, .leftToRight, "en"), ("light-ar", .light, .rightToLeft, "ar"),
        ]
        let dir = ProcessInfo.processInfo.environment["LUMEN_SHOTS_DIR"]
        // The Lumen look and each language for the drawing, put back as they were after it.
        let language = AppSettings.shared.language
        defer {
            AppSettings.shared.setLanguage(language)
        }
        for (lookName, scheme, direction, code) in looks {
            AppSettings.shared.setLanguage(AppLanguage(rawValue: code) ?? .en)
            for (stateName, info) in states {
                var sizes = [("ipad", 700.0), ("iphone", 390.0)]
                if stateName == "offline" { sizes.append(("narrow", 320.0)) }
                for (device, width) in sizes {
                    let page = NavigationStack {
                        List {
                            Section {
                                if let info {
                                    LumenSyncStatusCard(info: info, devices: [], onSyncNow: {}, onAddDevice: {})
                                } else {
                                    LumenSyncKeyMissingCard()
                                    Label("Restore with a recovery code", systemImage: "key")
                                }
                            }
                            .lumenSyncRow()
                        }
                        .listStyle(.insetGrouped)
                        .lumenSyncCanvas()
                        .navigationTitle(Text(verbatim: L10n.tr("Sync and devices")))
                        .navigationBarTitleDisplayMode(.inline)
                    }
                    .environment(\.dynamicTypeSize, device == "narrow" ? .accessibility1 : .large)
                    .environment(\.locale, Locale(identifier: code))
                    .environment(\.colorScheme, scheme)
                    .environment(\.layoutDirection, direction)
                    .environment(LibraryStore())
                    let window = try host(page, width: width, scheme: scheme)
                    guard let dir, !dir.isEmpty, let view = window.rootViewController?.view else { continue }
                    let image = UIGraphicsImageRenderer(bounds: view.bounds).image { _ in
                        view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
                    }
                    let url = URL(fileURLWithPath: dir).appendingPathComponent("\(device)-\(lookName)-state-\(stateName).png")
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try XCTUnwrap(image.pngData()).write(to: url)
                }
            }
        }
    }

    // MARK: Helpers

    private func host(_ view: some View, width: CGFloat, scheme: ColorScheme = .light) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.session.role == .windowApplication })
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: width == 320 ? 840 : 520)
        window.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
        window.rootViewController = UIHostingController(rootView: view.inkThemed())
        window.makeKeyAndVisible()
        windows.append(window)
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        return window
    }

    private static func components(_ color: SwiftUI.Color) -> (Double, Double, Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b))
    }

    private static func hex(_ color: SwiftUI.Color) -> Int {
        let (r, g, b) = components(color)
        return Int((r * 255).rounded()) << 16 | Int((g * 255).rounded()) << 8 | Int((b * 255).rounded())
    }

    /// WCAG 2 contrast ratio.
    private static func contrast(_ a: SwiftUI.Color, _ b: SwiftUI.Color) -> Double {
        func luminance(_ color: SwiftUI.Color) -> Double {
            let (r, g, b) = components(color)
            func channel(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
        }
        let (l1, l2) = (luminance(a), luminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }
}
