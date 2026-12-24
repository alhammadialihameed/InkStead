// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The first run in the Lumen design (boards ipad/FirstRun, iphone/FirstRun, motion/InkMark; gen/places/firstrun.js),
/// behind `LumenFlags.firstRun`. The same steps, choices, identifiers and endings as `FirstRunView` (UI-15, flow 11,
/// flow 7 Choose A4): what the first run decides is still `FirstRun.shared` and `onFinish`, exactly as before. Only the
/// look moves: the welcome is the one place where the Lumen light fills the page, with the mark drawn as one stroke,
/// and the steps after it share one centred layout with step dots and Continue at the bottom.
struct LumenFirstRunView: View {
    let onFinish: (SettingsPage?) -> Void

    enum Step: Int, CaseIterable { case welcome, place, hand, sync }
    enum Place: CaseIterable { case device, iCloud, folder, pair }

    @Environment(\.scenePhase) private var scenePhase
    @State private var hasDrive = false
    @State private var step: Step = .welcome
    @State private var place: Place = .device
    /// Same Wi-Fi first and chosen, as on the board: it needs nothing set up. The choice itself works as before.
    @State private var choice: SyncChoice = {
        var choice = SyncChoice.current
        choice.pick(.lan)
        return choice
    }()
    /// "Not now", the sync step's last row, is chosen: the button then says Not now and leaves sync off.
    @State private var syncOff = false
    /// The bottom of the welcome's last line (under Start), in global coordinates, so the aura's rings stay below it.
    @State private var startBottom: CGFloat?
    /// The welcome's language list on an iPhone (O1).
    @State private var choosesLanguage = false
    /// The welcome's pieces have arrived (rise, one after another).
    @State private var welcomeShown = false
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    /// iPad and wide windows take the iPad sizes of the board; an iPhone the iPhone ones.
    private var wide: Bool { sizeClass == .regular }

