// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The windows whose library may have loaded, by window id: where a request that waited can run and its message shows.
@MainActor
enum LoadedWindows {
    private final class Weak {
        weak var store: LibraryStore?
        init(_ store: LibraryStore) { self.store = store }
    }

    private static var stores: [String: Weak] = [:]

    static func add(_ store: LibraryStore, window: String) {
        stores[window] = Weak(store)
    }

    static func remove(_ window: String) {
        stores[window] = nil
    }

    /// Whether a window can run a request now.
    static var hasLoaded: Bool { stores.values.contains { $0.store?.isLoaded == true } }

    /// Shows `message` in the window in front, else in any loaded one; false when there is none.
    static func show(_ message: String) -> Bool {
        let loaded = stores.filter { $0.value.store?.isLoaded == true }
        guard let store = (loaded.first { InksteadWindows.isInFront($0.key) } ?? loaded.first)?.value.store else { return false }
        store.show(message)
        return true
    }
}
