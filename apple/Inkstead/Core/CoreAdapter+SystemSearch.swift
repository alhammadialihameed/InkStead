// SPDX-License-Identifier: GPL-3.0-or-later

// Titles in system search (ORG-08) through the UniFFI module `InksteadCore`.
// Compiled only when the core is linked.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension SystemSearchEntry {
    init(_ item: SystemSearchItem) {
        self.init(id: item.id, path: item.path, title: item.title, notebook: item.notebook, modifiedMs: item.modifiedMs)
    }
}

extension CoreLibraryBackend: SystemSearchBackend {
    var systemSearchLibraryID: String { library.id() }

    func systemSearchItems() throws -> [SystemSearchEntry] {
        try library.systemSearchItems().map(SystemSearchEntry.init)
    }

    func systemSearchItem(_ path: String) -> SystemSearchEntry? {
        library.systemSearchItem(path: path).map(SystemSearchEntry.init)
    }

    var systemSearchOn: Bool { library.systemSearchOn() }

    func setSystemSearchOn(_ on: Bool) throws {
        try library.setSystemSearchOn(on: on)
    }

    func systemSearchPath(_ id: String) -> String? {
        InksteadCore.systemSearchPath(id: id, libraryId: library.id())
    }
}
#endif
