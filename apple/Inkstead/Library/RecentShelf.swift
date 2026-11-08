// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The Recent row of the library home (design/motion.md, "Recent shelf"): it
/// scrolls with momentum and settles on a cover, so a tile never stops cut in
/// half at the leading edge, and a notebook opened again slides to the front
/// with `recent-shelf` (spring-smooth). Reduce Motion crossfades the reorder;
/// the scroll itself is the system's.
struct RecentShelf: View {
    let entries: [LibraryEntry]
    let open: (LibraryEntry) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s4) {
                ForEach(entries) { entry in
                    Button { open(entry) } label: { RecentTile(entry: entry) }
                        .buttonStyle(.plain)
                }
            }
            .scrollTargetLayout()
            .inkAnimation(Tokens.Motion.recentShelf, value: entries.map(\.id))
        }
        .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
        .accessibilityIdentifier("library.recentShelf")
    }
}
