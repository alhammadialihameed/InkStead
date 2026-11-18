// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308. Its final look comes when #308 is approved.

import SwiftUI

/// A button that opens a menu of actions (HIG: Menus). The app passes the words, an optional SF
/// Symbol and the items, which are InkButtons; the menu draws them as menu rows.
public struct InkMenu<Items: View>: View {
    let title: String
    let systemImage: String?
    let iconOnly: Bool
    let items: () -> Items

    /// `iconOnly` shows only the symbol; the title stays the accessibility label.
    public init(_ title: String, systemImage: String? = nil, iconOnly: Bool = false, @ViewBuilder items: @escaping () -> Items) {
        self.title = title
        self.systemImage = systemImage
        self.iconOnly = iconOnly && systemImage != nil
        self.items = items
    }

    public var body: some View {
        Menu {
            items()
        } label: {
            label
                // 44 pt at least, so it is easy to hit (HIG).
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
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
