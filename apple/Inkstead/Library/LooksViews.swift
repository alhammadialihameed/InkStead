// SPDX-License-Identifier: GPL-3.0-or-later

import PhotosUI
import SwiftUI
import UIKit

// Folder colors and symbols, notebook covers and pinned items (M9): the
// art on tiles and rows, the two sheets that change them, and Pinned on the
// library home and in the sidebar. The core keeps the choices in the
// library's manifest, so they sync with it.

/// A sheet for an item's looks.
enum LooksSheet: Identifiable {
    case folder(LibraryEntry)
    case cover(LibraryEntry)

    var id: String {
        switch self {
        case .folder(let entry): "folder:" + entry.path
        case .cover(let entry): "cover:" + entry.path
        }
    }
}

extension LibraryStore {
    func togglePin(_ entry: LibraryEntry) {
        perform { try $0.setPinned(entry.path, pinned: !entry.pinned) }
    }

    @discardableResult
    func setFolderColor(_ entry: LibraryEntry, _ color: FolderColor?) -> LibraryEntry? {
        perform { try $0.setFolderColor(entry.path, color: color?.rawValue) }
    }

    @discardableResult
    func setFolderSymbol(_ entry: LibraryEntry, _ symbol: FolderSymbol?) -> LibraryEntry? {
        perform { try $0.setFolderSymbol(entry.path, symbol: symbol?.rawValue) }
    }

    @discardableResult
    func setNotebookCover(_ entry: LibraryEntry, _ cover: String?) -> LibraryEntry? {
        perform { try $0.setNotebookCover(entry.path, cover: cover) }
    }

    /// A picture from Photos, scaled down to 1200 px on its long side.
    func setNotebookCoverImage(_ entry: LibraryEntry, data: Data) async -> LibraryEntry? {
        guard let backend else { return nil }
        let path = entry.path
        let result = await Task.detached(priority: .userInitiated) { () -> Result<LibraryEntry, Error> in
            guard let jpeg = CoverPicture.jpeg(from: data) else { return .failure(CoverPicture.Unreadable()) }
            return Result { try backend.setNotebookCoverImage(path, data: jpeg, ext: "jpg") }
        }.value
        switch result {
        case .success(let updated):
            changed()
            return updated
        case .failure:
            show(LK.tr("This picture can't be used as a cover."))
            return nil
        }
    }
}

enum CoverPicture {
    struct Unreadable: Error {}

    static func jpeg(from data: Data, longSide: CGFloat = 1200) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let scale = min(1, longSide / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let scaled = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return scaled.jpegData(compressionQuality: 0.85)
    }
}

// MARK: - Art

/// A folder icon for rows, the sidebar and the folder picker: the folder's
/// symbol if it has one, in its color.
struct FolderGlyph: View {
    let entry: LibraryEntry
    var filled = false
    var fallback: Color

    var body: some View {
        Image(systemName: entry.folderSymbol?.systemImage ?? (filled ? "folder.fill" : "folder"))
            .foregroundStyle(entry.folderColor?.color ?? fallback)
    }
}

/// The large folder of a grid tile, in the folder's color with its symbol.
struct FolderTileArt: View {
    let entry: LibraryEntry
    var isTarget = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        let tint = entry.folderColor?.color
        RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
            .fill(isTarget ? colors.accentContainer : (tint?.opacity(0.15) ?? colors.surfaceSunken))
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .strokeBorder(isTarget ? colors.accent : (tint?.opacity(0.6) ?? colors.outline), lineWidth: isTarget ? 2 : 1)
            )
            .overlay {
                ZStack {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(isTarget ? colors.accent : (tint ?? colors.onSurfaceMuted.opacity(0.6)))
                    if let symbol = entry.folderSymbol {
                        Image(systemName: symbol.systemImage)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .offset(y: 3)
                    }
                }
                .accessibilityHidden(true)
            }
    }
}

/// Covers drawn by the core, kept while the app runs.
@MainActor
enum CoverCache {
    private static let cache = NSCache<NSString, UIImage>()

    static func key(_ entry: LibraryEntry, width: Int) -> String {
        "\(entry.path)|\(entry.cover ?? "")|\(entry.modifiedMs)|\(width)"
    }

    static func image(_ key: String) -> UIImage? { cache.object(forKey: key as NSString) }
    static func store(_ image: UIImage, _ key: String) { cache.setObject(image, forKey: key as NSString) }
}

/// A notebook's cover: the picture the core draws for it, or the plain
/// cover color while there is none.
struct NotebookCoverArt: View {
    let entry: LibraryEntry
    var widthPx = 360

    @Environment(LibraryStore.self) private var store
    @State private var image: UIImage?

