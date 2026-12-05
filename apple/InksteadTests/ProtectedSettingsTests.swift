// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Settings a launch argument must never change (ProtectedSettings): the argument changes nothing the app uses and is
/// never saved; without one, every read is the old read; and when nothing saved can be read, the app stops instead of
/// guessing. The tests run in a debug build and ask for the release rule with `takesArguments: false`. They check the
/// decision (`lookup`, `unreadableKey`); stopping itself would end the test run.
@MainActor
final class ProtectedSettingsTests: XCTestCase {
    private let suite = "ProtectedSettingsTests"
    private let on = AppLockValue(on: true, afterMinutes: 5, quickCapture: false)
    private let off = AppLockValue(on: false, afterMinutes: 0, quickCapture: true)
    private var defaults: UserDefaults!
    private var realArguments: [String: Any] = [:]
    private var folder: URL!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        realArguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("\(suite)-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() {
        ProtectedSettings.testSource = nil
        defaults.removePersistentDomain(forName: suite)
        setRealArguments(realArguments)
        try? FileManager.default.removeItem(at: folder)
        super.tearDown()
    }

    private func setRealArguments(_ values: [String: Any]) {
        UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        UserDefaults.standard.setVolatileDomain(values, forName: UserDefaults.argumentDomain)
    }

    private func source(
        arguments: [String: Any], saved: @escaping () -> [String: Any]?
    ) -> ProtectedSettings.Source {
        ProtectedSettings.Source(takesArguments: false, arguments: { arguments }, saved: saved)
    }

    /// The release rule with these arguments. What is saved comes from the suite, which always holds another setting
    /// too, as a real app's settings do.
    private func release(arguments: [String: Any]) {
        let defaults = defaults!, suite = suite
        defaults.set(true, forKey: "other")
        ProtectedSettings.testSource = source(arguments: arguments) { defaults.persistentDomain(forName: suite) }
    }

    /// The release rule with these arguments and saved values.
    private func release(arguments: [String: Any], saved: [String: Any]) {
        let all = saved.merging(["other": true]) { value, _ in value }
        ProtectedSettings.testSource = source(arguments: arguments) { all }
    }

    private func savedString(_ key: String) -> String? {
        defaults.persistentDomain(forName: suite)?[key] as? String
    }

    private func name(_ lookup: ProtectedSettings.Lookup) -> String {
        switch lookup {
        case .asBefore: "as before"
        case .value(let value): "value \(value)"
        case .neverSet: "never set"
        case .cantTell: "can't tell"
        }
    }

    // MARK: The decision

    /// Every result, with and without an argument, for every protected setting.
    func testTheDecisionForEverySetting() {
        for key in ProtectedSettings.keys.union([ProtectedSettings.biometricPrefix + "lib"]) {
            XCTAssertTrue(ProtectedSettings.isProtected(key), key)
            let argument: [String: Any] = [key: "argument"]
            let savedCases: [(saved: [String: Any]?, expected: String)] = [
                (nil, "can't tell"), ([:], "can't tell"), (["other": 1], "never set"),
                ([key: "mine"], "value mine"), ([key: 7, "other": 1], "value 7"),
            ]
            for (saved, expected) in savedCases {
                let with = source(arguments: argument) { saved }
                XCTAssertEqual(name(ProtectedSettings.lookup(key, in: with)), expected, key)
                XCTAssertEqual(ProtectedSettings.unreadableKey(in: with), expected == "can't tell" ? key : nil, key)
                // The next start without the argument, whatever can be read: the old read, and it never stops.
                let without = source(arguments: [:]) { saved }
                XCTAssertEqual(name(ProtectedSettings.lookup(key, in: without)), "as before", key)
                XCTAssertNil(ProtectedSettings.unreadableKey(in: without), key)
            }
        }
    }

