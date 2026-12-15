// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// Tiles and rows for library items (UI-01, ORG-04): a cover for notebooks, a
// paper card with the first lines for Markdown notes, a folder, or a file
// with its type label.

/// The notebook cover shape: a small radius at the spine, a larger one at the edge.
let coverShape = UnevenRoundedRectangle(
    topLeadingRadius: Tokens.Radius.s,
    bottomLeadingRadius: Tokens.Radius.s,
    bottomTrailingRadius: Tokens.Radius.m,
    topTrailingRadius: Tokens.Radius.m,
    style: .continuous
)

/// Cover colors from the pen palette, picked by a stable key so an item
/// keeps its color between launches.
enum CoverColor {
    private static let covers: [Color] = [
        Tokens.Ink.inkBlue, Tokens.Ink.inkRed, Tokens.Ink.inkGreen, Tokens.Ink.inkPurple,
        Tokens.Ink.inkOrange, Tokens.Ink.inkBrown, Tokens.Ink.inkPink, Tokens.Ink.inkOlive,
        Tokens.Ink.inkLightBlue,
    ]

    static func color(for key: String) -> Color {
        let sum = key.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return covers[sum % covers.count]
    }
}

extension EntryKind {
    var systemImage: String {
        switch self {
        case .folder: "folder"
        case .notebook: "book.closed"
        case .note: "doc.text"
        case .file: "doc"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .folder: "Folder"
        case .notebook: "Notebook"
        case .note: "Markdown note"
        case .file: "File"
        }
    }
}

/// "12 items", when it was last opened or edited, or the size, under a
/// tile's name.
struct EntryMeta: View {
    let entry: LibraryEntry

    var body: some View {
        switch entry.kind {
        case .folder:
            Text("\(entry.childCount) items")
        case .file:
            Text(Int64(entry.size), format: .byteCount(style: .file))
        case .note, .notebook:
            ActivityText(entry: entry)
        }
    }
}

/// When an item was last opened or edited here, as "now" or "3 minutes ago":
/// the same time and wording as the Recent strip (`RecentActivity.date(for:)`),
/// so a tile, a row and the strip never disagree. The time is read again
/// whenever an item is opened or edited and every half minute, so the label
/// does not keep its first rendering.
struct ActivityText: View {
    let entry: LibraryEntry

    @Environment(\.locale) private var locale
    @State private var activityRevision = 0

    var body: some View {
        TimelineView(.periodic(from: ShellClock.start, by: 30)) { context in
            // Read in here so a tick or a change of activity relabels it.
            let _ = activityRevision
            Text(verbatim: Self.label(for: entry, now: context.date, locale: locale))
        }
        .onReceive(NotificationCenter.default.publisher(for: RecentActivity.changedNotification).receive(on: RunLoop.main)) { _ in
            activityRevision += 1
        }
    }

    static func label(for entry: LibraryEntry, now: Date, locale: Locale, defaults: UserDefaults = .standard) -> String {
        RecentTile.relative(RecentActivity.date(for: entry, defaults: defaults), to: now, locale: locale)
    }
}

/// One grid tile.
struct EntryTile: View {
    let entry: LibraryEntry
    var isDropTarget = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            EntryTileArt(entry: entry, isDropTarget: isDropTarget)
                .aspectRatio(0.75, contentMode: .fit)
                .inkOpenSource(entry.path)
                .overlay(alignment: .topTrailing) {
                    if entry.encrypted { EncryptedBadge(locked: entry.locked).padding(Tokens.Spacing.s2) }
                }
                .overlay(alignment: .topLeading) {
                    if entry.pinned { PinBadge().padding(Tokens.Spacing.s2) }
                }
                .padding(.bottom, Tokens.Spacing.s1)

            Text(verbatim: entry.shownName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(wrappingAtLargeSizes: 2)
            EntryMeta(entry: entry)
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(entry.kind.title))
    }
}

