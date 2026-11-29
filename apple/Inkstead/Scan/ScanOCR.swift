// SPDX-License-Identifier: GPL-3.0-or-later

import Observation
import PDFKit
import SwiftUI

// Text recognition of scanned PDFs (flow 10, Result A1–A3; DOC-13). The
// app renders each page as an 8-bit grey picture and the core reads it,
// storing `<file>.ocr.json` next to the PDF; the core's index then finds the
// words in search, and the reader finds and selects them on the page. A
// saved scan with Recognize text on starts at once (Result A2); any PDF
// without a text layer offers it in a bar over the pages (Result A1).

/// A recognized line of a page, in page points with y down.
struct ScanWord: Equatable {
    var text: String
    var rect: CGRect
}

/// An 8-bit grey picture, row by row.
struct ScanGrayImage {
    var width: Int
    var height: Int
    var pixels: Data
}

/// The core's OCR. Implemented by the core adapter (CoreAdapter+Scan.swift).
protocol ScanTextBackend: AnyObject {
    /// Reads page `page` (from 0) of the PDF at `path`; returns the number of
    /// words found. Slow: call off the main thread.
    func ocrPage(path: String, page: Int, size: CGSize, image: ScanGrayImage, languages: [String]) throws -> Int
    /// Reads the picture at `path` (`Name.ink/assets/<file>` for one in a
    /// notebook), `size` its own size in pixels; returns the number of
    /// words found. Slow: call off the main thread.
    func ocrImage(path: String, size: CGSize, image: ScanGrayImage, languages: [String]) throws -> Int
    /// Pages still to read, the open one first.
    func ocrPlan(path: String, pageCount: Int, openPage: Int, textLayer: [Int]) throws -> [Int]
    func ocrProgress(path: String, pageCount: Int, textLayer: [Int]) throws -> (done: Int, total: Int)
    /// The recognized lines of one page; empty when it was not read.
    func ocrWords(path: String, page: Int) -> [ScanWord]
}

/// What the save sheet asks the reader to do once the PDF opens.
struct ScanOpenRequest {
    var toast: String
    var recognize: ScanLanguages?
}

enum ScanOpenRequests {
    /// By library path; taken once by the reader.
    @MainActor static var pending: [String: ScanOpenRequest] = [:]
}

/// Recognized lines per page, read from the core once and kept while the
/// reader is open. A search reads pages off the main thread while recognition
/// goes on: a read that started before a page was recognized (and forgotten)
/// must not put the old, empty lines back, so each page has a generation that
/// `forget` raises, and a read from an older generation is not kept.
final class ScanWordCache {
    private var pages: [Int: [ScanWord]] = [:]
    private var generations: [Int: Int] = [:]
    private let lock = NSLock()

    func words(page: Int, read: () -> [ScanWord]) -> [ScanWord] {
        lock.lock()
        if let cached = pages[page] { lock.unlock(); return cached }
        let generation = generations[page, default: 0]
        lock.unlock()
        let words = read()
        lock.lock()
        if generations[page, default: 0] == generation { pages[page] = words }
        lock.unlock()
        return words
    }

    func forget(page: Int) {
        lock.lock()
        pages[page] = nil
        generations[page, default: 0] += 1
        lock.unlock()
    }
}

/// The recognition of one open PDF: the "looks like a scan" bar, the
/// progress while it runs, Pause and Resume.
@MainActor
@Observable
final class DocumentOCR {
    enum Phase: Equatable {
        /// Nothing to offer: the PDF has text, or no core.
        case none
        /// Result A1: "This looks like a scan. Recognize text?"
        case asking
        case running
        case paused
        case done
    }

    private(set) var phase = Phase.none
    private(set) var done = 0
    /// Pages this run could not read, 0-based.
    private(set) var unread: [Int] = []
    private(set) var total = 0
    var languages = ScanLanguages.stored
    /// Paused by itself because the battery is low (flow 10 `scan-ocr-battery`); it goes on when the device charges or
    /// Low Power Mode goes off, or at once with Resume now.
    private(set) var heldForBattery = false

