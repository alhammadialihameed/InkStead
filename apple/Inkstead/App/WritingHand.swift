// SPDX-License-Identifier: GPL-3.0-or-later

import Observation
import SwiftUI

/// The hand someone writes with (UI-06). What opens beside the hand in the
/// editor (the side panel with pages and outline, the pen box) moves to the
/// other side, so the hand doesn't cover it.
enum WritingHand: String, CaseIterable, Identifiable {
    case left, right

    var id: String { rawValue }

    var title: String {
        switch self {
        case .left: L10n.tr("Left hand")
        case .right: L10n.tr("Right hand")
        }
    }

    /// What the choice does, as the hand cards and Settings say it.
    var effect: String {
        switch self {
        case .left: L10n.tr("Left hand. Menus and pop-ups open on the right.")
        case .right: L10n.tr("Right hand. Menus and pop-ups open on the left.")
        }
    }
}

/// Settings › Pen and handwriting › Writing hand, kept on this device
/// (`pen.writingHand`; absent means not set, which works as right).
@Observable
final class WritingHandSetting {
    static let shared = WritingHandSetting()
    static let key = "pen.writingHand"

    @ObservationIgnored private let defaults: UserDefaults
    /// nil: never chosen. The editor then keeps the side panel on the
    /// leading side, as it always did; in a left-to-right language that is
    /// the right hand's layout.
    private(set) var hand: WritingHand?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hand = WritingHand(rawValue: defaults.string(forKey: Self.key) ?? "")
    }

    func set(_ hand: WritingHand?) {
        self.hand = hand
        if let hand {
            defaults.set(hand.rawValue, forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
    }

    /// The line under Writing hand in Settings.
    var summary: String {
        switch hand {
        case nil: L10n.tr("Not set, so right")
        case .left: L10n.tr("Menus open on the right")
        case .right: L10n.tr("Menus open on the left")
        }
    }
}

/// Where the editor puts what opens beside the hand. Sides are physical:
/// a left hand gets the panel on the right of the screen also in Arabic.
enum HandLayout {
    /// The side panel (pages, outline, layers) is on the physical right.
    static func panelOnRight(hand: WritingHand?, rightToLeft: Bool) -> Bool {
        switch hand {
        // Not chosen: the leading side, as before the setting existed.
        case nil: rightToLeft
        case .left: true
        case .right: false
        }
    }

    /// The panel comes after the page in the layout direction (a trailing
    /// panel), rather than before it.
    static func panelTrails(hand: WritingHand?, rightToLeft: Bool) -> Bool {
        panelOnRight(hand: hand, rightToLeft: rightToLeft) != rightToLeft
    }

    /// The pen box above the floating tray: centred, or away from a left
    /// hand on the physical right.
    static func penBoxAlignment(hand: WritingHand?, rightToLeft: Bool) -> HorizontalAlignment {
        guard hand == .left else { return .center }
        return rightToLeft ? .leading : .trailing
    }

    /// The edge a trailing or leading panel slides in from.
    static func panelEdge(hand: WritingHand?, rightToLeft: Bool) -> Edge {
        panelTrails(hand: hand, rightToLeft: rightToLeft) ? .trailing : .leading
    }
}

/// Settings › Pen and handwriting › Writing hand: a card per hand with what
/// it does. The left hand's card is on the physical left, also in Arabic.
struct WritingHandCards: View {
    @State private var setting = WritingHandSetting.shared
    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var direction
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Tokens.Spacing.s2)) : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s2))
        layout {
            card(.left)
            card(.right)
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.vertical, Tokens.Spacing.s1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Writing hand"))
    }

    private func card(_ hand: WritingHand) -> some View {
        let selected = (setting.hand ?? .right) == hand
        return InkTapArea {
            setting.set(hand)
        } label: {
            HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                Image(systemName: "hand.draw")
                    .font(.title3)
                    .foregroundStyle(selected ? colors.accent : colors.onSurfaceMuted)
                    .scaleEffect(x: hand == .left ? -1 : 1)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: hand.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                    Text(verbatim: hand.effect)
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? colors.accent : colors.outlineStrong)
                    .accessibilityHidden(true)
            }
            .padding(Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The one selected look (fill and accent edge); not selected, the outline.
            .inkSelected(selected, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous),
                         unselectedFill: colors.surface)
            .overlay {
                if !selected {
                    RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(colors.outline, lineWidth: 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
        }
        .environment(\.layoutDirection, direction)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("settings.hand.\(hand.rawValue)")
    }
}
