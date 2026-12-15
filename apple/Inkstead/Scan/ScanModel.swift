// SPDX-License-Identifier: GPL-3.0-or-later

import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import Observation
import SwiftUI
import UIKit
import Vision

// Scanning paper (flow 10, DOC-01): the pages of one scan, how each is
// cropped, turned and filtered, and the rules behind the review and save
// screens, kept apart for tests. The camera is the system's document
// scanner (VisionKit, DocumentScanner.swift); the pages become a PDF through
// the core's import, pages of a notebook, or a PDF attached to a note
// (ScanSave.swift); the core's OCR then reads them (ScanOCR.swift).

/// Strings of flow 10, from `Resources/Scan.xcstrings`, in the app's
/// language. Keys are the English text.
enum ScanL10n {
    static let table = "Scan"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    /// A key with `%@` or `%lld` placeholders; plurals come from the catalog.
    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension Text {
    init(scan key: String) {
        self.init(verbatim: ScanL10n.tr(key))
    }
}

/// How each page is captured in the scanner (flow 10: Automatic vs Manual).
enum ScanCaptureMode: String, CaseIterable, Identifiable, Codable {
    case automatic, manual

    static let storageKey = "scan.captureMode"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: ScanL10n.tr("Automatic")
        case .manual: ScanL10n.tr("Manual")
        }
    }

    var detail: String {
        switch self {
        case .automatic: ScanL10n.tr("Captures each page when it is steady")
        case .manual: ScanL10n.tr("Take each page by hand")
        }
    }

    var symbol: String {
        switch self {
        case .automatic: "viewfinder"
        case .manual: "camera.shutter.button"
        }
    }

    static func stored(in defaults: UserDefaults = .standard) -> ScanCaptureMode {
        ScanCaptureMode(rawValue: defaults.string(forKey: storageKey) ?? "") ?? .automatic
    }

    static func setStored(_ mode: ScanCaptureMode, in defaults: UserDefaults = .standard) {
        defaults.set(mode.rawValue, forKey: storageKey)
    }

    static var stored: ScanCaptureMode {
        get { stored(in: .standard) }
        set { setStored(newValue, in: .standard) }
    }
}

/// Original, Greyscale or Black and white (Review A1's bottom bar).
enum ScanFilter: String, CaseIterable, Identifiable, Codable {
    case original, greyscale, blackAndWhite

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: ScanL10n.tr("Original")
        // US spelling, as in the design (QA-10-9); the case keeps its name for the tests' ids.
        case .greyscale: ScanL10n.tr("Grayscale")
        case .blackAndWhite: ScanL10n.tr("Black and white")
        }
    }
}

/// How a page's crop was set, for the pill over the page.
enum ScanCropKind: String, Codable {
    /// Edges the scanner or Vision found.
    case found
    /// Corners moved by hand.
    case hand
    /// The whole photo.
    case whole
}

/// The four corners of the page in the photo, from 0 to 1 with y down:
/// top left, top right, bottom right, bottom left.
struct ScanQuad: Equatable, Codable {
    var points: [CGPoint]

    static let whole = ScanQuad(points: [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0), CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 1)])

    var isWhole: Bool { self == .whole }

    /// A corner moved to `point`, kept on the photo.
    func moving(_ corner: Int, to point: CGPoint) -> ScanQuad {
        guard points.indices.contains(corner) else { return self }
        var moved = points
        moved[corner] = CGPoint(x: min(1, max(0, point.x)), y: min(1, max(0, point.y)))
        return ScanQuad(points: moved)
    }

    /// The size of the straightened page in pixels of a photo of `size`:
    /// the longer of each pair of opposite edges.
    func outputSize(in size: CGSize) -> CGSize {
        let p = points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        func d(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
        return CGSize(width: max(d(p[0], p[1]), d(p[3], p[2])).rounded(), height: max(d(p[0], p[3]), d(p[1], p[2])).rounded())
    }

    /// Whether the corners make a page: no corner crossed over another, and
    /// still in order round the page (a mirrored page is refused too).
    var isConvex: Bool {
        guard points.count == 4 else { return false }
        for i in 0..<4 {
            let a = points[i], b = points[(i + 1) % 4], c = points[(i + 2) % 4]
            // With y down, clockwise turns are positive.
            let cross = Double((b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x))
            if cross < 1e-9 { return false }
        }
        return true
    }
}

/// Keep only compressed camera data between edits. Undo shares the same immutable bytes.
/// No clear-text pages are written to the library or a temporary folder during review.
enum ScanSource {
    case original(UIImage)
    case encoded(Data, CGSize)

