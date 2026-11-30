// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// A release build reads only the app lock setting it saved itself: a launch argument can't turn the lock off (or on).
/// The tests run in a debug build, so they ask for the release rule with `takesArgument: false`.
@MainActor
final class AppLockSavedTests: XCTestCase {
    private let suite = "AppLockSavedTests"
    private let on = AppLockValue(on: true, afterMinutes: 5, quickCapture: false)
    private let off = AppLockValue(on: false, afterMinutes: 0, quickCapture: true)
    private var defaults: UserDefaults!
    private var arguments: [String: Any] = [:]

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        setArguments(arguments)
        super.tearDown()
    }

    private func setArguments(_ values: [String: Any]) {
        UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        UserDefaults.standard.setVolatileDomain(values, forName: UserDefaults.argumentDomain)
    }

    private func release(_ defaults: UserDefaults) -> AppLockController {
        AppLockController(defaults: defaults, domain: suite, takesArgument: false)
    }

    /// What an earlier version saved (the same key, the same place) still locks after the update.
    func testALockThatWasOnIsStillOn() {
        defaults.set(AppLockRules.json(on), forKey: AppLockRules.key)
        XCTAssertEqual(release(defaults).value, on)
        XCTAssertTrue(release(defaults).isLocked)
    }

    func testWhatTheAppSavesIsReadBack() async {
        let controller = release(defaults)
        XCTAssertFalse(controller.isLocked)
        let saved = await controller.change(on)
        XCTAssertTrue(saved)
        XCTAssertEqual(release(defaults).value, on)
    }

    /// Missing or unreadable values give what they gave before: the same as the old read, the lock off.
    func testMissingAndUnreadableValuesAreAsBefore() {
        let values: [Any?] = [nil, "", "{oops", "[]", #"{"on":"yes"}"#, 1, true, Data([1, 2]), ["on": true], ["x"]]
        for value in values {
            defaults.removePersistentDomain(forName: suite)
            if let value { defaults.set(value, forKey: AppLockRules.key) }
            let before = AppLockRules.parse(defaults.string(forKey: AppLockRules.key))
            XCTAssertEqual(release(defaults).value, before, "\(String(describing: value))")
            XCTAssertFalse(release(defaults).isLocked, "\(String(describing: value))")
        }
    }

    /// Defaults whose lookup answers with a launch argument first, as the standard ones do; what is saved stays.
    private final class ArgumentFirst: UserDefaults {
        var argument = ""

        override func string(forKey defaultName: String) -> String? {
            defaultName == AppLockRules.key ? argument : super.string(forKey: defaultName)
        }
    }

    func testAnArgumentThatDisagreesChangesNothingInRelease() throws {
        let defaults = try XCTUnwrap(ArgumentFirst(suiteName: suite))
        for (saved, argument) in [(on, off), (off, on)] {
            defaults.set(AppLockRules.json(saved), forKey: AppLockRules.key)
            defaults.argument = AppLockRules.json(argument)
            XCTAssertEqual(release(defaults).value, saved)
            XCTAssertEqual(release(defaults).isLocked, saved.on)
            // Debug builds, for the UI tests: the argument counts.
            let debug = AppLockController(defaults: defaults, domain: suite, takesArgument: true)
            XCTAssertEqual(debug.value, argument)
        }
        // Nothing saved: the argument doesn't turn it on either.
        defaults.removePersistentDomain(forName: suite)
        XCTAssertFalse(release(defaults).isLocked)
    }

    /// The same with the system's own argument domain and the app's real saved settings.
    func testTheStandardDefaultsIgnoreTheArgumentDomain() throws {
        let domain = try XCTUnwrap(Bundle.main.bundleIdentifier)
        let standard = UserDefaults.standard
        let before = standard.persistentDomain(forName: domain)?[AppLockRules.key]
        defer {
            if let before {
                standard.set(before, forKey: AppLockRules.key)
            } else {
                standard.removeObject(forKey: AppLockRules.key)
            }
        }
        for (saved, argument) in [(on, off), (off, on)] {
            standard.set(AppLockRules.json(saved), forKey: AppLockRules.key)
            var values = arguments
            values[AppLockRules.key] = AppLockRules.json(argument)
            setArguments(values)
            XCTAssertEqual(AppLockRules.parse(standard.string(forKey: AppLockRules.key)), argument,
                           "the argument does not come first, so this test shows nothing")
            // The app's own controller reads this way in release: the standard defaults, the bundle id.
            XCTAssertEqual(AppLockController(takesArgument: false).value, saved)
            XCTAssertEqual(AppLockController(takesArgument: true).value, argument)
        }
    }
}
