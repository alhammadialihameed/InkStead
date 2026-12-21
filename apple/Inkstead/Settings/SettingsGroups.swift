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
        case .appearance: "circle.lefthalf.filled"
        case .pen: "pencil"
        case .toolbar: "capsule"
        case .gestures: "hand.raised"
        case .markdown: "doc.text"
        case .documents: "doc.richtext"
        case .audio: "mic"
        case .study: "graduationcap"
        case .sync: "arrow.triangle.2.circlepath"
        case .backup: "archivebox"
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
        case .syncServer, .syncLan, .syncCloud, .syncJoin: (.sync, self)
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
        #if DEBUG
        case .developer: (.about, self)
        #endif
        }
    }
}

/// The device the app runs on, for the words and the symbols that name it.
enum DeviceName {
    static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    /// "ipad" or "iphone".
    static var symbol: String { isPad ? "ipad" : "iphone" }
}

/// Where a setting lives: in the library's synced settings, so it follows
/// you to your other devices, or on this device only (UI-03).
enum SettingScope {
    case followsYou, thisDevice

    var title: String {
        switch self {
        case .followsYou: L10n.tr("Follows you")
        case .thisDevice: DeviceName.isPad ? L10n.tr("This iPad only") : L10n.tr("This iPhone only")
        }
    }

    var symbol: String {
        switch self {
        // Not the sync arrows: those name the Sync group, and read as "syncing now".
        case .followsYou: "person.wave.2"
        case .thisDevice: DeviceName.symbol
        }
    }

    /// The scope as one line of text, for the hint of an InkSlider or InkStepper row: "Follows you" in the accent.
    func line(_ colors: Tokens.Color) -> Text {
        Text("\(Image(systemName: symbol)) \(title)").foregroundColor(self == .followsYou ? colors.accent : colors.onSurfaceMuted)
    }

    /// A row's explaining line and, under it, the scope.
    func hint(_ detail: Text?, _ colors: Tokens.Color) -> Text {
        guard let detail else { return line(colors) }
        return Text("\(detail)\n\(line(colors))")
    }
}

/// "Follows you" in the accent color, or "This iPad only" in muted text,
/// under a setting's name.
struct ScopeLabel: View {
    let scope: SettingScope
    @Environment(\.inkColors) private var colors
    @Environment(\.lumenSettings) private var lumen

    var body: some View {
        if lumen {
            LumenScopePill(scope: scope)
        } else {
            classic
        }
    }

    private var classic: some View {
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
    @Environment(\.isEnabled) private var isEnabled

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
                .font(.body)
                .foregroundStyle(isEnabled ? colors.onSurface : colors.onSurfaceDisabled)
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
                .foregroundStyle(isEnabled ? colors.onSurfaceMuted : colors.onSurfaceDisabled)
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

/// The groups of the sheet as a system list, or the search results while
/// there is a query (flow 8). On a phone it is the first page of the stack
/// (inset grouped, a group opens on top); beside the open group it is the
/// split view's sidebar, where the open group is the list's selection.
struct SettingsSidebar: View {
    let query: String
    /// The open group, the sidebar's selection; nil on a phone, where a
    /// group opens on top of the list.
    let selection: Binding<SettingsGroup?>?
    let open: (SettingsEntry) -> Void

    var body: some View {
        if let selection {
            List(selection: selection) { rows(split: true) }
                .listStyle(.sidebar)
        } else {
            List { rows(split: false) }
                .listStyle(.insetGrouped)
        }
    }

    @ViewBuilder private func rows(split: Bool) -> some View {
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            Section {
                ForEach(SettingsGroup.allCases) { group in
                    Group {
                        if split {
                            NavigationLink(value: group) { label(group) }
                        } else {
                            NavigationLink(value: SettingsRoute.group(group)) { label(group) }
                        }
                    }
                    .accessibilityIdentifier(group.identifier)
                }
            }
        } else {
            SettingsSearchResults(query: query, open: open)
        }
    }

    private func label(_ group: SettingsGroup) -> some View {
        Label {
            Text(verbatim: group.title)
        } icon: {
            Image(systemName: group.symbol)
        }
        .font(.body)
    }
}

// MARK: - The pages of the groups

/// The open group's page. Pages that were already whole screens (Sync,
/// Backup, the pen, the toolbar, About) are that screen; the others are
/// built here from the settings each group holds.
struct SettingsGroupPage: View {
    @Environment(\.lumenSettings) private var lumen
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
                .navigationTitle(Text(verbatim: lumen ? group.lumenTitle : group.title))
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
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.lumenSettings) private var lumen
    /// The icon column of the tips seen, growing with the text.
    @ScaledMetric(relativeTo: .body) private var tipIcon: CGFloat = 28
    @AppStorage("study.showScratch") private var showScratch = true
    @AppStorage("study.showIntervals") private var showIntervals = true
    @AppStorage("epub.scroll") private var epubScroll = false
    @AppStorage("epub.themeChoice") private var epubTheme = EpubTheme.auto.rawValue
    @AppStorage(DocumentPreferences.bookTextKey) private var bookTextSize = DocumentPreferences.defaultBookTextSize
    @AppStorage(DocumentPreferences.pageTurnKey) private var pdfPageTurn = DocumentPreferences.PageTurn.defaultValue
    @AppStorage(DocumentPreferences.pageStripKey) private var storedPageStrip: Bool?
    @AppStorage(DocumentPreferences.offerOCRKey) private var offerScanOCR = DocumentPreferences.defaultOfferOCR
    @AppStorage(DocumentPreferences.twoFingerTapKey) private var pdfTwoFingerTap = DocumentPreferences.TwoFingerTap.defaultValue
    @State private var lock = AppLockController.shared
    @State private var tips = Tips.shared
    @State private var previewsLock = false
    @State private var newPerDay: Int?