    var body: some View {
        coverShape
            .fill(fallback)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipShape(coverShape)
            .contentShape(coverShape)
            .task(id: CoverCache.key(entry, width: widthPx)) { await load() }
    }

    private var fallback: Color {
        if case .builtin(let id) = entry.notebookCover,
           let cover = BuiltinCoverInfo.known.first(where: { $0.id == id }) {
            return cover.swatch
        }
        return CoverColor.color(for: entry.notebookID ?? entry.path)
    }

    private func load() async {
        guard entry.notebookCover != nil, !entry.encrypted, let backend = store.backend else {
            image = nil
            return
        }
        let key = CoverCache.key(entry, width: widthPx)
        if let cached = CoverCache.image(key) {
            image = cached
            return
        }
        let path = entry.path, width = widthPx
        let loaded = await Task.detached(priority: .utility) { () -> UIImage? in
            backend.notebookCover(path, widthPx: width).flatMap(UIImage.init(data:))
        }.value
        if let loaded { CoverCache.store(loaded, key) }
        image = loaded
    }
}

/// The pin on a pinned tile.
struct PinBadge: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        Image(systemName: "pin.fill")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(colors.accent)
            .padding(6)
            .background(Circle().fill(colors.surfaceRaised))
            .overlay(Circle().strokeBorder(colors.outline, lineWidth: 0.5))
            .accessibilityLabel(Text(verbatim: LK.tr("Pinned")))
    }
}

// MARK: - Menu

/// "Pin", "Color and symbol…" and "Cover…" for an item's menu.
struct LooksMenuItems: View {
    let entry: LibraryEntry

    @Environment(LibraryStore.self) private var store

    var body: some View {
        Button { store.togglePin(entry) } label: {
            Label(LK.tr(entry.pinned ? "Unpin" : "Pin"), systemImage: entry.pinned ? "pin.slash" : "pin")
        }
        .accessibilityIdentifier("item.pin")
        if entry.kind == .folder {
            Button { store.looksSheet = .folder(entry) } label: {
                Label(LK.tr("Color and symbol…"), systemImage: "paintpalette")
            }
            .accessibilityIdentifier("item.folderLook")
        }
        if entry.kind == .notebook, !entry.encrypted {
            Button { store.looksSheet = .cover(entry) } label: {
                Label(LK.tr("Cover…"), systemImage: "photo.on.rectangle")
            }
            .accessibilityIdentifier("item.cover")
        }
    }
}

/// Unpin as a screen reader action on the pinned items (UI-20 item 4).
struct PinAction: ViewModifier {
    let entry: LibraryEntry

    @Environment(LibraryStore.self) private var store

    func body(content: Content) -> some View {
        content.accessibilityAction(named: Text(verbatim: LK.tr(entry.pinned ? "Unpin" : "Pin"))) { store.togglePin(entry) }
    }
}

// MARK: - Sheets

private struct LooksSheetHost: ViewModifier {
    @Bindable var store: LibraryStore

    func body(content: Content) -> some View {
        content.sheet(item: $store.looksSheet) { sheet in
            Group {
                switch sheet {
                case .folder(let entry): FolderLookSheet(entry: entry)
                case .cover(let entry): CoverSheet(entry: entry)
                }
            }
            .environment(store)
            .inkThemed()
        }
    }
}

extension View {
    func looksSheets(_ store: LibraryStore) -> some View {
        modifier(LooksSheetHost(store: store))
    }
}

