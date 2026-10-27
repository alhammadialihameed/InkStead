// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// What a handwriting block editor gets (MD-18), besides the library of the
/// note's editor.
struct InkBlockRequest: Hashable {
    var notePath: String
    var svgPath: String
    var inkjPath: String
    /// The width of the text column, in points.
    var width: CGFloat
}

/// The hook between the Markdown editor and the handwriting block editor.
/// The canvas side registers itself at app startup; until then a block shows
/// its SVG as a read-only image, and with no `create` the "Handwriting block"
/// button and starting a block with the pen stay hidden.
@MainActor
enum InkBlockHost {
    /// Makes the editor for one block: a full-width canvas where the pen draws
    /// and a finger scrolls the note.
    static var makeEditor: ((InkBlockRequest, LibraryBackend) -> AnyView)?

    /// Creates a block for the note at this path in this library and returns
    /// the embed line to insert (a wikilink or a Markdown link, per the
    /// vault's settings).
    static var create: ((String, LibraryBackend) throws -> String)?

    static var canCreate: Bool { create != nil }
}
