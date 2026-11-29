// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// UI-16: an empty place says what belongs there and what you can do now. An
/// icon, one short sentence, an optional line under it and at most two
/// actions (one primary), in a neutral tone; Android's `EmptyState` and
/// HarmonyOS's `EmptyState` have the same parts and sizes. E-ink mode leaves
/// the icon out.
struct InkEmptyState: View {
    let systemImage: String
    let title: Text
    var message: Text?
    var primary: Action?
    var secondary: Action?

    struct Action {
        let label: Text
        let identifier: String
        let perform: () -> Void

        init(title: LocalizedStringKey, identifier: String, perform: @escaping () -> Void) {
            self.init(label: Text(title), identifier: identifier, perform: perform)
        }

        /// For a label in a string table of its own, such as `Text(scan:)`.
        init(label: Text, identifier: String, perform: @escaping () -> Void) {
            self.label = label
            self.identifier = identifier
            self.perform = perform
        }
    }

    /// For text in a string table of its own, such as `Text(search:)`.
    init(systemImage: String, title: Text, message: Text? = nil, primary: Action? = nil, secondary: Action? = nil) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.primary = primary
        self.secondary = secondary
    }

    init(systemImage: String, title: LocalizedStringKey, message: LocalizedStringKey? = nil, primary: Action? = nil, secondary: Action? = nil) {
        self.init(systemImage: systemImage, title: Text(title), message: message.map { Text($0) }, primary: primary, secondary: secondary)
    }

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            if !DisplaySettings.shared.eink {
                Image(systemName: systemImage)
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
            }
            title
                .font(.headline)
                .foregroundStyle(colors.onSurface)
            if let message {
                message
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            if primary != nil || secondary != nil {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Tokens.Spacing.s2) { actions }
                    VStack(spacing: Tokens.Spacing.s2) { actions }
                }
                .padding(.top, Tokens.Spacing.s2)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420)
        .padding(Tokens.Spacing.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // One message for the screen reader, then the buttons.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("emptyState")
    }

    @ViewBuilder
    private var actions: some View {
        if let primary {
            Button(action: primary.perform) {
                primary.label.frame(minHeight: Tokens.Size.hitTarget - 12)
            }
            .buttonStyle(.inkPrimary)
            .buttonBorderShape(.capsule)
            .accessibilityIdentifier(primary.identifier)
        }
        if let secondary {
            Button(action: secondary.perform) {
                secondary.label.frame(minHeight: Tokens.Size.hitTarget)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(colors.accent)
            .accessibilityIdentifier(secondary.identifier)
        }
    }
}

#Preview {
    InkEmptyState(
        systemImage: "book.closed",
        title: "Nothing here yet. Start writing.",
        primary: .init(title: "New notebook", identifier: "empty.primary") {},
        secondary: .init(title: "Import", identifier: "empty.secondary") {}
    )
    .inkThemed()
}
