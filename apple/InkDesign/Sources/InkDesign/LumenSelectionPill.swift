// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Selection pill element (design/elements/selection-pill.json): the mark of the selected item in a one-of-many row
// (a segment, a filter chip, a sidebar or list row). The accent-container fill with a 1.5 pt accent edge: the edge
// carries the 3:1, the fill alone never shows selection (tools/design/check_selected_edge.py). When the choice changes
// the pill slides from the old item to the new one with `standard`; with Reduce Motion it jumps and only the colors
// fade; in e-ink mode it jumps.

/// The pill itself, in `shape`: fill and edge. Decoration: the item carries the selected trait.
public struct LumenSelectionPill<S: InsettableShape>: View {
    private let shape: S

    @Environment(\.inkColors) private var colors

    public init(in shape: S) {
        self.shape = shape
    }

    public var body: some View {
        shape.fill(SelectionPillTokens.fill(colors))
            .overlay(shape.strokeBorder(SelectionPillTokens.edge(colors), lineWidth: 1.5))
            .accessibilityHidden(true)
    }
}

struct LumenSelectionPillItem<S: InsettableShape, ID: Hashable>: ViewModifier {
    let isSelected: Bool
    let shape: S
    let namespace: Namespace.ID?
    let id: ID

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.self) private var environment

    func body(content: Content) -> some View {
        let slides = LumenMotionMode(environment) == .full
        content
            .fontWeight(isSelected ? .semibold : nil)
            .foregroundStyle(!isEnabled ? SelectionPillTokens.disabled(colors)
                             : isSelected ? SelectionPillTokens.labelSelected(colors) : SelectionPillTokens.label(colors))
            .background {
                if isSelected {
                    if slides, let namespace {
                        LumenSelectionPill(in: shape).matchedGeometryEffect(id: id, in: namespace)
                    } else {
                        LumenSelectionPill(in: shape)
                    }
                }
            }
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

public extension View {
    /// An item of a one-of-many row with the selection pill behind it while `isSelected`. Items of one row share
    /// `namespace`, so the pill slides between them; change the selection with `LumenMotion.animation(LumenMotion.selection, mode)`.
    func lumenSelectionPill<S: InsettableShape, ID: Hashable>(_ isSelected: Bool, in shape: S, namespace: Namespace.ID?,
                                                               id: ID = "lumen.selectionPill") -> some View {
        modifier(LumenSelectionPillItem(isSelected: isSelected, shape: shape, namespace: namespace, id: id))
    }
}

/// A one-of-many row of text items with the selection pill: filter chips (All, Notebooks, PDFs) or segments.
public struct LumenPillRow<Item: Hashable>: View {
    private let items: [Item]
    @Binding private var selection: Item
    private let label: (Item) -> Text

    @Namespace private var pill
    @Environment(\.self) private var environment
    @Environment(\.inkEInk) private var eink

    public init(_ items: [Item], selection: Binding<Item>, label: @escaping (Item) -> Text) {
        self.items = items
        _selection = selection
        self.label = label
    }

    public var body: some View {
        let mode = LumenMotionMode(environment)
        HStack(spacing: Tokens.Spacing.s1) {
            ForEach(Array(items.enumerated()), id: \.element) { index, item in
                Button {
                    withAnimation(LumenMotion.animation(LumenMotion.selection, mode)) { selection = item }
                } label: {
                    label(item).font(.subheadline)
                        .padding(.horizontal, Tokens.Spacing.s3)
                        .frame(minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
                        .contentShape(Capsule())
                        .lumenSelectionPill(item == selection, in: Capsule(), namespace: pill)
                }
                .buttonStyle(.plain)
                .accessibilityValue(Text("\(index + 1) of \(items.count)"))
            }
        }
    }
}
