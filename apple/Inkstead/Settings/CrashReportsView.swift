// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The prompt on the next launch (PLT-14): "Inkstead quit unexpectedly last
/// time…" with View, Send, Not now and "Always send from now on". In safe
/// mode it says so too.
struct CrashPromptView: View {
    /// Settings › Crash reports › Preview the question (flow 8): the same
    /// question, whose buttons only close it. Nothing is sent or changed.
    var preview = false
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @State private var always = false
    @State private var viewing: String?
    @State private var reports: [CrashSummary] = []
    @Environment(\.inkColors) private var colors

    private var center: CrashCenter { CrashCenter.shared }

    var body: some View {
        NavigationStack {
            Group {
                if LumenExtras.isOn {
                    lumenBody
                } else {
                    classicList
                }
            }
            .navigationTitle(CL.tr("Inkstead quit unexpectedly"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if reports.isEmpty && !preview {
                    ToolbarItem(placement: .confirmationAction) {
                        InkBarButton(CL.tr("Close")) { center.closePrompt() }
                    }
                }
            }
            .navigationDestination(item: $viewing) { text in
                CrashReportText(text: text)
            }
        }
        .onAppear { reports = center.backend?.reports() ?? [] }
        .interactiveDismissDisabled(!preview)
    }

    private var privacyLine: String {
        DeviceName.isPad
            ? CL.tr("The report has no note content, no file names and nothing that identifies you or this iPad.")
            : CL.tr("The report has no note content, no file names and nothing that identifies you or this iPhone.")
    }

    private func viewReports() {
        viewing = reports.compactMap { try? center.backend?.view($0.id) }.joined(separator: "\n\n")
    }

    /// Lumen (LumenFlags.extras, board `crash`): the warning tile and the question at the top, safe mode as its own
    /// line, the switch on a card with what a report holds under it, then Send, View and Not now as full-width
    /// buttons. The same texts, switch and actions as the classic list; only the layout changes.
    private var lumenBody: some View {
        ScrollView {
            VStack(spacing: Tokens.Spacing.s4) {
                VStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(colors.danger)
                        .frame(width: 56, height: 56)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(colors.dangerContainer))
                        .accessibilityHidden(true)
                    if !reports.isEmpty || preview {
                        Text(verbatim: CL.tr("Inkstead quit unexpectedly last time. Send a report to help?"))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(colors.onSurface)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, Tokens.Spacing.s2)
                if center.safeModeShown && !preview {
                    Label(CL.tr("Inkstead crashed twice right after starting, so it opened in safe mode: tabs aren't restored, AI isn't loaded and sync is paused until the next start."), systemImage: "lifepreserver")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurface)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lumenCard(radius: Tokens.Radius.m, padding: Tokens.Spacing.s3)
                        .accessibilityIdentifier("crash.safeMode")
                }
                if !reports.isEmpty || preview {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        InkToggle(CL.tr("Always send from now on"), isOn: $always)
                            .padding(.horizontal, Tokens.Spacing.s4)
                            .frame(minHeight: 52)
                            .lumenCard(radius: Tokens.Radius.m, padding: nil)
                            .accessibilityIdentifier("crash.always")
                        Text(verbatim: privacyLine)
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .padding(.horizontal, Tokens.Spacing.s4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(spacing: Tokens.Spacing.s2) {
                        InkButton(variant: .primary) { if preview { dismiss() } else { send() } } label: {
                            Text(verbatim: CL.tr("Send")).frame(maxWidth: .infinity)
                        }
                        .accessibilityIdentifier("crash.send")
                        if !reports.isEmpty {
                            InkButton(variant: .secondary, action: viewReports) {
                                Text(verbatim: CL.tr("View")).frame(maxWidth: .infinity)
                            }
                            .accessibilityIdentifier("crash.view")
                        }
                        InkButton(variant: .quiet, role: .cancel) { if preview { dismiss() } else { center.closePrompt() } } label: {
                            Text(verbatim: CL.tr("Not now")).frame(maxWidth: .infinity)
                        }
                        .accessibilityIdentifier("crash.notNow")
                    }
                }
            }
            .padding(Tokens.Spacing.s4)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .lumenCanvas(.grouped)
    }

    private var classicList: some View {
            List {

                if center.safeModeShown && !preview {
                    Section {
                        Label(CL.tr("Inkstead crashed twice right after starting, so it opened in safe mode: tabs aren't restored, AI isn't loaded and sync is paused until the next start."), systemImage: "lifepreserver")
                            .accessibilityIdentifier("crash.safeMode")
                    }
                }
                if !reports.isEmpty || preview {
                    Section {
                        Text(verbatim: CL.tr("Inkstead quit unexpectedly last time. Send a report to help?"))
                        InkToggle(CL.tr("Always send from now on"), isOn: $always)
                            .accessibilityIdentifier("crash.always")
                    } footer: {
                        Text(verbatim: privacyLine)
                    }
                    Section {
                        if !reports.isEmpty {
                            InkButton(CL.tr("View"), variant: .quiet, action: viewReports)
                            .accessibilityIdentifier("crash.view")
                        }
                        InkButton(CL.tr("Send")) { if preview { dismiss() } else { send() } }
                            .accessibilityIdentifier("crash.send")
                        InkButton(CL.tr("Not now"), variant: .quiet, role: .cancel) { if preview { dismiss() } else { center.closePrompt() } }
                            .accessibilityIdentifier("crash.notNow")
                    }
                }
            }
    }

    private func send() {
        let answer = CrashPromptRules.answer(current: center.setting, send: true, alwaysTicked: always)
        center.setting = answer.setting
        center.closePrompt()
        CrashSending.sendAll(openURL: openURL)
    }
}

/// Sending every waiting report: to the server off the main thread, or into
/// the mail app.
@MainActor
enum CrashSending {
    static func sendAll(openURL: OpenURLAction) {
        let center = CrashCenter.shared
        guard let backend = center.backend else { return }
        let endpoint = center.endpoint
        if endpoint.kind == .email {
            let mails = backend.reports().compactMap { try? backend.email($0.id, to: endpoint) }
            guard let first = mails.first else { return }
            // One mail with every report; the mail app has it now, whether it
            // goes out is the person's call.
            let body = mails.map(\.body).joined(separator: "\n\n")
            let mail = CrashMail(to: first.to, subject: first.subject, body: body, mailtoURL: "")
            if let url = mailtoURL(mail) { openURL(url) }
            for report in backend.reports() { try? backend.delete(report.id) }
            return
        }
        Task.detached {
            _ = try? backend.sendAll(to: endpoint)
        }
    }

