// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The selection bar above the tray (flow 2, Lasso A3 and A2): freeform or
/// rectangle, then Ask while AI features are on (flow 14), Cut, Copy, Duplicate, Color, Delete and More, each an icon
/// over its name. More opens the rest of the actions as a two-column menu
/// above the bar (PEN-13, PAG-19).
struct LassoBar: View {
    @Bindable var model: NotebookEditorModel
    /// Flow 14: "Continue in Ask" hands the selection's chat to the editor's Ask sheet.
    var onContinueInAsk: (AIAskModel) -> Void = { _ in }
    @Bindable private var settings = CanvasSettings.shared
    @State private var showsMore = false
    /// Flow 14 (AUD-24): the Ask card, a popover from the bar on iPad and a sheet on iPhone.
    @State private var askCard: AIAskSelectionModel?
    @State private var aiState = AIState()
    /// A14-1: the selection in the bar's coordinates when the card opened; nil points at the bar.
    @State private var askAnchor: CGRect?
    /// The bar's frame in window points, to turn the selection's frame into the bar's coordinates.
    @State private var barFrame: CGRect = .zero
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Share as image: the picture on its way to the share sheet.
    @State private var sharedImage: EditorShareItem?

    @Environment(\.inkColors) private var colors

    private var countText: String { model.selectionCountPhrase }

