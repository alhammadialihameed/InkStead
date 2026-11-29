// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 3 Feedback, the second six: Context bar, Empty state, Reminder card, Sync status, Tip and Consent sheet
// (design/elements/*.json). Empty state is the system's ContentUnavailableView and Consent sheet the system's sheet;
// the others have no iOS control and are our own views from the element tokens.

/// A text or capsule button in an element's own tokens, with the press scale and the focus ring.
struct InkTokenButtonStyle: ButtonStyle {
    var fill: Color?
    var label: Color
    var disabledFill: Color?
    var disabledLabel: Color
    var focus: Color

    func makeBody(configuration: Configuration) -> some View {
        InkTokenButtonBody(configuration: configuration, style: self)
    }
}

private struct InkTokenButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let style: InkTokenButtonStyle

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        let shape = Capsule()
        let fill = isEnabled ? style.fill : (style.fill == nil ? nil : style.disabledFill)
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isEnabled ? style.label : style.disabledLabel)
            .padding(.horizontal, fill == nil ? Tokens.Spacing.s2 : Tokens.Spacing.s4)
            .frame(minWidth: motion.hitTarget, minHeight: motion.hitTarget)
            .background { if let fill { shape.fill(fill).padding(.vertical, 4) } }
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && motion.moves ? 0.97 : 1)
            .animation(motion.movement(Tokens.Motion.select), value: configuration.isPressed)
            .modifier(InkFocusRing(shape: shape, color: style.focus, isFocused: isFocused))
    }
}

// MARK: Context bar

/// One action of a Context bar; at most three, the main one last.
public struct InkContextAction: Identifiable {
    public let id: String
    let label: Text
    let isMain: Bool
    let action: () -> Void

    public init(_ id: String, _ label: Text, isMain: Bool = false, action: @escaping () -> Void) {
        self.id = id
        self.label = label
        self.isMain = isMain
        self.action = action
    }
}

/// A slim bar under the title: the note is in a special mode, or has one thing to offer, with up to three short
/// actions. Put it in with `.inkContextBar(…)`. VoiceOver announces it once when it appears.
public struct InkContextBar: View {
    private let systemImage: String
    private let message: LocalizedStringResource
    private let actions: [InkContextAction]

    @Environment(\.inkColors) private var colors

    public init(systemImage: String, message: LocalizedStringResource, actions: [InkContextAction] = []) {
        self.systemImage = systemImage
        self.message = message
        self.actions = Array(actions.prefix(3))
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s3) { words; Spacer(minLength: 0); buttons }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                words
                HStack(spacing: Tokens.Spacing.s2) { Spacer(minLength: 0); buttons }
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s1)
        .background(ContextBarTokens.fill(colors))
        .overlay(alignment: .bottom) { Rectangle().fill(ContextBarTokens.edge(colors)).frame(height: 1.5).accessibilityHidden(true) }
        .accessibilityElement(children: .contain)
        .onAppear { InkAnnounce.post(message) }
    }

    private var words: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: systemImage).foregroundStyle(ContextBarTokens.icon(colors)).accessibilityHidden(true)
            Text(message).font(.subheadline).foregroundStyle(ContextBarTokens.words(colors))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Tokens.Spacing.s2)
    }

    private var buttons: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            ForEach(actions) { item in
                Button(action: item.action) { item.label }
                    .buttonStyle(InkTokenButtonStyle(
                        fill: item.isMain ? ContextBarTokens.mainFill(colors) : nil,
                        label: item.isMain ? ContextBarTokens.mainText(colors) : ContextBarTokens.action(colors),
                        disabledFill: ContextBarTokens.mainFillDisabled(colors),
                        disabledLabel: ContextBarTokens.actionDisabled(colors),
                        focus: ContextBarTokens.focus(colors)
                    ))
            }
        }
    }
}

