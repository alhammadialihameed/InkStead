// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// App-side types for export and import (M8, SYN-21, SYN-22, ORG-15, ORG-16).
// They mirror the UniFFI records under their own names; only
// CoreAdapter+Exchange.swift converts.

enum ExportFormat: String, CaseIterable, Identifiable, Hashable {
    case pdf, png, markdown, zip
    var id: String { rawValue }

    /// What a library item of this kind can be exported as, in menu order.
    /// The same rule as the core's `export_formats`.
    static func formats(for kind: EntryKind) -> [ExportFormat] {
        switch kind {
        case .notebook: [.pdf, .png, .markdown]
        case .note: [.pdf, .markdown]
        case .folder: [.zip]
        case .file: []
        }
    }
}

enum ImportSource: Hashable {
    case inkstead, obsidian, folder, evernote, onenote
}

enum ImportIssueKind: Hashable {
    case unsafePath, encrypted, unreadable, appSettings, trash, unresolvedLink
    // From other note apps (ORG-19).
    case encryptedText, missingAttachment, unsupported, appLink
}

struct ImportIssue: Hashable, Identifiable {
    var kind: ImportIssueKind
    /// The entry in the source, or for a link the note it is in.
    var path: String
    /// For a link: its target as written.
    var detail: String
    var id: String { "\(kind)|\(path)|\(detail)" }
}

/// What an import brought in and what it left out (ORG-15 step 7).
struct ImportReport: Hashable, Identifiable {
    var source: ImportSource
    /// Item path of the new folder.
    var folder: String
    var notes: Int
    var notebooks: Int
    var files: Int
    var folders: Int
    var relinked: Int
    /// At most 200; `issueCount` counts them all.
    var issues: [ImportIssue]
    var issueCount: Int
    var unresolvedLinks: Int
    var plugins: [String]
    var id: String { folder }
}

/// Export and import of the M8 core. The library backend conforms when the
/// core has the API (and the stub always does). Calls can take long and run
/// off the main thread.
protocol ExchangeBackend: AnyObject {
    /// Writes the export into `destDir` and returns the files. `path` ""
    /// is the whole library.
    func export(_ path: String, as format: ExportFormat, to destDir: String, dpi: Int, withHistory: Bool) throws -> [String]
    /// Writes a password-encrypted library export and returns its `.zip.age`
    /// path. An empty password throws `Locked`.
    func exportEncryptedLibrary(to destDir: String, withHistory: Bool, password: String) throws -> String
    func importArchive(at zipPath: String, into parent: String) throws -> ImportReport
    /// Imports a passphrase-encrypted `.zip.age` archive into `parent`.
    func importEncryptedArchive(at zipPath: String, into parent: String, password: String) throws -> ImportReport
    func importFolder(at sourcePath: String, into parent: String) throws -> ImportReport
    /// An Evernote notebook (`.enex`) or a OneNote page saved as a web page
    /// (`.mht`) as a new folder of notes (ORG-19).
    func importAppExport(at path: String, into parent: String) throws -> ImportReport
}

/// Pure helpers for encrypted `.zip.age` and password-protected `.zip` archives.
enum EncryptedArchiveHelper {
    static func isEncryptedArchive(_ url: URL) -> Bool {
        url.lastPathComponent.lowercased().hasSuffix(".zip.age")
    }

