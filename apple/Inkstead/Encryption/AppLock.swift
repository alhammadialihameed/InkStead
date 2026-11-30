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
    private(set) var isLocked: Bool {
        didSet { if isLocked, !oldValue { timesLocked += 1 } }
    }
    /// How often the lock came on: what was dragged before one can't be read after it (DragPass).
    @ObservationIgnored private(set) var timesLocked = 0
    /// The windows with the blank cover for the app switcher, while they aren't active. Each has its own: one that
    /// leaves must not cover another that stays in use and gets no event.
    private var shielded: Set<String> = []
    var isShielded: Bool { !shielded.isEmpty }
    /// A quick note written while locked; the lock screen shows only it.
    private(set) var capture: LockedNoteModel? {
        didSet { if capture != nil { SystemAuth.cancel() } }
    }
    /// Closed quick notes that couldn't be saved yet. Nothing shows them; they are saved again later.
    @ObservationIgnored private var unsavedNotes: [LockedNoteModel] = []
    /// A closed quick note went to a new note: said after the unlock.
    @ObservationIgnored private var noteMoved = false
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
    @ObservationIgnored private var isChecking = false
    /// Each scene's lock window.
    @ObservationIgnored private var covers: [ObjectIdentifier: AppLockSceneCover] = [:]
    /// The cover over each external display.
    @ObservationIgnored private var displayCovers: [ObjectIdentifier: UIWindow] = [:]
    /// The scene that shows each window now. Another scene's events for that window are late, and don't count.
    @ObservationIgnored private var showing: [String: ObjectIdentifier] = [:]
    /// What tells when each covered scene comes and goes.
    @ObservationIgnored private var sceneObservers: [ObjectIdentifier: [NSObjectProtocol]] = [:]
    /// When each window (InksteadWindow's id) that isn't in use went to the background. Only that window's return, after
    /// its own check, clears it; also when its scene went away and another shows it later.
    private var away: [String: Date] = [:]
    /// The windows in use: active, or only interrupted (Control Center, a system prompt).
    private var inUse: Set<String> = []
    /// The windows whose scene went away and that no scene shows again yet.
    private var gone: Set<String> = []
    /// When the last window in use went away, for what belongs to no window; nil while one is in use.
    private var appLeftAt: Date?
    /// What waits for a window's unlock (`unlocked(in:)`).
    @ObservationIgnored private var waiters: [(window: String, resume: CheckedContinuation<Void, Never>)] = []
    @ObservationIgnored weak var store: LibraryStore?

    @ObservationIgnored private let center: NotificationCenter
    // The tests pass their own.
    @ObservationIgnored var now: () -> Date = { Date() }
    @ObservationIgnored var sceneState: (UIWindowScene) -> UIScene.ActivationState = { $0.activationState }

    /// `center` is where the scenes' events come from; the tests pass their own.
    init(defaults: UserDefaults = .standard, center: NotificationCenter = .default) {
        self.defaults = defaults
        self.center = center
        let stored = AppLockRules.parse(defaults.string(forKey: AppLockRules.key))
        value = stored
        isLocked = AppLockRules.locksOnReturn(stored, leftAt: nil)
        updateNames()
    }

    /// The lock screen is up in every window, or the blank cover in any.
    var isCovering: Bool { isLocked || isShielded }

    /// Whether `window` is locked: the lock screen is up, or the window is coming back and its lock screen comes up as
    /// it does. Another window's time doesn't count: this one may be in use. A window that has gone can't come back to
    /// be unlocked, so for what was asked there the whole app counts.
    func isLocked(in window: String) -> Bool {
        isLocked || (gone.contains(window) ? isDue(appLeftAt) : isDue(away[window]))
    }

    /// Whether a window, or the app, that left at `time` must lock; nil is in use.
    private func isDue(_ time: Date?) -> Bool {
        guard let time else { return false }
        return AppLockRules.locksOnReturn(value, leftAt: time, now: now())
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
        isLocked || (value.on && away[window] != nil)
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
        // Without quick notes over the lock, an open one closes, or Unlock would wait for a note that doesn't show.
        if !capturesWhileLocked { endCapture() }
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

    /// The window went to the background: remember when, and keep the cover
    /// up for the snapshot.
    func didEnterBackground(_ window: String = "") {
        leave(window)
        shieldIfNeeded(window)
        updateWindows()
    }

    private func leave(_ window: String) {
        inUse.remove(window)
        // The first time counts: a second event is no return. A window that is new while the app was away already
        // was away as long as the app.
        if away[window] == nil { away[window] = appLeftAt ?? now() }
        if inUse.isEmpty, appLeftAt == nil { appLeftAt = now() }
    }

    /// The scene is no longer active (the app switcher, a system sheet).
    func willResignActive(_ window: String = "") {
        shieldIfNeeded(window)
    }

    /// The window is in use. Its own time is checked before it is cleared, and when no window was in use, the app's is
    /// too (a new window after the last one has gone). When one is due, every window locks.
    func didBecomeActive(_ window: String = "") {
        // Coming back from the system's own prompt is no return: asking
        // again there would loop after a cancel.
        var locksNow = false
        if isDue(away[window]) || (inUse.isEmpty && isDue(appLeftAt)) {
            isLocked = true
            endCapture()
            locksNow = true
        }
        away[window] = nil
        inUse.insert(window)
        appLeftAt = nil
        shielded.remove(window)
        updateWindows()
        if locksNow { Task { await unlock() } }
    }

    private func shieldIfNeeded(_ window: String) {
        guard sensitiveScreens > 0 || AppLockRules.hidesInAppSwitcher(value, lockedNotebookOpen: lockedNotebookOpen) else { return }
        shielded.insert(window)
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
        endCapture()
        // The person was checked just now, for the whole app: the windows still away start their time again.
        let unlockedAt = now()
        away = away.mapValues { _ in unlockedAt }
        if appLeftAt != nil { appLeftAt = unlockedAt }
        updateWindows()
        sayAboutNotes()
        // What waited for the unlock, in turn (kept on disk while it waited).
        WaitingRequests.shared.handOn()
    }

    // MARK: A quick note while locked

    /// Shows `entry`, a note just made, over the lock screen. False when it may not show there: the lock or its
    /// setting changed, or it isn't a new typed note. A note that was open is saved and closed first.
    func showCapture(_ entry: LibraryEntry, files: LockedNoteFiles) -> Bool {
        endCapture()
        guard isLocked, capturesWhileLocked, let note = try? LockedNoteModel(entry: entry, files: files) else { return false }
        capture = note
        return true
    }

    /// Done: back to the lock screen. A note that can't be saved stays open and says so. Done again then goes back
    /// too, so Unlock stays in reach: the text is kept, and what's wrong is said after the unlock.
    func closeCapture() {
        guard let capture else { return }
        let failedBefore = capture.doneFailed
        guard capture.save() || failedBefore else {
            capture.doneFailed = true
            return
        }
        endCapture()
    }

    /// Closes the quick note, whatever happens next. One that can't be saved is kept, and saved again later.
    private func endCapture() {
        let closed = capture
        if closed != nil { capture = nil }
        let notes = unsavedNotes + (closed.map { [$0] } ?? [])
        guard !notes.isEmpty else { return }
        unsavedNotes = notes.filter { !$0.save() }
        if notes.contains(where: { $0.movedToNewNote && !$0.failed }) { noteMoved = true }
        store?.changed()
    }

    private func sayAboutNotes() {
        if !unsavedNotes.isEmpty {
            store?.show(EL.tr("A quick note isn't saved yet. Inkstead tries again after the next lock or unlock. Don't quit Inkstead."))
        } else if noteMoved {
            noteMoved = false
            store?.show(EL.tr("The note changed somewhere else, so your text is in a new note."))
        }
    }

    /// Whether a quick capture may show its note now.
    var capturesWhileLocked: Bool { AppLockRules.capturesWhileLocked(value) }

    /// Whether Inkstead counts as locked now, also while it is in the background (Siri,
    /// Shortcuts): `isLocked` only turns on when the app comes back. With a window in use it is as locked as that
    /// window, whatever other windows are away; without one, the time since the last one left counts. Also for what
    /// belongs to no window.
    var isLockedNow: Bool { isLocked || isDue(appLeftAt) }

    // MARK: The window

    /// Covers `scene`, which shows `window`. Called before the window shows anything of the library.
    func install(in scene: UIWindowScene, window: String) {
        let key = ObjectIdentifier(scene)
        // A cover whose scene is gone doesn't count: the system can give a new scene the same identity.
        if covers[key]?.window.windowScene !== scene {
            covers[key] = AppLockSceneCover(scene: scene, windowID: window,
                                            content: UIHostingController(rootView: AppLockCover(controller: self)))
            gone.remove(window)
            showing[window] = key
            follow(scene, window: window)
            // Events before now were missed: the scene's own state says where it is.
            switch sceneState(scene) {
            case .foregroundActive: didBecomeActive(window)
            case .background: didEnterBackground(window)
            default:
                // On its way to the front. After the app was away, also with no window left, it's held until then.
                if away[window] == nil, let appLeftAt { away[window] = appLeftAt }
            }
            #if DEBUG
            if self === Self.shared { Self.listenForTestLock() }
            #endif
        }
        updateWindows()
    }

    /// The scene's events, from UIKit itself: SwiftUI's scene phase can change before the view knows its window.
    private func follow(_ scene: UIWindowScene, window: String) {
        let key = ObjectIdentifier(scene)
        sceneObservers[key]?.forEach(center.removeObserver)
        func on(_ name: Notification.Name, _ run: @escaping @MainActor (AppLockController) -> Void) -> NSObjectProtocol {
            center.addObserver(forName: name, object: scene, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.showing[window] == key else { return }
                    run(self)
                }
            }
        }
        sceneObservers[key] = [
            on(UIScene.didActivateNotification) { $0.didBecomeActive(window) },
            on(UIScene.willDeactivateNotification) { $0.willResignActive(window) },
            on(UIScene.didEnterBackgroundNotification) { $0.didEnterBackground(window) },
            // A late one too: its cover goes.
            center.addObserver(forName: UIScene.didDisconnectNotification, object: scene, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.didDisconnect(key, window: window) }
            },
        ]
    }

    /// The scene went away. Its window's time stays for when a scene shows that window again, unless one does already:
    /// then this is the old scene, and it's late.
    private func didDisconnect(_ key: ObjectIdentifier, window: String) {
        sceneObservers.removeValue(forKey: key)?.forEach(center.removeObserver)
        covers[key] = nil
        if showing[window] == key {
            showing[window] = nil
            shielded.remove(window)
            leave(window)
            gone.insert(window)
        }
        updateWindows()
    }

    #if DEBUG
    /// Unit tests only: another scene shows `window` now.
    func windowMoved(_ window: String, to key: ObjectIdentifier) { showing[window] = key }

    /// UI tests only (`-applock.testLock YES`): the real lock comes on when the test posts this Darwin notification, so
    /// a test can have a real menu open then.
    static let testLockName = "org.inkstead.test.lock"
    private static var listens = false

    private static func listenForTestLock() {
        guard !listens, UserDefaults.standard.bool(forKey: "applock.testLock") else { return }
        listens = true
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil,
            { _, _, _, _, _ in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        AppLockController.shared.isLocked = true
                        AppLockController.shared.updateWindows()
                    }
                }
            },
            testLockName as CFString, nil, .deliverImmediately
        )
    }
    #endif

    /// The window that `scene` shows. Nil when that isn't known: then its lock isn't either.
    func windowID(of scene: UIWindowScene?) -> String? {
        guard let scene, let cover = covers[ObjectIdentifier(scene)], cover.window.windowScene === scene else { return nil }
        return cover.windowID
    }

    /// The cover of the scene that shows `window` now.
    func cover(showing window: String) -> AppLockSceneCover? {
        guard let cover = showing[window].flatMap({ covers[$0] }), cover.window.windowScene != nil else { return nil }
        return cover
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
    /// window of the app is in use or there is none, until one is active and the lock has decided.
    private var coversDisplays: Bool { isLocked || (value.on && inUse.isEmpty) }

    private func updateWindows() {
        covers = covers.filter { $0.value.window.windowScene != nil }
        displayCovers = displayCovers.filter { $0.value.windowScene != nil }
        let covered = coversDisplays
        for window in displayCovers.values { window.isHidden = !covered }
        for cover in covers.values {
            let out = holds(cover.windowID)
            cover.update(shows: isLocked || shielded.contains(cover.windowID) || out, holds: out, locked: isLocked)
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
            if controller.isLocked, controller.capturesWhileLocked, let capture = controller.capture {
                // Only this note's text, with no library and no store.
                LockedNoteView(model: capture) { controller.closeCapture() }
                    .id(ObjectIdentifier(capture))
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
