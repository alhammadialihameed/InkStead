// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

enum LumenGuide: String, CaseIterable {
    case news, help

    var title: String {
        switch self {
        case .help: LumenSettingsStrings.tr("Help and tips")
        case .news: LumenSettingsStrings.tr("What’s new")
        }
    }

    struct Topic: Identifiable {
        let id: String
        let text: String
    }

    var topics: [Topic] {
        switch self {
        case .help:
            return [
                Topic(id: "mentions", text: LumenSettingsStrings.tr("Type [[Waves]] in a Markdown note. Open Waves to see which notes link to it.")),
                Topic(id: "tags", text: LumenSettingsStrings.tr("Add #reading to a Markdown note. Use #reading/books for a nested tag.")),
                Topic(id: "search", text: LumenSettingsStrings.tr("Search for tag:#reading to find notes with that tag or its subtags.")),
                Topic(id: "trash", text: LumenSettingsStrings.tr("Open Trash and tap Restore beside the item you want back.")),
            ]
        case .news:
            return [
                Topic(id: "graph", text: LumenSettingsStrings.tr("Tap a linked note in the graph to put it in the centre.")),
                Topic(id: "daily", text: LumenSettingsStrings.tr("Browse daily notes by month and revisit recent databases in Knowledge.")),
                Topic(id: "trash", text: LumenSettingsStrings.tr("Trash shows the original folder and how many days you have left to restore each item.")),
            ]
        }
    }
}

struct LumenGuidePage: View {
    let guide: LumenGuide
    @Environment(\.inkColors) private var colors

    var body: some View {
        List {
            Section {
                ForEach(guide.topics) { topic in
                    Text(verbatim: topic.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, Tokens.Spacing.s2)
                        .foregroundStyle(colors.onSurface)
                        .listRowBackground(colors.surfaceRaised)
                        .accessibilityIdentifier("about.\(guide.rawValue).\(topic.id)")
                }
            } header: {
                if guide == .news {
                    Text(verbatim: "Inkstead \(AppInfo.version)")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(colors.surfaceGrouped)
        .navigationTitle(Text(verbatim: guide.title))
        .settingsDone()
    }
}