    private var settings: AppSettings { AppSettings.shared }
    private var display: DisplaySettings { DisplaySettings.shared }

    /// A label with its button at the end; at the accessibility sizes the
    /// button goes under the label, so the label keeps the row's width (UI-21 item 2).
    private var buttonRow: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s2))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
    }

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

    // MARK: General

    /// The in-app language reads in the other direction than the one UIKit
    /// set up at launch (English to Arabic or back): the screens follow at
    /// once, the system's bars and menus only after the app opens again.
    private var languageNeedsReopen: Bool {
        let code = settings.language.resolvedCode
        let wantsRightToLeft = Locale.Language(identifier: code).characterDirection == .rightToLeft
        let opensRightToLeft = UIApplication.shared.userInterfaceLayoutDirection == .rightToLeft
        return wantsRightToLeft != opensRightToLeft
    }

    @ViewBuilder private var general: some View {
        Section {
            InkPicker(selection: Binding(get: { settings.language }, set: { settings.setLanguage($0) })) {
                ForEach(AppLanguage.allCases) { language in
                    Text(language.title).tag(language)
                }
            } label: {
                // Some bars from the system keep the old language and direction until the app reopens (Ali, A3).
                SettingLabel("Language", detail: "Works fully after you reopen the app.", scope: .followsYou)
            }
            .accessibilityIdentifier("settings.language")
            .settingsRow("settings.language")
            if languageNeedsReopen {
                // UIKit's bars and system menus keep the direction the app opened with (Ali's A3).
                Text(verbatim: L10n.tr("Works fully after you reopen the app."))
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings.language.reopen")
            }
            InkPicker(selection: Binding(get: { settings.startup }, set: { settings.setStartup($0) })) {
                ForEach(StartupChoice.allCases) { Text(verbatim: $0.title).tag($0) }
            } label: {
                SettingLabel("Open at startup", scope: .followsYou)
            }
            .accessibilityIdentifier("settings.startup")
            .settingsRow("settings.startup")
            InkToggle(isOn: flag(SyncedSetting.resume)) {
                SettingLabel("Resume where you left off", detail: "Same page as when you left the notebook", scope: .followsYou)
            }
            .accessibilityIdentifier("settings.resume")
            .settingsRow("settings.resume")
        } header: {
            SettingsSectionHeader("Language and startup")
        }
        Section {
            // No leading icon: the rows of the groups' pages have none. A
            // navigation row, as in the design: the page has the switching.
            NavigationLink(value: SettingsRoute.page(.location)) {
                SettingLabel(Text("Library location"), detail: Text(verbatim: libraryLine), scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.location")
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
            InkToggle(isOn: Binding(get: { tips.isEnabled }, set: { on in
                tips.setEnabled(on)
                SettingsNotice.shared.show(on ? L10n.tr("Tips are on. One at a time, when you meet something new.") : L10n.tr("Tips are off"))
            })) {
                SettingLabel("Show tips", detail: "One tip at a time, the first time you meet a feature. At most one each time you open the app.", scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.tips")
            .settingsRow("settings.tips")
            buttonRow {
                SettingLabel(Text(verbatim: AO.tr("Show tips again")), detail: Text(verbatim: tips.seenLine))
                Spacer(minLength: Tokens.Spacing.s3)
                InkButton(variant: .secondary) {
                    tips.reset()
                    SettingsNotice.shared.show(L10n.tr("Tips reset. They come back one at a time."))
                } label: {
                    Text("Reset")
                }
                .fixedSize()
                .disabled(tips.seen.isEmpty)
                .accessibilityLabel(Text("Reset tips"))
                .accessibilityIdentifier("settings.resetTips")
            }
            .settingsRow("settings.resetTips")
            // UI-15: the first run again.
            InkTapArea(inList: true) {
                close()
                FirstRun.shared.showAgain()
            } label: {
                HStack {
                    SettingLabel("Show the welcome again")
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("settings.welcome")
            .settingsRow("settings.welcome")
            // The sample notebook of the first run, as a new copy.
            InkTapArea(inList: true) {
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
            .disabled(!store.canAddWelcomeNotebook)
            .accessibilityIdentifier("settings.welcomeNotebook")
            .settingsRow("settings.welcomeNotebook")
            InkTapArea(inList: true, action: openSystemSettings) {
                HStack {
                    // The system app is "Settings" on iPhone and iPad alike.
                    SettingLabel("Open Settings", detail: "Permissions for the microphone, camera and photos")
                    Spacer()
                    Image(systemName: "arrow.up.forward")
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .contentShape(Rectangle())
            }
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
                            .frame(width: tipIcon)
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
            if lumen {
                // Lumen: Light, Dark and Automatic, with Paper as Light's warm look; the same setTheme.
                LumenThemeCard()
                    .settingsRow("settings.theme")
            } else {
                ThemeCards()
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text("Theme"))
                    .accessibilityIdentifier("settings.theme")
                    .settingsRow("settings.theme")
            }
        } header: {
            SettingsSectionHeader("Theme", scope: lumen ? nil : .followsYou)
        }
        if lumen {
            Section { LumenPageSwitches() }
        } else {
            Section {
                let darkPages = Binding(get: { settings.darkPages }, set: { settings.setDarkPages($0) })
                // design/dark-pages.md: Keep light keeps pages white, Dark turns them dark gray.
                Group {
                    if typeSize.isAccessibilitySize {
                        // The segments no longer fit beside the name: a menu picker.
                        InkPicker(selection: darkPages) {
                            Text("Keep light").tag(false)
                            Text("Dark").tag(true)
                        } label: {
                            SettingLabel("Pages in dark theme", detail: "Ink colors never change in your files", scope: .followsYou)
                        }
                        .accessibilityIdentifier("settings.darkPages")
                    } else {
                        HStack {
                            SettingLabel("Pages in dark theme", detail: "Ink colors never change in your files", scope: .followsYou)
                            Spacer(minLength: Tokens.Spacing.s3)
                            InkSegmentedControl(Text("Pages in dark theme"), selection: darkPages, segments: [
                                InkSegment(false, Text("Keep light")), InkSegment(true, Text("Dark")),
                            ])
                            .fixedSize()
                            .accessibilityIdentifier("settings.darkPages")
                        }
                    }
                }
                .settingsRow("settings.darkPages")
            } header: {
                SettingsSectionHeader("Dark theme")
            }
        }
        eyeComfort
        Section {
            InkToggle(isOn: Binding(get: { display.eink }, set: { display.setEink($0) })) {
                SettingLabel(Text(display: "E-ink mode"), detail: Text("No animation, high contrast, larger buttons"), scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.eink")
            .settingsRow("settings.eink")
            TextSizeRow(identifier: "settings.appTextSize")
        } header: {
            SettingsSectionHeader("Text and display")
        }
        if lumen && UIApplication.shared.supportsAlternateIcons {
            Section {
                LumenAppIconPicker()
                    .settingsRow("settings.appIcon")
            } header: {
                Text(verbatim: LumenSettingsStrings.tr("App Icon"))
            }
        }
        // UI-27: the fonts this library keeps, and the catalog.
        FontsInLibrarySection(library: store.backend)
    }

    private enum ComfortMode: Hashable { case off, on, scheduled }

    @ViewBuilder private var eyeComfort: some View {
        let value = settings.eyeComfort
        let mode: ComfortMode = !value.on ? .off : (value.scheduled ? .scheduled : .on)
        Section {
            let comfort = Binding(get: { mode }, set: { (next: ComfortMode) in
                var v = settings.eyeComfort
                v.on = next != .off
                if next != .off { v.scheduled = next == .scheduled }
                settings.setEyeComfort(v)
            })
            Group {
                if typeSize.isAccessibilitySize {
                    // Off | On | Scheduled no longer fits beside the name: a menu picker.
                    InkPicker(selection: comfort) {
                        Text(verbatim: DL.tr("Off")).tag(ComfortMode.off)
                        Text(verbatim: DL.tr("On")).tag(ComfortMode.on)
                        Text("Scheduled").tag(ComfortMode.scheduled)
                    } label: {
                        SettingLabel(Text(display: "Eye comfort"), scope: .followsYou)
                    }
                    .accessibilityIdentifier("settings.eyeComfort")
                } else {
                    HStack {
                        SettingLabel(Text(display: "Eye comfort"), scope: .followsYou)
                        Spacer(minLength: Tokens.Spacing.s3)
                        InkSegmentedControl(Text(display: "Eye comfort"), selection: comfort, segments: [
                            InkSegment(ComfortMode.off, Text(verbatim: DL.tr("Off"))), InkSegment(ComfortMode.on, Text(verbatim: DL.tr("On"))),
                            InkSegment(ComfortMode.scheduled, Text("Scheduled")),
                        ])
                        .fixedSize()
                        .accessibilityIdentifier("settings.eyeComfort")
                    }
                }
            }
            .settingsRow("settings.eyeComfort")
            NavigationLink(value: SettingsRoute.page(.eyeComfort)) {
                HStack {
                    SettingLabel("Schedule", detail: "Used when Eye comfort is set to Scheduled", scope: .followsYou)
                    Spacer(minLength: Tokens.Spacing.s3)
                    Group {
                        if display.eyeComfortSunset {
                            Text(verbatim: L10n.tr("Sunset to sunrise"))
                        } else {
                            Text(verbatim: "\(clock(value.fromMinute)) – \(clock(value.toMinute))")
                                .environment(\.layoutDirection, .leftToRight)
                        }
                    }
                    .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .accessibilityIdentifier("settings.eyeSchedule")
            .settingsRow("settings.eyeSchedule")
            InkSlider(Text("Warmth"), value: Binding(get: { value.strength }, set: { s in
                var v = settings.eyeComfort
                v.strength = s
                settings.setEyeComfort(v)
            }), in: 0.1...1, step: 0.05, valueText: Text(value.strength, format: .percent.precision(.fractionLength(0))),
                      hint: SettingScope.followsYou.line(colors))
            .accessibilityIdentifier("settings.warmth")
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
            // Apple Pencil is an iPad's: no such row on an iPhone (flow 8, QA-8-4).
            if DeviceName.isPad {
                InkTapArea(inList: true) {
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
            }
        } header: {
            SettingsSectionHeader("Gestures")
        } footer: {
            Text("Taps on the page of a notebook, with your fingers.")
        }
        Section {
            NavigationLink {
                KeyboardShortcutsView().settingsDone()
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
        InkPicker(selection: Binding(get: { settings.tapTimeout }, set: { settings.setTapTimeout($0) })) {
            ForEach(TapTimeout.allCases) { Text(verbatim: $0.title).tag($0) }
        } label: {
            SettingLabel(Text(verbatim: AO.tr("Tap timeout")), detail: Text(verbatim: AO.tr("How long a two- or three-finger tap may take")),
                         scope: .followsYou)
        }
        .accessibilityIdentifier(identifier)
        .settingsRow(identifier)
    }

    private func gestureRow(_ title: LocalizedStringKey, key: String, action: String, identifier: String) -> some View {
        InkPicker(selection: flag(key)) {
            Text(verbatim: action).tag(true)
            Text("Nothing").tag(false)
        } label: {
            SettingLabel(title, scope: .followsYou)
        }
        .accessibilityIdentifier(identifier)
        .settingsRow(identifier)
    }

    // MARK: PDF and ePub

    @ViewBuilder private var documents: some View {
        Section {
            InkPicker(selection: $epubTheme) {
                ForEach(EpubTheme.allCases) { theme in
                    Text(theme.title).tag(theme.rawValue)
                }
            } label: {
                SettingLabel("Theme for new books", scope: .thisDevice)
            }
            .onChange(of: epubTheme) { _, value in
                // Automatic is stored as no choice, as the reader does.
                if value == EpubTheme.auto.rawValue { UserDefaults.standard.removeObject(forKey: "epub.themeChoice") }
            }
            .accessibilityIdentifier("settings.epubTheme")
            .settingsRow("settings.epubTheme")
            InkPicker(selection: $bookTextSize) {
                ForEach(DocumentPreferences.bookTextSizes, id: \.self) { size in
                    Text(Double(size) / 100, format: .percent).tag(size)
                }
            } label: {
                SettingLabel("Text size for new books", scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.bookTextSize")
            .settingsRow("settings.bookTextSize")
            InkToggle(isOn: $epubScroll) {
                SettingLabel("Scroll instead of pages", scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.epubScroll")
            .settingsRow("settings.epubScroll")
        } header: {
            SettingsSectionHeader("ePub")
        } footer: {
            Text("For books you open for the first time. Each book keeps the text size, theme and page turn you chose in it.")
        }
        Section {
            InkPicker(selection: $pdfPageTurn) {
                Text("Scroll").tag(DocumentPreferences.PageTurn.scroll)
                Text("Page by page").tag(DocumentPreferences.PageTurn.pages)
            } label: {
                SettingLabel("Page turn", scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.pdfPageTurn")
            .settingsRow("settings.pdfPageTurn")
            InkToggle(isOn: Binding(
                get: { DocumentPreferences.pageStripDefault(stored: storedPageStrip, isNarrow: !DeviceName.isPad) },
                set: { storedPageStrip = $0 }
            )) {
                SettingLabel("Show the page strip", scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.pdfPageStrip")
            .settingsRow("settings.pdfPageStrip")
            InkToggle(isOn: $offerScanOCR) {
                SettingLabel("Offer to recognize text in scans", scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.offerScanOCR")
            .settingsRow("settings.offerScanOCR")
            InkPicker(selection: $pdfTwoFingerTap) {
                Text("Nothing").tag(DocumentPreferences.TwoFingerTap.nothing)
                Text("Undo").tag(DocumentPreferences.TwoFingerTap.undo)
                Text("Show or hide the page strip").tag(DocumentPreferences.TwoFingerTap.pages)
            } label: {
                SettingLabel("Two-finger tap in a PDF", scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.pdfTwoFingerTap")
            .settingsRow("settings.pdfTwoFingerTap")
        } header: {
            SettingsSectionHeader("PDF")
        }
    }

    // MARK: Audio and AI

    @ViewBuilder private var audio: some View {
        AudioSettingsSections()
        Section {
            NavigationLink {
                SpeechSettingsView().settingsDone()
            } label: {
                SettingLabel(Text(speech: "Speech"), detail: Text("Transcripts, made on this device"), scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.speech")
            .settingsRow("settings.speech")
            if !lumen {
                NavigationLink(value: SettingsRoute.page(.ai)) {
                    SettingLabel(Text(ai: "AI"), detail: Text("Summaries and questions about your notes"), scope: .followsYou)
                }
                .accessibilityIdentifier("settings.ai")
            }
        } header: {
            SettingsSectionHeader(lumen ? Text(speech: "Speech") : Text(ai: "Speech and AI"))
        }
        AudioStorageSection()
    }

    // MARK: Study

    @ViewBuilder private var study: some View {
        Section {
            if let newPerDay {
                InkStepper(Text("New cards per day"), value: Binding(get: { newPerDay }, set: { setNewPerDay($0) }), in: 0...999, step: 5,
                           hint: SettingScope.followsYou.hint(Text("For decks that use the default preset"), colors))
                .accessibilityIdentifier("settings.newPerDay")
                .settingsRow("settings.newPerDay")
            }
            InkToggle(isOn: flag(SyncedSetting.showStreak)) {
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
            InkToggle(isOn: $showScratch) { SettingLabel(Text(s: "Show scratch area"), scope: .thisDevice) }
                .accessibilityIdentifier("settings.studyScratch")
                .settingsRow("settings.studyScratch")
            InkToggle(isOn: $showIntervals) { SettingLabel(Text(s: "Show next interval on buttons"), scope: .thisDevice) }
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
            InkToggle(isOn: Binding(get: { value.on }, set: { on in Task { await lock.setOn(on) } })) {
                SettingLabel(Text(verbatim: EL.tr("Lock Inkstead")), detail: Text(verbatim: lockLine), scope: .thisDevice)
            }
            .disabled(!SystemAuth.isAvailable && !value.on)
            .accessibilityIdentifier("applock.toggle")
            .settingsRow("applock.toggle")
            InkToggle(isOn: Binding(get: { value.quickCapture }, set: { on in Task { await lock.setQuickCapture(on) } })) {
                SettingLabel("Allow quick capture while locked", detail: "A new blank note opens, nothing else shows", scope: .thisDevice)
            }
            .disabled(!value.on)
            .accessibilityIdentifier("applock.quickCapture")
            .settingsRow("applock.quickCapture")
            // Flow 8: one value row in App lock, as the other choices of the sheet; Lumen: the board's segments.
            Group {
                if lumen {
                    LumenLockAfterRow(controller: lock)
                } else {
                    InkPicker(selection: Binding(get: { AppLockAfter(rawValue: value.afterMinutes) ?? .immediately }, set: { after in Task { await lock.setAfter(after) } })) {
                        ForEach(AppLockAfter.allCases) { Text(verbatim: AppLockSettingsText.after($0)).tag($0) }
                    } label: {
                        SettingLabel(Text(verbatim: EL.tr("Lock after")), scope: .thisDevice)
                    }
                }
            }
            .disabled(!value.on)
            .accessibilityIdentifier("applock.after")
            .settingsRow("applock.after")
        } header: {
            // From the Encryption table, where the key lives with its Arabic and Dutch: the default table has no
            // "App lock", so the classic header stayed English in Arabic (design review of #1115).
            SettingsSectionHeader(Text(verbatim: EL.tr("App lock")))
        } footer: {
            Text(verbatim: L10n.tr("The lock covers the whole app, its widgets' contents and the app switcher. Files stay readable in the Files app; encrypt notes for that. Without a device passcode the lock can't be turned on."))
        }
        Section {
            InkTapArea(inList: true) {
                previewsLock = true
            } label: {
                HStack {
                    SettingLabel(Text(verbatim: L10n.tr("Preview lock screen")), detail: Text("The same blank screen shows in the app switcher"))
                    Spacer(minLength: Tokens.Spacing.s3)
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("settings.lockPreview")
            .settingsRow("settings.lockPreview")
            .fullScreenCover(isPresented: $previewsLock) {
                LockScreenPreview().inkThemed()
            }
        } header: {
            SettingsSectionHeader("See what others see")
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
            // Spec 10 PLT-13: per feature, what can leave the device.
            NavigationLink {
                PrivacyDataView().settingsDone()
            } label: {
                SettingLabel(Text(verbatim: L10n.tr("What leaves this device")), detail: Text("Inkstead has no analytics and no tracking"))
            }
            .accessibilityIdentifier("settings.usage")
            .settingsRow("settings.usage")
            // M9: crash reports, only with consent (PLT-14).
            CrashSettingsRow()
                .settingsRow("settings.crashReports")
        } header: {
            SettingsSectionHeader("Usage data")
        }
    }

    /// "Face ID, with your iPad passcode as fallback", naming this device.
    private var lockLine: String {
        let pad = DeviceName.isPad
        guard SystemAuth.isAvailable else {
            return pad ? EL.tr("Set a passcode for this iPad in Settings to use the app lock.")
                : EL.tr("Set a passcode for this iPhone in Settings to use the app lock.")
        }
        guard BiometricKey.kind != nil else { return pad ? L10n.tr("With your iPad passcode") : L10n.tr("With your iPhone passcode") }
        return pad ? L10n.tr("\(BiometricKey.name), with your iPad passcode as fallback")
            : L10n.tr("\(BiometricKey.name), with your iPhone passcode as fallback")
    }

    // MARK: Accessibility

    @ViewBuilder private var accessibility: some View {
        Section {
            TextSizeRow(identifier: "settings.textSize")
            // System, On or Off (flow 8, spec 09 UI-22): the system's setting until set here.
            InkPicker(selection: Binding(get: { display.contrast }, set: { display.setContrast($0) })) {
                ForEach(A11yChoice.allCases) { Text(verbatim: $0.title).tag($0) }
            } label: {
                SettingLabel("Increase contrast", detail: "Darker text and lines in every theme", scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.contrast")
            .settingsRow("settings.contrast")
            InkPicker(selection: Binding(get: { settings.motionChoice }, set: { settings.setMotionChoice($0) })) {
                ForEach(A11yChoice.allCases) { Text(verbatim: $0.title).tag($0) }
            } label: {
                SettingLabel(Text("Reduce motion"), detail: Text(verbatim: L10n.tr("Crossfades instead of slides and springs")), scope: .followsYou)
            }
            .accessibilityIdentifier("settings.reduceMotion")
            .settingsRow("settings.reduceMotion")
            // pf-apple: the glass bars and panels as solid surfaces, System / On / Off like the two above.
            InkPicker(selection: Binding(get: { display.transparency }, set: { display.setTransparency($0) })) {
                ForEach(A11yChoice.allCases) { Text(verbatim: $0.title).tag($0) }
            } label: {
                SettingLabel(Text(verbatim: L10n.tr("Reduce transparency")),
                             detail: Text(verbatim: L10n.tr("Solid bars and panels instead of glass")), scope: .thisDevice)
            }
            .accessibilityIdentifier("settings.reduceTransparency")
            .settingsRow("settings.reduceTransparency")
            InkToggle(isOn: flag(SyncedSetting.colorBlindMarks)) {
                SettingLabel(Text(verbatim: L10n.tr("Colors for color blindness")),
                             detail: Text(verbatim: L10n.tr("Highlight colors also get a shape, so they are told apart by more than hue")),
                             scope: .followsYou)
            }
            .accessibilityIdentifier("settings.colorBlind")
            .settingsRow("settings.colorBlind")
            tapTimeoutRow(identifier: "settings.a11yTapTimeout")
        } header: {
            SettingsSectionHeader("Seeing and moving")
        } footer: {
            Text(verbatim: DeviceName.isPad
                ? AO.tr("Text size works on top of the size set in iPadOS Settings › Accessibility. With Reduce motion on, nothing slides or zooms. E-ink mode is under Appearance.")
                : AO.tr("Text size works on top of the size set in iOS Settings › Accessibility. With Reduce motion on, nothing slides or zooms. E-ink mode is under Appearance."))
        }
        Section {
            InkToggle(isOn: flag(SyncedSetting.announceToolChanges)) {
                SettingLabel(Text(verbatim: AL.tr("Say the tool when it changes")), scope: .followsYou)
            }
            .accessibilityIdentifier("settings.announceTool")
            .settingsRow("settings.announceTool")
            InkToggle(isOn: flag(SyncedSetting.announceRemoteChanges)) {
                SettingLabel(
                    Text(verbatim: AL.tr("Say when another device adds to the page")),
                    detail: Text(verbatim: AL.tr("\"New content from …\", at most every 30 seconds")), scope: .followsYou
                )
            }
            .accessibilityIdentifier("settings.announceRemote")
            .settingsRow("settings.announceRemote")
            InkToggle(isOn: flag(SyncedSetting.readHandwriting)) {
                SettingLabel(Text(verbatim: L10n.tr("Read recognized handwriting aloud")),
                             detail: Text(verbatim: L10n.tr("A page says what its handwriting was recognized as")), scope: .followsYou)
            }
            .accessibilityIdentifier("settings.readHandwriting")
            .settingsRow("settings.readHandwriting")
        } header: {
            SettingsSectionHeader(Text(verbatim: AL.tr("VoiceOver")))
        }
    }
}

extension A11yChoice {
    /// "System", "On" or "Off", as the Accessibility rows say them.
    var title: String {
        switch self {
        case .system: L10n.tr("System")
        case .on: L10n.tr("On")
        case .off: L10n.tr("Off")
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