public extension View {
    /// Puts `bar` under the navigation bar while it is non-nil; it slides down from under the title (a crossfade with
    /// Reduce Motion, at once in e-ink mode) and the content moves with it.
    func inkContextBar(_ bar: InkContextBar?) -> some View {
        modifier(InkContextBarPresenter(bar: bar))
    }
}

private struct InkContextBarPresenter: ViewModifier {
    let bar: InkContextBar?

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    func body(content: Content) -> some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if let bar {
                    bar.transition(motion.moves ? .move(edge: .top).combined(with: .opacity) : .opacity)
                }
            }
            .animation(motion.change(Tokens.Motion.bar), value: bar != nil)
    }
}

// MARK: Empty state

/// What a screen or list shows when it has nothing yet: the dot-grid drawing, one title, one line, up to two actions.
/// The system's ContentUnavailableView, with our drawing and colors.
public struct InkEmptyState<Actions: View>: View {
    private let title: Text
    private let message: Text
    private let titleFont: Font
    private let actions: Actions

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, message: Text, titleFont: Font = .title3.weight(.semibold), @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.message = message
        self.titleFont = titleFont
        self.actions = actions()
    }

    public var body: some View {
        ContentUnavailableView {
            Label {
                title.font(titleFont).foregroundStyle(EmptyStateTokens.title(colors))
            } icon: {
                InkEmptyDrawing().frame(width: 96, height: 72).accessibilityHidden(true)
            }
        } description: {
            message.foregroundStyle(EmptyStateTokens.text(colors))
        } actions: {
            actions
        }
    }
}

public extension InkEmptyState where Actions == EmptyView {
    init(_ title: Text, message: Text, titleFont: Font = .title3.weight(.semibold)) {
        self.init(title, message: message, titleFont: titleFont) { EmptyView() }
    }
}

public extension ButtonStyle where Self == InkEmptyButtonStyle {
    /// The Empty state's main action (New notebook): a capsule in its primary tokens.
    static var inkEmptyPrimary: InkEmptyButtonStyle { InkEmptyButtonStyle(primary: true) }
    /// The Empty state's other action (Import): its quiet label.
    static var inkEmptyQuiet: InkEmptyButtonStyle { InkEmptyButtonStyle(primary: false) }
}

/// An Empty state action in the element's own tokens.
public struct InkEmptyButtonStyle: ButtonStyle {
    let primary: Bool

    public func makeBody(configuration: Configuration) -> some View {
        InkEmptyButtonBody(configuration: configuration, primary: primary)
    }
}

private struct InkEmptyButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let primary: Bool

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTokenButtonStyle(
            fill: primary ? EmptyStateTokens.primaryFill(colors) : nil,
            label: primary ? EmptyStateTokens.primaryLabel(colors) : EmptyStateTokens.quietLabel(colors),
            disabledFill: EmptyStateTokens.disabledFill(colors),
            disabledLabel: EmptyStateTokens.disabledLabel(colors),
            focus: EmptyStateTokens.focus(colors)
        )
        .makeBody(configuration: configuration)
    }
}

/// The Empty state's drawing: a small dot grid with one stroke that draws itself once (there at once with Reduce
/// Motion, no stroke in e-ink mode).
struct InkEmptyDrawing: View {
    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @State private var drawn: CGFloat = 0

    var body: some View {
        let still = InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff)
        ZStack {
            Canvas { context, size in
                let step: CGFloat = 12
                var y = step / 2
                while y < size.height {
                    var x = step / 2
                    while x < size.width {
                        context.fill(Path(ellipseIn: CGRect(x: x - 1, y: y - 1, width: 2, height: 2)), with: .color(EmptyStateTokens.dots(colors)))
                        x += step
                    }
                    y += step
                }
            }
            if !eink {
                InkEmptyStroke()
                    .trim(from: 0, to: still ? 1 : drawn)
                    .stroke(EmptyStateTokens.stroke(colors), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .padding(14)
            }
        }
        .onAppear {
            guard !still, !eink else { return }
            withAnimation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.long)) { drawn = 1 }
        }
    }
}

