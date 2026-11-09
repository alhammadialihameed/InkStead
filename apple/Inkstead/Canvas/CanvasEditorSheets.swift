// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

/// The M4 sheets, dialogs and pickers of the notebook editor, in one modifier
/// so the editor view only adds one line.
struct CanvasEditorSheets: ViewModifier {
    @Bindable var model: NotebookEditorModel

    @Environment(\.horizontalSizeClass) private var sizeClass

    private var sheetBinding: Binding<CanvasSheet?> {
        Binding(
            get: { model.canvasSheet.flatMap { $0 == .files ? nil : $0 } },
            set: { model.canvasSheet = $0 }
        )
    }

    private var filesBinding: Binding<Bool> {
        Binding(get: { model.canvasSheet == .files }, set: { if !$0 { model.canvasSheet = nil } })
    }

    /// The phone's detents. On an iPad a medium sheet floated low over the pen
    /// tray, which showed under it, and cut off the sheet's own last rows, so
    /// there every sheet opens as a full form sheet.
    private func detents(_ phone: Set<PresentationDetent>) -> Set<PresentationDetent> {
        sizeClass == .compact ? phone : [.large]
    }

    func body(content: Content) -> some View {
        content
            .sheet(item: sheetBinding) { sheet in
                Group {
                    switch sheet {
                    case .shapes:
                        ShapePanel(model: model)
                            .presentationDetents(detents([.medium, .large]))
                    case .stickers:
                        StickerSheet(model: model)
                            .presentationDetents(detents([.medium, .large]))
                    case .photos:
                        PhotoPicker { data, ext in model.insertImage(data: data, ext: ext) }
                            .ignoresSafeArea()
                    case .photosAt(let x, let y):
                        PhotoPicker { data, ext in model.insertImage(data: data, ext: ext, at: CGPoint(x: x, y: y)) }
                            .ignoresSafeArea()
                    case .camera:
                        CameraPicker { data, ext in model.insertImage(data: data, ext: ext) }
                            .ignoresSafeArea()
                    case .link:
                        LinkPickerSheet(model: model)
                    case .linkedFrom:
                        LinkedFromSheet(model: model)
                            .presentationDetents(detents([.medium, .large]))
                    case .export:
                        ExportSheet(model: model)
                    case .restyle:
                        RestyleSheet(model: model)
                            .presentationDetents(detents([.medium]))
                    case .moveToPage:
                        MoveToPageSheet(model: model)
                            .presentationDetents(detents([.medium, .large]))
                    case .eraseAll:
                        // Large: at medium the "Erase all" button sat below the fold.
                        EraserFilterSheet(model: model)
                            .presentationDetents([.large])
                    case .crop(let id):
                        CropSheet(model: model, objectID: id)
                    case .altText(let id):
                        AltTextSheet(model: model, objectID: id)
                            .presentationDetents(detents([.medium]))
                    case .math(let source):
                        MathSheet(model: model, source: source)
                            .presentationDetents(detents([.medium, .large]))
                    case .graph(let id, let isNew):
                        GraphSheet(model: model, objectID: id, isNew: isNew)
                            .presentationDetents([.large])
                    case .files:
                        EmptyView()
                    }
                }
                .inkThemed()
            }
            .fileImporter(isPresented: filesBinding, allowedContentTypes: [.image]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    model.insertImage(data: data, ext: url.pathExtension)
                }
            }
            .confirmationDialog(
                model.pendingEvent?.title ?? "",
                isPresented: Binding(get: { model.pendingEvent != nil }, set: { if !$0 { model.pendingEvent = nil } }),
                titleVisibility: .visible
            ) {
                Button(CanvasL10n.tr("Put on page")) {
                    if let event = model.pendingEvent { model.putOnPage(event) }
                    model.pendingEvent = nil
                }
                Button(CanvasL10n.tr("Cancel"), role: .cancel) { model.pendingEvent = nil }
            } message: {
                Text(canvas: "Calendar events are shown here, not saved in the notebook. Put on page makes a text box you keep.")
            }
    }
}

