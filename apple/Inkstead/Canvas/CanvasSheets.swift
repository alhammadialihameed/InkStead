// SPDX-License-Identifier: GPL-3.0-or-later

import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// The sheets the M4 tools open from the editor: stickers, pickers, links,
// export, Restyle, moving to a page, erasing by kind, crop and alt text.

// MARK: - Stickers (PAG-18)

struct StickerSheet: View {
    let model: NotebookEditorModel

    @State private var packs: [InkStickerPack] = []
    @State private var packID = ""
    @State private var query = ""
    @State private var stickers: [InkSticker] = []
    @State private var importing = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    private let columns = [GridItem(.adaptive(minimum: 72), spacing: Tokens.Spacing.s3)]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        ForEach(packs.filter { !$0.hidden }) { pack in
                            InkTapArea {
                                packID = pack.id
                                reload()
                            } label: {
                                Text(verbatim: pack.name)
                                    .font(.subheadline.weight(.medium))
                                    .padding(.horizontal, Tokens.Spacing.s3)
                                    .frame(minHeight: 36)
                                    .inkSelected(pack.id == packID, in: Capsule(), unselectedFill: colors.surface)
                            }
                            .contextMenu {
                                if !pack.builtin || packs.filter({ !$0.hidden }).count > 1 {
                                    InkMenuItemButton(CanvasL10n.tr("Hide this pack"), systemImage: "eye.slash") { setHidden(pack, true) }
                                }
                            }
                        }
                    }
                    .padding(Tokens.Spacing.s3)
                }
                ScrollView {
                    if stickers.isEmpty {
                        Text(canvas: "No stickers found")
                            .foregroundStyle(colors.onSurfaceMuted)
                            .padding(Tokens.Spacing.s8)
                    }
                    LazyVGrid(columns: columns, spacing: Tokens.Spacing.s3) {
                        ForEach(stickers) { sticker in
                            InkTapArea {
                                model.placeSticker(sticker, packID: packID)
                                dismiss()
                            } label: {
                                StickerThumbnail(sticker: sticker, model: model)
                                    .frame(width: 64, height: 64)
                                    .frame(maxWidth: .infinity, minHeight: 72)
                                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surface))
                            }
                            .accessibilityLabel(sticker.name)
                        }
                    }
                    .padding(Tokens.Spacing.s3)
                }
            }
            .background(colors.surfaceRaised)
            .searchable(text: $query, prompt: Text(canvas: "Search stickers"))
            .onChange(of: query) { _, _ in reload() }
            .navigationTitle(CanvasL10n.tr("Stickers"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(CanvasL10n.tr("Close")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    InkMenuButton {
                        InkMenuItemButton(CanvasL10n.tr("Import a pack"), systemImage: "square.and.arrow.down") { importing = true }
                        let hidden = packs.filter(\.hidden)
                        if !hidden.isEmpty {
                            InkMenuButton {
                                ForEach(hidden) { pack in
                                    InkMenuItemButton(pack.name) { setHidden(pack, false) }
                                }
                            } label: {
                                Text(canvas: "Hidden packs")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel(CanvasL10n.tr("Sticker options"))
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.zip]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if let pack = try? model.libraryCanvas?.importPack(zip: url.path) {
                    load()
                    packID = pack.id
                    reload()
                }
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        packs = (try? model.libraryCanvas?.stickerPacks()) ?? []
        if packID.isEmpty || !packs.contains(where: { $0.id == packID && !$0.hidden }) {
            packID = packs.first { !$0.hidden }?.id ?? ""
        }
        reload()
    }

    private func reload() {
        guard !packID.isEmpty else {
            stickers = []
            return
        }
        stickers = (try? model.libraryCanvas?.stickers(packID: packID, query: query, language: AppSettings.shared.languageCode)) ?? []
    }

    private func setHidden(_ pack: InkStickerPack, _ hidden: Bool) {
        try? model.libraryCanvas?.setPackHidden(pack.id, hidden: hidden)
        load()
    }
}

/// A sticker's picture: PNG, SVG or an ink fragment.
struct StickerThumbnail: View {
    let sticker: InkSticker
    let model: NotebookEditorModel

    var body: some View {
        if let image = render() {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
        } else {
            InkIconView(icon: .sticker, size: 32)
        }
    }

    private func render() -> UIImage? {
        let path = sticker.path
        switch sticker.kind {
        case "png":
            return ObjectImageCache.shared.image(atPath: path)
        case "svg":
            return ObjectImageCache.shared.svg(atPath: path, fragment: nil)?.image(size: CGSize(width: 64, height: 64), background: .clear)
        default:
            guard let text = try? String(contentsOfFile: path, encoding: .utf8),
                  let source = try? model.board?.fragmentSVG(text),
                  let svg = SVGImage(source) else { return nil }
            return svg.image(size: CGSize(width: 64, height: 64), background: .clear)
        }
    }
}

// MARK: - Pickers (PAG-17)

struct PhotoPicker: UIViewControllerRepresentable {
    let onPick: (Data, String) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoPicker
        init(_ parent: PhotoPicker) { self.parent = parent }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.dismiss()
            guard let provider = results.first?.itemProvider else { return }
            let type = provider.registeredTypeIdentifiers.compactMap { UTType($0) }.first { $0.conforms(to: .image) } ?? .image
            provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
                guard let data else { return }
                let ext = type.preferredFilenameExtension ?? "jpg"
                DispatchQueue.main.async { self.parent.onPick(data, ext) }
            }
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let onPick: (Data, String) -> Void
    @Environment(\.dismiss) private var dismiss

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.dismiss()
            if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.9) {
                parent.onPick(data, "jpg")
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - Links (PAG-12)

struct LinkPickerSheet: View {
    let model: NotebookEditorModel
    @State private var tab = 0
    @State private var address = ""
    @State private var noteTarget = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                InkSegmentedControl(Text(canvas: "Link to"), selection: $tab, segments: [
                    InkSegment(0, Text(canvas: "Page")), InkSegment(1, Text(canvas: "Note or file")), InkSegment(2, Text(canvas: "Web")),
                ])
                .padding(Tokens.Spacing.s3)
                switch tab {
                case 0:
                    List(model.pages) { page in
                        InkTapArea(inList: true) {
                            model.addLink(model.linkTarget(forPage: page.id))
                            dismiss()
                        } label: {
                            HStack {
                                Text(verbatim: CanvasL10n.format("Page %lld", page.index + 1))
                                if let date = page.plannerDate {
                                    Text(verbatim: date).foregroundStyle(colors.onSurfaceMuted)
                                }
                                Spacer()
                                if page.id == model.currentPage?.id {
                                    Text(canvas: "This page").font(.caption).foregroundStyle(colors.onSurfaceMuted)
                                }
                            }
                        }
                    }
                case 1:
                    Form {
                        InkTextField(Text(canvas: "Note or file"), text: $noteTarget,
                                     prompt: Text(canvas: "Note, notebook or PDF, like Biology/Cells.md"), leftToRight: true)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        InkButton(CanvasL10n.tr("Add link"), variant: .quiet) {
                            let target = noteTarget.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !target.isEmpty else { return }
                            model.addLink(target.hasPrefix("[[") ? target : "[[\(target)]]")
                            dismiss()
                        }
                    }
                default:
                    Form {
                        InkTextField(Text(canvas: "Web address"), text: $address, leftToRight: true)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        InkButton(CanvasL10n.tr("Add link"), variant: .quiet) {
                            var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !text.isEmpty else { return }
                            if !text.contains("://") { text = "https://" + text }
                            model.addLink(text)
                            dismiss()
                        }
                    }
                }
            }
            .background(colors.surfaceRaised)
            .navigationTitle(CanvasL10n.tr("Add link"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(CanvasL10n.tr("Cancel")) { dismiss() }
                }
            }
        }
    }
}

