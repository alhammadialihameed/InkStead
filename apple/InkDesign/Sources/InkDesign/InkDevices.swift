// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 9 Security, devices, sharing and onboarding, the other five: Device row, Sharing row, Author colors, App lock
// and Onboarding step (design/elements/*.json). The rows sit in the screen's List; the rest are our own views (iOS has
// no lock or onboarding control; Face ID's prompt is the system's). Colors only from the element tokens. The same
// names as on Android and HarmonyOS.

// MARK: Device row

/// A device's kind, for its icon.
public enum InkDeviceKind: String, CaseIterable, Sendable {
    case phone, tablet, foldable, computer

    /// The SF Symbol for the kind.
    public var systemImage: String {
        switch self {
        case .phone: "iphone"
        case .tablet: "ipad"
        case .foldable: "rectangle.split.2x1"
        case .computer: "laptopcomputer"
        }
    }
}

/// How a device syncs now: an icon and words, never color alone.
public enum InkDeviceState: Sendable {
    case synced, syncing, offline

    var systemImage: String {
        switch self {
        case .synced: "checkmark.circle.fill"
        case .syncing: "arrow.triangle.2.circlepath"
        case .offline: "icloud.slash"
        }
    }
}

/// Device row (group 9, element 5): the kind's icon, the name (this device marked), when it last synced, its state as
/// an icon and words, and the chevron to its details. VoiceOver: "iPhone, synced 2 minutes ago, Synced, button."
public struct InkDeviceRow: View {
    let kind: InkDeviceKind
    let name: Text
    let lastSynced: Text
    let thisDevice: Text?
    let state: InkDeviceState
    let stateLabel: Text
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    public init(kind: InkDeviceKind, name: Text, lastSynced: Text, thisDevice: Text? = nil, state: InkDeviceState,
                stateLabel: Text, action: @escaping () -> Void) {
        self.kind = kind
        self.name = name
        self.lastSynced = lastSynced
        self.thisDevice = thisDevice
        self.state = state
        self.stateLabel = stateLabel
        self.action = action
    }

    public var body: some View {
        let muted = !isEnabled
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: kind.systemImage).font(.title3)
                    .foregroundStyle(muted ? DeviceRowTokens.disabled(colors) : DeviceRowTokens.icon(colors))
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        name.font(.body).foregroundStyle(muted ? DeviceRowTokens.disabled(colors) : DeviceRowTokens.name(colors))
                        if let thisDevice {
                            thisDevice.font(.caption.weight(.semibold)).foregroundStyle(DeviceRowTokens.thisLabel(colors))
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Capsule().fill(DeviceRowTokens.thisFill(colors)))
                        }
                    }
                    lastSynced.font(.footnote).foregroundStyle(muted ? DeviceRowTokens.disabled(colors) : DeviceRowTokens.meta(colors))
                }
                Spacer(minLength: Tokens.Spacing.s2)
                Label { stateLabel } icon: { Image(systemName: state.systemImage).foregroundStyle(stateColor(muted)) }
                    .font(.footnote)
                    .foregroundStyle(muted ? DeviceRowTokens.disabled(colors) : DeviceRowTokens.state(colors))
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold))
                    .foregroundStyle(DeviceRowTokens.chevron(colors)).accessibilityHidden(true)
            }
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous),
                               color: DeviceRowTokens.focus(colors), isFocused: isFocused))
        .accessibilityElement(children: .combine)
    }

    private func stateColor(_ muted: Bool) -> Color {
        if muted { return DeviceRowTokens.disabled(colors) }
        switch state {
        case .synced: return DeviceRowTokens.synced(colors)
        case .syncing: return DeviceRowTokens.syncing(colors)
        case .offline: return DeviceRowTokens.offline(colors)
        }
    }
}

/// A line of a device's details: what, then its value ("Joined", "2 November").
public struct InkDeviceDetail: View {
    let key: Text
    let value: Text
    let isDanger: Bool

    @Environment(\.inkColors) private var colors

