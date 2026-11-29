// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

// Look up, Translate and Search the web in a notebook (UI-28): from the lasso, the handwriting read on the device
// (as "Convert to text" reads it); from a text box's menu, its selected text. The editor view shows them
// (`selectionTools`).

extension NotebookEditorModel {
    /// Reads the selected handwriting and asks for `tool` with it. Recognized handwriting isn't the person's typed
    /// text, so a translation has no Replace.
    @MainActor
    func selectionTool(_ tool: SelectionToolCall.Tool) async {
        guard !canvasSelection.strokes.isEmpty, let image = Self.snapshot(selectedStrokes) else { return }
        let text = await Self.readText(image).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            toast = EditorToast(message: CanvasL10n.tr("No handwriting to read here"))
            return
        }
        selectionToolCall = SelectionToolCall(tool: tool, text: text, replace: nil)
    }

    /// "Search the web" from a text box: asks first.
    func canvasSearchWeb(_ text: String) {
        selectionToolCall = SelectionToolCall(tool: .searchWeb, text: text, replace: nil)
    }
}