    @ObservationIgnored nonisolated let words = ScanWordCache()
    @ObservationIgnored private weak var model: PDFReaderModel?
    @ObservationIgnored private var backend: ScanTextBackend?
    @ObservationIgnored private var textLayer: [Int] = []
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Resume now: this run goes on whatever the battery.
    @ObservationIgnored private var runsOnLowBattery = false
    @ObservationIgnored private var batteryObservers: [NSObjectProtocol] = []

    var isRecognized: Bool { total > 0 && done >= total }

    /// Looks at the PDF once it is open.
    func attach(_ model: PDFReaderModel) {
        guard self.model == nil else { return }
        self.model = model
        model.ocr = self
        let request = ScanOpenRequests.pending.removeValue(forKey: model.path)
        if let request, !request.toast.isEmpty { model.toast = request.toast }
        guard let backend = model.library as? ScanTextBackend else { return }
        self.backend = backend
        let count = model.pdf.pageCount
        // A PDF whose first pages have text is not a scan: no need to read them all.
        let sample = (0..<min(count, 8)).map { model.pdf.page(at: $0)?.string ?? "" }
        guard count > 0, ScanRules.looksScanned(pageTexts: sample) else { return }
        let texts = (0..<count).map { model.pdf.page(at: $0)?.string ?? "" }
        textLayer = texts.enumerated().compactMap { $0.element.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0.offset }
        let progress = (try? backend.ocrProgress(path: model.path, pageCount: count, textLayer: textLayer)) ?? (done: 0, total: 0)
        done = progress.done
        total = progress.total
        if let languages = request?.recognize {
            self.languages = languages
            start()
        } else if ScanRules.looksScanned(pageTexts: texts), !isRecognized, !Self.wasDeclined(model.path),
                  DocumentSettings.offersRecognize() {
            // Settings › PDF and ePub › Offer to recognize text in scans; More › Recognize text stays either way.
            phase = .asking
        } else if isRecognized {
            phase = .done
        }
    }

    /// Whether More offers "Recognize text".
    var canRecognize: Bool { backend != nil && total > 0 && !isRecognized && phase != .running }

    func start() {
        guard let model, let backend else { return }
        ScanLanguages.stored = languages
        heldForBattery = false
        stopWatchingBattery()
        phase = .running
        unread = []
        task?.cancel()
        let path = model.path
        let count = model.pdf.pageCount
        let layer = textLayer
        let langs = languages.tags
        let open = model.currentPage
        guard let url = model.library.fileURL(for: path) else { return }
        let box = UncheckedSendable(backend)
        task = Task { @MainActor [weak self] in
            let plan = await Task.detached(priority: .utility) {
                (try? box.value.ocrPlan(path: path, pageCount: count, openPage: open, textLayer: layer)) ?? []
            }.value
            for page in plan {
                guard let self, !Task.isCancelled, self.phase == .running else { return }
                // Low Power Mode or below 20% battery: wait, and say so in the bar (Resume now goes on anyway).
                if !self.runsOnLowBattery, ScanBattery.isLow {
                    self.holdForBattery()
                    return
                }
                let read = await Task.detached(priority: .utility) { () -> Bool in
                    guard let document = PDFDocument(url: url), let pdfPage = document.page(at: page),
                          let image = Self.grayImage(pdfPage) else { return false }
                    let size = pdfPage.bounds(for: .mediaBox).size
                    return (try? box.value.ocrPage(path: path, page: page, size: size, image: image, languages: langs)) != nil
                }.value
                guard !Task.isCancelled else { return }
                // One page that can't be read does not stop the others (B3); it is counted and said at the end.
                if read { self.pageRead(page) } else { self.unread.append(page) }
            }
            self?.finish()
        }
    }

    func pause() {
        guard phase == .running else { return }
        task?.cancel()
        phase = .paused
    }

    func resume() {
        guard phase == .paused else { return }
        if heldForBattery { resumeNow() } else { start() }
    }

    /// Recognition paused to save battery › Resume now: recognizes anyway, until this PDF is done.
    func resumeNow() {
        runsOnLowBattery = true
        start()
    }

