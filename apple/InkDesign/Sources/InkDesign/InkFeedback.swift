// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
#if os(iOS)
import UIKit
#endif

// Group 3 Feedback, the first six: Badge, Banner, Toast, Progress, Stat tile and Numbered steps
// (design/elements/*.json). iOS has no banner, toast, step list or stat tile, and its .badge and ProgressView can't take
// our colors, so these are our own views from the element tokens; Progress keeps UIProgressView for the bar.

// MARK: Badge

/// A small label that adds one fact to a tile, row, tab or answer: a count, Pinned, Sample, New, "Leaves this device".
/// Always words or a number, never a colour alone. It is part of the label of what it sits on for VoiceOver.
public struct InkBadge: View {
    public enum Kind: Sendable { case count, neutral, new, warning }

    private let text: Text
    private let kind: Kind
    private let systemImage: String?

    @Environment(\.inkColors) private var colors

    public init(_ text: Text, kind: Kind = .neutral, systemImage: String? = nil) {
        self.text = text
        self.kind = kind
        self.systemImage = systemImage
    }

    static func colors(_ kind: Kind, _ c: Tokens.Color) -> (fill: Color, text: Color) {
        switch kind {
        case .count: (BadgeTokens.countFill(c), BadgeTokens.countText(c))
        case .neutral: (BadgeTokens.neutralFill(c), BadgeTokens.neutralText(c))
        case .new: (BadgeTokens.newFill(c), BadgeTokens.newText(c))
        case .warning: (BadgeTokens.warningFill(c), BadgeTokens.warningText(c))
        }
    }

    public var body: some View {
        let look = Self.colors(kind, colors)
        HStack(spacing: 3) {
            if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
            text.monospacedDigit()
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(look.text)
        .padding(.horizontal, Tokens.Spacing.s2)
        .padding(.vertical, 2)
        .frame(minWidth: 20)
        .background(Capsule().fill(look.fill))
    }
}

// MARK: Banner

/// A message inside a screen, under the title bar, that stays until it is read or resolved. VoiceOver announces it
/// when it appears: "Error. Couldn't open Lab 4.pdf. …". HIG: Feedback (alerts inside a view).
public struct InkBanner: View {
    public enum Kind: Sendable { case danger, warning, success, quiet }

    private let kind: Kind
    private let title: LocalizedStringResource
    private let message: LocalizedStringResource?
    private let kindWord: LocalizedStringResource?
    private let actionLabel: Text?
    private let action: (() -> Void)?
    private let closeLabel: Text?
    private let onClose: (() -> Void)?

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink

    /// - Parameters:
    ///   - kindWord: what VoiceOver says first, such as "Error" on a danger banner.
    ///   - onClose: nil for a banner that stays until resolved.
    public init(_ kind: Kind, title: LocalizedStringResource, message: LocalizedStringResource? = nil, kindWord: LocalizedStringResource? = nil, actionLabel: Text? = nil, action: (() -> Void)? = nil, closeLabel: Text? = nil, onClose: (() -> Void)? = nil) {
        self.kind = kind
        self.title = title
        self.message = message
        self.kindWord = kindWord
        self.actionLabel = actionLabel
        self.action = action
        self.closeLabel = closeLabel
        self.onClose = onClose
    }

    static func look(_ kind: Kind, _ c: Tokens.Color) -> (container: Color, icon: Color, systemImage: String) {
        switch kind {
        case .danger: (BannerTokens.dangerContainer(c), BannerTokens.dangerIcon(c), "exclamationmark.octagon")
        case .warning: (BannerTokens.warningContainer(c), BannerTokens.warningIcon(c), "exclamationmark.triangle")
        case .success: (BannerTokens.successContainer(c), BannerTokens.successIcon(c), "checkmark.circle")
        case .quiet: (BannerTokens.quietContainer(c), BannerTokens.quietIcon(c), "info.circle")
        }
    }