    /// Detects a standard password-protected `.zip` archive by inspecting the
    /// general-purpose bit flag (bit 0) of its local file headers.
    static func isPasswordProtectedZip(_ url: URL) -> Bool {
        guard url.pathExtension.lowercased() == "zip",
              let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 4096), data.count >= 30 else { return false }
        return isPasswordProtectedZipData(data)
    }

    /// Pure header check on raw ZIP bytes (for unit tests and file inspection).
    static func isPasswordProtectedZipData(_ data: Data) -> Bool {
        let bytes = [UInt8](data)
        guard bytes.count >= 30 else { return false }
        // Local file header signature: 0x04034b50 ("PK\x03\x04").
        var offset = 0
        while offset + 30 <= bytes.count {
            guard bytes[offset] == 0x50, bytes[offset + 1] == 0x4B,
                  bytes[offset + 2] == 0x03, bytes[offset + 3] == 0x04 else {
                break
            }
            let flags = UInt16(bytes[offset + 6]) | (UInt16(bytes[offset + 7]) << 8)
            if (flags & 0x0001) != 0 { return true }
            let compressedSize = Int(UInt32(bytes[offset + 18])
                | (UInt32(bytes[offset + 19]) << 8)
                | (UInt32(bytes[offset + 20]) << 16)
                | (UInt32(bytes[offset + 21]) << 24))
            let nameLen = Int(UInt16(bytes[offset + 26]) | (UInt16(bytes[offset + 27]) << 8))
            let extraLen = Int(UInt16(bytes[offset + 28]) | (UInt16(bytes[offset + 29]) << 8))
            let next = offset + 30 + nameLen + extraLen + compressedSize
            guard next > offset else { break }
            offset = next
        }
        return false
    }

    enum ValidationError: Equatable {
        case empty
        case mismatch

        var message: String {
            switch self {
            case .empty: L10n.tr("Enter a password.")
            case .mismatch: L10n.tr("The passwords don't match.")
            }
        }
    }

    static func validate(password: String, confirmation: String) -> ValidationError? {
        if password.isEmpty { return .empty }
        if password != confirmation { return .mismatch }
        return nil
    }
}

// MARK: - Notebook export options (Flow 2 & Flow 13)

/// Output formats offered in the notebook export sheet (`2:e2-export`, `13:export*`).
enum NotebookExportFormat: String, CaseIterable, Identifiable, Hashable {
    case pdf
    case images
    case notebook

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pdf: CanvasL10n.tr("PDF")
        case .images: CanvasL10n.tr("Images (one PNG per page)")
        case .notebook: CanvasL10n.tr("Inkstead notebook")
        }
    }

    var buttonTitle: String {
        switch self {
        case .pdf: CanvasL10n.tr("Export PDF")
        case .images: CanvasL10n.tr("Export PNG images")
        case .notebook: CanvasL10n.tr("Export notebook")
        }
    }
}

/// Which pages to include in a PDF or PNG notebook export (`13:export`, `13:export-page`).
enum NotebookExportPageScope: String, CaseIterable, Identifiable, Hashable {
    case all
    case current
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: CanvasL10n.tr("All pages")
        case .current: CanvasL10n.tr("This page")
        case .custom: CanvasL10n.tr("Choose pages…")
        }
    }
}

/// Complete option set for the Flow 2 / Flow 13 notebook export sheet.
struct NotebookExportOptions: Equatable, Hashable {
    var format: NotebookExportFormat = .pdf
    var pageScope: NotebookExportPageScope = .all
    var pageRangeText: String = ""
    var includePageTemplate: Bool = true
    var includeLinksAndBookmarks: Bool = true
    var includeRecognizedText: Bool = true
    var includeHiddenLayers: Bool = false
    var includeTape: Bool = true
    var includeRecordings: Bool = true
    var includeNamedVersions: Bool = false
}

/// Parses human-entered 1-based page ranges such as `"1-3, 5"` into sorted, deduplicated 0-based indices.
enum NotebookPageRangeParser {
    enum RangeError: Equatable, Error {
        case empty
        case invalidSyntax
        case outOfBounds(Int, max: Int)
        case reversedRange(Int, Int)

        var message: String {
            switch self {
            case .empty:
                CanvasL10n.tr("Enter at least one page number, such as 1-3, 5.")
            case .invalidSyntax:
                CanvasL10n.tr("Use page numbers and ranges separated by commas, such as 1-3, 5.")
            case let .outOfBounds(page, max):
                CanvasL10n.tr("Page \(page) is outside 1–\(max).")
            case let .reversedRange(start, end):
                CanvasL10n.tr("Range \(start)-\(end) must start with the smaller page.")
            }
        }
    }

