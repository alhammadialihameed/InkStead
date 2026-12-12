// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct LumenReadingPosition: Equatable {
    let page: Int?
    let total: Int?
    let fraction: Double?

    init?(index: UInt32?, total: UInt32?, fraction: Double?) {
        page = index.map { Int($0) + 1 }
        self.total = total.map(Int.init)
        self.fraction = fraction.flatMap { (0...1).contains($0) ? $0 : nil }
        if page == nil && self.fraction == nil { return nil }
    }

    static func read(_ backend: LibraryBackend, path: String) throws -> Self? {
        #if canImport(InksteadCore)
        if let core = backend as? CoreLibraryBackend {
            guard let saved = try core.library.readingPosition(path: path) else { return nil }
            return Self(index: saved.page, total: saved.total, fraction: saved.fraction)
        }
        #endif
        throw LumenReadError.unavailable
    }

    var label: String {
        let percent = fraction?.formatted(.percent.precision(.fractionLength(0)).locale(AppSettings.shared.locale))
        guard let page else { return percent ?? "" }
        let number = L10n.number(page)
        if let total { return LumenLibraryStrings.tr("Page \(number) of \(L10n.number(total))") }
        if let percent { return LumenLibraryStrings.tr("Page \(number) · \(percent)") }
        return LumenLibraryStrings.tr("Page \(number)")
    }
}

struct LumenReadingLabel: View {
    let entry: LibraryEntry
    @Environment(\.inkColors) private var colors

    var body: some View {
        if !entry.locked, !entry.titleHidden, !entry.encrypted, entry.kind == .notebook || DocumentKind(fileName: entry.path) != nil {
            LumenLibraryRead(load: { try LumenReadingPosition.read($0, path: entry.path) }, showsLoading: false) { position in
                if let position {
                    Text(verbatim: position.label)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("library.readingPosition")
                }
            }
            .id(entry.path)
        }
    }
}