    /// A normal start, and one with other arguments, never stops and doesn't even look at what is saved.
    func testOtherArgumentsNeverStopTheApp() {
        for arguments: [String: Any] in [
            [:], ["demo.perf": ""], ["AppleLanguages": ["ar"], "ui.language": "ar"], ["privacy": "x"],
            ["privacy.appLocked": "x"], ["applock": "x"], ["NSDoubleLocalizedStrings": true],
        ] {
            let start = source(arguments: arguments) {
                XCTFail("looked for saved settings with \(arguments)")
                return nil
            }
            XCTAssertNil(ProtectedSettings.unreadableKey(in: start))
            for key in ProtectedSettings.keys {
                XCTAssertEqual(name(ProtectedSettings.lookup(key, in: start)), "as before")
            }
        }
    }

    /// A debug build takes arguments, so it never stops either.
    func testADebugBuildReadsAsBeforeAndNeverStops() {
        XCTAssertTrue(ProtectedSettings.Source.app.takesArguments)
        var start = source(arguments: ["privacy.appLock": "x"]) { nil }
        start.takesArguments = true
        XCTAssertEqual(name(ProtectedSettings.lookup("privacy.appLock", in: start)), "as before")
        XCTAssertNil(ProtectedSettings.unreadableKey(in: start))
    }

    /// A first start with an argument can't be told from a failed read, so it stops; once a normal start has saved
    /// something, the same argument is only ignored.
    func testAFirstStartWithAnArgumentStopsUntilANormalStartHasSavedSomething() {
        let key = AppLockRules.key
        XCTAssertEqual(ProtectedSettings.unreadableKey(in: source(arguments: [key: "x"]) { nil }), key)
        XCTAssertNil(ProtectedSettings.unreadableKey(in: source(arguments: [:]) { nil }))
        XCTAssertNil(ProtectedSettings.unreadableKey(in: source(arguments: [key: "x"]) { ["ui.tips": true] }))
    }

    func testTheBoolArgumentCanOnlyReadTheSavedLock() {
        assertAppLockArgument("NO", parsed: false)
    }

    func testTheNOArgumentCanOnlyReadTheSavedLock() {
        assertAppLockArgument("NO", parsed: "NO")
    }

    func testTheZeroArgumentCanOnlyReadTheSavedLock() {
        assertAppLockArgument("0", parsed: "0")
    }

    func testTheFalseArgumentCanOnlyReadTheSavedLock() {
        assertAppLockArgument("false", parsed: "false")
    }

    func testThePlistDictionaryArgumentCanOnlyReadTheSavedLock() {
        assertAppLockArgument("{on = NO; after = 0; quickCapture = YES;}",
                              parsed: ["on": "NO", "after": "0", "quickCapture": "YES"])
    }