    var body: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            // The count is a tag over the selection itself, on the page (InkPageView).
            if showsMore {
                LassoMoreMenu(model: model, onShare: shareImage) { showsMore = false }
                    .transition(.inkPop(anchor: .bottom))
            }
            bar
        }
        // Names under icons and the count tag stop growing at the largest standard size, so the
        // bar keeps to one row; VoiceOver and Large Content Viewer still read every name.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .inkAnimation(Tokens.Motion.popover, value: showsMore)
        .onChange(of: model.selection) { _, _ in
            showsMore = false
            closeAsk()
        }
        .readsAIState(aiService, into: $aiState)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { barFrame = $0 }
        // A14-1: the popover hangs from a clear view over the selection itself, so its anchor is that view's own
        // bounds. An anchor rect outside the bar (the selection on the page) is outside the view the popover is
        // attached to, where its arrow isn't placed reliably. With no selection on screen the clear view covers the bar.
        .overlay(alignment: .topLeading) {
            GeometryReader { bar in
                let anchor = askAnchor ?? CGRect(origin: .zero, size: bar.size)
                Color.clear
                    .frame(width: max(anchor.width, 1), height: max(anchor.height, 1))
                    .position(x: anchor.midX, y: anchor.midY)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    // Beside the selection (the arrow on the card's leading edge), above the bar otherwise.
                    .popover(item: $askCard, arrowEdge: askAnchor == nil ? Edge.bottom : Edge.leading) { card in
                        AIAskSelectionCard(
                            model: card,
                            onClose: closeAsk,
                            onPutOnPage: { answer in
                                askCard = nil
                                model.putAnswerOnPage(answer, compact: sizeClass == .compact)
                            },
                            onContinue: { continueInAsk(card) }
                        )
                        .presentationCompactAdaptation(.sheet)
                        .presentationDetents([.medium, .large])
                        .inkThemed()
                    }
            }
        }
        .sheet(item: AppLockController.shared.protectedPresentation($sharedImage, blocked: nil)) { file in
            ShareSheet(items: file.items) { done in
                if done { model.toast = EditorToast(message: CanvasL10n.tr("Shared as an image")) }
            }
        }
        .sheet(item: $model.pendingTextConversion) { conversion in
            LassoConvertToTextSheet(conversion: conversion) { updated, destination in
                model.applyTextConversion(updated, destination: destination)
            } onCancel: {
                model.pendingTextConversion = nil
            }
            .inkThemed()
        }
    }

    private var aiService: AIService? { libraryAI(model.library) }

    /// Ask first in the bar (f14_lasso_ask), while its switch is on and an engine answers questions.
    private var showsAsk: Bool {
        guard let service = aiService, model.hasCanvas, !model.selectionIsLocked, !model.notebookPath.isEmpty else { return false }
        return AIEntryRules.showsAskSelection(aiState, askEngine: service.engineConfig(.ask).engine)
    }

    private func openAsk() {
        guard let service = aiService else { return }
        if askCard != nil {
            closeAsk()
            return
        }
        showsMore = false
        model.flushSaves()
        let card = AIAskSelectionModel(service: service, notePath: model.notebookPath)
        if let screen = model.selectionOnScreen {
            askAnchor = AIAskAnchor.rect(selection: screen.selection, window: screen.window, bar: barFrame)
        } else {
            askAnchor = nil
        }
        askCard = card
        Task { @MainActor in
            let selection = await model.selectionForAsk()
            card.load(text: selection.text, picture: selection.picture)
        }
    }

    private func closeAsk() {
        askCard?.stop()
        askCard = nil
    }

    private func continueInAsk(_ card: AIAskSelectionModel) {
        let path = model.notebookPath
        let ask = AIAskModel(service: card.service, notePath: path, folderPath: LibraryPath.parent(path), scope: .note,
                             chat: card.chat, entries: card.continueEntries)
        askCard = nil
        onContinueInAsk(ask)
    }

    private func shareImage() {
        guard let image = model.selectionImage() else { return }
        sharedImage = EditorShareItem(items: [image])
    }

    /// One row where it fits (iPad). On an iPhone the mode goes above the actions, so Delete and
    /// More stay in sight; at larger text sizes the actions go in rows of three; scrolling is the
    /// last resort.
    private var bar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 2) {
                if model.hasCanvas {
                    modeTrack
                    Rectangle().fill(colors.outline).frame(width: 1, height: 28).padding(.horizontal, 6)
                }
                actions
            }
            VStack(spacing: 4) {
                if model.hasCanvas { modeTrack }
                HStack(spacing: 2) { actions }
            }
            // At the larger text sizes: the actions in rows of three, so every one stays whole.
            VStack(spacing: 4) {
                if model.hasCanvas { modeTrack }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) { actions }
            }
            VStack(spacing: 4) {
                if model.hasCanvas { modeTrack }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) { actions }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .modifier(LassoBarSurface(lumen: LumenFlags.shared.notebook))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: countText))
        .accessibilityAction(named: Text(L10n.tr("Done")), model.clearSelection)
        .accessibilityIdentifier("selectionBar")
    }

    @ViewBuilder
    private var actions: some View {
        if showsAsk {
            barButton(AIL10n.tr("Ask"), symbol: "sparkles", id: "selection.ask", isOn: askCard != nil, action: openAsk)
        }
        if model.hasCanvas {
            if model.selectionIsLocked {
                barButton(CanvasL10n.tr("Unlock"), symbol: "lock.open", id: "selection.unlock") { model.setSelectionLocked(false) }
            } else {
                barButton(CanvasL10n.tr("Cut"), symbol: "scissors", id: "selection.cut") { model.copySelection(cut: true) }
                barButton(CanvasL10n.tr("Copy"), symbol: "doc.on.doc", id: "selection.copy") { model.copySelection() }
                barButton(CanvasL10n.tr("Duplicate"), symbol: "plus.square.on.square", id: "selection.duplicate") { model.duplicateSelection() }
                colorMenu
            }
        }
        barButton(L10n.tr("Delete"), symbol: "trash", id: "selection.delete", tint: colors.danger, action: model.deleteSelectionFromBar)
            .disabled(model.selectionIsLocked)
        if model.hasCanvas, !model.selectionIsLocked {
            barButton(CanvasL10n.tr("More"), symbol: "ellipsis", id: "selection.more", isOn: showsMore) {
                showsMore.toggle()
            }
        }
    }

    /// Freeform or rectangle on a sunken track, the chosen one raised.
    private var modeTrack: some View {
        HStack(spacing: 0) {
            modeItem(CanvasL10n.tr("Freeform"), rectangle: false)
            modeItem(CanvasL10n.tr("Rectangle"), rectangle: true)
        }
        .padding(3)
        .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityIdentifier("lasso.mode")
    }

    private func modeItem(_ title: String, rectangle: Bool) -> some View {
        let selected = settings.lassoRectangle == rectangle
        return InkTapArea {
            withInkAnimation(Tokens.Motion.select) { settings.lassoRectangle = rectangle }
        } label: {
            Text(verbatim: title)
                .font(.footnote.weight(selected ? .semibold : .medium))
                .foregroundStyle(selected ? colors.accent : colors.onSurface)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(colors.surfaceRaised)
                            .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    /// An icon over its name, 58 wide at least, as in the prototype.
    private func barLabel(_ title: String, symbol: String, tint: Color? = nil, isOn: Bool = false) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: 19))
                .frame(height: 21)
            Text(verbatim: title)
                .font(.caption.weight(.medium))
                .lineLimit(1)
        }
        .foregroundStyle(isOn ? colors.accent : (tint ?? colors.onSurface))
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .frame(minWidth: 58, minHeight: Tokens.Size.hitTarget)
        .inkSelected(isOn, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
    }

    private func barButton(
        _ title: String, symbol: String, id: String, tint: Color? = nil, isOn: Bool = false, action: @escaping () -> Void
    ) -> some View {
        InkTapArea(action: action) {
            barLabel(title, symbol: symbol, tint: tint, isOn: isOn)
        }
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
        .accessibilityShowsLargeContentViewer {
            Image(systemName: symbol)
            Text(verbatim: title)
        }
        .accessibilityIdentifier(id)
    }

    private var colorMenu: some View {
        InkMenuButton {
            ForEach(InkPalette.pens) { entry in
                InkMenuItemButton(entry.title) { model.recolorSelection(entry.hex) }
            }
            Divider()
            InkMenuButton {
                ForEach([0.3, 0.5, 0.8, 1.2, 2.0], id: \.self) { mm in
                    InkMenuItemButton(String(format: "%.1f mm", mm)) { model.setSelectionWidth(Units.mm(mm)) }
                }
            } label: {
                Text(canvas: "Line width")
            }
        } label: {
            barLabel(CanvasL10n.tr("Color"), symbol: "paintpalette")
        }
        .accessibilityLabel(CanvasL10n.tr("Color"))
        .accessibilityIdentifier("selection.color")
    }
}

