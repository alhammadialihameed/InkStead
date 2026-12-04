// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Launch arguments can't weaken a managed restriction, or add to what the app and its extensions leave for each
/// other in the app group. The tests run in a debug build and ask for the release rule with `takesArguments: false`.
@MainActor
final class ManagedAndSharedSettingsTests: XCTestCase {
    private let suite = "ManagedAndSharedSettingsTests"
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        ProtectedSettings.testSource = nil
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    // MARK: Managed AI

    private func start(arguments: [String: Any], takesArguments: Bool = false) {
        ProtectedSettings.testSource = ProtectedSettings.Source(
            takesArguments: takesArguments, arguments: { arguments },
            saved: {
                XCTFail("managed settings were read from the saved ones")
                return nil
            })
    }

    /// Without the argument, the managed value determines the restriction, including when it is damaged.
    func testManagedSettingsDetermineTheRestrictionWithoutTheArgument() {
        let cases: [(managed: Any?, expected: AIManaged.Restriction)] = [
            (nil, .none), (["disableExternalAI": true], .organization), (["disableExternalAI": false], .none),
            (["other": true], .none), ("damaged", .organization), (["disableExternalAI"], .organization),
            (1, .organization), (Data([1]), .organization),
            // A value that isn't a Bool still counts: "true" and 1 turn external AI off, "false" and 0 don't, and
            // anything else that is there restricts (the safe side). Control: before, all of these left it on.
            (["disableExternalAI": "true"], .organization), (["disableExternalAI": 1], .organization),
            (["disableExternalAI": "false"], .none), (["disableExternalAI": 0], .none),
            (["disableExternalAI": "x"], .organization), (["disableExternalAI": ["a"]], .organization),
        ]
        for arguments: [String: Any] in [[:], ["demo.perf": "", "ai.external": true]] {
            start(arguments: arguments)
            for (managed, expected) in cases {
                defaults.set(managed, forKey: AIManaged.key)
                XCTAssertEqual(AIManaged.restriction(in: defaults), expected, String(describing: managed))
            }
        }
    }

    func testOnlyNumericZeroLeavesExternalEnginesOn() {
        start(arguments: [:])
        let cases: [(number: NSNumber, expected: AIManaged.Restriction)] = [
            (NSNumber(value: 0.0), .none),
            (NSNumber(value: -0.0), .none),
            (NSNumber(value: 0.5), .organization),
            (NSNumber(value: Int64(1) << 32), .organization),
            (NSNumber(value: Int64.max), .organization),
            (NSNumber(value: Double.nan), .organization),
        ]
        for (number, expected) in cases {
            defaults.set(["disableExternalAI": number], forKey: AIManaged.key)
            XCTAssertEqual(AIManaged.restriction(in: defaults), expected, number.stringValue)
        }
    }

    /// With it, external engines are off whatever it says and whatever is managed; the next normal start reads the
    /// managed settings again, and nothing was saved.
    func testTheArgumentTurnsExternalEnginesOffForThatStartOnly() {
        let managed: [Any?] = [nil, ["disableExternalAI": true], ["disableExternalAI": false]]
        for argument: Any in [["disableExternalAI": false], ["disableExternalAI": true], [String: Any](), "x", ""] {
            for value in managed {
                defaults.set(value, forKey: AIManaged.key)
                let before = defaults.persistentDomain(forName: suite) as NSDictionary?
                start(arguments: [:])
                let normal = AIManaged.restriction(in: defaults)
                start(arguments: [AIManaged.key: argument])
                XCTAssertEqual(AIManaged.restriction(in: defaults), .argument)
                XCTAssertTrue(AIManaged.externalDisabled)
                XCTAssertEqual(defaults.persistentDomain(forName: suite) as NSDictionary?, before, "something was saved")
                start(arguments: [:])
                XCTAssertEqual(AIManaged.restriction(in: defaults), normal)
            }
        }
        // It never stops the app: it isn't one of the settings that must be read.
        XCTAssertFalse(ProtectedSettings.isProtected(AIManaged.key))
    }

    func testADebugBuildTakesTheArgument() {
        start(arguments: [AIManaged.key: ["disableExternalAI": false]], takesArguments: true)
        XCTAssertEqual(AIManaged.restriction(in: defaults), .none)
    }

