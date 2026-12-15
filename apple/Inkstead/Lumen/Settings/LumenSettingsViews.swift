// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// MARK: - The list of groups

/// The Lumen list of groups (board settings.js `navRows`): six cards of rows, each group with its coloured tile, or
/// the search results while there is a query. On a phone it is the first page of the stack and a group
/// opens on top; beside the open group (iPad) the open row is tint-soft with the accent edge and its name in the
/// accent. Same identifiers and the same navigation as `SettingsSidebar`.
struct LumenSettingsSidebar: View {
    let query: String
    /// The open group; nil on a phone, where a group opens on top of the list.
    let selection: Binding<SettingsGroup?>?
    let aiSelected: Bool
    let open: (SettingsEntry) -> Void

    @Environment(\.inkColors) private var colors

    @Environment(LibraryStore.self) private var store: LibraryStore?
    @State private var ai = AIState()

    var body: some View {
        List {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                ForEach(Array(LumenSettingsRoot.sections.enumerated()), id: \.offset) { _, groups in
                    Section {
                        // The cards are the raised surface on the grouped canvas (board `.list`), also in the
                        // sidebar column, whose own row fill is the system's gray.
                        ForEach(groups) { group in
                            if group == .study {
                                aiRow.listRowBackground(colors.surfaceRaised)
                            }
                            row(group).listRowBackground(colors.surfaceRaised)
                        }
                    }
                }
                #if DEBUG
                Section { developerRow.listRowBackground(colors.surfaceRaised) }
                #endif
            } else {
                SettingsSearchResults(query: query, open: open)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Spacing.s3)
        .accessibilityIdentifier("lumen.settings.list")
        .readsAIState(libraryAI(store?.backend), into: $ai)
    }

    @ViewBuilder private var aiRow: some View {
        let engine = libraryAI(store?.backend)?.engineConfig(nil)
        let state = ai.enabled && !ai.managedOff ? DL.tr("On") : DL.tr("Off")
        let detail = ai.enabled && !ai.managedOff && engine?.engine != .off
            ? [state, engine?.engine.title].compactMap { $0 }.joined(separator: " · ") : state
        let label = LumenSettingsRowLabel(title: Text(ai: "AI"), symbol: "sparkles", hue: .purple,
                                          isSelected: aiSelected, inset: selection != nil, detail: Text(verbatim: detail))
        if selection == nil {
            NavigationLink(value: SettingsRoute.page(.ai)) { label }
                .listRowInsets(Self.phoneRowInsets)
                .accessibilityIdentifier("settings.group.ai")
        } else {
            InkTapArea(inList: true) {
                open(SettingsEntry(title: AIL10n.tr("AI"), group: .audio, synonyms: "", target: .page(.ai)))
            } label: { label }
            .listRowInsets(EdgeInsets(top: 2, leading: Tokens.Spacing.s1, bottom: 2, trailing: Tokens.Spacing.s1))
            .accessibilityAddTraits(aiSelected ? .isSelected : [])
            .accessibilityIdentifier("settings.group.ai")
        }
    }

    /// A phone's row: the 44 pt label with 4 pt above and below, the board's 52 pt row (kit `.row`); the list's own
    /// insets made it 74 pt.
    static let phoneRowInsets = EdgeInsets(top: 4, leading: Tokens.Spacing.s4, bottom: 4, trailing: Tokens.Spacing.s4)

    @ViewBuilder private func row(_ group: SettingsGroup) -> some View {
        if let selection {
            let isSelected = selection.wrappedValue == group && !aiSelected
            InkTapArea(inList: true) {
                selection.wrappedValue = group
            } label: {
                LumenSettingsGroupLabel(group: group, isSelected: isSelected, inset: true)
            }
            .listRowInsets(EdgeInsets(top: 2, leading: Tokens.Spacing.s1, bottom: 2, trailing: Tokens.Spacing.s1))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier(group.identifier)
        } else {
            NavigationLink(value: SettingsRoute.group(group)) {
                LumenSettingsGroupLabel(group: group, isSelected: false, inset: false)
            }
            .listRowInsets(Self.phoneRowInsets)
            .accessibilityIdentifier(group.identifier)
        }
    }

