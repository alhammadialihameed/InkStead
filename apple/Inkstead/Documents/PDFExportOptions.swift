// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import PDFKit

/// Export as PDF's Pages, password and file name (flow 4 `pdf-export`, the owner's kept rows). The core draws the
/// pages; these are applied to its file afterwards with PDFKit, so the original PDF is never touched.
enum PDFExportOptions {
    /// Which pages go into the file.
    enum Pages: String, CaseIterable, Identifiable {
        case all, chapter, withNotes, range
        var id: String { rawValue }
    }

    /// "1-5, 8, 10–12" (1-based, as people count pages) as 0-based indexes in order, without repeats; nil when a part
    /// can't be read or is outside 1…`count`.
    static func pages(fromRange text: String, count: Int) -> [Int]? {
        var result: [Int] = []
        let parts = text.split(whereSeparator: { $0 == "," || $0 == "،" || $0 == ";" })
        guard !parts.isEmpty else { return nil }
        for part in parts {
            let bounds = part.split(whereSeparator: { $0 == "-" || $0 == "–" || $0 == "—" })
                .map { $0.trimmingCharacters(in: .whitespaces) }
            let numbers = bounds.compactMap { Int($0) }
            guard numbers.count == bounds.count, (1...2).contains(numbers.count) else { return nil }
            let low = numbers[0], high = numbers.count == 2 ? numbers[1] : numbers[0]
            guard low >= 1, high <= count, low <= high else { return nil }
            for page in (low - 1)..<high where !result.contains(page) { result.append(page) }
        }
        return result
    }

    /// The chapter `page` is in: the top-level contents entry it falls under, to the next one. Nil without contents.
    /// `index` is the entry's place among the chapters.
    static func chapter(containing page: Int, starts: [Int], count: Int) -> (index: Int, range: Range<Int>)? {
        let sorted = Array(Set(starts.filter { $0 >= 0 && $0 < count })).sorted()
        guard let index = sorted.lastIndex(where: { $0 <= page }) else { return nil }
        let end = index + 1 < sorted.count ? sorted[index + 1] : count
        return (index, sorted[index]..<end)
    }

    /// The first pages of the PDF's top-level contents entries, with their titles.
    static func chapters(of pdf: PDFDocument) -> [(title: String, start: Int)] {
        guard let root = pdf.outlineRoot else { return [] }
        return (0..<root.numberOfChildren).compactMap { index in
            guard let item = root.child(at: index), let page = item.destination?.page else { return nil }
            return (item.label ?? "", pdf.index(for: page))
        }
    }

    /// Keeps only `keep` (0-based, PDF order) and writes the file again, locked with `password` when there is one.
    static func apply(to url: URL, keep: [Int]?, password: String?, expectedCount: Int) throws {
        guard keep != nil || !(password ?? "").isEmpty else { return }
        guard let document = PDFDocument(url: url) else { throw CocoaError(.fileReadCorruptFile) }
        if let keep, document.pageCount == expectedCount {
            let kept = Set(keep)
            for index in stride(from: document.pageCount - 1, through: 0, by: -1) where !kept.contains(index) {
                document.removePage(at: index)
            }
        }
        var options: [PDFDocumentWriteOption: Any] = [:]
        if let password, !password.isEmpty {
            options[.userPasswordOption] = password
            options[.ownerPasswordOption] = password
        }
        guard document.write(to: url, withOptions: options) else { throw CocoaError(.fileWriteUnknown) }
    }

    /// The file name with ".pdf" once, and none of the characters a file name can't have.
    static func fileName(_ typed: String, fallback: String) -> String {
        var name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: CharacterSet(charactersIn: "/\\:")).joined(separator: "-")
        if name.lowercased().hasSuffix(".pdf") { name = String(name.dropLast(4)).trimmingCharacters(in: .whitespaces) }
        return (name.isEmpty ? fallback : name) + ".pdf"
    }
}
