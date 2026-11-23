// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
#if canImport(InksteadCore)
import InksteadCore
#endif

/// Ids for the stroke the pen starts (pencil T3). The canvas makes one at pen-down: the wet stroke
/// draws the pencil's grain from it, and the commit gives the kept stroke the same id, so the grain
/// does not change when the pen lifts.
enum StrokeIds {
    static func next() -> String {
        #if canImport(InksteadCore)
        return newStrokeId()
        #else
        return "s-" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        #endif
    }
}
