// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Something to hand to the share sheet.
struct EditorShareItem: Identifiable {
    let id = UUID()
    var items: [Any]
}

/// Notebook info (flow 2, Writing): what the app knows about the notebook,
/// in two parts, Properties and Details, with its place in the library.
struct NotebookInfoPanel: View {
    let model: NotebookEditorModel

    @State private var info: NotebookInfo?
    @State private var cards: Int?

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text("Notebook info")
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            if let info {
                section("Properties") {
                    row("Folder", info.folder)
                    if let created = info.created { row("Created", Self.date(created)) }
                    if !info.paper.isEmpty { row("Paper", info.paper) }
                }
                section("Details") {
                    row("Pages", L10n.number(info.pages))
                    if let modified = info.modified { row("Modified", Self.date(modified)) }
                    if let size = info.sizeBytes {
                        row("Size", ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                    }
                    if model.hasAudio { row("Recordings", L10n.number(info.recordings)) }
                    if let cards { row("Cards made from it", L10n.number(cards)) }
                }
                if !info.path.isEmpty {
                    Text(verbatim: info.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(colors.onSurfaceMuted)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("info.path")
                }
            }
        }
        .padding(Tokens.Spacing.s4)
        // 320 wide in its popover, narrower where the window is (Slide Over is 320 itself).
        .frame(minWidth: 240, idealWidth: 320, maxWidth: 320, alignment: .leading)
        .background(colors.surfaceRaised)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notebookInfo")
        .task {
            model.flushSaves()
            info = model.notebookInfo()
            cards = await model.countCards()
        }
    }

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.bottom, Tokens.Spacing.s1)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func row(_ name: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
            Text(name)
                .foregroundStyle(colors.onSurfaceMuted)
            Spacer(minLength: Tokens.Spacing.s2)
            Text(verbatim: value)
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
        .frame(minHeight: 30)
        .overlay(alignment: .bottom) { Rectangle().fill(colors.surfaceSunken).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().locale(AppSettings.shared.locale))
    }
}
