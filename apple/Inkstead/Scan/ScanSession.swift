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
        case review
        /// Result A4.
        case denied
        /// No document scanner here (the simulator).
        case unavailable
    }

    let origin: ScanOrigin
    let library: LibraryBackend

    var screen = Screen.starting
    private(set) var pages: [ScanPage] = [] {
        didSet { keepDraft() }
    }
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
    var languages = ScanLanguages.stored
    var isSaving = false
    var saveError: String?
    /// "4 pages, 2.4 MB", once worked out.
    private(set) var sizeLine: String?

    /// Finished pictures by page, for the strip and the stage.
    private(set) var previews: [UUID: UIImage] = [:]
    @ObservationIgnored private var previewTasks: [UUID: Task<Void, Never>] = [:]

    // MARK: Draft

    /// The pages wait in a draft until the save is proven, also if the app ends. A library with encryption set up gets
    /// none: its pages stay in memory only, as before, and the person is told.
    private let drafts: CaptureDrafts
    let keepsDraft: Bool
    private let libraryID: String
    @ObservationIgnored private(set) var draftID: UUID?
    @ObservationIgnored private var keptFiles: [UUID: String] = [:]
    @ObservationIgnored private var toldMemoryOnly = false
    @ObservationIgnored private(set) var draftProblem: String?
    /// A waiting scan of this library, offered once at the start.
    var resumable: CaptureDraftRecord?
    /// Waiting scans of other libraries: they're never added here, only mentioned.
    var otherLibraryScans = 0

    init(origin: ScanOrigin, library: LibraryBackend, drafts: CaptureDrafts? = nil) {
        self.origin = origin
        self.library = library
        self.drafts = drafts ?? .shared
        keepsDraft = CaptureDrafts.mayKeep(library: library)
        libraryID = library.encryptionLibraryID
        folder = origin.folder
        if case .notebook = origin { destination = .notebook } else { destination = .pdf }
    }

    /// Whether a waiting scan needs an answer before the camera.
    var asksAboutWaiting: Bool { resumable != nil || otherLibraryScans > 0 }

    /// Keeps the pages as they are now. Pictures are written once each and stay until the whole draft goes, so Undo
    /// still has them.
    private func keepDraft() {
        guard keepsDraft else {
            if !pages.isEmpty, !toldMemoryOnly {
                toldMemoryOnly = true
                tell(ScanL10n.tr("These pages are only kept until the app closes. Save them first."))
            }
            return
        }
        do {
            if draftID == nil {
                guard !pages.isEmpty else { return }
                draftID = try drafts.startScan(libraryID: libraryID, target: .scan(folder: origin.folder, notebookID: targetNotebook?.id))
            }
            guard let draftID else { return }
            var kept: [ScanPageDraft] = []
            for page in pages {
                let file: String
                if let known = keptFiles[page.id] {
                    file = known
                } else {
                    guard let jpeg = page.photo.jpegData(compressionQuality: 0.9) else { throw ScanSaver.Failure.unreadable }
                    file = try drafts.keepScanPicture(jpeg, page: page.id, in: draftID)
                    keptFiles[page.id] = file
                }
                kept.append(page.draft(file: file))
            }
            try drafts.setScanPages(kept, in: draftID)
            draftProblem = nil
        } catch {
            if draftProblem == nil {
                let message = ScanL10n.tr("These pages couldn't be kept on this device. Save them before closing the app.")
                draftProblem = message
                tell(message)
            }
        }
    }

    /// A message in the toast that leaves Undo as it is.
    private func tell(_ message: String) {
        toast = message
        Announcer.say(message)
    }

    /// Looks for waiting scans before the camera. Only this library's can be resumed here.
    private func findWaiting() {
        let scans = drafts.all().filter(\.isScan)
        resumable = scans.first { $0.libraryID == libraryID }
        otherLibraryScans = scans.filter { $0.libraryID != libraryID }.count
    }

    /// Resume: the waiting scan's pages, with their changes, and its draft. A page whose picture can't be read stays in
    /// the draft and is named.
    func resumeWaiting() async {
        guard let record = resumable, record.libraryID == libraryID else { return }
        resumable = nil
        otherLibraryScans = 0
        var restored: [ScanPage] = []
        var unreadable = 0
        for page in record.pages {
            if let data = try? drafts.data(page.file, in: record.id), let photo = UIImage(data: data) {
                restored.append(ScanPage(restoring: page, photo: photo))
                keptFiles[page.id] = page.file
            } else {
                unreadable += 1
            }
        }
        draftID = record.id
        if unreadable > 0 {
            // The draft keeps its unreadable pages: nothing is removed without the person.
            keptFiles = [:]
            draftID = nil
            pages = restored
            tell(ScanL10n.format("%lld pages of the waiting scan can't be read. They stay under Waiting photos.", unreadable))
        } else {
            pages = restored
        }
        selected = 0
        restored.forEach(renderPreview)
        screen = .review
    }

    /// Not now: the waiting scans stay, and this scan starts on its own.
    func scanWithoutWaiting() async {
        resumable = nil
        otherLibraryScans = 0
        await startCamera()
    }

    /// Pages that Discard would throw away: the ones there, or, when the last was deleted, the ones Undo can bring back.
    var discardCount: Int { pages.isEmpty ? (undoPages?.pages.count ?? 0) : pages.count }

    /// Closing asks first while anything could be lost: pages, or deleted pages Undo still holds.
    var closingAsks: Bool { discardCount > 0 }

    /// The person discarded the scan: its draft goes too.
    func discardDraft() {
        guard let draftID else { return }
        try? drafts.remove(draftID)
        self.draftID = nil
        keptFiles = [:]
    }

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
        findWaiting()
        if asksAboutWaiting { return }
        await startCamera()
    }

    private func startCamera() async {
        if ScanSamples.requested {
            if ScanCamera.access == .denied { screen = .denied; return }
            await add(ScanSamples.photos(), findEdges: true)
            screen = .review
            return
        }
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
        let found: [ScanPage] = await Task.detached(priority: .userInitiated) {
            photos.map { photo in
                // VisionKit's pages come straightened: their edges are the scanner's.
                ScanPage(photo: photo, found: findEdges ? ScanImaging.findEdges(photo) : .whole)
            }
        }.value
        if let retaking, pages.indices.contains(retaking), let page = found.first {
            remember()
            var replaced = page
            replaced.filter = pages[retaking].filter
            pages[retaking] = replaced
            selected = retaking
            say(ScanL10n.format("Page %lld retaken", retaking + 1), undo: true)
            self.retaking = nil
            // The scanner may hand back more than one page: the others follow the retaken one, not lost.
            if found.count > 1 {
                pages.insert(contentsOf: found.dropFirst(), at: retaking + 1)
            }
        } else {
            pages += found
            if found.count > 0 { selected = pages.count - found.count }
        }
        found.forEach(renderPreview)
        sizeLine = nil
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
        selected = pages.firstIndex { $0.id == id } ?? to
        say(ScanL10n.format("Page moved to %lld", selected + 1), undo: true)
    }

    func rotate() {
        remember()
        update { $0.turns = ScanRules.rotatedLeft($0.turns) }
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
        say(ScanL10n.format("%@ on all %lld pages", filter.title, pages.count), undo: true)
    }

    func delete() {
        guard pages.indices.contains(selected) else { return }
        remember()
        let number = selected + 1
        pages.remove(at: selected)
        // The preview stays until the toast's Undo is gone, so Undo shows the page at once.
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
        selected = min(before.selected, max(0, pages.count - 1))
        cropDraft = nil
        sizeLine = nil
        toast = nil
        // Rotation, filter and crop come back too: every page is drawn again.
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
    func findEdges() {
        guard let page = current else { return }
        if let found = page.found {
            cropDraft = found
            return
        }
        let photo = page.photo
        Task {
            let found = await Task.detached(priority: .userInitiated) { ScanImaging.findEdges(photo) }.value
            if let found {
                cropDraft = found
            } else {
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
        renderPreview(pages[selected])
        sizeLine = nil
    }

    private func renderPreview(_ page: ScanPage) {
        previewTasks[page.id]?.cancel()
        previewTasks[page.id] = Task { [weak self] in
            let image = await Task.detached(priority: .userInitiated) { ScanImaging.render(page, maxSide: 1600) }.value
            guard !Task.isCancelled, let self, self.pages.contains(where: { $0.id == page.id }) else { return }
            self.previews[page.id] = image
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
        if let draftID { drafts.beginSaving(draftID) }
        let pages = pages, plan = plan
        let box = UncheckedSendable(library)
        do {
            let (saved, pictures) = try await Task.detached(priority: .userInitiated) {
                try ScanSaver.saveWithPictures(pages, plan: plan, library: box.value)
            }.value
            if let draftID {
                drafts.finish(draftID)
                self.draftID = nil
            }
            ScanLanguages.stored = languages
            // Notebook pages: their scans are read now, as a saved PDF is.
            if recognize, let path = ScanSession.notebookPath(saved, origin: origin) {
                ScanPictureOCR.shared.start(notebookPath: path, srcs: pictures, languages: languages.tags, library: library)
            }
            return saved
        } catch {
            if let draftID { drafts.endSaving(draftID) }
            saveError = error.userMessage
            return nil
        }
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