    var size: CGSize {
        switch self {
        case .original(let image): image.size
        case .encoded(_, let size): size
        }
    }

    func image(maxSide: CGFloat) -> UIImage? {
        switch self {
        case .original(let image): return image
        case .encoded(let bytes, _):
            let options: [CFString: Any] = [kCGImageSourceShouldCache: false]
            guard let source = CGImageSourceCreateWithData(bytes as CFData, options as CFDictionary) else { return nil }
            let thumbnail: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(1, Int(maxSide.rounded(.up))),
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnail as CFDictionary) else { return nil }
            return UIImage(cgImage: image)
        }
    }
}

/// One scanned page.
struct ScanPage: Identifiable, Equatable {
    let id: UUID
    /// The photo as taken, upright.
    let source: ScanSource
    /// The page's corners found on their own, kept for Find edges.
    var found: ScanQuad?
    var quad: ScanQuad
    var crop: ScanCropKind
    /// Quarter turns clockwise, 0 to 3.
    var turns = 0
    var filter = ScanFilter.original

    init(id: UUID, source: ScanSource, found: ScanQuad?, quad: ScanQuad, crop: ScanCropKind, turns: Int, filter: ScanFilter) {
        self.id = id
        self.source = source
        self.found = found
        self.quad = quad
        self.crop = crop
        self.turns = turns
        self.filter = filter
    }

    init(photo: UIImage, found: ScanQuad?, filter: ScanFilter = .original, compact: Bool = false) {
        id = UUID()
        if compact, let bytes = photo.jpegData(compressionQuality: 0.96) {
            source = .encoded(bytes, photo.size)
        } else {
            source = .original(photo)
        }
        self.found = found
        quad = found ?? .whole
        crop = found == nil ? .whole : .found
        self.filter = filter
    }

    static func == (a: ScanPage, b: ScanPage) -> Bool {
        a.id == b.id && a.quad == b.quad && a.crop == b.crop && a.turns == b.turns && a.filter == b.filter
    }
}

/// Where a scan goes (Save A1).
enum ScanDestination: String, CaseIterable, Identifiable {
    case pdf, notebook, attachment

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pdf: ScanL10n.tr("New PDF")
        case .notebook: ScanL10n.tr("Notebook pages")
        case .attachment: ScanL10n.tr("Note attachment")
        }
    }

    var detail: String {
        switch self {
        case .pdf: ScanL10n.tr("A file in a folder")
        case .notebook: ScanL10n.tr("Write on the scan")
        case .attachment: ScanL10n.tr("Linked in a note")
        }
    }

    var symbol: String {
        switch self {
        case .pdf: "doc.richtext"
        case .notebook: "book.closed"
        case .attachment: "paperclip"
        }
    }
}

/// The languages text recognition reads (Save A1's Languages).
enum ScanLanguages: String, CaseIterable, Identifiable {
    case automatic, english, englishArabic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: ScanL10n.tr("Automatic")
        case .english: ScanL10n.tr("English")
        case .englishArabic: ScanL10n.tr("English, Arabic")
        }
    }

    /// BCP 47 tags for the recognizer.
    var tags: [String] {
        switch self {
        case .automatic:
            // The app's language first, then English, as handwriting search does.
            [AppSettings.shared.locale.identifier(.bcp47)] + (AppSettings.shared.languageCode == "en" ? [] : ["en-US"])
        case .english: ["en-US"]
        case .englishArabic: ["en-US", "ar-SA"]
        }
    }

    static var stored: ScanLanguages {
        get { ScanLanguages(rawValue: UserDefaults.standard.string(forKey: "scan.languages") ?? "") ?? .automatic }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "scan.languages") }
    }
}

/// Where the scan was started, which sets the save sheet's first choice.
enum ScanOrigin: Equatable {
    /// New › Scan in a folder of the library.
    case library(folder: String)
    /// Scan in a notebook's Add page: pages go in after `afterIndex`.
    case notebook(id: String, title: String, path: String, afterIndex: Int)

    var folder: String {
        switch self {
        case .library(let folder): folder
        case .notebook(_, _, let path, _): LibraryPath.parent(path)
        }
    }
}

/// The rules behind the review and save screens.
enum ScanRules {
    /// A page moved from `from` to `to`, the others keeping their order.
    static func move<T>(_ items: [T], from: Int, to: Int) -> [T] {
        guard items.indices.contains(from), items.indices.contains(to), from != to else { return items }
        var moved = items
        let item = moved.remove(at: from)
        moved.insert(item, at: to)
        return moved
    }

    /// Rotate turns the page a quarter to the left, as the prototype does.
    static func rotatedLeft(_ turns: Int) -> Int { (turns + 3) % 4 }