/// A loose handwritten loop.
struct InkEmptyStroke: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h = rect.height
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.7))
        path.addCurve(to: CGPoint(x: rect.minX + w * 0.45, y: rect.minY + h * 0.35),
                      control1: CGPoint(x: rect.minX + w * 0.15, y: rect.minY + h * 0.2),
                      control2: CGPoint(x: rect.minX + w * 0.3, y: rect.minY + h * 0.1))
        path.addCurve(to: CGPoint(x: rect.minX + w * 0.6, y: rect.minY + h * 0.8),
                      control1: CGPoint(x: rect.minX + w * 0.55, y: rect.minY + h * 0.55),
                      control2: CGPoint(x: rect.minX + w * 0.45, y: rect.minY + h * 0.95))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + h * 0.3),
                      control1: CGPoint(x: rect.minX + w * 0.75, y: rect.minY + h * 0.65),
                      control2: CGPoint(x: rect.minX + w * 0.85, y: rect.minY + h * 0.3))
        return path
    }
}

// MARK: Reminder card

/// A reminder while the app is open: a card from the top edge with when it rang, the task, where it lives, Later
/// (a menu) and Done. Tapping the words opens the task; swiping up puts it away (VoiceOver: the Dismiss action).
/// Put it in with `.inkReminderCard(…)`.
public struct InkReminderCard<LaterMenu: View>: View {
    private let when: LocalizedStringResource
    private let task: LocalizedStringResource
    private let source: LocalizedStringResource
    private let reminderWord: LocalizedStringResource
    private let doneLabel: Text
    private let laterLabel: Text
    private let laterMenu: LaterMenu
    private let onOpen: () -> Void
    private let onDone: () -> Void
    private let onDismiss: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink
    @State private var swing = false
    @State private var drag: CGFloat = 0

    /// - Parameters:
    ///   - reminderWord: what VoiceOver says first ("Reminder").
    ///   - laterMenu: the Later choices (in an hour, this evening, tomorrow).
    public init(
        when: LocalizedStringResource, task: LocalizedStringResource, source: LocalizedStringResource,
        reminderWord: LocalizedStringResource, doneLabel: Text, laterLabel: Text,
        onOpen: @escaping () -> Void, onDone: @escaping () -> Void, onDismiss: @escaping () -> Void,
        @ViewBuilder laterMenu: () -> LaterMenu
    ) {
        self.when = when
        self.task = task
        self.source = source
        self.reminderWord = reminderWord
        self.doneLabel = doneLabel
        self.laterLabel = laterLabel
        self.laterMenu = laterMenu()
        self.onOpen = onOpen
        self.onDone = onDone
        self.onDismiss = onDismiss
    }

    public var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Button(action: onOpen) {
                HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                    Image(systemName: "bell.fill")
                        .foregroundStyle(ReminderCardTokens.bell(colors))
                        .rotationEffect(.degrees(swing ? 14 : 0), anchor: .top)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(when).font(.footnote).foregroundStyle(ReminderCardTokens.when(colors))
                        Text(task).font(.body.weight(.semibold)).foregroundStyle(ReminderCardTokens.task(colors))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(source).font(.footnote).foregroundStyle(ReminderCardTokens.source(colors))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            HStack(spacing: Tokens.Spacing.s2) {
                Spacer(minLength: 0)
                Menu { laterMenu } label: { laterLabel }
                    .menuStyle(.button)
                    .buttonStyle(InkTokenButtonStyle(
                        fill: ReminderCardTokens.laterFill(colors), label: ReminderCardTokens.laterText(colors),
                        disabledFill: ReminderCardTokens.disabledFill(colors), disabledLabel: ReminderCardTokens.disabledText(colors),
                        focus: ReminderCardTokens.focus(colors)
                    ))
                Button(action: onDone) { doneLabel }
                    .buttonStyle(InkTokenButtonStyle(
                        fill: ReminderCardTokens.doneFill(colors), label: ReminderCardTokens.doneText(colors),
                        disabledFill: ReminderCardTokens.disabledFill(colors), disabledLabel: ReminderCardTokens.disabledText(colors),
                        focus: ReminderCardTokens.focus(colors)
                    ))
            }
        }
        .padding(Tokens.Spacing.s4)
        .background(shape.fill(ReminderCardTokens.container(colors)))
        .overlay(shape.strokeBorder(ReminderCardTokens.edge(colors), lineWidth: 1))
        .offset(y: min(drag, 0))
        .gesture(DragGesture(minimumDistance: 10).onChanged { drag = $0.translation.height }.onEnded { value in
            if value.translation.height < -40 { onDismiss() } else { withAnimation(motion.change(Tokens.Motion.select)) { drag = 0 } }
        })
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Dismiss"), onDismiss)
        .onAppear { InkAnnounce.post(reminderWord, when, task, source) }
        .task {
            guard motion.moves else { return }
            // The bell swings twice (400 ms).
            withAnimation(.easeInOut(duration: 0.1).repeatCount(4, autoreverses: true)) { swing = true }
            try? await Task.sleep(for: .milliseconds(400))
            withAnimation(.easeOut(duration: 0.1)) { swing = false }
        }
    }
}