    static func mailtoURL(_ mail: CrashMail) -> URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = mail.to
        parts.queryItems = [URLQueryItem(name: "subject", value: mail.subject), URLQueryItem(name: "body", value: mail.body)]
        return parts.url
    }
}

/// A report as text, exactly what would be sent: English technical text,
/// left to right.
struct CrashReportText: View {
    let text: String

    var body: some View {
        // The text wraps, as the design's report block (flow 8, crash-report-view).
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: CL.tr("This is exactly what would be sent."))
                    .font(.footnote)
                    .foregroundStyle(.inkMuted)
                Text(verbatim: text)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("crash.reportText")
            }
            .padding()
        }
        .environment(\.layoutDirection, .leftToRight)
        .navigationTitle(CL.tr("Crash report"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Settings › Privacy: the crash reports row.
struct CrashSettingsRow: View {
    var body: some View {
        NavigationLink {
            CrashReportsSettingsView().settingsDone()
        } label: {
            // No leading icon, as the other rows of Privacy.
            HStack {
                SettingLabel(Text(verbatim: CL.tr("Crash reports")))
                Spacer()
                Text(verbatim: CrashCenter.shared.setting.title)
                    .foregroundStyle(.inkMuted)
            }
        }
        .accessibilityIdentifier("settings.crashReports")
    }
}

/// Whether and where reports go, and the reports kept on this iPad.
struct CrashReportsSettingsView: View {
    @Environment(\.openURL) private var openURL
    @State private var setting = CrashCenter.shared.setting
    @State private var endpoint = CrashCenter.shared.endpoint
    @State private var reports: [CrashSummary] = []
    @State private var viewing: String?
    @State private var confirmsDeleteAll = false
    @State private var previewsPrompt = false
    @Environment(\.inkColors) private var colors

    private var center: CrashCenter { CrashCenter.shared }

    var body: some View {
        List {
            Section {
                InkPicker(CL.tr("Crash reports"), selection: $setting, kind: .inline) {
                    ForEach(CrashSetting.allCases) { Text(verbatim: $0.title).tag($0) }
                }
                .labelsHidden()
                .accessibilityIdentifier("crash.setting")
                // Flow 8: the question as it shows after a crash.
                InkButton(CL.tr("Preview the question"), systemImage: "eye", variant: .quiet) { previewsPrompt = true }
                    .accessibilityIdentifier("crash.previewPrompt")
            } header: {
                Text(verbatim: CL.tr("When Inkstead crashes"))
            } footer: {
                Text(verbatim: CL.tr("A report holds the app version, device model, memory and where the crash happened. Never note content, file names or identifiers."))
            }
            Section {
                InkPicker(CL.tr("Send to"), selection: $endpoint.kind) {
                    ForEach(CrashEndpoint.Kind.allCases) { Text(verbatim: $0.title).tag($0) }
                }
                .accessibilityIdentifier("crash.endpoint")
                if endpoint.kind != .inkstead {
                    InkTextField(
                        Text(verbatim: endpoint.kind == .email ? CL.tr("Email address") : CL.tr("DSN, such as https://key@crash.example.org/1")),
                        text: $endpoint.address,
                        leftToRight: true
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(endpoint.kind == .email ? .emailAddress : .URL)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("crash.address")
                    if !endpoint.isValid {
                        Text(verbatim: CL.tr("That address doesn't look right.")).foregroundStyle(colors.danger)
                    }
                }
                if endpoint.kind == .inkstead, !CrashCore.hasBuiltInServer {
                    Text(verbatim: CL.tr("This build has no crash server. Choose email or your own server."))
                        .foregroundStyle(.inkMuted)
                }
            }
            Section {
                if reports.isEmpty {
                    // Flow 8 (crash-reports-empty): a check and the words.
                    Label {
                        Text(verbatim: DeviceName.isPad ? CL.tr("No crash reports on this iPad.") : CL.tr("No crash reports on this iPhone."))
                            .foregroundStyle(.inkMuted)
                    } icon: {
                        Image(systemName: "checkmark.circle")
                            .foregroundStyle(colors.success)
                    }
                }
                ForEach(reports) { report in
                    InkTapArea(inList: true) {
                        viewing = try? center.backend?.view(report.id)
                    } label: {
                        Text(verbatim: "\u{2066}\(report.title)\u{2069}").lineLimit(2)
                    }
                    .accessibilityIdentifier("crash.report")
                    .swipeActions {
                        InkBarButton(CL.tr("Delete"), role: .destructive) {
                            try? center.backend?.delete(report.id)
                            reload()
                        }
                    }
                }
                if !reports.isEmpty {
                    InkButton(CL.tr("Send"), variant: .quiet) {
                        CrashSending.sendAll(openURL: openURL)
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            reload()
                        }
                    }
                    // Asks first (flow 8, crash-delete).
                    InkButton(CL.tr("Delete all"), variant: .quietDanger, role: .destructive) {
                        confirmsDeleteAll = true
                    }
                    .accessibilityIdentifier("crash.deleteAll")
                }
            } header: {
                Text(verbatim: CL.tr("Saved reports"))
            }
            #if DEBUG
            // Developer builds: a deliberate crash, to see the report and the prompt.
            Section {
                InkButton(CL.tr("Crash in Swift"), variant: .quietDanger) { fatalError("deliberate test crash") }
                    .accessibilityIdentifier("crash.testSwift")
                if CrashCore.canPanic {
                    InkButton(CL.tr("Crash in the core"), variant: .quietDanger) { CrashCore.testPanic() }
                        .accessibilityIdentifier("crash.testRust")
                }
            } header: {
                Text(verbatim: CL.tr("Test a crash"))
            }
            #endif
        }
        .navigationTitle(CL.tr("Crash reports"))
        .navigationDestination(item: $viewing) { CrashReportText(text: $0).settingsDone() }
        .sheet(isPresented: $previewsPrompt) { CrashPromptView(preview: true).inkThemed() }
        .inkAlert(
            Text(verbatim: reports.count == 1 ? CL.tr("Delete 1 crash report?") : CL.tr("Delete \(reports.count) crash reports?")),
            isPresented: $confirmsDeleteAll,
            message: Text(verbatim: CL.tr("They are removed from this device. Reports already sent stay with whoever got them.")),
            actions: [
                InkAlertAction(Text(verbatim: L10n.tr("Cancel")), role: .cancel),
                InkAlertAction(Text(verbatim: CL.tr("Delete")), role: .destructive) {
                    try? center.backend?.deleteAll()
                    reload()
                },
            ]
        )
        .onAppear(perform: reload)
        .onChange(of: setting) { _, value in center.setting = value }
        .onChange(of: endpoint) { _, value in
            if value.isValid { center.endpoint = value }
        }
    }

    private func reload() {
        reports = center.backend?.reports() ?? []
    }
}
