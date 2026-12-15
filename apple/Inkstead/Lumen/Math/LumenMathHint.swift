// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Observe the scope here, away from the representable that owns the drawing surface.
struct LumenMathHint: View {
    let model: NotebookEditorModel
    @AppStorage("lumen.math.hintDismissed") private var dismissed = false
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !dismissed, Tips.shared.isEnabled, model.liveMathMode != .off {
            let phone = sizeClass == .compact
            let fill = ToastStackTokens.container(colors)
            GeometryReader { area in
                let height = max(120, area.size.height - 132)
                VStack(alignment: .leading, spacing: 2) {
                    ViewThatFits(in: .vertical) {
                        explanation
                        ScrollView { explanation }
                    }
                    InkTapArea { dismissed = true } label: {
                        Text(verbatim: LumenMathStrings.tr("Got it"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(ToastStackTokens.action(colors))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityIdentifier("math.hint.dismiss")
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 4)
                .frame(maxWidth: typeSize.isAccessibilitySize ? 480 : (phone ? 322 : 330), maxHeight: height)
                .fixedSize(horizontal: false, vertical: true)
                .background(RoundedRectangle(cornerRadius: 22).fill(fill))
                .overlay(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 2).fill(fill)
                        .frame(width: 14, height: 14).rotationEffect(.degrees(45)).offset(y: 7)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, phone ? 130 : min(200, area.size.height * 0.26))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("math.hint")
                .onChange(of: model.tool) { dismissed = true }
                .onChange(of: model.showsPenBox) { dismissed = true }
                .onChange(of: model.showsMoreTools) { dismissed = true }
                .onChange(of: model.strokeCount) { dismissed = true }
            }
        }
    }

    private var explanation: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: LumenMathStrings.tr("Answers appear after “=”"))
                .font(.subheadline.weight(.semibold))
            Text(verbatim: LumenMathStrings.tr("Tap a line to read it as a formula, solve it or graph it. Tap a wrong reading to fix it."))
                .font(.footnote)
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(ToastStackTokens.text(colors))
    }
}
