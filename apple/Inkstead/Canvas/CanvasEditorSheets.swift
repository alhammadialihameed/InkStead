// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

/// The one file picker of the editor: Insert › From Files (an image) or Insert › Video
/// (PAG-27). SwiftUI shows only one `.fileImporter` per view, so both share it.
enum CanvasFileImport: Equatable {
    case image
    case video

    /// The picker a sheet asks for; nil for the other sheets.
    init?(_ sheet: CanvasSheet?) {
        switch sheet {
        case .files: self = .image
        case .videos: self = .video
        default: return nil
        }
    }

    var contentTypes: [UTType] {
        switch self {
        case .image: [.image]
        case .video: [.movie]
        }
    }
}

/// The M4 sheets, dialogs and pickers of the notebook editor, in one modifier
/// so the editor view only adds one line.
struct CanvasEditorSheets: ViewModifier {
    @Bindable var model: NotebookEditorModel

    @Environment(\.horizontalSizeClass) private var sizeClass

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Which picker is open: the sheet is already nil when the picker hands back a file.
    @State private var importing: CanvasFileImport?

    private var sheetBinding: Binding<CanvasSheet?> {
        Binding(
            get: { model.canvasSheet.flatMap { $0 == .files || $0 == .videos ? nil : $0 } },
            set: { model.canvasSheet = $0 }
        )
    }

    /// From Files or Video: one picker for both (a second `.fileImporter` on the same view never opened).
    private var importerBinding: Binding<Bool> {
        Binding(get: { CanvasFileImport(model.canvasSheet) != nil }, set: { if !$0 { model.canvasSheet = nil } })
    }

    /// The phone's detents. On an iPad a medium sheet floated low over the pen
    /// tray, which showed under it, and cut off the sheet's own last rows, so
    /// there every sheet opens as a full form sheet.
    private func detents(_ phone: Set<PresentationDetent>) -> Set<PresentationDetent> {
        // At the accessibility text sizes the phone's sheets open full height too (as ToolTray's do).
        sizeClass == .compact && !typeSize.isAccessibilitySize ? phone : [.large]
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
                        CameraPicker { data, ext in model.insertCameraPhoto(data: data, ext: ext) }
                            .ignoresSafeArea()
                    case .link:
                        LinkPickerSheet(model: model)
                    case .linkedFrom:
                        LinkedFromSheet(model: model)
                            .presentationDetents(detents([.medium, .large]))
                    case .export:
                        ExportSheet(model: model, initialAllPages: true)
                    case .exportPage:
                        if LumenFlags.shared.whiteboard, model.currentPageIsWhiteboard {
                            LumenBoardExport(model: model)
                                .id(ObjectIdentifier(model))
                        } else {
                            ExportSheet(model: model, initialAllPages: false)
                        }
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
            .fileImporter(
                isPresented: importerBinding,
                allowedContentTypes: (CanvasFileImport(model.canvasSheet) ?? importing ?? .image).contentTypes
            ) { result in
                let kind = importing
                importing = nil
                guard case .success(let url) = result, let kind else { return }
                switch kind {
                case .video:
                    Task { @MainActor in
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        await model.insertVideo(at: url)
                    }
                case .image:
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url) {
                        model.insertImage(data: data, ext: url.pathExtension)
                    }
                }
            }
            .onChange(of: model.canvasSheet) { _, sheet in
                if let kind = CanvasFileImport(sheet) { importing = kind }
            }
            .inkAlert(
                Text(verbatim: model.pendingEvent?.title ?? ""),
                isPresented: Binding(get: { model.pendingEvent != nil }, set: { if !$0 { model.pendingEvent = nil } }),
                message: Text(canvas: "Calendar events are shown here, not saved in the notebook. Put on page makes a text box you keep."),
                actions: [
                    InkAlertAction(Text(canvas: "Cancel"), role: .cancel) { model.pendingEvent = nil },
                    // The event is taken when the dialog is built: closing it clears `pendingEvent` first.
                    InkAlertAction(Text(canvas: "Put on page")) { [event = model.pendingEvent] in
                        if let event { model.putOnPage(event) }
                        model.pendingEvent = nil
                    },
                ]
            )
    }
}

