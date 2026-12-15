// SPDX-License-Identifier: GPL-3.0-or-later

import Observation
import SwiftUI
import UIKit

/// One scan from the camera to the save: its pages and what the review and
/// save screens show (flow 10, Main).
@MainActor
@Observable
final class ScanSession {
    enum Screen: Equatable {
        /// Asking for the camera or about to show it.
        case starting
        /// Start a scan (scan_start, Ali S1): once, before iOS asks for the camera.
        case start
        case camera
        case processing
        case resume
        case recoveryError(String)
        case review
        /// Result A4.
        case denied
        /// No document scanner here (the simulator).
        case unavailable
    }

    let origin: ScanOrigin
    let library: LibraryBackend
    @ObservationIgnored private let defaults: UserDefaults

    var screen = Screen.starting
    var captureMode: ScanCaptureMode
    let lumen: Bool
    @ObservationIgnored private let draft: ScanDraft?
    var draftWarning: String?
    private(set) var pages: [ScanPage] = []
    var selected = 0
    /// The corners being moved, while Crop is on.
    var cropDraft: ScanQuad?
    /// The page being taken again.
    var retaking: Int?
    var confirmsDiscard = false
    var showsSave = false
    var toast: String?
    /// The pages as they were before the change the toast names; its Undo puts them back (flow 10: every change to
    /// the pages says so and can be undone). Nil for a toast without Undo.
    private(set) var undoPages: (pages: [ScanPage], selected: Int)?

    // Save sheet (Save A1).
    var destination: ScanDestination
    var name = ScanRules.defaultName()
    var folder: String
    var notePath: String?
    var recognize = true
    var recognitionLanguages: [String]
    var isSaving = false
    var saveError: String?
    /// "4 pages, 2.4 MB", once worked out.
    private(set) var sizeLine: String?

    /// Finished pictures by page, for the strip and the stage.
    private(set) var previews: [UUID: UIImage] = [:]
    @ObservationIgnored private var previewTasks: [UUID: Task<Void, Never>] = [:]

    init(origin: ScanOrigin, library: LibraryBackend, defaults: UserDefaults = .standard, lumen: Bool? = nil, draftRoot: URL? = nil) {
        let enabled = lumen ?? LumenFlags.shared.scan
        self.lumen = enabled
        draft = enabled && !TestSwitches.has("-scan.samples") ? ScanDraft(library: library, origin: origin, root: draftRoot) : nil
        self.origin = origin
        self.library = library
        self.defaults = defaults
        folder = origin.folder
        captureMode = ScanCaptureMode.stored(in: defaults)
        recognitionLanguages = DocumentPreferences.recognitionLanguages(in: defaults)
        if case .notebook = origin { destination = .notebook } else { destination = .pdf }
    }

    func setCaptureMode(_ mode: ScanCaptureMode) {
        captureMode = mode
        ScanCaptureMode.setStored(mode, in: defaults)
    }

    /// Raw manual camera photos need Vision edge detection; VisionKit returns pre-cropped pages.
    var usesManualCamera: Bool { captureMode == .manual && ScanCamera.canCaptureManually }

    var recognitionLanguagesSummary: String {
        DocumentPreferences.recognitionLanguagesSummary(recognitionLanguages)
    }

    func toggleRecognitionLanguage(_ code: String) {
        recognitionLanguages = DocumentPreferences.toggledRecognitionLanguage(code, in: recognitionLanguages)
        DocumentPreferences.setRecognitionLanguages(recognitionLanguages, in: defaults)
    }

    var canPickAnotherFolder: Bool { plan.canPickAnotherFolder }

    var current: ScanPage? { pages.indices.contains(selected) ? pages[selected] : nil }

    var isCropping: Bool { cropDraft != nil }

    /// Notebook pages from a notebook go into it.
    var targetNotebook: (id: String, title: String, after: Int)? {
        if case .notebook(let id, let title, _, let after) = origin { return (id, title, after) }
        return nil
    }