    public init(_ key: Text, value: Text, isDanger: Bool = false) {
        self.key = key
        self.value = value
        self.isDanger = isDanger
    }

    public var body: some View {
        HStack {
            key.font(.subheadline).foregroundStyle(DeviceRowTokens.detailKey(colors))
            Spacer()
            value.font(.subheadline).foregroundStyle(isDanger ? DeviceRowTokens.danger(colors) : DeviceRowTokens.name(colors))
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Sharing row

/// The initials of a name: the first letters of the first and last word, at most two. Pure, for the tests.
public enum InkInitials {
    public static func of(_ name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        guard let first = words.first?.first else { return "" }
        guard words.count > 1, let last = words.last?.first else { return String(first).uppercased() }
        return "\(first)\(last)".uppercased()
    }
}

/// Sharing row (group 9, element 6): the initials on the accent container, the name, the email or when they joined,
/// and the role chip that opens the roles (`roles`); the owner's row says Owner instead. VoiceOver: "Noor Ali, joined
/// 2 November. Role, Can edit, pop-up button."
public struct InkSharingRow<Roles: View>: View {
    let name: String
    let detail: Text
    let owner: Text?
    let roleLabel: Text
    let role: Text
    let roles: Roles

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(name: String, detail: Text, owner: Text? = nil, roleLabel: Text, role: Text, @ViewBuilder roles: () -> Roles) {
        self.name = name
        self.detail = detail
        self.owner = owner
        self.roleLabel = roleLabel
        self.role = role
        self.roles = roles()
    }

    public var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Text(verbatim: InkInitials.of(name)).font(.subheadline.weight(.semibold))
                .foregroundStyle(SharingRowTokens.avatarLabel(colors))
                .frame(width: 36, height: 36)
                .background(Circle().fill(SharingRowTokens.avatarFill(colors)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).font(.body).foregroundStyle(SharingRowTokens.name(colors))
                detail.font(.footnote).foregroundStyle(SharingRowTokens.meta(colors))
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Tokens.Spacing.s2)
            if let owner {
                owner.font(.footnote).foregroundStyle(SharingRowTokens.owner(colors))
            } else {
                Menu { roles } label: {
                    HStack(spacing: Tokens.Spacing.s1) {
                        role
                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                    }
                    .font(.subheadline)
                    .foregroundStyle(isEnabled ? SharingRowTokens.roleLabel(colors) : SharingRowTokens.disabled(colors))
                    .padding(.horizontal, Tokens.Spacing.s3).frame(minHeight: 32)
                    .overlay(Capsule().strokeBorder(SharingRowTokens.roleEdge(colors), lineWidth: 1))
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(InkPressButtonStyle())
                .accessibilityLabel(roleLabel)
                .accessibilityValue(role)
            }
        }
    }
}

/// Someone asking to join: the words with the code to compare, Let in and Decline.
public struct InkJoinRequest: View {
    let text: Text
    let code: String
    let letInLabel: Text
    let declineLabel: Text
    let onLetIn: () -> Void
    let onDecline: () -> Void

    @Environment(\.inkColors) private var colors

    public init(text: Text, code: String, letInLabel: Text, declineLabel: Text, onLetIn: @escaping () -> Void,
                onDecline: @escaping () -> Void) {
        self.text = text
        self.code = code
        self.letInLabel = letInLabel
        self.declineLabel = declineLabel
        self.onLetIn = onLetIn
        self.onDecline = onDecline
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            text.font(.subheadline).foregroundStyle(SharingRowTokens.askText(colors))
            Text(verbatim: InkPairing.digits(code)).font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(SharingRowTokens.askText(colors))
            HStack(spacing: Tokens.Spacing.s2) {
                Button(action: onLetIn) { letInLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: SharingRowTokens.letInFill(colors), label: SharingRowTokens.letInLabel(colors),
                                                     disabledFill: SharingRowTokens.declineFill(colors),
                                                     disabledLabel: SharingRowTokens.disabled(colors), focus: SharingRowTokens.focus(colors)))
                Button(action: onDecline) { declineLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: SharingRowTokens.declineFill(colors), label: SharingRowTokens.declineLabel(colors),
                                                     disabledFill: SharingRowTokens.declineFill(colors),
                                                     disabledLabel: SharingRowTokens.disabled(colors), focus: SharingRowTokens.focus(colors)))
            }
        }
        .padding(Tokens.Spacing.s3)
        .background(shape.fill(SharingRowTokens.askFill(colors)))
        .overlay(shape.strokeBorder(SharingRowTokens.askEdge(colors), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}

// MARK: Author colors

/// A person's place among the authors shown: the tokens have two people so far (#310 waits for the owner).
public enum InkAuthorSlot: Int, Sendable {
    case first = 1, second = 2

    func line(_ c: Tokens.Color) -> Color { self == .first ? AuthorColorsTokens.p1Line(c) : AuthorColorsTokens.p2Line(c) }
    func wash(_ c: Tokens.Color) -> Color { self == .first ? AuthorColorsTokens.p1Wash(c) : AuthorColorsTokens.p2Wash(c) }
}

/// Author colors (group 9, element 7), a run of text with its author's light wash and underline; nobody known stays
/// plain. VoiceOver reads the run then "Written by Sam" (`spoken`).
public struct InkAuthorRun: View {
    let text: String
    let author: InkAuthorSlot?
    let spoken: Text

    @Environment(\.inkColors) private var colors

    public init(_ text: String, author: InkAuthorSlot?, spoken: Text) {
        self.text = text
        self.author = author
        self.spoken = spoken
    }

    public var body: some View {
        Text(attributed).font(.body)
            .accessibilityLabel(spoken)
    }

    private var attributed: AttributedString {
        var a = AttributedString(text)
        a.foregroundColor = AuthorColorsTokens.text(colors)
        if let author {
            a.backgroundColor = author.wash(colors)
            a.underlineStyle = Text.LineStyle(pattern: .solid, color: author.line(colors))
        }
        return a
    }
}

/// The legend bar: each author as a chip with their color's dot and name, and Hide. VoiceOver: "Authors: Sam, Noor."
public struct InkAuthorLegend: View {
    let authors: [(name: String, slot: InkAuthorSlot)]
    let title: Text
    let hideLabel: Text
    let onHide: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ authors: [(name: String, slot: InkAuthorSlot)], title: Text, hideLabel: Text, onHide: @escaping () -> Void) {
        self.authors = authors
        self.title = title
        self.hideLabel = hideLabel
        self.onHide = onHide
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        HStack(spacing: Tokens.Spacing.s2) {
            title.font(.footnote).foregroundStyle(AuthorColorsTokens.label(colors))
            ForEach(Array(authors.enumerated()), id: \.offset) { _, author in
                HStack(spacing: Tokens.Spacing.s1) {
                    Circle().fill(author.slot.line(colors)).frame(width: 8, height: 8)
                    Text(verbatim: author.name).font(.footnote).foregroundStyle(AuthorColorsTokens.avatarLabel(colors))
                }
                .padding(.horizontal, Tokens.Spacing.s2).padding(.vertical, 4)
                .background(Capsule().fill(AuthorColorsTokens.chip(colors)))
            }
            Spacer(minLength: 0)
            Button(action: onHide) { hideLabel }
                .buttonStyle(InkTokenButtonStyle(fill: nil, label: AuthorColorsTokens.hide(colors), disabledFill: nil,
                                                 disabledLabel: AuthorColorsTokens.disabled(colors), focus: AuthorColorsTokens.focus(colors)))
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .background(shape.fill(AuthorColorsTokens.legend(colors)))
        .overlay(shape.strokeBorder(AuthorColorsTokens.legendEdge(colors), lineWidth: 1))
    }
}

// MARK: App lock

/// App lock (group 9, element 8): the lock tile, one line and Unlock with Face ID; the other way (the passcode) as a
/// quiet button; after a failed try the tile turns to the danger container and `failure` says what happened.
/// VoiceOver: "Inkstead is locked. Your notes stay hidden until you unlock." then "Unlock with Face ID, button."
public struct InkAppLock: View {
    let title: Text
    let line: Text
    let unlockLabel: Text
    let unlockImage: String
    let otherLabel: Text?
    let failure: Text?
    let onUnlock: () -> Void
    let onOther: () -> Void

    @Environment(\.inkColors) private var colors

    public init(title: Text, line: Text, unlockLabel: Text, unlockImage: String = "faceid", otherLabel: Text? = nil,
                failure: Text? = nil, onUnlock: @escaping () -> Void, onOther: @escaping () -> Void = {}) {
        self.title = title
        self.line = line
        self.unlockLabel = unlockLabel
        self.unlockImage = unlockImage
        self.otherLabel = otherLabel
        self.failure = failure
        self.onUnlock = onUnlock
        self.onOther = onOther
    }

    public var body: some View {
        let tile = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(spacing: Tokens.Spacing.s4) {
            Image(systemName: failure == nil ? "lock.fill" : "exclamationmark.lock.fill").font(.largeTitle)
                .foregroundStyle(failure == nil ? AppLockTokens.icon(colors) : AppLockTokens.failedIcon(colors))
                .frame(width: 88, height: 88)
                .background(tile.fill(failure == nil ? AppLockTokens.tile(colors) : AppLockTokens.failedTile(colors)))
                .overlay(tile.strokeBorder(AppLockTokens.tileEdge(colors), lineWidth: 1))
                .accessibilityHidden(true)
            VStack(spacing: Tokens.Spacing.s1) {
                title.font(.title2.weight(.semibold)).foregroundStyle(AppLockTokens.title(colors))
                (failure ?? line).font(.body).foregroundStyle(AppLockTokens.text(colors)).multilineTextAlignment(.center)
            }
            .accessibilityElement(children: .combine)
            Button(action: onUnlock) { Label { unlockLabel } icon: { Image(systemName: unlockImage) } }
                .buttonStyle(InkTokenButtonStyle(fill: AppLockTokens.unlockFill(colors), label: AppLockTokens.unlockLabel(colors),
                                                 disabledFill: AppLockTokens.disabledFill(colors), disabledLabel: AppLockTokens.disabled(colors),
                                                 focus: AppLockTokens.focus(colors)))
            if let otherLabel {
                Button(action: onOther) { otherLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: AppLockTokens.quiet(colors), disabledFill: nil,
                                                     disabledLabel: AppLockTokens.disabled(colors), focus: AppLockTokens.focus(colors)))
            }
        }
        .padding(Tokens.Spacing.s6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppLockTokens.screen(colors))
    }
}

/// The shield in the app switcher: the screen with only the mark, nothing of the library.
public struct InkLockShield: View {
    @Environment(\.inkColors) private var colors

