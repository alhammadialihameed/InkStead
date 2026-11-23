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
            get: { model.canvasSheet.flatMap { $0 == .files || $0 == .videos ? nil : $0 } },
            set: { model.canvasSheet = $0 }
        )
    }

    private var filesBinding: Binding<Bool> {
        Binding(get: { model.canvasSheet == .files }, set: { if !$0 { model.canvasSheet = nil } })
    }

    /// Insert › Video (PAG-27): a video from Files.
    private var videosBinding: Binding<Bool> {
        Binding(get: { model.canvasSheet == .videos }, set: { if !$0 { model.canvasSheet = nil } })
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
                    case .files, .videos:
                        EmptyView()
                    }
                }
                .inkThemed()
            }
            .fileImporter(isPresented: videosBinding, allowedContentTypes: [.movie]) { result in
                guard case .success(let url) = result else { return }
                Task { @MainActor in
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    await model.insertVideo(at: url)
                }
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