/// The canvas items of the editor's ⋯ menu, in its submenus (#174): what
/// changes how this page reads or behaves (Page), study tools (Study) and,
/// in a planner, the dates (top level).
struct CanvasPageMenu: View {
    @Bindable var model: NotebookEditorModel
    let page: InkPageInfo

    var body: some View {
        Section {
            Button(model.readMode ? CanvasL10n.tr("Leave read mode") : CanvasL10n.tr("Read mode"), systemImage: "book") {
                model.setReadMode(!model.readMode)
            }
            .accessibilityIdentifier("editor.readMode")
            Toggle(isOn: Binding(get: { model.opensInRead }, set: { model.setOpensInRead($0) })) {
                Label { Text(canvas: "Open in read mode") } icon: { Image(systemName: "book.closed") }
            }
            Button(page.locked ? CanvasL10n.tr("Unlock page") : CanvasL10n.tr("Lock page"), systemImage: page.locked ? "lock.open" : "lock") {
                model.togglePageLock()
            }
            .accessibilityIdentifier("editor.lockPage")
        }
        if model.hasInkTools {
            // Live math (AUD-21, flow 12 switch A2): Off, This page, Notebook.
            Menu {
                Picker(selection: Binding(get: { model.liveMathMode }, set: { model.setLiveMathMode($0) })) {
                    Text(math: "Off").tag(LiveMathMode.off)
                    Text(math: "This page").tag(LiveMathMode.page)
                    Text(math: "Notebook").tag(LiveMathMode.notebook)
                } label: {
                    Text(math: "Live math")
                }
                .pickerStyle(.inline)
                Text(math: "Each page keeps its own variables, also when it is on for the notebook.")
            } label: {
                Label {
                    Text(verbatim: "\(MathL10n.tr("Live math")) · \(model.liveMathMode.title)")
                } icon: {
                    Image(systemName: "function")
                }
            }
            .accessibilityIdentifier("editor.liveMath")
        }
        if page.isWhiteboard {
            Button(CanvasL10n.tr("Fit content"), systemImage: "arrow.up.left.and.arrow.down.right") { model.fitContent() }
        }
    }
}

/// "Linked from" (PAG-11 backlinks to this page) in the Page submenu of the ⋯ menu.
struct CanvasLinkedFromItem: View {
    @Bindable var model: NotebookEditorModel

    var body: some View {
        Button(CanvasL10n.format("Linked from (%lld)", model.linkedFrom.count), systemImage: "link") {
            model.canvasSheet = .linkedFrom
        }
    }
}

/// The Study submenu of the ⋯ menu (M7: LRN-06, LRN-07, the timer and focus).
struct CanvasStudyMenu: View {
    @Bindable var model: NotebookEditorModel

    var body: some View {
        Button(SL.tr("Start study timer"), systemImage: "timer") {
            StudyTimer.shared.start("focus", subject: model.notebookPath)
        }
        .accessibilityIdentifier("editor.studyTimer")
        Button(SL.tr("Focus mode"), systemImage: "scope") { FocusMode.shared.isActive = true }
            .accessibilityIdentifier("editor.focus")
        if model.library.study != nil, !model.isReadOnly {
            // Also in the title bar on iPad; here for the phone.
            Button(SL.tr("Lasso picks cards"), systemImage: "lasso") { model.toggleLassoCards() }
                .accessibilityAddTraits(model.lassoPicksCards ? .isSelected : [])
        }
        if model.tapeStrips > 0 {
            Button(SL.tr("Make \(model.tapeStrips) occlusion cards from tape"), systemImage: "rectangle.dashed") {
                model.occlusionFromTape()
            }
            .accessibilityIdentifier("editor.tapeCards")
        }
        if !model.pageCardMarks.isEmpty {
            Text(SL.tr("\(Set(model.pageCardMarks.map(\.block)).count) cards from this page"))
        }
    }
}

/// A planner's dates, at the top of the ⋯ menu.
struct CanvasPlannerItems: View {
    @Bindable var model: NotebookEditorModel

    var body: some View {
        if model.isPlanner {
            Section {
                Button(CanvasL10n.tr("Today"), systemImage: "calendar") { model.goToToday() }
                PlannerCalendarMenu(model: model)
            }
        }
    }
}
