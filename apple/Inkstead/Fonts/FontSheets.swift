// SPDX-License-Identifier: GPL-3.0-or-later

import Network
import SwiftUI

// More fonts (UI-27), to f2-m12 "Text box: font" and f3-m12 "More fonts": the font menu (the built-in fonts on top,
// the fonts this library keeps, More fonts… at the end) and the catalog of open fonts from Inkstead's own mirror,
// with search, groups and a preview in the person's own words. Picking a catalog font downloads it once into the
// library (`.inkstead/fonts/`), so other devices and exports show it too.
//
// Privacy: the catalog and the files come from Inkstead's own mirror, signed (the core checks them); picking a font
// sends nothing to a font service.

/// A font a text style can name: a built-in one by its name, a kept one by its catalog id.
struct FontOption: Identifiable, Hashable {
    let id: String
    let name: String
    /// The PostScript name to draw the name in; nil draws it in the system font.
    let fontName: String?

    /// The built-in fonts, in the menu's order (f2-m12: System, Monospace, Handwriting).
    static var builtIn: [FontOption] {
        [
            FontOption(id: "system", name: L10n.tr("System"), fontName: nil),
            FontOption(id: "monospace", name: L10n.tr("Monospace"), fontName: UIFont.monospacedSystemFont(ofSize: 17, weight: .regular).fontName),
            FontOption(id: "handwriting", name: L10n.tr("Handwriting"), fontName: "Caveat-Medium"),
        ]
    }