    /// Settings and a refused request say why, and only for this reason; the two reasons read differently.
    func testTheReasonIsShown() throws {
        XCTAssertNil(AIManaged.Restriction.none.text)
        let organization = try XCTUnwrap(AIManaged.Restriction.organization.text)
        let argument = try XCTUnwrap(AIManaged.Restriction.argument.text)
        XCTAssertNotEqual(organization, argument)

        let refused = AIFailure.blocked("external engines are turned off on this device")
        XCTAssertEqual(AIWork.externalOffReason(refused, .argument), argument)
        XCTAssertNil(AIWork.externalOffReason(refused, .organization))
        XCTAssertNil(AIWork.externalOffReason(refused, .none))
        XCTAssertNil(AIWork.externalOffReason(AIFailure.blocked("this note is left out"), .argument))
        XCTAssertNil(AIWork.externalOffReason(AIFailure.noConsent, .argument))
    }

    // MARK: The app group

    /// The release rule for the suite, with these arguments. `readable` false: nothing saved can be read.
    private func group(arguments: [String: Any], readable: Bool = true) -> GroupSettings.Source {
        let defaults = defaults!, suite = suite
        return GroupSettings.Source(takesArguments: false, arguments: { arguments }, saved: {
            readable ? defaults.persistentDomain(forName: suite) : nil
        })
    }

    private var pagesArgument: [String: Any] {
        ["share.webPages": [["url": "https://argument.example", "at": now.timeIntervalSince1970]]]
    }

    private func waiting() -> [String] {
        (defaults.array(forKey: "share.webPages") as? [[String: Any]] ?? []).compactMap { $0["url"] as? String }
    }

    func testTheDecision() {
        let saved: [([String: Any]?, String)] = [(nil, "can't tell"), ([:], "can't tell"), (["other": 1], "nothing"),
                                                  (["k": "mine"], "mine")]
        for (values, expected) in saved {
            let source = GroupSettings.Source(takesArguments: false, arguments: { ["k": "argument"] }, saved: { values })
            XCTAssertEqual(text(GroupSettings.read("k", from: defaults, source: source)), expected)
        }
        // Without an argument, and in a debug build, the old read.
        defaults.set("from defaults", forKey: "k")
        for (arguments, takes) in [([:], false), (["else": 1], false), (["k": "argument"], true)] as [([String: Any], Bool)] {
            let source = GroupSettings.Source(takesArguments: takes, arguments: { arguments }, saved: {
                XCTFail("read another way")
                return nil
            })
            XCTAssertEqual(text(GroupSettings.read("k", from: defaults, source: source)), "from defaults")
        }
    }

    private func text(_ value: GroupSettings.Value) -> String {
        switch value {
        case .value(let value): "\(value)"
        case .nothing: "nothing"
        case .cantTell: "can't tell"
        }
    }

    /// The app takes the pages that were really left, once, and never the argument's.
    func testOnlySharedPagesThatWereLeftAreTaken() {
        for arguments in [[:], pagesArgument] {
            let source = group(arguments: arguments)
            XCTAssertTrue(SharedWebPages.leave("https://a.example", now: now, in: defaults, source: group(arguments: [:])))
            XCTAssertEqual(SharedWebPages.take(now: now, from: defaults, source: source), ["https://a.example"])
            XCTAssertEqual(SharedWebPages.take(now: now, from: defaults, source: source), [], "taken twice")
        }
        XCTAssertEqual(SharedWebPages.take(now: now, from: defaults, source: group(arguments: pagesArgument)), [])
    }

    /// The share extension adds after what waits; the argument's page isn't saved with it.
    func testTheExtensionStillAddsAndKeepsWhatWaits() {
        SharedWebPages.leave("https://a.example", now: now, in: defaults, source: group(arguments: [:]))
        XCTAssertTrue(SharedWebPages.leave("https://b.example", now: now, in: defaults, source: group(arguments: pagesArgument)))
        XCTAssertEqual(waiting(), ["https://a.example", "https://b.example"])
        // Also as the first page, once the app has saved something else in the group.
        defaults.removeObject(forKey: "share.webPages")
        defaults.set(true, forKey: "other")
        XCTAssertTrue(SharedWebPages.leave("https://c.example", now: now, in: defaults, source: group(arguments: pagesArgument)))
        XCTAssertEqual(waiting(), ["https://c.example"])
    }