struct LinkedFromSheet: View {
    let model: NotebookEditorModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            Group {
                if model.linkedFrom.isEmpty {
                    ContentUnavailableView {
                        Label { Text(canvas: "Nothing links here yet") } icon: { InkIconView(icon: .link, size: 28) }
                    }
                } else {
                    List(model.linkedFrom) { mention in
                        InkTapArea(inList: true) {
                            model.openRequest = CanvasOpenRequest(path: mention.sourcePath, pageID: nil)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: mention.sourceTitle).font(.body.weight(.semibold))
                                Text(verbatim: mention.context)
                                    .font(.footnote)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                    .lineLimit(2)
                            }
                        }
                    }
                }
            }
            .navigationTitle(CanvasL10n.tr("Linked from"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(CanvasL10n.tr("Done")) { dismiss() }
                }
            }
        }
        .onAppear { model.refreshBacklinks() }
    }
}

// MARK: - Notebook export (PEN-20, Flow 2 & Flow 13)

struct ExportSheet: View {
    let model: NotebookEditorModel
    @State private var options: NotebookExportOptions
    @State private var chosenLayers: Set<String> = []
    @State private var results: [URL]?
    @State private var emptyBoard = false
    @State private var makingPDF = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    init(model: NotebookEditorModel, initialAllPages: Bool = true, initialPageRange: String? = nil) {
        self.model = model
        var initial = NotebookExportOptions()
        if let range = initialPageRange, !range.isEmpty {
            initial.pageScope = .custom
            initial.pageRangeText = range
        } else {
            initial.pageScope = initialAllPages ? .all : .current
        }
        _options = State(initialValue: initial)
    }

