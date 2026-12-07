// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import UIKit

// The library-wide queue that reads handwriting for search (flow 5, AUD-12):
// it walks the library's notebooks, the open ones first and then the most
// recently edited, and has the core recognize each page whose text is
// missing or out of date, one page at a time, off the main thread and at low
// priority. Search then finds handwriting in notebooks that were never
// opened, and its "N pages are still being recognized" note counts down as
// pages finish. The find bar of an open notebook still reads that notebook
// at once (NotebookFind.swift); both use the same core call, which skips a
// page whose stored text is current.
//
// It yields to the person: it waits while they write (5 seconds after the
// last edit, as the core asks) or record, in Low Power Mode, while the iPad
// is hot and while the app is in the background. Locked and encrypted
// notebooks are left alone: reading them would write their words next to
// them unencrypted, so their handwriting stays out of search while they are
// locked, and search says so.
//
// It also reads the pictures on notebook pages that have no recognized text
// yet (NotebookPictures.swift): scans saved as pages with Recognize text
// off or before the app read them, and pictures that came by sync. They
// come after the notebook's handwriting, in the same order and with the
// same pauses. The core does not count them among the pages waiting, so
// the queue counts them for search's note: one per picture file in a
// readable notebook's `assets` folder without its `.ocr.json`, less the
// ones it found on no page.

/// A notebook the queue may read.
struct QueueNotebook: Equatable, Hashable {
    var path: String
    var notebookID: String
    var modifiedMs: Int64
    /// Locked (PAG-25) or encrypted (SYN-23): never read.
    var isClosed = false
    /// Pictures on its pages whose text is not read yet, as `assets/<file>`.
    var unreadPictures: [String] = []
}

/// Why the queue waits.
enum QueuePause: String, Equatable, CaseIterable {
    case background, recording, writing, lowPower, hot
    /// The screen was touched just now: a scroll, a zoom, a tap.
    case touching
    /// Many pages wait, the device is on battery and someone is using it.
    case waitsForCharger
}

/// What the queue looks at before each page.
struct QueueConditions: Equatable {
    var inBackground = false
    var recording = false
    var lastEdit: Date?
    /// When the screen was last touched, in any window.
    var lastTouch: Date?
    /// On the charger (or full on it).
    var charging = true
    /// Pages waiting to be read.
    var backlog = 0
    var lowPower = false
    var thermal: ProcessInfo.ThermalState = .nominal
    var now = Date()
}

/// The order and the pausing rules, kept apart for tests.
enum HandwritingQueueRules {
    /// The core asks for recognition 5 seconds after writing stops.
    static let writingPause: TimeInterval = 5
    /// After a touch the queue waits this long: a scroll comes in many touches.
    static let touchPause: TimeInterval = 1.5
    /// More pages than this is a big backlog: on battery it waits for the
    /// charger or a quiet while.
    static let bigBacklog = 20
    /// No edit or touch for this long is a quiet while.
    static let idle: TimeInterval = 30
    /// The shortest and longest rest after a page.
    static let minRest: TimeInterval = 0.2
    static let maxRest: TimeInterval = 10

    /// Why the queue should wait now, or nil to go on. It yields to the
    /// person (writing, touching the screen, recording), to the device (Low
    /// Power Mode, heat) and, with a big backlog on battery, waits for the
    /// charger or a quiet moment: fifty pages cost real battery and warmth.
    static func pause(_ c: QueueConditions) -> QueuePause? {
        if c.inBackground { return .background }
        if c.recording { return .recording }
        if let edit = c.lastEdit, c.now.timeIntervalSince(edit) < writingPause { return .writing }
        if let touch = c.lastTouch, c.now.timeIntervalSince(touch) < touchPause { return .touching }
        if c.lowPower { return .lowPower }
        if c.thermal == .serious || c.thermal == .critical { return .hot }
        if c.backlog > bigBacklog, !c.charging,
           [c.lastEdit, c.lastTouch].compactMap({ $0 }).contains(where: { c.now.timeIntervalSince($0) < idle }) {
            return .waitsForCharger
        }
        return nil
    }

    /// How long to rest after a page that took `work`: as long again on the
    /// charger (half of one core at most), three times as long on battery.
    static func rest(after work: TimeInterval, charging: Bool) -> TimeInterval {
        min(maxRest, max(minRest, work * (charging ? 1 : 3)))
    }

