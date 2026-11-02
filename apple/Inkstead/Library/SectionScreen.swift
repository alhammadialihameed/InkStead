// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The content for one sidebar place.
struct SectionScreen: View {
    let section: LibrarySection

    var body: some View {
        switch section {
        case .allNotes:
            FolderScreen(path: "")
        case .search:
            SearchScreen()
        case .recent:
            RecentScreen()
        case .pinned:
            PinnedScreen()
        case .tags:
            TagsScreen()
        case .trash:
            TrashScreen()
        case .tasks:
            KnowledgePlaceScreen(place: KnowledgePlace.tasks)
        case .voiceNotes:
            VoiceNotesScreen()
        case .study:
            StudyScreen()
        default:
            PlaceholderScreen(section: section)
        }
    }
}

/// The content for the iPad sidebar's selection: a place, a folder or a tag.
struct SidebarDetail: View {
    let selection: SidebarSelection

    var body: some View {
        switch selection {
        case .section(let section):
            SectionScreen(section: section)
        case .folder(let path):
            FolderScreen(path: path)
        case .tag(let tag):
            TagItemsScreen(tag: tag)
        case .knowledge(let place):
            KnowledgePlaceScreen(place: place)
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