/// What a grid tile shows for an item: the notebook's cover or first page, a note's paper card, a folder or a file,
/// filling the space it is given. Shared by the tile and the Lumen tile (LumenFlags.library).
struct EntryTileArt: View {
    let entry: LibraryEntry
    var isDropTarget = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            switch entry.kind {
            case .notebook where entry.encrypted:
                // No cover colour from the notebook: just the lock (SYN-23).
                coverShape.fill(colors.accentContainer)
                    .overlay {
                        Image(systemName: entry.locked ? "lock.shield.fill" : "lock.fill")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(colors.onAccentContainer)
                    }
            case .notebook where entry.path == StarterContent.path:
                // The sample shows its first page (flow 1, Q-UI-14).
                SamplePageArt(entry: entry)
            case .notebook where entry.cover != nil:
                NotebookCoverArt(entry: entry)
            case .notebook:
                coverShape.fill(CoverColor.color(for: entry.notebookID ?? entry.path))
                    .overlay(alignment: .topLeading) { CoverLabel(title: entry.shownName) }
            case .note:
                NoteCard(entry: entry)
            case .folder:
                FolderTileArt(entry: entry, isTarget: isDropTarget)
            case .file:
                FileArt(entry: entry)
            }
        }
    }
}

/// A Markdown note as a paper card with its title and first lines.
private struct NoteCard: View {
    let entry: LibraryEntry

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var lines: [String] = []
    @State private var tags: [String] = []

    var body: some View {
        RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
            .fill(colors.surfaceRaised)
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .strokeBorder(colors.outline, lineWidth: 1)
            )
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Text(verbatim: entry.shownName)
                        .font(.reading(.subheadline, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(2)
                    if entry.encrypted {
                        // No preview: the text stays encrypted (SYN-23).
                        Label(EL.tr("Encrypted"), systemImage: "lock.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    // The page's first lines drawn small, as a picture of the page (HIG: 11 pt is the smallest text):
                    // art, not text to read, so VoiceOver skips them; the name says what the card is.
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(verbatim: line)
                            .font(.system(size: 10))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .lineLimit(3)
                            .accessibilityHidden(true)
                    }
                    if !tags.isEmpty {
                        Text(verbatim: tags.joined(separator: " "))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(colors.accent)
                            .lineLimit(wrappingAtLargeSizes: 1)
                    }
                }
                .padding(Tokens.Spacing.s3)
            }
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
            .task(id: "\(entry.path)#\(entry.modifiedMs)") {
                guard let backend = store.backend, !entry.encrypted else {
                    lines = []
                    tags = []
                    return
                }
                let path = entry.path
                let text = await Task.detached(priority: .utility) { backend.preview(of: path) }.value ?? ""
                // Lumen (LumenFlags.library): a template's {{tokens}} are left out of the picture of the page.
                lines = LumenFlags.shared.library
                    ? LumenPreview.withoutTemplateTokens(MarkdownPreview.lines(text, count: 8, title: entry.name), count: 3)
                    : MarkdownPreview.lines(text, count: 3, title: entry.name)
                tags = MarkdownPreview.tags(text, count: 2)
            }
    }
}

/// The kind on a paper tile ("PDF", "EPUB", "Sample"), bottom trailing, in
/// the prototype's quiet chip: sunken surface, muted text.
struct TileKindLabel: View {
    let text: String

    @Environment(\.inkColors) private var colors

    var body: some View {
        Text(verbatim: text)
            .font(.caption2.weight(.semibold))
            .tracking(0.3)
            .foregroundStyle(colors.onSurfaceMuted)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(colors.surfaceSunken))
            .padding(Tokens.Spacing.s2)
    }
}

/// A plain notebook cover carries its title on a white label near the top, as
/// on a paper notebook (flow 1).
private struct CoverLabel: View {
    let title: String

    var body: some View {
        Text(verbatim: title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Tokens.Ink.inkBlack)
            .lineLimit(2)
            .padding(.horizontal, Tokens.Spacing.s2)
            .padding(.vertical, Tokens.Spacing.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(Color.white.opacity(0.92))) // ink-content: the label sits on the page's white paper, under the page's black ink
            .padding(.leading, Tokens.Spacing.s6)
            .padding(.trailing, Tokens.Spacing.s4)
            .padding(.top, Tokens.Spacing.s6)
            .accessibilityHidden(true)
    }
}

/// The sample notebook's tile: its first page, drawn from the page's saved
/// preview on the page color, with "Sample" on it.
struct SamplePageArt: View {
    let entry: LibraryEntry

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var image: UIImage?

