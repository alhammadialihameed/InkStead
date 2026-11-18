// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308 (Button / Text field / Segmented control). Its final look comes when #308
// is approved.

import SwiftUI

/// A button. The app passes the title, an optional SF Symbol, the variant and whether it is
/// enabled; the look belongs to the element.
public struct InkButton: View {
    public enum Variant: Sendable {
        /// The one main action of a screen or sheet ("Add card").
        case primary
        /// A second action beside the primary one.
        case secondary
        /// A plain action without a frame ("Done", "Undo", an icon in a bar).
        case quiet
    }

    let title: String
    let systemImage: String?
    let iconOnly: Bool
    let variant: Variant
    let action: () -> Void

    /// `iconOnly` shows only the symbol; the title stays the accessibility label.
    public init(
        _ title: String, systemImage: String? = nil, iconOnly: Bool = false, variant: Variant = .secondary,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.iconOnly = iconOnly && systemImage != nil
        self.variant = variant
        self.action = action
    }

    public var body: some View {
        switch variant {
        case .primary:
            Button(action: action) { label }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        case .secondary:
            Button(action: action) { label }
                .buttonStyle(.bordered)
                .controlSize(.large)
        case .quiet:
            Button(action: action) {
                // 44 pt at least, so the plain button is easy to hit (HIG).
                label.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
        }
    }

    @ViewBuilder
    private var label: some View {
        if let systemImage, iconOnly {
            Label(title, systemImage: systemImage).labelStyle(.iconOnly)
        } else if let systemImage {
            Label(title, systemImage: systemImage)
        } else {
            Text(verbatim: title)
        }
    }
}
