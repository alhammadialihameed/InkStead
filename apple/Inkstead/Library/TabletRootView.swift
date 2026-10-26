// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// iPad shell: the app sidebar and the selected place next to it.
/// With the automatic split style the sidebar shows in landscape and slides
/// over in portrait (Q-UI-12).
struct TabletRootView: View {
    @State private var selection: LibrarySection = .allNotes
    @State private var compactColumn: NavigationSplitViewColumn = .detail
    @State private var showsSettings = false

    /// The sidebar width from design/app-frame.md.
    private let sidebarWidth: CGFloat = 264

    var body: some View {
        NavigationSplitView(preferredCompactColumn: $compactColumn) {
            AppSidebar(
                selection: selection,
                onSelect: { section in
                    selection = section
                    compactColumn = .detail
                },
                onSettings: { showsSettings = true }
            )
            .navigationSplitViewColumnWidth(sidebarWidth)
        } detail: {
            NavigationStack {
                SectionScreen(section: selection)
            }
            .id(selection)
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView()
                .inkThemed()
        }
    }
}

#Preview(traits: .landscapeLeft) {
    TabletRootView()
        .inkThemed()
}
