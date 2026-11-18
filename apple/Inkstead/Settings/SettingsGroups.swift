// SPDX-License-Identifier: GPL-3.0-or-later

import Observation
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
        case .syncServer, .syncLan, .syncCloud: (.sync, self)
        case .location: (.general, self)
        case .eyeComfort: (.appearance, self)
        case .toolbar: (.toolbar, nil)
        case .canvas: (.pen, nil)
        case .penTest: (.pen, self)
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

/// Opens a page of the open group, for buttons that are not list links.
private struct SettingsPushKey: EnvironmentKey {
    static let defaultValue: (SettingsPage) -> Void = { _ in }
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

    var pushSettingsPage: (SettingsPage) -> Void {
        get { self[SettingsPushKey.self] }
        set { self[SettingsPushKey.self] = newValue }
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
    @State private var searching = false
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
            SettingsSearchField(
                text: $query, focused: $searching, placeholder: L10n.tr("Search settings"),
                textColor: UIColor(colors.onSurface), placeholderColor: UIColor(colors.onSurfaceMuted),
                tint: UIColor(colors.accent)
            )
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
        // The field is a full 44 pt hit target; the sunken capsule around it
        // stays 40 pt as in flow 8, and so does its place in the column.
        .background {
            RoundedRectangle(cornerRadius: 11)
                .fill(colors.surfaceRaised)
                .padding(.vertical, 2)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 11)
                .strokeBorder(searching || !query.isEmpty ? colors.accent : colors.outline, lineWidth: searching || !query.isEmpty ? 2 : 1)
                .padding(.vertical, 2)
        }
        .contentShape(Rectangle())
        .onTapGesture { searching = true }
        .padding(.vertical, -2)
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
                .overlay(alignment: .bottom) { SettingsNoticeHost() }
        }
    }
}

/// The sections of the groups that have no screen of their own, as in the
/// panels of flow 8.
private struct GroupSections: View {
    let group: SettingsGroup
    @Environment(LibraryStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.closeSettings) private var close
    @Environment(\.selectSettingsGroup) private var select
    @Environment(\.pushSettingsPage) private var push
    @Environment(\.inkColors) private var colors
    @AppStorage("study.showScratch") private var showScratch = true
    @AppStorage("study.showIntervals") private var showIntervals = true
    @AppStorage("epub.scroll") private var epubScroll = false
    @AppStorage("epub.themeChoice") private var epubTheme = EpubTheme.auto.rawValue
    @State private var lock = AppLockController.shared
    @State private var tips = Tips.shared
    @State private var previewsLock = false
    @State private var newPerDay: Int?

    private var settings: AppSettings { AppSettings.shared }
    private var display: DisplaySettings { DisplaySettings.shared }

