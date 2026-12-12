// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The library's tiles and rows in the Lumen design (board places/library, kit/tiles.js), behind LumenFlags.library.
// They show the same item, the same art and the same words as EntryTile and EntryRow; only the look changes: the art
// on a tile with the tile shadow, one badge with its word on the cover, and the title and its line under it.

/// What a tile's one badge says: Pinned first, then Sample, then the lock (from the item's live lock state).
enum LumenTileBadge: Equatable {
    case pinned, sample, locked, encrypted

    /// The badge of `entry`, if any.
    static func of(_ entry: LibraryEntry, isSample: Bool) -> LumenTileBadge? {
        if entry.pinned { return .pinned }
        if isSample { return .sample }
        guard entry.kind == .notebook || entry.kind == .note else { return nil }
        if entry.locked { return .locked }
        if entry.encrypted { return .encrypted }
        return nil
    }

    var systemImage: String {
        switch self {
        case .pinned: "pin.fill"
        case .sample: "sparkles"
        case .locked: "lock.shield.fill"
        case .encrypted: "lock.fill"
        }
    }

    var word: String {
        switch self {
        case .pinned: LK.tr("Pinned")
        case .sample: LumenLibraryStrings.tr("Sample")
        case .locked: LumenLibraryStrings.tr("Locked")
        case .encrypted: EL.tr("Encrypted")
        }
    }
}

/// The Lumen tile's sizes: 130 by 152 on an iPad, 104 by 128 on an iPhone (board places/library).
enum LumenTileMetrics {
    static func width(isCompact: Bool) -> CGFloat { isCompact ? 104 : 130 }
    /// The art's width over its height.
    static let aspect: CGFloat = 130 / 152
    static let radius: CGFloat = 7
}

/// One item of the grid: its art on the tile, the badge, the title and when it was last opened or edited.
struct LumenEntryTile: View {
    let entry: LibraryEntry
    var isDropTarget = false

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LumenTileMetrics.radius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            EntryTileArt(entry: entry, isDropTarget: isDropTarget)
                .aspectRatio(LumenTileMetrics.aspect, contentMode: .fit)
                .clipShape(shape)
                .lumenCardShadow(in: shape)
                .overlay {
                    if isDropTarget { shape.strokeBorder(colors.accent, lineWidth: 3).accessibilityHidden(true) }
                }
                .overlay(alignment: .topLeading) {
                    if let badge = LumenTileBadge.of(entry, isSample: entry.path == StarterContent.path) {
                        LumenTileBadgeView(badge: badge, words: !typeSize.isAccessibilitySize)
                            .padding(6)
                    }
                }
                .inkOpenSource(entry.path)
            Text(verbatim: entry.shownName)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(NotebookTileTokens.title(colors))
                .lineLimit(wrappingAtLargeSizes: 2)
                .padding(.top, 10)
            EntryMeta(entry: entry)
                .font(.caption.weight(.medium))
                .foregroundStyle(NotebookTileTokens.meta(colors))
                .lineLimit(wrappingAtLargeSizes: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(entry.kind.title))
    }
}

/// The word and icon on a tile's cover, or the icon alone at the accessibility sizes (VoiceOver reads the word).
struct LumenTileBadgeView: View {
    let badge: LumenTileBadge
    var words = true

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: badge.systemImage)
            if words { Text(verbatim: badge.word) }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(NotebookTileTokens.badge(colors))
        .padding(.horizontal, 7)
        .frame(height: 20)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(NotebookTileTokens.badgeFill(colors)))
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: badge.word))
    }
}

/// One row of the list: the item on a small coloured tile with its kind's symbol, its name, its kind (and size), and
/// when it was last opened or edited; a folder ends in a chevron.
struct LumenEntryRow: View {
    let entry: LibraryEntry
    var isDropTarget = false
    var showsPosition = false

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        HStack(spacing: 13) {
            thumb
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: Tokens.Spacing.s1) {
                    Text(verbatim: entry.shownName)
                        .font(.body.weight(.medium))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(wrappingAtLargeSizes: 1)
                    if let badge = LumenTileBadge.of(entry, isSample: entry.path == StarterContent.path) {
                        Image(systemName: badge.systemImage)
                            .font(.caption)
                            .foregroundStyle(badge == .pinned ? colors.accent : colors.onSurfaceMuted)
                            .accessibilityLabel(Text(verbatim: badge.word))
                    }
                }
                HStack(spacing: Tokens.Spacing.s1) {
                    Text(entry.kind.title)
                    if entry.kind == .folder {
                        Text(verbatim: "·")
                        Text("\(entry.childCount) items")
                    } else if sizeClass == .compact, entry.kind == .note || entry.kind == .file {
                        Text(verbatim: "·")
                        Text(Int64(entry.size), format: .byteCount(style: .file))
                    }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(wrappingAtLargeSizes: 1)
                if showsPosition { LumenReadingLabel(entry: entry) }
            }
            Spacer(minLength: 0)
            if entry.kind == .folder {
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
            } else {
                ActivityText(entry: entry)
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                if sizeClass != .compact, entry.kind == .note || entry.kind == .file {
                    Text(Int64(entry.size), format: .byteCount(style: .file))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(minWidth: 72, alignment: .trailing)
                }
            }
        }
        .frame(minHeight: 68)
        .contentShape(Rectangle())
        .background(isDropTarget ? colors.accentContainer : Color.clear)
        .accessibilityElement(children: .combine)
    }

    /// 40 by 52, the notebook's cover colour or the accent, with the kind's symbol.
    private var thumb: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        return Group {
            if entry.kind == .folder {
                FolderGlyph(entry: entry, filled: isDropTarget, fallback: colors.accent)
                    .font(.title2)
            } else {
                Image(systemName: entry.kind.systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(colors.onAccent)
                    .frame(width: 40, height: 52)
                    .background(shape.fill(thumbFill))
                    .lumenCardShadow(in: shape)
            }
        }
        .frame(width: 40, height: 52)
        .inkOpenSource(entry.path)
        .accessibilityHidden(true)
    }

    private var thumbFill: Color {
        entry.kind == .notebook ? CoverColor.color(for: entry.notebookID ?? entry.path) : colors.accent
    }
}

/// One cover of the Recent shelf: the item's art, 172 high on an iPad and 150 on an iPhone, with its name and when
/// it was opened or edited here.
struct LumenRecentTile: View {
    let entry: LibraryEntry

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let height: CGFloat = sizeClass == .compact ? 150 : 172
        let width: CGFloat = entry.kind == .notebook && entry.path == StarterContent.path
            ? (sizeClass == .compact ? 216 : 248) : (entry.fileExtension == "pdf" ? 133 : 132)
        let shape = RoundedRectangle(cornerRadius: LumenTileMetrics.radius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            EntryTileArt(entry: entry)
                .frame(width: width, height: height)
                .clipShape(shape)
                .lumenCardShadow(in: shape)
                .overlay(alignment: .topLeading) {
                    if let badge = LumenTileBadge.of(entry, isSample: entry.path == StarterContent.path), badge != .pinned {
                        LumenTileBadgeView(badge: badge).padding(6)
                    }
                }
                .inkOpenSource(entry.path)
            Text(verbatim: entry.shownName)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(1)
                .padding(.top, 10)
            LumenReadingLabel(entry: entry)
            ActivityText(entry: entry)
                .font(.caption.weight(.medium))
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(1)
        }
        .frame(width: width, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(entry.kind.title))
    }
}