    var plan: ScanSavePlan {
        ScanSavePlan(destination: destination, name: name, folder: folder,
                     notebook: destination == .notebook ? targetNotebook : nil, notePath: notePath, pages: pages.count)
    }

    // MARK: Starting

    /// The camera when it may run, the sample pages in the simulator, or the
    /// screen that says why not.
    func begin() async {
        guard screen == .starting else { return }
        if let draft {
            guard draft.claim() else {
                screen = .recoveryError(LumenScanStrings.tr("Another window is scanning in this library."))
                return
            }
            do {
                pages = try await draft.restore()
                if !pages.isEmpty { screen = .resume; return }
            } catch {
                screen = .recoveryError(LumenScanStrings.tr("The unfinished scan could not be opened. Try again after unlocking this device."))
                return
            }
        }
        #if DEBUG
        if ScanSamples.requested {
            if ScanCamera.access == .denied { screen = .denied; return }
            screen = .processing
            await add(ScanSamples.photos(), findEdges: true)
            screen = .review
            return
        }
        #endif
        // No scanner here (no camera, the simulator, the iPad app on a Mac): say so, without asking for the camera
        // first and without calling it "Camera access is off" (flow 10, B1).
        guard ScanCamera.isAvailable else {
            screen = .unavailable
            return
        }
        switch ScanCamera.access {
        case .denied:
            screen = .denied
        case .notAsked:
            // What the camera is for comes first; Continue asks (S1).
            screen = .start
        case .allowed:
            screen = .camera
        }
    }

    /// Continue on Start a scan: iOS asks for the camera, then the scanner opens, or Camera access is off.
    func continueToCamera() async {
        screen = await ScanCamera.requestAccess() ? .camera : .denied
    }

    /// Pages from the camera, or one page taken again.
    func add(_ photos: [UIImage], findEdges: Bool) async {
        await addCaptures(count: photos.count, findEdges: findEdges) { photos[$0] }
    }

    /// Ask VisionKit for the next image only after releasing the previous full-size raster.
    func addCaptures(count: Int, findEdges: Bool, imageAt: (Int) -> UIImage) async {
        let compact = lumen
        let insertion = retaking.flatMap { pages.indices.contains($0) ? $0 : nil }
        let start = insertion ?? pages.count
        for index in 0..<count {
            let image = autoreleasepool { imageAt(index) }
            let page = await Task.detached(priority: .userInitiated) {
                autoreleasepool {
                    let photo = ScanImaging.upright(image)
                    return ScanPage(photo: photo, found: findEdges ? ScanImaging.findEdges(photo) : .whole, compact: compact)
                }
            }.value
            if let insertion, index == 0 {
                remember()
                var replaced = page
                replaced.filter = pages[insertion].filter
                pages[insertion] = replaced
                say(ScanL10n.format("Page %lld retaken", insertion + 1), undo: true)
            } else {
                pages.insert(page, at: start + index)
            }
            // Commit this page before asking the camera for the next one.
            await flushDraft()
            renderPreview(pages[start + index])
        }
        if count > 0 { selected = start }
        retaking = nil
        prunePreviews()
        sizeLine = nil
    }

    func continueDraft() {
        pages.forEach(renderPreview)
        screen = .review
    }

    func flushDraft() async {
        guard let draft else { return }
        reportWrite(await draft.write(pages).value)
    }

    private func persistEdits() {
        guard let task = draft?.write(pages) else { return }
        Task { [weak self] in
            let success = await task.value
            self?.reportWrite(success)
        }
    }

    private func reportWrite(_ success: Bool) {
        draftWarning = success ? nil : LumenScanStrings.tr("The scan could not be backed up on this device. Save it before closing the app.")
    }

    func discardDraft() async -> Bool {
        guard let draft else { return true }
        let removed = await draft.write([]).value
        if !removed { draftWarning = LumenScanStrings.tr("The unfinished scan could not be removed.") }
        return removed
    }

