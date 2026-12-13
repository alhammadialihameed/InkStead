// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// Lumen Settings (`LumenFlags.settings`): off by default, every group on the list once, the Lumen rows saving the same
/// settings under the same keys as the classic rows, and the lock cover still covering everything with the flag on.
@MainActor
final class LumenSettingsTests: XCTestCase {
    func testIconCatalogAndPreviewsMatchTheSystemNames() throws {
        let icons = try XCTUnwrap(Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])
        let alternates = try XCTUnwrap(icons["CFBundleAlternateIcons"] as? [String: Any])
        XCTAssertEqual(Set(alternates.keys), Set(LumenAppIcon.allCases.compactMap(\.alternateName)))
        XCTAssertNil(LumenAppIcon.arch.alternateName)
        for icon in LumenAppIcon.allCases {
            XCTAssertNotNil(UIImage(named: icon.preview))
            XCTAssertFalse(icon.title.isEmpty)
        }
    }

    func testFailedIconChangeKeepsSelectionAndDefaultUsesNil() async {
        let selection = LumenIconSelection(current: "PaperArch")
        await selection.choose(.paper) { _ in XCTFail("Already selected") }
        await selection.choose(.light) { name in
            XCTAssertEqual(name, "LightOn")
            XCTAssertEqual(selection.current, "PaperArch")
            throw CocoaError(.userCancelled)
        }
        XCTAssertEqual(selection.current, "PaperArch")
        XCTAssertTrue(selection.failed)
        XCTAssertFalse(selection.busy)
        await selection.choose(.arch) { name in XCTAssertNil(name) }
        XCTAssertFalse(selection.failed)
        XCTAssertNil(selection.current)
    }

    private var suites: [String] = []

    // The test host can retain the language used for the last review screenshot.
    private func expected(_ english: String, nl: String, ar: String) -> String {
        switch AppSettings.shared.languageCode {
        case "nl": nl
        case "ar": ar
        default: english
        }
    }

    override func tearDown() {
        for name in suites { UserDefaults.standard.removePersistentDomain(forName: name) }
        suites = []
        super.tearDown()
    }

    /// An empty suite of its own, and its name.
    private func freshSuite(_ tag: String = #function) -> (UserDefaults, String) {
        let name = "LumenSettingsTests.\(tag).\(suites.count)"
        suites.append(name)
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return (defaults, name)
    }

    /// Everything saved in the suite `name`, as text.
    private func saved(_ defaults: UserDefaults, name: String) -> [String: String] {
        (defaults.persistentDomain(forName: name) ?? [:]).mapValues { "\($0)" }
    }

    // MARK: The flag

    func testTheSettingsFlagIsOffByDefaultAndKeptOnThisDevice() {
        let (suite, _) = freshSuite()
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: [])
        XCTAssertFalse(flags.settings)
        XCTAssertEqual(LumenArea.settings.key, "lumen.settings")
        XCTAssertEqual(LumenFlags.argument(for: .settings), "-lumen.settings")
        flags.set(.settings, true)
        XCTAssertTrue(LumenFlags(defaults: suite, allOn: false, launched: []).settings)
        // Developer also lists the switch for the full navigation layout.
        XCTAssertTrue(LumenArea.allCases.contains(.extraPlaces))
        XCTAssertEqual(LumenArea.extraPlaces.title, expected("Extra places", nl: "Extra plekken", ar: "أماكن إضافية"))
        XCTAssertEqual(LumenSettingsStrings.tr("App lock"), expected("App lock", nl: "App-vergrendeling", ar: "قفل التطبيق"))
    }

    // MARK: The list

    func testTheLumenListHoldsEveryGroupOnceInTheClassicOrder() {
        let listed = LumenSettingsRoot.sections.flatMap { $0 }
        XCTAssertEqual(listed, SettingsGroup.allCases)
        XCTAssertEqual(LumenSettingsRoot.sections[2].last, .audio)
        XCTAssertEqual(LumenSettingsRoot.sections[3], [.study])
        XCTAssertEqual(SettingsGroup.study.lumenTile.symbol, "rectangle.stack")
        XCTAssertTrue(LumenSettingsRoot.sections.allSatisfy { !$0.isEmpty })
        for group in SettingsGroup.allCases {
            XCTAssertFalse(group.lumenTile.symbol.isEmpty, "\(group) has no tile")
        }
    }

    func testTilesDropTheirHueWithIncreaseContrastAndInEInk() {
        XCTAssertFalse(LumenSettingsTileLook.isPlain(increasedContrast: false, eink: false))
        XCTAssertTrue(LumenSettingsTileLook.isPlain(increasedContrast: true, eink: false))
        XCTAssertTrue(LumenSettingsTileLook.isPlain(increasedContrast: false, eink: true))
    }

    #if DEBUG
    func testDeveloperOpensAsAPageOfAbout() {
        XCTAssertEqual(SettingsPage.developer.place.group, .about)
        XCTAssertEqual(SettingsPage.developer.place.push, .developer)
    }
    #endif

    // MARK: Theme: the same key and values as the classic theme cards

    func testOnlyAudioGetsADifferentGroupName() {
        for group in SettingsGroup.allCases {
            XCTAssertEqual(group.title != group.lumenTitle, group == .audio)
        }
    }

    func testThemeSegmentsShowEveryTheme() {
        XCTAssertEqual(LumenThemeSegment(.light), .light)
        XCTAssertEqual(LumenThemeSegment(.paper), .light)
        XCTAssertEqual(LumenThemeSegment(.dark), .dark)
        XCTAssertEqual(LumenThemeSegment(.system), .automatic)
        // Every theme the classic cards offer can be chosen in Lumen.
        let reachable = Set(LumenThemeSegment.allCases.flatMap { [$0.theme(paper: false), $0.theme(paper: true)] })
        XCTAssertEqual(reachable, Set(AppTheme.allCases))
        // Warm paper turns only Light warm; Dark and Automatic stay.
        XCTAssertEqual(LumenThemeSegment.theme(from: .light, paper: true), .paper)
        XCTAssertEqual(LumenThemeSegment.theme(from: .paper, paper: false), .light)
        XCTAssertEqual(LumenThemeSegment.theme(from: .dark, paper: true), .dark)
        XCTAssertEqual(LumenThemeSegment.theme(from: .system, paper: true), .system)
        // Light keeps Paper when it is on.
        XCTAssertEqual(LumenThemeSegment.light.theme(paper: true), .paper)
    }

    /// Each Lumen theme choice saves exactly what the classic card for that theme saves: the same keys, the same values.
    func testLumenThemeChoicesSaveWhatTheClassicCardsSave() {
        for start in AppTheme.allCases {
            for segment in LumenThemeSegment.allCases {
                for paper in [false, true] {
                    let (lumen, lumenName) = freshSuite("lumen")
                    let (classic, classicName) = freshSuite("classic")
                    AppSettings(defaults: lumen).setTheme(start)
                    AppSettings(defaults: classic).setTheme(start)
                    // Lumen: the segment, then the Warm paper switch, as the card applies them.
                    let afterSegment = segment.theme(paper: start == .paper)
                    AppSettings(defaults: lumen).setTheme(afterSegment)
                    let chosen = LumenThemeSegment.theme(from: afterSegment, paper: paper)
                    AppSettings(defaults: lumen).setTheme(chosen)
                    // Classic: the card of the theme Lumen ended on.
                    AppSettings(defaults: classic).setTheme(chosen)
                    XCTAssertEqual(saved(lumen, name: lumenName), saved(classic, name: classicName),
                                   "\(start) → \(segment), paper \(paper)")
                    XCTAssertEqual(Set(saved(lumen, name: lumenName).keys), ["ui.theme"])
                    XCTAssertEqual(AppSettings(defaults: lumen).theme, chosen)
                }
            }
        }
    }

    // MARK: App lock: the same controller calls

    func testLockAfterSegmentsAreTheFourTimesWithTheClassicSpokenNames() {
        XCTAssertEqual(AppLockAfter.allCases.map(\.rawValue), [0, 1, 5, 15])
        XCTAssertEqual(LumenLockAfterText.short(.immediately), expected("Right away", nl: "Meteen", ar: "فورًا"))
        XCTAssertEqual(LumenLockAfterText.short(.fiveMinutes), expected("5 min", nl: "5 min", ar: "5 د"))
        XCTAssertEqual(LumenLockAfterText.short(.fifteenMinutes), expected("15 min", nl: "15 min", ar: "15 د"))
    }

    /// The Lumen Lock after row calls `setAfter` on the controller as the classic picker does: the same protected key,
    /// the same value, for every time.
    func testLumenLockAfterSavesTheSameProtectedSetting() async {
        for after in AppLockAfter.allCases {
            let (lumen, lumenName) = freshSuite("lumenLock")
            let (classic, classicName) = freshSuite("classicLock")
            let lumenController = AppLockController(defaults: lumen)
            let classicController = AppLockController(defaults: classic)
            await LumenLockAfterRow.choose(after, on: lumenController)
            await classicController.setAfter(after)
            XCTAssertEqual(lumen.string(forKey: AppLockRules.key), classic.string(forKey: AppLockRules.key), "\(after)")
            XCTAssertEqual(AppLockController(defaults: lumen).value.afterMinutes, after.rawValue)
            XCTAssertEqual(saved(lumen, name: lumenName), saved(classic, name: classicName))
            XCTAssertEqual(Set(saved(lumen, name: lumenName).keys), [AppLockRules.key])
        }
    }

    // MARK: The lock cover with the flag on

    /// With Lumen on, the lock screen and the app switcher's shield still cover the whole window: drawn over a red
    /// page, not one point of red shows through.
    func testLumenLockCoverAndShieldAreOpaque() throws {
        let flags = LumenFlags.shared
        let wasOn = flags.saved.contains(.settings)
        flags.set(.settings, true)
        defer { flags.set(.settings, wasOn) }
        XCTAssertTrue(flags.settings)

        let controller = AppLockController(defaults: freshSuite().0)
        let size = CGSize(width: 390, height: 700)
        // The check itself: the red page alone is all red.
        let page = ImageRenderer(content: Color(red: 1, green: 0, blue: 0).frame(width: size.width, height: size.height))
        page.scale = 1
        XCTAssertEqual(Self.redPixels(in: try XCTUnwrap(page.cgImage)), Int(size.width * size.height))
        for (name, cover) in [
            ("lock screen", AnyView(AppLockScreen(controller: controller, active: false))),
            ("shield", AnyView(AppLockShield())),
        ] {
            let renderer = ImageRenderer(content: ZStack {
                Color(red: 1, green: 0, blue: 0)
                cover
            }
            .frame(width: size.width, height: size.height)
            .inkThemed())
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.cgImage, name)
            XCTAssertEqual(Self.redPixels(in: image), 0, "red shows through the \(name)")
        }
    }

    func testSettingsRowStacksTileAtAccessibilitySizes() {
        XCTAssertFalse(LumenSettingsRowLayout.stacksTile(.large))
        XCTAssertFalse(LumenSettingsRowLayout.stacksTile(.xxxLarge))
        XCTAssertTrue(LumenSettingsRowLayout.stacksTile(.accessibility1))
        XCTAssertTrue(LumenSettingsRowLayout.stacksTile(.accessibility5))
    }

    /// Pure red pixels in `image`.
    private static func redPixels(in image: CGImage) -> Int {
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var count = 0
        for i in stride(from: 0, to: data.count, by: 4) where data[i] > 240 && data[i + 1] < 20 && data[i + 2] < 20 {
            count += 1
        }
        return count
    }
}
