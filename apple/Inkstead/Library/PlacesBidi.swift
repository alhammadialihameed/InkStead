// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// Unicode isolates for the library, sync and tasks screens (UI-08 edge cases).
///
/// - `name`: a name put into a sentence ("Continue in Physics lab") gets
///   FSI … PDI, so an English name in an Arabic line, or the other way
///   round, keeps its punctuation where it belongs.
/// - `leftToRight`: a value that always reads left to right (a path, an
///   address, a code) gets LRI … PDI. Only the value is isolated, never the
///   whole line.
enum PlacesBidi {
    static func name(_ text: String) -> String {
        text.isEmpty ? text : "\u{2068}" + text + "\u{2069}"
    }

    static func leftToRight(_ text: String) -> String {
        text.isEmpty ? text : "\u{2066}" + text + "\u{2069}"
    }

    /// The turn of an open disclosure chevron.forward: down from the reading
    /// direction. A rotation doesn't mirror, so in right to left the chevron
    /// (which points left there) turns the other way.
    static func openDisclosure(_ direction: LayoutDirection) -> Double {
        direction == .rightToLeft ? -90 : 90
    }
}