    private var liveLayers: [InkLayer] { model.layers.filter { !$0.isDeleted } }
    /// The Lumen look (`LumenFlags.share`, off by default): format tiles and the finished file. Same options, same
    /// export.
    private var lumen: Bool { LumenFlags.shared.share }

    static var lumenFormats: [LumenExportFormat<NotebookExportFormat>] { [
        LumenExportFormat(value: .pdf, name: Text(verbatim: LumenShareStrings.tr("PDF")), systemImage: "doc.richtext", hue: .red,
                          line: Text(verbatim: LumenShareStrings.tr("Looks the same everywhere. Good for printing and sending.")), id: "pdf"),
        LumenExportFormat(value: .images, name: Text(verbatim: LumenShareStrings.tr("Images")), systemImage: "photo", hue: .blue,
                          line: Text(verbatim: LumenShareStrings.tr("One PNG picture per page.")), id: "images"),
        LumenExportFormat(value: .notebook, name: Text(verbatim: LumenShareStrings.tr("Notebook")), systemImage: "pencil.tip", hue: .orange,
                          line: Text(verbatim: LumenShareStrings.tr("Keeps every stroke editable. For people who use Inkstead.")), id: "notebook"),
    ] }
    private var hiddenLayers: [InkLayer] { liveLayers.filter { !$0.visible } }

    private var customRangeResult: Result<[Int], NotebookPageRangeParser.RangeError>? {
        guard options.format != .notebook, options.pageScope == .custom else { return nil }
        return NotebookPageRangeParser.parse(options.pageRangeText, pageCount: model.pages.count)
    }

    private var selectedPageIDs: [String] {
        switch options.format {
        case .notebook:
            return model.pages.map(\.id)
        case .pdf, .images:
            switch options.pageScope {
            case .all:
                return model.pages.map(\.id)
            case .current:
                return [model.currentPage?.id].compactMap { $0 }
            case .custom:
                guard case let .success(indices) = customRangeResult else { return [] }
                return indices.compactMap { idx in
                    model.pages.indices.contains(idx) ? model.pages[idx].id : nil
                }
            }
        }
    }

    private var canExport: Bool {
        if options.format != .notebook {
            if selectedPageIDs.isEmpty { return false }
            if liveLayers.count > 1 && chosenLayers.isEmpty { return false }
        }
        return !model.pages.isEmpty
    }

    private var estimatedBytes: Int64 {
        model.estimateExportBytes(options: options, pageIDs: selectedPageIDs)
    }

    private var estimatedSizeText: String {
        let formatted = NotebookExportSizeEstimator.formattedSize(bytes: estimatedBytes)
        return CanvasL10n.tr("Estimated size: \(formatted)")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if lumen {
                        // Lumen (board share.js `exportSheet`): the formats as tiles, the same choice.
                        LumenExportFormatPicker(label: Text(canvas: "Format"), selection: $options.format,
                                                formats: Self.lumenFormats)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    } else {
                        InkPicker(selection: $options.format) {
                            ForEach(NotebookExportFormat.allCases) { format in
                                Text(verbatim: format.title).tag(format)
                            }
                        } label: {
                            Text(canvas: "Format")
                        }
                        .accessibilityIdentifier("export.format")
                    }
                }

