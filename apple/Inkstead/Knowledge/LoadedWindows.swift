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

    /// The window a request runs in: `preferred` when its library has loaded and it is in front, else the one in
    /// front whose library has loaded. Otherwise nil, so no window in the background owns it: the first to take it
    /// runs it.
    static func target(preferring preferred: String?) -> String? {
        let loaded = stores.filter { $0.value.store?.isLoaded == true }.keys
        if let preferred, loaded.contains(preferred), InksteadWindows.isInFront(preferred) { return preferred }
        return loaded.first { InksteadWindows.isInFront($0) }
    }

    /// Shows `message` in the window in front, else in any loaded one; false when there is none.
    static func show(_ message: String) -> Bool {
        let loaded = stores.filter { $0.value.store?.isLoaded == true }
        guard let store = (loaded.first { InksteadWindows.isInFront($0.key) } ?? loaded.first)?.value.store else { return false }
        store.show(message)
        return true
    }
}
