// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The fourteen groups of the settings sheet (UI-03, flow 8), in the order
/// of the design: the list on the leading side, the open group beside it.
enum SettingsGroup: String, CaseIterable, Identifiable, Hashable {
    case general, appearance, pen, toolbar, gestures, markdown, documents, audio, study, sync, backup, privacy, accessibility, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: L10n.tr("General")
        case .appearance: L10n.tr("Appearance")
        case .pen: L10n.tr("Pen and handwriting")
        case .toolbar: DL.tr("Toolbar")
        case .gestures: L10n.tr("Gestures and keyboard")
        case .markdown: L10n.tr("Markdown")
        case .documents: L10n.tr("PDF and ePub")
        case .audio: L10n.tr("Audio and AI")
        case .study: L10n.tr("Study")
        case .sync: L10n.tr("Sync and devices")
        case .backup: L10n.tr("Backup and export")
        case .privacy: L10n.tr("Privacy")
        case .accessibility: L10n.tr("Accessibility")
        case .about: L10n.tr("About Inkstead")
        }
    }

    var symbol: String {
        switch self {
        case .general: "slider.horizontal.3"
        case .appearance: "sun.max"
        case .pen: "pencil"
        case .toolbar: "capsule"
        case .gestures: "hand.raised"
        case .markdown: "doc.text"
        case .documents: "doc.richtext"
        case .audio: "mic"
        case .study: "rectangle.on.rectangle"
        case .sync: "arrow.triangle.2.circlepath"
        case .backup: "icloud.and.arrow.up"
        case .privacy: "lock"
        case .accessibility: "accessibility"
        case .about: "info.circle"
        }
    }

    /// The UI tests open About by its old identifier.
    var identifier: String { self == .about ? "settings.about" : "settings.group.\(rawValue)" }
}

extension SettingsPage {
    /// The group a page belongs to, and whether it opens on top of the
    /// group's page (nil when the page is the group's page itself).
    var place: (group: SettingsGroup, push: SettingsPage?) {
        switch self {
        case .sync: (.sync, nil)
        case .location: (.general, self)
        case .eyeComfort: (.appearance, self)
        case .toolbar: (.toolbar, nil)
        case .canvas: (.pen, nil)
        case .audio: (.audio, nil)
        case .ai: (.audio, self)
        case .backup: (.backup, nil)
        case .encryption, .appLock, .crashReports: (.privacy, self)
        case .about: (.about, nil)
        }
    }
}

/// Where a setting lives: in the library's synced settings, so it follows
/// you to your other devices, or on this device only (UI-03).
enum SettingScope {
    case followsYou, thisDevice

    var title: String {
        switch self {
        case .followsYou: L10n.tr("Follows you")
        case .thisDevice: UIDevice.current.userInterfaceIdiom == .pad ? L10n.tr("This iPad only") : L10n.tr("This iPhone only")
        }
    }

    var symbol: String {
        switch self {
        case .followsYou: "arrow.triangle.2.circlepath"
        case .thisDevice: UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        }
    }
}

/// "Follows you" in the accent color, or "This iPad only" in muted text,
/// under a setting's name.
struct ScopeLabel: View {
    let scope: SettingScope
    @Environment(\.inkColors) private var colors

    var body: some View {
        Label {
            Text(verbatim: scope.title)
        } icon: {
            Image(systemName: scope.symbol)
                .imageScale(.small)
        }
        .labelStyle(ScopeLabelStyle())
        .font(.caption.weight(.medium))
        .foregroundStyle(scope == .followsYou ? colors.accent : colors.onSurfaceMuted)
    }
}

private struct ScopeLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon
            configuration.title
        }
    }
}

/// A setting's name with, under it, an optional line that explains it and
/// where the setting lives, as in the rows of flow 8.
struct SettingLabel: View {
    let title: Text
    var detail: Text?
    var scope: SettingScope?
    @Environment(\.inkColors) private var colors

    init(_ title: Text, detail: Text? = nil, scope: SettingScope? = nil) {
        self.title = title
        self.detail = detail
        self.scope = scope
    }

    init(_ key: LocalizedStringKey, detail: LocalizedStringKey? = nil, scope: SettingScope? = nil) {
        self.init(Text(key), detail: detail.map { Text($0) }, scope: scope)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            title
                .font(.subheadline.weight(.medium))
                .foregroundStyle(colors.onSurface)
            if detail != nil || scope != nil {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) { lineParts }
                    VStack(alignment: .leading, spacing: 2) { lineParts }
                }
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private var lineParts: some View {
        if let detail {
            detail
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let scope { ScopeLabel(scope: scope) }
    }
}

/// A section's header: its name, and where its settings live when they all
/// live in the same place.
struct SettingsSectionHeader: View {
    let title: Text
    var scope: SettingScope?
    @Environment(\.inkColors) private var colors