                if options.format != .notebook {
                    Section {
                        InkPicker(selection: $options.pageScope) {
                            ForEach(NotebookExportPageScope.allCases) { scope in
                                Text(verbatim: scope.title).tag(scope)
                            }
                        } label: {
                            Text(canvas: "Pages")
                        }
                        .accessibilityIdentifier("export.pages")

                        if options.pageScope == .custom {
                            InkTextField(
                                Text(canvas: "e.g. 1-3, 5"),
                                text: $options.pageRangeText
                            )
                            .accessibilityIdentifier("export.pageRange")
                            if case let .failure(error) = customRangeResult {
                                Text(verbatim: error.message)
                                    .font(.footnote)
                                    .foregroundStyle(colors.danger)
                                    .accessibilityIdentifier("export.pageRange.error")
                            }
                        }
                    }
                }

                Section {
                    switch options.format {
                    case .pdf:
                        InkToggle(isOn: $options.includePageTemplate) {
                            Text(canvas: "Page template")
                        }
                        .accessibilityIdentifier("export.include.template")
                        InkToggle(isOn: $options.includeLinksAndBookmarks) {
                            Text(canvas: "Links and bookmarks")
                        }
                        .accessibilityIdentifier("export.include.links")
                        InkToggle(isOn: $options.includeRecognizedText) {
                            Text(canvas: "Recognized text")
                        }
                        .accessibilityIdentifier("export.include.recognizedText")
                        InkToggle(isOn: $options.includeHiddenLayers) {
                            Text(canvas: "Hidden layers")
                        }
                        .accessibilityIdentifier("export.include.hiddenLayers")
                        InkToggle(isOn: $options.includeTape) {
                            Text(canvas: "Tape")
                        }
                        .accessibilityIdentifier("export.include.tape")

                    case .images:
                        InkToggle(isOn: $options.includePageTemplate) {
                            Text(canvas: "Page template")
                        }
                        .accessibilityIdentifier("export.include.template")
                        InkToggle(isOn: $options.includeHiddenLayers) {
                            Text(canvas: "Hidden layers")
                        }
                        .accessibilityIdentifier("export.include.hiddenLayers")
                        InkToggle(isOn: $options.includeTape) {
                            Text(canvas: "Tape")
                        }
                        .accessibilityIdentifier("export.include.tape")

                    case .notebook:
                        InkToggle(isOn: $options.includeRecordings) {
                            Text(canvas: "Recordings")
                        }
                        .accessibilityIdentifier("export.include.recordings")
                        InkToggle(isOn: $options.includeNamedVersions) {
                            Text(canvas: "Version history (named versions only)")
                        }
                        .accessibilityIdentifier("export.include.namedVersions")
                    }
                } header: {
                    Text(canvas: "Include")
                }

                if options.format != .notebook, liveLayers.count > 1 {
                    Section {
                        ForEach(liveLayers) { layer in
                            InkToggle(isOn: Binding(
                                get: { chosenLayers.contains(layer.id) },
                                set: { on in
                                    if on { chosenLayers.insert(layer.id) } else { chosenLayers.remove(layer.id) }
                                    results = nil
                                }
                            )) {
                                Text(verbatim: layer.displayName)
                            }
                        }
                    } header: {
                        Text(canvas: "Layers")
                    }
                }