    /// The notebooks to read, in order: the open ones first, in the order
    /// given, then the others with the most recently edited first. Locked
    /// and encrypted notebooks are left out.
    static func order(_ notebooks: [QueueNotebook], open: [String]) -> [QueueNotebook] {
        let readable = notebooks.filter { !$0.isClosed }
        let openFirst = open.compactMap { path in readable.first { $0.path == path } }
        let opened = Set(openFirst.map(\.path))
        let rest = readable.filter { !opened.contains($0.path) }.sorted { a, b in
            a.modifiedMs != b.modifiedMs ? a.modifiedMs > b.modifiedMs : a.path < b.path
        }
        var seen = Set<String>()
        return (openFirst + rest).filter { seen.insert($0.path).inserted }
    }

    /// An edited notebook goes back to the front of the queue, once.
    static func requeue(_ notebook: QueueNotebook, in queue: [QueueNotebook]) -> [QueueNotebook] {
        guard !notebook.isClosed else { return queue }
        return [notebook] + queue.filter { $0.path != notebook.path }
    }

    /// The pages of one notebook to read: the core's order, with the page
    /// open in an editor last, since it is the one most likely to change.
    static func pages(_ pending: [String], shown: Set<String>) -> [String] {
        pending.filter { !shown.contains($0) } + pending.filter { shown.contains($0) }
    }

    /// The notebooks left out because they are locked or encrypted.
    static func closed(_ notebooks: [QueueNotebook]) -> [QueueNotebook] {
        notebooks.filter(\.isClosed)
    }

    /// The unread pictures to count and read, by item path
    /// (`Name.ink/assets/<file>`): those of readable notebooks, less the
    /// ones found on no page or that could not be read.
    static func unreadPictures(_ notebooks: [QueueNotebook], skipped: Set<String>) -> Set<String> {
        Set(notebooks.filter { !$0.isClosed }.flatMap { book in
            book.unreadPictures.map { NotebookPictureRules.itemPath(notebook: book.path, src: $0) }
        }).subtracting(skipped)
    }

    /// Search's "N pages are still being recognized": the core's pages
    /// with handwriting waiting, and the pictures the app still reads.
    static func pending(core: Int, pictures: Int) -> Int {
        max(0, core) + max(0, pictures)
    }
}

/// The queue. One for the app; it reads the library open in its windows.
/// Used on the main thread; the recognizing runs on a detached task.
@Observable
final class HandwritingQueue {
    static let shared = HandwritingQueue()

    /// Pages read since launch. Search runs again when it changes, so its
    /// count goes down and the results fill in.
    private(set) var finished = 0
    /// Why the queue waits, while it has pages to read.
    private(set) var pause: QueuePause?
    /// Locked or encrypted notebooks it leaves alone, for search's note.
    private(set) var closedNotebooks = 0
    /// Pictures on notebook pages still to read, for search's note; the
    /// core's count of waiting pages leaves them out.
    private(set) var unreadPictures = 0

    @ObservationIgnored private var backend: LibraryBackend?
    @ObservationIgnored private var runner: Task<Void, Never>?
    @ObservationIgnored private var queue: [QueueNotebook] = []
    @ObservationIgnored private var needsScan = true
    @ObservationIgnored private var lastScan: Date?
    @ObservationIgnored private var closedPaths = Set<String>()
    @ObservationIgnored private var openByWindow: [String: [String]] = [:]
    @ObservationIgnored private var editors = NSHashTable<NotebookEditorModel>.weakObjects()
    @ObservationIgnored private var lastEdit: Date?
    @ObservationIgnored private var lastTouch: Date?
    /// Pages waiting at the last scan, less those read since.
    @ObservationIgnored private var backlog = 0
    @ObservationIgnored private var edits: [String: Int] = [:]
    /// Unread pictures by item path, and the ones not to read: found on no
    /// page, or not readable.
    @ObservationIgnored private var unread = Set<String>()
    @ObservationIgnored private var skipped = Set<String>()
    /// Rescans after a change at most this often.
    private static let scanInterval: TimeInterval = 20