    #if DEBUG
    /// Settings › Developer (Debug builds only): the Lumen flags.
    @ViewBuilder private var developerRow: some View {
        let label = LumenSettingsRowLabel(title: Text(verbatim: LumenStrings.tr("Developer")),
                                          symbol: "hammer.fill", hue: .slate, isSelected: false, inset: selection != nil)
        if selection == nil {
            NavigationLink(value: SettingsRoute.page(.developer)) { label }
                .accessibilityIdentifier("settings.developer")
        } else {
            InkTapArea(inList: true) {
                open(SettingsEntry(title: LumenStrings.tr("Developer"), group: .about, synonyms: "", target: .page(.developer)))
            } label: {
                label
            }
            .listRowInsets(EdgeInsets(top: 2, leading: Tokens.Spacing.s1, bottom: 2, trailing: Tokens.Spacing.s1))
            .accessibilityIdentifier("settings.developer")
        }
    }
    #endif
}

/// The iPad sidebar's search. Classic Settings keeps the system's sidebar field. Lumen draws its own header, as the
/// board does (settings.js `pl-side`): "Settings" as a 24 pt title on the leading side and the search field on the
/// fill, its prompt in the muted text color. The system field on the iOS 26 sidebar glass drew its prompt at about
/// 1.2:1 (design review of #1115).
struct SettingsSidebarSearch: ViewModifier {
    let lumen: Bool
    var contrast = LumenControlContrast()
    @Binding var query: String

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .title) private var titleSize: CGFloat = 24

    func body(content: Content) -> some View {
        if lumen {
            content
                .toolbar(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                        Text("Settings")
                            .font(.system(size: titleSize, weight: .bold))
                            .foregroundStyle(colors.onSurface)
                            .accessibilityAddTraits(.isHeader)
                        InkSearchField(Text("Search settings"), text: $query, cancelLabel: Text("Cancel"),
                                       fieldIdentifier: "settings.search.field", softFill: !contrast.needsEdge)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .padding(.top, Tokens.Spacing.s4)
                    .padding(.bottom, Tokens.Spacing.s2)
                }
        } else {
            content.searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search settings"))
        }
    }
}

extension SettingsGroup {
    var lumenTitle: String {
        guard self == .audio else { return title }
        switch AppSettings.shared.languageCode {
        case "nl": return "Audio en spraak"
        case "ar": return "الصوت والكلام"
        default: return "Audio and speech"
        }
    }
}

/// A group's row on the Lumen list: its tile and name.
private struct LumenSettingsGroupLabel: View {
    let group: SettingsGroup
    let isSelected: Bool
    let inset: Bool

    @Environment(LibraryStore.self) private var store: LibraryStore?

    /// The boards show a value only where it is the group's state at a glance: Sync (and AI, passed by its own row).
    /// The other groups' current settings stay on their pages.
    private var detail: Text? {
        switch group {
        case .sync: store.map { Text(verbatim: $0.syncInfo.health.title) }
        default: nil
        }
    }


    var body: some View {
        LumenSettingsRowLabel(title: Text(verbatim: group.lumenTitle), symbol: group.lumenTile.symbol, hue: group.lumenTile.hue,
                              isSelected: isSelected, inset: inset, detail: detail)
    }
}

/// Layout rules for Lumen Settings rows at accessibility text sizes: moving the tile above
/// the title gives long group names like "Appearance" the full row width.
enum LumenSettingsRowLayout {
    static func stacksTile(_ typeSize: DynamicTypeSize) -> Bool {
        typeSize.isAccessibilitySize
    }
}

