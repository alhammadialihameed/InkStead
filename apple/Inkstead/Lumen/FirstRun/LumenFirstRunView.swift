// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The first run in the Lumen design (boards ipad/FirstRun, iphone/FirstRun, motion/InkMark; gen/places/firstrun.js),
/// behind `LumenFlags.firstRun`. The same steps, choices, identifiers and endings as `FirstRunView` (UI-15, flow 11,
/// flow 7 Choose A4): what the first run decides is still `FirstRun.shared` and `onFinish`, exactly as before. Only the
/// look moves: the welcome is the one place where the Lumen light fills the page, with the mark drawn as one stroke,
/// and the steps after it share one centred layout with step dots and Continue at the bottom.
///
/// Left out on purpose, because the app has no such path today: the welcome's "I already use Inkstead" button (pairing
/// is the "From another device" choice of the next step), and the iCloud Drive choice as its own route (it is a folder
/// you choose).
struct LumenFirstRunView: View {
    let onFinish: (SettingsPage?) -> Void

    enum Step: Int, CaseIterable { case welcome, place, hand, sync }
    private enum Place: CaseIterable { case device, folder, pair }

    @State private var step: Step = .welcome
    @State private var place: Place = .device
    @State private var choice = SyncChoice.current
    /// The welcome's language list on an iPhone (O1).
    @State private var choosesLanguage = false
    /// The welcome's pieces have arrived (rise, one after another).
    @State private var welcomeShown = false
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// iPad and wide windows take the iPad sizes of the board; an iPhone the iPhone ones.
    private var wide: Bool { sizeClass == .regular }

    @ScaledMetric(relativeTo: .largeTitle) private var headlineWide: CGFloat = 60
    @ScaledMetric(relativeTo: .largeTitle) private var headlineNarrow: CGFloat = 40
    @ScaledMetric(relativeTo: .title) private var titleWide: CGFloat = 34
    @ScaledMetric(relativeTo: .title) private var titleNarrow: CGFloat = 30

    var body: some View {
        ZStack {
            if step == .welcome {
                welcome
            } else {
                steps
            }
        }
        .lumenCanvas(.plain)
        // A container, so the controls keep their own ids.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding")
    }

    /// The step dots' place: none on the welcome, which has no count (QA-11-5).
    static func dotIndex(_ step: Step) -> Int? {
        step == .welcome ? nil : step.rawValue - 1
    }

    // MARK: Welcome

