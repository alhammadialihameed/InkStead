// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The font of a text box (UI-27, f2-m12 "Text box: font"): the font menu from the box's bar while it is typed. The
// pick goes into the box's style (`font`: a built-in name or a kept font's catalog id), as one undo step.

/// A font menu asked for by the text box `objectID`.
struct FontPicking: Identifiable {
    let id = UUID()
    let objectID: String
    let current: String
    /// Shows the pick in the open box.
    let apply: @MainActor (String) -> Void
}

extension NotebookEditorModel {
    func canvasPickFont(_ id: String, current: String, apply: @escaping @MainActor (String) -> Void) {
        fontPicking = FontPicking(objectID: id, current: current, apply: apply)
    }

    /// Puts `font` in the text box's style, keeping the rest of it.
    @MainActor
    func setTextFont(_ font: String, picking: FontPicking) {
        let object = canvasObject(picking.objectID)
        var style = object?.fields["style"] as? [String: Any] ?? Self.defaultTextStyle
        style["font"] = font
        updateObject(picking.objectID, ["style": style])
        picking.apply(font)
    }

    /// The object on the open page with `id`.
    func canvasObject(_ id: String) -> InkObject? {
        (try? board?.objects())?.first { $0.id == id }
    }

    /// The text box's words, for the catalog's previews.
    func fontPreview(_ picking: FontPicking) -> String {
        (canvasObject(picking.objectID)?.fields["md"] as? String ?? "")
            .split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
    }
}