public extension View {
    /// Shows `card` at the top safe area while it is non-nil: it drops in from the top edge (a crossfade with Reduce
    /// Motion, at once in e-ink mode).
    func inkReminderCard<Card: View>(_ card: Card?) -> some View {
        modifier(InkReminderPresenter(card: card))
    }
}

private struct InkReminderPresenter<Card: View>: ViewModifier {
    let card: Card?

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    func body(content: Content) -> some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        content
            .overlay(alignment: .top) {
                if let card {
                    card.padding(.horizontal, Tokens.Spacing.s4).padding(.top, Tokens.Spacing.s2)
                        .frame(maxWidth: 520)
                        .transition(motion.moves ? .move(edge: .top).combined(with: .opacity) : .opacity)
                }
            }
            .animation(motion.change(Tokens.Motion.bar), value: card != nil)
    }
}

// MARK: Sync status

/// Where sync stands, in words and an icon: the card at the foot of the sidebar, or the pill (`compact`). A tap opens
/// the sync details. VoiceOver: "Sync, Needs attention, Sync stopped a day ago, button."
public struct InkSyncStatus: View {
    public enum Status: Equatable, Sendable {
        case synced, syncing, offline, attention
        /// Reading a big folder, 0…1.
        case indexing(Double)
    }

    private let state: Status
    private let title: Text
    private let label: Text
    private let detail: Text?
    private let compact: Bool
    private let action: () -> Void

    @Environment(\.inkColors) private var colors

    /// - Parameters:
    ///   - title: "Sync", what VoiceOver says first.
    ///   - label: the state in words ("Synced", "Needs attention").
    public init(_ state: Status, title: Text, label: Text, detail: Text? = nil, compact: Bool = false, action: @escaping () -> Void) {
        self.state = state
        self.title = title
        self.label = label
        self.detail = detail
        self.compact = compact
        self.action = action
    }

    static func icon(_ state: Status, _ c: Tokens.Color) -> (systemImage: String, color: Color) {
        switch state {
        case .synced: ("checkmark.icloud", SyncStatusTokens.syncedIcon(c))
        case .syncing: ("arrow.triangle.2.circlepath", SyncStatusTokens.syncingIcon(c))
        case .offline: ("icloud.slash", SyncStatusTokens.offlineIcon(c))
        case .attention: ("exclamationmark.icloud", SyncStatusTokens.attentionIcon(c))
        case .indexing: ("magnifyingglass", SyncStatusTokens.syncingIcon(c))
        }
    }