    /// The fonts the library keeps, registered for this run, by name.
    static func kept(_ fonts: [InkKeptFont]) -> [FontOption] {
        CatalogFonts.register(fonts)
        return fonts
            .map { FontOption(id: $0.id, name: $0.name, fontName: CatalogFonts.postScriptName(id: $0.id)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The style names the editor has used for the same fonts (`mono`, `caveat`).
    static func normalized(_ id: String) -> String {
        switch id {
        case "mono": "monospace"
        case "caveat": "handwriting"
        default: id
        }
    }
}

/// The font menu: pick a font for a text box (and later a Markdown note).
struct FontMenuSheet: View {
    let library: LibraryBackend
    /// The style's `font` now.
    let current: String
    /// The person's own words, for the catalog's previews.
    let preview: String
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var kept: [FontOption] = []
    @State private var showsMore = false
    @State private var connection = FontsConnection()

    private var options: [FontOption] { FontOption.builtIn + kept }

    private var selection: Binding<String> {
        Binding(
            get: { options.first { $0.id == FontOption.normalized(current) }?.name ?? FontOption.builtIn[0].name },
            set: { name in
                guard let option = options.first(where: { $0.name == name }) else { return }
                onPick(option.id)
                dismiss()
            }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                InkFontMenu(
                    selection: selection,
                    builtIn: FontOption.builtIn.map { InkFontChoice($0.name, fontName: $0.fontName) },
                    downloaded: kept.map { InkFontChoice($0.name, fontName: $0.fontName) },
                    moreLabel: Text("More fonts…"),
                    // Offline only the kept fonts can be picked (UI-27 edge case).
                    moreUnavailable: library.fonts == nil ? Text("Needs a connection")
                        : (connection.isOnline ? nil : Text("Needs a connection"))
                ) {
                    showsMore = true
                }
                .padding(Tokens.Spacing.s3)
            }
            .navigationTitle(Text("Font"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Done") { dismiss() }
                }
            }
            .navigationDestination(isPresented: $showsMore) {
                MoreFontsView(library: library, preview: preview) { id in
                    onPick(id)
                    dismiss()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("fonts.menu")
        .task { kept = FontOption.kept(library.fonts?.keptFonts() ?? []) }
        .inkThemed()
    }
}

/// The catalog (f3-m12 "More fonts").
struct MoreFontsView: View {
    let library: LibraryBackend
    let preview: String
    let onPick: (String) -> Void

    /// The catalog's groups as the design lists them; "all" shows every group.
    static let groups: [(id: String, title: LocalizedStringKey)] = [
        ("", "All"), ("serif", "Serif"), ("sans", "Sans"), ("mono", "Mono"), ("arabic", "Arabic"), ("cjk", "CJK"),
    ]

    @State private var query = ""
    @State private var group = ""
    @State private var fonts: [InkCatalogFont] = []
    @State private var total = 0
    @State private var downloading: String?
    @State private var failure: String?
    @State private var connection = FontsConnection()

    var body: some View {
        List {
            Section {
                InkSearchField(Text("Search \(L10n.number(total)) open fonts"), text: $query, cancelLabel: Text("Cancel"),
                               fieldIdentifier: "fonts.search")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        ForEach(Self.groups, id: \.id) { item in
                            InkChip(Text(item.title), isOn: Binding(get: { group == item.id }, set: { if $0 { group = item.id } }))
                        }
                    }
                }
            }
            Section {
                ForEach(fonts) { font in
                    row(font)
                }
            } footer: {
                Text("Open fonts from Inkstead's own catalog. A font you use travels with the library.")
            }
        }
        .listStyle(.plain)
        .navigationTitle(Text("More fonts"))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("fonts.catalog")
        .task(id: "\(query)|\(group)") { await load() }
        .task { await refreshManifest() }
        .inkAlert(
            Text("The font could not be downloaded."),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
            message: Text(verbatim: failure ?? ""),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
    }

    /// Why a catalog font can't be downloaded now: offline, or on mobile data with "Download over mobile data" off.
    private var unavailable: Text? {
        if !connection.isOnline { return Text("Needs a connection") }
        if connection.isCellular, !(library.fonts?.fontsOverMobileData ?? false) { return Text("Needs Wi-Fi") }
        return nil
    }

    private func row(_ font: InkCatalogFont) -> some View {
        let canGet = unavailable == nil && downloading == nil
        let details = Text(verbatim: "\(font.name) · \(Self.groupTitle(font.group))")
        let state: Text? = font.kept ? Text("Downloaded") : unavailable
        return InkFontCatalogRow(
            InkFontChoice(font.name, fontName: font.kept ? CatalogFonts.postScriptName(id: font.id) : nil),
            preview: Text(verbatim: previewLine(font)),
            details: state.map { details + Text(verbatim: " · ") + $0 } ?? details,
            getLabel: Text("Download"),
            progress: downloading == font.id ? 0.35 : nil,
            onGet: font.kept ? nil : (canGet ? { get(font) } : nil)
        )
        .contentShape(Rectangle())
        .onTapGesture { if font.kept { onPick(font.id) } }
        .accessibilityIdentifier("fonts.row.\(font.id)")
    }

    /// The person's own words where the font has their letters; otherwise a line in the font's own script.
    private func previewLine(_ font: InkCatalogFont) -> String {
        let words = preview.trimmingCharacters(in: .whitespacesAndNewlines)
        if font.scripts.contains("arabic"), !words.unicodeScalars.contains(where: { (0x0600...0x06FF).contains($0.value) }) {
            return "البندول البسيط"
        }
        if font.group == "cjk", !words.unicodeScalars.contains(where: { (0x3040...0x9FFF).contains($0.value) }) {
            return "振り子の周期"
        }
        return words.isEmpty ? font.name : String(words.prefix(60))
    }

    static func groupTitle(_ id: String) -> String {
        switch id {
        case "serif": L10n.tr("Serif")
        case "sans": L10n.tr("Sans")
        case "mono": L10n.tr("Mono")
        case "arabic": L10n.tr("Arabic")
        case "cjk": L10n.tr("CJK")
        case "handwriting": L10n.tr("Handwriting")
        case "display": L10n.tr("Display")
        default: id
        }
    }

    private func load() async {
        guard let fontsBackend = library.fonts else { return }
        let (query, group) = (query, group)
        let (list, all) = await Task.detached(priority: .userInitiated) {
            (fontsBackend.fontCatalog(query: query, group: group), fontsBackend.fontCatalog(query: "", group: "").count)
        }.value
        fonts = list
        total = all
    }

    /// The signed list from the mirror, once per sheet; the one kept on the device works offline.
    private func refreshManifest() async {
        guard let fontsBackend = library.fonts, connection.isOnline else { return }
        _ = await Task.detached(priority: .utility) { try? fontsBackend.refreshFontManifest(baseURL: nil) }.value
        await load()
    }

    private func get(_ font: InkCatalogFont) {
        guard let fontsBackend = library.fonts else { return }
        downloading = font.id
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try fontsBackend.downloadFont(id: font.id) } }.value
            downloading = nil
            switch result {
            case .success(let kept):
                CatalogFonts.register([kept])
                onPick(kept.id)
            case .failure(let error):
                failure = error.userMessage
            }
        }
    }
}

/// Whether the device is online now, for "Needs a connection".
@MainActor
@Observable
final class FontsConnection {
    private(set) var isOnline = true
    /// On mobile data ("Download over mobile data" decides).
    private(set) var isCellular = false
    @ObservationIgnored private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            let cellular = path.usesInterfaceType(.cellular)
            Task { @MainActor in
                self?.isOnline = online
                self?.isCellular = cellular
            }
        }
        monitor.start(queue: DispatchQueue(label: "org.inkstead.fonts.connection"))
    }

    deinit { monitor.cancel() }
}

