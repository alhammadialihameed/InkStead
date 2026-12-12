// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// "Your library is ready." in the Lumen design (board places/library, flow 11): a card from the soft tint into the
/// card surface, shortcuts to the library, import and sync. It rises in once (`standard`, a fade with Reduce
/// Motion, at once in e-ink mode).
struct LumenReadyCard: View {
    let message: LocalizedStringResource
    let onHide: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(LibraryStore.self) private var store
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
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Tokens.Spacing.s2) { shortcuts }
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s1) { shortcuts }
                }
                .padding(.top, Tokens.Spacing.s2)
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

    @ViewBuilder private var shortcuts: some View {
        // Already on the library home. Keep the dismissal identifier for existing users and tests.
        InkButton("Library", variant: .secondary, action: onHide)
            .accessibilityIdentifier("library.ready.gotIt")
        InkButton("Import", variant: .quiet) { store.openImport(into: "") }
            .accessibilityIdentifier("library.ready.import")
        InkButton("Sync", variant: .quiet) { FirstRun.shared.requestedPage = .sync }
            .accessibilityIdentifier("library.ready.sync")
    }
}
