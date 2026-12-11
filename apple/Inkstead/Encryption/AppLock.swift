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
    var isShielded: Bool {
        (!scenePhases.isEmpty || leftAt != nil) && !scenePhases.values.contains(.foregroundActive) && needsShield
    }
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
    private var scenePhases: [String: UIScene.ActivationState] = [:]
    @ObservationIgnored private var leftAt: Date?
    @ObservationIgnored private var isChecking = false
    @ObservationIgnored private var needsAutomaticUnlock: Bool
    @ObservationIgnored private var windows: [String: AppLockWindow] = [:]
    @ObservationIgnored private var observesWindowsAndScenes = false
    @ObservationIgnored private let externalCovers = NSHashTable<UIWindow>.weakObjects()
    @ObservationIgnored let requestAnswers = AppLockRequestAnswers()
    @ObservationIgnored weak var store: LibraryStore?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = AppLockRules.parse(ProtectedSettings.string(AppLockRules.key, in: defaults))
        value = stored
        let locked = AppLockRules.locksOnReturn(stored, leftAt: nil)
        isLocked = locked
        needsAutomaticUnlock = locked
        requestAnswers.setAllowed(!locked)
    }

    var covers: Bool { isLocked || isShielded }

    var allowsSensitiveUI: Bool { !covers && !isLockedNow }

    /// Keep a pending sheet's value while the cover is up. Read the lock in the body
    /// that constructs the binding so SwiftUI reevaluates that presentation on unlock.
    func protectedPresentation<Value>(_ pending: Binding<Value>, blocked: Value) -> Binding<Value> {
        let canPresent = allowsSensitiveUI
        return Binding(
            get: { canPresent && self.allowsSensitiveUI ? pending.wrappedValue : blocked },
            set: { if canPresent && self.allowsSensitiveUI { pending.wrappedValue = $0 } }
        )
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
        // Without quick notes over the lock, an open one closes, or Unlock would wait for a note that doesn't show.
        if !capturesWhileLocked { endCapture() }
        updateWindows()
        // The Today widget follows the lock, and so do the reminders waiting to ring (their text
        // and buttons).
        store?.changed()
        let reminders = ReminderScheduler.shared
        Task { await reminders.reschedule(library: reminders.libraryProvider(), replacing: true) }
    }

    // MARK: Coming and going

    private var needsShield: Bool {
        sensitiveScreens > 0 || AppLockRules.hidesInAppSwitcher(value, lockedNotebookOpen: lockedNotebookOpen)
    }

    private var hasForegroundScene: Bool {
        // A system sheet can make every scene inactive while the app stays on screen.
        scenePhases.values.contains { $0 == .foregroundActive || $0 == .foregroundInactive }
    }

    func setScenePhase(_ phase: UIScene.ActivationState?, for id: String, now: Date = Date()) {
        let wasInForeground = hasForegroundScene
        scenePhases[id] = phase
        if wasInForeground && !hasForegroundScene {
            leftAt = now
        } else if hasForegroundScene, let departure = leftAt {
            // Check before lifting any scene's snapshot shield.
            if AppLockRules.locksOnReturn(value, leftAt: departure, now: now) {
                isLocked = true
                endCapture()
                needsAutomaticUnlock = true
            }
            leftAt = nil
        }
        updateWindows()
        askAutomaticallyIfNeeded()
    }

    private func askAutomaticallyIfNeeded() {
        guard needsAutomaticUnlock, windows.keys.contains(where: isActive),
              !TestSwitches.has("-applock.skipAutomaticPrompt") else { return }
        needsAutomaticUnlock = false
        Task {
            guard windows.keys.contains(where: isActive) else {
                needsAutomaticUnlock = isLocked
                return
            }
            await unlock()
        }
    }

    /// Asks for the face, finger or passcode, and opens the app on success.
    func unlock() async {
        guard isLocked, !isChecking, capture == nil else { return }
        isChecking = true
        let ok = await SystemAuth.check(reason: EL.tr("Unlock Inkstead"))
        isChecking = false
        guard ok, capture == nil else { return }
        needsAutomaticUnlock = false
        isLocked = false
        endCapture()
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
        needsAutomaticUnlock = true
        askAutomaticallyIfNeeded()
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
    /// Shortcuts): `isLocked` only turns on when the app comes back.
    var isLockedNow: Bool { AppLockRules.lockedNow(value, isLocked: isLocked, leftAt: leftAt) }

    // MARK: The window

    func coversScene(_ id: String) -> Bool {
        isLocked || (needsShield && scenePhases[id] != .foregroundActive)
    }

    fileprivate func isActive(_ id: String) -> Bool {
        scenePhases[id] == .foregroundActive
    }

    /// Keep the lock screen in place during authentication, but shield any quick note in an inactive scene.
    func showsShield(in id: String) -> Bool {
        !isLocked || (!isActive(id) && capture != nil)
    }

    /// Install before the scene's root builds the library and restores its editors.
    func install(in scene: UIWindowScene) {
        let id = scene.session.persistentIdentifier
        guard windows[id] == nil else { return }
        observeWindowsAndScenes()
        let host = UIHostingController(rootView: AppLockCover(controller: self, sceneID: id))
        windows[id] = AppLockWindow(window: UIWindow(windowScene: scene), host: host)
        setScenePhase(scene.activationState, for: id)
    }

    private func observeWindowsAndScenes() {
        guard !observesWindowsAndScenes else { return }
        observesWindowsAndScenes = true
        let center = NotificationCenter.default
        for (name, phase) in [
            (UIScene.willEnterForegroundNotification, UIScene.ActivationState.foregroundInactive),
            (UIScene.didActivateNotification, .foregroundActive),
            (UIScene.willDeactivateNotification, .foregroundInactive),
            (UIScene.didEnterBackgroundNotification, .background),
            (UIScene.didDisconnectNotification, nil)
        ] as [(Notification.Name, UIScene.ActivationState?)] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                guard let scene = notification.object as? UIWindowScene else { return }
                MainActor.assumeIsolated {
                    guard let self, scene.session.role == .windowApplication else { return }
                    let id = scene.session.persistentIdentifier
                    if phase == nil {
                        let disconnected = self.windows.removeValue(forKey: id)
                        disconnected?.remove()
                    }
                    self.setScenePhase(phase, for: id)
                }
            }
        }
        for name in [UIWindow.didBecomeVisibleNotification, UIWindow.didBecomeKeyNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                guard let window = notification.object as? UIWindow else { return }
                MainActor.assumeIsolated {
                    guard let self, self.isLocked, let scene = window.windowScene else { return }
                    let id = scene.session.persistentIdentifier
                    self.windows[id]?.isolate(window, active: self.isActive(id))
                }
            }
        }
    }

    /// The external scene owns this cover. It has no controls and never takes key status.
    func installExternalCover(_ window: UIWindow) {
        window.windowLevel = .alert + 2
        let black = UIViewController()
        black.view.backgroundColor = .black
        window.rootViewController = black
        externalCovers.add(window)
        window.isHidden = allowsSensitiveUI
    }

    private func updateWindows() {
        let canPresent = allowsSensitiveUI
        requestAnswers.setAllowed(canPresent)
        for cover in externalCovers.allObjects {
            cover.isHidden = canPresent
        }
        for (id, cover) in windows {
            cover.update(covered: coversScene(id), locked: isLocked, active: isActive(id))
        }
    }
}