    var body: some View {
        Group {
            switch group {
            case .general: general
            case .appearance: appearance
            case .gestures: gestures
            case .markdown:
                MarkdownEditorSettingsSection()
                KnowledgeSettingsSection()
            case .documents: documents
            case .audio: audio
            case .study: study
            case .privacy: privacy
            case .accessibility: accessibility
            default: EmptyView()
            }
        }
        if SettingsRestore.groups.contains(group) {
            Section {
            } footer: {
                RestoreDefaultsButton(group: group)
            }
        }
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    private func flag(_ key: String) -> Binding<Bool> {
        Binding(get: { settings.flag(key) }, set: { settings.setFlag(key, $0) })
    }

    /// A menu button on the trailing side of a row, as in the prototype.
    private func menuValue(_ text: String) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(colors.onSurface)
                .lineLimit(1)
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 36)
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(colors.outline) }
    }

    // MARK: General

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
            HStack {
                SettingLabel("Open at startup", scope: .followsYou)
                Spacer(minLength: Tokens.Spacing.s3)
                Menu {
                    Picker(selection: Binding(get: { settings.startup }, set: { settings.setStartup($0) })) {
                        ForEach(StartupChoice.allCases) { Text(verbatim: $0.title).tag($0) }
                    } label: { EmptyView() }
                } label: {
                    menuValue(settings.startup.title)
                }
                .accessibilityLabel(Text("Open at startup"))
                .accessibilityValue(Text(verbatim: settings.startup.title))
                .accessibilityIdentifier("settings.startup")
            }
            .settingsRow("settings.startup")
            Toggle(isOn: flag(SyncedSetting.resume)) {
                SettingLabel("Resume where you left off", detail: "Same page as when you left the notebook", scope: .followsYou)
            }
            .accessibilityIdentifier("settings.resume")
            .settingsRow("settings.resume")
        } header: {
            SettingsSectionHeader("Language and startup")
        }
        Section {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: "folder")
                    .foregroundStyle(colors.accent)
                    .frame(width: 40, height: 40)
                    .background(colors.accentContainer, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                    .accessibilityHidden(true)
                SettingLabel(
                    Text(verbatim: LibraryStore.isInFolder ? (LibraryPlace.folder?.name ?? "") : "Inkstead"),
                    detail: Text(verbatim: libraryLine),
                    scope: .thisDevice
                )
                Spacer(minLength: Tokens.Spacing.s2)
                Button("Switch library…") { push(.location) }
                    .buttonStyle(.inkBar)
                .fixedSize()
                .accessibilityIdentifier("settings.location")
            }
            .settingsRow("settings.location")
        } header: {
            SettingsSectionHeader("Library")
        } footer: {
            Label {
                Text("Switching library asks first. Your files stay where they are.")
            } icon: {
                Image(systemName: "info.circle")
            }
        }
        Section {
            // Flow 11: contextual tips, one at a time.
            Toggle(isOn: Binding(get: { tips.isEnabled }, set: { on in
                tips.setEnabled(on)
                SettingsNotice.shared.show(on ? L10n.tr("Tips are on. One at a time, when you meet something new.") : L10n.tr("Tips are off"))
            })) {
                SettingLabel("Show tips", detail: "One tip at a time, the first time you meet a feature. At most one each time you open the app.", scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.tips")
            .settingsRow("settings.tips")
            HStack {
                SettingLabel(Text(verbatim: AO.tr("Show tips again")), detail: Text(verbatim: tips.seenLine))
                Spacer(minLength: Tokens.Spacing.s3)
                Button {
                    tips.reset()
                    SettingsNotice.shared.show(L10n.tr("Tips reset. They come back one at a time."))
                } label: {
                    Text("Reset")
                }
                .buttonStyle(.inkBar)
                .fixedSize()
                .disabled(tips.seen.isEmpty)
                .accessibilityLabel(Text("Reset tips"))
                .accessibilityIdentifier("settings.resetTips")
            }
            .settingsRow("settings.resetTips")
            // UI-15: the first run again.
            Button {
                close()
                FirstRun.shared.showAgain()
            } label: {
                HStack {
                    SettingLabel("Start the welcome tour again")
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.welcome")
            .settingsRow("settings.welcome")
            // The sample notebook of the first run, as a new copy.
            Button {
                if let entry = store.addWelcomeNotebook() {
                    SettingsNotice.shared.show(CG.tr("“\(entry.name)” is in your library"))
                }
            } label: {
                HStack {
                    SettingLabel(Text(verbatim: CG.tr("Add the Welcome notebook again")),
                                 detail: Text(verbatim: CG.tr("A new copy next to your notebooks. The one you have stays as it is.")))
                    Spacer()
                    Image(systemName: "plus")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!store.canAddWelcomeNotebook)
            .accessibilityIdentifier("settings.welcomeNotebook")
            .settingsRow("settings.welcomeNotebook")
            Button(action: openSystemSettings) {
                HStack {
                    SettingLabel("Open iOS Settings", detail: "Permissions for the microphone, camera and photos")
                    Spacer()
                    Image(systemName: "arrow.up.forward")
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } header: {
            SettingsSectionHeader("Tips")
        }
        // Flow 11: the tips seen so far, newest first.
        Section {
            let seen = tips.seenList()
            if seen.isEmpty {
                Text(verbatim: AO.tr("No tips seen yet. They show up one at a time as you use the app."))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("settings.tipsSeen.none")
            } else {
                ForEach(seen) { row in
                    HStack(spacing: Tokens.Spacing.s3) {
                        Image(systemName: row.tip.systemImage)
                            .foregroundStyle(colors.accent)
                            .frame(width: 28)
                            .accessibilityHidden(true)
                        Text(verbatim: row.title)
                            .foregroundStyle(colors.onSurface)
                        Spacer(minLength: Tokens.Spacing.s2)
                        Text(verbatim: row.when)
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("settings.tipsSeen.\(row.tip.rawValue)")
                }
            }
        } header: {
            SettingsSectionHeader(Text(verbatim: AO.tr("Tips you have seen")))
        }
        .settingsRow("settings.tipsSeen")
    }

    /// "On this iPad · plain files".
    private var libraryLine: String {
        let place = LibraryStore.isInFolder ? L10n.tr("In a folder you chose") : LibraryLocationView.onThisDevice
        return [place, L10n.tr("plain files")].joined(separator: " · ")
    }

    // MARK: Appearance

    @ViewBuilder private var appearance: some View {
        Section {
            ThemeCards()
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text("Theme"))
                .accessibilityIdentifier("settings.theme")
                .settingsRow("settings.theme")
        } header: {
            SettingsSectionHeader("Theme", scope: .followsYou)
        }
        Section {
            HStack {
                SettingLabel("Pages in dark theme", detail: "Ink colors never change in your files", scope: .followsYou)
                Spacer(minLength: Tokens.Spacing.s3)
                // design/dark-pages.md: Keep light keeps pages white, Dark turns them dark gray.
                Picker(selection: Binding(get: { settings.darkPages }, set: { settings.setDarkPages($0) })) {
                    Text("Keep light").tag(false)
                    Text("Dark").tag(true)
                } label: {
                    Text("Pages in dark theme")
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .accessibilityIdentifier("settings.darkPages")
            }
            .settingsRow("settings.darkPages")
        } header: {
            SettingsSectionHeader("Dark theme")
        }
        eyeComfort
        Section {
            Toggle(isOn: Binding(get: { display.eink }, set: { display.setEink($0) })) {
                SettingLabel(Text(display: "E-ink mode"), detail: Text("No animation, high contrast, larger buttons"), scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.eink")
            .settingsRow("settings.eink")
            TextSizeRow(identifier: "settings.appTextSize")
        } header: {
            SettingsSectionHeader("Text and display")
        }
    }

    private enum ComfortMode: Hashable { case off, on, scheduled }

    @ViewBuilder private var eyeComfort: some View {
        let value = settings.eyeComfort
        let mode: ComfortMode = !value.on ? .off : (value.scheduled ? .scheduled : .on)
        Section {
            HStack {
                SettingLabel(Text(display: "Eye comfort"), scope: .followsYou)
                Spacer(minLength: Tokens.Spacing.s3)
                Picker(selection: Binding(get: { mode }, set: { next in
                    var v = settings.eyeComfort
                    v.on = next != .off
                    if next != .off { v.scheduled = next == .scheduled }
                    settings.setEyeComfort(v)
                })) {
                    Text(verbatim: DL.tr("Off")).tag(ComfortMode.off)
                    Text(verbatim: DL.tr("On")).tag(ComfortMode.on)
                    Text("Scheduled").tag(ComfortMode.scheduled)
                } label: {
                    Text(display: "Eye comfort")
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .accessibilityIdentifier("settings.eyeComfort")
            }
            .settingsRow("settings.eyeComfort")
            NavigationLink(value: SettingsRoute.page(.eyeComfort)) {
                HStack {
                    SettingLabel("Schedule", detail: "Used when Eye comfort is set to Scheduled", scope: .followsYou)
                    Spacer(minLength: Tokens.Spacing.s3)
                    Text(verbatim: "\(clock(value.fromMinute)) – \(clock(value.toMinute))")
                        .foregroundStyle(colors.onSurfaceMuted)
                        .environment(\.layoutDirection, .leftToRight)
                }
            }
            .accessibilityIdentifier("settings.eyeSchedule")
            .settingsRow("settings.eyeSchedule")
            HStack {
                SettingLabel("Warmth", scope: .followsYou)
                Spacer(minLength: Tokens.Spacing.s3)
                Slider(value: Binding(get: { value.strength }, set: { s in
                    var v = settings.eyeComfort
                    v.strength = s
                    settings.setEyeComfort(v)
                }), in: 0.1...1, step: 0.05)
                .frame(maxWidth: 200)
                .accessibilityLabel(Text("Warmth"))
                .accessibilityIdentifier("settings.warmth")
            }
            .disabled(!value.on)
            .settingsRow("settings.warmth")
        } header: {
            SettingsSectionHeader(Text(display: "Eye comfort"))
        }
    }

    private func clock(_ minute: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
        return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(settings.locale))
    }

    // MARK: Gestures and keyboard

    @ViewBuilder private var gestures: some View {
        Section {
            gestureRow("Two-finger tap", key: SyncedSetting.twoFingerTap, action: L10n.tr("Undo"), identifier: "settings.twoFingerTap")
            gestureRow("Three-finger tap", key: SyncedSetting.threeFingerTap, action: L10n.tr("Redo"), identifier: "settings.threeFingerTap")
            tapTimeoutRow(identifier: "settings.tapTimeout")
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
        } footer: {
            Text("Taps on the page of a notebook, with your fingers.")
        }
        Section {
            NavigationLink {
                KeyboardShortcutsView()
            } label: {
                HStack {
                    SettingLabel("Keyboard shortcuts", detail: "Hold the Command key on a keyboard to see them in any screen")
                    Spacer(minLength: Tokens.Spacing.s3)
                    Text(verbatim: L10n.tr("\(KeyboardShortcutList.count) shortcuts"))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .accessibilityIdentifier("settings.keyboard")
            .settingsRow("settings.keyboard")
        } header: {
            SettingsSectionHeader("Keyboard")
        }
    }

    /// Settings › Gestures and keyboard › Tap timeout: Short, Normal or Long.
    private func tapTimeoutRow(identifier: String) -> some View {
        HStack {
            SettingLabel(Text(verbatim: AO.tr("Tap timeout")), detail: Text(verbatim: AO.tr("How long a two- or three-finger tap may take")),
                         scope: .followsYou)
            Spacer(minLength: Tokens.Spacing.s3)
            Menu {
                Picker(selection: Binding(get: { settings.tapTimeout }, set: { settings.setTapTimeout($0) })) {
                    ForEach(TapTimeout.allCases) { Text(verbatim: $0.title).tag($0) }
                } label: { EmptyView() }
            } label: {
                menuValue(settings.tapTimeout.title)
            }
            .accessibilityLabel(Text(verbatim: AO.tr("Tap timeout")))
            .accessibilityValue(Text(verbatim: settings.tapTimeout.title))
            .accessibilityIdentifier(identifier)
        }
        .settingsRow(identifier)
    }

    private func gestureRow(_ title: LocalizedStringKey, key: String, action: String, identifier: String) -> some View {
        HStack {
            SettingLabel(title, scope: .followsYou)
            Spacer(minLength: Tokens.Spacing.s3)
            Menu {
                Picker(selection: flag(key)) {
                    Text(verbatim: action).tag(true)
                    Text("Nothing").tag(false)
                } label: { EmptyView() }
            } label: {
                menuValue(settings.flag(key) ? action : L10n.tr("Nothing"))
            }
            .accessibilityLabel(Text(title))
            .accessibilityValue(Text(verbatim: settings.flag(key) ? action : L10n.tr("Nothing")))
            .accessibilityIdentifier(identifier)
        }
        .settingsRow(identifier)
    }

    // MARK: PDF and ePub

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

    // MARK: Audio and AI

    @ViewBuilder private var audio: some View {
        AudioSettingsSections()
        Section {
            NavigationLink {
                SpeechSettingsView()
            } label: {
                SettingLabel(Text(speech: "Speech"), detail: Text("Transcripts, made on this device"), scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.speech")
            .settingsRow("settings.speech")
            NavigationLink(value: SettingsRoute.page(.ai)) {
                SettingLabel(Text(ai: "AI"), detail: Text("Summaries and questions about your notes"), scope: .followsYou)
            }
            .accessibilityIdentifier("settings.ai")
        } header: {
            SettingsSectionHeader(Text(ai: "Speech and AI"))
        }
        AudioStorageSection()
    }

    // MARK: Study

    @ViewBuilder private var study: some View {
        Section {
            if let newPerDay {
                Stepper(value: Binding(get: { newPerDay }, set: { setNewPerDay($0) }), in: 0...999, step: 5) {
                    HStack {
                        SettingLabel("New cards per day", detail: "For decks that use the default preset", scope: .followsYou)
                        Spacer(minLength: Tokens.Spacing.s2)
                        Text(verbatim: L10n.number(newPerDay))
                            .monospacedDigit()
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                .accessibilityIdentifier("settings.newPerDay")
                .settingsRow("settings.newPerDay")
            }
            Toggle(isOn: flag(SyncedSetting.showStreak)) {
                SettingLabel("Show streak", detail: "In Study and after a review", scope: .followsYou)
            }
            .accessibilityIdentifier("settings.streak")
            .settingsRow("settings.streak")
            StudyReminderRow()
        } header: {
            SettingsSectionHeader("Daily study")
        }
        .task(id: store.backend == nil) { newPerDay = defaultPreset?.newPerDay }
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

    /// The preset new decks use: "Default", else the first.
    private var defaultPreset: StudyPresetEntry? {
        guard let presets = try? store.backend?.study?.studyPresets(), !presets.isEmpty else { return nil }
        return presets.first { $0.name == "Default" } ?? presets.first
    }

    private func setNewPerDay(_ value: Int) {
        guard var preset = defaultPreset, let study = store.backend?.study else { return }
        preset.newPerDay = value
        do {
            try study.setStudyPreset(preset)
            newPerDay = value
            store.studyRevision += 1
        } catch {
            store.errorMessage = error.userMessage
        }
    }

    // MARK: Privacy

    @ViewBuilder private var privacy: some View {
        let value = lock.value
        Section {
            Toggle(isOn: Binding(get: { value.on }, set: { on in Task { await lock.setOn(on) } })) {
                SettingLabel(Text(verbatim: EL.tr("Lock Inkstead")), detail: Text(verbatim: lockLine), scope: .thisDevice)
            }
            .disabled(!SystemAuth.isAvailable && !value.on)
            .accessibilityIdentifier("applock.toggle")
            .settingsRow("applock.toggle")
            Toggle(isOn: Binding(get: { value.quickCapture }, set: { lock.setQuickCapture($0) })) {
                SettingLabel("Allow quick capture while locked", detail: "A new blank note opens, nothing else shows", scope: .thisDevice)
            }
            .disabled(!value.on)
            .accessibilityIdentifier("applock.quickCapture")
            .settingsRow("applock.quickCapture")
        } header: {
            SettingsSectionHeader("App lock")
        }
        Section {
            ForEach(AppLockAfter.allCases) { after in
                Button {
                    lock.setAfter(after)
                } label: {
                    HStack {
                        Text(verbatim: AppLockSettingsText.after(after))
                            .foregroundStyle(colors.onSurface)
                        Spacer()
                        if value.afterMinutes == after.rawValue {
                            Image(systemName: "checkmark")
                                .foregroundStyle(colors.accent)
                                .accessibilityHidden(true)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(value.afterMinutes == after.rawValue ? .isSelected : [])
                .accessibilityIdentifier("applock.after.\(after.rawValue)")
                .settingsRow(after == .immediately ? "applock.after" : "applock.after.\(after.rawValue)")
            }
            .disabled(!value.on)
        } header: {
            SettingsSectionHeader("Lock after")
        } footer: {
            Label {
                Text("The lock covers the app, not your files. For notebooks that must stay unreadable, use a locked notebook.")
            } icon: {
                Image(systemName: "lock")
            }
        }
        Section {
            HStack {
                SettingLabel("See what others see", detail: "The same blank screen shows in the app switcher")
                Spacer(minLength: Tokens.Spacing.s3)
                Button("Preview lock screen") { previewsLock = true }
                    .buttonStyle(.inkBar)
                    .fixedSize()
                    .accessibilityIdentifier("settings.lockPreview")
            }
            .settingsRow("settings.lockPreview")
            .fullScreenCover(isPresented: $previewsLock) {
                LockScreenPreview().inkThemed()
            }
        } header: {
            SettingsSectionHeader("Preview")
        }
        Section {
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
            SettingsSectionHeader("Encryption")
        }
        Section {
            HStack {
                SettingLabel("Usage data", detail: "Inkstead has no analytics and no tracking")
                Spacer(minLength: Tokens.Spacing.s3)
                Text("Never collected")
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .accessibilityElement(children: .combine)
            .settingsRow("settings.usage")
            // M9: crash reports, only with consent (PLT-14).
            CrashSettingsRow()
                .settingsRow("settings.crashReports")
        } header: {
            SettingsSectionHeader("What Inkstead collects")
        }
    }

    /// "Face ID, with your iPad passcode as fallback".
    private var lockLine: String {
        guard SystemAuth.isAvailable else { return EL.tr("Set a passcode for this iPad in Settings to use the app lock.") }
        guard BiometricKey.kind != nil else { return L10n.tr("With your iPad passcode") }
        return L10n.tr("\(BiometricKey.name), with your iPad passcode as fallback")
    }

    // MARK: Accessibility

    @ViewBuilder private var accessibility: some View {
        Section {
            TextSizeRow(identifier: "settings.textSize")
            Toggle(isOn: Binding(get: { display.increaseContrast }, set: { display.setIncreaseContrast($0) })) {
                SettingLabel("Increase contrast", detail: "Darker text and lines in every theme", scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.contrast")
            .settingsRow("settings.contrast")
            HStack {
                SettingLabel("Reduce motion", scope: .followsYou)
                Spacer(minLength: Tokens.Spacing.s3)
                Menu {
                    Picker(selection: flag(SyncedSetting.reduceMotion)) {
                        Text("Follows the system").tag(false)
                        Text("On").tag(true)
                    } label: { EmptyView() }
                } label: {
                    menuValue(settings.reduceMotion ? L10n.tr("On") : L10n.tr("Follows the system"))
                }
                .accessibilityLabel(Text("Reduce motion"))
                .accessibilityValue(Text(settings.reduceMotion ? "On" : "Follows the system"))
                .accessibilityIdentifier("settings.reduceMotion")
            }
            .settingsRow("settings.reduceMotion")
            tapTimeoutRow(identifier: "settings.a11yTapTimeout")
        } header: {
            SettingsSectionHeader("Seeing and moving")
        } footer: {
            Text(verbatim: AO.tr("Text size works on top of the size set in iPadOS Settings › Accessibility. With Reduce motion on, nothing slides or zooms. E-ink mode is under Appearance."))
        }
        Section {
            Toggle(isOn: flag(SyncedSetting.announceToolChanges)) {
                SettingLabel(Text(verbatim: AL.tr("Say the tool when it changes")), scope: .followsYou)
            }
            .accessibilityIdentifier("settings.announceTool")
            .settingsRow("settings.announceTool")
            Toggle(isOn: flag(SyncedSetting.announceRemoteChanges)) {
                SettingLabel(
                    Text(verbatim: AL.tr("Say when another device adds to the page")),
                    detail: Text(verbatim: AL.tr("\"New content from …\", at most every 30 seconds")), scope: .followsYou
                )
            }
            .accessibilityIdentifier("settings.announceRemote")
            .settingsRow("settings.announceRemote")
        } header: {
            SettingsSectionHeader(Text(verbatim: AL.tr("VoiceOver")))
        }
    }
}

/// "After 1 minute" and its neighbors, as the Lock after list says them.
enum AppLockSettingsText {
    static func after(_ after: AppLockAfter) -> String {
        switch after {
        case .immediately: EL.tr("Immediately")
        case .oneMinute: L10n.tr("After 1 minute")
        case .fiveMinutes: L10n.tr("After 5 minutes")
        case .fifteenMinutes: L10n.tr("After 15 minutes")
        }
    }
}

/// A short line at the foot of a settings page after a change that shows
/// nothing else (flow 11: the tips toasts).
@Observable
final class SettingsNotice {
    static let shared = SettingsNotice()
    private(set) var message: LibraryToast?

    func show(_ text: String) {
        message = LibraryToast(message: text)
    }

    func clear(_ id: UUID) {
        if message?.id == id { message = nil }
    }
}

private struct SettingsNoticeHost: View {
    @State private var notice = SettingsNotice.shared

    var body: some View {
        ZStack {
            if let toast = notice.message {
                ToastBar(toast: toast) { notice.clear(toast.id) }
                    .padding(.bottom, Tokens.Spacing.s6)
                    .transition(.inkSlide(.bottom, Tokens.Motion.toast))
                    .task(id: toast.id) {
                        guard (try? await Task.sleep(for: .seconds(3))) != nil else { return }
                        withInkExit(Tokens.Motion.toast) { notice.clear(toast.id) }
                    }
                    .onAppear { UIAccessibility.post(notification: .announcement, argument: toast.message) }
            }
        }
        .inkAnimation(Tokens.Motion.toast, value: notice.message)
    }
}
