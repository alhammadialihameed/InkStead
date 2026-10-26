// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

enum PhoneTab: Hashable {
    case today, notes, study, tasks, voice
}

/// iPhone shell: a tab bar with Today, Notes, Study, Tasks and Voice. The
/// Notes tab starts with the sidebar's places as a list (design/app-frame.md).
struct PhoneRootView: View {
    @State private var tab: PhoneTab = .today
    @State private var showsSettings = false

    var body: some View {
        TabView(selection: $tab) {
            Tab("Today", systemImage: "sun.max", value: PhoneTab.today) {
                NavigationStack {
                    TodayView()
                        .toolbar { settingsItem }
                }
            }
            Tab("Notes", systemImage: LibrarySection.allNotes.systemImage, value: PhoneTab.notes) {
                NavigationStack {
                    NotesHomeView()
                        .toolbar { settingsItem }
                }
            }
            Tab("Study", systemImage: LibrarySection.study.systemImage, value: PhoneTab.study) {
                NavigationStack {
                    PlaceholderScreen(section: .study)
                }
            }
            Tab("Tasks", systemImage: LibrarySection.tasks.systemImage, value: PhoneTab.tasks) {
                NavigationStack {
                    PlaceholderScreen(section: .tasks)
                }
            }
            Tab("Voice", systemImage: LibrarySection.voiceNotes.systemImage, value: PhoneTab.voice) {
                NavigationStack {
                    PlaceholderScreen(section: .voiceNotes)
                        .navigationTitle("Voice")
                }
            }
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView()
                .inkThemed()
        }
    }

    private var settingsItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                showsSettings = true
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .accessibilityIdentifier("settings.open")
        }
    }
}

/// Today: the date and, later, quick capture, recent notes, due cards and tasks.
struct TodayView: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s8) {
                Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                ContentUnavailableView {
                    Label("Nothing for today yet", systemImage: "sun.max")
                } description: {
                    Text("Recent notes, cards due and today's tasks show up here.")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Tokens.Spacing.s4)
        }
        .background(colors.surface)
        .navigationTitle("Today")
    }
}

/// The phone's first Notes screen: the sidebar places that are not tabs.
struct NotesHomeView: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        List {
            Section {
                row(.search)
            }
            Section {
                ForEach(LibrarySection.libraryGroup) { row($0) }
            }
            Section("Folders") {
                Text("No folders yet")
                    .foregroundStyle(colors.onSurfaceMuted)
                row(.tags)
            }
            Section {
                row(.trash)
            }
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle("Notes")
        .navigationDestination(for: LibrarySection.self) { section in
            SectionScreen(section: section)
        }
    }

    private func row(_ section: LibrarySection) -> some View {
        NavigationLink(value: section) {
            Label(section.title, systemImage: section.systemImage)
        }
        .accessibilityIdentifier("notes.\(section.rawValue)")
    }
}

#Preview {
    PhoneRootView()
        .inkThemed()
}
