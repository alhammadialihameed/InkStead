// SPDX-License-Identifier: GPL-3.0-or-later

import CryptoKit
import Foundation

/// A temporary, device-only draft. Application Support survives process termination and
/// cache eviction. Neither library names nor note paths are stored in the draft.
@MainActor
final class ScanDraft {
    private struct Page: Codable {
        let id: UUID
        let size: CGSize
        let found: ScanQuad?
        let quad: ScanQuad
        let crop: ScanCropKind
        let turns: Int
        let filter: ScanFilter
    }

    private static let active = NSMapTable<NSString, ScanDraft>.strongToWeakObjects()
    let directory: URL
    private var pending: Task<Bool, Never>?

    init?(library: LibraryBackend, origin: ScanOrigin, root: URL?) {
        if let root {
            directory = root
        } else {
            guard let url = library.fileURL(for: "") else { return nil }
            let home = NSHomeDirectory() + "/"
            var path = url.standardizedFileURL.path(percentEncoded: false)
            if path.hasPrefix(home) { path.removeFirst(home.count) }
            // Never offer the contents of a notebook draft to a different notebook.
            if case .notebook(let id, _, _, _) = origin { path += "\u{0}" + id }
            let key = SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined()
            let base = URL.applicationSupportDirectory.appendingPathComponent("ScanRecovery", isDirectory: true)
            directory = base.appendingPathComponent(key, isDirectory: true)
        }
    }

    func claim() -> Bool {
        let key = directory.path as NSString
        if let owner = Self.active.object(forKey: key), owner !== self { return false }
        Self.active.setObject(self, forKey: key)
        return true
    }

    /// Keep writes in edit order. A successful save or explicit discard joins the same
    /// queue, so a late thumbnail or filter update cannot recreate a deleted draft.
    @discardableResult
    func write(_ pages: [ScanPage]) -> Task<Bool, Never> {
        let url = directory, previous = pending
        let task = Task.detached(priority: .userInitiated) {
            _ = await previous?.value
            do {
                if pages.isEmpty {
                    if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
                } else {
                    try Self.persist(pages, at: url)
                }
                return true
            } catch {
                return false
            }
        }
        pending = task
        return task
    }

    nonisolated private static func persist(_ pages: [ScanPage], at directory: URL) throws {
        let fm = FileManager.default
        var folder = directory
        try fm.createDirectory(at: folder, withIntermediateDirectories: true,
                               attributes: [.protectionKey: FileProtectionType.complete])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        var keep = Set<String>()
        let records = pages.map { page in
            Page(id: page.id, size: page.source.size, found: page.found, quad: page.quad,
                 crop: page.crop, turns: page.turns, filter: page.filter)
        }
        let manifest = try JSONEncoder().encode(records)
        let next = folder.appendingPathComponent("pending.json")
        // A termination between the JPEG write and the index update must not orphan the new page.
        try manifest.write(to: next, options: [.atomic, .completeFileProtection])
        for page in pages {
            let name = page.id.uuidString + ".jpg"
            keep.insert(name)
            let file = folder.appendingPathComponent(name)
            if !fm.fileExists(atPath: file.path) {
                guard case .encoded(let bytes, _) = page.source else { throw CocoaError(.fileWriteUnknown) }
                try bytes.write(to: file, options: [.atomic, .completeFileProtection])
            }
        }
        try manifest.write(to: folder.appendingPathComponent("pages.json"), options: [.atomic, .completeFileProtection])
        try fm.removeItem(at: next)
        // Only prune after the new order is durable. Undo can restore bytes from memory.
        for name in try fm.contentsOfDirectory(atPath: folder.path) where name.hasSuffix(".jpg") && !keep.contains(name) {
            try fm.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    func restore() async throws -> [ScanPage] {
        let folder = directory
        return try await Task.detached(priority: .userInitiated) {
            let manifest = folder.appendingPathComponent("pages.json")
            let pending = folder.appendingPathComponent("pending.json")
            let fm = FileManager.default
            let records: [Page]
            if fm.fileExists(atPath: pending.path),
               let next = try? JSONDecoder().decode([Page].self, from: Data(contentsOf: pending)),
               next.allSatisfy({ fm.fileExists(atPath: folder.appendingPathComponent($0.id.uuidString + ".jpg").path) }) {
                records = next
            } else if fm.fileExists(atPath: manifest.path) {
                records = try JSONDecoder().decode([Page].self, from: Data(contentsOf: manifest))
            } else {
                return []
            }
            return try records.map { item in
                guard item.quad.isConvex, item.found?.isConvex != false, (0..<4).contains(item.turns),
                      item.size.width > 0, item.size.height > 0 else { throw CocoaError(.fileReadCorruptFile) }
                let data = try Data(contentsOf: folder.appendingPathComponent(item.id.uuidString + ".jpg"), options: .mappedIfSafe)
                guard !data.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                return ScanPage(id: item.id, source: .encoded(data, item.size), found: item.found,
                                quad: item.quad, crop: item.crop, turns: item.turns, filter: item.filter)
            }
        }.value
    }
}