    /// The size of the finished page: the straightened crop, turned.
    static func pageSize(quad: ScanQuad, photo: CGSize, turns: Int) -> CGSize {
        let size = quad.outputSize(in: photo)
        return turns % 2 == 0 ? size : CGSize(width: size.height, height: size.width)
    }

    /// A PDF page for a picture of `pixels`: A4 wide, as tall as the
    /// picture needs.
    static func pdfPageSize(for pixels: CGSize) -> CGSize {
        let width: CGFloat = 595.28
        guard pixels.width > 0, pixels.height > 0 else { return Units.a4 }
        return CGSize(width: width, height: (width * pixels.height / pixels.width).rounded())
    }

    /// "4 pages, 2.4 MB".
    static func sizeLine(pages: Int, bytes: Int, locale: Locale = AppSettings.shared.locale) -> String {
        let mb = max(0.1, Double(bytes) / 1_000_000)
        return ScanL10n.format("%lld pages", pages) + ", " + ScanL10n.format("%@ MB", mb.formatted(.number.precision(.fractionLength(1)).locale(locale)))
    }

    /// Text recognition takes about five seconds a page on a tablet.
    static func seconds(pages: Int) -> Int { max(5, pages * 5) }

    /// "4 pages · New PDF in School".
    /// The crop that keeps the page as it came: "As scanned" with the system scanner, which hands back the page
    /// already cropped, so "Whole photo" would promise more than it can undo (S2, Ali); "Whole photo" for photos.
    static var wholeKey: String { ScanCamera.isAvailable ? "As scanned" : "Whole photo" }

    /// The review's subtitle: the page count only (C8, Ali); where the scan goes is chosen in Save, so naming it
    /// here went stale once Save as changed.
    static func reviewLine(pages: Int) -> String {
        pages == 0 ? ScanL10n.tr("No pages") : ScanL10n.format("%lld pages", pages)
    }

    /// The library's root reads as "Library".
    static func folderName(_ folder: String) -> String {
        folder.isEmpty ? ScanL10n.tr("Library") : LibraryPath.lastComponent(folder)
    }

