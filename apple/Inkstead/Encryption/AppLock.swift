// SPDX-License-Identifier: GPL-3.0-or-later

import LocalAuthentication
import Observation
import SwiftUI
import UIKit

/// The system's check of the person: Face ID, Touch ID or Optic ID, with the
/// iPad's passcode as the way back (UI-26, PAG-25). Inkstead keeps no secret
/// for it.
enum SystemAuth {
    /// With `-applock.fakeAuth YES` (debug builds only) the check passes at
    /// once, for UI tests on a simulator without a passcode.
    static var isFaked: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "applock.fakeAuth")
        #else
        false
        #endif
    }

    /// Whether the iPad has a passcode, without which there is nothing to
    /// check against.
    static var isAvailable: Bool {
        if isFaked { return true }
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    /// Asks for a face, finger or the passcode. False when it was cancelled
    /// or failed.
    @MainActor private static var current: LAContext?

    @MainActor
    static func check(reason: String) async -> Bool {
        if isFaked { return true }
        let context = LAContext()
        context.localizedCancelTitle = EL.tr("Cancel")
        current = context
        defer { if current === context { current = nil } }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }

    /// Takes away a prompt that is showing, as if it was cancelled.
    @MainActor
    static func cancel() {
        current?.invalidate()
        current = nil
    }
}

/// The app lock of this iPad (UI-26): the setting, whether Inkstead is
/// locked now, and the window that covers every scene while it is, and in
/// the app switcher. One for the app; the setting stays on this iPad.
@MainActor
@Observable
final class AppLockController {
    static let shared = AppLockController()

    private let defaults: UserDefaults
    private(set) var value: AppLockValue
    /// The lock screen covers the app.
    private(set) var isLocked: Bool
    /// The blank cover for the app switcher, while Inkstead isn't active.
    private(set) var isShielded = false
    /// A quick note written while locked; the lock screen shows only it.
    var capture: LibraryEntry? {
        didSet { if capture != nil { SystemAuth.cancel() } }
    }
    /// Set by the library: a locked notebook is open in a tab.
    /// Screens showing a secret (the recovery code): the app switcher's picture is covered while any is up, even
    /// with the app lock off.
    private(set) var sensitiveScreens = 0

    /// A screen with a secret appeared. (Counted with methods: a didSet that sets the property again recurses
    /// without end under @Observable.)
    func secretShown() {
        sensitiveScreens += 1
    }

    /// That screen went away; never below zero.
    func secretHidden() {
        sensitiveScreens = max(0, sensitiveScreens - 1)
    }

