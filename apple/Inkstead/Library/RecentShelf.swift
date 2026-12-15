// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The Recent row of the library home (design/motion.md, "Recent shelf"): it
/// scrolls with momentum and settles on a cover, so a tile never stops cut in
/// half at the leading edge, and a notebook opened again slides to the front
/// with `recent-shelf` (spring-smooth). Reduce Motion crossfades the reorder;
/// the scroll itself is the system's.
struct RecentShelf<Tile: View>: View {
    let entries: [LibraryEntry]
    var lumen = false
    @ViewBuilder let tile: (LibraryEntry) -> Tile

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: lumen ? .top : .center, spacing: lumen ? Tokens.Spacing.s5 : Tokens.Spacing.s4) {
                ForEach(entries) { entry in tile(entry) }
            }
            .scrollTargetLayout()
            .inkAnimation(Tokens.Motion.recentShelf, value: entries.map(\.id))
        }
        .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
        .accessibilityIdentifier("library.recentShelf")
    }
}
