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
            // The theme's surface behind it, as the rows above: without it the list's own row fill showed through,
            // light under the dark theme's text (the iPad audit: "Semester 2" and its count failed contrast in dark).
            .listRowBackground(InkListRowBackground(isSelected: false))
            InkListRow(Text("Whisper medium"), systemImage: "waveform", meta: Text("1.5 GB · speech to text")) {
                InkListModelState(model, getLabel: Text("Get"), inUseLabel: Text("In use")) { model = .downloading(0.62) }
            }
            .listRowBackground(InkListRowBackground(isSelected: false))
            InkListRow(Text("Undo"), systemImage: "arrow.uturn.backward") { InkListKeys(["⌘", "Z"]) }
                .listRowBackground(InkListRowBackground(isSelected: false))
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

    @Environment(\.inkColors) private var colors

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
            .listRowBackground(colors.surfaceRaised)
            Section {
                InkSettingsRestoreRow(Text("Restore privacy defaults")) { restored += 1 }
                    .accessibilityIdentifier("gallery.settings.restore")
            }
            .listRowBackground(colors.surfaceRaised)
            Text("Restored \(restored)").font(.caption).accessibilityIdentifier("gallery.settings.restored")
                .listRowBackground(colors.surface)
        }
        // The theme's own surfaces, not the system's grouped ones: the gallery switches themes without switching the
        // system's light or dark (that switch, on every theme change, went with two app terminations in the iPad audit),
        // and a dark theme's light text sat on white rows.
        .scrollContentBackground(.hidden)
        .scrollDisabled(true)
        .frame(height: 440)
    }
}

struct InkGalleryTiles: View {
    @State private var selecting = false
    @State private var chosen: Set<String> = []
    @State private var opened = "none"
    // Fewer columns as the text grows, so titles keep their room (notebook-tile.json large_text).
    @ScaledMetric(relativeTo: .subheadline) private var tileWidth: CGFloat = 136

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Toggle("Select", isOn: $selecting).toggleStyle(.inkSwitch).accessibilityIdentifier("gallery.tiles.select")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: min(tileWidth, 320)), spacing: Tokens.Spacing.s4)], spacing: Tokens.Spacing.s4) {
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

struct InkGallerySearchResults: View {
    @State private var log = "none"
    @State private var playing = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkSearchResult(Text(verbatim: "Physics lab"), kindWord: Text("notebook"), meta: Text(verbatim: "Physics"), hitsLabel: Text("2 hits"),
                            systemImage: "book.closed", hits: [
                                InkSearchHit("p48", place: Text("Page 48"), snippet: "T = 1.79 s, so the period is", match: "period",
                                             kind: .handwriting(label: Text("Handwriting"), crop: nil)) { log = "page 48" },
                                InkSearchHit("rec", place: Text(verbatim: "Lecture 4 · 12:02"), snippet: "and the period of a pendulum", match: "period",
                                             kind: .spoken(playLabel: Text("Play from 12:02"), isPlaying: playing, progress: 0.3, available: true,
                                                           onPlay: { playing.toggle() })) { log = "recording" },
                            ]) { log = "card" }
                .accessibilityIdentifier("gallery.search.result")
            Text("Search \(log), playing \(playing ? "yes" : "no")").font(.caption).accessibilityIdentifier("gallery.search.log")
        }
    }
}

struct InkGalleryTrashRows: View {
    @State private var log = "none"

    @Environment(\.inkColors) private var colors

    var body: some View {
        // A VStack in the gallery's scroll view, not a fixed-height List: the rows must be free to grow with large text
        // (the audit read a 300 pt List as text that can't grow). In the app the row sits in a List and draws its own
        // listRowBackground.
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            rows
            Text("Trash \(log)").font(.caption).accessibilityIdentifier("gallery.trash.log")
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            InkTrashRow(Text(verbatim: "Lab draft"), systemImage: "book.closed", detail: Text("from Physics, deleted 12 November on iPhone"),
                        daysLeft: Text("24 days left"), isSoon: false, restoreLabel: Text("Restore"), deleteLabel: Text("Delete permanently"),
                        onRestore: { log = "restored" }, onDelete: { log = "asks to delete" })
                .accessibilityIdentifier("gallery.trash.row")
                .padding(.horizontal, Tokens.Spacing.s4)
            Rectangle().fill(TrashRowTokens.divider(colors)).frame(height: 1).padding(.leading, Tokens.Spacing.s4)
            InkTrashRow(Text(verbatim: "Old scans"), systemImage: "folder", detail: Text("from My library, 6 items"),
                        daysLeft: Text("5 days left"), isSoon: true, restoreLabel: Text("Restore"), deleteLabel: Text("Delete permanently"),
                        onRestore: {}, onDelete: {})
                .padding(.horizontal, Tokens.Spacing.s4)
        }
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(TrashRowTokens.fill(colors)))
    }
}

struct InkGalleryVersions: View {
    @State private var chosen = "1042"
    @State private var showsChanges = false
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkVersionDay(Text("Today"))
            InkVersionRow(Text(verbatim: "10:42"), detail: Text("Edited page 3 · iPad"), currentLabel: Text("Current"), isChosen: chosen == "1042") {
                chosen = "1042"
            }
            .accessibilityIdentifier("gallery.version.1042")
            InkVersionRow(Text(verbatim: "09:15"), detail: Text("Autosave · iPhone"), name: Text(verbatim: "Before the exam"),
                          isChosen: chosen == "0915", isLast: true) { chosen = "0915" }
                .accessibilityIdentifier("gallery.version.0915")
            InkSettingsSwitchRow(Text("Show changes"), isOn: $showsChanges).accessibilityIdentifier("gallery.version.changes")
            if showsChanges {
                InkChangesLegend(added: Text("Added"), removed: Text("Removed"))
                Text(InkChanges.text([("L = ", nil), ("0.8 m", .added), (" and ", nil), ("m = 0.2 kg", .removed)], colors))
                    .accessibilityIdentifier("gallery.version.text")
            }
        }
    }
}

struct InkGalleryQuickCapture: View {
    @State private var started = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkQuickCapture([
                InkQuickCaptureTile(Text("Notebook"), systemImage: "book.closed", line: Text("pages to write on")) { started = "notebook" },
                InkQuickCaptureTile(Text("Note"), systemImage: "doc.text", line: Text("typed, in Markdown")) { started = "note" },
                InkQuickCaptureTile(Text("Whiteboard"), systemImage: "scribble.variable", line: Text("one endless page")) { started = "whiteboard" },
            ])
            Text("Started \(started)").font(.caption).accessibilityIdentifier("gallery.quick.log")
        }
    }
}

struct InkGalleryTemplates: View {
    @State private var paper = InkPaper.lined
    @State private var card = "lecture"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: Tokens.Spacing.s3)], spacing: Tokens.Spacing.s3) {
                ForEach(Array(InkPaper.allCases.enumerated()), id: \.element) { index, item in
                    InkPaperTemplateTile(item, name: Text(verbatim: item.rawValue.capitalized), kindWord: Text("template"),
                                         position: Text("\(index + 1) of \(InkPaper.allCases.count)"), isSelected: paper == item) { paper = item }
                }
            }
            InkTemplateCard(Text("Lecture notes"), line: Text("date, course and three questions"), isSelected: card == "lecture") { card = "lecture" }
            InkTemplateCard(Text("Weekly review"), line: Text("can't read this template"), isSelected: false) {}.disabled(true)
            Text("Paper \(paper.rawValue)").font(.caption).accessibilityIdentifier("gallery.templates.log")
        }
    }
}
