// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The gallery's group 4 sections (Lists and collections), each with its own live state.

struct InkGalleryListRows: View {
    @State private var current = "chemistry"
    @State private var opened = "none"
    @State private var model = InkListModelState.State.get

    @Environment(\.inkColors) private var colors

    var body: some View {
        List {
            ForEach([("chemistry", "Organic chemistry", "Yesterday · 24 pages"), ("lab", "Physics lab", "Monday · 6 pages")], id: \.0) { item in
                Button { current = item.0; opened = item.0 } label: {
                    InkListRow(Text(verbatim: item.1), systemImage: "book.closed", meta: Text(verbatim: item.2),
                               isSelected: current == item.0, minHeight: 64) {
                        InkListMore(Text("More")) { Button("Rename") {} ; Button("Move") {} }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("gallery.list.\(item.0)")
                .accessibilityAddTraits(current == item.0 ? .isSelected : [])
                .listRowBackground(InkListRowBackground(isSelected: current == item.0))
            }
            InkListRow(Text("Semester 2"), systemImage: "folder", dot: (Color(red: 0.16, green: 0.62, blue: 0.29), Text("green"))) {
                InkListCount(Text(verbatim: "12"))
            }
            .accessibilityIdentifier("gallery.list.folder")
            InkListRow(Text("Whisper medium"), systemImage: "waveform", meta: Text("1.5 GB · speech to text")) {
                InkListModelState(model, getLabel: Text("Get"), inUseLabel: Text("In use")) { model = .downloading(0.62) }
            }
            InkListRow(Text("Undo"), systemImage: "arrow.uturn.backward") { InkListKeys(["⌘", "Z"]) }
            Text("Opened \(opened)").font(.caption).accessibilityIdentifier("gallery.list.opened")
        }
        .listStyle(.plain)
        .scrollDisabled(true)
        .frame(height: 420)
    }
}

struct InkGallerySettingsRows: View {
    @State private var lockAfter = "Immediately"
    @State private var choosing = false
    @State private var faceID = true
    @State private var restored = 0

    var body: some View {
        Form {
            Section {
                if choosing {
                    ForEach(["Immediately", "After 1 minute", "After 15 minutes"], id: \.self) { choice in
                        InkSettingsChoiceRow(Text(verbatim: choice), isSelected: lockAfter == choice) { lockAfter = choice; choosing = false }
                            .accessibilityIdentifier("gallery.settings.choice.\(choice)")
                    }
                } else {
                    InkSettingsValueRow(Text("Lock after"), value: Text(verbatim: lockAfter), systemImage: "lock") { choosing = true }
                        .accessibilityIdentifier("gallery.settings.lockAfter")
                    InkSettingsSwitchRow(Text("Use Face ID"), hint: Text("Opens locked notebooks"), systemImage: "faceid", isOn: $faceID)
                        .accessibilityIdentifier("gallery.settings.faceID")
                    InkSettingsValueRow(Text("Lock after"), value: Text("Off"), hint: Text("Turn on App lock first")) {}.disabled(true)
                }
            } header: {
                InkSettingsHeader(Text("Privacy"), where: .thisDevice, placeLabel: Text("This device only"))
            }
            Section {
                InkSettingsRestoreRow(Text("Restore privacy defaults")) { restored += 1 }
                    .accessibilityIdentifier("gallery.settings.restore")
            }
            Text("Restored \(restored)").font(.caption).accessibilityIdentifier("gallery.settings.restored")
        }
        .scrollDisabled(true)
        .frame(height: 440)
    }
}

struct InkGalleryTiles: View {
    @State private var selecting = false
    @State private var chosen: Set<String> = []
    @State private var opened = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Toggle("Select", isOn: $selecting).toggleStyle(.inkSwitch).accessibilityIdentifier("gallery.tiles.select")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: Tokens.Spacing.s4)], spacing: Tokens.Spacing.s4) {
                tile("chemistry", Text(verbatim: "Organic chemistry"), Text("Synced · 24 pages"), "checkmark.icloud", badge: .pinned("Pinned")) {
                    InkColorCover(Color(red: 0.84, green: 0.16, blue: 0.16), title: Text(verbatim: "Organic chemistry"))
                }
                tile("journal", Text(verbatim: "Journal"), Text("Locked"), "lock", badge: .locked("Locked")) {
                    InkColorCover(Color(red: 0.12, green: 0.37, blue: 0.75))
                }
                tile("physics", Text(verbatim: "Physics"), Text("12 items"), "folder", kindWord: Text("folder")) {
                    InkFolderCover(Color(red: 0.16, green: 0.62, blue: 0.29), systemImage: "atom")
                }
                InkNewNotebookTile(Text("Write your first page")) { opened = "new" }
                    .accessibilityIdentifier("gallery.tile.new")
            }
            Text("Opened \(opened), chosen \(chosen.count)").font(.caption).accessibilityIdentifier("gallery.tiles.log")
        }
    }

    private func tile(_ id: String, _ title: Text, _ status: Text, _ image: String, kindWord: Text = Text("notebook"), badge: InkTileBadge? = nil,
                      @ViewBuilder cover: () -> some View) -> some View {
        InkNotebookTile(title, kindWord: kindWord, status: status, statusImage: image, badge: badge,
                        selection: selecting ? chosen.contains(id) : nil, moreLabel: Text("More"),
                        action: {
                            if selecting { if chosen.contains(id) { chosen.remove(id) } else { chosen.insert(id) } } else { opened = id }
                        }, cover: cover) {
            Button("Rename") {}
            Button("Delete", role: .destructive) {}
        }
        .accessibilityIdentifier("gallery.tile.\(id)")
    }
}

