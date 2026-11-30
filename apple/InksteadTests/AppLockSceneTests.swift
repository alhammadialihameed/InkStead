// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The app lock in a real window scene (UI-26): what it keeps out of reach, also when it comes on over the blank cover,
/// and what waits for the unlock. The windows here are real, in the app's own scene; the lock is the app's own.
@MainActor
final class AppLockSceneTests: XCTestCase {
    private let suite = "AppLockSceneTests"
    private var defaults: UserDefaults!
    private var made: [UIWindow] = []
    private var covers: [AppLockSceneCover] = []

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        // Lets go of the test app's own window too: a test may end while it is locked.
        covers.forEach { $0.update(shows: false, holds: false, locked: false) }
        covers = []
        made.forEach { $0.isHidden = true }
        made = []
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func scene() throws -> UIWindowScene {
        try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.session.role == .windowApplication },
                      "the test app has no window scene")
    }

    /// A window of the app with a text field.
    private func appWindow(in scene: UIWindowScene) -> (window: UIWindow, field: UITextField) {
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        let field = UITextField(frame: CGRect(x: 20, y: 120, width: 200, height: 44))
        controller.view.addSubview(field)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        made.append(window)
        return (window, field)
    }

    /// A lock that is on, and unlocked now.
    private func unlockedController(after minutes: Int = 0) async -> AppLockController {
        defaults.set(AppLockRules.json(AppLockValue(on: true, afterMinutes: minutes)), forKey: AppLockRules.key)
        let controller = AppLockController(defaults: defaults)
        UserDefaults.standard.set(true, forKey: "applock.fakeAuth")
        await controller.unlock()
        UserDefaults.standard.removeObject(forKey: "applock.fakeAuth")
        XCTAssertFalse(controller.isLocked)
        return controller
    }

    private func cover(_ scene: UIWindowScene) -> AppLockSceneCover {
        let cover = AppLockSceneCover(scene: scene, windowID: "w-1", content: UIViewController())
        covers.append(cover)
        return cover
    }

    // MARK: The window

    /// The case that was wrong: the blank cover is up from leaving the app, and the lock comes on over it. The lock's
    /// window must be key, and what was typed in must not take text any more, but keep what was typed.
    func testALockThatComesOnOverTheBlankCoverTakesTheKeyboard() async throws {
        let scene = try scene()
        let controller = await unlockedController()
        controller.install(in: scene, window: "w-1")
        let cover = try XCTUnwrap(controller.cover(of: scene))
        covers.append(cover)
        XCTAssertTrue(cover.window.isHidden)
        let (window, field) = appWindow(in: scene)
        XCTAssertTrue(field.becomeFirstResponder())
        field.text = "not saved yet"

        controller.willResignActive()
        XCTAssertFalse(cover.window.isHidden, "the app switcher shows the app")
        controller.didEnterBackground("w-1")
        XCTAssertTrue(cover.window.isKeyWindow, "reachable on the way back")
        XCTAssertFalse(window.isUserInteractionEnabled)
        controller.didBecomeActive("w-1")

        XCTAssertTrue(controller.isLocked)
        XCTAssertFalse(cover.window.isHidden)
        XCTAssertTrue(cover.window.isKeyWindow)
        XCTAssertFalse(window.isKeyWindow)
        XCTAssertFalse(field.isFirstResponder, "typing still goes to the field under the lock")
        XCTAssertEqual(field.text, "not saved yet")
        XCTAssertFalse(window.isUserInteractionEnabled)
        XCTAssertTrue(window.accessibilityElementsHidden)
        XCTAssertTrue(cover.window.accessibilityViewIsModal)
    }

    /// A cover whose scene is gone is replaced: a new scene can get the identity of one that is gone, and it must not
    /// show without its lock.
    func testACoverWithoutItsSceneIsReplaced() throws {
        let scene = try scene()
        defaults.set(AppLockRules.json(AppLockValue(on: true)), forKey: AppLockRules.key)
        let controller = AppLockController(defaults: defaults)
        controller.install(in: scene, window: "w-1")
        let first = try XCTUnwrap(controller.cover(of: scene))
        covers.append(first)
        controller.install(in: scene, window: "w-1")
        XCTAssertTrue(controller.cover(of: scene) === first, "a cover that still has its scene stays")

        first.update(shows: false, holds: false, locked: false)
        first.window.windowScene = nil
        controller.install(in: scene, window: "w-2")
        let second = try XCTUnwrap(controller.cover(of: scene), "a new scene has no lock of its own")
        covers.append(second)
        XCTAssertFalse(second === first, "a new scene has no lock of its own")
        XCTAssertEqual(second.windowID, "w-2")
        XCTAssertTrue(second.window.windowScene === scene)
        XCTAssertFalse(second.window.isHidden, "locked, and no lock screen")
        XCTAssertTrue(second.window.isKeyWindow)
    }

    /// Back within the time the lock allows: nothing is locked, and the focus is where it was.
    func testComingBackInTimeLetsGo() async throws {
        let scene = try scene()
        let later = await unlockedController(after: 15)
        later.install(in: scene, window: "w-1")
        let cover = try XCTUnwrap(later.cover(of: scene))
        covers.append(cover)
        let (window, field) = appWindow(in: scene)
        XCTAssertTrue(field.becomeFirstResponder())

        later.didEnterBackground("w-1")
        XCTAssertTrue(cover.holds)
        XCTAssertFalse(later.isLocked(in: "w-1"), "15 minutes haven't passed")
        later.didBecomeActive("w-1")
        XCTAssertFalse(later.isLocked)
        XCTAssertFalse(cover.holds)
        XCTAssertTrue(cover.window.isHidden)
        XCTAssertTrue(window.isKeyWindow)
        XCTAssertTrue(field.isFirstResponder)
    }

    /// Unlocking puts back the window, the field and what they allowed before.
    func testLettingGoPutsBackWhatWasThere() throws {
        let scene = try scene()
        let (window, field) = appWindow(in: scene)
        let plain = UIWindow(windowScene: scene)
        plain.rootViewController = UIViewController()
        plain.isUserInteractionEnabled = false
        plain.accessibilityElementsHidden = true
        plain.isHidden = false
        made.append(plain)
        window.makeKey()
        XCTAssertTrue(field.becomeFirstResponder())
        field.text = "kept"

        let cover = cover(scene)
        cover.update(shows: true, holds: true, locked: true)
        XCTAssertTrue(cover.window.isKeyWindow)
        // Again, as each change of the lock does.
        cover.update(shows: true, holds: true, locked: true)
        cover.update(shows: false, holds: false, locked: false)
        XCTAssertTrue(cover.window.isHidden)
        XCTAssertTrue(window.isKeyWindow)
        XCTAssertTrue(window.isUserInteractionEnabled)
        XCTAssertFalse(window.accessibilityElementsHidden)
        XCTAssertTrue(field.isFirstResponder)
        XCTAssertEqual(field.text, "kept")
        XCTAssertFalse(plain.isUserInteractionEnabled, "it took no touches before either")
        XCTAssertTrue(plain.accessibilityElementsHidden)
    }

    /// A window, and a field that takes the focus by itself, that come while it is locked stay out of reach too.
    func testAWindowAndAFieldThatComeLaterStayOutOfReach() throws {
        let scene = try scene()
        let (first, oldField) = appWindow(in: scene)
        let cover = cover(scene)
        cover.update(shows: true, holds: true, locked: true)

        let (late, lateField) = appWindow(in: scene)
        XCTAssertTrue(cover.window.isKeyWindow, "a new window took the keyboard")
        XCTAssertFalse(late.isUserInteractionEnabled)
        XCTAssertTrue(late.accessibilityElementsHidden)
        for (window, field) in [(late, lateField), (first, oldField)] {
            _ = field.becomeFirstResponder()
            XCTAssertFalse(field.isFirstResponder)
            window.makeKey()
            XCTAssertTrue(cover.window.isKeyWindow)
        }
        // A field in the lock's own window, as in a quick note over the lock, still takes text.
        let own = UITextField(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
        cover.window.rootViewController?.view.addSubview(own)
        XCTAssertTrue(own.becomeFirstResponder())
        own.resignFirstResponder()
        cover.update(shows: false, holds: false, locked: false)
        XCTAssertTrue(late.isUserInteractionEnabled)
    }

    /// An app that starts locked covers its scene as soon as it is known, before its window shows anything: RootView
    /// installs the lock before it lets the shell show.
    func testAStartWithTheLockOnCoversAtOnce() throws {
        let scene = try scene()
        let (window, _) = appWindow(in: scene)
        defaults.set(AppLockRules.json(AppLockValue(on: true)), forKey: AppLockRules.key)
        let controller = AppLockController(defaults: defaults)
        controller.install(in: scene, window: "w-1")
        let cover = try XCTUnwrap(controller.cover(of: scene))
        covers.append(cover)
        XCTAssertFalse(cover.window.isHidden)
        XCTAssertTrue(cover.window.isKeyWindow)
        XCTAssertFalse(window.isUserInteractionEnabled)
        XCTAssertTrue(cover.window.rootViewController is UIHostingController<AppLockCover>, "not the real lock")
    }

    private final class ContextMenu: UIContextMenuInteraction {
        var closed = 0
        override func dismissMenu() { closed += 1 }
    }

    private final class EditMenu: UIEditMenuInteraction {
        var closed = 0
        override func dismissMenu() { closed += 1 }
    }

    private final class NoMenu: NSObject, UIContextMenuInteractionDelegate {
        func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                    configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? { nil }
    }

    /// Menus that are open when the lock comes on are closed; the cover for the app switcher alone leaves them.
    func testOpenMenusCloseWhenTheLockComesOn() throws {
        let scene = try scene()
        let (_, field) = appWindow(in: scene)
        let delegate = NoMenu()
        let context = ContextMenu(delegate: delegate), edit = EditMenu(delegate: nil)
        field.superview?.addInteraction(context)
        field.superview?.addInteraction(edit)
        let cover = cover(scene)
        cover.update(shows: true, holds: true, locked: false)
        XCTAssertEqual(context.closed + edit.closed, 0)
        cover.update(shows: true, holds: true, locked: true)
        XCTAssertGreaterThan(context.closed, 0, "an open menu stays over the lock")
        XCTAssertGreaterThan(edit.closed, 0, "an open menu stays over the lock")
        withExtendedLifetime(delegate) {}
    }

    // MARK: External display

    /// A display locks with the app's windows, from its first frame, and never takes the keyboard from the device. The
    /// test app's own scene stands in for the display's.
    func testAnExternalDisplayLocksWithTheApp() async throws {
        let scene = try scene()
        let (window, _) = appWindow(in: scene)
        defaults.set(AppLockRules.json(AppLockValue(on: true)), forKey: AppLockRules.key)
        let locked = AppLockController(defaults: defaults)
        locked.coverDisplay(scene)
        let first = try XCTUnwrap(locked.displayCover(of: scene))
        made.append(first)
        XCTAssertFalse(first.isHidden, "the display shows the slide while locked")
        XCTAssertFalse(first.isKeyWindow)
        XCTAssertTrue(window.isKeyWindow, "the display's cover took the keyboard")

        let controller = await unlockedController()
        controller.coverDisplay(scene)
        let cover = try XCTUnwrap(controller.displayCover(of: scene))
        made.append(cover)
        XCTAssertTrue(cover.isHidden, "the control: unlocked, the display shows the slide")
        controller.install(in: scene, window: "w-1")
        covers.append(try XCTUnwrap(controller.cover(of: scene)))
        controller.willResignActive()
        XCTAssertTrue(cover.isHidden, "Control Center doesn't cover the slide")
        controller.didEnterBackground("w-1")
        XCTAssertFalse(cover.isHidden, "no window of the app is in use")
        controller.didBecomeActive("w-1")
        XCTAssertTrue(controller.isLocked)
        XCTAssertFalse(cover.isHidden, "the display shows the slide while locked")
    }

    /// Back in time, or with another window in use, the slide goes on.
    func testAnExternalDisplayShowsTheSlideWhileTheAppIsInUse() async throws {
        let scene = try scene()
        let controller = await unlockedController(after: 15)
        controller.install(in: scene, window: "w-1")
        covers.append(try XCTUnwrap(controller.cover(of: scene)))
        controller.coverDisplay(scene)
        let cover = try XCTUnwrap(controller.displayCover(of: scene))
        made.append(cover)
        controller.didEnterBackground("w-2")
        XCTAssertTrue(cover.isHidden, "a window is still in use")
        controller.didEnterBackground("w-1")
        XCTAssertFalse(cover.isHidden)
        controller.didBecomeActive("w-1")
        XCTAssertFalse(controller.isLocked)
        XCTAssertTrue(cover.isHidden)
    }

    // MARK: Two windows

    /// One window comes back locked while the other is in use: only the first is locked, also while `isLockedNow`,
    /// which is for the whole app, says so.
    func testOnlyTheWindowThatWasAwayIsLocked() async {
        let controller = await unlockedController()
        controller.didEnterBackground("w-1")
        XCTAssertTrue(controller.isLockedNow)
        XCTAssertTrue(controller.isLocked(in: "w-1"))
        XCTAssertFalse(controller.isLocked(in: "w-2"))
        XCTAssertThrowsError(try controller.requireUnlocked(in: "w-1")) { XCTAssertTrue($0 is AppLockWaits) }
        XCTAssertNoThrow(try controller.requireUnlocked(in: "w-2"))
        // Its lock screen comes up as it comes back, and then over every window.
        controller.didBecomeActive("w-1")
        XCTAssertTrue(controller.isLocked(in: "w-1"))
        XCTAssertTrue(controller.isLocked(in: "w-2"))
    }

    // MARK: Accepting

    /// Add, Not mine, Let in and Decline change nothing in a locked window, and the request stays; in the other window
    /// the same call goes on to the library.
    func testNothingIsAcceptedOrDeclinedInALockedWindow() async throws {
        let controller = await unlockedController()
        controller.didEnterBackground("w-1")
        let backend = StubLibraryBackend()
        let store = LibraryStore(backend: backend)
        let before = backend.pairingRequest()
        for accept in [true, false] {
            do {
                try await store.answerPairing(accept: accept, in: "w-1", lock: controller)
                XCTFail("answered while locked")
            } catch {
                XCTAssertTrue(error is AppLockWaits, "\(error)")
            }
            XCTAssertEqual(backend.pairingRequest(), before)
            do {
                try await store.answerJoinRequest(id: "r", accept: accept, in: "w-1", lock: controller)
                XCTFail("answered while locked")
            } catch {
                XCTAssertTrue(error is AppLockWaits, "\(error)")
            }
            // The control: past the lock, the library answers (the stub has no request to answer).
            do {
                try await store.answerPairing(accept: accept, in: "w-2", lock: controller)
            } catch {
                XCTAssertFalse(error is AppLockWaits)
            }
            try await store.answerJoinRequest(id: "r", accept: accept, in: "w-2", lock: controller)
        }
    }

    /// A join that was already started waits for the unlock before the open library changes, also when its task is
    /// cancelled meanwhile.
    func testAStartedJoinWaitsForTheUnlock() async {
        let controller = await unlockedController()
        controller.didEnterBackground("w-1")
        controller.didBecomeActive("w-1")
        XCTAssertTrue(controller.isLocked)
        var opened: [String] = []
        let join = Task { @MainActor in
            await controller.unlocked(in: "w-1")
            opened.append("joined")
        }
        for _ in 0..<5 { await Task.yield() }
        join.cancel()
        for _ in 0..<5 { await Task.yield() }
        XCTAssertEqual(opened, [], "the library changed behind the lock")
        UserDefaults.standard.set(true, forKey: "applock.fakeAuth")
        defer { UserDefaults.standard.removeObject(forKey: "applock.fakeAuth") }
        // The app's own unlock may be asking still: until it is done.
        for _ in 0..<100 where controller.isLocked {
            await controller.unlock()
            try? await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertFalse(controller.isLocked)
        await join.value
        XCTAssertEqual(opened, ["joined"])
    }

    // MARK: What waits

    private func request(_ name: String) -> PairingRequestInfo {
        PairingRequestInfo(deviceName: name, platform: "ios", confirmCode: "123456")
    }

    func testARequestToAddADeviceAsksAfterTheUnlock() {
        var wait = PairingWait()
        XCTAssertTrue(wait.changed(from: nil, to: request("A"), locked: false))
        XCTAssertFalse(wait.changed(from: request("A"), to: nil, locked: false))
        XCTAssertFalse(wait.changed(from: nil, to: request("B"), locked: true), "asked behind the lock")
        var after = wait.unlocked()
        XCTAssertTrue(after.asks)
        XCTAssertFalse(after.missed)
        after = wait.unlocked()
        XCTAssertFalse(after.asks, "asked twice")
    }

    /// One that ended while locked is told, also one that was on screen already, or was replaced by another.
    func testARequestThatEndedWhileLockedIsTold() {
        var wait = PairingWait()
        XCTAssertFalse(wait.changed(from: nil, to: request("A"), locked: true))
        XCTAssertFalse(wait.changed(from: request("A"), to: nil, locked: true))
        var after = wait.unlocked()
        XCTAssertFalse(after.asks)
        XCTAssertTrue(after.missed)

        XCTAssertTrue(wait.changed(from: nil, to: request("A"), locked: false))
        XCTAssertFalse(wait.changed(from: request("A"), to: request("B"), locked: true))
        after = wait.unlocked()
        XCTAssertTrue(after.asks)
        XCTAssertTrue(after.missed)
    }

    func testTheNewestInviteLinkWaitsAndAnEarlierOneIsTold() throws {
        var held = HeldInvite()
        XCTAssertNil(held.take())
        held.hold("inkstead://join?a")
        held.hold("inkstead://join?a")
        var next = try XCTUnwrap(held.take())
        XCTAssertEqual(next.link, "inkstead://join?a")
        XCTAssertFalse(next.lostOne)
        XCTAssertNil(held.take(), "opened twice")
        held.hold("inkstead://join?a")
        held.hold("inkstead://join?b")
        next = try XCTUnwrap(held.take())
        XCTAssertEqual(next.link, "inkstead://join?b")
        XCTAssertTrue(next.lostOne)
    }

    /// The link itself is never saved, only that one waits, for each window; a relaunch tells it once.
    func testAQuitWhileAnInviteLinkWaitsIsToldWithoutSavingTheLink() {
        HeldInvite.mark("w-1", waits: true, in: defaults)
        HeldInvite.mark("w-2", waits: true, in: defaults)
        HeldInvite.mark("w-1", waits: false, in: defaults)
        XCTAssertEqual(defaults.stringArray(forKey: HeldInvite.key), ["w-2"])
        XCTAssertTrue(HeldInvite.wasLeftOver(in: defaults))
        XCTAssertFalse(HeldInvite.wasLeftOver(in: defaults))
        HeldInvite.mark("w-1", waits: true, in: defaults)
        HeldInvite.mark("w-1", waits: false, in: defaults)
        XCTAssertFalse(HeldInvite.wasLeftOver(in: defaults))
    }
}