    public var body: some View {
        Button(action: action) {
            InkSyncStatusBody(state: state, label: label, detail: detail, compact: compact)
        }
        .buttonStyle(InkSyncStatusStyle(compact: compact))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title + Text(verbatim: ", ") + label)
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(.isButton)
    }

    private var accessibilityValue: Text {
        var parts: [Text] = []
        if let detail { parts.append(detail) }
        if case .indexing(let value) = state { parts.append(Text(value, format: .percent.precision(.fractionLength(0)))) }
        return parts.isEmpty ? Text(verbatim: "") : parts.dropFirst().reduce(parts[0]) { $0 + Text(verbatim: ", ") + $1 }
    }
}

private struct InkSyncStatusBody: View {
    let state: InkSyncStatus.Status
    let label: Text
    let detail: Text?
    let compact: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        let icon = InkSyncStatus.icon(state, colors)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: icon.systemImage)
                    .foregroundStyle(isEnabled ? icon.color : SyncStatusTokens.disabled(colors))
                    .symbolEffect(.rotate, options: .repeat(.continuous), isActive: state == .syncing && motion.moves)
                VStack(alignment: .leading, spacing: 0) {
                    label.font(.subheadline.weight(.semibold))
                        .foregroundStyle(isEnabled ? SyncStatusTokens.label(colors) : SyncStatusTokens.disabled(colors))
                    if let detail, !compact {
                        detail.font(.footnote).foregroundStyle(isEnabled ? SyncStatusTokens.detail(colors) : SyncStatusTokens.disabled(colors))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if !compact { Spacer(minLength: 0) }
            }
            if case .indexing(let value) = state, !compact {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(SyncStatusTokens.track(colors))
                        Capsule().fill(SyncStatusTokens.bar(colors)).frame(width: proxy.size.width * min(max(value, 0), 1))
                    }
                }
                .frame(height: 4)
                .animation(motion.change(Tokens.Motion.syncStatus), value: value)
            }
        }
        .animation(motion.change(Tokens.Motion.syncStatus), value: state)
    }
}

private struct InkSyncStatusStyle: ButtonStyle {
    let compact: Bool

    func makeBody(configuration: Configuration) -> some View {
        InkSyncStatusChrome(configuration: configuration, compact: compact)
    }
}