/// Join answers can wait for the network, so the worker checks the latest
/// lock state at the call site without holding the mutex during the send.
final class AppLockRequestAnswers: @unchecked Sendable {
    private let mutex = NSLock()
    private var allowed = false

    fileprivate func setAllowed(_ allowed: Bool) {
        mutex.withLock { self.allowed = allowed }
    }

    func sendIfAllowed(_ send: () throws -> Void) rethrows -> Bool {
        guard mutex.withLock({ allowed }) else { return false }
        try send()
        return true
    }
}

/// What the lock window shows: the lock screen, a quick note written while
/// locked, or a blank cover for the app switcher.
private struct AppLockCover: View {
    let controller: AppLockController
    let sceneID: String

    var body: some View {
        Group {
            if controller.showsShield(in: sceneID) {
                AppLockShield()
            } else if controller.capturesWhileLocked, let capture = controller.capture {
                // Only this note's text, with no library and no store.
                LockedNoteView(model: capture) { controller.closeCapture() }
                    .id(ObjectIdentifier(capture))
            } else {
                AppLockScreen(controller: controller, active: controller.isActive(sceneID))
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
    /// Lumen (LumenFlags.settings): the Lumen Arch tile instead of the mark. Only the picture changes; the cover is
    /// as opaque and shows as little.
    private var lumen: Bool { LumenFlags.shared.settings }

    var body: some View {
        ZStack {
            AppLockTokens.screen(colors).ignoresSafeArea()
            VStack(spacing: Tokens.Spacing.s3) {
                if lumen {
                    LumenBrandTile(side: mark, radius: mark * 21 / 76)
                } else {
                    BrandMark()
                        .frame(height: mark)
                }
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
    let active: Bool

    @Environment(\.inkColors) private var colors
    @AccessibilityFocusState(for: .voiceOver) private var headingFocused: Bool
    /// The Lumen Arch tile, growing with the text.
    @ScaledMetric(relativeTo: .title) private var tile: CGFloat = 76
    /// Lumen (LumenFlags.settings): a token-only reskin. The Lumen Arch tile instead of the lock, Quick note as the
    /// quiet other way (design/elements/app-lock.json). The cover, what it hides, the unlock and its timing are the
    /// same.
    private var lumen: Bool { LumenFlags.shared.settings }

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
            AppLockTokens.screen(colors).ignoresSafeArea()
            VStack(spacing: Tokens.Spacing.s4) {
                if lumen {
                    LumenBrandTile(side: tile, radius: tile * 21 / 76)
                        .padding(.bottom, Tokens.Spacing.s2)
                } else {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(colors.accent)
                        .frame(width: 72, height: 72)
                        .background(Circle().fill(colors.accentContainer))
                        .accessibilityHidden(true)
                }
                Text(verbatim: EL.tr("Inkstead is locked"))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($headingFocused)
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
                    InkButton(variant: lumen ? .quiet : .secondary) {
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
        .task(id: active) {
            if active { headingFocused = true }
        }
    }
}

/// Settings › App lock.
struct AppLockSettingsView: View {
    @State private var controller = AppLockController.shared
    @Environment(\.inkColors) private var colors
    /// Lumen: Lock after as the board's segments. The same calls on the same controller.
    @Environment(\.lumenSettings) private var lumen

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
                    Group {
                        if lumen {
                            LumenLockAfterRow(controller: controller)
                        } else {
                            InkPicker(EL.tr("Lock after"), selection: Binding(
                                get: { AppLockAfter(rawValue: controller.value.afterMinutes) ?? .immediately },
                                set: { after in Task { await controller.setAfter(after) } }
                            )) {
                                ForEach(AppLockAfter.allCases) { Text(verbatim: $0.title).tag($0) }
                            }
                        }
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
