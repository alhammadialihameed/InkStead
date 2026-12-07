// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import SwiftUI

/// One library item measured by disk size for "Largest items" (Flow 13).
struct StorageItem: Identifiable, Equatable, Sendable {
    let id: String
    let path: String
    let title: String
    let kind: EntryKind
    let bytes: Int64
}

/// Real on-disk storage breakdown shown in the "Free up space" sheet.
struct StorageSnapshot: Equatable, Sendable {
    var cacheBytes: Int64 = 0
    var libraryBytes: Int64 = 0
    var availableDeviceBytes: Int64?
    var largestItems: [StorageItem] = []

    static func formatted(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(bytes, 0), countStyle: .file)
    }
}

/// Measures Inkstead's regenerable cache and largest library items on disk.
/// Clearing cache strictly refuses to touch any directory that overlaps the user's library.
enum StorageInspector {
    /// Regenerable app cache locations (never user library notes).
    static func defaultCacheDirectories() -> [URL] {
        var dirs: [URL] = []
        if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            dirs.append(caches)
        }
        dirs.append(FileManager.default.temporaryDirectory)
        return dirs
    }

    static func size(at url: URL) -> Int64 {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .totalFileAllocatedSizeKey])
            return Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
        }
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey]),
                  values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        return total
    }

    static func availableDeviceSpace(at url: URL) -> Int64? {
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        if let important = values?.volumeAvailableCapacityForImportantUsage { return important }
        if let regular = values?.volumeAvailableCapacity { return Int64(regular) }
        return nil
    }

    /// Scans the cache roots and library entries to compute a real `StorageSnapshot`.
    static func scan(
        libraryRoot: URL?,
        cacheRoots: [URL] = defaultCacheDirectories(),
        entries: [LibraryEntry],
        limit: Int = 20
    ) -> StorageSnapshot {
        let safeCacheRoots = cacheRoots.filter { !overlaps($0, libraryRoot) }
        let cacheBytes = safeCacheRoots.reduce(Int64(0)) { $0 + size(at: $1) }
        let libraryBytes = libraryRoot.map(size(at:)) ?? 0
        let available = (libraryRoot ?? safeCacheRoots.first).flatMap(availableDeviceSpace(at:))

        var measured: [StorageItem] = []
        if let libraryRoot {
            for entry in entries where entry.kind != .folder {
                let itemURL = libraryRoot.appendingPathComponent(entry.path)
                let bytes = size(at: itemURL)
                measured.append(StorageItem(
                    id: entry.path,
                    path: entry.path,
                    title: entry.name,
                    kind: entry.kind,
                    bytes: bytes
                ))
            }
        }
        measured.sort {
            if $0.bytes != $1.bytes { return $0.bytes > $1.bytes }
            return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
        return StorageSnapshot(
            cacheBytes: cacheBytes,
            libraryBytes: libraryBytes,
            availableDeviceBytes: available,
            largestItems: Array(measured.prefix(max(limit, 1)))
        )
    }

    /// Removes files inside `roots` while guaranteeing `excludingLibraryRoot` is never touched.
    /// Returns the approximate number of bytes freed.
    @discardableResult
    static func clearCache(in roots: [URL] = defaultCacheDirectories(), excludingLibraryRoot: URL?) -> Int64 {
        let fm = FileManager.default
        var freed: Int64 = 0
        for root in roots {
            guard !overlaps(root, excludingLibraryRoot) else { continue }
            guard let children = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { continue }
            for child in children {
                guard !overlaps(child, excludingLibraryRoot) else { continue }
                let bytes = size(at: child)
                if (try? fm.removeItem(at: child)) != nil {
                    freed += bytes
                }
            }
        }
        return freed
    }

    /// True if `a` and `b` are the same path or one is an ancestor of the other.
    static func overlaps(_ a: URL, _ b: URL?) -> Bool {
        guard let b else { return false }
        let pathA = a.standardizedFileURL.resolvingSymlinksInPath().path
        let pathB = b.standardizedFileURL.resolvingSymlinksInPath().path
        if pathA == pathB { return true }
        return pathA.hasPrefix(pathB + "/") || pathB.hasPrefix(pathA + "/")
    }

    /// Collects all non-folder library entries recursively from `backend`.
    static func collectEntries(from backend: LibraryBackend, folder: String = "") -> [LibraryEntry] {
        guard let list = try? backend.listFolder(folder, sort: SortSpec()) else { return [] }
        var result: [LibraryEntry] = []
        for entry in list {
            if entry.kind == .folder {
                result.append(contentsOf: collectEntries(from: backend, folder: entry.path))
            } else {
                result.append(entry)
            }
        }
        return result
    }
}

