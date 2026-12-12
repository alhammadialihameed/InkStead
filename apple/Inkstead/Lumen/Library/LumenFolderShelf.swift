// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// A recent result can predate a lock. Check the current library status as well as its own flags.
struct LumenLibraryPrivacy {
    private let folders: Set<String>
    private let files: Set<String>
    private let unlocked: Bool

    init(_ info: EncryptionInfo) {
        unlocked = info.isUnlocked
        folders = info.isUnlocked ? [] : Set(info.encryptedFolders)
        files = Set(info.lockedNotebooks + (info.isUnlocked ? [] : info.encryptedNotes + info.encryptedNotebooks))
    }

    func hides(_ path: String) -> Bool {
        files.contains(path) || folders.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    func allows(_ entry: LibraryEntry) -> Bool {
        !entry.locked && !entry.titleHidden && (!entry.encrypted || unlocked) && !hides(entry.path)
    }

    func showsCount(in path: String) -> Bool {
        !hides(path) && !folders.union(files).contains { $0.hasPrefix(path + "/") }
    }
}

/// The back of the folder is the kit's 120 × 90 path, including the nine-point tab.
private struct LumenFolderBack: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 4, y: 14))
        p.addArc(center: CGPoint(x: 10, y: 14), radius: 6, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.addLine(to: CGPoint(x: 40, y: 8))
        p.addLine(to: CGPoint(x: 49, y: 17))
        p.addLine(to: CGPoint(x: 110, y: 17))
        p.addArc(center: CGPoint(x: 110, y: 23), radius: 6, startAngle: .degrees(270), endAngle: .degrees(360), clockwise: false)
        p.addLine(to: CGPoint(x: 116, y: 80))
        p.addArc(center: CGPoint(x: 110, y: 80), radius: 6, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: 10, y: 86))
        p.addArc(center: CGPoint(x: 10, y: 80), radius: 6, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.closeSubpath()
        return p.applying(CGAffineTransform(scaleX: rect.width / 120, y: rect.height / 90))
    }
}

struct LumenFolderTile: View {
    let entry: LibraryEntry
    let showsCount: Bool
    let target: Bool
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let compact = sizeClass == .compact
        let width = LumenTileMetrics.width(isCompact: compact)
        let unit = width / 120
        let tint = entry.folderColor?.color ?? colors.accent
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomLeading) {
                paper(width * 0.8, angle: -4)
                paper(width * 0.78, angle: 3)
                LumenFolderBack().fill(tint).frame(width: width, height: width * 0.75)
                RoundedRectangle(cornerRadius: 6 * unit)
                    .fill(tint).brightness(0.055)
                    .frame(width: 112 * unit, height: 62 * unit)
                    .padding(4 * unit)
                if let symbol = entry.folderSymbol {
                    Image(systemName: symbol.systemImage)
                        .font(.headline)
                        .foregroundStyle(Tokens.Ink.inkWhite)
                        .frame(width: width, height: 36)
                        .padding(.bottom, 26 * unit)
                        .accessibilityHidden(true)
                }
                if showsCount && !typeSize.isAccessibilitySize {
                    Text("\(entry.childCount) items")
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(colors.surface, in: Capsule())
                        .padding(10 * unit)
                }
            }
            .frame(width: width, height: compact ? 86 : 104, alignment: .bottomLeading)
            .overlay {
                if target { RoundedRectangle(cornerRadius: 8).strokeBorder(colors.accent, lineWidth: 3) }
            }
            .inkOpenSource(entry.path)
            HStack(spacing: 4) {
                if entry.pinned { Image(systemName: "pin.fill").accessibilityLabel(Text(verbatim: LK.tr("Pinned"))) }
                Text(verbatim: entry.shownName).lineLimit(wrappingAtLargeSizes: 2)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(colors.onSurface)
            if showsCount && typeSize.isAccessibilitySize {
                Text("\(entry.childCount) items").font(.caption)
            }
        }
        .frame(width: typeSize.isAccessibilitySize ? width * 1.6 : width, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(entry.kind.title))
    }

    private func paper(_ width: CGFloat, angle: Double) -> some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(colors.surfaceRaised)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(colors.outline, lineWidth: 0.5))
            .frame(width: width, height: width * 0.7)
            .rotationEffect(.degrees(angle))
            .padding(.leading, width * 0.13)
            .padding(.bottom, width * 0.2)
            .accessibilityHidden(true)
    }
}

/// Shared by the empty folder and the unplanned day in the Apple boards.
struct LumenEmptyPage: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(colors.surfaceRaised)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(colors.outlineStrong))
                .frame(width: 84, height: 80)
            LumenInkStroke(points: [CGPoint(x: 34, y: 52), CGPoint(x: 52, y: 46),
                                    CGPoint(x: 70, y: 54), CGPoint(x: 88, y: 44)], scale: 1)
                .stroke(colors.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            LumenInkStroke(points: [CGPoint(x: 34, y: 70), CGPoint(x: 60, y: 66), CGPoint(x: 80, y: 70)], scale: 1)
                .stroke(colors.onSurfaceMuted, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        }
        .frame(width: 120, height: 120)
        .accessibilityHidden(true)
    }
}
