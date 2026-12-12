// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The names of the built-in pens in the app's language (review 2, notebook must-fix 4). The core makes the starter
/// pens with stable ids and English names (core/crates/inkstead-core/src/penbox.rs, `default_presets`) and keeps
/// whatever name a pen has; the UI shows a built-in pen's name translated by its id, but only while the name is still
/// the core's English one. A name the person typed stays exactly as typed. Android does the same with the same ids.
enum LumenPenNames {
    /// The core's starter pens: id and the English name the core gives them.
    static let builtIn: [(id: String, english: String)] = [
        ("pen-ballpoint-black", "Black ballpoint"),
        ("pen-ballpoint-blue", "Blue ballpoint"),
        ("pen-ballpoint-red", "Red ballpoint"),
        ("pen-fountain-black", "Black fountain pen"),
        ("pen-pencil-gray", "Gray pencil"),
        ("pen-highlighter-yellow", "Yellow highlighter"),
    ]

    /// The name to show for the pen `id` called `name`: translated for an untouched built-in pen, else `name`.
    static func shown(id: String, name: String) -> String {
        guard builtIn.contains(where: { $0.id == id && $0.english == name }) else { return name }
        return translated(id) ?? name
    }

    private static func translated(_ id: String) -> String? {
        switch id {
        case "pen-ballpoint-black": LumenNotebookStrings.tr("Black ballpoint")
        case "pen-ballpoint-blue": LumenNotebookStrings.tr("Blue ballpoint")
        case "pen-ballpoint-red": LumenNotebookStrings.tr("Red ballpoint")
        case "pen-fountain-black": LumenNotebookStrings.tr("Black fountain pen")
        case "pen-pencil-gray": LumenNotebookStrings.tr("Gray pencil")
        case "pen-highlighter-yellow": LumenNotebookStrings.tr("Yellow highlighter")
        default: nil
        }
    }
}

extension InkPreset {
    /// The name to show: a built-in pen's in the app's language, a renamed pen's as typed.
    var shownName: String { LumenPenNames.shown(id: id, name: name) }
}