/// "Free up space" sheet (Flow 13): shows Inkstead's cache (with safe clear) and Largest items.
struct StorageSheet: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    @State private var snapshot = StorageSnapshot()
    @State private var isLoading = true
    @State private var clearedMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if let available = snapshot.availableDeviceBytes {
                    Section {
                        HStack {
                            Text("Available on device")
                            Spacer()
                            Text(verbatim: StorageSnapshot.formatted(available))
                                .foregroundStyle(colors.onSurfaceMuted)
                                .monospacedDigit()
                        }
                        HStack {
                            Text("Library size")
                            Spacer()
                            Text(verbatim: StorageSnapshot.formatted(snapshot.libraryBytes))
                                .foregroundStyle(colors.onSurfaceMuted)
                                .monospacedDigit()
                        }
                    }
                }

                Section {
                    HStack {
                        Label {
                            Text("Inkstead's cache")
                        } icon: {
                            Image(systemName: "internaldrive")
                                .foregroundStyle(colors.accent)
                        }
                        Spacer()
                        Text(verbatim: StorageSnapshot.formatted(snapshot.cacheBytes))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .monospacedDigit()
                    }
                    .accessibilityIdentifier("storage.cacheSize")

                    InkButton(variant: .secondary) {
                        clearCache()
                    } label: {
                        Text("Clear cache")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(snapshot.cacheBytes == 0 || isLoading)
                    .accessibilityIdentifier("storage.clearCache")

                    if let clearedMessage {
                        Text(verbatim: clearedMessage)
                            .font(.footnote)
                            .foregroundStyle(colors.accent)
                            .accessibilityIdentifier("storage.clearedMessage")
                    }
                } footer: {
                    Text("Clears temporary exports and thumbnails. Your notes and notebooks are never deleted.")
                }

                Section {
                    if isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else if snapshot.largestItems.isEmpty {
                        Text("No items in your library yet.")
                            .foregroundStyle(colors.onSurfaceMuted)
                    } else {
                        ForEach(snapshot.largestItems) { item in
                            HStack(spacing: Tokens.Spacing.s3) {
                                InkTapArea(inList: true) {
                                    dismiss()
                                    store.open(path: item.path)
                                } label: {
                                    HStack(spacing: Tokens.Spacing.s3) {
                                        Image(systemName: icon(for: item.kind))
                                            .foregroundStyle(colors.accent)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(verbatim: item.title)
                                                .foregroundStyle(colors.onSurface)
                                                .lineLimit(1)
                                            Text(verbatim: StorageSnapshot.formatted(item.bytes))
                                                .font(.caption)
                                                .foregroundStyle(colors.onSurfaceMuted)
                                                .monospacedDigit()
                                        }
                                        Spacer()
                                    }
                                }
                                InkIconButton(Text("Move to Trash"), systemImage: "trash", role: .destructive) {
                                    trashItem(item)
                                }
                                .accessibilityIdentifier("storage.trash.\(item.id)")
                            }
                            .accessibilityIdentifier("storage.item")
                        }
                    }
                } header: {
                    Text("Largest items")
                }

                Section {
                    InkButton(variant: .quiet) {
                        dismiss()
                        store.sectionRequest = .trash
                    } label: {
                        Label("Open Trash", systemImage: "trash")
                    }
                    .accessibilityIdentifier("storage.openTrash")
                }
            }
            .navigationTitle("Free up space")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SheetCloseButton { dismiss() }
                }
            }
            .task { await reload() }
        }
    }

    private func icon(for kind: EntryKind) -> String {
        switch kind {
        case .folder: "folder"
        case .note: "doc.text"
        case .notebook: "book.closed"
        case .file: "doc"
        }
    }

    private func reload() async {
        isLoading = true
        let root = LibraryStore.openLibraryURL
        let entries: [LibraryEntry] = if let backend = store.backend {
            await Task.detached(priority: .userInitiated) {
                StorageInspector.collectEntries(from: backend)
            }.value
        } else {
            []
        }
        let scanned = await Task.detached(priority: .userInitiated) {
            StorageInspector.scan(libraryRoot: root, entries: entries)
        }.value
        snapshot = scanned
        isLoading = false
    }

    private func clearCache() {
        let root = LibraryStore.openLibraryURL
        Task {
            let freed = await Task.detached(priority: .userInitiated) {
                StorageInspector.clearCache(excludingLibraryRoot: root)
            }.value
            clearedMessage = L10n.tr("Freed \(StorageSnapshot.formatted(freed))")
            await reload()
        }
    }

    private func trashItem(_ item: StorageItem) {
        guard let backend = store.backend, let entry = try? backend.item(item.path) else { return }
        store.trash(entry)
        Task { await reload() }
    }
}