    public var body: some View {
        let look = Self.look(kind, colors)
        let target = eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Image(systemName: look.systemImage).font(.body.weight(.semibold)).foregroundStyle(look.icon).accessibilityHidden(true)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(BannerTokens.title(colors))
                if let message { Text(message).font(.subheadline).foregroundStyle(BannerTokens.message(colors)) }
                if let actionLabel, let action {
                    Button(action: action) {
                        actionLabel.font(.subheadline.weight(.semibold))
                            .foregroundStyle(kind == .quiet ? BannerTokens.quietAction(colors) : BannerTokens.action(colors))
                            .underline(kind != .quiet)
                            .frame(minHeight: target)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(BannerTokens.close(colors))
                        .frame(width: target, height: target).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(closeLabel ?? Text("Close"))
                .padding(.vertical, -Tokens.Spacing.s2)
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .background(look.container)
        .overlay(alignment: .bottom) { Rectangle().fill(BannerTokens.edge(colors)).frame(height: 1).accessibilityHidden(true) }
        .accessibilityElement(children: .contain)
        .onAppear { InkAnnounce.post(kindWord, title, message) }
    }
}

/// The VoiceOver announcement of a banner or toast appearing: its parts as sentences.
enum InkAnnounce {
    static func text(_ parts: [LocalizedStringResource?]) -> String {
        parts.compactMap { $0.map { String(localized: $0) } }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { $0.last.map { ".!?…".contains($0) } == true ? $0 : $0 + "." }
            .joined(separator: " ")
    }

    @MainActor
    static func post(_ parts: LocalizedStringResource?...) {
        AccessibilityNotification.Announcement(text(parts)).post()
    }
}

// MARK: Toast

/// A short note after an action, at the bottom centre above the pen tray, in inverted colors: one sentence, past tense,
/// with Undo or one action. Use `.inkToast(…)` on the screen. HIG: Feedback.
public struct InkToast: View {
    private let message: LocalizedStringResource
    private let actionLabel: Text?
    private let action: (() -> Void)?

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.isFocused) private var isFocused

    public init(_ message: LocalizedStringResource, actionLabel: Text? = nil, action: (() -> Void)? = nil) {
        self.message = message
        self.actionLabel = actionLabel
        self.action = action
    }

    public var body: some View {
        let shape = Capsule()
        HStack(spacing: Tokens.Spacing.s3) {
            Text(message).font(.subheadline).foregroundStyle(ToastTokens.text(colors)).fixedSize(horizontal: false, vertical: true)
            if let actionLabel, let action {
                Button(action: action) {
                    actionLabel.font(.subheadline.weight(.semibold)).foregroundStyle(ToastTokens.action(colors))
                        .frame(minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, actionLabel == nil ? Tokens.Spacing.s3 : 0)
        .background(shape.fill(ToastTokens.container(colors)))
        .modifier(InkFocusRing(shape: shape, color: ToastTokens.focus(colors), isFocused: isFocused))
        .accessibilityElement(children: .contain)
    }

    /// How long a toast stays: duration-toast-hold (4 s), 6 s when it has an action.
    static func hold(hasAction: Bool) -> TimeInterval {
        hasAction ? 6 : Tokens.Motion.toastHold
    }

    /// The back-gesture toast ("Swipe again to go back") stays 1.5 s.
    public static let backGestureHold: TimeInterval = 1.5
}

public extension View {
    /// Shows a toast at the bottom centre while `isPresented`, then lets it go after its hold time (6 s with an action;
    /// `hold` overrides it, as for the back-gesture toast). It does not leave while VoiceOver is on.
    func inkToast(isPresented: Binding<Bool>, message: LocalizedStringResource, actionLabel: Text? = nil, hold: TimeInterval? = nil, action: (() -> Void)? = nil) -> some View {
        modifier(InkToastPresenter(isPresented: isPresented, message: message, actionLabel: actionLabel, hold: hold, action: action))
    }
}

private struct InkToastPresenter: ViewModifier {
    @Binding var isPresented: Bool
    let message: LocalizedStringResource
    let actionLabel: Text?
    let hold: TimeInterval?
    let action: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        content.overlay(alignment: .bottom) {
            if isPresented {
                InkToast(message, actionLabel: actionLabel, action: action.map { act in { act(); isPresented = false } })
                    .padding(.bottom, Tokens.Spacing.s4 + 56)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .transition(motion.moves ? .move(edge: .bottom).combined(with: .opacity) : .opacity)
                    .task {
                        try? await Task.sleep(for: .seconds(hold ?? InkToast.hold(hasAction: action != nil)))
                        // With VoiceOver on it stays until its action or the screen lets it go.
                        guard !voiceOver, !Task.isCancelled else { return }
                        withAnimation(motion.moves ? Tokens.Motion.toast.exitAnimation : motion.change(Tokens.Motion.toast)) {
                            isPresented = false
                        }
                    }
                    .onAppear { InkAnnounce.post(message) }
            }
        }
        .animation(motion.change(Tokens.Motion.toast), value: isPresented)
    }
}

// MARK: Progress

/// How far a long task has come: a bar with what is happening in words, the count, and Cancel or Pause.
/// VoiceOver: "Importing from Goodnotes, 30 percent, progress. 12 of 40 notebooks. Cancel, button."
public struct InkProgress: View {
    private let label: Text
    private let value: Double
    private let detail: Text?
    private let actionLabel: Text?
    private let action: (() -> Void)?

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameter value: 0…1.
    public init(_ label: Text, value: Double, detail: Text? = nil, actionLabel: Text? = nil, action: (() -> Void)? = nil) {
        self.label = label
        self.value = min(max(value, 0), 1)
        self.detail = detail
        self.actionLabel = actionLabel
        self.action = action
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(alignment: .firstTextBaseline) {
                label.font(.subheadline).foregroundStyle(ProgressTokens.label(colors))
                    // VoiceOver meets a system progress indicator: "Importing from Goodnotes, 30 percent, progress". It
                    // sits on the words, not on the 6 pt bar: the audit read the bar's fill, track and surface as text
                    // and failed it on contrast, though the fill is 5.5:1 or more on both (progress.json asks 3:1).
                    .accessibilityRepresentation { ProgressView(value: value) { label } }
                    .accessibilitySortPriority(3)
                Spacer(minLength: Tokens.Spacing.s2)
                if let actionLabel, let action {
                    Button(action: action) {
                        actionLabel.font(.subheadline.weight(.semibold))
                            .foregroundStyle(isEnabled ? ProgressTokens.action(colors) : ProgressTokens.actionDisabled(colors))
                            .frame(minHeight: Tokens.Size.hitTarget).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilitySortPriority(1)
                }
            }
            InkProgressBar(value: value)
                .frame(height: 6)
                .accessibilityHidden(true)
            if let detail {
                detail.font(.footnote).foregroundStyle(ProgressTokens.detail(colors)).monospacedDigit()
                    .accessibilitySortPriority(2)
            }
        }
        // Read as the page says: the progress, the count, then Cancel.
        .accessibilityElement(children: .contain)
    }
}

#if os(iOS)
/// The bar: UIProgressView, with the track and fill from the tokens (SwiftUI's ProgressView colors only the fill). It
/// grows smoothly to each value and never jumps back.
struct InkProgressBar: UIViewRepresentable {
    let value: Double

    @Environment(\.inkColors) private var colors

    func makeUIView(context: Context) -> UIProgressView {
        UIProgressView(progressViewStyle: .bar)
    }

    func updateUIView(_ view: UIProgressView, context: Context) {
        view.trackTintColor = UIColor(ProgressTokens.track(colors))
        view.progressTintColor = UIColor(ProgressTokens.fill(colors))
        view.layer.cornerRadius = 3
        view.clipsToBounds = true
        let next = Float(value)
        view.setProgress(max(next, view.progress), animated: next > view.progress)
        view.isAccessibilityElement = false
    }
}
#else
struct InkProgressBar: View {
    let value: Double

    @Environment(\.inkColors) private var colors

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(ProgressTokens.track(colors))
                Capsule().fill(ProgressTokens.fill(colors)).frame(width: proxy.size.width * value)
            }
        }
    }
}
#endif

// MARK: Stat tile

/// One number with its label in a small tile; set two or four in a row. VoiceOver reads one element, label first:
/// "Streak, 12 days."
public struct InkStatTile: View {
    private let label: Text
    private let number: Text
    private let isWarning: Bool
    private let inSheet: Bool

