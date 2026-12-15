// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

public extension EnvironmentValues {
    /// Opt in only when the control has another visible cue for selection.
    @Entry var inkSoftControlEdges = false
    @Entry var inkSoftSearchFields = false
}

// The one selected look for every selectable control: the accent-container fill and a 1.5 pt accent edge. The fill on
// its own is 1.15 to 1.57:1 against the surfaces, too little to tell an on button from an off one (WCAG 1.4.11 asks
// 3:1 of a state); the edge is 6.0:1 (light) and 9.2:1 (dark). Ali, 2026-11-28: "many buttons and switches are hard
// to read in dark/light mode". `tools/design/check_selected_edge.py` fails on a selected fill drawn without it.

/// The fill and edge of a selected control, in `shape`, behind its content.
public struct InkSelectedLook<S: InsettableShape>: ViewModifier {
    let isSelected: Bool
    let shape: S
    let unselectedFill: Color
    let selectedFill: Color?
    let edgeWidth: CGFloat

    @Environment(\.inkColors) private var colors

    /// - Parameter selectedFill: a fill of the control's own while selected (the tape pill's tape); the edge stays.
    public init(_ isSelected: Bool, in shape: S, unselectedFill: Color = .clear, selectedFill: Color? = nil,
                edgeWidth: CGFloat = 1.5) {
        self.isSelected = isSelected
        self.shape = shape
        self.unselectedFill = unselectedFill
        self.selectedFill = selectedFill
        self.edgeWidth = edgeWidth
    }

    public func body(content: Content) -> some View {
        content
            .background(shape.fill(isSelected ? selectedFill ?? ToolButtonTokens.selectedFill(colors) : unselectedFill))
            .overlay {
                if isSelected && edgeWidth > 0 {
                    shape.strokeBorder(ToolButtonTokens.selectedEdge(colors), lineWidth: edgeWidth)
                }
            }
    }
}

public extension View {
    /// The default edge distinguishes selectable controls. A navigation row with a separate
    /// selection cue can opt out with zero width when contrast settings allow it.
    func inkSelected<S: InsettableShape>(_ isSelected: Bool, in shape: S, unselectedFill: Color = .clear,
                                         selectedFill: Color? = nil, edgeWidth: CGFloat = 1.5) -> some View {
        modifier(InkSelectedLook(isSelected, in: shape, unselectedFill: unselectedFill, selectedFill: selectedFill,
                                 edgeWidth: edgeWidth))
    }
}