    var lockedNotebookOpen = false {
        didSet { if oldValue != lockedNotebookOpen { updateWindows() } }
    }
    /// What waited for the lock to go: a capture without "Quick capture while locked".
    @ObservationIgnored private var leftAt: Date?
    @ObservationIgnored private var isChecking = false
    /// Each scene's lock window.
    @ObservationIgnored private var covers: [ObjectIdentifier: AppLockSceneCover] = [:]
    /// The cover over each external display.
    @ObservationIgnored private var displayCovers: [ObjectIdentifier: UIWindow] = [:]
    /// The windows (InksteadWindow's ids) that went to the background and aren't active again.
    private(set) var awayWindows: Set<String> = []
    /// What waits for a window's unlock (`unlocked(in:)`).
    @ObservationIgnored private var waiters: [(window: String, resume: CheckedContinuation<Void, Never>)] = []
    @ObservationIgnored weak var store: LibraryStore?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = AppLockRules.parse(defaults.string(forKey: AppLockRules.key))
        value = stored
        isLocked = AppLockRules.locksOnReturn(stored, leftAt: nil)
        updateNames()
    }

    /// The lock screen or the blank cover is up in every window.
    var isCovering: Bool { isLocked || isShielded }

    /// Whether `window` is locked: the lock screen is up, or the window is coming back and its lock screen comes up as
    /// it does. Unlike `isLockedNow`, another window in the background doesn't count: this one may be in use.
    func isLocked(in window: String) -> Bool {
        isLocked || (awayWindows.contains(window) && AppLockRules.lockedNow(value, isLocked: false, leftAt: leftAt))
    }

    /// Throws while `window` is locked. For right before a change, with no `await` in between: the lock changes on the
    /// main actor too, so it can't come on between the check and the change.
    func requireUnlocked(in window: String) throws {
        if isLocked(in: window) { throw AppLockWaits() }
    }

    /// Returns once `window` is unlocked, also when the task was cancelled meanwhile.
    func unlocked(in window: String) async {
        while isLocked(in: window) {
            await withCheckedContinuation { waiters.append((window, $0)) }
        }
    }

    /// Whether nothing under `window`'s cover may be reached. From when the window goes to the background until it is
    /// active again, so there is no moment on the way back; then for as long as it is locked.
    private func holds(_ window: String) -> Bool {
        isLocked || (value.on && awayWindows.contains(window))
    }

    /// Turns the lock on after one check, so nobody locks themselves out; turning it off asks too.
    func setOn(_ on: Bool) async {
        if on {
            guard SystemAuth.isAvailable, await SystemAuth.check(reason: EL.tr("Turn on the app lock")) else { return }
            save(AppLockValue(on: true, afterMinutes: value.afterMinutes, quickCapture: value.quickCapture))
        } else {
            await change(AppLockValue(on: false, afterMinutes: value.afterMinutes, quickCapture: value.quickCapture))
        }
    }

    func setAfter(_ after: AppLockAfter) async {
        await change(AppLockValue(on: value.on, afterMinutes: after.rawValue, quickCapture: value.quickCapture))
    }

    func setQuickCapture(_ on: Bool) async {
        await change(AppLockValue(on: value.on, afterMinutes: value.afterMinutes, quickCapture: on))
    }

    /// Saves `next`, after Face ID, Touch ID or the passcode when it weakens the lock (`AppLockRules.weakens`).
    /// Without a passcode on the device there is nothing to check, and the lock can't hold anyway.
    @discardableResult
    func change(_ next: AppLockValue) async -> Bool {
        if AppLockRules.weakens(from: value, to: next), SystemAuth.isAvailable {
            guard await SystemAuth.check(reason: EL.tr("Change the app lock")) else { return false }
        }
        save(next)
        return true
    }

    private func save(_ next: AppLockValue) {
        value = AppLockRules.parse(AppLockRules.json(next))
        defaults.set(AppLockRules.json(value), forKey: AppLockRules.key)
        updateNames()
        updateWindows()
        // The Today widget follows the lock, and so do the reminders waiting to ring (their text
        // and buttons).
        store?.changed()
        let reminders = ReminderScheduler.shared
        Task { await reminders.reschedule(library: reminders.libraryProvider(), replacing: true) }
    }

    /// Only for the app's own lock: the tests make others.
    private func updateNames() {
        if defaults === UserDefaults.standard { AppLockNames.update(hidden: value.on) }
    }

    // MARK: Coming and going

    /// The scene went to the background: remember when, and keep the cover
    /// up for the snapshot.
    func didEnterBackground(_ window: String? = nil) {
        leftAt = Date()
        if let window { awayWindows.insert(window) }
        shieldIfNeeded()
        updateWindows()
    }

    /// The scene is no longer active (the app switcher, a system sheet).
    func willResignActive() {
        shieldIfNeeded()
    }

    func didBecomeActive(_ window: String? = nil) {
        // Coming back from the system's own prompt is no return: asking
        // again there would loop after a cancel.
        var locksNow = false
        if let leftAt, AppLockRules.locksOnReturn(value, leftAt: leftAt) {
            isLocked = true
            capture = nil
            locksNow = true
        }
        leftAt = nil
        if let window { awayWindows.remove(window) }
        isShielded = false
        updateWindows()
        if locksNow { Task { await unlock() } }
    }

    private func shieldIfNeeded() {
        guard sensitiveScreens > 0 || AppLockRules.hidesInAppSwitcher(value, lockedNotebookOpen: lockedNotebookOpen) else { return }
        isShielded = true
        updateWindows()
    }

    /// Asks for the face, finger or passcode, and opens the app on success.
    func unlock() async {
        guard isLocked, !isChecking, capture == nil else { return }
        isChecking = true
        let ok = await SystemAuth.check(reason: EL.tr("Unlock Inkstead"))
        isChecking = false
        guard ok else { return }
        isLocked = false
        capture = nil
        updateWindows()
        // What waited for the unlock, in turn (kept on disk while it waited).
        WaitingRequests.shared.handOn()
    }

    /// Whether a quick capture may show its note now.
    var capturesWhileLocked: Bool { AppLockRules.capturesWhileLocked(value) }

    /// Whether Inkstead counts as locked now, also while it is in the background (Siri,
    /// Shortcuts): `isLocked` only turns on when the app comes back.
    var isLockedNow: Bool { AppLockRules.lockedNow(value, isLocked: isLocked, leftAt: leftAt) }

    // MARK: The window

    /// Covers `scene`, which shows `window`. Called before the window shows anything of the library.
    func install(in scene: UIWindowScene, window: String) {
        let key = ObjectIdentifier(scene)
        // A cover whose scene is gone doesn't count: the system can give a new scene the same identity.
        if covers[key]?.window.windowScene !== scene {
            covers[key] = AppLockSceneCover(scene: scene, windowID: window,
                                            content: UIHostingController(rootView: AppLockCover(controller: self)))
        }
        updateWindows()
    }

    /// The lock over `scene`, for the tests.
    func cover(of scene: UIWindowScene) -> AppLockSceneCover? { covers[ObjectIdentifier(scene)] }

    /// Covers an external display's scene. Called before it shows anything, so a display that connects while locked
    /// starts covered. Nothing can be typed or tapped there, so its cover never becomes the key window: the lock on the
    /// device needs the keyboard.
    func coverDisplay(_ scene: UIWindowScene) {
        let key = ObjectIdentifier(scene)
        if displayCovers[key]?.windowScene !== scene {
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert + 2
            window.isUserInteractionEnabled = false
            window.rootViewController = UIHostingController(rootView: AppLockShield().inkThemed())
            displayCovers[key] = window
        }
        updateWindows()
    }

    /// The cover over an external display, for the tests.
    func displayCover(of scene: UIWindowScene) -> UIWindow? { displayCovers[ObjectIdentifier(scene)] }

    /// The display is covered with the lock (UI-26: every window locks together), and with the lock on also while no
    /// window of the app is in use, until one is active again and the lock has decided.
    private var coversDisplays: Bool {
        isLocked || (value.on && !covers.isEmpty && covers.values.allSatisfy { awayWindows.contains($0.windowID) })
    }

    private func updateWindows() {
        covers = covers.filter { $0.value.window.windowScene != nil }
        displayCovers = displayCovers.filter { $0.value.windowScene != nil }
        let covered = coversDisplays
        for window in displayCovers.values { window.isHidden = !covered }
        for cover in covers.values {
            let out = holds(cover.windowID)
            cover.update(shows: isCovering || out, holds: out, locked: isLocked)
        }
        let ready = waiters.filter { !isLocked(in: $0.window) }
        waiters.removeAll { !isLocked(in: $0.window) }
        ready.forEach { $0.resume.resume() }
    }
}

