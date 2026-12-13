// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The Lumen place title on iPhone (board system/Overview, iphoneNavBar): the system's large title with a small
/// over-line above it, such as Today's date. On iOS 26 the over-line and title sit in the bar's large-title area
/// (`ToolbarItemPlacement.largeTitle`), so the bar keeps its own scrolling, collapse and glass; when the page scrolls
/// the inline title is the place's name. On iOS 18 the system's large title alone.
struct LumenLargeTitle: ViewModifier {
    let title: String
    let overline: String?

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        let titled = content
            .navigationTitle(Text(verbatim: title))
            .navigationBarTitleDisplayMode(.large)
        if #available(iOS 26, *), let overline {
            titled.toolbar {
                ToolbarItem(placement: .largeTitle) {
                    VStack(alignment: .leading, spacing: 2) {
                        // A blank line while the over-line is still unknown keeps the title where it will be.
                        Text(verbatim: overline.isEmpty ? " " : overline)
                            .font(.footnote.weight(.semibold))
                            .textCase(.uppercase)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .lineLimit(wrappingAtLargeSizes: 1)
                        Text(verbatim: title)
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(colors.onSurface)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    // On the combined element: a child's identifier is gone once its children are combined.
                    .accessibilityIdentifier("lumen.overline")
                }
            }
        } else {
            titled
        }
    }
}

extension View {
    /// A Lumen place's large title, with an optional over-line above it (iOS 26).
    func lumenLargeTitle(_ title: String, overline: String? = nil) -> some View {
        modifier(LumenLargeTitle(title: title, overline: overline))
    }
}
