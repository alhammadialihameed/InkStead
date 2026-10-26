// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The content for one sidebar place. Only All notes has its own screen in M0.
struct SectionScreen: View {
    let section: LibrarySection

    var body: some View {
        switch section {
        case .allNotes:
            AllNotesView()
        default:
            PlaceholderScreen(section: section)
        }
    }
}

/// An empty screen with the place's name, icon and what will appear there.
struct PlaceholderScreen: View {
    let section: LibrarySection

    @Environment(\.inkColors) private var colors

    var body: some View {
        ContentUnavailableView {
            Label(section.title, systemImage: section.systemImage)
        } description: {
            Text(section.placeholderMessage)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surface)
        .navigationTitle(section.title)
    }
}

#Preview {
    NavigationStack {
        PlaceholderScreen(section: .study)
    }
    .inkThemed()
}