    @Environment(\.inkColors) private var colors

    public init(_ label: Text, number: Text, isWarning: Bool = false, inSheet: Bool = false) {
        self.label = label
        self.number = number
        self.isWarning = isWarning
        self.inSheet = inSheet
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        VStack(alignment: .leading, spacing: 2) {
            number
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(isWarning ? StatTileTokens.warning(colors) : StatTileTokens.number(colors))
                .contentTransition(.numericText())
            label.font(.footnote).foregroundStyle(StatTileTokens.label(colors))
        }
        .padding(Tokens.Spacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(inSheet ? StatTileTokens.fillInSheet(colors) : StatTileTokens.fill(colors)))
        .overlay(shape.strokeBorder(StatTileTokens.edge(colors), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(number)
    }
}

// MARK: Numbered steps

/// Two to five short steps in order, each with its number; done steps tick. VoiceOver: "1. Point this camera at the
/// code. Current step."
public struct InkSteps: View {
    public enum Status: Sendable { case todo, current, done }

    private let steps: [(Text, Status)]
    private let labels: (current: Text, done: Text)

    @Environment(\.inkColors) private var colors

    /// - Parameter labels: the words VoiceOver adds for the current and a done step ("Current step", "Done").
    public init(_ steps: [(Text, Status)], currentLabel: Text, doneLabel: Text) {
        self.steps = steps
        labels = (currentLabel, doneLabel)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                    VStack(spacing: 0) {
                        InkStepMark(number: index + 1, state: step.1)
                        if index < steps.count - 1 {
                            Rectangle()
                                .fill(step.1 == .done ? NumberedStepsTokens.lineDone(colors) : NumberedStepsTokens.line(colors))
                                .frame(width: 2)
                                .frame(minHeight: Tokens.Spacing.s3)
                        }
                    }
                    step.0
                        .font(.subheadline)
                        .foregroundStyle(step.1 == .done ? NumberedStepsTokens.textDone(colors) : NumberedStepsTokens.text(colors))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 3)
                        .padding(.bottom, Tokens.Spacing.s3)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text("\(index + 1). ") + step.0)
                .accessibilityValue(step.1 == .current ? labels.current : step.1 == .done ? labels.done : Text(verbatim: ""))
            }
        }
    }
}