    /// Starts reading `backend`'s library once the library is shown and
    /// indexed. Calling it again with the same library does nothing.
    func start(_ backend: LibraryBackend) {
        guard !backend.isStub else { return }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-handwriting.queue.off") { return }
        #endif
        if self.backend === backend, runner != nil { return }
        stop()
        self.backend = backend
        needsScan = true
        runner = Task { @MainActor [weak self] in
            // Once the library is on screen.
            try? await Task.sleep(for: .seconds(2))
            await self?.run()
        }
    }

    /// Stops reading, when the library closes.
    func stop() {
        runner?.cancel()
        runner = nil
        backend = nil
        queue = []
        pause = nil
        unread = []
        skipped = []
        if unreadPictures != 0 { unreadPictures = 0 }
    }

    /// A picture was read elsewhere (right after a scan was saved).
    func pictureRead(_ itemPath: String) {
        guard unread.remove(itemPath) != nil else { return }
        unreadPictures = unread.count
        finished += 1
    }

    /// The notebooks open in a window's tabs, front tab first.
    func setOpen(_ paths: [String], window: String) {
        guard openByWindow[window] != paths else { return }
        openByWindow[window] = paths
        let open = openPaths
        queue = HandwritingQueueRules.order(queue, open: open)
    }

    /// Something in the library changed: notebooks may have been added,
    /// synced or unlocked. Read again on the next pass.
    func libraryChanged() {
        needsScan = true
    }

    /// An editor of a notebook, so the page it shows is read through it.
    func register(_ editor: NotebookEditorModel) {
        editors.add(editor)
    }

    /// A page was edited: wait until writing stops, then read the notebook
    /// again, first.
    func edited(notebookID: String, path: String) {
        lastEdit = Date()
        edits[notebookID, default: 0] += 1
        guard backend != nil, !path.isEmpty, !closedPaths.contains(path) else { return }
        let book = QueueNotebook(path: path, notebookID: notebookID, modifiedMs: Int64(Date().timeIntervalSince1970 * 1000))
        queue = HandwritingQueueRules.requeue(book, in: queue)
    }

    private var openPaths: [String] {
        openByWindow.keys.sorted().flatMap { openByWindow[$0] ?? [] }
    }

    private var conditions: QueueConditions {
        QueueConditions(
            inBackground: UIApplication.shared.applicationState == .background,
            recording: RecordingController.shared.isRecording && !RecordingController.shared.isPaused,
            lastEdit: lastEdit,
            lastTouch: lastTouch,
            charging: Self.charging,
            backlog: backlog,
            lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
            thermal: ProcessInfo.processInfo.thermalState
        )
    }

    /// Any window saw a touch (TouchWatcher): the queue waits a moment.
    func touched() {
        lastTouch = Date()
    }

    /// On the charger, or full on it. Unknown (the simulator) counts as charging.
    private static var charging: Bool {
        UIDevice.current.isBatteryMonitoringEnabled = true
        switch UIDevice.current.batteryState {
        case .unplugged: return false
        default: return true
        }
    }

    // MARK: - The loop

    @MainActor
    private func run() async {
        while !Task.isCancelled, let backend {
            if let reason = HandwritingQueueRules.pause(conditions) {
                if pause != reason, !queue.isEmpty || reason == .background { pause = reason }
                try? await Task.sleep(for: .seconds(reason == .touching ? 0.5 : 1))
                continue
            }
            if pause != nil { pause = nil }
            if needsScan, lastScan.map({ Date().timeIntervalSince($0) >= Self.scanInterval }) ?? true {
                await scan(backend)
                continue
            }
            guard let next = queue.first else {
                try? await Task.sleep(for: .seconds(2))
                continue
            }
            await read(next, in: backend)
        }
    }

