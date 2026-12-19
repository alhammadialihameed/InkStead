// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Crash reporting without tracking (M9, PLT-14): the setting and its
/// default, where reports go, the files a dying process leaves, MetricKit's
/// call stacks, and that the defaults never send without a tap.
@MainActor
final class CrashTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "CrashTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testTheSettingDefaultsToAskAndNeverSendsWithoutATap() {
        let center = CrashCenter(defaults: defaults)
        XCTAssertEqual(center.setting, .ask)
        XCTAssertEqual(CrashSetting.parse("garbage"), .ask)
        XCTAssertEqual(CrashSetting.parse(" always "), .always)
        center.setting = .never
        XCTAssertEqual(defaults.string(forKey: "privacy.crashReports"), "never")
        // "Not now" with the box ticked sends nothing and keeps the setting.
        XCTAssertEqual(CrashPromptRules.answer(current: .ask, send: false, alwaysTicked: true).setting, .ask)
        XCTAssertFalse(CrashPromptRules.answer(current: .ask, send: false, alwaysTicked: true).send)
        XCTAssertEqual(CrashPromptRules.answer(current: .ask, send: true, alwaysTicked: false).setting, .ask)
        XCTAssertEqual(CrashPromptRules.answer(current: .ask, send: true, alwaysTicked: true).setting, .always)
        // The test host has its own launch history. An unstarted center
        // must neither ask nor change the host's current safe mode.
        let previous = SafeMode.active
        defer { SafeMode.active = previous }
        for initial in [false, true] {
            SafeMode.active = initial
            center.decide()
            XCTAssertFalse(center.promptDue)
            XCTAssertEqual(SafeMode.active, initial)
        }
    }

    /// Every test run starts and stops the host, often within seconds. Counted as early crashes, two short runs put
    /// the next one in safe mode, and the tests of what safe mode skips failed (SyncStoreTests).
    func testTheTestHostKeepsNoLaunchHistory() {
        XCTAssertNil(CrashCenter.shared.backend)
        XCTAssertFalse(SafeMode.active)
    }

    func testEndpointsReadBackAsTheCoreStoresThem() {
        XCTAssertEqual(CrashEndpoint.parse(nil), CrashEndpoint())
        let mail = CrashEndpoint(kind: .email, address: "me@example.org")
        XCTAssertEqual(mail.value, "mailto:me@example.org")
        XCTAssertEqual(CrashEndpoint.parse(mail.value), mail)
        XCTAssertEqual(CrashEndpoint.parse("mailto:"), CrashEndpoint(kind: .email))
        XCTAssertEqual(CrashEndpoint.parse("email"), CrashEndpoint(kind: .email))
        let custom = CrashEndpoint(kind: .custom, address: "https://key@crash.example.org/4")
        XCTAssertEqual(CrashEndpoint.parse(custom.value), custom)
        XCTAssertTrue(custom.isValid)
        XCTAssertFalse(CrashEndpoint(kind: .custom, address: "https://crash.example.org/4").isValid)
        XCTAssertTrue(mail.isValid)
        XCTAssertFalse(CrashEndpoint(kind: .email).fallbackIsValid)
        XCTAssertFalse(CrashEndpoint(kind: .email, address: "   ").fallbackIsValid)
        XCTAssertEqual(CrashEndpoint(kind: .email).isValid, CrashCore.endpointValid(CrashEndpoint(kind: .email)) ?? false)
        XCTAssertTrue(CrashEndpoint(kind: .email).isValid(using: { _ in true }))
        XCTAssertFalse(CrashEndpoint(kind: .email).isValid(using: { _ in false }))
        XCTAssertFalse(CrashEndpoint(kind: .email).isValid(using: { _ in nil }))
        XCTAssertTrue(mail.isValid(using: { _ in nil }))
        XCTAssertFalse(CrashEndpoint(kind: .email, address: "nobody").isValid)
        let url = CrashSending.mailtoURL(CrashMail(to: "a@example.org", subject: "S", body: "x y", mailtoURL: ""))
        XCTAssertEqual(url?.absoluteString, "mailto:a@example.org?subject=S&body=x%20y")
    }

    func testACaughtCrashSurvivesAsAFile() throws {
        let crash = CaughtCrash(kind: "swift-exception", type: "NSInvalidArgumentException", message: "a\nb",
                                frames: ["0 Inkstead 0x1 + 2", "1 UIKit 0x3 + 4"], createdMs: 42, early: true)
        let back = try XCTUnwrap(PendingCrashes.decode(PendingCrashes.encode(crash)))
        XCTAssertEqual(back.message, "a b")
        XCTAssertEqual(back.frames, crash.frames)
        XCTAssertTrue(back.early)
        XCTAssertNil(PendingCrashes.decode("short"))
        // A signal's file: no clock, the file's date and the launch decide.
        let signal = try XCTUnwrap(PendingCrashes.decode("signal\nSIGSEGV\n\n0\nstart=1000\n0 Inkstead 0x1\n", fileMs: 5_000))
        XCTAssertEqual(signal.createdMs, 5_000)
        XCTAssertTrue(signal.early)
        XCTAssertFalse(try XCTUnwrap(PendingCrashes.decode("signal\nSIGSEGV\n\n0\nstart=1000\n", fileMs: 60_000)).early)
        // The widget extension's file: its own kind, never early (start 0).
        let widget = try XCTUnwrap(PendingCrashes.decode("widgets:signal\nSIGTRAP\n\n0\nstart=0\n", fileMs: 5_000))
        XCTAssertEqual(widget.kind, "widgets:signal")
        XCTAssertFalse(widget.early)

        let dir = FileManager.default.temporaryDirectory.appending(path: "crash-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        // A signal's file with stray bytes after a long symbol, as
        // backtrace_symbols_fd leaves them: still read, the junk gone.
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var raw = Data("signal\nSIGTRAP\n\n0\nstart=0\n1 Inkstead 0x2 $s7SwiftUI".utf8)
        raw.append(contentsOf: [0x00, 0x14, 0xC2, 0x26, 0x0D, 0x6F])
        raw.append(Data("\n2 UIKitCore 0x3 + 4\n".utf8))
        try raw.write(to: dir.appending(path: "pending-0-signal.txt"))
        var junk: [CaughtCrash] = []
        PendingCrashes.drain(dir) { junk.append($0); return true }
        XCTAssertEqual(junk.first?.type, "SIGTRAP")
        XCTAssertEqual(junk.first?.frames, ["1 Inkstead 0x2 $s7SwiftUI&o", "2 UIKitCore 0x3 + 4"])

        PendingCrashes.write(crash, in: dir)
        PendingCrashes.write(CaughtCrash(kind: "signal", type: "SIGABRT", message: "", frames: [], createdMs: 43, early: false), in: dir)
        var taken: [Int64] = []
        // The core refuses the first one this time: it stays for the next launch.
        PendingCrashes.drain(dir) { c in taken.append(c.createdMs); return c.createdMs != 42 }
        XCTAssertEqual(taken, [42, 43])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).count, 1)
    }

    func testMetricKitStacksBecomeFrames() {
        let json = """
        {"callStacks":[{"threadAttributed":false,"callStackRootFrames":[{"binaryName":"Other","address":1}]},
         {"threadAttributed":true,"callStackRootFrames":[{"binaryName":"Inkstead","address":4096,"offsetIntoBinaryTextSegment":16,
           "binaryUUID":"6A0C2B8E-1F3D-3C55-9A7B-0123456789AB",
           "subFrames":[{"binaryName":"UIKitCore","address":8192,"offsetIntoBinaryTextSegment":32}]}]}]}
        """
        let frames = CallStackFrames.frames(fromJSON: Data(json.utf8))
        XCTAssertEqual(frames, [
            "0 Inkstead 0x1000 + 16", "1 UIKitCore 0x2000 + 32",
            "image type=macho debug_id=6A0C2B8E-1F3D-3C55-9A7B-0123456789AB addr=0xff0 size=0x0 file=Inkstead",
        ])
        XCTAssertTrue(CallStackFrames.frames(fromJSON: Data("nope".utf8)).isEmpty)
    }

    func testTheAppsOwnBinariesGoAlongAsImages() throws {
        // The test host is the app: its executable is among them, with the
        // UUID dyld has for it; no system framework is.
        let lines = CrashImages.lines()
        let main = try XCTUnwrap(lines.first { $0.hasSuffix(" file=Inkstead") }, "\(lines)")
        XCTAssertTrue(main.hasPrefix("image type=macho debug_id="))
        XCTAssertFalse(main.contains(" addr=0x0 "))
        XCTAssertFalse(lines.contains { $0.contains("UIKitCore") })
        XCTAssertFalse(lines.contains { $0.contains("/") })
    }

    func testSafeModeLeavesTheAIOut() {
        let backend = StubLibraryBackend.shared
        let previous = SafeMode.active
        defer { SafeMode.active = previous }
        SafeMode.active = false
        XCTAssertNotNil(libraryAI(backend))
        SafeMode.active = true
        XCTAssertNil(libraryAI(backend))
    }
}
