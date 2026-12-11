// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// "Your library is ready." in the Lumen design (board places/library, flow 11): a card from the soft tint into the
/// card surface, the same words and Got it as `LibraryReadyBanner`. It rises in once (`standard`, a fade with Reduce
/// Motion, at once in e-ink mode).
struct LumenReadyCard: View {
    let message: LocalizedStringResource
    let onHide: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var shown = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous)
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Image(systemName: "checkmark")
                .font(.body.weight(.bold))
                .foregroundStyle(colors.onAccent)
                .frame(width: 36, height: 36)
                .background(Circle().fill(colors.success))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text("Your library is ready.")
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
                InkButton(variant: .secondary, action: onHide) { Text("Got it") }
                    .padding(.top, Tokens.Spacing.s2)
                    .accessibilityIdentifier("library.ready.gotIt")
            }
            Spacer(minLength: 0)
        }
        .padding(Tokens.Spacing.s5)
        .background(shape.fill(LinearGradient(stops: [
            .init(color: colors.tintSoft, location: 0),
            .init(color: colors.surfaceRaised, location: 0.7),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)))
        .lumenCardShadow(in: shape)
        .lumenStagger(0, shown: shown)
        .onAppear { shown = true }
        .accessibilityElement(children: .contain)
    }
}
