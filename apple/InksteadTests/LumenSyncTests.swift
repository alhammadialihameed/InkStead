// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The Lumen look of Sync and devices: behind its own flag (off by default), presentation only. Pairing, keys and
/// end-to-end encryption run exactly as before (ADR 0002): the Lumen views reach no core, key or Keychain API; every
/// action they show is a closure of the classic page or the same `store` call it makes.
@MainActor
final class LumenSyncTests: XCTestCase {
    func testHealthyGradientFollowsGlowVisibility() {
        for mask in 0..<16 {
            XCTAssertEqual(LumenSyncRow.showsGradient(healthy: mask & 1 != 0, increasedContrast: mask & 2 != 0,
                                                       differentiate: mask & 4 != 0, eink: mask & 8 != 0), mask == 1)
        }
    }

    private let suiteName = "LumenSyncTests"

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testSyncUsesLumenByDefault() {
        XCTAssertTrue(LumenFlags.shared.sync)
        XCTAssertEqual(LumenArea.sync.key, "lumen.sync")
    }

    /// #1230: the status changes by itself while the page is open; the rows under the card must stay where they are.
    func testTheStatusCardIsAsTallInEveryState() {
        var info = SyncInfo.off
        info.server = "https://sync.example.org"
        info.deviceCount = 3
        info.configured = [.server]
        info.phase = .online
        for width in [340.0, 700.0] {
            for size in [DynamicTypeSize.large, .accessibility3] {
                let heights = info.statesByItself.map { state in
                    let card = LumenSyncStatusCard(info: state, devices: [], onSyncNow: {}, onAddDevice: {})
                        .environment(\.horizontalSizeClass, width > 500 ? .regular : .compact)
                        .environment(\.dynamicTypeSize, size)
                        .frame(width: width)
                    return UIHostingController(rootView: card).sizeThatFits(in: CGSize(width: width, height: 5000)).height
                }
                XCTAssertGreaterThan(heights[0], 80)
                XCTAssertLessThanOrEqual((heights.max() ?? 0) - (heights.min() ?? 0), 0.5, "\(width) \(size): \(heights)")
            }
        }
    }

    func testTheStatesThatChangeByThemselvesAreAllDifferent() {
        var info = SyncInfo.off
        info.server = "https://sync.example.org"
        info.configured = [.server]
        let states = info.statesByItself.map(\.health)
        XCTAssertEqual(states, [.upToDate, .sending(1), .connecting, .offline(0), .attention(nil)])
    }

    /// The Lumen files draw; they do not pair, sign in, revoke or touch keys. A word from this list in them would mean
    /// the Lumen path does something the classic path doesn't.
    func testTheLumenViewsReachNoCoreOrKeyAPI() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Sync")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        let forbidden = ["backend", "SecretStore", "Keychain", "revokeDevice", "pair(", "confirmPairing", "enableSync",
                         "disableSync", "recoveryCode", "DeviceOwner", "signIn", "kSec"]
        for file in files {
            let code = try String(contentsOf: file, encoding: .utf8)
                .split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            for word in forbidden {
                XCTAssertFalse(code.contains(word), "\(file.lastPathComponent) uses \(word)")
            }
        }
    }

    /// The status card's buttons call what they are given: Sync now and Add a device of the classic page.
    func testTheStatusCardCallsTheActionsItIsGiven() {
        var synced = 0, added = 0
        let card = LumenSyncStatusCard(info: .off, devices: [], onSyncNow: { synced += 1 }, onAddDevice: { added += 1 })
        card.onSyncNow()
        card.onAddDevice()
        XCTAssertEqual(synced, 1)
        XCTAssertEqual(added, 1)
        let host = UIHostingController(rootView: card.environment(LibraryStore()).inkThemed())
        host.view.frame = CGRect(x: 0, y: 0, width: 700, height: 300)
        host.view.layoutIfNeeded()
    }

    func testOverlineExcludesThisDevice() {
        XCTAssertTrue(LumenSyncStatusCard.overline(deviceCount: 4).contains(L10n.number(3)))
        XCTAssertEqual(LumenSyncStatusCard.overline(deviceCount: 0), LumenSyncStatusCard.overline(deviceCount: 1))
    }

    func testDevicesAndActiveMethodsUseTheirOwnIdentity() {
        XCTAssertEqual(LumenSync.symbol(platform: "ios"), "iphone")
        XCTAssertEqual(LumenSync.symbol(platform: "ipados"), "ipad")
        XCTAssertNotEqual(LumenSync.symbol(platform: "android"), LumenSync.symbol(platform: "ipados"))
        var info = SyncInfo.off
        XCTAssertTrue(LumenSync.routes(info).isEmpty)
        info.transports = [.lan, .webDav, .lan]
        XCTAssertEqual(LumenSync.routes(info), [.lan, .webDav])
    }

    /// TestFlight: "Same Wi-Fi only" chosen, the app closed and opened again with no other device nearby. Nothing
    /// is connected, but How your devices sync still lists the chosen way instead of nothing.
    func testRoutesListTheChosenWaysAlsoWhileNoneIsConnected() {
        var info = SyncInfo.off
        info.phase = .offline
        info.configured = [.iCloud, .lan]
        XCTAssertEqual(LumenSync.routes(info), [.lan, .iCloud])
        info.transports = [.server]
        XCTAssertEqual(LumenSync.routes(info), [.server, .lan, .iCloud])
    }

    func testDevicesTakeTheirPlatformsTile() {
        XCTAssertEqual(LumenSync.tile(platform: "ipados", colors: Tokens.light), Tokens.light.accentFill)
        XCTAssertEqual(LumenSync.tile(platform: "android", colors: Tokens.light), LumenSyncArt.android)
        XCTAssertEqual(LumenSync.tile(platform: "harmonyos", colors: Tokens.light), LumenSyncArt.slate)
    }

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Sync/LumenSync.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