/// Settings › Appearance: the fonts this library keeps, and the catalog (f8-m12 "Settings: fonts in this library").
struct FontsInLibrarySection: View {
    let library: LibraryBackend?

    @State private var kept: [InkKeptFont] = []
    /// Family id → group, from the catalog.
    @State private var groups: [String: String] = [:]
    @State private var total = 0
    @State private var overMobileData = false
    @State private var showsCatalog = false
    @State private var failure: String?

    var body: some View {
        if let library, let fontsBackend = library.fonts {
            Section {
                if kept.isEmpty {
                    Text("No fonts from the catalog yet.")
                        .accessibilityIdentifier("settings.fonts.empty")
                }
                ForEach(kept) { font in
                    HStack(spacing: Tokens.Spacing.s3) {
                        SettingLabel(Text(verbatim: font.name), detail: details(font))
                        Spacer(minLength: Tokens.Spacing.s2)
                        if !font.used {
                            InkButton("Remove", variant: .secondary) { remove(font, fontsBackend) }
                                .fixedSize()
                                .accessibilityIdentifier("settings.fonts.remove.\(font.id)")
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("settings.fonts.\(font.id)")
                }
            } header: {
                SettingsSectionHeader("Fonts in this library")
            } footer: {
                Text("A font used in a note stays here, so other devices and exported PDFs show the same font.")
            }
            Section {
                InkTapArea(inList: true) { showsCatalog = true } label: {
                    SettingLabel(Text("More fonts"), detail: Text("\(L10n.number(total)) open fonts from Inkstead's own catalog"))
                }
                .accessibilityIdentifier("settings.fonts.catalog")
                InkToggle(isOn: Binding(get: { overMobileData }, set: { on in
                    do {
                        try fontsBackend.setFontsOverMobileData(on)
                        overMobileData = on
                    } catch {
                        failure = error.userMessage
                    }
                })) {
                    SettingLabel(Text("Download over mobile data"))
                }
                .accessibilityIdentifier("settings.fonts.mobileData")
            } header: {
                SettingsSectionHeader("Font catalog")
            }
            .task { reload(fontsBackend) }
            .sheet(isPresented: $showsCatalog, onDismiss: { reload(fontsBackend) }) {
                NavigationStack {
                    MoreFontsView(library: library, preview: "") { _ in }
                }
                .inkThemed()
            }
            .inkAlert(
                Text("Something went wrong"),
                isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
                message: Text(verbatim: failure ?? ""),
                actions: [InkAlertAction(Text("OK"), role: .cancel)]
            )
        }
    }

    /// "Serif · 412 KB · Used in 3 notes" (f8-m12).
    private func details(_ font: InkKeptFont) -> Text {
        var parts: [Text] = []
        if let group = groups[font.id] { parts.append(Text(verbatim: MoreFontsView.groupTitle(group))) }
        parts.append(Text(verbatim: ByteCountFormatter.string(fromByteCount: font.size, countStyle: .file)))
        parts.append(font.notes > 0 ? Text("Used in \(font.notes) notes") : Text("Not used"))
        return parts.dropFirst().reduce(parts[0]) { $0 + Text(verbatim: " · ") + $1 }
    }

    private func reload(_ fontsBackend: FontsBackend) {
        kept = fontsBackend.keptFonts()
        let catalog = fontsBackend.fontCatalog(query: "", group: "")
        total = catalog.count
        groups = Dictionary(catalog.map { ($0.id, $0.group) }, uniquingKeysWith: { first, _ in first })
        overMobileData = fontsBackend.fontsOverMobileData
    }

    private func remove(_ font: InkKeptFont, _ fontsBackend: FontsBackend) {
        do {
            try fontsBackend.removeFont(id: font.id)
        } catch {
            failure = error.userMessage
        }
        kept = fontsBackend.keptFonts()
    }
}