struct InkGalleryCoverPicker: View {
    @State private var cover = "green"
    @State private var photos = 0

    private let covers: [(String, String, Color)] = [
        ("green", "Green", Color(red: 0.16, green: 0.62, blue: 0.29)), ("red", "Red", Color(red: 0.84, green: 0.16, blue: 0.16)),
        ("yellow", "Yellow", Color(red: 1, green: 0.88, blue: 0.3)), ("gray", "Gray", Color(white: 0.42)),
        ("kraft", "Kraft", Color(red: 0.8, green: 0.66, blue: 0.45)),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkColorCover(covers.first { $0.0 == cover }?.2 ?? .gray, title: Text(verbatim: "Organic chemistry"))
                .aspectRatio(3 / 4, contentMode: .fit).frame(width: 96).clipShape(RoundedRectangle(cornerRadius: 6))
                .accessibilityHidden(true)
            InkCoverPicker(
                selection: $cover,
                covers: covers.map { item in InkLookChoice(item.0, name: Text(verbatim: item.1)) { InkColorCover(item.2) } },
                kindWord: Text("cover"), position: { Text("\($0) of \($1)") },
                photoLabel: Text("Own photo"), onPhoto: { photos += 1 }
            )
            .accessibilityIdentifier("gallery.coverPicker")
            Text("Cover \(cover), photos \(photos)").font(.caption).accessibilityIdentifier("gallery.coverPicker.log")
        }
    }
}

struct InkGalleryFolderLook: View {
    @State private var color = "blue"
    @State private var symbol = "folder"

    private let colors: [(String, String, Color)] = [
        ("blue", "Blue", Color(red: 0.12, green: 0.37, blue: 0.75)), ("green", "Green", Color(red: 0.16, green: 0.62, blue: 0.29)),
        ("red", "Red", Color(red: 0.84, green: 0.16, blue: 0.16)), ("orange", "Orange", Color(red: 0.94, green: 0.5, blue: 0.1)),
        ("purple", "Purple", Color(red: 0.48, green: 0.25, blue: 0.72)), ("gray", "Gray", Color(white: 0.42)),
    ]
    private let symbols: [(String, String)] = [("folder", "Folder"), ("atom", "Atom"), ("flask", "Flask"), ("function", "Maths"), ("book", "Book")]

    var body: some View {
        let chosen = colors.first { $0.0 == color } ?? colors[0]
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkFolderPreview(Text(verbatim: "Physics"), color: chosen.2, systemImage: symbol,
                             spoken: Text("Physics folder, \(chosen.1), \(symbols.first { $0.0 == symbol }?.1 ?? "")"))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("gallery.folderLook.preview")
            InkFolderLookPicker(
                color: $color, symbol: $symbol,
                colors: colors.map { item in InkLookChoice(item.0, name: Text(verbatim: item.1)) { item.2 } },
                symbols: symbols.map { (systemImage: $0.0, name: Text(verbatim: $0.1)) },
                colorLabel: Text("Color"), symbolLabel: Text("Symbol"), position: { Text("\($0) of \($1)") }
            )
        }
    }
}
