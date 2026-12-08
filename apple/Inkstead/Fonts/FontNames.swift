// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
#if canImport(InksteadCore)
import InksteadCore
#endif

// The name to use for a font a note or a text box names (UI-27): an older built-in name becomes today's
// (`mono` → `monospace`, `caveat` → `handwriting`, as Android's menu wrote them), so all three apps read old
// notes alike. The core decides (`fontName`); the menus write today's names.
enum FontNames {
    static func current(_ name: String) -> String {
        #if canImport(InksteadCore)
        return InksteadCore.fontName(name: name)
        #else
        // The stub build: the core's aliases.
        switch name {
        case "mono": return "monospace"
        case "caveat": return "handwriting"
        default: return name
        }
        #endif
    }
}
