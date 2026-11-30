// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Settings › Sync and devices › Diagnostics (SYN-12 step 3): a connection
/// test, what is known about the connection, and a log to share that holds
/// no content, names or keys.
struct DiagnosticsView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var test: TestState = .idle
    @State private var logURL: URL?
    @State private var shareAnchor = ShareAnchor()

    enum TestState: Equatable {
        case idle, running
        case passed
        case failed(String)
    }

    var body: some View {
        let info = store.syncInfo
        List {
            Section {
                InkButton(variant: .quiet) {
                    Task { await runTest() }
                } label: {
                    HStack {
                        Label(test == .idle ? LocalizedStringKey("Test the connection") : LocalizedStringKey("Test again"), systemImage: "network")
                        Spacer()
                        if test == .running { ProgressView() }
                    }
                }
                .disabled(test == .running || !info.isEnabled)
                switch test {
                case .idle, .running:
                    EmptyView()
                case .passed:
                    Label {
                        Text("Connected. The server answers and everything is in step.")
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(colors.accent)
                    }
                case .failed(let message):
                    Label {
                        Text(verbatim: message)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(colors.danger)
                    }
                }
            }

            Section {
                SyncFactRow(title: L10n.tr("Status"), value: info.health.title)
                SyncFactRow(title: L10n.tr("Server"), value: info.server ?? L10n.tr("None"))
                SyncFactRow(title: L10n.tr("Last sync"), value: SyncTime.relative(info.lastSynced))
                SyncFactRow(title: L10n.tr("Waiting to send"), value: DiagnosticFacts.waiting(info.pending))
                SyncFactRow(title: L10n.tr("Devices"), value: "\(info.deviceCount)")
                SyncFactRow(title: L10n.tr("Last error"), value: info.message ?? L10n.tr("None"))
            } header: {
                Text("Connection")
            }

            Section {
                SyncFactRow(title: L10n.tr("App"), value: AppInfo.version)
                SyncFactRow(title: L10n.tr("Core"), value: CoreBridge.version())
                SyncFactRow(title: L10n.tr("Platform"), value: "\(SyncIdentity.platform) \(UIDevice.current.systemVersion)")
            } header: {
                Text("This device")
            }

            Section {
                if let logURL {
                    InkButton(variant: .quiet) { shareAnchor.share(.file(logURL)) } label: {
                        Label("Export diagnostic log", systemImage: "square.and.arrow.up")
                    }
                    .shareAnchor(shareAnchor)
                }
            } footer: {
                Text("The log holds times, states, counts and error messages. No note names, text, device names or keys.")
            }
        }
        .navigationTitle(Text("Diagnostics"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: info) { logURL = DiagnosticLog.write(info) }
    }

    /// Asks the core to sync now and waits up to 10 s for an answer.
    private func runTest() async {
        guard let backend = store.backend else { return }
        test = .running
        _ = backend
        store.syncNow()
        for _ in 0..<40 {
            try? await Task.sleep(for: .milliseconds(250))
            store.refreshSyncStatus()
            let info = store.syncInfo
            switch info.phase {
            case .online where info.pending == 0:
                test = .passed
                return
            case .error:
                test = .failed(info.message ?? L10n.tr("The server did not accept the connection."))
                return
            case .off, .connecting, .offline, .online:
                continue
            }
        }
        test = .failed(DiagnosticFacts.noAnswer)
    }
}

/// The words of Diagnostics (flow 7, `diagnostics`, `diagnostics-failed`).
enum DiagnosticFacts {
    /// "Nothing" or "3 changes", as the status details say it.
    static func waiting(_ pending: Int) -> String {
        pending == 0 ? L10n.tr("Nothing") : L10n.tr("\(pending) changes")
    }

    /// The test's answer when the server stays quiet: what it may mean too.
    static var noAnswer: String {
        L10n.tr("No answer from the server within 10 seconds. It may be down or out of reach from this network.")
    }
}

/// The text of the diagnostic log. Only times, states and counts; never
/// note names, text, device names or keys (SYN-12 "Done when").
enum DiagnosticLog {
    static func text(_ info: SyncInfo, now: Date = .now) -> String {
        let iso = ISO8601DateFormatter()
        var lines = [
            "Inkstead diagnostic log",
            "written: \(iso.string(from: now))",
            "app: \(AppInfo.version)",
            "core: \(CoreBridge.version())",
            "platform: \(SyncIdentity.platform)",
            "state: \(info.phase.rawValue)",
            "server set: \(info.server == nil ? "no" : "yes")",
            "pending: \(info.pending)",
            "devices: \(info.deviceCount)",
            "last synced: \(info.lastSynced.map { iso.string(from: $0) } ?? "never")",
        ]
        if let message = info.message {
            lines.append("error: \(message)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func write(_ info: SyncInfo) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-diagnostics.txt")
        do {
            try text(info).write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