    /// Lists the library's notebooks, when the core says pages are waiting.
    @MainActor
    private func scan(_ backend: LibraryBackend) async {
        needsScan = false
        lastScan = Date()
        let box = UncheckedSendable(backend)
        let found = await Task.detached(priority: .utility) { () -> ([QueueNotebook], Int)? in
            let pending = (box.value as? SourceSearchBackend)?.pendingPages() ?? 1
            let info = box.value.encryptionInfo()
            var all = Self.notebooks(in: box.value, encrypted: Set(info.encryptedNotebooks + info.lockedNotebooks))
            // Pictures only where there is a recognizer for them.
            if box.value is ScanTextBackend {
                for index in all.indices where !all[index].isClosed {
                    all[index].unreadPictures = NotebookPictureReader.unread(notebookPath: all[index].path, library: box.value)
                }
            }
            // Nothing waiting: only the locked ones count, for search's note.
            let pictures = all.contains { !$0.isClosed && !$0.unreadPictures.isEmpty }
            return (pending == 0 && !pictures ? all.filter(\.isClosed) : all, Int(pending))
        }.value
        guard let (found, pending) = found, self.backend === backend else { return }
        backlog = pending
        let closed = HandwritingQueueRules.closed(found)
        closedPaths = Set(closed.map(\.path))
        if closedNotebooks != closed.count { closedNotebooks = closed.count }
        unread = HandwritingQueueRules.unreadPictures(found, skipped: skipped)
        if unreadPictures != unread.count { unreadPictures = unread.count }
        queue = HandwritingQueueRules.order(found, open: openPaths)
    }

    /// Every notebook in the library, walking its folders. Encrypted
    /// folders are not opened.
    static func notebooks(in backend: LibraryBackend, encrypted: Set<String>) -> [QueueNotebook] {
        var found: [QueueNotebook] = []
        var folders = [""]
        while let folder = folders.popLast() {
            for entry in (try? backend.listFolder(folder, sort: SortSpec())) ?? [] {
                switch entry.kind {
                case .folder:
                    if !entry.encrypted { folders.append(entry.path) }
                case .notebook:
                    let closed = entry.locked || entry.encrypted || encrypted.contains(entry.path)
                    // A notebook whose title is hidden has no id to open it by.
                    guard closed || entry.notebookID != nil else { continue }
                    found.append(QueueNotebook(
                        path: entry.path, notebookID: entry.notebookID ?? "", modifiedMs: entry.modifiedMs, isClosed: closed
                    ))
                default:
                    break
                }
            }
        }
        return found
    }

    /// Reads the waiting pages of one notebook, one at a time. It leaves the
    /// queue once all of them are read and it was not edited meanwhile.
    @MainActor
    private func read(_ book: QueueNotebook, in backend: LibraryBackend) async {
        let editsBefore = edits[book.notebookID] ?? 0
        let box = UncheckedSendable(backend)
        let opened = await Task.detached(priority: .utility) { () -> (UncheckedSendable<NotebookBackend>, [String])? in
            guard let notebook = try? box.value.openNotebook(id: book.notebookID) else { return nil }
            return (UncheckedSendable(notebook), notebook.pagesToRecognize())
        }.value
        guard self.backend === backend else { return }
        guard let (notebook, pending) = opened else {
            drop(book)
            return
        }
        let shown = Set(editors.allObjects.filter { $0.notebookID == book.notebookID }.compactMap { $0.currentPage?.id })
        for id in HandwritingQueueRules.pages(pending, shown: shown) {
            guard !Task.isCancelled, self.backend === backend, HandwritingQueueRules.pause(conditions) == nil,
                  queue.first?.path == book.path else { return }
            // The page an editor shows is read through that editor, saved first.
            let editor = editors.allObjects.first { $0.notebookID == book.notebookID && $0.currentPage?.id == id && $0.page != nil }
            editor?.saveNow()
            let page = UncheckedSendable(editor?.page)
            let started = Date()
            _ = await Task.detached(priority: .utility) {
                let open = page.value ?? (try? notebook.value.openPage(id: id))
                return try? open?.recognizePage()
            }.value
            await Task.detached(priority: .utility) {
                (box.value as? SourceSearchBackend)?.refreshSearchSources(book.path)
            }.value
            finished += 1
            backlog = max(0, backlog - 1)
            // A rest after each page, longer on battery: the reading never takes the device.
            let rest = HandwritingQueueRules.rest(after: Date().timeIntervalSince(started), charging: Self.charging)
            try? await Task.sleep(for: .seconds(rest))
        }
        guard await readPictures(of: book, notebook: notebook, in: backend) else { return }
        if (edits[book.notebookID] ?? 0) == editsBefore { drop(book) }
    }