                if lumen {
                    // Lumen: the action sits in the bar pinned under the form; here only what it means.
                    if options.format == .pdf && options.includeLinksAndBookmarks || options.format == .notebook {
                        Section {} footer: { exportNote }
                    }
                } else {
                    Section {
                        if let results, !results.isEmpty {
                            ShareLink(items: results) {
                                Label {
                                    Text(canvas: results.count > 1 ? "Share \(results.count) images" : "Share export")
                                } icon: {
                                    Image(systemName: "square.and.arrow.up")
                                }
                            }
                            .accessibilityIdentifier("export.share")
                        } else {
                            InkButton(options.format.buttonTitle, variant: .primary) { export() }
                                .disabled(!canExport)
                                .accessibilityIdentifier("export.action")
                        }
                    } footer: {
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                            sizeEstimate
                            exportNote
                        }
                    }
                }
            }
            // Lumen (design review 2, share must-fix 1 and 3): Export always in view, then the finished file and
            // Share in its place; the estimate only until the file exists.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if lumen { lumenActionBar }
            }
            .lumenSolidHeader(lumen)
            .navigationTitle(CanvasL10n.tr("Export"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(CanvasL10n.tr("Close")) { dismiss() }
                }
            }
        }
        .disabled(makingPDF)
        .interactiveDismissDisabled(makingPDF)
        .lumenExportPresentation(lumen)
        .inkAlert(Text(verbatim: LumenNotebookStrings.tr("There’s nothing on this board to export.")),
                  isPresented: $emptyBoard, actions: [InkAlertAction(Text("OK"), role: .cancel)])
        .onAppear {
            syncChosenLayers()
        }
        .onChange(of: options.includeHiddenLayers) { _, includeHidden in
            for layer in hiddenLayers {
                if includeHidden {
                    chosenLayers.insert(layer.id)
                } else {
                    chosenLayers.remove(layer.id)
                }
            }
            results = nil
        }
        .onChange(of: options) { _, _ in
            results = nil
        }
    }

    private func export() {
        results = model.exportNotebook(options: options, pageIDs: selectedPageIDs, layerIDs: Array(chosenLayers))
        if results == nil, model.emptyBoardExport { emptyBoard = true }
    }

    private var sizeEstimate: some View {
        Text(verbatim: estimatedSizeText)
            .font(.footnote)
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityIdentifier("export.sizeEstimate")
    }

    @ViewBuilder
    private var exportNote: some View {
        if options.format == .pdf && options.includeLinksAndBookmarks {
            Text(canvas: "The outline becomes the PDF's bookmarks.")
        } else if options.format == .notebook {
            Text(canvas: "Exports the Inkstead notebook file so it can be opened on another device.")
        }
    }

    /// Lumen: Export with the estimate under it; once the file exists, the file and Share instead, no estimate.
    @ViewBuilder
    private var lumenActionBar: some View {
        LumenExportBar {
            if makingPDF {
                Text(verbatim: LumenNotebookStrings.tr("Making PDF…"))
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                    .accessibilityIdentifier("export.makingPDF")
                    .task {
                        // The model flushes edits and finishes the PDF synchronously on the main actor.
                        // Let the status reach the display before starting that work.
                        defer { makingPDF = false }
                        try? await Task.sleep(for: .milliseconds(34))
                        guard !Task.isCancelled else { return }
                        export()
                    }
            } else if let results, !results.isEmpty {
                LumenExportResult(urls: results) {
                    ShareLink(items: results) { LumenShareButtonLabel() }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("export.share")
                }
            } else {
                InkButton(variant: .primary, action: {
                    if options.format == .pdf { makingPDF = true } else { export() }
                }) {
                    Text(verbatim: options.format.buttonTitle)
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .disabled(!canExport)
                .accessibilityIdentifier("export.action")
                sizeEstimate
            }
        }
    }

    private func syncChosenLayers() {
        var ids = Set(liveLayers.filter(\.visible).map(\.id))
        if options.includeHiddenLayers {
            for layer in hiddenLayers { ids.insert(layer.id) }
        }
        chosenLayers = ids
    }
}

// MARK: - Restyle (PEN-27, geometric)

struct RestyleSheet: View {
    let model: NotebookEditorModel
    @State private var amount = 0.5
    @State private var preview: [InkStroke] = []
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            VStack(spacing: Tokens.Spacing.s4) {
                Canvas { context, size in
                    guard !preview.isEmpty else { return }
                    let box = InkGeometry.union(preview.map(\.bbox))
                    let scale = min(size.width / max(box.width, 1), size.height / max(box.height, 1)) * 0.9
                    context.translateBy(x: size.width / 2, y: size.height / 2)
                    context.scaleBy(x: scale, y: scale)
                    context.translateBy(x: -box.midX, y: -box.midY)
                    for stroke in preview where stroke.outline.count >= 6 {
                        let color = InkColor(hex: stroke.style.color) ?? InkColor(red: 0, green: 0, blue: 0)
                        context.fill(Path(InkGeometry.path(outline: stroke.outline)),
                                     with: .color(Color(.sRGB, red: color.red, green: color.green, blue: color.blue, opacity: color.alpha)))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 200)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(Color.white)) // ink-content: the preview shows the ink on white paper
                InkSlider(Text(canvas: "Tidier"), value: $amount, in: 0...1,
                          valueText: Text(amount, format: .percent.precision(.fractionLength(0))))
                    .font(.footnote)
                    .onChange(of: amount) { _, value in preview = model.restylePreview(amount: value) }
                HStack {
                    InkButton(CanvasL10n.tr("Restore original"), variant: .secondary) {
                        model.restorOriginalSelection()
                        dismiss()
                    }
                    Spacer()
                    InkButton(CanvasL10n.tr("Apply"), variant: .primary) {
                        model.restyleSelection(amount: amount)
                        dismiss()
                    }
                }
                Spacer()
            }
            .padding(Tokens.Spacing.s4)
            .navigationTitle(CanvasL10n.tr("Restyle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(CanvasL10n.tr("Cancel")) { dismiss() }
                }
            }
        }
        .onAppear { preview = model.restylePreview(amount: amount) }
    }
}

