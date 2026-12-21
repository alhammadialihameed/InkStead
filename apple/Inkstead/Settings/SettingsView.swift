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
    /// Flow 8: Pen and handwriting › Check your pen.
    case penTest
    /// Flow 7: what the first run's "Choose how to sync" leads to: the
    /// server address, the same Wi-Fi only, or a provider's sign-in.
    case syncServer, syncLan
    case syncCloud(CloudService)
    /// Sync and devices › Join a library from another device: the camera for the other device's code, from the
    /// first run's "From another device".
    case syncJoin
    #if DEBUG
    /// Settings › Developer: the Lumen flags (Debug builds only).
    case developer
    #endif
}

/// Where the settings sheet's navigation stack can go: a group (on a phone,
/// where the groups open on top of their list) or a page of a group.
enum SettingsRoute: Hashable {
    case group(SettingsGroup)
    case page(SettingsPage)
}

/// The settings sheet of flow 8: the fourteen groups of UI-03 as the
/// sidebar of a split view, with the search field and its results, and the
/// open group as the detail. On a phone the list is the first page and a
/// group opens on top of it.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    @State private var group: SettingsGroup
    @State private var path: [SettingsRoute]
    @State private var query = ""
    /// A row of the open group a search result scrolls to.
    @State private var jump: String?
    /// The row a search result led to, on the search highlight for a moment.
    @State private var highlight: String?

    private let start: SettingsPage?

    init(page: SettingsPage? = nil) {
        start = page
        let group = page?.place.group ?? .general
        let push = page?.place.push.map { [SettingsRoute.page($0)] } ?? []
        // A phone's sheet is narrow: start with the list, so the first
        // frame doesn't build the split view only to drop it.
        let phone = UIDevice.current.userInterfaceIdiom == .phone
        _group = State(initialValue: group)
        _compact = State(initialValue: phone)
        _path = State(initialValue: phone && page != nil ? [.group(group)] + push : push)
    }

    @Environment(\.dynamicTypeSize) private var typeSize
    /// The open Duo: the sheet is centred on the window, so the hinge runs down its middle.
    @Environment(\.foldOffset) private var foldOffset
    @State private var width: CGFloat?
    /// The list and the open group are not side by side: the sheet is too
    /// narrow, or the text too large for the list's width. A sheet's size
    /// class says little on an iPad, so this goes by the sheet's width.
    @State private var compact: Bool
    @State private var measured = false

    private var narrow: Bool? {
        // On an iPhone a split view always collapses, even in a sheet wide enough for both (the open Duo's is 653
        // pt): it would open on General with no list. So a phone keeps the stack.
        // The open Duo gets the two halves (`foldHalves`), whatever the text size: one list across the sheet would
        // sit on the hinge (#747; M12f Duo: Audio and AI centred on it).
        width.map { foldOffset == nil && (UIDevice.current.userInterfaceIdiom == .phone || $0 < Self.splitWidth || typeSize.isAccessibilitySize) }
    }

    private var settings: AppSettings { AppSettings.shared }
    /// Settings in the Lumen design (LumenFlags.settings, off by default): the same pages, rows and saved settings in
    /// the board's look. Off, the sheet is as it was.
    private var lumen: Bool { LumenFlags.shared.settings }
    /// The canvas behind the list and the pages: Lumen's grouped canvas, or the classic surfaces.
    private func canvas(sidebar: Bool) -> Color {
        lumen ? colors.surfaceGrouped : (sidebar ? colors.surfaceSunken : colors.surface)
    }
    /// The narrowest sheet that holds the list and a group side by side.
    private static let splitWidth: CGFloat = 640

    var body: some View {
        Group {
            if compact {
                NavigationStack(path: $path) {
                    sidebar(selection: nil)
                        .scrollContentBackground(.hidden)
                        .background(canvas(sidebar: false).ignoresSafeArea())
                        .navigationTitle(Text("Settings"))
                        .navigationBarTitleDisplayMode(.large)
                        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search settings"))
                        .settingsDone()
                        .navigationDestination(for: SettingsRoute.self, destination: destination)
                }
            } else if foldOffset != nil, let width {
                foldHalves(width: width)
            } else {
                NavigationSplitView(columnVisibility: .constant(.all)) {
                    sidebar(selection: Binding(get: { group }, set: { if let next = $0 { select(next) } }))
                        .scrollContentBackground(.hidden)
                        .background(canvas(sidebar: true).ignoresSafeArea())
                        .navigationTitle(Text("Settings"))
                        .modifier(SettingsSidebarSearch(lumen: lumen, query: $query))
                        .toolbar(removing: .sidebarToggle)
                        .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 360)
                } detail: {
                    NavigationStack(path: $path) {
                        page(group)
                            .navigationDestination(for: SettingsRoute.self, destination: destination)
                    }
                    .id(group)
                }
                .navigationSplitViewStyle(.balanced)
            }
        }
        .environment(\.lumenSettings, lumen)
        .environment(\.selectSettingsGroup, select)
        .environment(\.closeSettings, { dismiss() })
        .environment(\.settingsDone, { dismiss() })
        .environment(\.pushSettingsPage) { page in path.append(.page(page)) }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: narrow, initial: false) { _, narrow in
            guard let narrow else { return }
            let first = !measured
            measured = true
            guard narrow != compact else { return }
            compact = narrow
            if lumen, path.first == .page(.ai) {
                group = .audio
                return
            }
            if narrow {
                // The list starts the stack; a group opens on top of it. On
                // opening, only a page asked for opens its group.
                path = !first || start != nil ? [.group(group)] + path : []
            } else if case .group(let open) = path.first {
                group = open
                path.removeFirst()
            }
        }
        .onChange(of: group) { _, group in
            if group == .sync { Perf.begin("open sync settings") }
        }
        // A new language rebuilds the sheet's navigation: UIKit keeps the
        // title and the row direction it had, so without this the sheet
        // stays right-to-left with the old title after Arabic → Dutch.
        // The open group and page live in this view and survive.
        // By the language itself: "System" becoming that same language elsewhere changes nothing here (#1230).
        .id(settings.languageCode)
    }

    /// The open Duo (folds.md: nothing across the hinge): the list in the half before the fold, the open group in the
    /// half after it. A split view would collapse on a phone (`narrow`), so the two columns are laid out here.
    private func foldHalves(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            NavigationStack {
                sidebar(selection: Binding(get: { group }, set: { if let next = $0 { select(next) } }))
                    .scrollContentBackground(.hidden)
                    .background(canvas(sidebar: true).ignoresSafeArea())
                    .navigationTitle(Text("Settings"))
                    .navigationBarTitleDisplayMode(.inline)
                    .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search settings"))
            }
            .frame(width: (width / 2).rounded())
            NavigationStack(path: $path) {
                page(group)
                    .navigationDestination(for: SettingsRoute.self, destination: destination)
            }
            .id(group)
            .frame(maxWidth: .infinity)
        }
    }

    /// The list of groups: the Lumen list with its tiles, or the classic one.
    @ViewBuilder private func sidebar(selection: Binding<SettingsGroup?>?) -> some View {
        if lumen {
            LumenSettingsSidebar(query: query, selection: selection, aiSelected: path.first == .page(.ai), open: open)
        } else {
            SettingsSidebar(query: query, selection: selection, open: open)
        }
    }

    /// A group's page: its name as the large title of the bar, and Done.
    private func page(_ group: SettingsGroup) -> some View {
        SettingsGroupPage(group: group, jump: $jump, highlight: $highlight)
            .scrollContentBackground(.hidden)
            .background(canvas(sidebar: false).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.large)
            .settingsDone()
    }

    @ViewBuilder private func destination(_ route: SettingsRoute) -> some View {
        switch route {
        case .group(let group): page(group)
        case .page(let page): pageView(page).settingsDone()
        }
    }

    @ViewBuilder private func pageView(_ page: SettingsPage) -> some View {
        switch page {
        case .sync: SyncSettingsView()
        case .location: LibraryLocationView()
        case .eyeComfort: EyeComfortSettingsView()
        case .toolbar: ToolbarCustomizeView(inSettings: true)
        case .canvas: CanvasSettingsView()
        case .audio: AudioSettingsView()
        case .ai: AISettingsView()
        case .backup: BackupSettingsView()
        case .encryption: EncryptionSettingsView()
        case .appLock: AppLockSettingsView()
        case .crashReports: CrashReportsSettingsView()
        case .about: AboutView()
        case .penTest: PenTestView()
        case .syncServer: TurnOnSyncView()
        case .syncLan: LanOnlySetupView()
        case .syncCloud(let service): CloudSyncSetupView(service: service)
        case .syncJoin: JoinLibraryView()
        #if DEBUG
        case .developer:
            LumenDeveloperPage()
                .scrollContentBackground(.hidden)
                .background(canvas(sidebar: false).ignoresSafeArea())
        #endif
        }
    }

    /// Opens a group: beside the list, or on top of it on a phone.
    private func select(_ next: SettingsGroup) {
        if compact {
            path = [.group(next)]
        } else {
            group = next
            path = []
        }
    }

    /// Opens a search result: its group, then its page or its row.
    private func open(_ entry: SettingsEntry) {
        query = ""
        if lumen, case .page(.ai) = entry.target {
            if !compact { group = .audio }
            path = [.page(.ai)]
            return
        }
        select(entry.group)
        switch entry.target {
        case .group: break
        case .page(let page): path.append(.page(page))
        case .row(let id):
            // After the group's page is there.
            DispatchQueue.main.async { jump = id }
        }
    }
}