    var body: some View {
        RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
            .fill(colors.page)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFit()
                }
            }
            .overlay(alignment: .bottomTrailing) { TileKindLabel(text: L10n.tr("Sample")) }
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
            .task(id: "\(entry.path)#\(entry.modifiedMs)") {
                guard let folder = store.backend?.fileURL(for: entry.path) else { return }
                image = await Task.detached(priority: .utility) { Self.firstPage(in: folder) }.value
            }
    }

    /// The first page of `book.json` from its SVG preview, without a page color
    /// (the tile's own shows through, so the dark theme's Tinted pages work too).
    private static func firstPage(in folder: URL) -> UIImage? {
        struct Book: Decodable {
            struct Page: Decodable { let id: String; let order: String }
            let pages: [Page]
        }
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("book.json")),
              let book = try? JSONDecoder().decode(Book.self, from: data),
              let first = book.pages.min(by: { $0.order < $1.order }),
              let text = try? String(contentsOf: folder.appendingPathComponent(first.id + ".svg"), encoding: .utf8),
              let svg = SVGImage(text.replacingOccurrences(of: ##"<rect width="[^"]*" height="[^"]*" fill="#FFFFFF"/>"##, with: "", options: .regularExpression))
        else { return nil }
        let size = CGSize(width: 300, height: 300 * svg.viewBox.height / max(svg.viewBox.width, 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let scale = size.width / max(svg.viewBox.width, 1)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            svg.draw(in: context.cgContext, rect: CGRect(origin: .zero, size: size))
            // The typed and handwritten lines are text in the preview, which SVGImage leaves out.
            for line in texts(in: text) {
                let font = (line.family == "cursive"
                    ? UIFont(name: line.bold ? "Caveat-SemiBold" : "Caveat-Medium", size: line.size * scale)
                    : UIFont(descriptor: UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body).withDesign(.serif)
                        ?? UIFontDescriptor(), size: line.size * scale))
                    ?? .systemFont(ofSize: line.size * scale)
                let paragraph = NSMutableParagraphStyle()
                paragraph.baseWritingDirection = line.rightToLeft ? .rightToLeft : .leftToRight
                let string = NSAttributedString(string: line.text, attributes: [
                    .font: font, .foregroundColor: line.color, .paragraphStyle: paragraph
                ])
                string.draw(at: CGPoint(x: line.left(scale: scale, width: string.size().width), y: line.y * scale - font.ascender))
            }
        }
    }

    struct TextLine {
        var x: CGFloat, y: CGFloat, size: CGFloat
        var family: String, bold: Bool, color: UIColor, text: String
        var rightToLeft: Bool

        // SVG anchors the start of the line. UIKit draws from its left edge in either direction.
        func left(scale: CGFloat, width: CGFloat) -> CGFloat {
            x * scale - (rightToLeft ? width : 0)
        }
    }

    /// "#RRGGBB" as a color; the ink black without one.
    private static func color(_ hex: String?) -> UIColor {
        guard let hex, hex.hasPrefix("#"), hex.count == 7, let value = UInt32(hex.dropFirst(), radix: 16) else { return .black }
        return UIColor(red: CGFloat(value >> 16 & 0xFF) / 255, // ink-content: a text color the page preview itself stores
                        green: CGFloat(value >> 8 & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    /// The `<text>` elements of a page preview, with their place, size and face.
    static func texts(in svg: String) -> [TextLine] {
        guard let element = try? NSRegularExpression(pattern: #"<text ([^>]*)>([^<]*)</text>"#) else { return [] }
        let source = svg as NSString
        return element.matches(in: svg, range: NSRange(location: 0, length: source.length)).compactMap { match in
            let attributes = source.substring(with: match.range(at: 1))
            func value(_ name: String) -> String? {
                guard let range = attributes.range(of: name + "=\"[^\"]*\"", options: .regularExpression) else { return nil }
                return String(attributes[range].dropFirst(name.count + 2).dropLast())
            }
            guard let x = value("x").flatMap(Double.init), let y = value("y").flatMap(Double.init) else { return nil }
            let text = source.substring(with: match.range(at: 2))
                .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&lt;", with: "<")
                .replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&quot;", with: "\"")
            return TextLine(
                x: x, y: y, size: value("font-size").flatMap(Double.init) ?? 15,
                family: value("font-family") ?? "serif", bold: (value("font-weight").flatMap(Int.init) ?? 400) >= 600,
                color: color(value("fill")), text: text, rightToLeft: value("direction") == "rtl"
            )
        }
    }
}

private struct FileArt: View {
    let entry: LibraryEntry

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var thumbnail: UIImage?

    /// A book under the Lumen ePub look (LumenFlags.epub): its cover as a book, with no file-type label over it.
    private var isLumenBook: Bool { LumenEpub.isOn && entry.fileExtension.lowercased() == "epub" }

    var body: some View {
        RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
            .fill(colors.surfaceRaised)
            .overlay {
                if isLumenBook {
                    LumenEpubCover(title: LumenEpub.coverTitle(entry.shownName), cover: thumbnail)
                } else if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: entry.isImage ? "photo" : "doc")
                        .font(.system(size: 36))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !entry.fileExtension.isEmpty, !isLumenBook {
                    TileKindLabel(text: entry.fileExtension.uppercased())
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
            // A wide first page fills past the tile; keep taps inside the tile.
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .strokeBorder(colors.outline, lineWidth: 1)
            )
            .task(id: entry.path) {
                if !entry.isImage, let url = store.backend?.fileURL(for: entry.path), DocumentThumbnails.handles(url) {
                    let library = store.backend as? DocumentLibrary, path = entry.path
                    thumbnail = await DocumentThumbnails.thumbnail(for: url, modified: entry.modified) {
                        library?.epubCover(path)
                    }
                    return
                }
                guard entry.isImage, let url = store.backend?.fileURL(for: entry.path) else { return }
                thumbnail = await Task.detached(priority: .utility) {
                    UIImage(contentsOfFile: url.path(percentEncoded: false))?
                        .preparingThumbnail(of: CGSize(width: 360, height: 480))
                }.value
            }
    }
}

/// One row of the list view: icon, name, kind, when it was last opened or
/// edited ("5 minutes ago", like the Recent strip) and size.
struct EntryRow: View {
    let entry: LibraryEntry
    var isDropTarget = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Group {
                if entry.kind == .folder {
                    FolderGlyph(entry: entry, filled: isDropTarget, fallback: colors.accent)
                } else {
                    Image(systemName: entry.kind.systemImage)
                        .foregroundStyle(entry.kind == .notebook ? notebookTint : colors.accent)
                }
            }
            .font(.body)
            .frame(width: 28)
            .inkOpenSource(entry.path)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Tokens.Spacing.s1) {
                    Text(verbatim: entry.shownName)
                        .font(.body)
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(wrappingAtLargeSizes: 1)
                    if entry.encrypted {
                        Image(systemName: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityLabel(Text(verbatim: EL.tr("Encrypted")))
                    }
                    if entry.pinned {
                        Image(systemName: "pin.fill")
                            .font(.caption)
                            .foregroundStyle(colors.accent)
                            .accessibilityLabel(Text(verbatim: LK.tr("Pinned")))
                    }
                }
                HStack(spacing: Tokens.Spacing.s1) {
                    Text(entry.kind.title)
                    Text(verbatim: "·")
                    ActivityText(entry: entry)
                    if entry.kind == .note || entry.kind == .file {
                        Text(verbatim: "·")
                        Text(Int64(entry.size), format: .byteCount(style: .file))
                    }
                    if entry.kind == .folder {
                        Text(verbatim: "·")
                        Text("\(entry.childCount) items")
                    }
                }
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(wrappingAtLargeSizes: 1)
            }
            Spacer(minLength: 0)
            if entry.kind == .folder {
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .frame(minHeight: Tokens.Size.hitTarget)
        .contentShape(Rectangle())
        .background(isDropTarget ? colors.accentContainer : Color.clear)
        .accessibilityElement(children: .combine)
    }

    /// A built-in cover's color, or the notebook's plain cover color.
    private var notebookTint: Color {
        if case .builtin(let id) = entry.notebookCover, let cover = BuiltinCoverInfo.known.first(where: { $0.id == id }) {
            return cover.swatch
        }
        return CoverColor.color(for: entry.notebookID ?? entry.path)
    }
}

/// The small tile of the Recent strip on the library home.
struct RecentTile: View {
    let entry: LibraryEntry

    @Environment(\.inkColors) private var colors
    /// Grows with the text size, so a title's words are not broken in the
    /// middle at the largest sizes.
    @ScaledMetric(relativeTo: .subheadline) private var width: CGFloat = 236

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Group {
                if entry.kind == .notebook {
                    coverShape.fill(CoverColor.color(for: entry.notebookID ?? entry.path))
                } else {
                    // Flow 1: other kinds as a sheet of paper.
                    RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                        .fill(colors.page)
                        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(colors.outline))
                        .overlay(Image(systemName: entry.kind.systemImage).foregroundStyle(colors.onSurfaceMuted))
                }
            }
            .frame(width: 44, height: 58)
            .inkOpenSource(entry.path)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Tokens.Spacing.s1) {
                    Text(verbatim: entry.shownName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(wrappingAtLargeSizes: 1)
                    if entry.encrypted {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityLabel(Text(verbatim: EL.tr("Encrypted")))
                    }
                }
                // When it was opened or edited here, not the file's date (item
                // C2); the same label as the tiles and rows.
                ActivityText(entry: entry)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        // Never wider than most of the shelf: at the accessibility sizes a 440 pt tile was wider than an iPhone.
        .containerRelativeFrame(.horizontal) { length, _ in min(max(width, 236), 440, length * 0.85) }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(colors.surfaceRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colors.outline, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    /// "now", "3 minutes ago", in the app's language.
    static func relative(_ date: Date, to now: Date, locale: Locale) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        formatter.locale = locale
        return formatter.localizedString(for: min(date, now), relativeTo: now)
    }
}

/// The small lock on the tile of an encrypted note or folder (SYN-23).
struct EncryptedBadge: View {
    /// M9: a locked notebook, which asks for Face ID each time (PAG-25).
    var locked = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        Image(systemName: locked ? "lock.shield.fill" : "lock.fill")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(colors.onAccentContainer)
            .frame(width: 24, height: 24)
            .background(Circle().fill(colors.accentContainer))
            .accessibilityLabel(Text(verbatim: locked ? EL.tr("Locked notebook") : EL.tr("Encrypted")))
    }
}

