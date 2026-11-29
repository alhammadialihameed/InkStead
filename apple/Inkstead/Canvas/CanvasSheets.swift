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

// MARK: - PDF export (PEN-20)

struct ExportSheet: View {
    let model: NotebookEditorModel

    /// Flow 13: the pages a PDF or the images take.
    enum PageChoice: Hashable { case all, current, chosen }
    /// Flow 13: a PDF, or one PNG per page (the library's PNG export, kept to the chosen pages).
    enum Format: Hashable { case pdf, images }

    /// What the result was made with: changing any of it asks for a new file.
    private struct Options: Equatable {
        var format: Format
        var pages: [String]
        var layers: Set<String>
        var tape: Bool
    }

    @State private var format = Format.pdf
    @State private var pageChoice = PageChoice.all
    @State private var chosenPages: Set<String> = []
    @State private var chosenLayers: Set<String> = []
    @State private var hiddenLayers = false
    @State private var tape = true
    @State private var result: [URL] = []
    @State private var making = false
    @State private var failure: String?
    /// Flow 13, Errors: what failed in the last Make, with View list.
    @State private var failed: FailedBatch?
    @Environment(\.dismiss) private var dismiss

    /// `pageChoice`: the pages chosen to begin with (Export this page… starts on This page).
    init(model: NotebookEditorModel, pageChoice: PageChoice = .all) {
        self.model = model
        _pageChoice = State(initialValue: pageChoice)
    }

    private var liveLayers: [InkLayer] { model.layers.filter { !$0.isDeleted } }
    private var hiddenLayerIDs: [String] { liveLayers.filter { !$0.visible }.map(\.id) }
    /// The layers the list offers: the hidden ones only with Include: Hidden layers on.
    private var listedLayers: [InkLayer] { hiddenLayers ? liveLayers : liveLayers.filter(\.visible) }
    /// Images come from the library's PNG export of the saved notebook.
    private var canMakeImages: Bool { model.library is ExchangeBackend && !model.notebookPath.isEmpty }

    private var pageIDs: [String] {
        switch pageChoice {
        case .all: model.pages.map(\.id)
        case .current: [model.currentPage?.id].compactMap { $0 }
        case .chosen: model.pages.map(\.id).filter { chosenPages.contains($0) }
        }
    }

    private var options: Options {
        Options(format: format, pages: pageIDs, layers: chosenLayers, tape: tape)
    }

    private var canMake: Bool {
        guard !pageIDs.isEmpty, !making else { return false }
        return format == .images || !(liveLayers.count > 1 && chosenLayers.isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                if canMakeImages {
                    InkPicker(selection: $format, kind: .segmented) {
                        Text(exportKept: "PDF").tag(Format.pdf)
                        Text(exportKept: "Images (one PNG per page)").tag(Format.images)
                    } label: {
                        Text(exportKept: "Format")
                    }
                    .accessibilityIdentifier("export.format")
                }
                InkPicker(selection: $pageChoice) {
                    Text(canvas: "All pages").tag(PageChoice.all)
                    Text(canvas: "This page").tag(PageChoice.current)
                    Text(exportKept: "Choose pages…").tag(PageChoice.chosen)
                } label: {
                    Text(canvas: "Pages")
                }
                .accessibilityIdentifier("export.pages")
                if pageChoice == .chosen {
                    pagesSection
                }
                if format == .pdf {
                    if listedLayers.count > 1 {
                        Section {
                            ForEach(listedLayers) { layer in
                                InkToggle(isOn: Binding(
                                    get: { chosenLayers.contains(layer.id) },
                                    set: { on in if on { chosenLayers.insert(layer.id) } else { chosenLayers.remove(layer.id) } }
                                )) {
                                    Text(verbatim: layer.displayName)
                                }
                            }
                        } header: {
                            Text(canvas: "Layers")
                        }
                    }
                    Section {
                        InkToggle(isOn: $tape) { Text(canvas: "Include tape") }
                        if !hiddenLayerIDs.isEmpty {
                            InkToggle(isOn: Binding(get: { hiddenLayers }, set: { setHiddenLayers($0) })) {
                                Text(exportKept: "Hidden layers")
                            }
                            .accessibilityIdentifier("export.hiddenLayers")
                        }
                    } header: {
                        Text(exportKept: "Include")
                    }
                }
                if let failed, !failed.items.isEmpty {
                    failedSection(failed)
                }
                Section {
                    if !result.isEmpty {
                        shareButton
                    } else {
                        InkButton(variant: .quiet) {
                            make()
                        } label: {
                            makeLabel
                        }
                        .disabled(!canMake)
                        .accessibilityIdentifier("export.make")
                    }
                } footer: {
                    if format == .pdf {
                        Text(canvas: "The outline becomes the PDF's bookmarks.")
                    } else {
                        Text(exportKept: "Each image shows the page's visible layers, with tape.")
                    }
                }
            }
            .navigationTitle(format == .pdf ? CanvasL10n.tr("Export as PDF") : XKL.tr("Export as images"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(CanvasL10n.tr("Close")) { dismiss() }
                }
            }
        }
        .onAppear {
            chosenLayers = Set(liveLayers.filter(\.visible).map(\.id))
            chosenPages = Set([model.currentPage?.id].compactMap { $0 })
        }
        .onChange(of: options) { _, _ in
            result = []
            failed = nil
        }
        .inkAlert(
            Text("Something went wrong"),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
            message: Text(verbatim: failure ?? ""),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
    }

