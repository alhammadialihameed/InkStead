// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

#if canImport(InksteadCore)
import InksteadCore
#endif

/// The entry point to the Rust core.
///
/// The core comes in as the UniFFI-generated module `InksteadCore`. Until that
/// framework is linked (see apple/README.md), the app falls back to the
/// in-memory stub in StubCore.swift, so it builds and runs without the core.
/// CoreAdapter.swift is the only other file that touches the generated types.
enum CoreBridge {
    static let stubVersion = "not linked"

    static var isLinked: Bool {
        #if canImport(InksteadCore)
        return true
        #else
        return false
        #endif
    }

    /// The core's version string, shown in Settings › About.
    static func version() -> String {
        #if canImport(InksteadCore)
        return InksteadCore.coreVersion()
        #else
        return stubVersion
        #endif
    }

    /// Opens the library folder at `path` with the core, or the shared
    /// in-memory stub library when the core is not linked.
    static func openLibrary(path: String) throws -> LibraryBackend {
        #if canImport(InksteadCore)
        return try CoreLibraryBackend(path: path)
        #else
        return StubLibraryBackend.shared
        #endif
    }

    /// The notebooks in the library folder at `path`. Empty when the library
    /// can't be opened.
    static func listNotebooks(libraryPath: String) -> [NotebookItem] {
        guard let library = try? openLibrary(path: libraryPath) else { return [] }
        return (try? library.listNotebooks()) ?? []
    }
}