// MARK: - Move to page (PEN-13)

struct MoveToPageSheet: View {
    let model: NotebookEditorModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(model.pages.filter { $0.id != model.currentPage?.id }) { page in
                InkTapArea(inList: true) {
                    model.moveSelection(toPage: page.id)
                    dismiss()
                } label: {
                    Text(verbatim: CanvasL10n.format("Page %lld", page.index + 1))
                }
            }
            .navigationTitle(CanvasL10n.tr("Move to page"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(CanvasL10n.tr("Cancel")) { dismiss() }
                }
            }
        }
    }
}

// MARK: - Eraser filter and erase all (PEN-11)

struct EraserFilterSheet: View {
    let model: NotebookEditorModel
    @State private var filter = InkEraseFilter.none
    @State private var confirming = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    InkToggle(isOn: $filter.ink) { Text(canvas: "Ink") }
                    InkToggle(isOn: $filter.highlights) { Text(canvas: "Highlights") }
                    InkToggle(isOn: $filter.shapes) { Text(canvas: "Shapes") }
                    InkToggle(isOn: $filter.tape) { Text(canvas: "Tape") }
                    InkPicker(selection: Binding(get: { filter.color ?? "" }, set: { filter.color = $0.isEmpty ? nil : $0 })) {
                        Text(canvas: "Any color").tag("")
                        ForEach(InkPalette.pens + InkPalette.highlighters) { entry in
                            Text(verbatim: entry.title).tag(entry.hex)
                        }
                    } label: {
                        Text(canvas: "Only this color")
                    }
                    if model.layers.filter({ !$0.isDeleted }).count > 1 {
                        InkPicker(selection: Binding(get: { filter.layer ?? "" }, set: { filter.layer = $0.isEmpty ? nil : $0 })) {
                            Text(canvas: "Any layer").tag("")
                            ForEach(model.layers.filter { !$0.isDeleted }) { layer in
                                Text(verbatim: layer.displayName).tag(layer.id)
                            }
                        } label: {
                            Text(canvas: "Only this layer")
                        }
                    }
                } header: {
                    Text(canvas: "The eraser takes")
                }
                Section {
                    let count = model.countMatching(filter)
                    // With no filter it takes everything the eraser may: Clear page (PEN-10).
                    InkButton(variant: .quietDanger, role: .destructive) {
                        confirming = true
                    } label: {
                        Text(verbatim: filter.isActive
                            ? CanvasL10n.format("Erase all of this on the page (%lld)", count)
                            : CanvasL10n.format("Clear page (%lld)", count))
                    }
                    .disabled(count == 0)
                    .accessibilityIdentifier("eraser.eraseAll")
                }
            }
            .navigationTitle(CanvasL10n.tr("Eraser"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(CanvasL10n.tr("Done")) {
                        model.eraserFilter = filter
                        dismiss()
                    }
                }
            }
            .confirmationDialog(CanvasL10n.tr(filter.isActive ? "Erase all of this on the page?" : "Clear the page?"),
                                isPresented: $confirming, titleVisibility: .visible) {
                // The system's confirmation sheet keeps its item, and the identifier EraserToolUITests taps.
                InkMenuItemButton(CanvasL10n.tr("Erase"), role: .destructive) {
                    model.eraseAll(filter)
                    dismiss()
                }
                .accessibilityIdentifier("eraser.confirmErase")
            }
        }
        .onAppear { filter = model.eraserFilter }
    }
}

// MARK: - Image crop and alt text (PAG-17)