/// The dark toast at the bottom centre (design/app-frame.md).
struct ToastBar: View {
    let toast: LibraryToast
    let onDismiss: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Text(verbatim: toast.message)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: LumenExtras.isOn)
            if let title = toast.actionTitle, let action = toast.action {
                InkTapArea {
                    action()
                    onDismiss()
                } label: {
                    Text(verbatim: title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LumenToastLook.action(colors, classic: ToastTokens.action(colors)))
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("toast.action")
            }
        }
        .foregroundStyle(colors.surface)
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .lumenToastFrame()
        .background(Capsule().fill(colors.onSurface))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.toast")
    }
}

/// The toast over its content, at the bottom of the content's safe area.
/// A view of its own, so it updates wherever it is placed (inside a tab or
/// a safe area inset too).
private struct LibraryToastHost: View {
    let store: LibraryStore

    var body: some View {
        if let toast = store.toast {
            ToastBar(toast: toast) { store.toast = nil }
                .padding(.bottom, Tokens.Spacing.s6)
                .transition(.inkSlide(.bottom, Tokens.Motion.toast))
                .task(id: toast.id) {
                    // Several screens can host the toast (each tab, an editor);
                    // one that goes away cancels its wait and leaves the toast.
                    // A plain toast 4 s, one with Undo or Reopen 10 s (flow 13), then as long as the pen is down.
                    let hold = InkToast.hold(hasAction: toast.action != nil)
                    guard (try? await Task.sleep(for: .seconds(hold))) != nil else { return }
                    await InkMotion.penLifted()
                    guard !Task.isCancelled else { return }
                    if store.toast?.id == toast.id {
                        withInkExit(Tokens.Motion.toast) { store.toast = nil }
                    }
                }
        }
    }
}

extension View {
    /// Shows the library store's toast at the bottom; it goes after 10 s
    /// (the Undo window of ORG-03 and ORG-05).
    func libraryToast(_ store: LibraryStore) -> some View {
        overlay(alignment: .bottom) {
            LibraryToastHost(store: store)
                .clearOfFold()
        }
    }
}