private struct SettingsDoneKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    /// Closes the settings sheet from its Done button; nil outside the sheet.
    var settingsDone: (() -> Void)? {
        get { self[SettingsDoneKey.self] }
        set { self[SettingsDoneKey.self] = newValue }
    }
}

extension View {
    /// The sheet's one Done, in the bar of every page of the settings sheet
    /// (the detail column beside the list, or each page on a phone), so the
    /// sheet can be closed from any page. Nothing outside the sheet.
    func settingsDone() -> some View {
        modifier(SettingsDoneButton())
    }
}

private struct SettingsDoneButton: ViewModifier {
    @Environment(\.settingsDone) private var done

    func body(content: Content) -> some View {
        content.toolbar {
            if let done {
                // The trailing end of the bar on every page: on the iPhone Duo's cover the system moves the bar's
                // items into a column beside the tab bar, where a confirmation action did not show on a group's page
                // (only Back did; r23). One item for every Settings page, so the pages can't differ.
                ToolbarItem(placement: .topBarTrailing) {
                    InkBarButton(action: done) {
                        Text("Done")
                            .fontWeight(.semibold)
                            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("settings.done")
                }
            }
        }
    }
}

/// Settings › About: app version and the version of the Rust core, which
/// proves the binding works.
struct AboutView: View {
    var title: String = L10n.tr("About")
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?
    /// Lumen lists Developer with the groups; the classic sheet keeps it here.
    @Environment(\.lumenSettings) private var lumen
    @State private var addedPerfNotebook = false