private struct InkSyncStatusChrome: View {
    let configuration: ButtonStyleConfiguration
    let compact: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 999 : Tokens.Radius.m, style: .continuous)
        configuration.label
            .padding(.horizontal, compact ? Tokens.Spacing.s3 : Tokens.Spacing.s3)
            .padding(.vertical, compact ? Tokens.Spacing.s1 : Tokens.Spacing.s3)
            .frame(minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
            .background(shape.fill(SyncStatusTokens.container(colors)))
            .overlay(shape.strokeBorder(SyncStatusTokens.edge(colors), lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(shape)
            .modifier(InkFocusRing(shape: shape, color: SyncStatusTokens.focus(colors), isFocused: isFocused))
    }
}

// MARK: Tip

/// A one-time hint next to the thing it explains: a raised bubble pointing at it, with Turn off tips, Got it and a
/// close button. TipKit (in the app) decides when it shows; `.inkTip(…)` places it. VoiceOver: "Tip. Tap with two
/// fingers to undo."
public struct InkTip: View {
    private let title: Text
    private let message: Text
    private let gotItLabel: Text
    private let turnOffLabel: Text?
    private let closeLabel: Text
    private let arrowEdge: Edge
    private let pointerAt: CGFloat?
    private let onGotIt: () -> Void
    private let onTurnOff: (() -> Void)?
    private let onClose: () -> Void

    @Environment(\.inkColors) private var colors
    @AccessibilityFocusState private var focused: Bool

    /// - Parameters:
    ///   - title: "Tip".
    ///   - arrowEdge: the side the pointer is on, toward the thing it explains.
    ///   - pointerAt: where the pointer sits along that side, from the leading or top end; nil for the middle.
    public init(
        _ title: Text, message: Text, gotItLabel: Text, turnOffLabel: Text? = nil, closeLabel: Text, arrowEdge: Edge = .top,
        pointerAt: CGFloat? = nil,
        onGotIt: @escaping () -> Void, onTurnOff: (() -> Void)? = nil, onClose: @escaping () -> Void
    ) {
        self.title = title
        self.message = message
        self.gotItLabel = gotItLabel
        self.turnOffLabel = turnOffLabel
        self.closeLabel = closeLabel
        self.arrowEdge = arrowEdge
        self.pointerAt = pointerAt
        self.onGotIt = onGotIt
        self.onTurnOff = onTurnOff
        self.onClose = onClose
    }

    public var body: some View {
        let shape = InkTipShape(arrowEdge: arrowEdge, pointerAt: pointerAt)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                Image(systemName: "lightbulb").foregroundStyle(TipTokens.label(colors)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    title.font(.footnote.weight(.semibold)).foregroundStyle(TipTokens.label(colors))
                    message.font(.subheadline).foregroundStyle(TipTokens.text(colors)).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityFocused($focused)
                Spacer(minLength: 0)
            }
            // Room for the close button in the corner.
            .padding(.trailing, Tokens.Size.hitTarget - Tokens.Spacing.s3)
            Rectangle().fill(TipTokens.divider(colors)).frame(height: 1).accessibilityHidden(true)
            HStack(spacing: Tokens.Spacing.s2) {
                if let turnOffLabel, let onTurnOff {
                    Button(action: onTurnOff) { turnOffLabel }
                        .buttonStyle(InkTokenButtonStyle(fill: nil, label: TipTokens.quietAction(colors), disabledFill: nil,
                                                         disabledLabel: TipTokens.actionDisabled(colors), focus: TipTokens.focus(colors)))
                }
                Spacer(minLength: 0)
                Button(action: onGotIt) { gotItLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: TipTokens.action(colors), disabledFill: nil,
                                                     disabledLabel: TipTokens.actionDisabled(colors), focus: TipTokens.focus(colors)))
            }
        }
        .padding([.horizontal, .top], Tokens.Spacing.s3)
        .padding(.bottom, Tokens.Spacing.s1)
        .padding(Edge.Set(arrowEdge), InkTipShape.arrow)
        // The pointer is measured from the leading end, so the shape turns round in Arabic.
        .background(shape.fill(TipTokens.container(colors)).flipsForRightToLeftLayoutDirection(true))
        .overlay(shape.stroke(TipTokens.edge(colors), lineWidth: 1).flipsForRightToLeftLayoutDirection(true))
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(TipTokens.close(colors))
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(closeLabel)
            .padding(arrowEdge == .top ? .top : [], InkTipShape.arrow)
            .padding(arrowEdge == .trailing ? .trailing : [], InkTipShape.arrow)
        }
        .frame(maxWidth: 340)
        // Always as tall as its words: offered less height, the bubble would centre its content and push the pointer
        // out of its own frame (seen on iOS, where the words are larger).
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, onClose)
        .onAppear { focused = true }
    }
}

/// The bubble with its pointer.
struct InkTipShape: Shape {
    static let arrow: CGFloat = 8
    var arrowEdge: Edge
    var pointerAt: CGFloat? = nil

