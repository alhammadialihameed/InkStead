// SPDX-License-Identifier: GPL-3.0-or-later

import os
import SwiftUI

/// What the system shows outside the app, such as Now Playing, gives no names while the app lock is on (UI-26), also
/// while the app is unlocked: the device's lock screen shows it too. Can be read from any thread.
enum AppLockNames {
    /// Posted on the main thread when `hidden` changed.
    static let changed = Notification.Name("org.inkstead.applock.names")

    /// Hidden until the app lock's setting has been read.
    private static let state = OSAllocatedUnfairLock(initialState: true)

    static var hidden: Bool { state.withLock { $0 } }

    @MainActor
    static func update(hidden: Bool) {
        let changed = state.withLock { old in
            defer { old = hidden }
            return old != hidden
        }
        guard changed else { return }
        // On a later turn: the app lock may still be being made, and whoever hears this may ask for it.
        DispatchQueue.main.async { NotificationCenter.default.post(name: Self.changed, object: nil) }
    }
}

/// When a sheet that opens by itself, such as a share sheet after an export, may open.
enum LockedSheet {
    /// It waits while its window is locked, unless it was open already: that one stays behind the lock.
    static func waits(locked: Bool, isOpen: Bool) -> Bool { locked && !isOpen }
}

/// Exports that wait for the unlock. Only that one waits is kept, never its name or files, so the next launch can say
/// that it wasn't shared.
@MainActor
enum WaitingExports {
    static let key = "export.waiting"

    static var lostText: String { EL.tr("An export wasn't shared. Export it again.") }

    static func mark(_ id: String, waits: Bool, in defaults: UserDefaults = .standard) {
        _ = leftOver
        var ids = Set(defaults.stringArray(forKey: key) ?? [])
        if waits { ids.insert(id) } else { ids.remove(id) }
        if ids.isEmpty { defaults.removeObject(forKey: key) } else { defaults.set(ids.sorted(), forKey: key) }
    }

    /// Whether one waited when the app last quit; read, and cleared, before this run keeps its own.
    private static var leftOver: Bool = wasLeftOver(in: .standard)

    static func wasLeftOver(in defaults: UserDefaults) -> Bool {
        defer { defaults.removeObject(forKey: key) }
        return !(defaults.stringArray(forKey: key) ?? []).isEmpty
    }

    /// True once, when an export was lost because the app quit.
    static func takeLeftOver() -> Bool {
        defer { leftOver = false }
        return leftOver
    }
}

/// A share sheet that UIKit code opens itself.
@MainActor
enum UnlockedShare {
    /// Calls `open` now, or after the unlock when the lock of `window` came on since the tap. `open` is false when its
    /// screen has gone: then `lost` says so.
    static func run(
        in window: String, lock: AppLockController = .shared, defaults: UserDefaults = .standard,
        lost: @escaping @MainActor () -> Void = { ToastCenter.post(WaitingExports.lostText) },
        open: @escaping @MainActor () -> Bool
    ) {
        guard lock.isLocked(in: window) else {
            _ = open()
            return
        }
        let id = UUID().uuidString
        WaitingExports.mark(id, waits: true, in: defaults)
        Task {
            await lock.unlocked(in: window)
            WaitingExports.mark(id, waits: false, in: defaults)
            if !open() { lost() }
        }
    }
}

/// Marks that this view's export waits for the unlock.
struct WaitingExportMark: ViewModifier {
    let waits: Bool
    @State private var id = UUID().uuidString

    func body(content: Content) -> some View {
        content.onChange(of: waits, initial: true) { old, waits in
            if waits || old { WaitingExports.mark(id, waits: waits) }
        }
    }
}

private struct UnlockedItemSheet<Item: Identifiable, Sheet: View>: ViewModifier {
    @Binding var item: Item?
    @ViewBuilder let sheet: (Item) -> Sheet

    @Environment(\.inksteadWindow) private var window
    @State private var isOpen = false

    private var waits: Bool {
        LockedSheet.waits(locked: AppLockController.shared.isLocked(in: window.id), isOpen: isOpen)
    }

    func body(content: Content) -> some View {
        content.sheet(item: Binding(
            get: { waits ? nil : item },
            // Only a sheet that was open can be closed: one that still waits is kept.
            set: { if $0 != nil || !waits { item = $0 } }
        )) { shown in
            sheet(shown)
                .onAppear { isOpen = true }
                .onDisappear { isOpen = false }
        }
        .modifier(WaitingExportMark(waits: waits && item != nil))
    }
}

private struct UnlockedSheet<Sheet: View>: ViewModifier {
    @Binding var isPresented: Bool
    @ViewBuilder let sheet: () -> Sheet

    @Environment(\.inksteadWindow) private var window
    @State private var isOpen = false

    private var waits: Bool {
        LockedSheet.waits(locked: AppLockController.shared.isLocked(in: window.id), isOpen: isOpen)
    }

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(
            get: { isPresented && !waits },
            set: { if $0 || !waits { isPresented = $0 } }
        )) {
            sheet()
                .onAppear { isOpen = true }
                .onDisappear { isOpen = false }
        }
        .modifier(WaitingExportMark(waits: waits && isPresented))
    }
}

extension View {
    /// As `sheet(item:)`, for a sheet with the system's share screen: while this window is locked it waits for the
    /// unlock, and then opens by itself.
    func unlockedSheet<Item: Identifiable, Sheet: View>(
        item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> Sheet
    ) -> some View {
        modifier(UnlockedItemSheet(item: item, sheet: content))
    }

    /// As `sheet(isPresented:)`; see `unlockedSheet(item:)`.
    func unlockedSheet<Sheet: View>(
        isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Sheet
    ) -> some View {
        modifier(UnlockedSheet(isPresented: isPresented, sheet: content))
    }
}