    var body: some View {
        List {
            Section {
                row("Version", value: AppInfo.version, identifier: "about.appVersion")
                row("Core", value: CoreBridge.version(), identifier: "about.coreVersion")
                // The license by its name (flow 8, set-about); the source address is the owner's to add.
                row("License", value: "GPL-3.0", identifier: "about.source")
                NavigationLink {
                    LicensesView().settingsDone()
                } label: {
                    HStack {
                        Text("Licenses")
                        Spacer()
                        Text(verbatim: L10n.tr("\(LicenseList.entries.count + CoreCrates.all.count) libraries"))
                            .foregroundStyle(.inkMuted)
                    }
                }
                .accessibilityIdentifier("about.licenses")
                .settingsRow("about.licenses")
            }
            if lumen {
                Section {
                    ForEach(LumenGuide.allCases, id: \.self) { guide in
                        NavigationLink {
                            LumenGuidePage(guide: guide)
                        } label: {
                            Text(verbatim: guide.title)
                        }
                        .accessibilityIdentifier("about.\(guide.rawValue)")
                    }
                }
            }
            if AppInfo.isTestBuild {
                // TestFlight and debug builds only: what the owner's iPad check needs (docs/perf/ipad-check.md).
                Section {
                    InkTapArea(inList: true) {
                        store?.addPerfNotebook()
                        addedPerfNotebook = true
                    } label: {
                        HStack {
                            Text("Add the performance notebook")
                            Spacer()
                            if addedPerfNotebook {
                                Image(systemName: "checkmark").foregroundStyle(.inkMuted)
                            }
                        }
                    }
                    .disabled(store == nil || addedPerfNotebook)
                    .accessibilityIdentifier("about.perfNotebook")
                } header: {
                    Text("For testers")
                } footer: {
                    Text("50 pages of handwriting, the same on every device, for checking scrolling, zooming and writing.")
                }
            }
            #if DEBUG
            if !lumen { LumenDeveloperSection() }
            #endif
            Section {
                Text("Inkstead is free software, licensed under the GNU General Public License, version 3 or later.")
                    .font(.footnote)
                    .foregroundStyle(.inkMuted)
            }
        }
        .navigationTitle(Text(verbatim: title))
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
    /// A TestFlight or debug build, not the App Store's: testers' tools show.
    static var isTestBuild: Bool {
        #if DEBUG
        return true
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }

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
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content
            .id(id)
            // The highlighter's yellow, mixed into the row as one solid color.
            .listRowBackground(highlight == id ? colors.surfaceRaised.mix(with: Tokens.Ink.hlYellow, by: 0.25) : nil)
    }
}