    /// The line under Folder: "School/Lab 4 worksheet.pdf".
    static func pathLine(folder: String, name: String, destination: ScanDestination) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let file = (trimmed.isEmpty ? ScanL10n.tr("Untitled") : trimmed) + (destination == .notebook ? ".ink" : ".pdf")
        return folder.isEmpty ? file : folder + "/" + file
    }

    /// The button names the choice.
    static func saveTitle(_ destination: ScanDestination, pages: Int, notebook: String?) -> String {
        switch destination {
        case .pdf: ScanL10n.tr("Save PDF")
        case .notebook: notebook.map { ScanL10n.format("Add %lld pages to %@", pages, $0) } ?? ScanL10n.tr("Create notebook")
        case .attachment: ScanL10n.tr("Attach to note")
        }
    }

    /// A file name the library can take: no slashes, no leading dot.
    static func fileName(_ name: String) -> String {
        var cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        return cleaned.isEmpty ? ScanL10n.tr("Scan") : cleaned
    }

    /// "Scan 2026-11-07", the name a new scan starts with.
    static func defaultName(on date: Date = Date()) -> String {
        ScanL10n.format("Scan %@", date.formatted(.iso8601.year().month().day()))
    }

    /// "Recognizing text · page 2 of 4", "Paused · 1 of 4 pages ready", or "Recognition paused on low battery" (Result A2).
    static func ocrTitle(done: Int, total: Int, paused: Bool, lowBattery: Bool = false) -> String {
        if paused && lowBattery { return ScanL10n.tr("Recognition paused on low battery") }
        if paused { return ScanL10n.format("Paused · %lld of %lld pages ready", done, total) }
        return ScanL10n.format("Recognizing text · page %lld of %lld", min(done + 1, max(total, 1)), max(total, 1))
    }

    /// The line under it.
    static func ocrNote(done: Int, lowBattery: Bool = false) -> String {
        if lowBattery {
            return done == 0
                ? ScanL10n.tr("Plug in to continue, or resume now.")
                : ScanL10n.format("%lld pages ready to search. Plug in to continue, or resume now.", done)
        }
        return done == 0 ? ScanL10n.tr("Keep reading or writing. Pages are ready one by one.")
            : ScanL10n.format("%lld pages ready to search. Keep reading or writing.", done)
    }

    /// The bar's fill, 0 to 1: half a page for the one being read.
    static func ocrFraction(done: Int, total: Int, paused: Bool) -> Double {
        guard total > 0 else { return 0 }
        return min(1, (Double(done) + (paused ? 0 : 0.5)) / Double(total))
    }

    /// A PDF reads as a scan when it has pages and none of them has text.
    static func looksScanned(pageTexts: [String]) -> Bool {
        !pageTexts.isEmpty && pageTexts.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

// MARK: - Pictures

/// Straightening, filters and edges, with Core Image and Vision.
enum ScanImaging {
    private static let context = CIContext(options: [.useSoftwareRenderer: false])

    /// The page's corners, when Vision finds a page in the photo.
    static func findEdges(_ photo: UIImage) -> ScanQuad? {
        guard let cg = photo.cgImage else { return nil }
        let request = VNDetectRectanglesRequest()
        request.maximumObservations = 1
        request.minimumConfidence = 0.6
        request.minimumAspectRatio = 0.3
        request.quadratureTolerance = 30
        request.minimumSize = 0.2
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
        guard let found = request.results?.first else { return nil }
        // Vision's origin is at the bottom left.
        let flip = { (p: CGPoint) in CGPoint(x: p.x, y: 1 - p.y) }
        return ScanQuad(points: [flip(found.topLeft), flip(found.topRight), flip(found.bottomRight), flip(found.bottomLeft)])
    }

    /// The finished page: straightened, filtered and turned. `maxSide`
    /// limits the long side, in pixels.
    static func render(_ page: ScanPage, maxSide: CGFloat = 2400) -> UIImage? {
        // Preserve detail when the selected rectangle occupies only a fraction of the photo.
        let size = page.source.size
        let crop = page.quad.outputSize(in: size)
        let ratio = max(size.width, size.height) / max(1, max(crop.width, crop.height))
        guard let cg = page.source.image(maxSide: maxSide * max(1, ratio))?.cgImage else { return nil }
        var image = CIImage(cgImage: cg)
        let w = image.extent.width, h = image.extent.height
        if !page.quad.isWhole {
            // Core Image's origin is at the bottom left.
            let p = page.quad.points.map { CIVector(x: $0.x * w, y: (1 - $0.y) * h) }
            let filter = CIFilter.perspectiveCorrection()
            filter.inputImage = image
            filter.topLeft = p[0].cgPoint
            filter.topRight = p[1].cgPoint
            filter.bottomRight = p[2].cgPoint
            filter.bottomLeft = p[3].cgPoint
            filter.crop = true
            if let out = filter.outputImage { image = out }
        }
        image = apply(page.filter, to: image)
        if page.turns != 0 {
            // A quarter turn clockwise is -90° in Core Image.
            image = image.transformed(by: CGAffineTransform(rotationAngle: -CGFloat(page.turns) * .pi / 2))
        }
        image = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
        let scale = min(1, maxSide / max(image.extent.width, image.extent.height))
        if scale < 1 { image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale)) }
        guard let out = context.createCGImage(image, from: image.extent.integral) else { return nil }
        return UIImage(cgImage: out)
    }

    static func apply(_ filter: ScanFilter, to image: CIImage) -> CIImage {
        switch filter {
        case .original:
            return image
        case .greyscale:
            let mono = CIFilter.colorControls()
            mono.inputImage = image
            mono.saturation = 0
            mono.contrast = 1.1
            return mono.outputImage ?? image
        case .blackAndWhite:
            let mono = CIFilter.colorControls()
            mono.inputImage = image
            mono.saturation = 0
            mono.contrast = 1.6
            mono.brightness = 0.08
            let threshold = CIFilter.colorThreshold()
            threshold.inputImage = mono.outputImage ?? image
            threshold.threshold = 0.55
            return threshold.outputImage ?? image
        }
    }

    /// A small picture for the page strip.
    static func thumbnail(_ page: ScanPage) -> UIImage? {
        render(page, maxSide: 360)
    }

    /// JPEG bytes of a finished page, as they go into the PDF.
    static func jpeg(_ image: UIImage) -> Data? {
        image.jpegData(compressionQuality: 0.72)
    }

    /// The photo drawn upright, so its pixels match `imageOrientation == .up`.
    static func upright(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale), format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)))
        }
    }
}

private extension CIVector {
    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

/// Filtering twenty pages should queue small renders, never decode twenty originals in parallel.
actor ScanPreviewRenderer {
    static let shared = ScanPreviewRenderer()

    func render(_ page: ScanPage, maxSide: CGFloat, stage: Bool = false) -> UIImage? {
        guard !Task.isCancelled else { return nil }
        return autoreleasepool {
            var copy = page
            if stage { copy.quad = .whole }
            return ScanImaging.render(copy, maxSide: maxSide)
        }
    }
}
