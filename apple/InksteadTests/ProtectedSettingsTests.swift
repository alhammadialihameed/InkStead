// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Settings a launch argument must never change (ProtectedSettings): the argument changes nothing the app uses and is
/// never saved, also when another setting of the group changes; without one, every read is the old read. The tests run
/// in a debug build and ask for the release rule with `takesArguments: false`.
@MainActor
final class ProtectedSettingsTests: XCTestCase {
    private let suite = "ProtectedSettingsTests"
    private let on = AppLockValue(on: true, afterMinutes: 5, quickCapture: false)
    private let off = AppLockValue(on: false, afterMinutes: 0, quickCapture: true)
    private var defaults: UserDefaults!
    private var realArguments: [String: Any] = [:]

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        realArguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
    }

    override func tearDown() {
        ProtectedSettings.testSource = nil
        defaults.removePersistentDomain(forName: suite)
        setRealArguments(realArguments)
        super.tearDown()
    }

    private func setRealArguments(_ values: [String: Any]) {
        UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        UserDefaults.standard.setVolatileDomain(values, forName: UserDefaults.argumentDomain)
    }

    /// The release rule with these arguments; what is saved comes from the suite.
    private func release(arguments: [String: Any]) {
        let defaults = defaults!, suite = suite
        ProtectedSettings.testSource = ProtectedSettings.Source(
            takesArguments: false, argument: { arguments[$0] },
            saved: { defaults.persistentDomain(forName: suite)?[$0] }
        )
    }

    /// The release rule with these arguments and these saved values, for settings that always use the standard ones.
    private func release(arguments: [String: Any], saved: [String: Any]) {
        ProtectedSettings.testSource = ProtectedSettings.Source(
            takesArguments: false, argument: { arguments[$0] }, saved: { saved[$0] }
        )
    }

    private func savedString(_ key: String) -> String? {
        defaults.persistentDomain(forName: suite)?[key] as? String
    }

    // MARK: The helper

    /// Without an argument the saved-only read isn't used at all: an empty answer from it can't turn a lock off.
    func testWithoutAnArgumentEveryReadIsTheOldRead() {
        ProtectedSettings.testSource = ProtectedSettings.Source(takesArguments: false, argument: { _ in nil }, saved: { key in
            XCTFail("read \(key) another way")
            return nil
        })
        let values: [Any?] = [nil, "", "{oops", "[]", AppLockRules.json(on), 1, true, "YES", Data([1, 2]), ["on": true]]
        for value in values {
            let label = String(describing: value)
            defaults.removePersistentDomain(forName: suite)
            if let value { defaults.set(value, forKey: "k") }
            XCTAssertEqual(ProtectedSettings.string("k", in: defaults), defaults.string(forKey: "k"), label)
            XCTAssertEqual(ProtectedSettings.data("k", in: defaults), defaults.data(forKey: "k"), label)
            for fallback in [true, false] {
                XCTAssertEqual(ProtectedSettings.flag("k", default: fallback, in: defaults),
                               defaults.flag("k", default: fallback), label)
            }
        }
    }

    func testAnArgumentOfAnyKindIsIgnoredAndNothingSavedIsTheDefault() {
        for argument: Any in ["x", "", "{oops", 1, true, Data([9]), ["a": 1]] {
            release(arguments: ["s": argument, "d": argument, "f": argument],
                    saved: ["s": "mine", "d": Data([1]), "f": false])
            XCTAssertEqual(ProtectedSettings.string("s", in: defaults), "mine")
            XCTAssertEqual(ProtectedSettings.data("d", in: defaults), Data([1]))
            XCTAssertFalse(ProtectedSettings.flag("f", default: true, in: defaults))
            release(arguments: ["s": argument, "d": argument, "f": argument], saved: [:])
            XCTAssertNil(ProtectedSettings.string("s", in: defaults))
            XCTAssertNil(ProtectedSettings.data("d", in: defaults))
            XCTAssertTrue(ProtectedSettings.flag("f", default: true, in: defaults))
            XCTAssertFalse(ProtectedSettings.flag("f", default: false, in: defaults))
        }
    }

    /// Debug builds take the argument, for the UI tests.
    func testADebugBuildReadsAsBefore() {
        defaults.set("from defaults", forKey: "k")
        ProtectedSettings.testSource = ProtectedSettings.Source(
            takesArguments: true, argument: { _ in "argument" }, saved: { _ in "saved" })
        XCTAssertEqual(ProtectedSettings.string("k", in: defaults), "from defaults")
        ProtectedSettings.testSource = nil
        XCTAssertTrue(ProtectedSettings.Source.app.takesArguments)
    }

    // MARK: The app lock

    func testALockThatWasOnIsStillOn() {
        defaults.set(AppLockRules.json(on), forKey: AppLockRules.key)
        release(arguments: [:])
        XCTAssertEqual(AppLockController(defaults: defaults).value, on)
        XCTAssertTrue(AppLockController(defaults: defaults).isLocked)
    }

    func testAnArgumentNeverChangesTheLock() {
        for (saved, argument) in [(on, off), (off, on)] {
            defaults.set(AppLockRules.json(saved), forKey: AppLockRules.key)
            for value: Any in [AppLockRules.json(argument), "{oops", 1] {
                release(arguments: [AppLockRules.key: value])
                XCTAssertEqual(AppLockController(defaults: defaults).value, saved)
                XCTAssertEqual(AppLockController(defaults: defaults).isLocked, saved.on)
            }
        }
        // Nothing saved: off, as on a first start, and nothing is written.
        defaults.removePersistentDomain(forName: suite)
        release(arguments: [AppLockRules.key: AppLockRules.json(on)])
        XCTAssertFalse(AppLockController(defaults: defaults).isLocked)
        XCTAssertNil(savedString(AppLockRules.key))
    }

    /// Another setting of the lock changed with the argument there: what is saved keeps the person's own on or off.
    func testChangingAnotherLockSettingDoesNotSaveTheArgument() async {
        for (saved, argument) in [(on, off), (off, on)] {
            defaults.set(AppLockRules.json(saved), forKey: AppLockRules.key)
            release(arguments: [AppLockRules.key: AppLockRules.json(argument)])
            let controller = AppLockController(defaults: defaults)
            // A shorter "Lock after" never asks for Face ID or the passcode.
            let changed = await controller.change(
                AppLockValue(on: controller.value.on, afterMinutes: 0, quickCapture: controller.value.quickCapture))
            XCTAssertTrue(changed)
            let stored = AppLockRules.parse(savedString(AppLockRules.key))
            XCTAssertEqual(stored, AppLockValue(on: saved.on, afterMinutes: 0, quickCapture: saved.quickCapture))
            // The next start, with the argument and without.
            XCTAssertEqual(AppLockController(defaults: defaults).value, stored)
            release(arguments: [:])
            XCTAssertEqual(AppLockController(defaults: defaults).value, stored)
        }
    }

    // MARK: Crash reports

    func testAnArgumentNeverChangesOrSavesTheCrashSettings() {
        let elsewhere = "https://key@elsewhere.example/1"
        let arguments = [CrashSetting.key: "always", CrashEndpoint.key: elsewhere]
        // Nothing saved: ask, and Inkstead's own server.
        release(arguments: arguments)
        let center = CrashCenter(defaults: defaults)
        XCTAssertEqual(center.setting, .ask)
        XCTAssertEqual(center.endpoint, CrashEndpoint())

        // Each one changed on its own saves that one only, and reads back at once.
        center.setting = .never
        XCTAssertEqual(center.setting, .never)
        XCTAssertEqual(savedString(CrashSetting.key), "never")
        XCTAssertNil(savedString(CrashEndpoint.key))
        center.endpoint = CrashEndpoint(kind: .email, address: "me@example.org")
        XCTAssertEqual(center.endpoint, CrashEndpoint(kind: .email, address: "me@example.org"))
        XCTAssertEqual(savedString(CrashSetting.key), "never")

        // The next start, with the arguments and without.
        XCTAssertEqual(CrashCenter(defaults: defaults).setting, .never)
        release(arguments: [:])
        XCTAssertEqual(CrashCenter(defaults: defaults).setting, .never)
        XCTAssertEqual(CrashCenter(defaults: defaults).endpoint.kind, .email)
    }

    // MARK: Where notes, backups and sync go

    func testAnArgumentNeverChangesWhereDataGoes() throws {
        let mine = LibraryFolder(bookmark: Data([1]), name: "Mine", provider: nil, id: "mine")
        let other = LibraryFolder(bookmark: Data([2]), name: "Other", provider: nil, id: "other")
        let before = UserDefaults.standard.persistentDomain(forName: try XCTUnwrap(Bundle.main.bundleIdentifier)) ?? [:]
        let arguments: [String: Any] = [
            "library.folder": try JSONEncoder().encode(other), "collab.openSharedLibrary": "../other",
            LanPreference.key: "YES", "encryption.biometric.lib": "YES", "backup.folderBookmark": Data([2]),
        ]
        release(arguments: arguments, saved: [
            "library.folder": try JSONEncoder().encode(mine), "collab.openSharedLibrary": "mine",
            LanPreference.key: false, "encryption.biometric.lib": false, "backup.folderBookmark": Data([1]),
        ])
        XCTAssertEqual(LibraryPlace.folder, mine)
        XCTAssertEqual(LibraryStore.openSharedFolder, "mine")
        XCTAssertFalse(LanPreference.isEnabled)
        XCTAssertFalse(BiometricKey.isEnabled(libraryID: "lib"))
        // BackupFolder keeps its key and its bookmark to itself: its read is the same helper's.
        XCTAssertEqual(ProtectedSettings.data("backup.folderBookmark"), Data([1]))

        // Nothing saved: this iPad's own library, and the usual defaults.
        release(arguments: arguments, saved: [:])
        XCTAssertNil(LibraryPlace.folder)
        XCTAssertNil(LibraryStore.openSharedFolder)
        XCTAssertTrue(LanPreference.isEnabled)
        XCTAssertFalse(BiometricKey.isEnabled(libraryID: "lib"))

        // Reading saved nothing.
        let after = UserDefaults.standard.persistentDomain(forName: try XCTUnwrap(Bundle.main.bundleIdentifier)) ?? [:]
        for key in arguments.keys {
            XCTAssertEqual(before[key] as? NSObject, after[key] as? NSObject, key)
        }
    }

    // MARK: The waiting requests and Spotlight

    func testAnArgumentNeverAddsAWaitingRequestAndIsNotSavedWithTheNextOne() throws {
        let now = Date()
        let injected = try JSONEncoder().encode([WaitingRequests.Entry(request: .record, at: now)])
        WaitingRequests(defaults: defaults, key: "waiting").add(.openNote("Mine.md"), now: now)
        release(arguments: ["waiting": injected])
        let queue = WaitingRequests(defaults: defaults, key: "waiting")
        XCTAssertEqual(queue.items, [.openNote("Mine.md")])
        queue.add(.daily, now: now)
        release(arguments: [:])
        XCTAssertEqual(WaitingRequests(defaults: defaults, key: "waiting").items, [.openNote("Mine.md"), .daily])
    }

    func testAnArgumentNeverChangesSpotlightsLibrary() {
        defaults.set("mine", forKey: SpotlightKeeper.lastLibraryKey)
        release(arguments: [SpotlightKeeper.lastLibraryKey: "other"])
        XCTAssertEqual(SpotlightKeeper.path(of: "mine:a.md", defaults: defaults), "a.md")
        XCTAssertNil(SpotlightKeeper.path(of: "other:a.md", defaults: defaults))
        XCTAssertEqual(savedString(SpotlightKeeper.lastLibraryKey), "mine")
    }

    // MARK: The system's own argument domain

    /// The app's real source: it sees an argument for the key, and reads what is saved behind it.
    func testTheRealSourceSeesTheArgumentAndTheSavedValue() {
        let key = "applock.savedtest"
        let standard = UserDefaults.standard
        defer { standard.removeObject(forKey: key) }
        XCTAssertNil(ProtectedSettings.Source.app.argument(key))
        standard.set("saved", forKey: key)
        XCTAssertNil(ProtectedSettings.Source.app.argument(key), "a saved value is not an argument")
        XCTAssertEqual(ProtectedSettings.Source.app.saved(key) as? String, "saved")

        var values = realArguments
        values[key] = "argument"
        setRealArguments(values)
        XCTAssertEqual(standard.string(forKey: key), "argument",
                       "the argument does not come first, so this test shows nothing")
        XCTAssertEqual(ProtectedSettings.Source.app.argument(key) as? String, "argument")
        XCTAssertEqual(ProtectedSettings.Source.app.saved(key) as? String, "saved")
        var source = ProtectedSettings.Source.app
        source.takesArguments = false
        ProtectedSettings.testSource = source
        XCTAssertEqual(ProtectedSettings.string(key), "saved")
    }
}