    // MARK: Review

    func select(_ index: Int) {
        guard pages.indices.contains(index) else { return }
        cropDraft = nil
        selected = index
    }

    func move(from: Int, to: Int) {
        guard pages.indices.contains(from), pages.indices.contains(to), from != to else { return }
        let id = pages[from].id
        remember()
        pages = ScanRules.move(pages, from: from, to: to)
        persistEdits()
        selected = pages.firstIndex { $0.id == id } ?? to
        say(ScanL10n.format("Page moved to %lld", selected + 1), undo: true)
    }

    func rotate() {
        remember()
        update { $0.turns = ScanRules.rotatedLeft($0.turns) }
        say(ScanL10n.format("Page %lld rotated", selected + 1), undo: true)
    }

    func rotateRight() {
        remember()
        update { $0.turns = ($0.turns + 1) % 4 }
        say(ScanL10n.format("Page %lld rotated", selected + 1), undo: true)
    }

    func setFilter(_ filter: ScanFilter) {
        update { $0.filter = filter }
    }

    /// The current page's filter on every page.
    func filterAll() {
        guard let filter = current?.filter else { return }
        remember()
        for index in pages.indices where pages[index].filter != filter {
            pages[index].filter = filter
            renderPreview(pages[index])
        }
        sizeLine = nil
        persistEdits()
        say(ScanL10n.format("%@ on all %lld pages", filter.title, pages.count), undo: true)
    }

    func delete() {
        guard pages.indices.contains(selected) else { return }
        remember()
        let number = selected + 1
        pages.remove(at: selected)
        persistEdits()
        prunePreviews()
        selected = min(selected, max(0, pages.count - 1))
        cropDraft = nil
        sizeLine = nil
        // The last page: the review stays, empty, with Undo (B2); the camera does not open on its own.
        say(pages.isEmpty ? ScanL10n.tr("Last page deleted") : ScanL10n.format("Page %lld deleted", number), undo: true)
    }

    /// Keeps the pages as they are, for the next toast's Undo.
    private func remember() {
        undoPages = (pages, selected)
    }

    /// Shows `message` in the toast, with Undo when `undo`, and reads it out (VoiceOver).
    private func say(_ message: String, undo: Bool) {
        if !undo { undoPages = nil }
        toast = message
        Announcer.say(message)
    }

    /// Undo in the toast: the pages before the last change.
    func undo() {
        guard let before = undoPages else { return }
        undoPages = nil
        pages = before.pages
        persistEdits()
        selected = min(before.selected, max(0, pages.count - 1))
        cropDraft = nil
        sizeLine = nil
        toast = nil
        // Rotation, filter and crop come back too: every page is drawn again.
        prunePreviews()
        pages.forEach(renderPreview)
    }

    func retake() {
        guard ScanCamera.isAvailable, pages.indices.contains(selected) else { return }
        retaking = selected
        screen = .camera
    }

    func addPages() {
        guard ScanCamera.isAvailable else { return }
        retaking = nil
        screen = .camera
    }

    // MARK: Crop

    func startCrop() {
        guard let page = current else { return }
        cropDraft = page.quad
    }

    func moveCorner(_ corner: Int, to point: CGPoint) {
        cropDraft = cropDraft?.moving(corner, to: point)
    }

    /// Find edges: the corners found on their own, or found again.
    func findEdges(commit: Bool = false) {
        guard let page = current else { return }
        if let found = page.found, !commit || !found.isWhole {
            cropDraft = found
            if commit { finishCrop() }
            return
        }
        let draft = cropDraft
        Task {
            let found = await Task.detached(priority: .userInitiated) {
                page.source.image(maxSide: 1600).flatMap(ScanImaging.findEdges)
            }.value
            guard page.id == current?.id, cropDraft == draft else { return }
            if let found {
                cropDraft = found
                if commit { finishCrop() }
            } else {
                if commit { cancelCrop() }
                say(ScanL10n.tr("No page edges found. Drag the corners instead."), undo: false)
            }
        }
    }

