// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Share and export in the Lumen design (board places/share.js `exportSheet`), behind `LumenFlags.share`, off by
// default. Presentation only: the export sheets keep their own options, their export calls and the app lock's
// gates on every share sheet; these views only draw the choice of format and the finished file.

/// The Lumen share area's own words (table "LumenShare").
enum LumenShareStrings {
    static let table = "LumenShare"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

/// One format to pick in an export sheet: its tile, its name and the line under the tiles that says what it is for.
struct LumenExportFormat<Value: Hashable>: Identifiable {
    let value: Value
    let name: Text
    let systemImage: String
    let hue: LumenTileHue
    let line: Text
    let id: String
}

/// The formats as tiles in a row (board: PDF, Markdown, image, .ink, archive), the chosen one in the selected look,
/// and the chosen format's line under them. It stands in for the sheet's Format picker and sets the same value.
struct LumenExportFormatPicker<Value: Hashable>: View {
    let label: Text
    @Binding var selection: Value
    let formats: [LumenExportFormat<Value>]

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var contrast = LumenControlContrast()

    private var chosen: LumenExportFormat<Value>? { formats.first { $0.value == selection } }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            LazyVGrid(columns: columns, spacing: Tokens.Spacing.s2) {
                ForEach(formats) { format in tile(format) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
            if let chosen {
                chosen.line
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    // In from the sheet's edges, as the rows' text below it.
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .accessibilityIdentifier("export.formatLine")
            }
        }
    }

    /// One row of tiles; at the accessibility sizes two to a row, so the names stay whole.
    private var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 2 : max(formats.count, 1)
        return Array(repeating: GridItem(.flexible(), spacing: Tokens.Spacing.s2), count: count)
    }

    private func tile(_ format: LumenExportFormat<Value>) -> some View {
        let isOn = format.value == selection
        return InkTapArea {
            withInkAnimation(Tokens.Motion.select) { selection = format.value }
        } label: {
            VStack(spacing: Tokens.Spacing.s2) {
                LumenSettingsTile(format.systemImage, hue: format.hue)
                format.name
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 84)
            .padding(.vertical, Tokens.Spacing.s2)
            .padding(.horizontal, Tokens.Spacing.s1)
            .inkSelected(isOn, in: RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous),
                         unselectedFill: colors.surfaceRaised, selectedFill: colors.tintSoft, edgeWidth: contrast.edgeWidth)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(format.name)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("export.format.\(format.id)")
    }
}

/// The finished export (board `system` sheet's header): the file's name and size on its tile, then Share, which
/// opens the system share sheet with it.
struct LumenExportResult<Share: View>: View {
    let urls: [URL]
    @ViewBuilder let share: Share

    @Environment(\.inkColors) private var colors

    private var name: String {
        guard let first = urls.first else { return "" }
        return urls.count > 1
            ? LumenShareStrings.tr("\(first.lastPathComponent) and \(urls.count - 1) more")
            : first.lastPathComponent
    }

    private var size: String? {
        let bytes = urls.reduce(Int64(0)) { total, url in
            let value = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            return total + Int64(value)
        }
        guard bytes > 0 else { return nil }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(spacing: Tokens.Spacing.s3) {
                LumenSettingsTile("checkmark", hue: .green)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(2)
                    Text(verbatim: size.map { LumenShareStrings.tr("Ready to share · \($0)") } ?? LumenShareStrings.tr("Ready to share"))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("export.result")
            share
        }
    }
}

/// The filled Share button of a finished export: the system share sheet's own control (`ShareLink`), drawn as the
/// board's wide filled button.
struct LumenShareButtonLabel: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        Label(LumenShareStrings.tr("Share…"), systemImage: "square.and.arrow.up")
            .font(.body.weight(.semibold))
            .foregroundStyle(colors.onAccent)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
            .background(Capsule().fill(colors.accent))
            .contentShape(Capsule())
    }
}
