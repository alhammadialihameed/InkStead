// SPDX-License-Identifier: GPL-3.0-or-later

import Observation
import SwiftUI

/// UI-15: whether the first run shows, and the settings page it asked for at
/// the end. Kept on this device (`ui.onboarding.completed`); a library with
/// the sample content (`-demo.seed`) skips it, and so do UI tests that pass
/// `-ui.onboarding.completed YES`.
@MainActor
@Observable
final class FirstRun {
    static let shared = FirstRun()

    static let completedKey = "ui.onboarding.completed"

    private(set) var isShown: Bool
    /// The page to open once the library shows: the folder picker, or Sync
    /// and devices. The root view takes it and clears it.
    var requestedPage: SettingsPage?
    /// What the library says once it shows after the first run (flow 11: Not now on sync); it takes it and clears it.
    var pendingToast: String?

    private init() {
        let seeded = ProcessInfo.processInfo.arguments.contains("-demo.seed")
        isShown = !seeded && !UserDefaults.standard.bool(forKey: Self.completedKey)
    }

    static let readyCardKey = "library.readyCard"

    /// The library's "Your library is ready" card (flow 11), after a first
    /// run that made a new library on this device. Kept on this device.
    private(set) var showsReadyCard = UserDefaults.standard.bool(forKey: FirstRun.readyCardKey)

    func newLibraryReady() {
        showsReadyCard = true
        UserDefaults.standard.set(true, forKey: Self.readyCardKey)
    }

    func hideReadyCard() {
        showsReadyCard = false
        UserDefaults.standard.set(false, forKey: Self.readyCardKey)
    }

    func finish(opening page: SettingsPage?) {
        UserDefaults.standard.set(true, forKey: Self.completedKey)
        isShown = false
        requestedPage = page
    }

    /// Settings › General › Show the welcome again.
    func showAgain() {
        isShown = true
    }
}

/// The first run (UI-15, flow 11): the welcome and where the notes live
/// (Step 1 of 3), the hand and pen (Step 2 of 3) and, for a new library,
/// "Choose how to sync" (Step 3 of 3, flow 7 Choose A4): the four ways with
/// "Not now" at the top. Everything else is found later. Only the library
/// choice has no skip, because it already has a recommended answer.
/// The same screens as `FirstRunView` on Android and HarmonyOS.
struct FirstRunView: View {
    let onFinish: (SettingsPage?) -> Void

    private enum Step { case welcome, place, hand, sync }
    private enum Place: CaseIterable { case device, folder, pair }