    func path(in rect: CGRect) -> Path {
        let a = Self.arrow
        var body = rect
        switch arrowEdge {
        case .top: body.origin.y += a; body.size.height -= a
        case .bottom: body.size.height -= a
        case .leading: body.origin.x += a; body.size.width -= a
        case .trailing: body.size.width -= a
        }
        var path = Path(roundedRect: body, cornerRadius: Tokens.Radius.m, style: .continuous)
        // The pointer's middle, kept clear of the rounded corners.
        let lo = Tokens.Radius.m + a
        let px = pointerAt.map { rect.minX + min(max($0, lo), rect.width - lo) } ?? rect.midX
        let py = pointerAt.map { rect.minY + min(max($0, lo), rect.height - lo) } ?? rect.midY
        var arrow = Path()
        switch arrowEdge {
        case .top:
            arrow.move(to: CGPoint(x: px - a, y: body.minY)); arrow.addLine(to: CGPoint(x: px, y: rect.minY))
            arrow.addLine(to: CGPoint(x: px + a, y: body.minY))
        case .bottom:
            arrow.move(to: CGPoint(x: px - a, y: body.maxY)); arrow.addLine(to: CGPoint(x: px, y: rect.maxY))
            arrow.addLine(to: CGPoint(x: px + a, y: body.maxY))
        case .leading:
            arrow.move(to: CGPoint(x: body.minX, y: py - a)); arrow.addLine(to: CGPoint(x: rect.minX, y: py))
            arrow.addLine(to: CGPoint(x: body.minX, y: py + a))
        case .trailing:
            arrow.move(to: CGPoint(x: body.maxX, y: py - a)); arrow.addLine(to: CGPoint(x: rect.maxX, y: py))
            arrow.addLine(to: CGPoint(x: body.maxX, y: py + a))
        }
        arrow.closeSubpath()
        path.addPath(arrow)
        return path
    }
}

public extension View {
    /// Shows `tip` under this view while it is non-nil, its pointer at this view's middle, growing from it (a
    /// crossfade with Reduce Motion, at once in e-ink mode). `alignment` .leading (the default) lines the bubble up
    /// with this view's leading edge, .trailing with its trailing edge, for a tool at the end of a bar.
    func inkTip(_ tip: InkTip?, alignment: HorizontalAlignment = .leading, width: CGFloat = 300) -> some View {
        modifier(InkTipPresenter(tip: tip, alignment: alignment, width: width))
    }
}

private struct InkTipPresenter: ViewModifier {
    let tip: InkTip?
    let alignment: HorizontalAlignment
    let width: CGFloat

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink
    @State private var anchor = CGSize.zero

    func body(content: Content) -> some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        let trailing = alignment == .trailing
        let middle = anchor.width / 2
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { anchor = $0 }
            .overlay(alignment: trailing ? .topTrailing : .topLeading) {
                if let tip {
                    tip.withPointer(at: trailing ? width - middle : middle)
                        .frame(width: width)
                        .fixedSize(horizontal: false, vertical: true)
                        .offset(y: anchor.height)
                        .transition(motion.moves ? .scale(scale: Tokens.Motion.scaleEnter, anchor: trailing ? .topTrailing : .topLeading)
                            .combined(with: .opacity) : .opacity)
                }
            }
            .zIndex(tip == nil ? 0 : 1)
            .animation(motion.change(Tokens.Motion.popover), value: tip != nil)
    }
}

extension InkTip {
    /// The same tip with its pointer at `at` points from the leading end.
    func withPointer(at: CGFloat) -> InkTip {
        InkTip(title, message: message, gotItLabel: gotItLabel, turnOffLabel: turnOffLabel, closeLabel: closeLabel,
               arrowEdge: arrowEdge, pointerAt: at, onGotIt: onGotIt, onTurnOff: onTurnOff, onClose: onClose)
    }
}

/// While more tips wait: "2 tips", a pill that shows the next one.
public struct InkTipPill: View {
    private let label: Text
    private let action: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ label: Text, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Label { label } icon: { Image(systemName: "lightbulb") }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(TipTokens.label(colors))
                .padding(.horizontal, Tokens.Spacing.s3)
                .padding(.vertical, Tokens.Spacing.s1)
                .background(Capsule().fill(TipTokens.container(colors)))
                .overlay(Capsule().strokeBorder(TipTokens.edge(colors), lineWidth: 1))
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: Consent sheet

/// One point of a Consent sheet: what happens or what stays.
public struct InkConsentPoint: Identifiable {
    public let id: Int
    let systemImage: String
    let text: Text

