// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

// "New content from <device>" (UI-20, live changes): when strokes from another
// device land on the page on screen, VoiceOver hears where they came from, at
// most once per 30 seconds and never once per stroke.

extension LibraryStore {
    /// Strokes from another device arrived on the open page.
    func announceNewContent(now: Date = .now) {
        guard UIAccessibility.isVoiceOverRunning, AppSettings.shared.announceRemoteChanges,
              AnnouncementPolicy.announcesRemote(last: Self.lastNewContent, now: now) else { return }
        Self.lastNewContent = now
        let info = syncInfo
        guard let backend, info.isEnabled, let id = info.lastChangeDevice else {
            Announcer.remoteContent(deviceName: nil)
            return
        }
        Task {
            let devices = await Task.detached(priority: .utility) { (try? backend.devices()) ?? [] }.value
            Announcer.remoteContent(deviceName: Self.deviceName(id, in: devices))
        }
    }

    /// The other device's name in the device list; nil for this device or
    /// one the list does not know.
    nonisolated static func deviceName(_ id: String, in devices: [SyncDevice]) -> String? {
        guard let device = devices.first(where: { $0.id == id && !$0.isThisDevice }) else { return nil }
        let name = device.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    @MainActor private static var lastNewContent: Date?
}