    /// Flow 13, Errors: "1 item failed" with View list (its reason, Copy details, Try these again).
    private func failedSection(_ batch: FailedBatch) -> some View {
        Section {
            HStack(spacing: Tokens.Spacing.s3) {
                Text(verbatim: batch.summary)
                    .accessibilityIdentifier("export.failed")
                Spacer(minLength: Tokens.Spacing.s2)
                InkButton(variant: .quiet) {
                    FailedExports.present(batch)
                } label: {
                    Text(exportKept: "View list")
                }
                .accessibilityIdentifier("export.failed.viewList")
            }
        }
    }

    /// Choose pages…: every page with a check box, the current one ticked to begin with.
    private var pagesSection: some View {
        Section {
            ForEach(model.pages) { page in
                InkToggle(isOn: Binding(
                    get: { chosenPages.contains(page.id) },
                    set: { on in if on { chosenPages.insert(page.id) } else { chosenPages.remove(page.id) } }
                ), kind: .checkbox) {
                    Text(verbatim: CanvasL10n.format("Page %lld", page.index + 1))
                }
                .accessibilityIdentifier("export.page")
            }
        } header: {
            Text(verbatim: XKL.tr("\(pageIDs.count) of \(model.pages.count) pages"))
                .accessibilityIdentifier("export.pageCount")
        }
    }

    @ViewBuilder
    private var makeLabel: some View {
        switch (format, making) {
        case (.pdf, _): Text(canvas: "Make PDF")
        case (.images, false): Text(exportKept: "Make images")
        case (.images, true): Text(exportKept: "Making images…")
        }
    }

    @ViewBuilder
    private var shareButton: some View {
        if format == .pdf, let pdf = result.first {
            ShareLink(item: pdf) {
                Label { Text(canvas: "Share PDF") } icon: { Image(systemName: "square.and.arrow.up") }
            }
            .accessibilityIdentifier("export.share")
        } else {
            ShareLink(items: result) {
                Label { Text(exportKept: "Share images") } icon: { Image(systemName: "square.and.arrow.up") }
            }
            .accessibilityIdentifier("export.share")
        }
    }

    /// Include: Hidden layers adds the hidden layers to the Layers choice, or takes them out again.
    private func setHiddenLayers(_ on: Bool) {
        hiddenLayers = on
        if on {
            chosenLayers.formUnion(hiddenLayerIDs)
        } else {
            chosenLayers.subtract(hiddenLayerIDs)
        }
    }

    private func make() {
        failed = nil
        switch format {
        case .pdf:
            result = model.exportPDF(pageIDs: pageIDs, layerIDs: Array(chosenLayers), tape: tape).map { [$0] } ?? []
        case .images:
            makeImages()
        }
    }

    /// The library's PNG export renders every page of the saved notebook in page order (one file per page); the
    /// files of the chosen pages are kept. A failure goes to the failed list, whose Try these again makes them again.
    private func makeImages() {
        guard model.library is ExchangeBackend else { return }
        let pages = pageIDs
        model.flushSaves()
        making = true
        Task {
            let outcome = await images(of: pages)
            making = false
            switch outcome {
            case .success(let urls):
                result = urls
            case .failure(let error):
                failed = FailedBatch(items: [FailedBatch.Item(name: model.title, reason: error.userMessage) {
                    model.flushSaves()
                    switch await images(of: pages) {
                    case .success(let urls):
                        result = urls
                        return nil
                    case .failure(let again):
                        return again.userMessage
                    }
                }])
            }
        }
    }

    private func images(of pages: [String]) async -> Result<[URL], Error> {
        guard let exchange = model.library as? ExchangeBackend else { return .failure(CocoaError(.featureUnsupported)) }
        let path = model.notebookPath
        let wanted = Set(pages)
        let indexes = Set(model.pages.filter { wanted.contains($0.id) }.map(\.index))
        let backend = UncheckedSendable(exchange)
        return await Task.detached(priority: .userInitiated) {
            do {
                let dir = FileManager.default.temporaryDirectory
                    .appendingPathComponent("export-\(UUID().uuidString)", isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let files = try backend.value.export(path, as: .png, to: dir.path(percentEncoded: false), dpi: 300, withHistory: false)
                return .success(files.enumerated().filter { indexes.contains($0.offset) }.map { URL(fileURLWithPath: $0.element) })
            } catch {
                return .failure(error)
            }
        }.value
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