    init(_ title: Text, scope: SettingScope? = nil) {
        self.title = title
        self.scope = scope
    }

    init(_ key: LocalizedStringKey, scope: SettingScope? = nil) {
        self.init(Text(key), scope: scope)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            title
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
            Spacer(minLength: Tokens.Spacing.s2)
            if let scope { ScopeLabel(scope: scope) }
        }
        .textCase(nil)
    }
}

/// Opens another group of the sheet, for rows that point there.
private struct SettingsSelectKey: EnvironmentKey {
    static let defaultValue: (SettingsGroup) -> Void = { _ in }
}

/// Closes the whole sheet, also from a group opened on top of the list.
private struct SettingsCloseKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var selectSettingsGroup: (SettingsGroup) -> Void {
        get { self[SettingsSelectKey.self] }
        set { self[SettingsSelectKey.self] = newValue }
    }

    var closeSettings: () -> Void {
        get { self[SettingsCloseKey.self] }
        set { self[SettingsCloseKey.self] = newValue }
    }
}

// MARK: - The list of groups

/// The leading column of the sheet: its title, the search field, and the
/// groups, or the search results while there is a query (flow 8).
struct SettingsSidebar: View {
    @Binding var query: String
    /// The open group, marked in the list; nil on a phone, where a group
    /// opens on top of the list.
    let selection: SettingsGroup?
    let select: (SettingsGroup) -> Void
    let open: (SettingsEntry) -> Void

    @Environment(\.inkColors) private var colors
    @FocusState private var searching: Bool
    /// The icon's tile, growing with the text.
    @ScaledMetric(relativeTo: .subheadline) private var iconBox: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text("Settings")
                .font(.title2.bold())
                .foregroundStyle(colors.onSurface)
                .padding(.horizontal, 6)
                .accessibilityAddTraits(.isHeader)
            searchField
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        ForEach(SettingsGroup.allCases) { group in
                            groupRow(group)
                        }
                    } else {
                        SettingsSearchResults(query: query) { entry in
                            searching = false
                            open(entry)
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(EdgeInsets(top: 26, leading: 14, bottom: 14, trailing: 14))
    }

    private var searchField: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(colors.onSurfaceMuted)
            TextField(text: $query, prompt: Text("Search settings")) {
                Text("Search settings")
            }
            .focused($searching)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .accessibilityIdentifier("settings.search")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear search"))
                .accessibilityIdentifier("settings.search.clear")
            }
        }
        .font(.subheadline)
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: 40)
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 11))
        .overlay {
            RoundedRectangle(cornerRadius: 11)
                .strokeBorder(searching || !query.isEmpty ? colors.accent : colors.outline, lineWidth: searching || !query.isEmpty ? 2 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture { searching = true }
    }

    private func groupRow(_ group: SettingsGroup) -> some View {
        let on = selection == group
        return Button {
            select(group)
        } label: {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: group.symbol)
                    .font(.subheadline)
                    .frame(width: iconBox, height: iconBox)
                    .foregroundStyle(on ? colors.accent : colors.onSurfaceMuted)
                    .background(on ? colors.accentContainer : .clear, in: RoundedRectangle(cornerRadius: 8))
                Text(verbatim: group.title)
                    .font(.subheadline.weight(on ? .semibold : .regular))
                    .foregroundStyle(on ? colors.accent : colors.onSurface)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if selection == nil {
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: Tokens.Size.hitTarget)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: Tokens.Radius.m)
                        .fill(colors.surfaceRaised)
                        .shadow(color: .black.opacity(0.08), radius: 1, y: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(group.identifier)
    }
}

// MARK: - The pages of the groups

/// The open group's page. Pages that were already whole screens (Sync,
/// Backup, the pen, the toolbar, About) are that screen; the others are
/// built here from the settings each group holds.
struct SettingsGroupPage: View {
    let group: SettingsGroup
    @Binding var jump: String?
    @Binding var highlight: String?

    var body: some View {
        ScrollViewReader { proxy in
            content
                .environment(\.settingsHighlight, highlight)
                .onChange(of: jump, initial: true) { _, id in
                    guard let id else { return }
                    DispatchQueue.main.async {
                        withInkAnimation(Tokens.Motion.panel) { proxy.scrollTo(id, anchor: .center) }
                        jump = nil
                        highlight = id
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                            if highlight == id { withInkAnimation(Tokens.Motion.crossfade) { highlight = nil } }
                        }
                    }
                }
        }
    }

    @ViewBuilder private var content: some View {
        switch group {
        case .pen: CanvasSettingsView(title: group.title)
        case .toolbar: ToolbarCustomizeView(inSettings: true)
        case .sync: SyncSettingsView()
        case .backup: BackupSettingsView()
        case .about: AboutView(title: group.title)
        default:
            List { GroupSections(group: group) }
                .navigationTitle(Text(verbatim: group.title))
        }
    }
}

