// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

// Circle to lasso (PEN-35, docs/spec/tools/lasso.md T11 to T15): a loop drawn around ink or
// objects and held still at its end selects what it holds, by the lasso's own settings. The core
// decides; nothing is drawn, so there is nothing to undo.

extension NotebookEditorModel {
    func canvasCircleToLasso(style: InkPenStyle, points: [InkSample]) -> InkSelection? {
        let settings = CanvasSettings.shared
        guard settings.circleToSelect, !isReadOnly, let board else { return nil }
        let fills = style.tool == .highlighter && highlighterFills
        let flat = points.flatMap { [$0.x, $0.y] }
        guard let picked = board.circleToLasso(
            tool: style.tool, fillMode: fills, points: flat, mostly: settings.lassoMostly, kinds: settings.lassoKinds
        ), !picked.isEmpty else { return nil }
        if picked.lockedSkipped > 0 {
            toast = EditorToast(message: CanvasL10n.format("%lld locked items left out", picked.lockedSkipped))
        } else {
            showCircleToSelectTip()
        }
        return picked
    }

    /// "Hold still to select what's inside" (phones: "Hold still to select"), the first three
    /// times a hold selects on this device, unless tips are off.
    func showCircleToSelectTip(phone: Bool = UIDevice.current.userInterfaceIdiom == .phone) {
        let settings = CanvasSettings.shared
        guard Tips.shared.isEnabled, settings.circleToSelectTips < 3 else { return }
        settings.circleToSelectTips += 1
        toast = EditorToast(message: phone ? CanvasL10n.tr("Hold still to select") : CanvasL10n.tr("Hold still to select what's inside"))
    }
}