/// "Color and symbol": a folder's color and symbol, applied at once.
struct FolderLookSheet: View {
    @State var entry: LibraryEntry

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    private let swatches = [GridItem(.adaptive(minimum: 44, maximum: 52), spacing: Tokens.Spacing.s3)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                    VStack(spacing: Tokens.Spacing.s2) {
                        FolderTileArt(entry: entry)
                            .frame(width: 120, height: 120)
                        Text(verbatim: entry.shownName)
                            .font(.headline)
                            .foregroundStyle(colors.onSurface)
                    }
                    .frame(maxWidth: .infinity)

                    section(LK.tr("Color")) {
                        LazyVGrid(columns: swatches, alignment: .leading, spacing: Tokens.Spacing.s3) {
                            noneSwatch(selected: entry.folderColor == nil) { apply(store.setFolderColor(entry, nil)) }
                            ForEach(FolderColor.allCases) { color in
                                Button { apply(store.setFolderColor(entry, color)) } label: {
                                    Circle()
                                        .fill(color.color)
                                        .frame(width: 40, height: 40)
                                        .overlay {
                                            if entry.folderColor == color {
                                                Image(systemName: "checkmark")
                                                    .font(.footnote.weight(.bold))
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                        .padding(2)
                                        .overlay(Circle().strokeBorder(entry.folderColor == color ? color.color : .clear, lineWidth: 2))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text(verbatim: color.title))
                                .accessibilityAddTraits(entry.folderColor == color ? .isSelected : [])
                                .accessibilityIdentifier("look.color.\(color.rawValue)")
                            }
                        }
                    }

                    section(LK.tr("Symbol")) {
                        LazyVGrid(columns: swatches, alignment: .leading, spacing: Tokens.Spacing.s3) {
                            noneSwatch(selected: entry.folderSymbol == nil) { apply(store.setFolderSymbol(entry, nil)) }
                            ForEach(FolderSymbol.allCases) { symbol in
                                let selected = entry.folderSymbol == symbol
                                Button { apply(store.setFolderSymbol(entry, symbol)) } label: {
                                    Image(systemName: symbol.systemImage)
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundStyle(selected ? colors.onAccentContainer : colors.onSurface)
                                        .frame(width: 44, height: 44)
                                        .background(
                                            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                                                .fill(selected ? colors.accentContainer : colors.surfaceSunken)
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text(verbatim: symbol.title))
                                .accessibilityAddTraits(selected ? .isSelected : [])
                                .accessibilityIdentifier("look.symbol.\(symbol.rawValue)")
                            }
                        }
                    }
                }
                .padding(Tokens.Spacing.s6)
            }
            .background(colors.surface)
            .navigationTitle(Text(verbatim: LK.tr("Color and symbol")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text(verbatim: LK.tr("Done")) }
                        .accessibilityIdentifier("look.done")
                }
            }
        }
    }

    private func apply(_ updated: LibraryEntry?) {
        if let updated { entry = updated }
    }

    private func noneSwatch(selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "circle.slash")
                .font(.system(size: 22))
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(width: 44, height: 44)
                .background(Circle().fill(selected ? colors.accentContainer : Color.clear))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: LK.tr("None")))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(verbatim: title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }
}

/// "Cover": a notebook's cover, applied at once.
struct CoverSheet: View {
    @State var entry: LibraryEntry

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var covers: [BuiltinCoverInfo] = []
    @State private var previews: [String: UIImage] = [:]
    @State private var picked: PhotosPickerItem?
    @State private var isSaving = false

    private let columns = [GridItem(.adaptive(minimum: 96, maximum: 120), spacing: Tokens.Spacing.s4, alignment: .top)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: Tokens.Spacing.s4) {
                        choice(LK.tr("Plain color"), selected: entry.cover == nil, id: "plain") {
                            coverShape.fill(CoverColor.color(for: entry.notebookID ?? entry.path))
                        } action: { apply(store.setNotebookCover(entry, nil)) }
                        choice(LK.tr("First page"), selected: entry.notebookCover == .firstPage, id: "page") {
                            if entry.notebookCover == .firstPage {
                                NotebookCoverArt(entry: entry, widthPx: 240)
                            } else {
                                coverShape.fill(colors.surfaceRaised)
                                    .overlay(coverShape.strokeBorder(colors.outline, lineWidth: 1))
                                    .overlay {
                                        Image(systemName: "doc.richtext")
                                            .font(.system(size: 26))
                                            .foregroundStyle(colors.onSurfaceMuted)
                                    }
                            }
                        } action: { apply(store.setNotebookCover(entry, NotebookCover.pageValue)) }
                        if case .image = entry.notebookCover {
                            choice(LK.tr("Picture"), selected: true, id: "picture") {
                                NotebookCoverArt(entry: entry, widthPx: 240)
                            } action: {}
                        }
                    }