    /// When what waits can't be read, nothing is taken, cleared or overwritten; a normal start takes all of it.
    func testPagesThatCantBeReadSurvive() {
        SharedWebPages.leave("https://a.example", now: now, in: defaults, source: group(arguments: [:]))
        let blind = group(arguments: pagesArgument, readable: false)
        XCTAssertEqual(SharedWebPages.take(now: now, from: defaults, source: blind), [])
        XCTAssertFalse(SharedWebPages.leave("https://b.example", now: now, in: defaults, source: blind),
                       "the extension must say that it didn't add the page")
        XCTAssertEqual(waiting(), ["https://a.example"])
        XCTAssertEqual(SharedWebPages.take(now: now, from: defaults, source: group(arguments: [:])), ["https://a.example"])
    }

    /// The same for a capture: the real one is taken once, never the argument's, and one that can't be read stays.
    func testOnlyARealCaptureIsTaken() {
        let argument: [String: Any] = [
            "capture.request": ["kind": "note", "via": "argument", "at": Date().timeIntervalSince1970],
        ]
        defaults.set(true, forKey: "other")
        XCTAssertNil(CaptureShared.takeRequest(from: defaults, source: group(arguments: argument)))
        for arguments in [[:], argument] {
            CaptureShared.request(kind: "notebook", via: "intent", in: defaults)
            let blind = group(arguments: argument, readable: false)
            XCTAssertNil(CaptureShared.takeRequest(from: defaults, source: blind))
            let taken = CaptureShared.takeRequest(from: defaults, source: group(arguments: arguments))
            XCTAssertEqual(taken?.kind, "notebook")
            XCTAssertEqual(taken?.via, "intent")
            XCTAssertNil(CaptureShared.takeRequest(from: defaults, source: group(arguments: arguments)), "taken twice")
        }
    }

    /// The Today widget: an argument equal to the hidden snapshot must not look as if it was already written.
    func testAnArgumentDoesNotStandInForTheWidgetsSnapshot() throws {
        let item = CaptureShared.TodayItem(text: "Secret", time: nil, isEvent: false)
        let shown = CaptureShared.TodaySnapshot(date: "2026-11-30", items: [item], openCount: 1)
        let hidden = CaptureShared.TodaySnapshot(date: "2026-11-30", items: [], openCount: 0, locked: true)
        CaptureShared.writeToday(shown, in: defaults)
        let argument: [String: Any] = ["today.snapshot": try JSONEncoder().encode(hidden)]
        XCTAssertEqual(CaptureShared.readToday(from: defaults, source: group(arguments: argument)), shown)
        XCTAssertEqual(CaptureShared.readToday(from: defaults, source: group(arguments: [:])), shown)
        // Unknown: the app writes the hidden one again.
        XCTAssertNil(CaptureShared.readToday(from: defaults, source: group(arguments: argument, readable: false)))
    }

    /// The real app group: what is saved there must be readable behind an argument. If this fails, pages and captures
    /// stay unread on every start with such an argument.
    func testTheRealGroupCanBeReadBehindAnArgument() throws {
        let name = CaptureShared.appGroup, key = "group.settingstest.\(UUID().uuidString)"
        let shared = try XCTUnwrap(UserDefaults(suiteName: name))
        let domain = UserDefaults.argumentDomain
        let stores = [UserDefaults.standard, shared].map { ($0, $0.volatileDomain(forName: domain)) }
        defer {
            for (store, arguments) in stores {
                store.removeVolatileDomain(forName: domain)
                store.setVolatileDomain(arguments, forName: domain)
            }
            shared.removeObject(forKey: key)
        }
        shared.set("saved", forKey: key)
        for (store, original) in stores {
            var arguments = original
            arguments[key] = "argument"
            store.removeVolatileDomain(forName: domain)
            store.setVolatileDomain(arguments, forName: domain)
        }
        XCTAssertEqual(shared.string(forKey: key), "argument", "the argument must hide the saved value in a normal read")

        var source = GroupSettings.Source.group(name)
        XCTAssertTrue(source.takesArguments, "a debug build takes arguments")
        source.takesArguments = false
        guard case .value(let value) = GroupSettings.read(key, from: shared, source: source) else {
            XCTFail("the saved group value can't be read behind the argument")
            return
        }
        XCTAssertEqual(value as? String, "saved")
    }
}
