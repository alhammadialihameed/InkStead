// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Toast stack element (design/elements/toast-stack.json): when a toast comes while one is showing, the older one
// steps back behind it (10 pt up, scale 0.94) and fades, so at most two show and only the front one can be used. Each
// is the Toast element's content: one sentence and at most one action, usually Undo, as semibold text in
// accent-inverse (underlined in e-ink, where that is the text color). The front one holds for toast-hold (4 s), 10 s
// with an action, then leaves and takes the older one with it. Reduce Motion: no stacking, the new toast crossfades in place. E-ink: at once.

/// The toasts on screen, oldest first: at most two. A screen keeps one and calls `show`.
@MainActor
@Observable
public final class LumenToastQueue {
    public struct Toast: Identifiable {
        public let id: UUID
        public let message: LocalizedStringResource
        public let actionLabel: Text?
        public let action: (() -> Void)?
    }

    /// How many toasts show at once.
    public nonisolated static let depth = 2
    /// How long the front toast stays: duration-toast-hold (4 s), and 10 s with an action (Undo), as long as an
    /// `InkToast` with one, so there is time to reach it with VoiceOver or Switch Control.
    public nonisolated static func hold(hasAction: Bool) -> TimeInterval {
        hasAction ? 10 : Tokens.Motion.toastHold
    }

    public private(set) var toasts: [Toast] = []

    public init() {}

    /// The toast that can be used.
    public var front: Toast? { toasts.last }

    /// Shows a toast in front; the one showing steps back, and a third replaces the one behind.
    @discardableResult
    public func show(_ message: LocalizedStringResource, actionLabel: Text? = nil, action: (() -> Void)? = nil) -> UUID {
        let toast = Toast(id: UUID(), message: message, actionLabel: actionLabel, action: action)
        toasts = Array((toasts + [toast]).suffix(Self.depth))
        return toast.id
    }

    /// The front toast leaves, with the one behind it. Nothing happens for a toast that already left or stands behind.
    public func dismiss(_ id: UUID) {
        guard front?.id == id else { return }
        toasts = []
    }

    /// The front toast's action (Undo), then the stack leaves. The toast behind can't be used.
    public func perform(_ id: UUID) {
        guard let toast = front, toast.id == id else { return }
        toasts = []
        toast.action?()
    }
}

/// One toast of the stack: the inverted capsule, its sentence and its action.
public struct LumenToast: View {
    private let toast: LumenToastQueue.Toast
    private let perform: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink

    public init(_ toast: LumenToastQueue.Toast, perform: @escaping () -> Void) {
        self.toast = toast
        self.perform = perform
    }

    public var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Text(toast.message).font(.subheadline).foregroundStyle(ToastStackTokens.text(colors))
                .fixedSize(horizontal: false, vertical: true)
            if let label = toast.actionLabel, toast.action != nil {
                Button(action: perform) {
                    label.font(.subheadline.weight(.semibold))
                        .underline(eink)
                        .foregroundStyle(ToastStackTokens.action(colors))
                        .frame(minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(LumenToastActionStyle())
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .frame(minHeight: 48)
        .background(Capsule().fill(ToastStackTokens.container(colors)))
        .frame(maxWidth: 560)
        .accessibilityElement(children: .contain)
    }
}

/// The action's focus ring in the toast's surface color; pressed dims the label a little.
private struct LumenToastActionStyle: ButtonStyle {
    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .modifier(InkFocusRing(shape: Capsule(), color: ToastStackTokens.focus(colors), isFocused: isFocused))
    }
}

/// The stack at the bottom centre, above the pen tray.
public struct LumenToastStack: View {
    private let queue: LumenToastQueue

    @Environment(\.self) private var environment

    public init(_ queue: LumenToastQueue) {
        self.queue = queue
    }

    public var body: some View {
        let mode = LumenMotionMode(environment)
        // With Reduce Motion and in e-ink mode only the front toast shows: nothing steps back.
        let shown = mode == .full ? queue.toasts : Array(queue.toasts.suffix(1))
        ZStack(alignment: .bottom) {
            ForEach(shown) { toast in
                let behind = toast.id != queue.front?.id
                LumenToast(toast) { queue.perform(toast.id) }
                    .offset(behind ? LumenMotion.toastStepBack : .zero)
                    .scaleEffect(behind ? LumenMotion.toastStepBackScale : 1)
                    .opacity(behind ? 0.45 : 1)
                    .allowsHitTesting(!behind)
                    .accessibilityHidden(behind)
                    .zIndex(behind ? 0 : 1)
                    .transition(LumenMotion.toastRise(mode))
            }
        }
        .animation(LumenMotion.toastAnimation(mode), value: queue.toasts.map(\.id))
    }
}

private struct LumenToastPresenter: ViewModifier {
    let queue: LumenToastQueue
    let waitWhile: (@MainActor () async -> Void)?

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            LumenToastStack(queue)
                .padding(.bottom, Tokens.Spacing.s4 + 56)
                .padding(.horizontal, Tokens.Spacing.s4)
                .task(id: queue.front?.id) {
                    guard let front = queue.front else { return }
                    AccessibilityNotification.Announcement(String(localized: front.message)).post()
                    try? await Task.sleep(for: .seconds(LumenToastQueue.hold(hasAction: front.action != nil && front.actionLabel != nil)))
                    // Waits while the pen is down (the app passes that in); with VoiceOver on it stays until used.
                    await waitWhile?()
                    guard !voiceOver, !Task.isCancelled else { return }
                    queue.dismiss(front.id)
                }
        }
    }
}

public extension View {
    /// Shows `queue`'s toasts at the bottom centre. `waitWhile` keeps the front toast while it runs, such as while the
    /// pen is down.
    func lumenToastStack(_ queue: LumenToastQueue, waitWhile: (@MainActor () async -> Void)? = nil) -> some View {
        modifier(LumenToastPresenter(queue: queue, waitWhile: waitWhile))
    }
}
