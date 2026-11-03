// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// A page of the settings sheet to open directly.
enum SettingsPage: Hashable {
    case sync
    /// M8: where the library lives, from the first run's "In a folder you choose".
    case location
    // Pages a settings search result opens (UI-03 item 3).
    case eyeComfort, toolbar, canvas, audio, ai, backup, encryption, appLock, crashReports, about
}

/// The settings sheet, in the order of UI-03: General, Appearance, this
/// device's toolbar and e-ink mode, pen, Markdown and the knowledge features,
/// audio and AI, Sync and devices with the library's place and backup,
/// Privacy (encrypted notes, app lock, crash reports), and About.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(LibraryStore.self) private var store

    @State private var path: [SettingsPage]
    @State private var query = ""
    /// A row of the first page a search result scrolls to.
    @State private var jump: String?
    /// The row a search result led to, on the search highlight for a moment.
    @State private var highlight: String?

    init(page: SettingsPage? = nil) {
        _path = State(initialValue: page.map { [$0] } ?? [])
    }

    private var settings: AppSettings { AppSettings.shared }

    /// "Off", or the server's host.
    private var backupStatus: String {
        _ = BackupScheduler.shared.revision
        guard let config = store.backend?.backupConfig(), config.isSetUp else { return L10n.tr("Off") }
        return URL(string: config.url)?.host() ?? config.url
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                List {
                    if !query.isEmpty {
                        SettingsSearchResults(query: query, open: open)
                    } else {
                        Section {
                            Picker(selection: Binding(get: { settings.language }, set: { settings.setLanguage($0) })) {
                                ForEach(AppLanguage.allCases) { language in
                                    Text(language.title).tag(language)
                                }
                            } label: {
                                Label("Language", systemImage: "globe")
                            }
                            .accessibilityIdentifier("settings.language")
                            .settingsRow("settings.language")
                            Button {
                                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            } label: {
                                Label("Open iOS Settings", systemImage: "gear")
                            }
                            // UI-15: the first run again.
                            Button {
                                dismiss()
                                FirstRun.shared.showAgain()
                            } label: {
                                Label("Show the welcome again", systemImage: "hand.wave")
                            }
                            .accessibilityIdentifier("settings.welcome")
                            .settingsRow("settings.welcome")
                        } header: {
                            Text("General")
                        } footer: {
                            Text("The app changes language at once. Menus from the system follow after the next launch.")
                        }
                        Section {
                            Picker(selection: Binding(get: { settings.theme }, set: { theme in InkMotion.themeSwitch { settings.setTheme(theme) } })) {
                                ForEach(AppTheme.allCases) { theme in
                                    Text(theme.title).tag(theme)
                                }
                            } label: {
                                Label("Theme", systemImage: "circle.lefthalf.filled")
                            }
                            .accessibilityIdentifier("settings.theme")
                            .settingsRow("settings.theme")
                            // design/dark-pages.md: Paper keeps pages white, Tinted turns them dark gray.
                            Picker(selection: Binding(get: { settings.darkPages }, set: { settings.setDarkPages($0) })) {
                                Text("Paper").tag(false)
                                Text("Tinted").tag(true)
                            } label: {
                                Label("Pages in dark theme", systemImage: "doc.richtext")
                            }
                            .accessibilityIdentifier("settings.darkPages")
                            .settingsRow("settings.darkPages")
                            NavigationLink {
                                EyeComfortSettingsView()
                            } label: {
                                HStack {
                                    Label { Text(display: "Eye comfort") } icon: { Image(systemName: "sun.haze") }
                                    Spacer()
                                    Text(verbatim: settings.eyeComfort.on ? DL.tr("On") : DL.tr("Off"))
                                        .foregroundStyle(.inkMuted)
                                }
                            }
                            .accessibilityIdentifier("settings.eyeComfort")
                        } header: {
                            Text("Appearance")
                        } footer: {
                            Text(display: "Theme, language, dark pages and eye comfort follow you to your other devices when sync is on.")
                        }
                        Section {
                            NavigationLink {
                                ToolbarCustomizeView()
                            } label: {
                                Label { Text(display: "Toolbar") } icon: { Image(systemName: "slider.horizontal.3") }
                            }
                            .accessibilityIdentifier("settings.toolbar")
                            Toggle(isOn: Binding(get: { DisplaySettings.shared.eink }, set: { DisplaySettings.shared.setEink($0) })) {
                                Label { Text(display: "E-ink mode") } icon: { Image(systemName: "circle.righthalf.filled") }
                            }
                            .accessibilityIdentifier("settings.eink")
                            .settingsRow("settings.eink")
                        } header: {
                            Text(display: "This device")
                        } footer: {
                            Text(display: "E-ink mode turns off animations and shows black on white with larger buttons, for e-paper screens. The toolbar and e-ink mode are kept on this device only.")
                        }
                        CanvasSettingsSection()
                        KnowledgeSettingsSection()
                            .settingsRow("settings.knowledge")
                        AudioSettingsSection()
                        // Speech sits inside Speech and AI (AUD-08, AUD-20).
                        AISettingsSection()
                        Section {
                            NavigationLink(value: SettingsPage.sync) {
                                HStack {
                                    Label("Sync and devices", systemImage: "arrow.triangle.2.circlepath")
                                    Spacer()
                                    Text(verbatim: store.syncInfo.isEnabled ? store.syncInfo.health.title : L10n.tr("Off"))
                                        .foregroundStyle(.inkMuted)
                                }
                            }
                            .accessibilityIdentifier("settings.sync")
                            NavigationLink {
                                LibraryLocationView()
                            } label: {
                                HStack {
                                    Label("Library location", systemImage: "folder")
                                    Spacer()
                                    Text(verbatim: LibraryStore.isInFolder ? (LibraryPlace.folder?.name ?? "") : LibraryLocationView.onThisDevice)
                                        .foregroundStyle(.inkMuted)
                                }
                            }
                            .accessibilityIdentifier("settings.location")
                            NavigationLink {
                                BackupSettingsView()
                            } label: {
                                HStack {
                                    Label("Backup", systemImage: "archivebox")
                                    Spacer()
                                    Text(verbatim: backupStatus)
                                        .foregroundStyle(.inkMuted)
                                }
                            }
                            .accessibilityIdentifier("settings.backup")
                        }
                        // M8 and M9: what keeps notes private, together (UI-03).
                        Section {
                            NavigationLink {
                                EncryptionSettingsView()
                            } label: {
                                HStack {
                                    Label(EL.tr("Encrypted notes"), systemImage: "lock")
                                    Spacer()
                                    Text(verbatim: store.encryption.summary)
                                        .foregroundStyle(.inkMuted)
                                }
                            }
                            .accessibilityIdentifier("settings.encryption")
                            NavigationLink {
                                AppLockSettingsView()
                            } label: {
                                HStack {
                                    Label(EL.tr("App lock"), systemImage: "lock.iphone")
                                    Spacer()
                                    Text(verbatim: AppLockController.shared.value.on ? EL.tr("On") : EL.tr("Off"))
                                        .foregroundStyle(.inkMuted)
                                }
                            }
                            .accessibilityIdentifier("settings.appLock")
                            // M9: crash reports, only with consent (PLT-14).
                            CrashSettingsRow()
                        } header: {
                            Text("Privacy")
                        }
                        Section {
                            NavigationLink {
                                AboutView()
                            } label: {
                                Label("About", systemImage: "info.circle")
                            }
                            .accessibilityIdentifier("settings.about")
                        }
                    }
                }
                .environment(\.settingsHighlight, highlight)
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search settings"))
                .onChange(of: jump) { _, id in
                    guard let id else { return }
                    // After the list is back from the results.
                    DispatchQueue.main.async {
                        proxy.scrollTo(id, anchor: .top)
                        jump = nil
                        highlight = id
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                            if highlight == id { highlight = nil }
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: path) { old, new in
                if new.contains(.sync), !old.contains(.sync) { Perf.begin("open sync settings") }
            }
            .navigationDestination(for: SettingsPage.self) { page in
                switch page {
                case .sync: SyncSettingsView()
                case .location: LibraryLocationView()
                case .eyeComfort: EyeComfortSettingsView()
                case .toolbar: ToolbarCustomizeView()
                case .canvas: CanvasSettingsView()
                case .audio: AudioSettingsView()
                case .ai: AISettingsView()
                case .backup: BackupSettingsView()
                case .encryption: EncryptionSettingsView()
                case .appLock: AppLockSettingsView()
                case .crashReports: CrashReportsSettingsView()
                case .about: AboutView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        // A new language rebuilds the sheet's navigation: UIKit keeps the
        // title and the row direction it had, so without this the sheet
        // stays right-to-left with the old title after Arabic → Dutch.
        // The open page (`path`) lives in this view and survives.
        .id(settings.language)
    }

    /// Opens a search result: its page, or its row on the first page.
    private func open(_ entry: SettingsEntry) {
        query = ""
        switch entry.target {
        case .page(let page): path.append(page)
        case .row(let id): jump = id
        }
    }
}

/// Settings › About: app version and the version of the Rust core, which
/// proves the binding works.
struct AboutView: View {
    var body: some View {
        List {
            Section {
                row("Version", value: AppInfo.version, identifier: "about.appVersion")
                row("Core", value: CoreBridge.version(), identifier: "about.coreVersion")
            }
            Section {
                Text("Inkstead is free software, licensed under the GNU General Public License, version 3 or later.")
                    .font(.footnote)
                    .foregroundStyle(.inkMuted)
            }
        }
        .navigationTitle("About")
    }

    private func row(_ title: LocalizedStringKey, value: String, identifier: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(verbatim: value)
                .foregroundStyle(.inkMuted)
                .textSelection(.enabled)
                .accessibilityIdentifier(identifier)
        }
    }
}

enum AppInfo {
    /// "0.1.0 (1)", from the bundle's version and build number.
    static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}

#Preview {
    SettingsView()
        .environment(LibraryStore(backend: StubLibraryBackend.shared))
        .inkThemed()
}

private struct SettingsHighlightKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    /// The first-page row a settings search result led to.
    var settingsHighlight: String? {
        get { self[SettingsHighlightKey.self] }
        set { self[SettingsHighlightKey.self] = newValue }
    }
}

extension View {
    /// A row of the first Settings page that search can lead to: it can be
    /// scrolled to and is marked for a moment when a result opens it (flow 8).
    func settingsRow(_ id: String) -> some View {
        modifier(SettingsRowMark(id: id))
    }
}

private struct SettingsRowMark: ViewModifier {
    let id: String
    @Environment(\.settingsHighlight) private var highlight

    func body(content: Content) -> some View {
        content
            .id(id)
            .listRowBackground(highlight == id ? Tokens.Ink.hlYellow.opacity(0.25) : nil)
    }
}
