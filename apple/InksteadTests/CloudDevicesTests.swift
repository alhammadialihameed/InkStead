// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Settings › Sync and devices for a library in iCloud Drive or another
/// cloud folder (#176): the device list and Add a device.
final class CloudDevicesTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func device(_ id: String, name: String = "", platform: String = "", minutesAgo: Double? = nil,
                        thisDevice: Bool = false) -> CloudFolderDevice {
        let ms = minutesAgo.map { Int64((now.timeIntervalSince1970 - $0 * 60) * 1000) } ?? 0
        return CloudFolderDevice(id: id, name: name, platform: platform, lastWriteMs: ms, isThisDevice: thisDevice)
    }

    func testBothDevicesAreListedWithTheirLastSyncInTheCoresOrder() {
        let rows = CloudDevicesModel.rows([
            device("ipad", name: "Ali's iPad", platform: "ipados", minutesAgo: 0, thisDevice: true),
            device("phone", name: "Ali's iPhone", platform: "ios", minutesAgo: 2),
            device("tab", name: "Galaxy Tab", platform: "android", minutesAgo: 90),
        ], now: now)
        XCTAssertEqual(rows.map(\.id), ["ipad", "phone", "tab"])
        XCTAssertEqual(rows[0].status, CD.tr("This device"))
        XCTAssertTrue(rows[0].isThisDevice)
        let when = SyncTime.relative(now.addingTimeInterval(-120), now: now).localizedLowercase
        XCTAssertEqual(rows[1].status, CD.tr("Last synced \(when)"))
        XCTAssertNotEqual(rows[1].status, rows[2].status)
        XCTAssertEqual(rows.map(\.systemImage), ["ipad", "iphone", "rectangle.portrait"])
    }

    func testVoiceOverReadsTheNameAndTheLastSync() {
        let row = CloudDevicesModel.row(device("phone", name: "Ali's iPhone", platform: "ios", minutesAgo: 5), now: now)
        XCTAssertTrue(row.accessibilityLabel.hasPrefix("Ali's iPhone, "), row.accessibilityLabel)
        XCTAssertTrue(row.accessibilityLabel.hasSuffix(row.status), row.accessibilityLabel)
    }

    func testADeviceWithoutANameShowsWhatItIs() {
        XCTAssertEqual(CloudDevicesModel.name(device("a", name: "  ", platform: "ipados")), CD.tr("iPad"))
        XCTAssertEqual(CloudDevicesModel.name(device("a", platform: "ios")), CD.tr("iPhone"))
        XCTAssertEqual(CloudDevicesModel.name(device("a", platform: "android")), CD.tr("Android device"))
        XCTAssertEqual(CloudDevicesModel.name(device("a", platform: "harmonyos")), CD.tr("HarmonyOS device"))
        XCTAssertEqual(CloudDevicesModel.name(device("a")), CD.tr("A device"))
        XCTAssertEqual(CloudDevicesModel.name(device("a", name: " Studio iPad ", platform: "ipados")), "Studio iPad")
    }

    func testADeviceThatNeverWroteSaysNever() {
        let status = CloudDevicesModel.status(device("new", name: "Old iPad", platform: "ipados"), now: now)
        XCTAssertEqual(status, CD.tr("Never synced"))
        // This device is "This device" even before it wrote anything.
        XCTAssertEqual(CloudDevicesModel.status(device("me", thisDevice: true), now: now), CD.tr("This device"))
    }

    func testAddADeviceExplainsTheICloudPathWithTheLibrarysName() {
        let place = CloudDevicesModel.Place(name: "Notes", provider: "iCloud Drive")
        XCTAssertTrue(place.isICloud)
        let steps = CloudDevicesModel.steps(place)
        XCTAssertEqual(steps.count, 3)
        XCTAssertEqual(steps[0], CD.tr("Sign in with the same Apple ID."))
        XCTAssertEqual(steps[1], CD.tr("Turn on iCloud Drive for Inkstead."))
        XCTAssertTrue(steps[2].contains("(Notes)"), steps[2])
        XCTAssertEqual(CloudDevicesModel.intro(place), CD.tr("On your other iPad or iPhone:"))
        XCTAssertEqual(CloudDevicesModel.timing(place), CD.tr("Changes arrive when iCloud delivers the files, sometimes minutes later."))
        XCTAssertNotNil(CloudDevicesModel.otherPlatforms(place))
        XCTAssertTrue(CloudDevicesModel.detail(place).contains("Notes"))

        let numbered = CloudDevicesModel.numbered(steps)
        XCTAssertEqual(numbered[0], "\(L10n.number(1)). \(steps[0])")
        XCTAssertEqual(numbered[2], "\(L10n.number(3)). \(steps[2])")
    }

    func testAnotherProviderOpensTheFolderFromInkstead() {
        let place = CloudDevicesModel.Place(name: "Inkstead", provider: nil)
        XCTAssertFalse(place.isICloud)
        let steps = CloudDevicesModel.steps(place)
        XCTAssertEqual(steps.count, 2)
        XCTAssertTrue(steps[1].contains("(Inkstead)"), steps[1])
        XCTAssertNil(CloudDevicesModel.otherPlatforms(place))
        XCTAssertNotEqual(CloudDevicesModel.title(place), CloudDevicesModel.title(CloudDevicesModel.Place(name: "Inkstead", provider: "iCloud Drive")))
    }

    func testTheStubListsThisDeviceAlone() throws {
        let stub = StubLibraryBackend()
        try stub.setDeviceInfo(name: "Test iPad", platform: "ipados")
        let list = try stub.cloudDevices()
        XCTAssertEqual(list.count, 1)
        XCTAssertTrue(list[0].isThisDevice)
        XCTAssertEqual(list[0].name, "Test iPad")
        XCTAssertEqual(CloudDevicesModel.rows(list, now: now).first?.status, CD.tr("This device"))
    }

    func testEveryStringHasDutchAndArabic() throws {
        let url = try XCTUnwrap(Bundle(for: LibraryStore.self).url(forResource: CD.table, withExtension: "xcstrings")
            ?? findCatalog())
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let strings = try XCTUnwrap(json?["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = entry["localizations"] as? [String: Any] ?? [:]
            XCTAssertNotNil(localizations["nl"], key)
            XCTAssertNotNil(localizations["ar"], key)
        }
    }

    /// The catalog in the source tree, when the build compiled it away.
    private func findCatalog() -> URL? {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Resources/CloudDevices.xcstrings")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