    @ScaledMetric(relativeTo: .largeTitle) private var headlineWide: CGFloat = 60
    @ScaledMetric(relativeTo: .largeTitle) private var headlineNarrow: CGFloat = 40
    @ScaledMetric(relativeTo: .title) private var titleWide: CGFloat = 34
    @ScaledMetric(relativeTo: .title) private var titleNarrow: CGFloat = 30
    @ScaledMetric(relativeTo: .subheadline) private var promiseWide: CGFloat = 14.5
    @ScaledMetric(relativeTo: .subheadline) private var promiseNarrow: CGFloat = 14
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.inkEInk) private var eink

    private var promiseSize: CGFloat { wide ? promiseWide : promiseNarrow }

    var body: some View {
        ZStack {
            if step == .welcome {
                welcome
            } else {
                steps
            }
        }
        .lumenCanvas(.plain)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            let available = await Task.detached {
                ICloudContainer.isConfigured && ICloudContainer.isAvailable && ICloudContainer.containerURL() != nil
            }.value
            guard !Task.isCancelled else { return }
            hasDrive = available
            if !available, place == .iCloud {
                place = .device
                go(to: .place)
            }
        }
        // A container, so the controls keep their own ids.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding")
    }

    /// The step dots' place: none on the welcome, which has no count (QA-11-5).
    static func dotIndex(_ step: Step) -> Int? {
        step == .welcome ? nil : step.rawValue - 1
    }

    // MARK: Welcome

    /// The welcome, centred in the page as on the board (its column is centred top to bottom), over the aura.
    private var welcome: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    markTile
                        .lumenStagger(0, shown: welcomeShown)
                    LumenScribble()
                        .frame(width: wide ? 320 : 260, height: 90)
                        .padding(.top, wide ? 16 : 12)
                        .padding(.bottom, wide ? 4 : 2)
                    Text(LumenFirstRunStrings.tr("Welcome to Inkstead"))
                        .font(wide ? .footnote.weight(.semibold) : .caption2.weight(.semibold))
                        .textCase(.uppercase)
                        .tracking(wide ? 0.8 : 0.55)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(colors.accent)
                        .padding(.top, wide ? 10 : 8)
                        .lumenStagger(1, shown: welcomeShown)
                    headline
                        .padding(.top, 12)
                        .lumenStagger(2, shown: welcomeShown)
                    promises
                        .padding(.top, wide ? 22 : 18)
                    languageButton
                        .padding(.top, wide ? 14 : 8)
                        .lumenStagger(4, shown: welcomeShown)
                    buttons
                        .padding(.top, wide ? 10 : 6)
                        .lumenStagger(5, shown: welcomeShown)
                    footer
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { startBottom = $0 }
                        .padding(.top, 14)
                        .lumenStagger(6, shown: welcomeShown)
                }
                .frame(maxWidth: wide ? 720 : 370)
                .padding(.horizontal, Tokens.Spacing.s6)
                .padding(.top, Tokens.Spacing.s6)
                .padding(.bottom, wide ? 40 + Tokens.Spacing.s6 : 30 + Tokens.Spacing.s6)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { LumenFirstRunAura(wide: wide, ringsBelow: startBottom) }
        .onAppear { welcomeShown = true }
    }

    /// The brand tile (`sb-mark`, the Lumen Arch icon): 76 on an iPad, 66 on an iPhone, radius 21, its arch drawn in
    /// as one stroke, with a soft tint shadow under it.
    private var markTile: some View {
        LumenBrandTile(side: wide ? 76 : 66, radius: 21) {
            LumenInkMark(onTile: true)
        }
        .shadow(color: colors.glow, radius: 20, y: 18)
    }

    /// "Your notes, by pen," and "in plain files." in the board's gradient (`fr-grad`): bold, tight, read as one
    /// heading. With Increase Contrast the second line is the solid accent.
    private var headline: some View {
        let size = wide ? headlineWide : headlineNarrow
        return VStack(spacing: 0) {
            Text(LumenFirstRunStrings.tr("Your notes, by pen,"))
                .foregroundStyle(colors.onSurface)
            Text(LumenFirstRunStrings.tr("in plain files."))
                .foregroundStyle(headlineFill)
        }
        .font(.system(size: size, weight: .bold))
        .tracking(wide ? -2.4 : -1.4)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("onboarding.headline")
    }

    private var headlineFill: AnyShapeStyle {
        if contrast == .increased || eink { return AnyShapeStyle(colors.accent) }
        let stops = scheme == .dark ? LumenFirstRunArt.headlineDark : LumenFirstRunArt.headlineLight
        return AnyShapeStyle(LinearGradient(colors: stops, startPoint: .leading, endPoint: .trailing))
    }

    /// Flow 11: what the sentence means, in three lines with their icons. Each is true of the app today: every
    /// notebook is a plain file, it works without a network, and Settings › Import brings notes from other apps.
    /// On an iPad three columns side by side (26 apart, at most 220 each, 14.5 medium), under each other when the
    /// text is too large for that; on an iPhone a list (14 medium).
    private var promises: some View {
        Group {
            if wide {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 26) { promiseItems(columns: true) }
                    VStack(alignment: .leading, spacing: 9) { promiseItems(columns: false) }
                }
            } else {
                VStack(alignment: .leading, spacing: 9) { promiseItems(columns: false) }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.promises")
    }

    private func promiseItems(columns: Bool) -> some View {
        ForEach(Array(Self.promises.enumerated()), id: \.offset) { index, promise in
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: promise.icon)
                    .font(.system(size: promiseSize + 3.5, weight: .semibold))
                    .foregroundStyle(colors.accent)
                    .accessibilityHidden(true)
                Text(promise.text)
                    .font(.system(size: promiseSize, weight: .medium))
                    .foregroundStyle(colors.onSurface)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: columns ? 220 : nil, alignment: .leading)
            .lumenStagger(3 + index, shown: welcomeShown)
        }
    }

    private static var promises: [(icon: String, text: LocalizedStringKey)] {
        [
        ("book.closed", "Every notebook is a file you can open without us"),
        ("wifi", "Works offline, syncs when you want it to"),
        ("square.and.arrow.down", "Bring your notes from the app you use now"),
        ]
    }

    static func returningTitle(language: String) -> String {
        switch language {
        case "nl": "Ik gebruik Inkstead al"
        case "ar": "أستخدم Inkstead بالفعل"
        default: "I already use Inkstead"
        }
    }

    @ViewBuilder private var buttons: some View {
        if wide && !typeSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { welcomeActions(inRow: true) }
                    .fixedSize(horizontal: true, vertical: false)
                stackedActions
            }
        } else {
            stackedActions
        }
    }

    private var stackedActions: some View {
        VStack(spacing: 10) { welcomeActions(inRow: false) }
            .frame(maxWidth: wide ? 460 : .infinity)
    }

    @ViewBuilder private func welcomeActions(inRow: Bool) -> some View {
        InkButton {
            place = .device
            go(to: .place)
        } label: {
            Text(verbatim: LumenFirstRunStrings.tr("Start"))
                .font(.headline)
                .frame(minWidth: inRow ? 188 : nil, maxWidth: inRow ? nil : .infinity, minHeight: 52)
        }
        .shadow(color: contrast == .increased || eink ? .clear : colors.glow, radius: 14, y: 8)
        .accessibilityIdentifier("onboarding.start")
        InkButton(variant: .secondary) {
            place = .pair
            go(to: .hand)
        } label: {
            Text(verbatim: Self.returningTitle(language: AppSettings.shared.language.resolvedCode))
                .font(.headline)
                .padding(.horizontal, 8)
                .frame(maxWidth: inRow ? nil : .infinity, minHeight: 52)
        }
        .accessibilityIdentifier("onboarding.returning")
    }

    private var footer: some View {
        Text(verbatim: LumenFirstRunStrings.tr("No account. No tracking."))
            .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 7)
            .accessibilityIdentifier("onboarding.privacy")
    }

    /// The languages the app speaks, each in itself.
    private var languages: [AppLanguage] { AppLanguage.allCases.filter { $0 != .system } }

    /// The language in use, named in itself.
    private var currentLanguage: AppLanguage {
        AppLanguage(rawValue: AppSettings.shared.language.resolvedCode) ?? .en
    }

    /// The welcome's quiet language button (O1): the app's own language setting, as in Settings › General.
    /// A menu on an iPad; on an iPhone a short sheet with the list.
    @ViewBuilder private var languageButton: some View {
        let label = Label { Text(currentLanguage.title) } icon: { Image(systemName: "globe") }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(colors.accent)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        if UIDevice.current.userInterfaceIdiom == .pad {
            InkMenuButton {
                ForEach(languages) { language in
                    InkMenuItemButton { AppSettings.shared.setLanguage(language) } label: {
                        if language == currentLanguage {
                            Label { Text(language.title) } icon: { Image(systemName: "checkmark") }
                        } else {
                            Text(language.title)
                        }
                    }
                }
            } label: { label }
            .accessibilityIdentifier("onboarding.language")
        } else {
            InkButton(variant: .quiet) { choosesLanguage = true } label: { label }
                .accessibilityIdentifier("onboarding.language")
                .sheet(isPresented: $choosesLanguage) {
                    NavigationStack {
                        List(languages) { language in
                            InkTapArea {
                                AppSettings.shared.setLanguage(language)
                                choosesLanguage = false
                            } label: {
                                HStack {
                                    Text(language.title).foregroundStyle(colors.onSurface)
                                    Spacer()
                                    if language == currentLanguage {
                                        Image(systemName: "checkmark").foregroundStyle(colors.accent)
                                    }
                                }
                                .frame(minHeight: Tokens.Size.hitTarget)
                                .contentShape(Rectangle())
                            }
                            .accessibilityAddTraits(language == currentLanguage ? .isSelected : [])
                        }
                        .navigationTitle(Text("Language"))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                InkButton(variant: .quiet) { choosesLanguage = false } label: { Text("Done") }
                            }
                        }
                    }
                    .presentationDetents([.medium, .large])
                    .inkThemed()
                }
        }
    }

    // MARK: The steps

    /// The steps' shared layout: the bar, then a centred column (620 on an iPad, 370 on an iPhone) with the dots,
    /// the title and line, the choices, and Continue pinned to the bottom.
    private var steps: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(spacing: Tokens.Spacing.s6) {
                    if let index = Self.dotIndex(step) {
                        LumenStepDots(count: 3, current: index)
                            .accessibilityIdentifier("onboarding.dots")
                    }
                    stepContent
                }
                .frame(maxWidth: wide ? 620 : 370)
                .padding(.horizontal, Tokens.Spacing.s6)
                .padding(.top, wide ? max(Tokens.Spacing.s4, 70 - Tokens.Size.toolbarHeight) : Tokens.Spacing.s6)
                .padding(.bottom, Tokens.Spacing.s8)
                .frame(maxWidth: .infinity)
                .id(step)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let bottom = bottomButton {
                    bottom
                        .frame(maxWidth: wide ? 620 : 370)
                        .padding(.horizontal, Tokens.Spacing.s6)
                        .padding(.top, Tokens.Spacing.s6)
                        .padding(.bottom, Tokens.Spacing.s4)
                        .frame(maxWidth: .infinity)
                        .background(colors.surface.ignoresSafeArea(edges: .bottom))
                }
            }
        }
    }

    @ViewBuilder private var stepContent: some View {
        switch step {
        case .welcome: EmptyView()
        case .place: places
        case .hand: HandStep(onContinue: afterHand, onSkip: afterHand, lumen: true)
        case .sync: sync
        }
    }

    /// Continue at the bottom of a step. The hand step keeps its own, which waits for a hand.
    private var bottomButton: AnyView? {
        switch step {
        case .place:
            AnyView(InkButton { go(to: .hand) } label: { Text("Continue").frame(maxWidth: .infinity) }
                .accessibilityIdentifier("onboarding.next"))
        case .sync:
            // The Button element's primary variant, which draws its own disabled colors (no opacity).
            // "Not now" chosen: the button says so and leaves sync off, as Not now did at the top before.
            AnyView(InkButton {
                if syncOff {
                    notNow()
                } else {
                    FirstRun.shared.newLibraryReady()
                    onFinish(choice.page)
                }
            } label: {
                Text(verbatim: syncOff ? L10n.tr("Not now") : choice.buttonTitle).frame(maxWidth: .infinity)
            }
            .disabled(!syncOff && choice.page == nil)
            .accessibilityIdentifier("onboarding.continue"))
        default: nil
        }
    }

    private var topBar: some View {
        HStack {
            InkTapArea {
                switch step {
                case .sync: go(to: .hand)
                case .hand: go(to: .place)
                default: go(to: .welcome)
                }
            } label: {
                Image(systemName: "chevron.backward")
                    .font(.title3.weight(.medium))
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            }
            .foregroundStyle(colors.onSurface)
            .accessibilityLabel(Text("Back"))
            .largeToolbarLabel(Text("Back"))
            .accessibilityIdentifier("onboarding.back")
            Text(verbatim: stepLabel)
                .font(.footnote.weight(.medium))
                .foregroundStyle(colors.onSurfaceMuted)
                .lumenTextSwap(step)
                .accessibilityIdentifier("onboarding.step")
            Spacer()
            // Skip sits under Continue on the hand step, and Not now is the sync step's last row (board FirstRun).
        }
        // A bar: it stops growing at xxxLarge and gets taller rather than cutting its words (UI-21 item 3).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(minHeight: Tokens.Size.toolbarHeight)
        .padding(.horizontal, Tokens.Spacing.s2)
    }

    private var stepLabel: String {
        switch step {
        // The welcome has no count (QA-11-5); the steps start at Where.
        case .welcome: ""
        case .place: L10n.tr("Step 1 of 3")
        case .hand: L10n.tr("Step 2 of 3")
        case .sync: L10n.tr("Step 3 of 3")
        }
    }

    // MARK: Where the notes live

    private var places: some View {
        VStack(spacing: Tokens.Spacing.s6) {
            header(title: Text("Where should your notes live?"),
                   line: Text(verbatim: LumenFirstRunStrings.tr("Inkstead keeps your library as a normal folder. You can move it later.")))
            VStack(spacing: 10) {
                choice(.device, icon: isPhone ? "iphone" : "ipad", tile: colors.accentFill,
                       title: Text(verbatim: isPhone ? LumenFirstRunStrings.tr("On this iPhone") : LumenFirstRunStrings.tr("On this iPad")),
                       detail: Text("A new library. You can turn on sync later."))
                if hasDrive {
                    choice(.iCloud, icon: "icloud.fill", tile: colors.accentFill,
                           title: Text(verbatim: "iCloud Drive"), detail: Text("Choose a folder"))
                }
                choice(.folder, icon: "folder.fill", tile: LumenFirstRunArt.folderTile,
                       title: Text("In a folder you choose"), detail: Text("Open a library in a folder…"))
                // This row goes on at once, so it has a chevron, not a radio (board FirstRun).
                choice(.pair, icon: "ipad.and.iphone", tile: LumenFirstRunArt.pairTile, navigates: true,
                       title: Text("From another device"), detail: Text("Pair with it, and its library comes here.")) {
                    go(to: .hand)
                }
            }
            Text("You can move the library later in Settings › General › Library.")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// After the hand and pen: sync for a new library; the folder picker, or the camera for the other device's code.
    private func afterHand() {
        if let page = Self.settingsPage(after: place) { onFinish(page) } else { go(to: .sync) }
    }

    /// The settings page the first run ends on for `place`; nil for this device, which goes on to the sync step.
    static func settingsPage(after place: Place) -> SettingsPage? {
        switch place {
        case .device: nil
        // Library location owns the Files picker, bookmark and open confirmation for both providers.
        case .iCloud, .folder: .location
        // "From another device": straight to the camera for the other device's code (#1229), not the Sync page,
        // which only lists Join at its foot.
        case .pair: .syncJoin
        }
    }

    // MARK: Sync

    /// Flow 7 as on the board: the ways this build can offer, Same Wi-Fi first, then Not now as the last row; the
    /// promise; and one button that names the choice. A way this build cannot offer is left out (Inkstead Sync does not
    /// exist yet; the own cloud only shows when a provider is configured). The choice opens what it needs in Sync and
    /// devices.
    private var sync: some View {
        VStack(spacing: Tokens.Spacing.s6) {
            header(title: Text(LumenFirstRunStrings.tr("How should your devices sync?")),
                   line: UIDevice.current.userInterfaceIdiom == .phone
                       ? Text("Your notes stay on this iPhone either way. Sync copies them to your other devices.")
                       : Text("Your notes stay on this iPad either way. Sync copies them to your other devices."))
            VStack(spacing: 10) {
                ForEach(Self.syncWays.filter(choice.isAvailable)) { way in
                    syncRow(way)
                }
                notNowRow
            }
            Label {
                Text("Every option is end-to-end encrypted. Nobody, including us, can read your notes.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "checkmark.shield")
                    .font(.footnote)
                    .foregroundStyle(colors.success)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("onboarding.promise")
        }
    }

    /// The ways in the board's order.
    static let syncWays: [SyncWay] = [.lan, .cloud, .server]

    private func syncRow(_ way: SyncWay) -> some View {
        let selected = !syncOff && choice.way == way
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkTapArea {
                withLumenAnimation(Tokens.Motion.quick) {
                    syncOff = false
                    choice.pick(way)
                }
            } label: {
                choiceRow(icon: Self.syncIcon(way), tile: LumenFirstRunArt.syncTile(way), title: Self.syncTitle(way),
                          detail: Self.syncDetail(way), selected: selected, navigates: false)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityIdentifier("onboarding.way.\(way.rawValue)")
            if way == .cloud, selected {
                SyncCloudChips(choice: $choice)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, Tokens.Spacing.s4)
        .modifier(LumenChoiceCard(selected: selected))
    }

    private var notNowRow: some View {
        InkTapArea {
            withLumenAnimation(Tokens.Motion.quick) { syncOff = true }
        } label: {
            choiceRow(icon: "xmark", tile: LumenFirstRunArt.offTile, title: Text("Not now"),
                      detail: Text(verbatim: isPhone ? LumenFirstRunStrings.tr("Only this iPhone. Change it in Settings.")
                                                     : LumenFirstRunStrings.tr("Only this iPad. Change it in Settings.")),
                      selected: syncOff, navigates: false)
                .padding(.horizontal, 18)
                .padding(.vertical, Tokens.Spacing.s4)
                .modifier(LumenChoiceCard(selected: syncOff))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(syncOff ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(Text("Sync stays off. Settings › Sync and devices turns it on later."))
        .accessibilityIdentifier("onboarding.notNow")
    }

    private static func syncIcon(_ way: SyncWay) -> String {
        switch way {
        case .lan: "wifi"
        case .cloud: SyncWay.ownCloudSymbol
        case .server: "server.rack"
        case .inkstead: "arrow.triangle.2.circlepath"
        }
    }

    private static func syncTitle(_ way: SyncWay) -> Text {
        switch way {
        case .lan: Text("Same Wi-Fi only")
        case .cloud: Text("Your own cloud")
        case .server: Text("Your own server")
        case .inkstead: Text("Inkstead Sync")
        }
    }

    private static func syncDetail(_ way: SyncWay) -> Text {
        switch way {
        case .lan: Text("Instant at home · Free")
        case .cloud: Text("A few seconds · Free")
        case .server: Text("Under a second · Free")
        case .inkstead: Text("Under a second · Not available yet")
        }
    }

    private func notNow() {
        FirstRun.shared.newLibraryReady()
        // Said, not only read out (library-ready: the toast).
        FirstRun.shared.pendingToast = L10n.tr("Sync stays off. Settings › Sync and devices turns it on later.")
        onFinish(nil)
    }

    // MARK: Pieces

    /// A step change: the next step crossfades in with `standard`; the reduced-fade with Reduce Motion; at once in
    /// e-ink mode.
    private func go(to next: Step) {
        withLumenAnimation(Tokens.Motion.standard) { step = next }
    }

    /// A step's title (bold, 34 on an iPad, 30 on an iPhone) and its line (17, muted, at most 480 wide), centred.
    private func header(title: Text, line: Text?) -> some View {
        VStack(spacing: Tokens.Spacing.s2) {
            title
                .font(.system(size: wide ? titleWide : titleNarrow, weight: .bold))
                .tracking(-0.8)
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            if let line {
                line
                    .font(.body)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(maxWidth: 480)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    /// A choice card (board `pl-choice`): the coloured icon tile, the title and its footnote, the radio on the trailing
    /// side, or a chevron when the row goes on at once. The selected card takes the one selected look (fill and accent
    /// edge); the others are flat with a hairline, radius 22.
    private func choice(_ value: Place, icon: String, tile: Color, navigates: Bool = false, title: Text, detail: Text,
                        then next: (() -> Void)? = nil) -> some View {
        let selected = place == value
        return InkTapArea {
            place = value
            next?()
        } label: {
            choiceRow(icon: icon, tile: tile, title: title, detail: detail, selected: selected, navigates: navigates)
                .padding(.horizontal, 18)
                .padding(.vertical, Tokens.Spacing.s4)
                .modifier(LumenChoiceCard(selected: selected))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("onboarding.\(value)")
    }

    /// A choice's row: a 44 tile (radius 13) with a white symbol, the title (17 semibold) and its footnote, then the
    /// radio or a chevron.
    private func choiceRow(icon: String, tile: Color, title: Text, detail: Text, selected: Bool, navigates: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(LumenFirstRunArt.tileSymbol)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(tile))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(selected ? colors.onAccentContainer : colors.onSurface)
                detail
                    .font(.footnote)
                    .foregroundStyle(selected ? colors.onAccentContainer : colors.onSurfaceMuted)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if navigates {
                Image(systemName: "chevron.forward")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
            } else {
                // The board's radio: a thin ring, a thick accent ring when chosen.
                Circle()
                    .strokeBorder(selected ? colors.accent : colors.outlineStrong, lineWidth: selected ? 7 : 1.6)
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// The Lumen choice card's look: flat on the raised surface with a 1 pt hairline, radius 22; chosen, the one selected
/// look with a 2 pt accent edge.
private struct LumenChoiceCard: ViewModifier {
    let selected: Bool
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        content
            .inkSelected(selected, in: shape, unselectedFill: colors.surfaceRaised, edgeWidth: 2)
            .overlay {
                if !selected { shape.strokeBorder(colors.outline, lineWidth: 1) }
            }
            .contentShape(shape)
    }
}

/// The fixed colors of the FirstRun board that are not theme tokens: the headline's gradient and the choices' icon
/// tiles (category colors, the same in every theme, with a white symbol).
enum LumenFirstRunArt {
    // ink-content-begin: the FirstRun board's fixed art colors (headline gradient, category tiles), not theme colors
    static let headlineLight = [Color(hex: 0x1F5EFF), Color(hex: 0x5B3FD6)]
    static let headlineDark = [Color(hex: 0x7DA3FF), Color(hex: 0xB9A8FF)]
    static let folderTile = Color(hex: 0x2F6FDB)
    static let pairTile = Color(hex: 0x12A594)
    static let offTile = Color(hex: 0x8B8D98)
    static let tileSymbol = Color(hex: 0xFFFFFF)

    static func syncTile(_ way: SyncWay) -> Color {
        switch way {
        case .lan: Color(hex: 0x12A594)
        case .cloud: Color(hex: 0x2F6FDB)
        case .server: Color(hex: 0x5B6B8C)
        case .inkstead: Color(hex: 0x8E4EC6)
        }
    }
    // ink-content-end
}

/// The steps' dots: three bars across at most 260, filled in accent up to the current step. Decoration: the count
/// in words ("Step 2 of 3") says the same.
struct LumenStepDots: View {
    let count: Int
    let current: Int

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index <= current ? colors.accent : colors.surfaceSunken)
                    .frame(height: 4)
            }
        }
        .frame(maxWidth: 260)
        .accessibilityHidden(true)
    }
}

/// The Lumen first run's own strings, in Lumen/FirstRun/LumenFirstRun.xcstrings (en, nl, ar), in the in-app language
/// like `L10n`. The words the first run shares with the classic one stay in the main table.
enum LumenFirstRunStrings {
    static let table = "LumenFirstRun"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

#Preview {
    LumenFirstRunView { _ in }
        .inkThemed()
}
