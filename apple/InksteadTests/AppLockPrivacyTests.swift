// SPDX-License-Identifier: GPL-3.0-or-later

import MediaPlayer
import SwiftUI
import XCTest
@testable import Inkstead

/// With the app lock on (UI-26): no names in Now Playing or the study timer's Live Activity, and what an export opens
/// waits for the unlock.
@MainActor
final class AppLockPrivacyTests: XCTestCase {
    private let suite = "AppLockPrivacyTests"
    private var defaults: UserDefaults!
    private var windows: [UIWindow] = []

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        windows.forEach { $0.isHidden = true }
        windows = []
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testNowPlayingGivesNoNamesWhileTheLockIsOn() {
        let shown = AudioPlayer.nowPlayingNames(recording: "Therapy", notebook: "Diary", hidden: false)
        XCTAssertEqual(shown[MPMediaItemPropertyTitle] as? String, "Therapy")
        XCTAssertEqual(shown[MPMediaItemPropertyAlbumTitle] as? String, "Diary")

        let hidden = AudioPlayer.nowPlayingNames(recording: "Therapy", notebook: "Diary", hidden: true)
        XCTAssertEqual(hidden[MPMediaItemPropertyTitle] as? String, AudioL10n.tr("Audio"))
        XCTAssertEqual(hidden.count, 1, "more than the neutral title: \(hidden.keys)")
    }

    func testTheStudyTimersLiveActivityGivesNoSubjectWhileTheLockIsOn() {
        XCTAssertEqual(StudyTimer.activitySubject("Courses/Biology.ink", hidesNames: false), "Biology")
        XCTAssertEqual(StudyTimer.activitySubject("Courses/Biology.ink", hidesNames: true), "")
        // One that is shown already, also from before the app last quit.
        XCTAssertTrue(StudyTimer.mustEnd(subject: "Biology", hidesNames: true))
        XCTAssertFalse(StudyTimer.mustEnd(subject: "", hidesNames: true))
        XCTAssertFalse(StudyTimer.mustEnd(subject: "Biology", hidesNames: false))
    }

    /// Only the app's own lock decides, not one a test or a preview makes.
    func testAnotherLockDoesNotChangeTheNames() {
        let before = AppLockNames.hidden
        defaults.set(AppLockRules.json(AppLockValue(on: !before)), forKey: AppLockRules.key)
        _ = AppLockController(defaults: defaults)
        XCTAssertEqual(AppLockNames.hidden, before)
        XCTAssertEqual(AppLockNames.hidden, AppLockController.shared.value.on, "the names don't follow the app's lock")
    }

    func testASheetThatOpensByItselfWaitsForTheUnlock() {
        XCTAssertTrue(LockedSheet.waits(locked: true, isOpen: false))
        XCTAssertFalse(LockedSheet.waits(locked: false, isOpen: false))
        XCTAssertFalse(LockedSheet.waits(locked: true, isOpen: true), "a sheet that was open closed")
    }

    /// Only that an export waits is kept; a relaunch tells it once.
    func testAQuitWhileAnExportWaitsIsTold() {
        WaitingExports.mark("a", waits: true, in: defaults)
        WaitingExports.mark("b", waits: true, in: defaults)
        WaitingExports.mark("a", waits: false, in: defaults)
        XCTAssertEqual(defaults.stringArray(forKey: WaitingExports.key), ["b"])
        XCTAssertTrue(WaitingExports.wasLeftOver(in: defaults))
        XCTAssertFalse(WaitingExports.wasLeftOver(in: defaults))
    }

    @MainActor
    private final class Count {
        var opened = 0
        var lost = 0
    }

    /// A share sheet that UIKit opens (a diagram's): the lock comes on between the tap and the sheet. It opens once,
    /// after the unlock; when its screen has gone, that is told. Unlocked it opens at once (the control).
    func testALockBetweenTheTapAndTheShareSheetHoldsIt() async {
        for stays in [true, false] {
            defaults.set(AppLockRules.json(AppLockValue(on: true)), forKey: AppLockRules.key)
            let lock = AppLockController(defaults: defaults)
            XCTAssertTrue(lock.isLocked)
            let count = Count()
            let own: UserDefaults = defaults
            func share() {
                UnlockedShare.run(in: "w-1", lock: lock, defaults: own, lost: { count.lost += 1 }) {
                    count.opened += 1
                    return stays
                }
            }
            share()
            for _ in 0..<5 { await Task.yield() }
            XCTAssertEqual(count.opened, 0, "the share sheet opened after the lock came on")
            XCTAssertEqual(defaults.stringArray(forKey: WaitingExports.key)?.count, 1)

            UserDefaults.standard.set(true, forKey: "applock.fakeAuth")
            await lock.unlock()
            UserDefaults.standard.removeObject(forKey: "applock.fakeAuth")
            XCTAssertFalse(lock.isLocked)
            for _ in 0..<50 where count.opened == 0 { try? await Task.sleep(for: .milliseconds(20)) }
            XCTAssertEqual(count.opened, 1, "it did not open once after the unlock")
            XCTAssertEqual(count.lost, stays ? 0 : 1)
            XCTAssertNil(defaults.stringArray(forKey: WaitingExports.key))

            share()
            XCTAssertEqual(count.opened, 2, "the control: unlocked, it did not open at once")
        }
    }

    private struct Shared: Identifiable {
        let id = 1
    }

    @MainActor
    @Observable
    private final class Export {
        var item: Shared?
    }

    private struct Screen: View {
        @Bindable var export: Export
        var body: some View {
            Color.clear.unlockedSheet(item: $export.item) { _ in Text(verbatim: "shared") }
        }
    }

    /// With real views: the sheet stays away while the app's own lock is on, and opens by itself after the unlock.
    func testARealSheetOpensAfterTheUnlock() async throws {
        let lock = AppLockController.shared
        try XCTSkipIf(lock.isLocked, "the test app starts locked")
        let before = lock.value
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.session.role == .windowApplication })
        let export = Export()
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: Screen(export: export))
        window.rootViewController = host
        window.makeKeyAndVisible()
        windows.append(window)

        UserDefaults.standard.set(true, forKey: "applock.fakeAuth")
        defer { UserDefaults.standard.removeObject(forKey: "applock.fakeAuth") }
        // The default window's id, as the view reads it: away with the lock on is locked, with no lock screen.
        let id = InksteadWindow.main.id
        await lock.change(AppLockValue(on: true, afterMinutes: 0, quickCapture: before.quickCapture))
        lock.didEnterBackground(id)
        XCTAssertTrue(lock.isLocked(in: id))
        export.item = Shared()
        try await Task.sleep(for: .seconds(1))
        let openedLocked = host.presentedViewController != nil
        let kept = export.item != nil

        // Put back before the checks, whatever they say.
        lock.didBecomeActive(id)
        for _ in 0..<100 where lock.isLocked {
            await lock.unlock()
            try await Task.sleep(for: .milliseconds(50))
        }
        await lock.change(before)
        XCTAssertFalse(openedLocked, "the share sheet opened while locked")
        XCTAssertTrue(kept, "the export was lost")
        XCTAssertFalse(lock.isLocked)
        for _ in 0..<50 where host.presentedViewController == nil { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertNotNil(host.presentedViewController, "it did not open after the unlock")
        export.item = nil
        for _ in 0..<50 where host.presentedViewController != nil { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertNil(UserDefaults.standard.stringArray(forKey: WaitingExports.key), "still marked as waiting")
    }
}