    private func holdForBattery() {
        task = nil
        phase = .paused
        heldForBattery = true
        guard batteryObservers.isEmpty else { return }
        let center = NotificationCenter.default
        batteryObservers = ScanBattery.changes.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.batteryChanged() }
            }
        }
    }

    /// Charging again, or Low Power Mode off: recognition goes on by itself.
    private func batteryChanged() {
        guard heldForBattery, phase == .paused, !ScanBattery.isLow else { return }
        start()
    }

    private func stopWatchingBattery() {
        for observer in batteryObservers { NotificationCenter.default.removeObserver(observer) }
        batteryObservers = []
    }

    /// Not now: the bar goes for this PDF; More still offers it.
    func notNow() {
        guard let model else { return }
        UserDefaults.standard.set(true, forKey: Self.declinedKey(model.path))
        phase = .none
        model.toast = ScanL10n.tr("You can recognize the text later from More")
    }

    nonisolated private static func declinedKey(_ path: String) -> String { "scan.ocr.notNow.\(path)" }
    nonisolated private static func wasDeclined(_ path: String) -> Bool { UserDefaults.standard.bool(forKey: declinedKey(path)) }

    private func pageRead(_ page: Int) {
        guard let model, let backend else { return }
        words.forget(page: page)
        let progress = (try? backend.ocrProgress(path: model.path, pageCount: model.pdf.pageCount, textLayer: textLayer)) ?? (done: done + 1, total: total)
        done = progress.done
        total = progress.total
        (model.library as? SourceSearchBackend)?.refreshSearchSources(model.path)
        if !model.searchQuery.isEmpty { model.search() }
        model.display?.refreshOverlays(pages: [page])
    }

    private func finish() {
        guard phase == .running, let model else { return }
        phase = .done
        if let first = unread.first {
            // Not every page: the count says which, not "all of them" (flow 10, scan_ocr_error).
            model.toast = unread.count == 1
                ? ScanL10n.format("Page %lld couldn't be read. The other pages can be searched now.", first + 1)
                : ScanL10n.format("%lld pages couldn't be read. The other pages can be searched now.", unread.count)
        } else if total > 0 {
            model.toast = ScanL10n.format("Text recognized on %lld pages. Search and selection work now.", total)
        }
    }

    /// The recognized lines of a page.
    func lines(page: Int) -> [ScanWord] {
        guard let model, let backend else { return [] }
        let path = model.path
        return words.words(page: page) { backend.ocrWords(path: path, page: page) }
    }

    /// The page as an 8-bit grey picture, about 2,000 pixels on its long side.
    nonisolated static func grayImage(_ page: PDFPage, longSide: CGFloat = 2200) -> ScanGrayImage? {
        let bounds = page.bounds(for: .mediaBox)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let scale = min(4, longSide / max(bounds.width, bounds.height))
        let width = Int((bounds.width * scale).rounded()), height = Int((bounds.height * scale).rounded())
        var pixels = Data(count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -bounds.minX, y: -bounds.minY)
            page.draw(with: .mediaBox, to: context)
            return true
        }
        return drawn ? ScanGrayImage(width: width, height: height, pixels: pixels) : nil
    }

    /// Search in the recognized text: the lines with the query, as hits
    /// the reader shows like its own.
    nonisolated static func hits(_ query: String, in lines: [Int: [ScanWord]]) -> [(page: Int, rect: CGRect, snippet: String)] {
        let wanted = fold(query)
        guard !wanted.isEmpty else { return [] }
        return lines.keys.sorted().flatMap { page in
            (lines[page] ?? []).filter { fold($0.text).contains(wanted) }.map { (page, $0.rect, $0.text) }
        }
    }

    /// Case and diacritics folded, as the core's search does.
    nonisolated static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Bars over the pages

/// Result A1 and A2: the offer to recognize a scan, then the progress.
struct DocumentOCRBar: View {
    @Bindable var ocr: DocumentOCR

    @Environment(\.inkColors) private var colors