/// The rest of the selection's actions (flow 2, Lasso A2): a two-column menu
/// above the bar, rows 42 high with an icon and the action's name.
private struct LassoMoreMenu: View {
    @Bindable var model: NotebookEditorModel
    let onShare: () -> Void
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    private var hasStrokes: Bool { !model.canvasSelection.strokes.isEmpty }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: typeSize.isAccessibilitySize ? 1 : 2),
                alignment: .leading, spacing: 0
            ) {
                rows
            }
            .padding(6)
        }
        .scrollBounceBehavior(.basedOnSize)
        // Never wider than the screen: 440 ran 30 pt off each side of an iPhone SE.
        .frame(maxWidth: typeSize.isAccessibilitySize ? 380 : 440)
        .frame(maxHeight: 360)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(DisplaySettings.shared.eink ? 0 : 0.18), radius: 20, y: 16)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: 1) // outline-ok: the More menu's container
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("selection.moreMenu")
    }

    @ViewBuilder
    private var rows: some View {
        // The prototype's two columns first (flow 2, Lasso A2), read across:
        // Straighten lines, Convert to text; Convert to shapes, Insert space
        // above; Save as sticker, Add link; Move to layer, Share as image.
        if hasStrokes {
            row(CanvasL10n.tr("Straighten lines"), "line.diagonal") { model.straightenSelection() }
            row(CanvasL10n.tr("Convert to text"), "character.textbox", id: "selection.toText") {
                Task { await model.prepareConvertSelectionToText() }
            }
            row(CanvasL10n.tr("Convert to shapes"), "square.on.circle") { model.convertSelectionToShapes() }
            // UI-28: the handwriting read on the device, looked up, translated or searched (f3-m12).
            row(L10n.tr("Look up"), "character.book.closed", id: "selection.lookUp") {
                Task { await model.selectionTool(.lookUp) }
            }
            row(L10n.tr("Translate"), "translate", id: "selection.translate") {
                Task { await model.selectionTool(.translate) }
            }
            row(L10n.tr("Search the web"), "magnifyingglass", id: "selection.searchWeb") {
                Task { await model.selectionTool(.searchWeb) }
            }
        }
        if model.notebookCanvas != nil {
            row(CanvasL10n.tr("Insert space above"), "arrow.up.and.down.text.horizontal", id: "selection.spaceAbove") {
                model.insertSpaceAboveSelection()
            }
        }
        row(CanvasL10n.tr("Save as sticker"), "face.smiling") {
            model.makeStickerFromSelection(name: CanvasL10n.tr("My sticker"), packID: "custom")
        }
        row(CanvasL10n.tr("Add link…"), "link") { model.canvasSheet = .link }
        let live = model.layers.filter { !$0.isDeleted && $0.id != model.activeLayerID }
        if !live.isEmpty {
            menuRow(CanvasL10n.tr("Move to layer"), "square.3.layers.3d.down.right") {
                ForEach(live) { layer in
                    InkMenuItemButton(layer.displayName) { act { model.moveSelection(toLayer: layer.id) } }
                }
            }
        }
        row(CanvasL10n.tr("Share as image"), "square.and.arrow.up", id: "selection.shareImage", action: onShare)
        if hasStrokes {
            row(SL.tr("Make flashcard"), "rectangle.on.rectangle", id: "selection.flashcard") { model.startFlashcard() }
            row(SL.tr("Occlusion card"), "rectangle.dashed", id: "selection.occlusion") { model.startOcclusion() }
        }
        // Neutral: no arrow that reads wrong in Arabic (A7).
        row(CanvasL10n.tr("Move to page…"), "doc.on.clipboard") { model.canvasSheet = .moveToPage }
        menuRow(CanvasL10n.tr("Arrange"), "square.3.layers.3d") {
            InkMenuItemButton(CanvasL10n.tr("Bring to front"), systemImage: "square.3.layers.3d.top.filled") { act { model.reorderSelection("front") } }
            InkMenuItemButton(CanvasL10n.tr("Bring forward"), systemImage: "square.2.layers.3d.top.filled") { act { model.reorderSelection("forward") } }
            InkMenuItemButton(CanvasL10n.tr("Send backward"), systemImage: "square.2.layers.3d.bottom.filled") { act { model.reorderSelection("backward") } }
            InkMenuItemButton(CanvasL10n.tr("Send to back"), systemImage: "square.3.layers.3d.bottom.filled") { act { model.reorderSelection("back") } }
        }
        if model.canvasSelection.count > 1 {
            menuRow(CanvasL10n.tr("Align"), "align.horizontal.left") {
                ForEach(AlignMode.allCases) { mode in
                    InkMenuItemButton(mode.title) { act { model.align(mode) } }
                }
                if model.canvasSelection.count > 2 {
                    Divider()
                    InkMenuItemButton(CanvasL10n.tr("Space evenly across"), systemImage: "distribute.horizontal.center") { act { model.distribute(horizontally: true) } }
                    InkMenuItemButton(CanvasL10n.tr("Space evenly down"), systemImage: "distribute.vertical.center") { act { model.distribute(horizontally: false) } }
                }
            }
        }
        if model.selectionIsGrouped {
            row(CanvasL10n.tr("Ungroup"), "rectangle.3.group") { model.ungroupSelection() }
        } else if model.canvasSelection.count > 1 {
            row(CanvasL10n.tr("Group"), "rectangle.3.group.fill") { model.groupSelection() }
        }
        row(CanvasL10n.tr("Lock"), "lock") { model.setSelectionLocked(true) }
        if hasStrokes {
            row(MathL10n.tr("Math"), "function") { model.openMathForSelection() }
            row(CanvasL10n.tr("Reflow"), "text.justify.leading") { model.reflowSelection() }
            row(CanvasL10n.tr("Restyle…"), "wand.and.stars") { model.canvasSheet = .restyle }
            row(CanvasL10n.tr("Restore original"), "arrow.uturn.backward") { model.restorOriginalSelection() }
            row(CanvasL10n.tr("Measure"), "ruler") { model.measureSelection() }
            if model.selectedStrokes.contains(where: { $0.mirrorOf != nil || $0.group != nil }) {
                row(CanvasL10n.tr("Select mirrored ink"), "arrow.left.and.right") { model.selectMirrorGroup() }
            }
        }
        row(CanvasL10n.tr("Copy as Mermaid"), "point.3.connected.trianglepath.dotted") { model.copySelectionAsMermaid() }
        objectRows
    }

    @ViewBuilder
    private var objectRows: some View {
        if let image = model.selectedObject(of: .image) {
            row(CanvasL10n.tr("Crop"), "crop") { model.canvasSheet = .crop(image.id) }
            row(CanvasL10n.tr("Flip horizontally"), "arrow.left.and.right.righttriangle.left.righttriangle.right") {
                model.flipImage(image, horizontal: true)
            }
            row(CanvasL10n.tr("Flip vertically"), "arrow.up.and.down.righttriangle.up.righttriangle.down") {
                model.flipImage(image, horizontal: false)
            }
            menuRow(CanvasL10n.tr("Opacity"), "circle.lefthalf.filled") {
                ForEach([1.0, 0.75, 0.5, 0.25], id: \.self) { value in
                    InkMenuItemButton {
                        act { model.updateObject(image.id, ["opacity": value]) }
                    } label: {
                        Text(verbatim: "\(Int(value * 100)) %")
                    }
                }
            }
            row(CanvasL10n.tr("Alt text"), "text.below.photo") { model.canvasSheet = .altText(image.id) }
        } else if let table = model.selectedObject(of: .table) {
            row(CanvasL10n.tr("Add row"), "plus") { model.tableActionAtEnd(table, op: "insertRow") }
            row(CanvasL10n.tr("Add column"), "plus") { model.tableActionAtEnd(table, op: "insertCol") }
            row(CanvasL10n.tr("Copy as Markdown"), "doc.on.doc") { model.copyTable(table, markdown: true) }
            row(CanvasL10n.tr("Copy for a spreadsheet"), "tablecells") { model.copyTable(table, markdown: false) }
        } else if let text = model.selectedObject(of: .text) {
            row(CanvasL10n.tr("Edit text"), "character.cursor.ibeam", id: "selection.editText") { model.beginEditing(text, cell: nil) }
        } else if let math = model.selectedMathObject {
            row(math.isGraph ? MathL10n.tr("Edit graph") : MathL10n.tr("Edit formula"),
                math.isGraph ? "chart.xyaxis.line" : "function", id: "selection.editMath") {
                model.openMath(for: math)
            }
            // A formula keeps the strokes it was read from (Formula T6).
            if !model.formulaStrokeIDs(math.id).isEmpty {
                row(MathL10n.tr("Back to handwriting"), "scribble", id: "selection.backToInk") {
                    model.formulaBackToInk(math.id)
                }
            }
        }
    }

    private func act(_ action: () -> Void) {
        onClose()
        action()
    }

    private func rowLabel(_ title: String, _ symbol: String) -> some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: symbol)
                .font(.system(size: 17))
                .frame(width: 20)
            Text(verbatim: title)
                .font(.subheadline)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .foregroundStyle(colors.onSurface)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func row(_ title: String, _ symbol: String, id: String? = nil, action: @escaping () -> Void) -> some View {
        InkTapArea {
            onClose()
            action()
        } label: {
            rowLabel(title, symbol)
        }
        .accessibilityIdentifier(id ?? "selection.more.\(symbol)")
    }

    private func menuRow<Content: View>(_ title: String, _ symbol: String, @ViewBuilder content: () -> Content) -> some View {
        InkMenuButton {
            content()
        } label: {
            rowLabel(title, symbol)
        }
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

/// Flow 5 (`to-text`): lets the user choose between "Replace with text box" and "Insert into note".
private struct LassoConvertToTextSheet: View {
    @State var conversion: PendingTextConversion
    let onApply: (PendingTextConversion, ConvertToTextDestination) -> Void
    let onCancel: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var selectedNotePath: String

    init(
        conversion: PendingTextConversion,
        onApply: @escaping (PendingTextConversion, ConvertToTextDestination) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _conversion = State(initialValue: conversion)
        _selectedNotePath = State(initialValue: conversion.selectedNotePath ?? "")
        self.onApply = onApply
        self.onCancel = onCancel
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        Text(canvas: "Recognized text")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(colors.onSurfaceMuted)
                        Text(verbatim: conversion.text)
                            .font(.body)
                            .foregroundStyle(colors.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Tokens.Spacing.s3)
                            .background(
                                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                                    .fill(colors.surfaceRaised)
                            )
                            .accessibilityIdentifier("lasso.convert.preview")
                    }

                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        Text(canvas: "Note")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(colors.onSurfaceMuted)
                        InkPicker(selection: $selectedNotePath) {
                            ForEach(conversion.notes) { note in
                                Text(verbatim: note.name).tag(note.path)
                            }
                            Text(canvas: "New note").tag("")
                        } label: {
                            Text(canvas: "Insert into")
                        }
                        .accessibilityIdentifier("lasso.convert.notePicker")
                    }

                    VStack(spacing: Tokens.Spacing.s2) {
                        InkButton(variant: .primary) {
                            onApply(conversion, .insertIntoNote(selectedNotePath.isEmpty ? nil : selectedNotePath))
                        } label: {
                            Text(canvas: "Insert into note")
                                .frame(maxWidth: .infinity)
                        }
                        .accessibilityIdentifier("lasso.convert.insertNote")

                        InkButton(variant: .secondary) {
                            onApply(conversion, .replaceWithTextBox)
                        } label: {
                            Text(canvas: "Replace with text box")
                                .frame(maxWidth: .infinity)
                        }
                        .accessibilityIdentifier("lasso.convert.replace")
                    }
                }
                .padding(Tokens.Spacing.s4)
            }
            .background(colors.surface)
            .navigationTitle(Text(canvas: "Convert to text"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(L10n.tr("Cancel"), action: onCancel)
                        .accessibilityIdentifier("lasso.convert.cancel")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// The selection bar's surface. Classic: the raised card with its edge. Lumen (LumenFlags.notebook, board `InkSelBar`):
/// a control on Liquid Glass in 26 pt corners (the solid token with its edge where glass gives way), with the card
/// shadow except in e-ink mode.
private struct LassoBarSurface: ViewModifier {
    let lumen: Bool

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        let eink = DisplaySettings.shared.eink
        if lumen {
            let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
            content
                .lumenGlass(in: shape, interactive: false)
                .shadow(color: .black.opacity(eink ? 0 : 0.14), radius: 18, y: 10)
        } else {
            content
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(colors.surfaceRaised)
                        .shadow(color: .black.opacity(eink ? 0 : 0.14), radius: 16, y: 12)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(colors.outline, lineWidth: 1) // outline-ok: the lasso bar's container
                )
        }
    }
}