    @State private var step: Step = .welcome
    @State private var place: Place = .device
    @State private var choice = SyncChoice.current
    /// The welcome's language list on an iPhone (O1).
    @State private var choosesLanguage = false
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if step != .welcome {
                    InkTapArea {
                        switch step {
                        case .sync: step = .hand
                        case .hand: step = .place
                        default: step = .welcome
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
                }
                Text(verbatim: stepLabel)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.leading, step == .welcome ? Tokens.Spacing.s3 : 0)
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

            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                    switch step {
                    case .welcome: welcome
                    case .place: places
                    case .hand: HandStep(onContinue: afterHand)
                    case .sync: sync
                    }
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, Tokens.Spacing.s6)
                .padding(.bottom, Tokens.Spacing.s8)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(colors.surface.ignoresSafeArea())
        // A container, so the top bar's controls keep their own ids.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding")
    }

    private var welcome: some View {
        VStack(spacing: Tokens.Spacing.s6) {
            BrandMark()
                .frame(height: 72)
            Text("Your notes, by pen, in plain files.")
                .font(.reading(size: 28, weight: .semibold, relativeTo: .title))
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            // Flow 11: what the sentence means, in three lines.
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                promise("Every notebook is a file you can open without us")
                promise("Works offline, syncs when you want it to")
                promise("Bring your notes from the app you use now")
            }
            .accessibilityIdentifier("onboarding.promises")
            primary("Get started", identifier: "onboarding.start") { step = .place }
            languageButton
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Tokens.Spacing.s12)
    }

    /// The languages the app speaks, each in itself.
    private var languages: [AppLanguage] { AppLanguage.allCases.filter { $0 != .system } }

    /// The language in use, named in itself.
    private var currentLanguage: AppLanguage {
        AppLanguage(rawValue: AppSettings.shared.language.resolvedCode) ?? .en
    }

    /// The welcome's quiet language button (Ali, O1): the app's own language setting, as in Settings › General.
    /// A menu on an iPad; on an iPhone a short sheet with the list.
    @ViewBuilder private var languageButton: some View {
        let label = Label { Text(currentLanguage.title) } icon: { Image(systemName: "globe") }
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

    private var places: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
            heading("Where should your notes live?")
            lead("You can move the library later in Settings › General › Library.")
            VStack(spacing: Tokens.Spacing.s2) {
                choice(.device, icon: UIDevice.current.userInterfaceIdiom == .phone ? "iphone" : "ipad", title: "On this device", detail: "A new library. You can turn on sync later.")
                choice(.folder, icon: "folder", title: "In a folder you choose", detail: "Such as an Obsidian vault, or a folder in iCloud Drive or another cloud.")
                choice(.pair, icon: "qrcode.viewfinder", title: "From another device", detail: "Pair with it, and its library comes here.")
            }
            if place == .folder, !ICloudContainer.isSignedIn || STLTestState.isOn(.icloudOff) {
                icloudOff
            }
            primary("Continue", identifier: "onboarding.next") { step = .hand }
        }
    }

    /// Flow 11 `where-icloud-off`: iCloud Drive is off on this device. A folder there can't be chosen until it is on;
    /// a folder on the device or in another cloud works, and the other two places stay.
    private var icloudOff: some View {
        let phone = UIDevice.current.userInterfaceIdiom == .phone
        return InkBanner(
            .warning,
            title: STL.resource(phone ? STL.tr("iCloud Drive is off on this iPhone") : STL.tr("iCloud Drive is off on this iPad")),
            message: STL.resource(phone
                ? STL.tr("To use a folder in iCloud Drive, sign in to iCloud in the Settings app. A folder On My iPhone or in another cloud works too.")
                : STL.tr("To use a folder in iCloud Drive, sign in to iCloud in the Settings app. A folder On My iPad or in another cloud works too.")),
            kindWord: STL.resource(STL.tr("Warning"))
        )
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
        .accessibilityIdentifier("onboarding.icloudOff")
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

    /// After the hand and pen: sync for a new library; the folder picker or
    /// pairing otherwise.
    private func afterHand() {
        switch place {
        case .device: step = .sync
        case .folder: onFinish(.location)
        case .pair: onFinish(.sync)
        }
    }

    /// Flow 7, Choose A4: the four ways inline, the promise, and one button
    /// that names the choice. A way this build cannot offer is dimmed with
    /// its reason. The choice opens what it needs in Sync and devices.
    private var sync: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            heading("Choose how to sync")
            lead(UIDevice.current.userInterfaceIdiom == .phone
                 ? "Your notes stay on this iPhone either way. Sync copies them to your other devices."
                 : "Your notes stay on this iPad either way. Sync copies them to your other devices.")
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
            .padding(.top, Tokens.Spacing.s2)
            .accessibilityIdentifier("onboarding.promise")
            // The Button element's primary variant, which draws its own disabled colors (no opacity).
            InkButton {
                FirstRun.shared.newLibraryReady()
                onFinish(choice.page)
            } label: {
                Text(verbatim: choice.buttonTitle)
                    .frame(maxWidth: .infinity)
            }
            .disabled(choice.page == nil)
            .accessibilityIdentifier("onboarding.continue")
        }
    }

    private func notNow() {
        FirstRun.shared.newLibraryReady()
        // Said, not only read out (library-ready: the toast).
        FirstRun.shared.pendingToast = L10n.tr("Sync stays off. Settings › Sync and devices turns it on later.")
        onFinish(nil)
    }

    /// The line under a step's heading.
    private func lead(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(colors.onSurfaceMuted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func heading(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.title2.weight(.semibold))
            .foregroundStyle(colors.onSurface)
            .accessibilityAddTraits(.isHeader)
    }

    /// One line under the welcome's sentence, after an accent check mark.
    private func promise(_ text: LocalizedStringKey) -> some View {
        Label {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "checkmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.accent)
        }
    }

    private func choice(_ value: Place, icon: String, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        let selected = place == value
        return InkTapArea { place = value } label: {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: icon)
                    .font(.title3)
                    .frame(width: 28)
                    .foregroundStyle(selected ? colors.onAccentContainer : colors.onSurfaceMuted)
                VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(selected ? colors.onAccentContainer : colors.onSurface)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(selected ? colors.onAccentContainer : colors.onSurfaceMuted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(colors.onAccentContainer)
                }
            }
            .padding(Tokens.Spacing.s4)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .inkSelected(selected, in: RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous),
                         unselectedFill: colors.surfaceRaised)
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("onboarding.\(value)")
    }

    private func primary(_ title: LocalizedStringKey, identifier: String, action: @escaping () -> Void) -> some View {
        InkButton(action: action) {
            Text(title)
                .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier(identifier)
    }
}

#Preview {
    FirstRunView { _ in }
        .inkThemed()
}