/// A step's ring: the number in a ring (to do), an accent ring (current), a filled circle with a check (done).
struct InkStepMark: View {
    let number: Int
    let state: InkSteps.Status

    @Environment(\.inkColors) private var colors
    /// The circle grows with the text up to 1.5 times its size (numbered-steps.json large_text).
    @ScaledMetric(relativeTo: .footnote) private var scaledSide: CGFloat = 26

    var body: some View {
        ZStack {
            switch state {
            case .done:
                Circle().fill(NumberedStepsTokens.doneFill(colors))
                Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(NumberedStepsTokens.doneCheck(colors))
            case .current:
                Circle().strokeBorder(NumberedStepsTokens.currentEdge(colors), lineWidth: 2)
                Text(verbatim: "\(number)").font(.footnote.weight(.semibold)).foregroundStyle(NumberedStepsTokens.currentNumber(colors))
            case .todo:
                Circle().strokeBorder(NumberedStepsTokens.todoEdge(colors), lineWidth: 1.5)
                // Semibold like the current step's number: the thin regular digit read just under 4.5:1 in the audit
                // (anti-aliasing), though on-surface-muted itself passes.
                Text(verbatim: "\(number)").font(.footnote.weight(.semibold)).foregroundStyle(NumberedStepsTokens.todoNumber(colors))
            }
        }
        .frame(width: min(scaledSide, 39), height: min(scaledSide, 39))
        .accessibilityHidden(true)
    }
}
