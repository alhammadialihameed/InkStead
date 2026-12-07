// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Flow 13: Share extension handoff between `InksteadShare` and the main `Inkstead` app.
// Compiled into both targets. The extension never accesses the library directly or fetches network data;
// it reads a lightweight folder/note catalog published by the main app (redacted when App Lock is active)
// and enqueues a `SharedInboxItem` into the App Group for the main app to execute once unlocked.

struct SharedFolderChoice: Codable, Equatable, Identifiable, Hashable {
    let path: String
    let title: String
    var id: String { path }
}

struct SharedNoteChoice: Codable, Equatable, Identifiable, Hashable {
    let path: String
    let title: String
    let folder: String
    var id: String { path }
}

struct SharedLibraryCatalog: Codable, Equatable {
    var folders: [SharedFolderChoice]
    var notes: [SharedNoteChoice]
    var isLocked: Bool
    var updatedAt: Date

    static let empty = SharedLibraryCatalog(
        folders: [
            SharedFolderChoice(path: "", title: "Library"),
            SharedFolderChoice(path: "Web", title: "Web"),
        ],
        notes: [],
        isLocked: false,
        updatedAt: .distantPast
    )

    private static let key = "share.libraryCatalog"

    @discardableResult
    static func save(
        _ catalog: SharedLibraryCatalog,
        to defaults: UserDefaults? = SharedWebPages.defaults
    ) -> Bool {
        guard let defaults, let data = try? JSONEncoder().encode(catalog) else { return false }
        defaults.set(data, forKey: key)
        return true
    }

    static func read(
        from defaults: UserDefaults? = SharedWebPages.defaults,
        source: GroupSettings.Source = .group(SharedWebPages.appGroup)
    ) -> SharedLibraryCatalog {
        guard let defaults,
              case .value(let raw) = GroupSettings.read(key, from: defaults, source: source),
              let data = raw as? Data,
              let decoded = try? JSONDecoder().decode(SharedLibraryCatalog.self, from: data) else {
            return .empty
        }
        return decoded
    }
}

/// One item handed from the Share Extension to the main app.
struct SharedInboxItem: Codable, Equatable, Identifiable {
    enum Content: Codable, Equatable {
        case webURL(String)
        case text(String)
        case file(relativePath: String, fileName: String)

        var summary: String {
            switch self {
            case .webURL(let url): return url
            case .text(let text):
                let first = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    .components(separatedBy: .newlines).first ?? ""
                return first.count > 80 ? String(first.prefix(79)) + "…" : first
            case .file(_, let fileName): return fileName
            }
        }
    }

    enum Destination: Codable, Equatable {
        case saveToFolder(String)
        /// `nil` asks the user to pick a note inside Inkstead (for example when App Lock hid note titles).
        case addToNote(String?)
    }

    let id: UUID
    let createdAt: Date
    let content: Content
    let destination: Destination

    init(id: UUID = UUID(), createdAt: Date = Date(), content: Content, destination: Destination) {
        self.id = id
        self.createdAt = createdAt
        self.content = content
        self.destination = destination
    }
}

/// App-group queue for `SharedInboxItem` values and staged shared files.
enum SharedInbox {
    private static let key = "share.inboxItems"
    static let maxAge: TimeInterval = 24 * 60 * 60
    static let maxItems = 30

    static var defaultContainerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedWebPages.appGroup)
    }

    /// Appends `item` to the app-group inbox queue. Returns `false` if the app group cannot be safely read.
    @discardableResult
    static func enqueue(
        _ item: SharedInboxItem,
        in defaults: UserDefaults? = SharedWebPages.defaults,
        source: GroupSettings.Source = .group(SharedWebPages.appGroup)
    ) -> Bool {
        guard let defaults else { return false }
        var list: [SharedInboxItem] = []
        switch GroupSettings.read(key, from: defaults, source: source) {
        case .value(let raw):
            if let data = raw as? Data, let decoded = try? JSONDecoder().decode([SharedInboxItem].self, from: data) {
                list = decoded
            }
        case .nothing:
            break
        case .cantTell:
            return false
        }
        list.append(item)
        let trimmed = Array(list.suffix(maxItems))
        guard let encoded = try? JSONEncoder().encode(trimmed) else { return false }
        defaults.set(encoded, forKey: key)
        return true
    }

    /// Reads and clears all non-stale queued items, oldest first.
    /// Does not clear when the app group cannot be read safely.
    static func takeAll(
        now: Date = Date(),
        from defaults: UserDefaults? = SharedWebPages.defaults,
        source: GroupSettings.Source = .group(SharedWebPages.appGroup)
    ) -> [SharedInboxItem] {
        guard let defaults,
              case .value(let raw) = GroupSettings.read(key, from: defaults, source: source),
              let data = raw as? Data,
              let list = try? JSONDecoder().decode([SharedInboxItem].self, from: data) else {
            return []
        }
        defaults.removeObject(forKey: key)
        return list.filter { now.timeIntervalSince($0.createdAt) < maxAge }
    }

    /// Copies a shared file into the App Group container so it remains readable after the extension exits.
    static func stageFile(
        from sourceURL: URL,
        containerURL: URL? = defaultContainerURL
    ) -> (relativePath: String, fileName: String)? {
        guard let containerURL else { return nil }
        let folderName = UUID().uuidString
        let fileName = sourceURL.lastPathComponent.isEmpty ? "SharedFile" : sourceURL.lastPathComponent
        let relativeDir = "SharedInbox/\(folderName)"
        let targetDir = containerURL.appendingPathComponent(relativeDir, isDirectory: true)
        let targetURL = targetDir.appendingPathComponent(fileName)
        let scoped = sourceURL.startAccessingSecurityScopedResource()
        defer { if scoped { sourceURL.stopAccessingSecurityScopedResource() } }
        do {
            try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: targetURL.path) {
                try FileManager.default.removeItem(at: targetURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: targetURL)
            return ("\(relativeDir)/\(fileName)", fileName)
        } catch {
            return nil
        }
    }

    static func stagedFileURL(for relativePath: String, containerURL: URL? = defaultContainerURL) -> URL? {
        guard let containerURL, !relativePath.contains("..") else { return nil }
        let url = containerURL.appendingPathComponent(relativePath)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func removeStagedFile(relativePath: String, containerURL: URL? = defaultContainerURL) {
        guard let containerURL, !relativePath.contains("..") else { return }
        let url = containerURL.appendingPathComponent(relativePath)
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