    public init(_ id: Int, systemImage: String, _ text: Text) {
        self.id = id
        self.systemImage = systemImage
        self.text = text
    }
}

/// Asks once before something starts or leaves the device: a title, two or three points, small print, the action
/// named with a verb and a way out, and an optional tick. Show it with `.inkConsentSheet(…)`.
public struct InkConsentSheet: View {
    private let title: Text
    private let points: [InkConsentPoint]
    private let smallPrint: Text?
    private let tick: (label: Text, isOn: Binding<Bool>)?
    private let actionLabel: Text
    private let isDanger: Bool
    private let notNowLabel: Text
    private let onAction: () -> Void
    private let onNotNow: () -> Void

    @Environment(\.inkColors) private var colors

    public init(
        _ title: Text, points: [InkConsentPoint], smallPrint: Text? = nil, tick: (label: Text, isOn: Binding<Bool>)? = nil,
        actionLabel: Text, isDanger: Bool = false, notNowLabel: Text,
        onAction: @escaping () -> Void, onNotNow: @escaping () -> Void
    ) {
        self.title = title
        self.points = points
        self.smallPrint = smallPrint
        self.tick = tick
        self.actionLabel = actionLabel
        self.isDanger = isDanger
        self.notNowLabel = notNowLabel
        self.onAction = onAction
        self.onNotNow = onNotNow
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                title.font(.title2.weight(.semibold)).foregroundStyle(ConsentSheetTokens.title(colors))
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                    ForEach(points) { point in
                        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                            Image(systemName: point.systemImage).foregroundStyle(ConsentSheetTokens.pointIcon(colors))
                                .frame(width: 24).accessibilityHidden(true)
                            point.text.font(.body).foregroundStyle(ConsentSheetTokens.text(colors))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if let tick {
                    Toggle(isOn: tick.isOn) { tick.label.foregroundStyle(ConsentSheetTokens.text(colors)) }
                        .toggleStyle(.inkCheckbox)
                }
                if let smallPrint {
                    smallPrint.font(.footnote).foregroundStyle(ConsentSheetTokens.small(colors))
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(spacing: Tokens.Spacing.s1) {
                    Button(action: onAction) { actionLabel.frame(maxWidth: .infinity) }
                        .buttonStyle(InkTokenButtonStyle(
                            fill: isDanger ? ConsentSheetTokens.dangerFill(colors) : ConsentSheetTokens.primaryFill(colors),
                            label: isDanger ? ConsentSheetTokens.dangerText(colors) : ConsentSheetTokens.primaryText(colors),
                            disabledFill: ConsentSheetTokens.disabledFill(colors), disabledLabel: ConsentSheetTokens.disabledText(colors),
                            focus: ConsentSheetTokens.focus(colors)
                        ))
                        .accessibilityIdentifier("consent.action")
                    Button(action: onNotNow) { notNowLabel.frame(maxWidth: .infinity) }
                        .buttonStyle(InkTokenButtonStyle(
                            fill: nil, label: ConsentSheetTokens.action(colors), disabledFill: nil,
                            disabledLabel: ConsentSheetTokens.disabledText(colors), focus: ConsentSheetTokens.focus(colors)
                        ))
                        .accessibilityIdentifier("consent.notNow")
                }
            }
            .padding(Tokens.Spacing.s6)
        }
        .accessibilityAction(.escape, onNotNow)
    }
}

public extension View {
    /// The Consent sheet in the system's sheet: medium and large detents, the drag indicator, a solid
    /// `consent-sheet` background. `busy` blocks dragging it away (while sending).
    func inkConsentSheet(isPresented: Binding<Bool>, busy: Bool = false, @ViewBuilder content: @escaping () -> InkConsentSheet) -> some View {
        modifier(InkConsentPresenter(isPresented: isPresented, busy: busy, sheet: content))
    }
}

private struct InkConsentPresenter: ViewModifier {
    @Binding var isPresented: Bool
    let busy: Bool
    let sheet: () -> InkConsentSheet

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented) {
            sheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(ConsentSheetTokens.container(colors))
                .interactiveDismissDisabled(busy)
                .environment(\.inkColors, colors)
        }
    }
}