/// The sections of the groups that have no screen of their own.
private struct GroupSections: View {
    let group: SettingsGroup
    @Environment(LibraryStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.closeSettings) private var close
    @Environment(\.selectSettingsGroup) private var select
    @Environment(\.inkColors) private var colors
    @AppStorage("study.showScratch") private var showScratch = true
    @AppStorage("study.showIntervals") private var showIntervals = true
    @AppStorage("epub.scroll") private var epubScroll = false
    @AppStorage("epub.themeChoice") private var epubTheme = EpubTheme.auto.rawValue

    private var settings: AppSettings { AppSettings.shared }

    var body: some View {
        switch group {
        case .general: general
        case .appearance: appearance
        case .gestures: gestures
        case .markdown: KnowledgeSettingsSection()
        case .documents: documents
        case .audio: audio
        case .study: study
        case .privacy: privacy
        case .accessibility: accessibility
        default: EmptyView()
        }
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    @ViewBuilder private var general: some View {
        Section {
            Picker(selection: Binding(get: { settings.language }, set: { settings.setLanguage($0) })) {
                ForEach(AppLanguage.allCases) { language in
                    Text(language.title).tag(language)
                }
            } label: {
                SettingLabel("Language", detail: "The app changes language at once. Menus from the system follow after the next launch.", scope: .followsYou)
            }
            .accessibilityIdentifier("settings.language")
            .settingsRow("settings.language")
            Button(action: openSystemSettings) {
                HStack {
                    SettingLabel("Open iOS Settings", detail: "Permissions for the microphone, camera and photos")
                    Spacer()
                    Image(systemName: "arrow.up.forward")
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .buttonStyle(.plain)
        } header: {
            SettingsSectionHeader("Language and startup")
        }
        Section {
            NavigationLink(value: SettingsRoute.page(.location)) {
                HStack(spacing: Tokens.Spacing.s3) {
                    Image(systemName: "folder")
                        .foregroundStyle(colors.accent)
                        .frame(width: 40, height: 40)
                        .background(colors.accentContainer, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                    SettingLabel(
                        Text(verbatim: LibraryStore.isInFolder ? (LibraryPlace.folder?.name ?? "") : LibraryLocationView.onThisDevice),
                        detail: Text("Library location"),
                        scope: .thisDevice
                    )
                }
            }
            .accessibilityIdentifier("settings.location")
            .settingsRow("settings.location")
        } header: {
            SettingsSectionHeader("Library")
        }
        Section {
            // UI-15: the first run again.
            Button {
                close()
                FirstRun.shared.showAgain()
            } label: {
                SettingLabel("Show the welcome again")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.welcome")
            .settingsRow("settings.welcome")
        } header: {
            SettingsSectionHeader("Tips")
        }
    }

    @ViewBuilder private var appearance: some View {
        Section {
            Picker(selection: Binding(get: { settings.theme }, set: { theme in InkMotion.themeSwitch { settings.setTheme(theme) } })) {
                ForEach(AppTheme.allCases) { theme in
                    Text(theme.title).tag(theme)
                }
            } label: {
                SettingLabel("Theme", scope: .followsYou)
            }
            .accessibilityIdentifier("settings.theme")
            .settingsRow("settings.theme")
        } header: {
            SettingsSectionHeader("Theme")
        }
        Section {
            // design/dark-pages.md: Paper keeps pages white, Tinted turns them dark gray.
            Picker(selection: Binding(get: { settings.darkPages }, set: { settings.setDarkPages($0) })) {
                Text("Paper").tag(false)
                Text("Tinted").tag(true)
            } label: {
                SettingLabel("Pages in dark theme", detail: "Ink colors never change in your files", scope: .followsYou)
            }
            .accessibilityIdentifier("settings.darkPages")
            .settingsRow("settings.darkPages")
        } header: {
            SettingsSectionHeader("Dark theme")
        }
        Section {
            NavigationLink(value: SettingsRoute.page(.eyeComfort)) {
                HStack {
                    SettingLabel(Text(display: "Eye comfort"), scope: .followsYou)
                    Spacer()
                    Text(verbatim: settings.eyeComfort.on ? DL.tr("On") : DL.tr("Off"))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .accessibilityIdentifier("settings.eyeComfort")
        } header: {
            SettingsSectionHeader(Text(display: "Eye comfort"))
        }
        Section {
            Toggle(isOn: Binding(get: { DisplaySettings.shared.eink }, set: { DisplaySettings.shared.setEink($0) })) {
                SettingLabel(Text(display: "E-ink mode"), detail: Text("No animation, high contrast, larger buttons"), scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.eink")
            .settingsRow("settings.eink")
        } header: {
            SettingsSectionHeader("Text and display")
        }
    }

    @ViewBuilder private var gestures: some View {
        Section {
            Button {
                select(.pen)
            } label: {
                HStack {
                    SettingLabel(Text(canvas: "Double tap"), detail: Text("Apple Pencil double tap and squeeze are under Pen and handwriting"), scope: .thisDevice)
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } header: {
            SettingsSectionHeader("Gestures")
        }
        Section {
            SettingLabel("Keyboard shortcuts", detail: "Hold the Command key on a keyboard to see them in any screen")
        } header: {
            SettingsSectionHeader("Keyboard")
        }
    }

    @ViewBuilder private var documents: some View {
        Section {
            Picker(selection: $epubTheme) {
                ForEach(EpubTheme.allCases) { theme in
                    Text(theme.title).tag(theme.rawValue)
                }
            } label: {
                SettingLabel("ePub theme", detail: "For books you open for the first time", scope: .thisDevice)
            }
            .onChange(of: epubTheme) { _, value in
                // Automatic is stored as no choice, as the reader does.
                if value == EpubTheme.auto.rawValue { UserDefaults.standard.removeObject(forKey: "epub.themeChoice") }
            }
            .accessibilityIdentifier("settings.epubTheme")
            .settingsRow("settings.epubTheme")
            Toggle(isOn: $epubScroll) {
                SettingLabel("Scroll instead of pages", detail: "For books you open for the first time", scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.epubScroll")
            .settingsRow("settings.epubScroll")
        } header: {
            SettingsSectionHeader("ePub")
        } footer: {
            Text("Each book keeps the theme and page turn you chose in it.")
        }
    }

    @ViewBuilder private var audio: some View {
        AudioSettingsSections()
        Section {
            NavigationLink {
                SpeechSettingsView()
            } label: {
                SettingLabel(Text(speech: "Speech"), detail: Text("Transcripts, made on this device"), scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.speech")
            NavigationLink(value: SettingsRoute.page(.ai)) {
                SettingLabel(Text(ai: "AI"), detail: Text("Summaries and questions about your notes"), scope: .followsYou)
            }
            .accessibilityIdentifier("settings.ai")
        } header: {
            SettingsSectionHeader(Text(ai: "Speech and AI"))
        }
    }

    @ViewBuilder private var study: some View {
        Section {
            Toggle(isOn: $showScratch) { SettingLabel(Text(s: "Show scratch area"), scope: .thisDevice) }
                .accessibilityIdentifier("settings.studyScratch")
                .settingsRow("settings.studyScratch")
            Toggle(isOn: $showIntervals) { SettingLabel(Text(s: "Show next interval on buttons"), scope: .thisDevice) }
                .accessibilityIdentifier("settings.studyIntervals")
                .settingsRow("settings.studyIntervals")
        } header: {
            SettingsSectionHeader("Reviewing cards")
        }
    }

    @ViewBuilder private var privacy: some View {
        Section {
            NavigationLink(value: SettingsRoute.page(.appLock)) {
                HStack {
                    SettingLabel(Text(EL.tr("App lock")), scope: .thisDevice)
                    Spacer()
                    Text(verbatim: AppLockController.shared.value.on ? EL.tr("On") : EL.tr("Off"))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .accessibilityIdentifier("settings.appLock")
            NavigationLink(value: SettingsRoute.page(.encryption)) {
                HStack {
                    SettingLabel(Text(EL.tr("Encrypted notes")))
                    Spacer()
                    Text(verbatim: store.encryption.summary)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .accessibilityIdentifier("settings.encryption")
        } header: {
            SettingsSectionHeader("Lock and encryption")
        }
        Section {
            // M9: crash reports, only with consent (PLT-14).
            CrashSettingsRow()
        } header: {
            SettingsSectionHeader("What Inkstead collects")
        } footer: {
            Text("Inkstead has no analytics and no tracking.")
        }
    }

    @ViewBuilder private var accessibility: some View {
        Section {
            systemRow("Text size", identifier: "settings.textSize")
            systemRow("Reduce motion", identifier: "settings.reduceMotion")
        } header: {
            SettingsSectionHeader("The system's settings")
        } footer: {
            Text("Inkstead follows these from Settings › Accessibility on this device. E-ink mode is under Appearance.")
        }
    }

    private func systemRow(_ title: LocalizedStringKey, identifier: String) -> some View {
        Button(action: openSystemSettings) {
            HStack {
                SettingLabel(title)
                Spacer()
                Text("Follows the system")
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .settingsRow(identifier)
    }
}