    /// Reads the pictures of one notebook whose text is missing, in page
    /// order, one at a time. False when it stopped for a pause.
    @MainActor
    private func readPictures(of book: QueueNotebook, notebook: UncheckedSendable<NotebookBackend>, in backend: LibraryBackend) async -> Bool {
        let prefix = book.path + "/"
        let waiting = unread.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
        // Right after a save they are read there; the next pass sees what is left.
        guard !waiting.isEmpty, !ScanPictureOCR.shared.isReading(book.path) else { return true }
        let box = UncheckedSendable(backend)
        let onPages = await Task.detached(priority: .utility) {
            NotebookPictureReader.pictures(in: notebook.value)
        }.value
        let order = NotebookPictureRules.toRead(waiting, on: onPages)
        for src in Set(waiting).subtracting(order) { skip(prefix + src) }
        let languages = DocumentPreferences.recognitionLanguages()
        for src in order {
            guard !Task.isCancelled, self.backend === backend, HandwritingQueueRules.pause(conditions) == nil,
                  queue.first?.path == book.path else { return false }
            let read = await Task.detached(priority: .utility) { () -> Bool in
                (try? NotebookPictureReader.read(src: src, notebookPath: book.path, library: box.value, languages: languages)) != nil
            }.value
            if read {
                await Task.detached(priority: .utility) {
                    (box.value as? SourceSearchBackend)?.refreshSearchSources(book.path)
                }.value
                unread.remove(prefix + src)
                unreadPictures = unread.count
                finished += 1
            } else {
                skip(prefix + src)
            }
        }
        return true
    }

    /// A picture not to read: on no page, or not readable.
    private func skip(_ itemPath: String) {
        skipped.insert(itemPath)
        unread.remove(itemPath)
        if unreadPictures != unread.count { unreadPictures = unread.count }
    }

    private func drop(_ book: QueueNotebook) {
        queue.removeAll { $0.path == book.path }
    }
}

#if DEBUG
extension DemoContent {
    /// A notebook with two handwritten words, never opened, for the UI test
    /// of the queue (`-demo.handwriting`). Each word is drawn as ballpoint
    /// strokes row by row, so it reads like dense handwriting.
    static func seedHandwriting(_ backend: LibraryBackend) {
        guard (try? backend.item("Field notes.ink")) == nil,
              !((try? backend.listFolder("", sort: SortSpec())) ?? []).contains(where: { $0.name == "Field notes" }),
              let entry = try? backend.createNotebook(in: "", title: "Field notes"),
              let id = entry.notebookID,
              let notebook = try? backend.openNotebook(id: id) else { return }
        let words = ["Forest", "Rivers"]
        for (index, word) in words.enumerated() {
            let pages = (try? notebook.pages()) ?? []
            let info = index < pages.count ? pages[index] : try? notebook.addPage(at: index, template: "blank")
            guard let info, let page = try? notebook.openPage(id: info.id) else { continue }
            let style = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 2.2)
            for line in inkRows(word, at: CGPoint(x: 72, y: 120)) {
                _ = try? page.addStroke(style: style, points: line)
            }
            try? page.save()
        }
    }

    /// Strokes that fill a word: each dark run of each row of the word
    /// drawn in a bold font becomes one stroke.
    static func inkRows(_ word: String, at origin: CGPoint, size: CGFloat = 64) -> [[InkSample]] {
        let font = UIFont.systemFont(ofSize: size, weight: .bold)
        let text = NSAttributedString(string: word, attributes: [.font: font, .foregroundColor: UIColor.black]) // ink-content: a word drawn in black only to find its dark runs, never shown
        let bounds = text.size()
        let width = Int(ceil(bounds.width)), height = Int(ceil(bounds.height))
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return [] }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        UIGraphicsPushContext(context)
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        text.draw(at: .zero)
        UIGraphicsPopContext()
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return [] }
        var strokes: [[InkSample]] = []
        var t: UInt32 = 0
        func sample(_ x: Int, _ y: Int) -> InkSample {
            t += 8
            return InkSample(x: Float(origin.x) + Float(x), y: Float(origin.y) + Float(y), pressure: 0.6, altitude: 1.2, azimuth: 0, tMs: t)
        }
        // The bitmap's first row is the top of the word.
        for y in stride(from: 0, to: height, by: 2) {
            var start: Int?
            for x in 0...width {
                let dark = x < width && data[y * width + x] < 128
                if dark, start == nil { start = x }
                if !dark, let s = start {
                    strokes.append([sample(s, y), sample((s + x - 1) / 2, y), sample(x - 1, y)])
                    start = nil
                }
            }
        }
        return strokes
    }
}
#endif
