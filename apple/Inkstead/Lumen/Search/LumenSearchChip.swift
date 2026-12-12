// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The visual capsule is smaller than the menu and clear targets.
struct LumenSearchFilter<MenuContent: View>: View {
    let name: Text
    let value: Text?
    let clearLabel: Text
    let onClear: () -> Void
    let menu: MenuContent

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    private var controlContrast = LumenControlContrast()

    init(_ name: Text, value: Text?, clearLabel: Text, onClear: @escaping () -> Void,
         @ViewBuilder menu: () -> MenuContent) {
        self.name = name
        self.value = value
        self.clearLabel = clearLabel
        self.onClear = onClear
        self.menu = menu()
    }

    var body: some View {
        let target = eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget
        HStack(spacing: 0) {
            InkMenuButton { menu } label: {
                HStack(spacing: 6) {
                    value ?? name
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold)).accessibilityHidden(true)
                }
                .padding(.leading, 10)
                .padding(.trailing, value == nil ? 10 : 0)
                .frame(minWidth: target, minHeight: target)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(name)
            .accessibilityValue(value ?? Text(verbatim: ""))
            .accessibilityAddTraits(value != nil ? .isSelected : [])
            if value != nil {
                InkTapArea(action: onClear) {
                    Image(systemName: "xmark")
                        .frame(width: target, height: target)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(clearLabel)
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(colors.onSurface)
        .background {
            Color.clear
                .inkSelected(value != nil, in: Capsule(), unselectedFill: colors.surfaceSunken, edgeWidth: controlContrast.edgeWidth)
                .padding(.vertical, 7)
        }
    }
}

struct LumenSearchChip: View {
    let title: Text
    let selected: Bool
    let action: () -> Void
    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    private var controlContrast = LumenControlContrast()

    var body: some View {
        let target = eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget
        InkTapArea(action: action) {
            HStack(spacing: 4) {
                if selected { Image(systemName: "checkmark").font(.caption.bold()).accessibilityHidden(true) }
                title
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(selected ? colors.surface : colors.onSurface)
            .padding(.horizontal, 10)
            .frame(minWidth: target, minHeight: 28)
            .inkSelected(selected, in: Capsule(), unselectedFill: colors.surfaceSunken, selectedFill: colors.onSurface,
                         edgeWidth: controlContrast.edgeWidth)
            .frame(minHeight: target)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