    func testTheJSONArgumentCanOnlyReadTheSavedLock() {
        assertAppLockArgument(#"{"on":false,"after":0,"quickCapture":true}"#, parsed: nil)
    }

    func testTheJSONArgumentCannotClearTheManagedRestriction() {
        let key = AIManaged.key
        defaults.set(["disableExternalAI": true], forKey: key)
        let before = defaults.persistentDomain(forName: suite) as NSDictionary?
        var start = source(arguments: [:]) {
            XCTFail("looked for managed settings in the app's saved domain")
            return nil
        }
        start.processArguments = ["Inkstead", "-\(key)", #"{"disableExternalAI":false}"#]
        ProtectedSettings.testSource = start

        XCTAssertEqual(AIManaged.restriction(in: defaults), .argument)
        XCTAssertNil(ProtectedSettings.unreadableKey(in: start))
        XCTAssertEqual(defaults.persistentDomain(forName: suite) as NSDictionary?, before)
        ProtectedSettings.testSource = source(arguments: [:]) { nil }
        XCTAssertEqual(AIManaged.restriction(in: defaults), .organization)
    }

    func testTheJSONArgumentsCanOnlyReadSavedGroupSettings() {
        let keys = ["share.webPages", "capture.request", "today.snapshot"]
        for key in keys {
            defaults.set("ordinary lookup", forKey: key)
            var group = GroupSettings.Source(takesArguments: false, arguments: { [:] }, saved: { nil })
            group.processArguments = ["Inkstead", "-\(key)", #"{"example":true}"#]
            guard case .cantTell = GroupSettings.read(key, from: defaults, source: group) else {
                XCTFail("\(key) used the ordinary lookup with an unreadable saved domain")
                continue
            }
            group.saved = { [key: "saved group value"] }
            guard case .value(let value) = GroupSettings.read(key, from: defaults, source: group) else {
                XCTFail("\(key) did not read the saved group value")
                continue
            }
            XCTAssertEqual(value as? String, "saved group value", key)
            XCTAssertEqual(defaults.string(forKey: key), "ordinary lookup", key)
        }
    }

    func testTheJSONArgumentCanOnlyReadTheSavedWebChoice() {
        let key = WebSaveChoice.rememberKey
        WebSaveChoice.remember(.note, defaults)
        var start = source(arguments: [:]) { [key: "pdf"] }
        start.processArguments = ["Inkstead", "-\(key)", #"{"format":"note"}"#]
        ProtectedSettings.testSource = start

        XCTAssertEqual(WebSaveChoice.remembered(defaults), .pdf)
        XCTAssertEqual(savedString(key), "note")
    }

    func testTheDataArgumentCanOnlyReadTheSavedLock() {
        assertAppLockArgument("<4e4f>", parsed: Data([0x4e, 0x4f]))
    }

    func testAnArgumentDoesNotMakeAnUnsavedDeviceIDExist() {
        let key = "sync.deviceId"
        var values = realArguments
        values[key] = "argument"
        setRealArguments(values)
        XCTAssertNotNil(UserDefaults.standard.object(forKey: key))
        release(arguments: [key: "argument"], saved: [:])
        XCTAssertFalse(ProtectedSettings.contains(key))
        release(arguments: [key: "argument"], saved: [key: Data([1])])
        XCTAssertTrue(ProtectedSettings.contains(key), "a damaged saved value still needs removal")
    }

    private func assertAppLockArgument(
        _ spelling: String, parsed: Any?, file: StaticString = #filePath, line: UInt = #line
    ) {
        let key = AppLockRules.key
        var values = realArguments
        values[key] = parsed
        setRealArguments(values)
        var start = ProtectedSettings.Source.app
        start.takesArguments = false
        start.processArguments = ["Inkstead", "-\(key)", spelling]
        for saved: [String: Any]? in [nil, [:]] {
            start.saved = { saved }
            XCTAssertEqual(ProtectedSettings.unreadableKey(in: start), key, spelling, file: file, line: line)
            XCTAssertEqual(name(ProtectedSettings.lookup(key, in: start)), "can't tell", spelling, file: file, line: line)
        }

        start.saved = { ["ui.tips": true] }
        XCTAssertNil(ProtectedSettings.unreadableKey(in: start), spelling, file: file, line: line)
        XCTAssertEqual(name(ProtectedSettings.lookup(key, in: start)), "never set", spelling, file: file, line: line)

        let savedLock = #"{"on":true,"after":5,"quickCapture":false}"#
        start.saved = { [key: savedLock] }
        ProtectedSettings.testSource = start
        let controller = AppLockController(defaults: defaults)
        XCTAssertEqual(controller.value, on, spelling, file: file, line: line)
        XCTAssertTrue(controller.isLocked, spelling, file: file, line: line)
    }

    // MARK: How values are read

    private let kinds: [Any] = [
        "", "{oops", "[]", "YES", "NO", "1", 0, 1, 2.5, true, false, Data([1, 2]), ["on": true], ["x"],
    ]

    /// Without an argument the saved-only read isn't used at all, so a failed one can't turn a lock off.
    func testWithoutAnArgumentEveryReadIsTheOldRead() {
        ProtectedSettings.testSource = source(arguments: ["else": 1]) {
            XCTFail("read the saved settings another way")
            return nil
        }
        var values: [Any?] = kinds
        values.append(nil)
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

    /// With an argument, what was saved reads as it does on a normal start, damaged values too.
    func testASavedValueReadsTheSameWithAnArgument() {
        for value in kinds {
            let label = String(describing: value)
            defaults.removePersistentDomain(forName: suite)
            defaults.set(value, forKey: "k")
            for argument: Any in ["x", "YES", 1, Data([9])] {
                release(arguments: ["k": argument])
                XCTAssertEqual(ProtectedSettings.string("k", in: defaults), defaults.string(forKey: "k"), label)
                XCTAssertEqual(ProtectedSettings.data("k", in: defaults), defaults.data(forKey: "k"), label)
                for fallback in [true, false] {
                    XCTAssertEqual(ProtectedSettings.flag("k", default: fallback, in: defaults),
                                   defaults.flag("k", default: fallback), label)
                }
            }
        }
    }

    // MARK: Every setting, through the code that uses it

    /// One setting: what its own code gives for a saved value, and when there is none.
    private struct Setting {
        var key: String
        /// Where its code reads: the suite, or the app's own settings.
        var defaults: UserDefaults
        var saved: Any
        var argument: Any
        var expected: String
        var fallback: String
        var read: () -> String
    }

    private func settings() throws -> [Setting] {
        let suite = defaults!, standard = UserDefaults.standard
        let mine = LibraryFolder(bookmark: Data([1]), name: "Mine", provider: nil, id: "mine")
        let other = LibraryFolder(bookmark: Data([2]), name: "Other", provider: nil, id: "other")
        let request = WaitingRequests.Entry(request: .openNote("Mine.md"), at: Date())
        let injected = WaitingRequests.Entry(request: .record, at: Date())
        return [
            Setting(key: AppLockRules.key, defaults: suite, saved: AppLockRules.json(on), argument: AppLockRules.json(off),
                    expected: "true 5", fallback: "false 0") {
                let value = AppLockController(defaults: suite).value
                return "\(value.on) \(value.afterMinutes)"
            },
            Setting(key: CrashSetting.key, defaults: suite, saved: "never", argument: "always",
                    expected: "never", fallback: "ask") { CrashCenter(defaults: suite).setting.rawValue },
            Setting(key: CrashEndpoint.key, defaults: suite, saved: "mailto:me@example.org",
                    argument: "https://key@elsewhere.example/1",
                    expected: "mailto:me@example.org", fallback: "inkstead") { CrashCenter(defaults: suite).endpoint.value },
            Setting(key: LanPreference.key, defaults: standard, saved: false, argument: "YES",
                    expected: "false", fallback: "true") { "\(LanPreference.isEnabled)" },
            Setting(key: "library.folder", defaults: standard, saved: try JSONEncoder().encode(mine),
                    argument: try JSONEncoder().encode(other),
                    expected: "mine", fallback: "none") { LibraryPlace.folder?.id ?? "none" },
            Setting(key: "collab.openSharedLibrary", defaults: standard, saved: "mine", argument: "../other",
                    expected: "mine", fallback: "none") { LibraryStore.openSharedFolder ?? "none" },
            Setting(key: ProtectedSettings.biometricPrefix + "test-library", defaults: standard, saved: true, argument: "NO",
                    expected: "true", fallback: "false") { "\(BiometricKey.isEnabled(libraryID: "test-library"))" },
            Setting(key: "backup.folderBookmark", defaults: suite, saved: Data([1]), argument: Data([2]),
                    expected: "[1]", fallback: "none") { Self.openedBackupBookmark(suite) },
            Setting(key: "applock.waiting", defaults: suite, saved: try JSONEncoder().encode([request]),
                    argument: try JSONEncoder().encode([injected]),
                    expected: "\([request.request])", fallback: "[]") { "\(WaitingRequests(defaults: suite).items)" },
            Setting(key: WebSaveChoice.rememberKey, defaults: suite, saved: "note", argument: "pdf",
                    expected: "note", fallback: "none") { WebSaveChoice.remembered(suite)?.rawValue ?? "none" },
            Setting(key: SpotlightKeeper.lastLibraryKey, defaults: suite, saved: "mine", argument: "other",
                    expected: "a.md none", fallback: "none none") {
                ["mine:a.md", "other:a.md"].map { SpotlightKeeper.path(of: $0, defaults: suite) ?? "none" }
                    .joined(separator: " ")
            },
        ]
    }

    /// The bookmark a backup opens, from the real call.
    private static func openedBackupBookmark(_ defaults: UserDefaults) -> String {
        var opened = "none"
        let ran = BackupFolder.withAccess(BackupConfig(folder: "/Backups"), defaults: defaults, open: { data in
            opened = "\(Array(data))"
            return nil
        }, body: { true })
        XCTAssertTrue(ran, "the backup did not run")
        return opened
    }

    /// Puts `value` in the setting's own place while `body` runs, then what was there before.
    private func with(_ value: Any?, for setting: Setting, _ body: () -> Void) {
        let domain = setting.defaults === UserDefaults.standard ? (Bundle.main.bundleIdentifier ?? "") : suite
        let before = setting.defaults.persistentDomain(forName: domain)?[setting.key]
        setting.defaults.set(value, forKey: setting.key)
        body()
        if let before {
            setting.defaults.set(before, forKey: setting.key)
        } else {
            setting.defaults.removeObject(forKey: setting.key)
        }
    }

    /// The device id, whose read moves it to a file, has its own tests below; every other setting is here.
    func testTheListOfSettingsIsComplete() throws {
        let tested = Set(try settings().map(\.key)).subtracting([ProtectedSettings.biometricPrefix + "test-library"])
        XCTAssertEqual(tested, ProtectedSettings.keys.subtracting(["sync.deviceId"]))
    }

    func testEachSettingWithoutArguments() throws {
        for setting in try settings() {
            ProtectedSettings.testSource = source(arguments: [:]) {
                XCTFail("\(setting.key) was read another way")
                return nil
            }
            with(setting.saved, for: setting) { XCTAssertEqual(setting.read(), setting.expected, setting.key) }
            with(nil, for: setting) { XCTAssertEqual(setting.read(), setting.fallback, setting.key) }
        }
    }

    func testEachSettingIgnoresAnArgumentThatDisagrees() throws {
        for setting in try settings() {
            release(arguments: [setting.key: setting.argument], saved: [setting.key: setting.saved])
            XCTAssertEqual(setting.read(), setting.expected, setting.key)
            // The other way round: what the argument says, saved, is what counts.
            release(arguments: [setting.key: setting.saved], saved: [setting.key: setting.argument])
            XCTAssertNotEqual(setting.read(), setting.expected, setting.key)
            // Never saved: the usual value of a first start.
            release(arguments: [setting.key: setting.argument], saved: [:])
            XCTAssertEqual(setting.read(), setting.fallback, setting.key)
        }
    }

    /// A damaged value gives what it gives on a normal start.
    func testEachSettingReadsADamagedValueAsANormalStartDoes() throws {
        for setting in try settings() {
            for damaged: Any in ["{oops", 1, Data([0xFF]), ["x"]] {
                var normal = ""
                ProtectedSettings.testSource = nil
                with(damaged, for: setting) {
                    ProtectedSettings.testSource = self.source(arguments: [:]) { nil }
                    normal = setting.read()
                }
                release(arguments: [setting.key: setting.argument], saved: [setting.key: damaged])
                XCTAssertEqual(setting.read(), normal, "\(setting.key) with \(damaged)")
            }
        }
    }

    /// Reading with an argument there saves nothing, in the suite or in the app's own settings.
    func testReadingSavesNothing() throws {
        let domain = try XCTUnwrap(Bundle.main.bundleIdentifier)
        for setting in try settings() {
            release(arguments: [setting.key: setting.argument], saved: [:])
            let before = [UserDefaults.standard.persistentDomain(forName: domain)?[setting.key] as? NSObject,
                          defaults.persistentDomain(forName: suite)?[setting.key] as? NSObject]
            _ = setting.read()
            let after = [UserDefaults.standard.persistentDomain(forName: domain)?[setting.key] as? NSObject,
                         defaults.persistentDomain(forName: suite)?[setting.key] as? NSObject]
            XCTAssertEqual(before, after, setting.key)
        }
    }

    // MARK: Another setting of the group changes

    /// The lock's settings are saved together: what is saved keeps the person's own on or off.
    func testChangingAnotherLockSettingDoesNotSaveTheArgument() async {
        for (saved, argument) in [(on, off), (off, on)] {
            defaults.set(AppLockRules.json(saved), forKey: AppLockRules.key)
            release(arguments: [AppLockRules.key: AppLockRules.json(argument)])
            let controller = AppLockController(defaults: defaults)
            XCTAssertEqual(controller.isLocked, saved.on)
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

    /// The two crash settings: each one changed on its own saves that one only, and reads back at once.
    func testChangingOneCrashSettingDoesNotSaveTheArguments() {
        release(arguments: [CrashSetting.key: "always", CrashEndpoint.key: "https://key@elsewhere.example/1"])
        let center = CrashCenter(defaults: defaults)
        center.setting = .never
        XCTAssertEqual(center.setting, .never)
        XCTAssertEqual(savedString(CrashSetting.key), "never")
        XCTAssertNil(savedString(CrashEndpoint.key))
        center.endpoint = CrashEndpoint(kind: .email, address: "me@example.org")
        XCTAssertEqual(center.endpoint, CrashEndpoint(kind: .email, address: "me@example.org"))
        XCTAssertEqual(savedString(CrashSetting.key), "never")
        release(arguments: [:])
        XCTAssertEqual(CrashCenter(defaults: defaults).setting, .never)
        XCTAssertEqual(CrashCenter(defaults: defaults).endpoint.kind, .email)
    }

    /// The waiting requests are one list: the next one is saved with the person's own, not with the argument's.
    func testTheNextWaitingRequestIsNotSavedWithTheArguments() throws {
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

    // MARK: The backup folder

    /// The real call opens the bookmark that was saved, and none when nothing was. A backup to a server opens none.
    func testABackupOpensOnlyTheSavedFolder() {
        let key = "backup.folderBookmark"
        defaults.set(Data([1]), forKey: key)
        release(arguments: [key: Data([2])])
        XCTAssertEqual(Self.openedBackupBookmark(defaults), "[1]")
        defaults.removeObject(forKey: key)
        release(arguments: [key: Data([2])])
        XCTAssertEqual(Self.openedBackupBookmark(defaults), "none")
        defaults.set("damaged", forKey: key)
        release(arguments: [key: Data([2])])
        XCTAssertEqual(Self.openedBackupBookmark(defaults), "none")
        XCTAssertEqual(savedString(key), "damaged", "the saved value changed")

        let server = BackupConfig(url: "https://x.example/", user: "me")
        let ran = BackupFolder.withAccess(server, defaults: defaults, open: { _ in
            XCTFail("opened a folder for a server")
            return nil
        }, body: { true })
        XCTAssertTrue(ran)
    }

    // MARK: The old device id

    /// A folder as the sync keys' own: with keys in it, an id in the preferences is this device's.
    private func deviceFolder(id: String? = nil) throws -> URL {
        let url = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try Data([1]).write(to: url.appendingPathComponent("keys"))
        if let id { try id.write(to: url.appendingPathComponent(SyncIdentity.deviceIDFile), atomically: true, encoding: .utf8) }
        return url
    }

    private func savedID(in url: URL) throws -> String {
        try String(contentsOf: url.appendingPathComponent(SyncIdentity.deviceIDFile), encoding: .utf8)
    }

    /// Without an argument the id of an earlier version moves to the file, as before.
    func testTheOldDeviceIDMovesToItsFileWithoutArguments() throws {
        ProtectedSettings.testSource = source(arguments: [:]) {
            XCTFail("read another way")
            return nil
        }
        let url = try deviceFolder()
        defaults.set("d-mine", forKey: "sync.deviceId")
        XCTAssertEqual(SyncIdentity.deviceID(in: url, defaults: defaults), "d-mine")
        XCTAssertEqual(try savedID(in: url), "d-mine")
        XCTAssertNil(defaults.string(forKey: "sync.deviceId"), "still in the preferences")
    }

    /// An argument never becomes this device's id: not over a saved one, not when there is none, not when the saved
    /// one is damaged, and not over the file. Nor is it written to the file, so the next start keeps the same id.
    func testAnArgumentNeverBecomesTheDeviceID() throws {
        let key = "sync.deviceId"
        for saved: Any? in ["d-mine", nil, Data([1]), ["x"]] {
            let url = try deviceFolder()
            defaults.removePersistentDomain(forName: suite)
            if let saved { defaults.set(saved, forKey: key) }
            release(arguments: [key: "d-argument"])
            let id = SyncIdentity.deviceID(in: url, defaults: defaults)
            if let saved = saved as? String {
                XCTAssertEqual(id, saved)
            } else {
                XCTAssertFalse(id.isEmpty)
            }
            XCTAssertNotEqual(id, "d-argument")
            XCTAssertEqual(try savedID(in: url), id)
            release(arguments: [:])
            XCTAssertEqual(SyncIdentity.deviceID(in: url, defaults: defaults), id, "another id at the next start")
        }
        let url = try deviceFolder(id: "d-file")
        release(arguments: [key: "d-argument"])
        XCTAssertEqual(SyncIdentity.deviceID(in: url, defaults: defaults), "d-file")
        XCTAssertEqual(try savedID(in: url), "d-file")
    }

    // MARK: Spotlight

    /// The library's titles that an earlier session left go, not those of the library an argument names.
    func testSpotlightRemovesTheSavedLibrarysTitles() async {
        defaults.set("mine", forKey: SpotlightKeeper.lastLibraryKey)
        release(arguments: [SpotlightKeeper.lastLibraryKey: "other"])
        let index = RecordingIndex(), gate = StartupGate(), library = EmptySearch()
        let keeper = SpotlightKeeper(gate: gate, defaults: defaults, index: index, retryDelay: .milliseconds(10))
        keeper.attach(library, events: nil)
        gate.open()
        await keeper.pendingWork?.value
        XCTAssertEqual(index.removedDomains, [["now", "mine"]])
        XCTAssertEqual(savedString(SpotlightKeeper.lastLibraryKey), "now")
    }

    // MARK: The system's own argument domain

    /// The app's real source: it sees an argument for the key, and reads what is saved behind it.
    func testTheRealSourceSeesTheArgumentAndTheSavedValue() {
        let key = "applock.savedtest"
        let standard = UserDefaults.standard
        defer { standard.removeObject(forKey: key) }
        XCTAssertNil(ProtectedSettings.Source.app.arguments()[key])
        standard.set("saved", forKey: key)
        XCTAssertNil(ProtectedSettings.Source.app.arguments()[key], "a saved value is not an argument")
        XCTAssertEqual(ProtectedSettings.Source.app.saved()?[key] as? String, "saved")

        var values = realArguments
        values[key] = "argument"
        setRealArguments(values)
        XCTAssertEqual(standard.string(forKey: key), "argument",
                       "the argument does not come first, so this test shows nothing")
        XCTAssertEqual(ProtectedSettings.Source.app.arguments()[key] as? String, "argument")
        XCTAssertEqual(ProtectedSettings.Source.app.saved()?[key] as? String, "saved")
        var source = ProtectedSettings.Source.app
        source.takesArguments = false
        XCTAssertEqual(name(ProtectedSettings.lookup(key, in: source)), "value saved")
        ProtectedSettings.testSource = source
        XCTAssertEqual(ProtectedSettings.string(key), "saved")
    }
}

private final class RecordingIndex: SpotlightIndexing, @unchecked Sendable {
    var removedDomains: [[String]] = []
    func removeDomains(_ domains: [String]) async throws { removedDomains.append(domains) }
    func remove(_ ids: [String]) async throws {}
    func add(_ entries: [SystemSearchEntry], domain: String) async throws {}
}

private final class EmptySearch: SystemSearchBackend, @unchecked Sendable {
    var systemSearchOn = true
    var systemSearchLibraryID: String { "now" }
    func setSystemSearchOn(_ on: Bool) throws { systemSearchOn = on }
    func systemSearchItems() throws -> [SystemSearchEntry] { [] }
    func systemSearchItem(_ path: String) -> SystemSearchEntry? { nil }
    func systemSearchPath(_ id: String) -> String? { nil }
}