    func wholePhoto() {
        cropDraft = .whole
    }

    func cancelCrop() {
        cropDraft = nil
    }

    func finishCrop() {
        guard let draft = cropDraft, draft.isConvex else { return }
        remember()
        update { page in
            page.quad = draft
            page.crop = draft == page.found ? .found : (draft.isWhole ? .whole : .hand)
        }
        cropDraft = nil
        say(ScanL10n.format("Crop saved for page %lld", selected + 1), undo: true)
    }

    private func update(_ change: (inout ScanPage) -> Void) {
        guard pages.indices.contains(selected) else { return }
        change(&pages[selected])
        persistEdits()
        renderPreview(pages[selected])
        sizeLine = nil
    }

    private func prunePreviews() {
        let ids = Set(pages.map(\.id))
        for id in previewTasks.keys where !ids.contains(id) {
            previewTasks.removeValue(forKey: id)?.cancel()
        }
        previews = previews.filter { ids.contains($0.key) }
    }

    private func renderPreview(_ page: ScanPage) {
        previewTasks[page.id]?.cancel()
        let side: CGFloat = lumen ? 276 : 1600
        previewTasks[page.id] = Task { [weak self] in
            let image = await ScanPreviewRenderer.shared.render(page, maxSide: side)
            guard !Task.isCancelled, let self, self.pages.contains(where: { $0.id == page.id }) else { return }
            self.previews[page.id] = image
            self.previewTasks[page.id] = nil
        }
    }

    // MARK: Save

    func openSave() {
        saveError = nil
        showsSave = true
        guard sizeLine == nil else { return }
        let pages = pages
        Task {
            let bytes = await Task.detached(priority: .userInitiated) { ScanSaver.estimatedBytes(pages) }.value
            guard self.pages == pages else { return }
            sizeLine = ScanRules.sizeLine(pages: pages.count, bytes: bytes)
        }
    }

    /// Saves and returns what was made, or nil after an error.
    func save() async -> ScanSaved? {
        if let problem = plan.problem {
            saveError = problem
            return nil
        }
        isSaving = true
        defer { isSaving = false }
        let pages = pages, plan = plan
        let box = UncheckedSendable(library)
        do {
            let (saved, pictures) = try await Task.detached(priority: .userInitiated) {
                try ScanSaver.saveWithPictures(pages, plan: plan, library: box.value)
            }.value
            DocumentPreferences.setRecognitionLanguages(recognitionLanguages, in: defaults)
            // Notebook pages: their scans are read now, as a saved PDF is.
            if recognize, let path = ScanSession.notebookPath(saved, origin: origin) {
                ScanPictureOCR.shared.start(notebookPath: path, srcs: pictures, languages: recognitionLanguages, library: library)
            }
            _ = await discardDraft()
            return saved
        } catch {
            saveError = error.userMessage
            return nil
        }
    }

    /// Recovers from a failed save by switching to `folder` and saving again immediately.
    func retrySave(in newFolder: String) async -> ScanSaved? {
        folder = newFolder
        saveError = nil
        return await save()
    }

    /// The notebook a save put pages in, by its library path.
    nonisolated static func notebookPath(_ saved: ScanSaved, origin: ScanOrigin) -> String? {
        switch saved {
        case .notebook(let entry, _): return entry.path
        case .pages(let id, _):
            if case .notebook(let originID, _, let path, _) = origin, originID == id { return path }
            return nil
        case .pdf, .attachment: return nil
        }
    }

    /// The library's folders, for the Folder menu: the root and every folder in it.
    func folders() -> [String] {
        var found = [""]
        var queue = [""]
        while let folder = queue.popLast() {
            for entry in (try? library.listFolder(folder, sort: SortSpec())) ?? [] where entry.kind == .folder && !entry.encrypted {
                found.append(entry.path)
                queue.append(entry.path)
            }
        }
        return [""] + found.dropFirst().sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}