    var body: some View {
        Group {
            switch ocr.phase {
            case .asking: asking
            case .running, .paused: progress
            case .none, .done: EmptyView()
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    private var asking: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s3) {
                askText
                Spacer(minLength: Tokens.Spacing.s2)
                languagesMenu
                notNowButton
                recognizeButton
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                askText
                HStack(spacing: Tokens.Spacing.s2) {
                    languagesMenu
                    Spacer(minLength: 0)
                    notNowButton
                    recognizeButton
                }
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, 10)
        .background(colors.warningContainer)
        .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scan.ocr.ask")
    }

    private var askText: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "text.viewfinder").accessibilityHidden(true)
            (Text(scan: "This looks like a scan. Recognize text?").fontWeight(.semibold)
                + Text(verbatim: " " + ScanL10n.tr("Then you can search it and select words.")))
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(colors.onSurface)
    }

    private var languagesMenu: some View {
        // Flow 10 `save-languages`: Automatic or any of the recognizer's languages, several at once.
        ScanLanguagesButton(selection: $ocr.languages)
            .accessibilityIdentifier("scan.ocr.languages")
    }

    private var notNowButton: some View {
        InkTapArea { withInkAnimation(Tokens.Motion.bar) { ocr.notNow() } } label: {
            Text(scan: "Not now")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .padding(.horizontal, 12)
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("scan.ocr.notNow")
    }

    private var recognizeButton: some View {
        InkTapArea { withInkAnimation(Tokens.Motion.bar) { ocr.start() } } label: {
            Text(scan: "Recognize")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onAccent)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.accent))
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("scan.ocr.recognize")
    }

    private var progress: some View {
        let paused = ocr.phase == .paused
        return HStack(spacing: Tokens.Spacing.s3) {
            ProgressView(value: ScanRules.ocrFraction(done: ocr.done, total: ocr.total, paused: paused))
                .progressViewStyle(.linear)
                .tint(colors.accent)
                .frame(width: 120)
                .opacity(paused ? 0.5 : 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: ocr.heldForBattery ? ScanRowsL10n.tr("Recognition paused to save battery")
                     : ScanRules.ocrTitle(done: ocr.done, total: ocr.total, paused: paused))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityIdentifier("scan.ocr.title")
                Text(verbatim: ocr.heldForBattery ? ScanBattery.note(done: ocr.done, total: ocr.total) : ScanRules.ocrNote(done: ocr.done))
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            Spacer(minLength: Tokens.Spacing.s2)
            InkTapArea {
                paused ? ocr.resume() : ocr.pause()
            } label: {
                Label {
                    if ocr.heldForBattery { Text(scanRow: "Resume now") } else { Text(scan: paused ? "Resume" : "Pause") }
                } icon: {
                    Image(systemName: ocr.heldForBattery ? "bolt.fill" : paused ? "play.fill" : "pause.fill")
                }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.surfaceRaised))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(colors.outline))
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier(ocr.heldForBattery ? "scan.ocr.resumeNow" : "scan.ocr.pause")
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, 8)
        .background(colors.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scan.ocr.progress")
    }
}

// MARK: - Search and selection in the reader

extension PDFReaderModel {
    /// Reads the recognized lines of every page, for search; nil when the
    /// PDF has none. The closure runs off the main thread.
    func ocrLines() -> (@Sendable () -> [Int: [ScanWord]])? {
        guard let ocr, ocr.done > 0, let backend = library as? ScanTextBackend else { return nil }
        let cache = UncheckedSendable(ocr.words)
        let box = UncheckedSendable(backend)
        let path = path, count = pageCount
        return {
            var lines: [Int: [ScanWord]] = [:]
            for page in 0..<count {
                let words = cache.value.words(page: page) { box.value.ocrWords(path: path, page: page) }
                if !words.isEmpty { lines[page] = words }
            }
            return lines
        }
    }

    /// The recognized line under a point of a page (visible page space), as
    /// a text selection the selection menu works with (Result A3).
    func ocrSelection(page: Int, at point: CGPoint) -> PDFTextSelection? {
        guard let ocr else { return nil }
        let lines = ocr.lines(page: page)
        guard let line = lines.first(where: { $0.rect.insetBy(dx: -4, dy: -4).contains(point) }) else { return nil }
        return PDFTextSelection(parts: [PDFTextSelection.Part(page: page, rects: [line.rect], text: line.text)])
    }
}

/// The match in a recognized line, marked as the core marks its snippets.
enum ScanSnippet {
    static func mark(_ query: String, in line: String) -> String {
        let wanted = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let range = line.range(of: wanted, options: [.caseInsensitive, .diacriticInsensitive]) else { return line }
        return line.replacingCharacters(in: range, with: "\u{2}" + line[range] + "\u{3}")
    }
}
