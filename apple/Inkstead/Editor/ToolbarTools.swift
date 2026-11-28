// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// A tool the custom toolbar can hold (M9), by its id in the core's
/// toolbar layout.
struct ToolbarTool: Identifiable, Hashable {
    let id: String

    static let more = ToolbarTool(id: "more")

    /// The editor tool it picks; nil for the slot that opens every tool.
    var editorTool: EditorTool? {
        switch id {
        case "eraser": .eraser
        case "lasso": .lasso
        case "shapes": .shape
        case "text": .text
        case "connector": .connector
        case "space": .space
        case "laser": .laser
        default: InkTool(rawValue: id).map { .pen($0) }
        }
    }

    var icon: InkIcon {
        switch editorTool {
        case .pen(let pen)?: InkIcon.forTool(pen)
        case .eraser?: .eraser
        case .lasso?: .lasso
        case .shape?: .shapes
        case .text?: .text
        case .connector?: .connector
        case .space?: .space
        case .laser?: .laser
        case nil: .tools
        }
    }

    var title: String {
        switch editorTool {
        case .pen(let pen)?: pen.name
        case .eraser?: L10n.tr("Eraser")
        case .lasso?: L10n.tr("Lasso")
        case .shape?: CanvasL10n.tr("Shapes")
        case .text?: CanvasL10n.tr("Text")
        case .connector?: CanvasL10n.tr("Connector")
        case .space?: CanvasL10n.tr("Insert space")
        case .laser?: CanvasL10n.tr("Laser")
        case nil: CanvasL10n.tr("More tools")
        }
    }

    /// The M4 pens and tools work on pages with the canvas only.
    var needsCanvas: Bool {
        switch editorTool {
        case .pen(let pen)?: !InkTool.allCases.contains(pen)
        case .eraser?, .lasso?, nil: false
        default: true
        }
    }

    /// The accessibility id the UI tests and the tray used before M9.
    var accessibilityID: String {
        switch editorTool {
        case .pen(let pen)?: "tool.\(pen.rawValue)"
        case .shape?: "tool.shape"
        case nil: "tool.more"
        default: "tool.\(id)"
        }
    }
}

extension NotebookEditorModel {
    /// What a toolbar tool is set to, read after its name: the eraser's mode, which a tap on
    /// the active eraser switches (PEN-10).
    func toolValue(_ item: ToolbarTool) -> String? {
        item.editorTool == .eraser ? eraserMode.title : nil
    }

    /// The toolbar's tools that work on this page.
    var toolbarTools: [ToolbarTool] {
        DisplaySettings.shared.toolbar.tools.map(ToolbarTool.init).filter { hasCanvas || !$0.needsCanvas }
    }

    /// Whether the active tool is not on the toolbar, so the "More tools"
    /// slot stands for it.
    var toolIsOffBar: Bool {
        !toolbarTools.contains { $0.editorTool == tool } || trayOverflow.contains { $0.editorTool == tool }
    }

    /// The icon of the active tool, for the slot standing in for it.
    var offBarIcon: InkIcon {
        switch tool {
        case .pen(let pen): InkIcon.forTool(pen)
        case .eraser: .eraser
        case .lasso: .lasso
        default: slotIcon
        }
    }

    /// Whether the active tool has options to show beside a side rail.
    var hasRailOptions: Bool {
        if case .pen(let pen) = tool { return pen == .tape || pen == .calligraphy || pen == .brush }
        return true
    }

    func pickToolbarTool(_ item: ToolbarTool) {
        switch item.editorTool {
        case nil:
            showsMoreTools.toggle()
        case .shape?:
            selectTool(.shape)
            canvasSheet = .shapes
        case let editorTool? where editorTool.pen != nil && editorTool == tool:
            // Tapping the active pen again opens its settings (flow 2, Writing A2).
            Tips.shared.dismiss(.penSettings)
            showsPenBox.toggle()
        case let editorTool?:
            selectTool(editorTool)
        }
    }
}
