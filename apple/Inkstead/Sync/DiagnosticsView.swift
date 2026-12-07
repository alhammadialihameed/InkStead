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
    @State private var notices: [SyncNoticeInfo] = []
    @State private var selectedNotice: SyncNoticeInfo?
    @State private var copiedNotices = false
    @State private var isClearingNotices = false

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

            recentNoticesSection

            Section {
                if let logURL {
                    ShareLink(item: logURL) {
                        Label("Export diagnostic log", systemImage: "square.and.arrow.up")
                    }
                }
            } footer: {
                Text("The log holds times, states, counts and error messages. No note names, text, device names or keys.")
            }
        }
        .navigationTitle(Text("Diagnostics"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: info) {
            let loaded = await store.syncNotices()
            notices = loaded
            logURL = DiagnosticLog.write(info, notices: loaded)
        }
        .sheet(item: $selectedNotice) { notice in
            SyncNoticeDetailSheet(notice: notice)
                .inkThemed()
        }
    }

    // MARK: Recent notices

    private var recentNoticesSection: some View {
        Section {
            if notices.isEmpty {
                Text("No recent sync notices.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("sync.diagnostics.notices.empty")
            } else {
                ForEach(notices) { notice in
                    InkTapArea(inList: true) {
                        selectedNotice = notice
                    } label: {
                        SyncNoticeRow(notice: notice)
                    }
                    .accessibilityIdentifier("sync.diagnostics.notice.\(notice.id)")
                }

                InkButton(variant: .quiet) {
                    UIPasteboard.general.string = SyncNoticeFormatting.plainText(notices)
                    copiedNotices = true
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        copiedNotices = false
                    }
                } label: {
                    Label(
                        copiedNotices ? LocalizedStringKey("Copied") : LocalizedStringKey("Copy notices"),
                        systemImage: copiedNotices ? "checkmark" : "doc.on.doc"
                    )
                }
                .accessibilityIdentifier("sync.diagnostics.notices.copy")

                InkTapArea(role: .destructive, inList: true) {
                    clearNotices()
                } label: {
                    HStack(spacing: Tokens.Spacing.s2) {
                        Label("Clear notices", systemImage: "trash")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(colors.danger)
                        Spacer()
                        if isClearingNotices { ProgressView() }
                    }
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .disabled(isClearingNotices)
                .accessibilityIdentifier("sync.diagnostics.notices.clear")
            }
        } header: {
            Text("Recent notices")
        } footer: {
            Text("Recent sync events and warnings from this device.")
        }
    }

    private func clearNotices() {
        guard !isClearingNotices else { return }
        Task {
            isClearingNotices = true
            defer { isClearingNotices = false }
            do {
                try await store.clearSyncNotices()
                notices = await store.syncNotices()
                logURL = DiagnosticLog.write(store.syncInfo, notices: notices)
            } catch {
                store.errorMessage = error.userMessage
            }
        }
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
        notices = await store.syncNotices()
        logURL = DiagnosticLog.write(store.syncInfo, notices: notices)
    }
}

private struct SyncNoticeRow: View {
    let notice: SyncNoticeInfo

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Image(systemName: notice.level.systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(notice.level.tint(colors))
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                    Text(verbatim: notice.level.label)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(notice.level.tint(colors))
                    Text(verbatim: notice.code)
                        .font(.caption.monospaced())
                        .foregroundStyle(colors.onSurfaceMuted)
                        .environment(\.layoutDirection, .leftToRight)
                    Spacer(minLength: Tokens.Spacing.s2)
                    Text(verbatim: SyncTime.relative(notice.timestamp))
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                Text(verbatim: notice.message)
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurface)
                if let detail = notice.detail, !detail.isEmpty {
                    Text(verbatim: detail)
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(wrappingAtLargeSizes: 2)
                }
            }
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.top, 4)
                .accessibilityHidden(true)
        }
        .padding(.vertical, Tokens.Spacing.s1)
        .accessibilityElement(children: .combine)
    }
}

private struct SyncNoticeDetailSheet: View {
    let notice: SyncNoticeInfo

    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    SyncFactRow(title: L10n.tr("Level"), value: notice.level.label)
                    SyncFactRow(title: L10n.tr("Code"), value: notice.code)
                    SyncFactRow(
                        title: L10n.tr("Time"),
                        value: notice.timestamp.formatted(
                            .dateTime.year().month(.abbreviated).day().hour().minute().locale(AppSettings.shared.locale)
                        )
                    )
                }
                Section {
                    Text(verbatim: notice.message)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurface)
                        .textSelection(.enabled)
                } header: {
                    Text("Message")
                }
                if let detail = notice.detail, !detail.isEmpty {
                    Section {
                        Text(verbatim: detail)
                            .font(.footnote.monospaced())
                            .foregroundStyle(colors.onSurfaceMuted)
                            .textSelection(.enabled)
                            .environment(\.layoutDirection, .leftToRight)
                    } header: {
                        Text("Details")
                    }
                }
                Section {
                    InkButton(variant: .secondary) {
                        UIPasteboard.general.string = SyncNoticeFormatting.plainText([notice])
                        copied = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            copied = false
                        }
                    } label: {
                        Label(
                            copied ? LocalizedStringKey("Copied") : LocalizedStringKey("Copy details"),
                            systemImage: copied ? "checkmark" : "doc.on.doc"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("sync.diagnostics.notice.copyDetail")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(Text("Sync notice"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Done") { dismiss() }
                        .accessibilityIdentifier("sync.diagnostics.notice.done")
                }
            }
        }
    }
}

extension SyncNoticeSeverity {
    var systemImage: String {
        switch self {
        case .info: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "exclamationmark.octagon.fill"
        }
    }

    var label: String {
        switch self {
        case .info: L10n.tr("Info")
        case .warning: L10n.tr("Warning")
        case .error: L10n.tr("Error")
        }
    }

    func tint(_ colors: Tokens.Color) -> Color {
        switch self {
        case .info: colors.accent
        case .warning: colors.warning
        case .error: colors.danger
        }
    }
}

/// Formats recent sync notices for copying and diagnostic export.
enum SyncNoticeFormatting {
    static func plainText(_ notices: [SyncNoticeInfo]) -> String {
        let iso = ISO8601DateFormatter()
        return notices.map { notice in
            var line = "[\(iso.string(from: notice.timestamp))] [\(notice.level.rawValue.uppercased())] \(notice.code): \(notice.message)"
            if let detail = notice.detail, !detail.isEmpty {
                line += "\n  \(detail)"
            }
            return line
        }.joined(separator: "\n")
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
    static func text(_ info: SyncInfo, notices: [SyncNoticeInfo] = [], now: Date = .now) -> String {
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
        if !notices.isEmpty {
            lines.append("recent notices: \(notices.count)")
            lines.append(SyncNoticeFormatting.plainText(notices))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func write(_ info: SyncInfo, notices: [SyncNoticeInfo] = []) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-diagnostics.txt")
        do {
            try text(info, notices: notices).write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