    private var welcome: some View {
        ScrollView {
            VStack(spacing: Tokens.Spacing.s6) {
                VStack(spacing: Tokens.Spacing.s3) {
                    markTile
                        .lumenStagger(0, shown: welcomeShown)
                    LumenScribble()
                        .frame(width: wide ? 150 : 120, height: 22)
                }
                Text(LumenFirstRunStrings.tr("Welcome to Inkstead"))
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .tracking(0.8)
                    .foregroundStyle(colors.accent)
                    .lumenStagger(1, shown: welcomeShown)
                headline
                    .lumenStagger(2, shown: welcomeShown)
                promises
                buttons
                    .lumenStagger(4, shown: welcomeShown)
                footer
                    .lumenStagger(5, shown: welcomeShown)
            }
            .frame(maxWidth: wide ? 620 : 370)
            .padding(.horizontal, Tokens.Spacing.s6)
            .padding(.top, wide ? 96 : 72)
            .padding(.bottom, Tokens.Spacing.s8)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { LumenFirstRunAura() }
        .onAppear { welcomeShown = true }
    }

    /// The brand mark on its tile: 76 on an iPad, 66 on an iPhone, radius 21.
    private var markTile: some View {
        let side: CGFloat = wide ? 76 : 66
        let shape = RoundedRectangle(cornerRadius: 21, style: .continuous)
        return LumenInkMark()
            .frame(height: side * 0.56)
            .frame(width: side, height: side)
            .background(shape.fill(colors.surfaceRaised))
            .lumenCardShadow(in: shape)
            .accessibilityHidden(true)
    }

    /// "Your notes, by pen," and, in a tint gradient, "in plain files.": bold, tight, read as one heading.
    private var headline: some View {
        let size = wide ? headlineWide : headlineNarrow
        return VStack(spacing: 0) {
            Text(LumenFirstRunStrings.tr("Your notes, by pen,"))
                .foregroundStyle(colors.onSurface)
            Text(LumenFirstRunStrings.tr("in plain files."))
                .foregroundStyle(LinearGradient(colors: [colors.accent, colors.tint], startPoint: .leading, endPoint: .trailing))
        }
        .font(.system(size: size, weight: .bold))
        .tracking(wide ? -2.4 : -1.4)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("onboarding.headline")
    }

    /// Flow 11: what the sentence means, in three lines with their icons. Each is true of the app today: every
    /// notebook is a plain file, it works without a network, and Settings › Import brings notes from other apps.
    private var promises: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            ForEach(Array(Self.promises.enumerated()), id: \.offset) { index, promise in
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                    Image(systemName: promise.icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(colors.accent)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    Text(promise.text)
                        .font(.body)
                        .foregroundStyle(colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .lumenStagger(3 + index, shown: welcomeShown)
            }
        }
        .frame(maxWidth: wide ? 440 : .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.promises")
    }

    private static var promises: [(icon: String, text: LocalizedStringKey)] {
        [
        ("book.closed", "Every notebook is a file you can open without us"),
        ("wifi", "Works offline, syncs when you want it to"),
        ("square.and.arrow.down", "Bring your notes from the app you use now"),
        ]
    }

    /// Start: wide and centred on an iPad (at least 220), full width on an iPhone.
    private var buttons: some View {
        InkButton { go(to: .place) } label: {
            Text(LumenFirstRunStrings.tr("Start"))
                .frame(minWidth: wide ? 220 : nil)
                .frame(maxWidth: wide ? nil : .infinity)
        }
        .accessibilityIdentifier("onboarding.start")
        .padding(.top, Tokens.Spacing.s2)
    }

    private var footer: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Text(LumenFirstRunStrings.tr("No account. No tracking."))
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
            Text(verbatim: "·")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
            languageButton
        }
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
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(colors.accent)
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
                    .presentationDetents([.medium])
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
        case .hand: HandStep(onContinue: afterHand, lumen: true)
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
            AnyView(InkButton {
                FirstRun.shared.newLibraryReady()
                onFinish(choice.page)
            } label: {
                Text(verbatim: choice.buttonTitle).frame(maxWidth: .infinity)
            }
            .disabled(choice.page == nil)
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
            if step == .sync {
                // Flow 7: as quiet as Skip, at the top (Choose A4).
                InkButton(variant: .quiet, action: notNow) {
                    Text("Not now")
                }
                .accessibilityHint(Text("Sync stays off. Settings › Sync and devices turns it on later."))
                .largeToolbarLabel(Text("Not now"))
                .accessibilityIdentifier("onboarding.notNow")
            }
            if step == .hand {
                // Skip leaves the hand not set, which works as right.
                InkButton(variant: .quiet, action: afterHand) {
                    Text("Skip")
                }
                .accessibilityHint(Text("Right hand is used."))
                .largeToolbarLabel(Text("Skip"))
                .accessibilityIdentifier("onboarding.skip")
            }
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
            header(title: Text("Where should your notes live?"), line: nil)
            VStack(spacing: Tokens.Spacing.s3) {
                choice(.device, icon: UIDevice.current.userInterfaceIdiom == .phone ? "iphone" : "ipad", tile: colors.accent,
                       title: "On this device", detail: "A new library. You can turn on sync later.")
                choice(.folder, icon: "folder.fill", tile: colors.tint,
                       title: "In a folder you choose", detail: "Such as an Obsidian vault, or a folder in iCloud Drive or another cloud.")
                choice(.pair, icon: "qrcode.viewfinder", tile: colors.success,
                       title: "From another device", detail: "Pair with it, and its library comes here.")
            }
            Text("You can move the library later in Settings › General › Library.")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// After the hand and pen: sync for a new library; the folder picker or pairing otherwise.
    private func afterHand() {
        switch place {
        case .device: go(to: .sync)
        case .folder: onFinish(.location)
        case .pair: onFinish(.sync)
        }
    }

    // MARK: Sync

    /// Flow 7, Choose A4: the four ways inline, the promise, and one button that names the choice. A way this build
    /// cannot offer is dimmed with its reason. The choice opens what it needs in Sync and devices.
    private var sync: some View {
        VStack(spacing: Tokens.Spacing.s6) {
            header(title: Text(LumenFirstRunStrings.tr("How should your devices sync?")),
                   line: UIDevice.current.userInterfaceIdiom == .phone
                       ? Text("Your notes stay on this iPhone either way. Sync copies them to your other devices.")
                       : Text("Your notes stay on this iPad either way. Sync copies them to your other devices."))
            VStack(spacing: Tokens.Spacing.s3) {
                ForEach(SyncWay.allCases) { way in
                    SyncWayCard(way: way, choice: $choice)
                }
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

    /// A choice card: the coloured icon tile, the bold title and its footnote, the radio on the trailing side. The
    /// selected card takes the one selected look (fill and accent edge).
    private func choice(_ value: Place, icon: String, tile: Color, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        let selected = place == value
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        return InkTapArea { place = value } label: {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(colors.onAccent)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tile))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(selected ? colors.onAccentContainer : colors.onSurface)
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(selected ? colors.onAccentContainer : colors.onSurfaceMuted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? colors.accent : colors.outlineStrong)
                    .accessibilityHidden(true)
            }
            .padding(Tokens.Spacing.s4)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .inkSelected(selected, in: shape, unselectedFill: colors.surfaceRaised)
            .lumenCardShadow(in: shape)
            .contentShape(shape)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("onboarding.\(value)")
    }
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
