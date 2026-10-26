// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

#if canImport(InksteadCore)
import InksteadCore
#endif

/// A notebook as the app sees it, independent of the generated FFI types.
struct NotebookItem: Identifiable, Hashable {
    let id: String
    let title: String
    let kind: String
    let modified: Date
}

/// The only place the app talks to the Rust core.
///
/// The core comes in as the UniFFI-generated module `InksteadCore`. Until that
/// framework is linked (see apple/README.md), every call falls back to a stub,
/// so the app builds and runs without the core.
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
        return coreVersion()
        #else
        return stubVersion
        #endif
    }

    /// The notebooks in the library folder at `libraryPath`. Empty when the
    /// core is not linked or the library can't be opened.
    static func listNotebooks(libraryPath: String) -> [NotebookItem] {
        #if canImport(InksteadCore)
        // `try?` covers both a throwing and a non-throwing binding.
        guard let library: InkLibrary = try? openLibrary(path: libraryPath) else { return [] }
        let summaries = (try? library.listNotebooks()) ?? []
        return summaries.map { summary in
            NotebookItem(
                id: String(describing: summary.id),
                title: summary.title,
                kind: String(describing: summary.kind),
                modified: Date(timeIntervalSince1970: Double(summary.modifiedMs) / 1000)
            )
        }
        #else
        return []
        #endif
    }
}
