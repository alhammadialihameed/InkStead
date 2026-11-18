// SPDX-License-Identifier: GPL-3.0-or-later

import InkDesign
import SwiftUI

/// Type an exact angle for the ruler (PEN-21, ruler T5): opened by tapping the angle on the
/// ruler. The angle is kept as typed, to 0.1°, with no snap.
struct RulerAngleSheet: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var text = ""
    @State private var focused = true

    private var angle: Double? { RulerDrag.typedAngle(text) }

    /// The ruler's angle now, shown in the empty field.
    private var current: String {
        var shown = Double(model.ruler?.angleDeg ?? 0).truncatingRemainder(dividingBy: 360)
        if shown < 0 { shown += 360 }
        return RulerLabels.decimal(shown, eastern: CanvasSettings.shared.easternDigits) + "°"
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                InkTextField(CanvasL10n.tr("Angle"), placeholder: current, text: $text, isFocused: $focused, submit: .done) { apply() }
                    .keyboardType(.decimalPad)
                    .accessibilityIdentifier("ruler.angleField")
                if !text.isEmpty, angle == nil {
                    Text(canvas: "Type a number of degrees")
                        .font(.footnote)
                        .foregroundStyle(colors.danger)
                }
                Spacer(minLength: 0)
            }
            .padding(Tokens.Spacing.s6)
            .background(colors.surface)
            .navigationTitle(CanvasL10n.tr("Ruler angle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkButton(CanvasL10n.tr("Cancel"), variant: .quiet) { dismiss() }
                        .accessibilityIdentifier("ruler.angleCancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkButton(CanvasL10n.tr("Done"), variant: .quiet) { apply() }
                        .disabled(angle == nil)
                        .accessibilityIdentifier("ruler.angleDone")
                }
            }
        }
        .presentationDetents([.height(220)])
    }

    private func apply() {
        guard let angle else { return }
        model.setRulerAngle(angle)
        dismiss()
    }
}