struct CropSheet: View {
    let model: NotebookEditorModel
    let objectID: String
    /// The crop as fractions of the image: x, y, w, h.
    @State private var crop = CGRect(x: 0, y: 0, width: 1, height: 1)
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    private var object: InkObject? { model.canvas?.pageView.object(objectID) }

    private var image: UIImage? {
        guard let src = object?.string("src"), let notebook = model.notebookCanvas else { return nil }
        return ObjectImageCache.shared.image(atPath: notebook.assetPath(src))
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                if let image {
                    let fit = AspectFit.rect(for: image.size, in: geometry.size)
                    ZStack(alignment: .topLeading) {
                        Image(uiImage: image)
                            .resizable()
                            .frame(width: fit.width, height: fit.height)
                        Rectangle()
                            .strokeBorder(colors.accent, lineWidth: 2)
                            .background(Color.white.opacity(0.08)) // ink-content: a faint wash inside the crop, over the photo
                            .frame(width: crop.width * fit.width, height: crop.height * fit.height)
                            .offset(x: crop.minX * fit.width, y: crop.minY * fit.height)
                        handle(fit: fit.size, corner: 0)
                        handle(fit: fit.size, corner: 1)
                    }
                    // The picture isn't mirrored, so its crop box isn't either (Arabic).
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(width: fit.width, height: fit.height)
                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(Tokens.Spacing.s4)
            .navigationTitle(CanvasL10n.tr("Crop"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(CanvasL10n.tr("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(CanvasL10n.tr("Done")) {
                        model.cropImage(objectID, to: crop)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .bottomBar) {
                    InkBarButton(CanvasL10n.tr("Reset")) { crop = CGRect(x: 0, y: 0, width: 1, height: 1) }
                }
            }
        }
        .onAppear {
            if let values = object?.fields["crop"] as? [NSNumber], values.count == 4, values.allSatisfy({ $0.doubleValue <= 1 }) {
                crop = CGRect(x: values[0].doubleValue, y: values[1].doubleValue, width: values[2].doubleValue, height: values[3].doubleValue)
            }
        }
    }

    /// Top left (0) and bottom right (1) handles.
    private func handle(fit: CGSize, corner: Int) -> some View {
        let point = corner == 0 ? CGPoint(x: crop.minX, y: crop.minY) : CGPoint(x: crop.maxX, y: crop.maxY)
        return Circle()
            .fill(colors.accent)
            .frame(width: 24, height: 24)
            .offset(x: point.x * fit.width - 12, y: point.y * fit.height - 12)
            .gesture(DragGesture().onChanged { value in
                let x = min(max(0, value.location.x / max(fit.width, 1)), 1)
                let y = min(max(0, value.location.y / max(fit.height, 1)), 1)
                if corner == 0 {
                    let maxX = crop.maxX, maxY = crop.maxY
                    let nx = min(x, maxX - 0.05), ny = min(y, maxY - 0.05)
                    crop = CGRect(x: nx, y: ny, width: maxX - nx, height: maxY - ny)
                } else {
                    crop.size = CGSize(width: max(0.05, x - crop.minX), height: max(0.05, y - crop.minY))
                }
            })
            .accessibilityLabel(corner == 0 ? CanvasL10n.tr("Top corner") : CanvasL10n.tr("Bottom corner"))
    }
}

/// Aspect fit of a size into a box.
enum AspectFit {
    static func rect(for size: CGSize, in box: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return CGRect(origin: .zero, size: box) }
        let scale = min(box.width / size.width, box.height / size.height)
        return CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
    }
}

struct AltTextSheet: View {
    let model: NotebookEditorModel
    let objectID: String
    @State private var text = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    InkTextField(Text(canvas: "Alt text"), text: $text, prompt: Text(canvas: "Describe the image"), kind: .multiline)
                } footer: {
                    Text(canvas: "Read aloud by VoiceOver and kept in exports.")
                }
            }
            .navigationTitle(CanvasL10n.tr("Alt text"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(CanvasL10n.tr("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(CanvasL10n.tr("Done")) {
                        model.updateObject(objectID, ["alt": text])
                        dismiss()
                    }
                }
            }
        }
        .onAppear { text = model.canvas?.pageView.object(objectID)?.string("alt") ?? "" }
    }
}
