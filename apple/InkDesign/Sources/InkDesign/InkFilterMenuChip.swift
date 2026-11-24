// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Filter menu chip (design/elements/filter-menu-chip.json, group 1 Controls). Apple step: own style, a SwiftUI
// Menu whose label is drawn from the element tokens; once a value is set, the clear button sits beside it in the same
// capsule. The menu itself is the system's (Menu can't color its rows): it grows from the chip, works with keyboard and
// pointer, and VoiceOver reads a pop-up button ("Folder, Biology, pop-up button"). HIG: Pull-down buttons, Menus.

/// The design system's Filter menu chip:
/// `InkFilterMenuChip(Text("Folder"), value: biology ? Text("Biology") : nil, clearLabel: Text("Clear filter"), onClear: { … }) { menu }`.
public struct InkFilterMenuChip<MenuContent: View>: View {
    private let name: Text
    private let value: Text?
    private let clearLabel: Text
    private let onClear: () -> Void
    private let menu: MenuContent

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inkEInk) private var eink

    /// - Parameters:
    ///   - name: the filter's name (Folder).
    ///   - value: what it shows once set (Biology, or "2"); nil while no value is set.
    ///   - clearLabel: what VoiceOver says for ×, once a value is set ("Clear filter").
    public init(
        _ name: Text,
        value: Text?,
        clearLabel: Text,
        onClear: @escaping () -> Void,
        @ViewBuilder menu: () -> MenuContent
    ) {
        self.name = name
        self.value = value
        self.clearLabel = clearLabel
        self.onClear = onClear
        self.menu = menu()
    }

    public var body: some View {
        let look = InkFilterChipLook.of(set: value != nil, enabled: isEnabled, colors)
        let target = eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget
        HStack(spacing: 0) {
            Menu {
                menu
            } label: {
                InkFilterChipLabel(name: name, value: value, look: look)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel(name)
            .accessibilityValue(value ?? Text(verbatim: ""))
            if value != nil {
                Button(action: onClear) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(look.clear)
                        .frame(width: target, height: target)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clearLabel)
                .padding(.vertical, -(target - InkChipMetrics.height) / 2)
                .padding(.leading, -Tokens.Spacing.s2)
            }
        }
        .frame(height: InkChipMetrics.height)
        .background(Capsule().fill(look.fill))
        .overlay(Capsule().strokeBorder(look.edge, lineWidth: look.edgeWidth))
        .frame(minHeight: target)
    }
}

/// "N of M" after a row of filters while any filter is on.
public struct InkFilterCount: View {
    private let text: Text

    @Environment(\.inkColors) private var colors

    public init(_ text: Text) {
        self.text = text
    }

    public var body: some View {
        text.font(.footnote).foregroundStyle(FilterMenuChipTokens.count(colors)).monospacedDigit()
    }
}

/// The colors of the chip in a state, each from its element token (`filter-menu-chip-…`). Set has the 1.5 pt accent
/// edge as its mark; the fill alone never shows it.
struct InkFilterChipLook: Equatable {
    let fill: Color
    let edge: Color
    let edgeWidth: CGFloat
    let label: Color
    let chevron: Color
    let clear: Color

    static func of(set: Bool, enabled: Bool, _ c: Tokens.Color) -> InkFilterChipLook {
        guard enabled else {
            let disabled = FilterMenuChipTokens.disabled(c)
            return InkFilterChipLook(
                fill: FilterMenuChipTokens.fill(c), edge: disabled, edgeWidth: set ? 1.5 : 1, label: disabled, chevron: disabled,
                clear: disabled
            )
        }
        return set
            ? InkFilterChipLook(
                fill: FilterMenuChipTokens.setFill(c), edge: FilterMenuChipTokens.setEdge(c), edgeWidth: 1.5,
                label: FilterMenuChipTokens.setLabel(c), chevron: FilterMenuChipTokens.setLabel(c), clear: FilterMenuChipTokens.clear(c)
            )
            : InkFilterChipLook(
                fill: FilterMenuChipTokens.fill(c), edge: FilterMenuChipTokens.edge(c), edgeWidth: 1,
                label: FilterMenuChipTokens.label(c), chevron: FilterMenuChipTokens.chevron(c), clear: FilterMenuChipTokens.clear(c)
            )
    }
}

/// The name (or "Folder: Biology") and the chevron. A long value is cut in the middle; VoiceOver reads it in full.
struct InkFilterChipLabel: View {
    let name: Text
    let value: Text?
    let look: InkFilterChipLook

    var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            Group {
                if let value {
                    Text("\(name): \(value)")
                } else {
                    name
                }
            }
            .lineLimit(1)
            .truncationMode(.middle)
            // About 24 characters, then cut in the middle.
            .frame(maxWidth: 240, alignment: .leading)
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(look.chevron)
                .accessibilityHidden(true)
        }
        .font(.subheadline)
        .foregroundStyle(look.label)
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(height: InkChipMetrics.height)
        .contentShape(Capsule())
    }
}