/// The window is locked, so nothing changed: what was asked for waits for the unlock.
struct AppLockWaits: Error {}

/// What the lock window shows: the lock screen, a quick note written while
/// locked, or a blank cover for the app switcher.
struct AppLockCover: View {
    let controller: AppLockController

    var body: some View {
        Group {
            if controller.isLocked, let capture = controller.capture, let store = controller.store {
                AppLockCaptureView(entry: capture) { controller.capture = nil }
                    .environment(store)
            } else if controller.isLocked {
                AppLockScreen(controller: controller)
            } else {
                AppLockShield()
            }
        }
        .inkThemed()
    }
}

/// The blank screen the app switcher shows (flow 8, app-switcher): the mark
/// and the name, no titles and no pages. Also Settings › Privacy's preview.
struct AppLockShield: View {
    @Environment(\.inkColors) private var colors
    /// The mark, growing with the text.
    @ScaledMetric(relativeTo: .title) private var mark: CGFloat = 72

    var body: some View {
        ZStack {
            colors.surface.ignoresSafeArea()
            VStack(spacing: Tokens.Spacing.s3) {
                BrandMark()
                    .frame(height: mark)
                Text(verbatim: "Inkstead")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "Inkstead"))
        }
    }
}

/// "Inkstead is locked", with the button that asks again. Every touch,
/// pen strokes too, stops here.
struct AppLockScreen: View {
    let controller: AppLockController

    @Environment(\.inkColors) private var colors

