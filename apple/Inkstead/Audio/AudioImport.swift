// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import Foundation

/// Getting a picked audio file into a notebook (AUD-06). M4A and AAC go to
/// the core as they are; other formats (MP3, WAV, FLAC, Opus, ...) become
/// AAC-LC in M4A with `AVAssetExportSession` first. The core refuses what it
/// can't take (too long, too large, protected), with its own message.
enum AudioImport {
    /// Kept as they are when they hold AAC-LC.
    static let passThrough: Set<String> = ["m4a", "aac", "mp4"]

    enum Failure: LocalizedError {
        case unreadable, protected, conversion(String?)

        var errorDescription: String? {
            switch self {
            case .unreadable: AudioL10n.tr("This file can't be read as audio.")
            case .protected: AudioL10n.tr("This file is copy protected and can't be imported.")
            case .conversion(let detail):
                detail.map { AudioL10n.format("The audio could not be converted: %@", $0) }
                    ?? AudioL10n.tr("The audio could not be converted.")
            }
        }
    }

    /// The title an import gets: the file name without its extension.
    static func title(for url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }

    /// Imports `url` into a notebook. Call it off the main thread.
    static func run(_ url: URL, notebookID: String, library: AudioLibraryBackend) async throws -> InkRecording {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("AudioImport-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let local = work.appendingPathComponent(url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: local)
        let title = title(for: url)
        let ext = local.pathExtension.lowercased()
        if passThrough.contains(ext) {
            let input = ext == "mp4" ? rename(local, ext: "m4a") : local
            do {
                return try library.importRecording(notebookID: notebookID, path: input.path, title: title)
            } catch {
                // Not AAC-LC (ALAC, HE-AAC, ...): convert and try once more.
                guard try await isConvertible(input) else { throw error }
            }
        }
        let converted = work.appendingPathComponent("converted.m4a")
        try await convert(local, to: converted)
        // The core reads the format from the content and keeps the file
        // name as `originalName`, so the converted audio goes in under the
        // name that was picked.
        let named = work.appendingPathComponent("named", isDirectory: true).appendingPathComponent(url.lastPathComponent)
        try FileManager.default.createDirectory(at: named.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: converted, to: named)
        return try library.importRecording(notebookID: notebookID, path: named.path, title: title)
    }

    private static func rename(_ url: URL, ext: String) -> URL {
        let next = url.deletingPathExtension().appendingPathExtension(ext)
        try? FileManager.default.moveItem(at: url, to: next)
        return next
    }

    private static func isConvertible(_ url: URL) async throws -> Bool {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        return !tracks.isEmpty
    }

    /// AAC-LC in M4A through `AVAssetExportSession`.
    static func convert(_ source: URL, to destination: URL) async throws {
        let asset = AVURLAsset(url: source)
        let (playable, protected) = try await asset.load(.isPlayable, .hasProtectedContent)
        if protected { throw Failure.protected }
        guard playable, !(try await asset.loadTracks(withMediaType: .audio)).isEmpty else { throw Failure.unreadable }
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw Failure.conversion(nil)
        }
        try? FileManager.default.removeItem(at: destination)
        do {
            try await session.export(to: destination, as: .m4a)
        } catch {
            throw Failure.conversion(error.localizedDescription)
        }
    }

    /// A copy of a recording named after its title, for the share sheet.
    static func exportCopy(of path: String, title: String) throws -> URL {
        let source = URL(fileURLWithPath: path)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("AudioExport", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let safe = title.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: ".")
        let target = folder.appendingPathComponent((safe.isEmpty ? "Recording" : safe) + "." + source.pathExtension)
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.copyItem(at: source, to: target)
        return target
    }
}