    static func parse(_ text: String, pageCount: Int) -> Result<[Int], RangeError> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.empty) }
        guard pageCount > 0 else { return .failure(.outOfBounds(1, max: 0)) }

        var indices = Set<Int>()
        let parts = trimmed.split(separator: ",", omittingEmptySubsequences: false)
        for rawPart in parts {
            let token = rawPart.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { return .failure(.invalidSyntax) }
            if token.contains("-") || token.contains("–") {
                let normalized = token.replacingOccurrences(of: "–", with: "-")
                let bounds = normalized.split(separator: "-", omittingEmptySubsequences: false)
                guard bounds.count == 2,
                      let start = Int(bounds[0].trimmingCharacters(in: .whitespaces)),
                      let end = Int(bounds[1].trimmingCharacters(in: .whitespaces)) else {
                    return .failure(.invalidSyntax)
                }
                guard start >= 1, start <= pageCount else { return .failure(.outOfBounds(start, max: pageCount)) }
                guard end >= 1, end <= pageCount else { return .failure(.outOfBounds(end, max: pageCount)) }
                guard start <= end else { return .failure(.reversedRange(start, end)) }
                for page in start...end { indices.insert(page - 1) }
            } else {
                guard let single = Int(token) else { return .failure(.invalidSyntax) }
                guard single >= 1, single <= pageCount else { return .failure(.outOfBounds(single, max: pageCount)) }
                indices.insert(single - 1)
            }
        }
        return .success(indices.sorted())
    }

    /// Formats 0-based indices back into a compact 1-based range string like `"1-3, 5"`.
    static func format(_ zeroBasedIndices: [Int]) -> String {
        let sorted = Array(Set(zeroBasedIndices.filter { $0 >= 0 })).sorted()
        guard !sorted.isEmpty else { return "" }
        var ranges: [String] = []
        var start = sorted[0]
        var end = sorted[0]
        for value in sorted.dropFirst() {
            if value == end + 1 {
                end = value
            } else {
                ranges.append(start == end ? "\(start + 1)" : "\(start + 1)-\(end + 1)")
                start = value
                end = value
            }
        }
        ranges.append(start == end ? "\(start + 1)" : "\(start + 1)-\(end + 1)")
        return ranges.joined(separator: ", ")
    }
}

/// Pure file-size estimator for the notebook export sheet's button area (`13:export*`).
enum NotebookExportSizeEstimator {
    static func estimateBytes(
        options: NotebookExportOptions,
        selectedPageCount: Int,
        totalPageCount: Int,
        visibleLayerCount: Int,
        hiddenLayerCount: Int,
        strokeCount: Int,
        recordingBytes: Int64,
        namedVersionCount: Int
    ) -> Int64 {
        let pages = Int64(max(1, options.format == .notebook ? totalPageCount : selectedPageCount))
        let strokesPerPage = Int64(max(8, strokeCount / max(1, totalPageCount)))
        let activeLayers = Int64(max(1, visibleLayerCount + (options.includeHiddenLayers ? hiddenLayerCount : 0)))

        switch options.format {
        case .pdf:
            var bytes: Int64 = 12_000 // PDF header + font/catalog overhead
            let perPageInk = strokesPerPage * 420 * activeLayers / max(1, Int64(visibleLayerCount))
            bytes += pages * (18_000 + perPageInk)
            if options.includePageTemplate { bytes += pages * 9_500 }
            if options.includeLinksAndBookmarks { bytes += 2_048 + pages * 380 }
            if options.includeRecognizedText { bytes += pages * 4_200 }
            if options.includeHiddenLayers && hiddenLayerCount > 0 { bytes += pages * Int64(hiddenLayerCount) * 14_000 }
            if options.includeTape { bytes += pages * 3_200 }
            return bytes

        case .images:
            // One high-resolution PNG per chosen page.
            var perPage: Int64 = 185_000 + strokesPerPage * 650
            if options.includePageTemplate { perPage += 48_000 }
            if options.includeHiddenLayers && hiddenLayerCount > 0 { perPage += Int64(hiddenLayerCount) * 32_000 }
            if options.includeTape { perPage += 16_000 }
            return pages * perPage

        case .notebook:
            // `.ink` archive with all pages, metadata, and optional audio / named versions.
            var bytes: Int64 = 8_192 + pages * (14_000 + strokesPerPage * 360)
            if options.includeRecordings { bytes += max(0, recordingBytes) }
            if options.includeNamedVersions { bytes += Int64(max(0, namedVersionCount)) * 45_000 }
            return bytes
        }
    }

    static func formattedSize(bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: max(1_024, bytes))
    }
}