    /// "Unlock with Face ID" and its symbol; plain "Unlock" without biometry.
    private var unlockTitle: String {
        BiometricKey.kind == nil ? EL.tr("Unlock") : EL.tr("Unlock with \(BiometricKey.name)")
    }

    private var unlockSymbol: String {
        switch BiometricKey.kind {
        case .faceID: "faceid"
        case .touchID: "touchid"
        case .opticID: "opticid"
        default: "lock.open"
        }
    }

    var body: some View {
        ZStack {
            colors.surface.ignoresSafeArea()
            VStack(spacing: Tokens.Spacing.s4) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(colors.accent)
                    .frame(width: 72, height: 72)
                    .background(Circle().fill(colors.accentContainer))
                    .accessibilityHidden(true)
                Text(verbatim: EL.tr("Inkstead is locked"))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: EL.tr("Your notes stay hidden until you unlock."))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                InkButton(variant: .primary) {
                    Task { await controller.unlock() }
                } label: {
                    Label(unlockTitle, systemImage: unlockSymbol)
                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                }
                .tint(colors.accent)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("applock.unlock")
                // Flow 8: a blank note over the lock, when quick capture is allowed.
                if controller.capturesWhileLocked {
                    InkButton(variant: .secondary) {
                        KnowledgeActions.shared.request = .capture(kind: "note", via: "app")
                    } label: {
                        Label(EL.tr("Quick note"), systemImage: "square.and.pencil")
                            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                    }
                    .accessibilityIdentifier("applock.quickNote")
                }
            }
            .padding(Tokens.Spacing.s8)
            .frame(maxWidth: 400)
        }
        .contentShape(Rectangle())
        // A container, so the button keeps its own identifier.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("applock.screen")
        // Ask once when it shows; the button asks again.
        .task { await controller.unlock() }
    }
}

/// A quick note opened from a widget or shortcut while locked: only its
/// editor, no tabs and no library. Closing it goes back to the lock screen.
private struct AppLockCaptureView: View {
    let entry: LibraryEntry
    let onClose: () -> Void

    var body: some View {
        MarkdownEditorScreen(path: entry.path, line: nil, origin: EL.tr("Inkstead is locked"), onClose: onClose)
    }
}

/// Settings › App lock.
struct AppLockSettingsView: View {
    @State private var controller = AppLockController.shared
    @Environment(\.inkColors) private var colors

    private var unlockName: String {
        BiometricKey.kind == nil ? EL.tr("your passcode") : EL.tr("\(BiometricKey.name) or your passcode")
    }

    var body: some View {
        List {
            Section {
                InkToggle(EL.tr("Lock Inkstead"), isOn: Binding(
                    get: { controller.value.on },
                    set: { on in Task { await controller.setOn(on) } }
                ))
                .disabled(!SystemAuth.isAvailable && !controller.value.on)
                .accessibilityIdentifier("applock.toggle")
            } footer: {
                if SystemAuth.isAvailable {
                    Text(verbatim: EL.tr("Inkstead asks for \(unlockName) when it opens. Your files stay as they are; to keep a notebook unreadable, lock the notebook."))
                } else {
                    Text(verbatim: EL.tr("Set a passcode for this iPad in Settings to use the app lock."))
                }
            }
            if controller.value.on {
                Section {
                    InkPicker(EL.tr("Lock after"), selection: Binding(
                        get: { AppLockAfter(rawValue: controller.value.afterMinutes) ?? .immediately },
                        set: { after in Task { await controller.setAfter(after) } }
                    )) {
                        ForEach(AppLockAfter.allCases) { Text(verbatim: $0.title).tag($0) }
                    }
                    .accessibilityIdentifier("applock.after")
                } footer: {
                    Text(verbatim: EL.tr("How long Inkstead may be away from the screen before it locks."))
                }
                Section {
                    InkToggle(EL.tr("Quick capture while locked"), isOn: Binding(
                        get: { controller.value.quickCapture },
                        set: { on in Task { await controller.setQuickCapture(on) } }
                    ))
                    .accessibilityIdentifier("applock.quickCapture")
                } footer: {
                    Text(verbatim: EL.tr("A widget or shortcut opens a blank note without unlocking. Nothing else shows until you unlock."))
                }
            }
        }
        .navigationTitle(Text(verbatim: EL.tr("App lock")))
        .navigationBarTitleDisplayMode(.inline)
    }
}
