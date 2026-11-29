// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Flow 12 `f12-math-reading`: the page is being read for live math and its answers aren't there yet. Shown at the
/// foot of the editor, where the toasts are, only once a reading takes a moment; it goes when the answers show.
struct LiveMathReadingChip: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            ProgressView()
                .controlSize(.small)
                .tint(colors.onSurfaceMuted)
                .accessibilityHidden(true)
            Text(statesTools: "Reading the new line…")
                .font(.subheadline)
                .foregroundStyle(colors.onSurface)
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(Capsule().fill(colors.surfaceRaised))
        .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1)) // outline-ok: a status chip's container, nothing to tap
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("livemath.reading")
    }
}
