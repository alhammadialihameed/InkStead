// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The bar over a selection (flow 2 lasso bar, PEN-13, PAG-19): color, copy,
/// arrange, tidy and the options of the selected object, then Delete and Done.
struct LassoBar: View {
    @Bindable var model: NotebookEditorModel

    @Environment(\.inkColors) private var colors

    private var countText: String {
        let selection = model.canvasSelection
        if selection.objects.isEmpty {
            return CanvasL10n.format("%lld strokes", selection.strokes.count)
        }
        return CanvasL10n.format("%lld items", selection.count)
    }

    var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            Text(verbatim: countText)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.horizontal, Tokens.Spacing.s3)
                .accessibilityIdentifier("selection.count")
            divider

            if model.hasCanvas {
                if model.selectionIsLocked {
                    barButton(CanvasL10n.tr("Unlock"), symbol: "lock.open", id: "selection.unlock") { model.setSelectionLocked(false) }
                } else {
                    colorMenu
                    copyMenu
                    SelectionDragHandle(model: model)
                    arrangeMenu
                    tidyMenu
                    objectMenu
                    moreMenu
                }
                divider
            }

            Button(role: .destructive, action: model.deleteSelection) {
                Label(L10n.tr("Delete"), systemImage: "trash")
                    .labelStyle(.iconOnly)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.danger)
                    .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
            }
            .disabled(model.selectionIsLocked)
            .accessibilityIdentifier("selection.delete")
            Button(action: model.clearSelection) {
                Text(L10n.tr("Done"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .frame(minHeight: Tokens.Size.hitTarget)
            }
            .accessibilityIdentifier("selection.done")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Tokens.Spacing.s2)
        .padding(.vertical, Tokens.Spacing.s1)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: 1)
        )
    }

    private var divider: some View {
        Rectangle().fill(colors.outline).frame(width: 1, height: 28)
    }

    private func barButton(_ title: String, symbol: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }

    private func menuLabel(_ title: String, symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.body)
            .foregroundStyle(colors.onSurface)
            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
            .accessibilityLabel(title)
    }

    // MARK: Menus

    private var colorMenu: some View {
        Menu {
            ForEach(InkPalette.pens) { entry in
                Button(entry.title) { model.recolorSelection(entry.hex) }
            }
            Divider()
            Menu(CanvasL10n.tr("Line width")) {
                ForEach([0.3, 0.5, 0.8, 1.2, 2.0], id: \.self) { mm in
                    Button(String(format: "%.1f mm", mm)) { model.setSelectionWidth(Units.mm(mm)) }
                }
            }
        } label: {
            menuLabel(CanvasL10n.tr("Color"), symbol: "paintpalette")
        }
        .accessibilityIdentifier("selection.color")
    }

    private var copyMenu: some View {
        Menu {
            Button(CanvasL10n.tr("Copy"), systemImage: "doc.on.doc") { model.copySelection() }
            Button(CanvasL10n.tr("Cut"), systemImage: "scissors") { model.copySelection(cut: true) }
            Button(CanvasL10n.tr("Duplicate"), systemImage: "plus.square.on.square") { model.duplicateSelection() }
            Button(CanvasL10n.tr("Copy as Mermaid"), systemImage: "point.3.connected.trianglepath.dotted") { model.copySelectionAsMermaid() }
        } label: {
            menuLabel(CanvasL10n.tr("Copy"), symbol: "doc.on.doc")
        }
        .accessibilityIdentifier("selection.copy")
    }

    private var arrangeMenu: some View {
        Menu {
            Button(CanvasL10n.tr("Bring to front"), systemImage: "square.3.layers.3d.top.filled") { model.reorderSelection("front") }
            Button(CanvasL10n.tr("Bring forward"), systemImage: "square.2.layers.3d.top.filled") { model.reorderSelection("forward") }
            Button(CanvasL10n.tr("Send backward"), systemImage: "square.2.layers.3d.bottom.filled") { model.reorderSelection("backward") }
            Button(CanvasL10n.tr("Send to back"), systemImage: "square.3.layers.3d.bottom.filled") { model.reorderSelection("back") }
            Divider()
            if model.selectionIsGrouped {
                Button(CanvasL10n.tr("Ungroup"), systemImage: "rectangle.3.group") { model.ungroupSelection() }
            } else if model.canvasSelection.count > 1 {
                Button(CanvasL10n.tr("Group"), systemImage: "rectangle.3.group.fill") { model.groupSelection() }
            }
            Button(CanvasL10n.tr("Lock"), systemImage: "lock") { model.setSelectionLocked(true) }
            Divider()
            let live = model.layers.filter { !$0.isDeleted && $0.id != model.activeLayerID }
            if !live.isEmpty {
                Menu(CanvasL10n.tr("Move to layer")) {
                    ForEach(live) { layer in
                        Button(layer.displayName) { model.moveSelection(toLayer: layer.id) }
                    }
                }
            }
            Button(CanvasL10n.tr("Move to page…"), systemImage: "arrow.right.doc.on.clipboard") { model.canvasSheet = .moveToPage }
        } label: {
            menuLabel(CanvasL10n.tr("Arrange"), symbol: "square.3.layers.3d")
        }
        .accessibilityIdentifier("selection.arrange")
    }

    private var tidyMenu: some View {
        Menu {
            if model.canvasSelection.count > 1 {
                Menu(CanvasL10n.tr("Align")) {
                    ForEach(AlignMode.allCases) { mode in
                        Button(mode.title) { model.align(mode) }
                    }
                }
                if model.canvasSelection.count > 2 {
                    Button(CanvasL10n.tr("Space evenly across"), systemImage: "distribute.horizontal.center") { model.distribute(horizontally: true) }
                    Button(CanvasL10n.tr("Space evenly down"), systemImage: "distribute.vertical.center") { model.distribute(horizontally: false) }
                }
            }
            if !model.canvasSelection.strokes.isEmpty {
                Button(CanvasL10n.tr("Straighten"), systemImage: "line.diagonal") { model.straightenSelection() }
                Button(CanvasL10n.tr("Convert to shape"), systemImage: "square.on.circle") { model.convertSelectionToShapes() }
                Button(MathL10n.tr("Math"), systemImage: "function") { model.openMathForSelection() }
                Button(CanvasL10n.tr("Reflow"), systemImage: "text.justify.leading") { model.reflowSelection() }
                Button(CanvasL10n.tr("Restyle…"), systemImage: "wand.and.stars") { model.canvasSheet = .restyle }
                Button(CanvasL10n.tr("Restore original"), systemImage: "arrow.uturn.backward") { model.restorOriginalSelection() }
            }
        } label: {
            menuLabel(CanvasL10n.tr("Tidy"), symbol: "wand.and.rays")
        }
        .accessibilityIdentifier("selection.tidy")
    }

    @ViewBuilder
    private var objectMenu: some View {
        if let image = model.selectedObject(of: .image) {
            Menu {
                Button(CanvasL10n.tr("Crop"), systemImage: "crop") { model.canvasSheet = .crop(image.id) }
                Button(CanvasL10n.tr("Flip horizontally"), systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right") {
                    model.flipImage(image, horizontal: true)
                }
                Button(CanvasL10n.tr("Flip vertically"), systemImage: "arrow.up.and.down.righttriangle.up.righttriangle.down") {
                    model.flipImage(image, horizontal: false)
                }
                Menu(CanvasL10n.tr("Opacity")) {
                    ForEach([1.0, 0.75, 0.5, 0.25], id: \.self) { value in
                        Button {
                            model.updateObject(image.id, ["opacity": value])
                        } label: {
                            Text(verbatim: "\(Int(value * 100)) %")
                        }
                    }
                }
                Button(CanvasL10n.tr("Alt text"), systemImage: "text.below.photo") { model.canvasSheet = .altText(image.id) }
            } label: {
                menuLabel(CanvasL10n.tr("Image"), symbol: "photo")
            }
            .accessibilityIdentifier("selection.image")
        } else if let table = model.selectedObject(of: .table) {
            Menu {
                Button(CanvasL10n.tr("Add row"), systemImage: "plus") {
                    model.tableActionAtEnd(table, op: "insertRow")
                }
                Button(CanvasL10n.tr("Add column"), systemImage: "plus") {
                    model.tableActionAtEnd(table, op: "insertCol")
                }
                Divider()
                Button(CanvasL10n.tr("Copy as Markdown"), systemImage: "doc.on.doc") { model.copyTable(table, markdown: true) }
                Button(CanvasL10n.tr("Copy for a spreadsheet"), systemImage: "tablecells") { model.copyTable(table, markdown: false) }
            } label: {
                menuLabel(CanvasL10n.tr("Table"), symbol: "tablecells")
            }
            .accessibilityIdentifier("selection.table")
        } else if let text = model.selectedObject(of: .text) {
            barButton(CanvasL10n.tr("Edit text"), symbol: "character.cursor.ibeam", id: "selection.editText") {
                model.beginEditing(text, cell: nil)
            }
        } else if let math = model.selectedMathObject {
            barButton(
                math.isGraph ? MathL10n.tr("Edit graph") : MathL10n.tr("Edit formula"),
                symbol: math.isGraph ? "chart.xyaxis.line" : "function", id: "selection.editMath"
            ) {
                model.openMath(for: math)
            }
        }
    }

    private var moreMenu: some View {
        Menu {
            Button(CanvasL10n.tr("Add link…"), systemImage: "link") { model.canvasSheet = .link }
            if !model.canvasSelection.strokes.isEmpty {
                Button(CanvasL10n.tr("Measure"), systemImage: "ruler") { model.measureSelection() }
                if model.selectedStrokes.contains(where: { $0.mirrorOf != nil || $0.group != nil }) {
                    Button(CanvasL10n.tr("Select mirrored ink"), systemImage: "arrow.left.and.right") { model.selectMirrorGroup() }
                }
            }
            Button(CanvasL10n.tr("Make a sticker"), systemImage: "face.smiling") { model.makeStickerFromSelection(name: CanvasL10n.tr("My sticker"), packID: "custom") }
            if !model.canvasSelection.strokes.isEmpty {
                Divider()
                Button(SL.tr("Make flashcard"), systemImage: "rectangle.on.rectangle") { model.startFlashcard() }
                    .accessibilityIdentifier("selection.flashcard")
                Button(SL.tr("Occlusion card"), systemImage: "rectangle.dashed") { model.startOcclusion() }
                    .accessibilityIdentifier("selection.occlusion")
            }
        } label: {
            menuLabel(CanvasL10n.tr("More"), symbol: "ellipsis")
        }
        .accessibilityIdentifier("selection.more")
    }
}

extension NotebookEditorModel {
    /// A table row or column added at the end, from the lasso bar.
    func tableActionAtEnd(_ table: InkObject, op: String) {
        guard let board else { return }
        let layout = TableLayout(table)
        let index = op == "insertRow" ? layout.rows.count : layout.columns.count
        do {
            applyCanvasChange(try board.tableEdit(table.id, op: op, index: index, to: 0))
        } catch {
            report(error)
        }
    }
}