    public init() {}

    public var body: some View {
        ZStack {
            AppLockTokens.screen(colors)
            Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(AppLockTokens.mark(colors))
        }
        .accessibilityHidden(true)
    }
}

/// A notebook tab that locked again: its title hidden behind the lock and a muted "Locked" (`label`).
public struct InkLockedTab: View {
    let label: Text

    @Environment(\.inkColors) private var colors

    public init(_ label: Text) {
        self.label = label
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
        HStack(spacing: Tokens.Spacing.s1) {
            Image(systemName: "lock.fill").font(.caption).foregroundStyle(AppLockTokens.tabMuted(colors))
            label.font(.subheadline).foregroundStyle(AppLockTokens.tabLabel(colors))
        }
        .padding(.horizontal, Tokens.Spacing.s3).frame(minHeight: 32)
        .background(shape.fill(AppLockTokens.tab(colors)))
        .overlay(shape.strokeBorder(AppLockTokens.tabEdge(colors), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

// MARK: Onboarding step

/// The step dots: one per step, the current one longer in the accent. Hidden from VoiceOver where the count is read.
public struct InkStepDots: View {
    let count: Int
    let current: Int

    @Environment(\.inkColors) private var colors

    public init(count: Int, current: Int) {
        self.count = count
        self.current = current
    }

    public var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule().fill(i == current ? OnboardingStepTokens.dotNow(colors) : OnboardingStepTokens.dot(colors))
                    .frame(width: i == current ? 18 : 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A promise on the welcome: a check and one plain line.
public struct InkPromise: View {
    let text: Text

    @Environment(\.inkColors) private var colors

    public init(_ text: Text) {
        self.text = text
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
            Image(systemName: "checkmark").font(.subheadline.weight(.bold)).foregroundStyle(OnboardingStepTokens.check(colors))
                .accessibilityHidden(true)
            text.font(.body).foregroundStyle(OnboardingStepTokens.title(colors))
        }
    }
}

/// Onboarding step (group 9, element 9): Back and the count in words ("Step 2 of 3"), the title and one line, the
/// screen's choices (`content`), the step dots and Continue (dimmed until a choice is made); Skip where the step has no
/// recommended answer. VoiceOver reads the count with the title as the heading.
public struct InkOnboardingStep<Content: View>: View {
    let count: Text
    let title: Text
    let line: Text
    let step: Int
    let steps: Int
    let backLabel: Text
    let continueLabel: Text
    let skipLabel: Text?
    let canContinue: Bool
    let onBack: () -> Void
    let onContinue: () -> Void
    let onSkip: () -> Void
    let content: Content

    @Environment(\.inkColors) private var colors

    public init(count: Text, title: Text, line: Text, step: Int, steps: Int, backLabel: Text, continueLabel: Text,
                skipLabel: Text? = nil, canContinue: Bool, onBack: @escaping () -> Void, onContinue: @escaping () -> Void,
                onSkip: @escaping () -> Void = {}, @ViewBuilder content: () -> Content) {
        self.count = count
        self.title = title
        self.line = line
        self.step = step
        self.steps = steps
        self.backLabel = backLabel
        self.continueLabel = continueLabel
        self.skipLabel = skipLabel
        self.canContinue = canContinue
        self.onBack = onBack
        self.onContinue = onContinue
        self.onSkip = onSkip
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            HStack {
                Button(action: onBack) { Image(systemName: "chevron.backward") }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: OnboardingStepTokens.icon(colors), disabledFill: nil,
                                                     disabledLabel: OnboardingStepTokens.disabledLabel(colors),
                                                     focus: OnboardingStepTokens.focus(colors)))
                    .accessibilityLabel(backLabel)
                count.font(.subheadline).foregroundStyle(OnboardingStepTokens.count(colors)).accessibilityHidden(true)
                Spacer()
                if let skipLabel {
                    Button(action: onSkip) { skipLabel }
                        .buttonStyle(InkTokenButtonStyle(fill: nil, label: OnboardingStepTokens.quiet(colors), disabledFill: nil,
                                                         disabledLabel: OnboardingStepTokens.disabledLabel(colors),
                                                         focus: OnboardingStepTokens.focus(colors)))
                }
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                title.font(.title.weight(.semibold)).foregroundStyle(OnboardingStepTokens.title(colors))
                line.font(.body).foregroundStyle(OnboardingStepTokens.text(colors))
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(count + Text(verbatim: ". ") + title)
            .accessibilityAddTraits(.isHeader)
            content
            Spacer(minLength: Tokens.Spacing.s4)
            HStack {
                InkStepDots(count: steps, current: step)
                Spacer()
                Button(action: onContinue) { continueLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: OnboardingStepTokens.primaryFill(colors),
                                                     label: OnboardingStepTokens.primaryLabel(colors),
                                                     disabledFill: OnboardingStepTokens.disabledFill(colors),
                                                     disabledLabel: OnboardingStepTokens.disabledLabel(colors),
                                                     focus: OnboardingStepTokens.focus(colors)))
                    .disabled(!canContinue)
            }
        }
        .padding(Tokens.Spacing.s6)
    }
}
