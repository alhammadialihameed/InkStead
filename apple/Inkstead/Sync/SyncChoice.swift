// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// A way to sync, as "Choose how to sync" lists them (flow 7, Choose A4).
enum SyncWay: String, CaseIterable, Identifiable, Hashable {
    case inkstead, cloud, server, lan

    var id: String { rawValue }
}

/// The first run's last step, "Choose how to sync" (flow 7, Choose A4): the
/// four ways, the provider of the person's own cloud, and the one button
/// that names the choice. A way this build cannot offer is shown dimmed with
/// its reason and cannot be picked (the rule of flows 8 and 11).
struct SyncChoice: Equatable {
    /// The providers as chips, in the prototype's order; iCloud after them,
    /// as it only syncs between Apple devices.
    static let cloudChips: [CloudService] = [.googleDrive, .oneDrive, .dropbox, .iCloud]

    private(set) var way: SyncWay
    private(set) var cloud: CloudService
    /// The providers this build can connect (`CloudService.isConfigured`).
    private(set) var configured: Set<CloudService>

    /// Starts on the own cloud, as the prototype does, when a provider can
    /// be connected; else on the same Wi-Fi, which needs nothing.
    init(configured: Set<CloudService>) {
        self.configured = configured
        let firstCloud = Self.cloudChips.first(where: configured.contains)
        cloud = firstCloud ?? .googleDrive
        way = firstCloud == nil ? .lan : .cloud
    }

    /// The providers of this device's build.
    @MainActor
    static var current: SyncChoice {
        SyncChoice(configured: Set(CloudService.allCases.filter(\.isConfigured)))
    }

    /// The providers changed (iCloud was turned on or off in the Settings app). What was picked stays, unless it
    /// is the provider that went.
    mutating func update(configured: Set<CloudService>) {
        guard configured != self.configured else { return }
        self.configured = configured
        guard !configured.contains(cloud) else { return }
        let fresh = SyncChoice(configured: configured)
        cloud = fresh.cloud
        if way == .cloud { way = fresh.way }
    }

    func isAvailable(_ way: SyncWay) -> Bool {
        switch way {
        // The hosted service does not exist yet.
        case .inkstead: false
        case .cloud: !configured.isEmpty
        case .server, .lan: true
        }
    }

    func isAvailable(_ service: CloudService) -> Bool { configured.contains(service) }

    /// Why a way is dimmed; nil when it can be picked.
    func reason(_ way: SyncWay) -> String? {
        switch way {
        case .inkstead: L10n.tr("Not available yet")
        case .cloud where configured.isEmpty: L10n.tr("Not configured in this build")
        default: nil
        }
    }

    mutating func pick(_ way: SyncWay) {
        guard isAvailable(way) else { return }
        self.way = way
    }

    mutating func pick(_ service: CloudService) {
        guard isAvailable(service) else { return }
        way = .cloud
        cloud = service
    }

    /// The button names the choice: "Continue with Google Drive".
    var buttonTitle: String {
        switch way {
        case .inkstead: L10n.tr("Start 14 days free")
        case .cloud: L10n.tr("Continue with \(cloud.name)")
        case .server: L10n.tr("Connect a server")
        case .lan: L10n.tr("Use same Wi-Fi only")
        }
    }

    /// What the choice needs next: the provider's sign-in, the server
    /// address, or the device name, each with its "Turn on sync" button.
    var page: SettingsPage? {
        switch way {
        case .inkstead: nil
        case .cloud: .syncCloud(cloud)
        case .server: .syncServer
        case .lan: .syncLan
        }
    }
}
