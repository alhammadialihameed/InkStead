// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the UI-27 font API of the UniFFI module `InksteadCore` to FontTypes.swift. Compiled only when the
// core is linked.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension InkCatalogFont {
    init(_ f: CatalogFont) {
        self.init(id: f.id, name: f.name, group: f.group, license: f.license, scripts: f.scripts,
                  size: Int64(f.size), kept: f.kept)
    }
}

extension InkKeptFont {
    init(_ f: KeptFont) {
        self.init(id: f.id, name: f.name, size: Int64(f.size),
                  files: f.files.map { InkKeptFontFile(style: $0.style, path: $0.path) }, used: f.used,
                  notes: Int(f.notes))
    }
}

extension CoreLibraryBackend: FontsBackend {
    func refreshFontManifest(baseURL: String?) throws -> UInt64 {
        try library.refreshFontManifest(baseUrl: baseURL)
    }

    func fontCatalog(query: String, group: String) -> [InkCatalogFont] {
        library.fontCatalog(query: query, group: group).map(InkCatalogFont.init)
    }

    func downloadFont(id: String) throws -> InkKeptFont {
        InkKeptFont(try library.downloadFont(id: id, baseUrl: nil))
    }

    func keptFonts() -> [InkKeptFont] {
        library.keptFonts().map(InkKeptFont.init)
    }

    func removeUnusedFonts() throws -> Int {
        Int(try library.removeUnusedFonts())
    }

    func removeFont(id: String) throws {
        try library.removeFont(id: id)
    }

    var fontsOverMobileData: Bool { library.fontsOverMobileData() }

    func setFontsOverMobileData(_ on: Bool) throws {
        try library.setFontsOverMobileData(on: on)
    }
}
#endif