                    Text(verbatim: LK.tr("Covers"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: Tokens.Spacing.s4) {
                        ForEach(covers) { cover in
                            choice(cover.title, selected: entry.notebookCover == .builtin(cover.id), id: cover.id) {
                                coverShape.fill(cover.swatch)
                                    .overlay {
                                        if let image = previews[cover.id] {
                                            Image(uiImage: image).resizable().scaledToFill()
                                        }
                                    }
                                    .clipShape(coverShape)
                            } action: { apply(store.setNotebookCover(entry, "builtin:" + cover.id)) }
                        }
                    }

                    PhotosPicker(selection: $picked, matching: .images) {
                        Label {
                            Text(verbatim: LK.tr("Choose a picture…"))
                        } icon: {
                            if isSaving { ProgressView() } else { Image(systemName: "photo") }
                        }
                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                    }
                    .buttonStyle(.bordered)
                    .disabled(isSaving)
                    .accessibilityIdentifier("cover.picture")
                }
                .padding(Tokens.Spacing.s6)
            }
            .background(colors.surface)
            .navigationTitle(Text(verbatim: LK.tr("Cover")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text(verbatim: LK.tr("Done")) }
                        .accessibilityIdentifier("cover.done")
                }
            }
            .task { await loadCovers() }
            .onChange(of: picked) { _, item in
                guard let item else { return }
                Task { await usePicture(item) }
            }
        }
    }

    private func choice(
        _ title: String, selected: Bool, id: String,
        @ViewBuilder art: () -> some View, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: Tokens.Spacing.s1) {
                art()
                    .aspectRatio(0.75, contentMode: .fit)
                    .overlay(alignment: .bottomTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title3)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, colors.accent)
                                .padding(Tokens.Spacing.s1)
                        }
                    }
                    .padding(3)
                    .overlay(
                        UnevenRoundedRectangle(
                            topLeadingRadius: Tokens.Radius.s + 3, bottomLeadingRadius: Tokens.Radius.s + 3,
                            bottomTrailingRadius: Tokens.Radius.m + 3, topTrailingRadius: Tokens.Radius.m + 3,
                            style: .continuous
                        )
                        .strokeBorder(selected ? colors.accent : .clear, lineWidth: 2)
                    )
                Text(verbatim: title)
                    .font(.caption)
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("cover.\(id)")
    }

    private func apply(_ updated: LibraryEntry?) {
        if let updated { entry = updated }
    }

    private func loadCovers() async {
        guard let backend = store.backend else { return }
        let result = await Task.detached(priority: .userInitiated) { () -> ([BuiltinCoverInfo], [String: UIImage]) in
            let covers = backend.builtinCovers()
            var images: [String: UIImage] = [:]
            for cover in covers {
                if let data = backend.builtinCoverPNG(cover.id, widthPx: 240), let image = UIImage(data: data) {
                    images[cover.id] = image
                }
            }
            return (covers, images)
        }.value
        covers = result.0
        previews = result.1
    }

    private func usePicture(_ item: PhotosPickerItem) async {
        isSaving = true
        defer {
            isSaving = false
            picked = nil
        }
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            store.show(LK.tr("This picture can't be used as a cover."))
            return
        }
        apply(await store.setNotebookCoverImage(entry, data: data))
    }
}

// MARK: - Pinned

/// Pinned items on the library home, above Recent.
struct PinnedStrip: View {
    let items: [LibraryEntry]
    let onOpen: (LibraryEntry) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(verbatim: LK.tr("Pinned"))
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Tokens.Spacing.s4) {
                    ForEach(items) { entry in
                        Button { onOpen(entry) } label: {
                            EntryTile(entry: entry)
                                .frame(width: 120)
                        }
                        .buttonStyle(.plain)
                        .contextMenu { LooksMenuItems(entry: entry) }
                        .modifier(PinAction(entry: entry))
                        .accessibilityIdentifier("pinned.item")
                    }
                }
            }
        }
    }
}

/// The sidebar's Pinned place: every pinned item, in the order they were
/// pinned.
struct PinnedScreen: View {
    @Environment(LibraryStore.self) private var store
    @Environment(LibraryNavigator.self) private var navigator
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var items: [LibraryEntry] = []
    @State private var isLoaded = false

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: PhoneLayout.tileMinimum(isCompact: sizeClass == .compact), maximum: 180), spacing: Tokens.Spacing.s6, alignment: .top)]
    }

    var body: some View {
        Group {
            if isLoaded, items.isEmpty {
                ContentUnavailableView {
                    Label(LibrarySection.pinned.title, systemImage: LibrarySection.pinned.systemImage)
                } description: {
                    Text(LibrarySection.pinned.placeholderMessage)
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: Tokens.Spacing.s6) {
                        ForEach(items) { entry in
                            Button { open(entry) } label: { EntryTile(entry: entry) }
                                .buttonStyle(.plain)
                                .contextMenu { LooksMenuItems(entry: entry) }
                                .modifier(PinAction(entry: entry))
                                .accessibilityIdentifier("pinned.item")
                        }
                    }
                    .padding(Tokens.Spacing.s6)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surface)
        .navigationTitle(LibrarySection.pinned.title)
        .task(id: store.revision) {
            guard let backend = store.backend else { return }
            items = await Task.detached(priority: .userInitiated) { (try? backend.pinnedItems()) ?? [] }.value
            isLoaded = true
        }
    }

    private func open(_ entry: LibraryEntry) {
        if entry.kind == .folder {
            navigator.push(.folder(entry.path))
        } else {
            store.open(entry, from: L10n.tr("Pinned"))
        }
    }
}