/// A row with a coloured tile (kit css.js `.row`, `.row-icon`): the tile, the name in medium, 52 pt at the default
/// text size. Chosen (iPad, beside the open group): tint-soft with the 1.5 pt accent edge, the name semibold in the
/// accent; the fill crossfades in `quick`, at once in e-ink mode.
struct LumenSettingsRowLabel: View {
    let title: Text
    let symbol: String
    let hue: LumenTileHue
    let isSelected: Bool
    /// The row pads itself (iPad, where it draws its own selection edge to edge); a phone's row has the list's insets.
    let inset: Bool
    var detail: Text? = nil
    var contrast = LumenControlContrast()

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 48
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        let stacked = LumenSettingsRowLayout.stacksTile(typeSize)
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        LumenSettingsTile(symbol, hue: hue)
                        Spacer(minLength: 0)
                        if inset {
                            Image(systemName: "chevron.forward")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(colors.onSurfaceMuted)
                                .accessibilityHidden(true)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        title
                            .font(.body.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? colors.accent : colors.onSurface)
                            .lineLimit(wrappingAtLargeSizes: 2)
                            .minimumScaleFactor(0.8)
                            .allowsTightening(true)
                        if let detail {
                            detail.font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                                .lineLimit(wrappingAtLargeSizes: 2)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                }
                .padding(.vertical, Tokens.Spacing.s2)
            } else {
                HStack(spacing: Tokens.Spacing.s3) {
                    LumenSettingsTile(symbol, hue: hue)
                    VStack(alignment: .leading, spacing: 2) {
                        title
                            .font(.body.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? colors.accent : colors.onSurface)
                            .lineLimit(wrappingAtLargeSizes: 2)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .padding(.vertical, inset ? 6 : 0)
                    Spacer(minLength: 0)
                    // The board's `.row-value`: the group's state at the trailing edge, before the chevron.
                    if let detail {
                        detail.font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
                            .lineLimit(1)
                            .layoutPriority(-1)
                    }
                    // The iPad's rows end in a chevron, as on the board; a phone's NavigationLink draws its own.
                    if inset {
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .padding(.horizontal, inset ? Tokens.Spacing.s3 : 0)
        // A phone's row takes the list's own height and padding (52 pt with the tile); an iPad's pads itself.
        .frame(maxWidth: .infinity, minHeight: inset ? rowHeight : 44, alignment: .leading)
        .inkSelected(isSelected, in: shape, selectedFill: colors.tintSoft, edgeWidth: contrast.edgeWidth)
        .contentShape(shape)
        .inkAnimation(Tokens.Motion.quick.named, value: isSelected)
    }
}

// MARK: - Where a setting lives

/// "Follows you" or "This iPad only" as the board's small badge beside a setting's name (settings.js `pl-scope`):
/// Follows you on the accent container, this device on the sunken fill.
struct LumenScopePill: View {
    let scope: SettingScope
    @Environment(\.inkColors) private var colors

    var body: some View {
        let follows = scope == .followsYou
        Text(verbatim: scope.title)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(follows ? colors.onAccentContainer : colors.onSurfaceMuted)
            .lineLimit(wrappingAtLargeSizes: 1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(follows ? colors.accentContainer : colors.surfaceSunken)) // selected-edge: a label, not a state
    }
}

// MARK: - Theme

/// Settings › Appearance in Lumen (board settings.js `appearance`): three small pages without names, Light, Dark and
/// Automatic, over one segmented control that names them, with the choice's state line and "Follows you" under it, and Paper as Light's warm look. A change crossfades the
/// window once (theme-switch, 350 ms; the Reduce Motion fade; at once in e-ink mode), through the same
/// `AppSettings.setTheme` as the classic theme cards.
struct LumenThemeCard: View {
    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme
    private var settings: AppSettings { AppSettings.shared }

    /// The line under the control (board `pl-tstate`): what the choice does, and for Automatic what it shows now.
    private func state(_ segment: LumenThemeSegment) -> String {
        switch segment {
        case .light: LumenSettingsStrings.tr("Always light")
        case .dark: LumenSettingsStrings.tr("Always dark")
        case .automatic: scheme == .dark ? LumenSettingsStrings.tr("Follows iOS. Now Dark")
            : LumenSettingsStrings.tr("Follows iOS. Now Light")
        }
    }

    var body: some View {
        let theme = settings.theme
        let segment = LumenThemeSegment(theme)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: Tokens.Spacing.s3) {
                ForEach(LumenThemeSegment.allCases) { choice in
                    LumenThemePreview(segment: choice, isOn: choice == segment)
                }
            }
            .accessibilityHidden(true)
            InkSegmentedControl(Text("Theme"), selection: Binding(get: { segment }, set: { next in
                guard next != segment else { return }
                InkMotion.themeSwitch { settings.setTheme(next.theme(paper: theme == .paper)) }
            }), segments: LumenThemeSegment.allCases.map { InkSegment($0, $0.title) })
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .accessibilityIdentifier("settings.theme.segments")
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                Text(verbatim: state(segment))
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("settings.theme.state")
                Spacer(minLength: Tokens.Spacing.s2)
                LumenScopePill(scope: .followsYou)
            }
        }
        .padding(.vertical, Tokens.Spacing.s2)
    }
}

struct LumenPageSwitches: View {
    private var settings: AppSettings { AppSettings.shared }

    private var keepLightTitle: String {
        switch settings.languageCode {
        case "nl": "Pagina’s licht houden"
        case "ar": "إبقاء الصفحات فاتحة"
        default: "Keep pages light"
        }
    }

