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

    private func appScene() throws -> UIWindowScene {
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

    private func makeCover(_ scene: UIWindowScene) -> AppLockSceneCover {
        let cover = AppLockSceneCover(scene: scene, windowID: "w-1", content: UIViewController())
        covers.append(cover)
        return cover
    }

    // MARK: The window

    /// The case that was wrong: the blank cover is up from leaving the app, and the lock comes on over it. The lock's
    /// window must be key, and what was typed in must not take text any more, but keep what was typed.
    func testALockThatComesOnOverTheBlankCoverTakesTheKeyboard() async throws {
        let scene = try appScene()
        let controller = await unlockedController()
        controller.install(in: scene, window: "w-1")
        let cover = try XCTUnwrap(controller.cover(of: scene))
        covers.append(cover)
        XCTAssertTrue(cover.window.isHidden)
        let (window, field) = appWindow(in: scene)
        XCTAssertTrue(field.becomeFirstResponder())
        field.text = "not saved yet"

        controller.willResignActive("w-1")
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
        let scene = try appScene()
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
        let scene = try appScene()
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
        let scene = try appScene()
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

        let cover = makeCover(scene)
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
        let scene = try appScene()
        let (first, oldField) = appWindow(in: scene)
        let cover = makeCover(scene)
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
        let scene = try appScene()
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
        let scene = try appScene()
        let (_, field) = appWindow(in: scene)
        let delegate = NoMenu()
        let context = ContextMenu(delegate: delegate), edit = EditMenu(delegate: nil)
        field.superview?.addInteraction(context)
        field.superview?.addInteraction(edit)
        let cover = makeCover(scene)
        cover.update(shows: true, holds: true, locked: false)
        XCTAssertEqual(context.closed + edit.closed, 0)
        cover.update(shows: true, holds: true, locked: true)
        XCTAssertGreaterThan(context.closed, 0, "an open menu stays over the lock")
        XCTAssertGreaterThan(edit.closed, 0, "an open menu stays over the lock")
        withExtendedLifetime(delegate) {}
    }

    private final class MenuButton: UIButton {
        var shown = 0, ended = 0
        override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                             willDisplayMenuFor configuration: UIContextMenuConfiguration,
                                             animator: (any UIContextMenuInteractionAnimating)?) {
            super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
            shown += 1
        }

        override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                             willEndFor configuration: UIContextMenuConfiguration,
                                             animator: (any UIContextMenuInteractionAnimating)?) {
            super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
            ended += 1
        }
    }

    private final class EditMenuDelegate: NSObject, UIEditMenuInteractionDelegate {
        var shown = 0, ended = 0
        func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration,
                                 suggestedActions: [UIMenuElement]) -> UIMenu? {
            UIMenu(children: [UIAction(title: "Choose") { _ in XCTFail("the lock chose something in a menu") }])
        }

        func editMenuInteraction(_ interaction: UIEditMenuInteraction, willPresentMenuFor configuration: UIEditMenuConfiguration,
                                 animator: any UIEditMenuInteractionAnimating) { shown += 1 }

        func editMenuInteraction(_ interaction: UIEditMenuInteraction, willDismissMenuFor configuration: UIEditMenuConfiguration,
                                 animator: any UIEditMenuInteractionAnimating) { ended += 1 }
    }

    /// A button's real menu and a real edit menu. AppLockMenuUITests has SwiftUI's menu, a long press and selected text.
    func testRealMenusCloseWhenTheLockComesOn() async throws {
        let scene = try appScene()
        let (window, _) = appWindow(in: scene)
        let view = try XCTUnwrap(window.rootViewController?.view)
        let button = MenuButton(type: .system)
        button.frame = CGRect(x: 20, y: 200, width: 120, height: 44)
        button.setTitle("Menu", for: .normal)
        button.menu = UIMenu(children: [UIAction(title: "Choose") { _ in XCTFail("the lock chose something in a menu") }])
        button.showsMenuAsPrimaryAction = true
        view.addSubview(button)
        let delegate = EditMenuDelegate()
        let edit = UIEditMenuInteraction(delegate: delegate)
        view.addInteraction(edit)
        window.layoutIfNeeded()

        for kind in ["button", "edit"] {
            let isOpen = { kind == "button" ? button.shown > button.ended : delegate.shown > delegate.ended }
            if kind == "button" {
                button.performPrimaryAction()
            } else {
                edit.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: CGPoint(x: 80, y: 300)))
            }
            for _ in 0..<50 where !isOpen() { try await Task.sleep(for: .milliseconds(100)) }
            XCTAssertTrue(isOpen(), "the control: the \(kind) menu did not open")
            try await Task.sleep(for: .seconds(1))
            XCTAssertTrue(isOpen(), "the control: the \(kind) menu closed by itself")
            let cover = makeCover(scene)
            cover.update(shows: true, holds: true, locked: true)
            for _ in 0..<30 where isOpen() { try await Task.sleep(for: .milliseconds(100)) }
            XCTAssertFalse(isOpen(), "a real \(kind) menu stays over the lock")
            cover.update(shows: false, holds: false, locked: false)
            window.makeKey()
        }
    }

    // MARK: External display

    /// A display locks with the app's windows, from its first frame, and never takes the keyboard from the device. The
    /// test app's own scene stands in for the display's.
    func testAnExternalDisplayLocksWithTheApp() async throws {
        let scene = try appScene()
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
        controller.didBecomeActive("w-1")
        controller.coverDisplay(scene)
        let cover = try XCTUnwrap(controller.displayCover(of: scene))
        made.append(cover)
        XCTAssertTrue(cover.isHidden, "the control: a window is in use, and the display is covered")
        controller.willResignActive("w-1")
        XCTAssertTrue(cover.isHidden, "Control Center covers the slide")
        controller.didEnterBackground("w-1")
        XCTAssertFalse(cover.isHidden, "no window of the app is in use")
        controller.didBecomeActive("w-1")
        XCTAssertTrue(controller.isLocked)
        XCTAssertFalse(cover.isHidden, "the display shows the slide while locked")
    }

    /// Back in time, or with another window in use, the slide goes on.
    func testAnExternalDisplayShowsTheSlideWhileTheAppIsInUse() async throws {
        let scene = try appScene()
        let controller = await unlockedController(after: 15)
        controller.didBecomeActive("w-1")
        controller.didBecomeActive("w-2")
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

    /// With no window left the display stays covered, also one that connects then; the first window that comes back
    /// decides.
    func testADisplayStaysCoveredWithNoWindowLeft() async throws {
        for due in [true, false] {
            let display = try appScene()
            let setup = await sceneController(after: 15)
            let (controller, center, clock) = (setup.controller, setup.center, setup.clock)
            controller.coverDisplay(display)
            let cover = try XCTUnwrap(controller.displayCover(of: display))
            made.append(cover)
            XCTAssertFalse(cover.isHidden, "shown before any window is in use")
            controller.sceneState = { _ in .foregroundActive }
            controller.install(in: display, window: "w-1")
            covers.append(try XCTUnwrap(controller.cover(of: display)))
            XCTAssertTrue(cover.isHidden, "the control: a window is in use")
            try leaveAndDisconnect(display, controller, center)
            XCTAssertNil(controller.cover(of: display))
            controller.coverDisplay(display)
            XCTAssertFalse(cover.isHidden, "the display shows the slide with no window left")
            clock.time += due ? 16 * 60 : 60
            XCTAssertEqual(controller.isLockedNow, due)
            XCTAssertFalse(cover.isHidden, "the display shows the slide with no window left")

            // Another window, with an id of its own: first on its way to the front, then in use.
            controller.sceneState = { _ in .foregroundInactive }
            controller.install(in: display, window: "w-new")
            let back = try XCTUnwrap(controller.cover(of: display))
            covers.append(back)
            XCTAssertTrue(back.holds, "its library can be reached before the lock has decided")
            XCTAssertFalse(back.window.isHidden)
            XCTAssertFalse(cover.isHidden)
            center.post(name: UIScene.didActivateNotification, object: display)
            XCTAssertEqual(controller.isLocked, due)
            XCTAssertEqual(back.holds, due)
            XCTAssertEqual(cover.isHidden, !due)
            back.update(shows: false, holds: false, locked: false)
        }
    }

    // MARK: Two windows

    private final class Clock {
        var time = Date(timeIntervalSince1970: 1_000_000)
    }

    /// An unlocked controller with a clock of its own, and scenes' events from a center of its own, so the app's other
    /// observers don't hear them.
    private func sceneController(
        after minutes: Int
    ) async -> (controller: AppLockController, center: NotificationCenter, clock: Clock) {
        defaults.set(AppLockRules.json(AppLockValue(on: true, afterMinutes: minutes)), forKey: AppLockRules.key)
        let center = NotificationCenter(), clock = Clock()
        let controller = AppLockController(defaults: defaults, center: center)
        controller.now = { clock.time }
        await unlock(controller)
        XCTAssertFalse(controller.isLocked)
        return (controller, center, clock)
    }

    /// The scene goes to the background and away. A real scene takes its windows with it; the test app's stays, so the
    /// old cover lets go of them, or the next one would remember them as out of reach.
    private func leaveAndDisconnect(
        _ scene: UIWindowScene, _ controller: AppLockController, _ center: NotificationCenter
    ) throws {
        let old = try XCTUnwrap(controller.cover(of: scene))
        center.post(name: UIScene.didEnterBackgroundNotification, object: scene)
        XCTAssertTrue(old.holds, "reachable in the background")
        center.post(name: UIScene.didDisconnectNotification, object: scene)
        old.update(shows: false, holds: false, locked: false)
    }

    /// Until it is unlocked: the app's own unlock may be asking still. Only the system's answer is replaced.
    private func unlock(_ controller: AppLockController) async {
        UserDefaults.standard.set(true, forKey: "applock.fakeAuth")
        defer { UserDefaults.standard.removeObject(forKey: "applock.fakeAuth") }
        for _ in 0..<100 where controller.isLocked {
            await controller.unlock()
            if controller.isLocked { try? await Task.sleep(for: .milliseconds(50)) }
        }
    }

    /// One window is away while the other is in use: only the first is locked, and the app as a whole is in use. As the
    /// first comes back, every window locks.
    func testOnlyTheWindowThatWasAwayIsLocked() async {
        let controller = await unlockedController()
        controller.didBecomeActive("w-1")
        controller.didBecomeActive("w-2")
        controller.didEnterBackground("w-1")
        XCTAssertFalse(controller.isLockedNow)
        XCTAssertTrue(controller.isLocked(in: "w-1"))
        XCTAssertFalse(controller.isLocked(in: "w-2"))
        XCTAssertThrowsError(try controller.requireUnlocked(in: "w-1")) { XCTAssertTrue($0 is AppLockWaits) }
        XCTAssertNoThrow(try controller.requireUnlocked(in: "w-2"))
        controller.didBecomeActive("w-1")
        XCTAssertTrue(controller.isLocked(in: "w-1"))
        XCTAssertTrue(controller.isLocked(in: "w-2"))
    }

    /// Another window that comes back, also in time, doesn't clear a window's own time.
    func testAnotherWindowDoesNotClearAWindowsTime() async {
        let (controller, _, clock) = await sceneController(after: 15)
        controller.didBecomeActive("a")
        controller.didEnterBackground("a")
        clock.time += 60
        controller.didBecomeActive("b")
        XCTAssertFalse(controller.isLocked)
        clock.time += 5 * 60
        controller.didEnterBackground("b")
        controller.didBecomeActive("b")
        clock.time += 10 * 60
        XCTAssertFalse(controller.isLockedNow, "a window is in use")
        XCTAssertFalse(controller.isLocked(in: "b"))
        XCTAssertTrue(controller.isLocked(in: "a"))
        controller.didBecomeActive("a")
        XCTAssertTrue(controller.isLocked, "a window that was away too long opened without locking")

        // An unlock checks the person for every window: one still away starts its time again, and no sooner.
        controller.didEnterBackground("b")
        clock.time += 60 * 60
        await unlock(controller)
        XCTAssertFalse(controller.isLocked)
        clock.time += 14 * 60
        XCTAssertFalse(controller.isLocked(in: "b"))
        clock.time += 60
        XCTAssertTrue(controller.isLocked(in: "b"))
        XCTAssertFalse(controller.isLocked(in: "a"), "refused in the window in use")
        controller.didBecomeActive("b")
        XCTAssertTrue(controller.isLocked)
    }

    /// Its scene goes away and a new one shows the same window: in use already, or only later. Never stuck behind the
    /// cover, and a lock that's due comes on.
    func testANewSceneForAWindowIsNeverStuckAndKeepsItsTime() async throws {
        let scene = try appScene()
        for due in [true, false] {
            for state in [UIScene.ActivationState.foregroundActive, .foregroundInactive, .background] {
                let (controller, center, clock) = await sceneController(after: 15)
                controller.sceneState = { _ in .foregroundActive }
                controller.install(in: scene, window: "main")
                covers.append(try XCTUnwrap(controller.cover(of: scene)))
                try leaveAndDisconnect(scene, controller, center)
                XCTAssertNil(controller.cover(of: scene))
                clock.time += due ? 16 * 60 : 60
                XCTAssertEqual(controller.isLocked(in: "main"), due)
                // Comes to the front before its window is known: no one hears that.
                center.post(name: UIScene.didActivateNotification, object: scene)

                controller.sceneState = { _ in state }
                controller.install(in: scene, window: "main")
                let cover = try XCTUnwrap(controller.cover(of: scene))
                covers.append(cover)
                let what = "\(state.rawValue), due: \(due)"
                if state != .foregroundActive {
                    XCTAssertTrue(cover.holds, "\(what): reachable before the lock has decided")
                    center.post(name: UIScene.didActivateNotification, object: scene)
                }
                XCTAssertEqual(controller.isLocked, due, "\(what): the new scene lost its time")
                XCTAssertEqual(cover.holds, due, "\(what): the window is stuck behind the cover")
                XCTAssertEqual(cover.window.isHidden, !due, "\(what): the window is stuck behind the cover")
                await unlock(controller)
                XCTAssertTrue(cover.window.isHidden, what)
                XCTAssertFalse(controller.isLocked(in: "main"), what)
            }
        }
    }

    /// An old scene whose events come late, when a new one shows the same window, changes nothing. A second real scene
    /// can't be made here, so a plain object gives the old scene's events.
    func testALateEventOfAnOldSceneChangesNothing() async throws {
        let scene = try appScene()
        let (controller, center, _) = await sceneController(after: 0)
        controller.sceneState = { _ in .foregroundActive }
        controller.install(in: scene, window: "old")
        covers.append(try XCTUnwrap(controller.cover(of: scene)))
        // The window now shows in another scene.
        controller.windowMoved("old", to: ObjectIdentifier(center))
        center.post(name: UIScene.willDeactivateNotification, object: scene)
        center.post(name: UIScene.didEnterBackgroundNotification, object: scene)
        center.post(name: UIScene.didDisconnectNotification, object: scene)
        XCTAssertFalse(controller.isLocked(in: "old"), "a late event locked a window in use")
        XCTAssertFalse(controller.isLockedNow)
        XCTAssertFalse(controller.isShielded)
        XCTAssertNil(controller.cover(of: scene), "the old scene's cover stays")
    }

    /// A window that leaves doesn't put its blank cover over another that stays in use.
    func testALeavingWindowDoesNotCoverTheOther() async throws {
        let scene = try appScene()
        let controller = await unlockedController(after: 15)
        controller.sceneState = { _ in .foregroundActive }
        controller.install(in: scene, window: "w-1")
        let cover = try XCTUnwrap(controller.cover(of: scene))
        covers.append(cover)
        controller.didBecomeActive("w-2")
        controller.willResignActive("w-2")
        controller.didEnterBackground("w-2")
        XCTAssertTrue(cover.window.isHidden, "a window in use is covered")
        XCTAssertFalse(cover.holds)
        controller.willResignActive("w-1")
        XCTAssertFalse(cover.window.isHidden, "the control: its own cover doesn't come")
    }

    /// What was asked in a window that has gone follows the app as a whole, so it can't wait forever.
    func testAWindowThatHasGoneFollowsTheApp() async throws {
        let scene = try appScene()
        let (controller, center, _) = await sceneController(after: 0)
        controller.sceneState = { _ in .foregroundActive }
        controller.install(in: scene, window: "w-1")
        covers.append(try XCTUnwrap(controller.cover(of: scene)))
        try leaveAndDisconnect(scene, controller, center)
        XCTAssertTrue(controller.isLocked(in: "w-1"))
        controller.didBecomeActive("w-2")
        XCTAssertTrue(controller.isLocked, "a new window opened without the lock")
        await unlock(controller)
        XCTAssertFalse(controller.isLocked(in: "w-1"))
        await controller.unlocked(in: "w-1")
    }

    /// AP-7: a window's lock that becomes due while the waiting tasks are checked. Each one is checked once, so a task
    /// that goes on is out of the list and can't be resumed a second time.
    func testAWaitingTaskIsResumedOnceWhenTheLockBecomesDueMeanwhile() async {
        let (controller, _, clock) = await sceneController(after: 15)
        let start = clock.time, due = start + 16 * 60
        controller.didBecomeActive("w-2")
        controller.didBecomeActive("w-1")
        controller.didEnterBackground("w-1")
        clock.time = due
        let waiting = Task { @MainActor in await controller.unlocked(in: "w-1") }
        for _ in 0..<100 where controller.waitingCount == 0 { await Task.yield() }
        XCTAssertEqual(controller.waitingCount, 1, "the task doesn't wait")

        // Not due at the first read, due from the next one on.
        clock.time = start + 60
        controller.now = { defer { clock.time = due }; return clock.time }
        controller.lockedNotebookOpen.toggle()
        for _ in 0..<50 { await Task.yield() }
        XCTAssertTrue(controller.isLocked(in: "w-1"))
        XCTAssertEqual(controller.waitingCount, 1, "a resumed task stayed in the list: it would be resumed again")
        guard controller.waitingCount == 1 else { return }

        // In time again: the task is resumed once more and ends.
        controller.now = { start + 60 }
        controller.lockedNotebookOpen.toggle()
        await waiting.value
        XCTAssertEqual(controller.waitingCount, 0)
    }

    // MARK: Accepting

    /// A library with a device that waits to be added, and the same for a person who waits to join.
    private func waitingLibrary() -> StubLibraryBackend {
        let backend = StubLibraryBackend()
        backend.syncState.enabled = true
        backend.syncState.request = request("Tablet")
        backend.syncState.joinRequests = [
            CollabJoinRequest(id: "r-1", name: "Sam", platform: "ios", role: .editor, confirmCode: "123456"),
        ]
        return backend
    }

    /// `answer` in the locked window changes nothing and throws AppLockWaits. The control: the same call, with a request
    /// of its own, in the other window, which is in use, does change it.
    private func checkAnswer(
        _ message: String, changes: (StubLibraryBackend) -> Bool,
        answer: (LibraryStore, String, AppLockController) async throws -> Void
    ) async throws {
        let controller = await unlockedController()
        controller.didBecomeActive("w-1")
        controller.didBecomeActive("w-2")
        controller.didEnterBackground("w-1")
        XCTAssertTrue(controller.isLocked(in: "w-1"))
        XCTAssertFalse(controller.isLocked(in: "w-2"))

        let locked = waitingLibrary()
        do {
            try await answer(LibraryStore(backend: locked), "w-1", controller)
            XCTFail(message)
        } catch {
            XCTAssertTrue(error is AppLockWaits, "\(error)")
        }
        XCTAssertFalse(changes(locked), message)

        let open = waitingLibrary()
        try await answer(LibraryStore(backend: open), "w-2", controller)
        XCTAssertTrue(changes(open), "the control: nothing changed in the window in use")
    }

    func testAddChangesNothingInALockedWindow() async throws {
        let before = waitingLibrary().syncState.devices.count
        try await checkAnswer("Add added a device while locked", changes: {
            $0.pairingRequest() == nil && $0.syncState.devices.count == before + 1
        }, answer: { try await $0.answerPairing(accept: true, in: $1, lock: $2) })
    }

    func testNotMineChangesNothingInALockedWindow() async throws {
        try await checkAnswer("Not mine refused a device while locked", changes: { $0.pairingRequest() == nil },
                              answer: { try await $0.answerPairing(accept: false, in: $1, lock: $2) })
    }

    func testLetInChangesNothingInALockedWindow() async throws {
        try await checkAnswer("Let in let someone in while locked", changes: {
            $0.joinRequests().isEmpty && $0.syncState.letIn == ["r-1"]
        }, answer: { try await $0.answerJoinRequest(id: "r-1", accept: true, in: $1, lock: $2) })
    }

    func testDeclineChangesNothingInALockedWindow() async throws {
        try await checkAnswer("Decline refused someone while locked", changes: {
            $0.joinRequests().isEmpty && $0.syncState.letIn.isEmpty
        }, answer: { try await $0.answerJoinRequest(id: "r-1", accept: false, in: $1, lock: $2) })
    }

    /// A join that was already started waits for the unlock before the open library changes, also when its task is
    /// cancelled meanwhile.
    func testAStartedJoinWaitsForTheUnlock() async {
        let controller = await unlockedController()
        controller.didBecomeActive("w-1")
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
