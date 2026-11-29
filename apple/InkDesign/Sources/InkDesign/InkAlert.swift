// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Dialog (design/elements/dialog.json, group 1 Controls). Apple step: own control. SwiftUI's .alert and
// UIAlertController have no public colors (the destructive red is systemRed, 3.55:1 even on white, and the material
// does not follow our themes), so InkAlert draws the iOS 26 alert shape over a dimmed screen from the element tokens.
// Rebuilt: the modal trait with VoiceOver on the title, Escape and the two-finger scrub as Cancel, Return never on a
// destructive action. HIG: Alerts.

/// One button of a dialog: Cancel, a safe action, or a destructive one (in danger). Name actions with a verb.
public struct InkAlertAction: Identifiable {
    public enum Role: Sendable { case cancel, normal, destructive }

    public let id = UUID()
    let label: Text
    let role: Role
    let isEnabled: Bool
    let action: () -> Void

    public init(_ label: Text, role: Role = .normal, isEnabled: Bool = true, action: @escaping () -> Void = {}) {
        self.label = label
        self.role = role
        self.isEnabled = isEnabled
        self.action = action
    }
}

public extension View {
    /// Asks first, over a dimmed screen: a question as the title, one sentence on what happens and what stays, Cancel
    /// and the action. `field` is the one Text field of Rename and New folder.
    func inkAlert(
        _ title: Text,
        isPresented: Binding<Bool>,
        message: Text? = nil,
        actions: [InkAlertAction],
        field: AnyView? = nil
    ) -> some View {
        modifier(InkAlertPresenter(isPresented: isPresented, title: title, message: message, actions: actions, field: field))
    }
}

private struct InkAlertPresenter: ViewModifier {
    @Binding var isPresented: Bool
    let title: Text
    let message: Text?
    let actions: [InkAlertAction]
    let field: AnyView?

    func body(content: Content) -> some View {
        content.fullScreenCoverIfAvailable(isPresented: $isPresented) {
            InkAlertCard(title: title, message: message, actions: actions, field: field) { isPresented = false }
        }
    }
}

private extension View {
    @ViewBuilder
    func fullScreenCoverIfAvailable<Cover: View>(isPresented: Binding<Bool>, @ViewBuilder cover: @escaping () -> Cover) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented) {
            cover().presentationBackground(.clear)
        }
        #else
        sheet(isPresented: isPresented, content: cover)
        #endif
    }
}

/// The colors of the dialog, each from its element token (`dialog-…`).
struct InkAlertLook: Equatable {
    let container: Color
    let edge: Color
    let title: Color
    let message: Color
    let buttonFill: Color

    static func of(_ c: Tokens.Color) -> InkAlertLook {
        InkAlertLook(container: DialogTokens.container(c), edge: DialogTokens.edge(c), title: DialogTokens.title(c), message: DialogTokens.message(c), buttonFill: DialogTokens.buttonFill(c))
    }

    static func label(_ role: InkAlertAction.Role, enabled: Bool, _ c: Tokens.Color) -> Color {
        guard enabled else { return DialogTokens.actionDisabled(c) }
        return role == .destructive ? DialogTokens.danger(c) : DialogTokens.action(c)
    }
}

/// The card over the dimmed screen. Two actions sit side by side, Cancel first (leading); more stack, each named in
/// full, Cancel last.
struct InkAlertCard: View {
    let title: Text
    let message: Text?
    let actions: [InkAlertAction]
    let field: AnyView?
    let dismiss: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var titleFocused: Bool

    private var stacked: Bool { actions.count > 2 || dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        let look = InkAlertLook.of(colors)
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        ZStack {
            // The dimmed screen; a tap on it does nothing (the dialog asks for an answer).
            colors.scrim.ignoresSafeArea().accessibilityHidden(true)
            VStack(spacing: Tokens.Spacing.s4) {
                // At the largest text sizes a long message is taller than the screen: the words scroll and the buttons
                // stay in view (batch 15 iPhone: the recording notice's buttons ran below the screen, out of reach).
                ViewThatFits(in: .vertical) {
                    words(look)
                    ScrollView { words(look) }
                        .scrollBounceBehavior(.basedOnSize)
                }
                if let field { field }
                buttons(look)
            }
            .padding(Tokens.Spacing.s4)
            .frame(maxWidth: 320)
            .background(shape.fill(look.container))
            .overlay(shape.strokeBorder(look.edge, lineWidth: 1))
            .padding(Tokens.Spacing.s4)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { cancel() }
        }
        .onAppear { titleFocused = true }
    }

    /// The title and the message.
    private func words(_ look: InkAlertLook) -> some View {
        VStack(spacing: Tokens.Spacing.s2) {
            title
                .font(.headline)
                .foregroundStyle(look.title)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
            if let message {
                message.font(.subheadline).foregroundStyle(look.message)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func buttons(_ look: InkAlertLook) -> some View {
        let ordered = stacked
            ? actions.filter { $0.role != .cancel } + actions.filter { $0.role == .cancel }
            : actions.filter { $0.role == .cancel } + actions.filter { $0.role != .cancel }
        let layout = stacked ? AnyLayout(VStackLayout(spacing: Tokens.Spacing.s2)) : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s2))
        layout {
            ForEach(ordered) { action in
                Button {
                    dismiss()
                    action.action()
                } label: {
                    action.label
                        .font(.body.weight(action.role == .cancel ? .regular : .semibold))
                        .foregroundStyle(InkAlertLook.label(action.role, enabled: action.isEnabled, colors))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                        .background(Capsule().fill(look.buttonFill))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!action.isEnabled)
                .modifier(InkAlertKey(role: action.role))
            }
        }
    }

    private func cancel() {
        dismiss()
        actions.first { $0.role == .cancel }?.action()
    }
}

/// Escape is Cancel; Return is a safe action's, never a destructive one's.
private struct InkAlertKey: ViewModifier {
    let role: InkAlertAction.Role

    func body(content: Content) -> some View {
        switch role {
        case .cancel: content.keyboardShortcut(.cancelAction)
        case .normal: content.keyboardShortcut(.defaultAction)
        case .destructive: content
        }
    }
}
