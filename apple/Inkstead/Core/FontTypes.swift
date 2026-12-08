// SPDX-License-Identifier: GPL-3.0-or-later

import CoreText
import UIKit

// More fonts (UI-27): the core's signed catalog of open fonts and the fonts the library keeps. Text boxes,
// sticky notes and Markdown notes name a kept font by its family id in their `font` style; CatalogFonts
// registers the kept files for this app run, so such text shows in its own font.

/// A family in the catalog, as "More fonts" lists it.
struct InkCatalogFont: Identifiable, Equatable, Hashable {
    let id: String
    var name: String
    /// `serif`, `sans`, `handwriting`, `display`, `mono`, `arabic` or `cjk`.
    var group: String
    var license: String
    var scripts: [String]
    var size: Int64
    /// Kept in this library: it can be picked offline.
    var kept: Bool
}

/// A family the library keeps ("Fonts in this library").
struct InkKeptFont: Identifiable, Equatable, Hashable {
    let id: String
    var name: String
    var size: Int64
    /// Style (`regular`, `bold`, `italic`, `bold-italic`) and file path.
    var files: [InkKeptFontFile]
    /// A note in the library uses it.
    var used: Bool
    /// How many notes use it ("Used in 3 notes"); a notebook counts once.
    var notes: Int = 0
}

struct InkKeptFontFile: Equatable, Hashable {
    var style: String
    var path: String
}

protocol FontsBackend: AnyObject {
    /// Fetches the signed font list (blocking); returns its version.
    func refreshFontManifest(baseURL: String?) throws -> UInt64
    func fontCatalog(query: String, group: String) -> [InkCatalogFont]
    /// Downloads a family once and keeps it in the library (blocking).
    func downloadFont(id: String) throws -> InkKeptFont
    func keptFonts() -> [InkKeptFont]
    func removeUnusedFonts() throws -> Int
    /// Removes one kept family; refused for a family a note uses.
    func removeFont(id: String) throws
    /// "Download over mobile data", synced per library; off by default.
    var fontsOverMobileData: Bool { get }
    func setFontsOverMobileData(_ on: Bool) throws
}

extension LibraryBackend {
    /// More fonts (UI-27); nil with the stub core.
    var fonts: FontsBackend? { self as? FontsBackend }
}

/// The library's kept fonts, registered for this app run (UI-27). A text style's `font` names a family by
/// its catalog id; this maps the id to the font the files carry.
enum CatalogFonts {
    /// Family id → PostScript names by style.
    private static var registered: [String: [String: String]] = [:]
    private static let lock = NSLock()

    /// Registers every kept family once; returns the ids it registered now.
    @discardableResult
    static func register(_ kept: [InkKeptFont]) -> [String] {
        var added: [String] = []
        for family in kept {
            var names: [String: String] = [:]
            for file in family.files {
                let url = URL(fileURLWithPath: file.path) as CFURL
                guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url) as? [CTFontDescriptor],
                      let first = descriptors.first,
                      let name = CTFontDescriptorCopyAttribute(first, kCTFontNameAttribute) as? String else { continue }
                // Already registered (a second library, a reopen): the font is there all the same.
                CTFontManagerRegisterFontsForURL(url, .process, nil)
                names[file.style] = name
            }
            guard !names.isEmpty else { continue }
            lock.lock()
            if registered[family.id] == nil { added.append(family.id) }
            registered[family.id] = names
            lock.unlock()
        }
        return added
    }

    /// The PostScript name of a kept family's regular face, to draw its name in; nil before it is registered.
    static func postScriptName(id: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return registered[id].flatMap { $0["regular"] ?? $0.values.first }
    }

    static func isRegistered(_ id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return registered[id] != nil
    }

    /// The font of a kept family at `size`; nil for a name that isn't a kept family. Bold falls back to the
    /// regular file when the family has no bold one.
    static func font(id: String, size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont? {
        lock.lock()
        let names = registered[id]
        lock.unlock()
        guard let names else { return nil }
        let wanted = weight >= .semibold ? (names["bold"] ?? names["regular"]) : (names["regular"] ?? names.values.first)
        return wanted.flatMap { UIFont(name: $0, size: size) }
    }
}