    var body: some View {
        let theme = settings.theme
        let segment = LumenThemeSegment(theme)
        InkToggle(isOn: Binding(get: { !settings.darkPages }, set: { settings.setDarkPages(!$0) })) {
            SettingLabel(Text(verbatim: keepLightTitle), detail: Text("Ink colors never change in your files"), scope: .followsYou)
        }
        .accessibilityIdentifier("settings.darkPages")
        .settingsRow("settings.darkPages")
        InkToggle(isOn: Binding(get: { theme == .paper }, set: { on in
            InkMotion.themeSwitch { settings.setTheme(LumenThemeSegment.theme(from: theme, paper: on)) }
        })) {
            // Dimmed outside Light, with the reason in its line instead of the description.
            SettingLabel(Text(verbatim: LumenSettingsStrings.tr("Warm paper look")),
                         detail: Text(verbatim: segment == .light ? LumenSettingsStrings.tr("Cream interface and pages in Light.")
                                        : LumenSettingsStrings.tr("Only in Light")), scope: .followsYou)
        }
        .disabled(segment != .light)
        .accessibilityIdentifier("settings.theme.paper")
    }
}

/// A small page in a theme's colors (board `pl-tprev`); Automatic is half light, half dark. The chosen one has the
/// accent ring with a gap.
private struct LumenThemePreview: View {
    let segment: LumenThemeSegment
    let isOn: Bool

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 96

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(spacing: Tokens.Spacing.s2) {
            ZStack {
                switch segment {
                case .light: page(Tokens.light)
                case .dark: page(Tokens.dark)
                case .automatic:
                    HStack(spacing: 0) {
                        page(Tokens.light)
                        page(Tokens.dark)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipShape(shape)
            .overlay(shape.strokeBorder(colors.outlineStrong, lineWidth: 0.5))
            .padding(3)
            .overlay {
                if isOn {
                    RoundedRectangle(cornerRadius: Tokens.Radius.l + 3, style: .continuous)
                        .strokeBorder(colors.accent, lineWidth: 2.5)
                }
            }
        }
        .inkAnimation(Tokens.Motion.quick.named, value: isOn)
    }

    /// The window in a theme: its grouped canvas, a sheet of paper and two lines of text.
    private func page(_ theme: Tokens.Color) -> some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack(alignment: .topLeading) {
                theme.surfaceGrouped
                UnevenRoundedRectangle(topLeadingRadius: 10, topTrailingRadius: 10, style: .continuous)
                    .fill(theme.surfaceRaised)
                    .frame(width: w * 0.72, height: h * 0.86)
                    .offset(x: w * 0.14, y: h * 0.14)
                Capsule().fill(theme.onSurface).frame(width: w * 0.46, height: 5).offset(x: w * 0.24, y: h * 0.28)
                Capsule().fill(theme.onSurfaceMuted).frame(width: w * 0.3, height: 5).offset(x: w * 0.24, y: h * 0.4)
            }
        }
        // A picture of a page: it doesn't mirror.
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - App lock

/// Lock after as the board's segments (settings.js `privacy`): Right away, 1, 5 and 15 min. At the accessibility text
/// sizes the segmented control becomes a menu. It saves through the same `AppLockController.setAfter`, which asks
/// for Face ID or the passcode when the lock gets weaker.
struct LumenLockAfterRow: View {
    let controller: AppLockController

    var body: some View {
        let after = AppLockAfter(rawValue: controller.value.afterMinutes) ?? .immediately
        // Beside the name while it fits, then under it; each segment keeps its words on one line until even that
        // doesn't fit (then the larger text sizes make it a menu).
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s3) {
                label
                Spacer(minLength: Tokens.Spacing.s2)
                control(after).fixedSize()
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                label
                control(after).fixedSize()
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                label
                control(after)
            }
        }
    }

    /// What a segment does: the classic picker's call, which asks first when the lock gets weaker.
    static func choose(_ after: AppLockAfter, on controller: AppLockController) async {
        await controller.setAfter(after)
    }

    private var label: some View {
        SettingLabel(Text(verbatim: EL.tr("Lock after")), scope: .thisDevice)
    }

    private func control(_ after: AppLockAfter) -> some View {
        InkSegmentedControl(Text(verbatim: EL.tr("Lock after")), selection: Binding(get: { after }, set: { next in
            Task { await Self.choose(next, on: controller) }
        }), segments: AppLockAfter.allCases.map {
            InkSegment($0, Text(verbatim: LumenLockAfterText.short($0)), spokenTitle: Text(verbatim: AppLockSettingsText.after($0)))
        })
    }
}

// MARK: - Developer

#if DEBUG
/// Settings › Developer (Debug builds only, never in Release): the Lumen flags, one switch per area, including
/// `extraPlaces`, so a tester's build can toggle every area and place.
struct LumenDeveloperPage: View {
    var body: some View {
        List { LumenDeveloperSection() }
            .navigationTitle(Text(verbatim: LumenStrings.tr("Developer")))
    }
}
#endif
