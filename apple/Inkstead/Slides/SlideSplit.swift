// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Present a note without `---` lines (flow 3 `md-present`, the owner's kept rows): it splits into slides at its
/// level 1 headings, at its level 2 headings, or stays one scrolling slide. The split is made on a copy of the text
/// for the slide show; the note itself is not changed.
enum SlideSplit: String, CaseIterable, Identifiable {
    case h1, h2, whole
    var id: String { rawValue }

    /// The note already has slide breaks: a `---` line outside the properties at the top and outside code.
    static func hasBreaks(_ text: String) -> Bool {
        lines(text).contains { $0.isBreak }
    }

    /// The text with a `---` line before each heading of the chosen level after the first slide's start.
    static func split(_ text: String, at choice: SlideSplit) -> String {
        guard let level = choice.level else { return text }
        var out: [String] = []
        var sawContent = false
        for line in lines(text) {
            if line.isHeading(level), sawContent { out.append("---") }
            if line.inBody, !line.text.trimmingCharacters(in: .whitespaces).isEmpty { sawContent = true }
            out.append(line.text)
        }
        return out.joined(separator: "\n")
    }

    /// How many slides the choice makes.
    static func count(_ text: String, at choice: SlideSplit) -> Int {
        lines(split(text, at: choice)).filter(\.isBreak).count + 1
    }

    private var level: Int? {
        switch self {
        case .h1: 1
        case .h2: 2
        case .whole: nil
        }
    }

    private struct Line {
        let text: String
        /// Not in the properties at the top or in a code fence.
        let inBody: Bool

        var isBreak: Bool { inBody && text.trimmingCharacters(in: .whitespaces) == "---" }

        func isHeading(_ level: Int) -> Bool {
            inBody && text.hasPrefix(String(repeating: "#", count: level) + " ")
        }
    }

    private static func lines(_ text: String) -> [Line] {
        var result: [Line] = []
        var inFront = false
        var inFence = false
        for (index, raw) in text.components(separatedBy: "\n").enumerated() {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if index == 0, trimmed == "---" {
                inFront = true
                result.append(Line(text: raw, inBody: false))
                continue
            }
            if inFront {
                if trimmed == "---" || trimmed == "..." { inFront = false }
                result.append(Line(text: raw, inBody: false))
                continue
            }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inFence.toggle()
                result.append(Line(text: raw, inBody: false))
                continue
            }
            result.append(Line(text: raw, inBody: !inFence))
        }
        return result
    }
}

/// "How should this note split into slides?": the three ways, each with how many slides it makes.
struct SlideSplitSheet: View {
    let text: String
    let onStart: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var choice: SlideSplit = .h2

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    InkPicker(selection: $choice, kind: .inline) {
                        ForEach(SlideSplit.allCases) { option in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(keptMD: option.title)
                                Text(verbatim: detail(option))
                                    .font(.caption)
                                    .foregroundStyle(colors.onSurfaceMuted)
                            }
                            .tag(option)
                        }
                    } label: {
                        Text(keptMD: "How should this note split into slides?")
                    }
                    .accessibilityIdentifier("slides.split")
                } header: {
                    Text(keptMD: "It has no --- lines, which usually mark where a slide ends.")
                } footer: {
                    Text(keptMD: "To choose breaks yourself, add a line with --- where a slide should end.")
                }
            }
            .navigationTitle(Text(keptMD: "How should this note split into slides?"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton { dismiss() } label: { Text(k: "Cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton {
                        dismiss()
                        onStart(SlideSplit.split(text, at: choice))
                    } label: { Text(keptMD: "Start") }
                    .accessibilityIdentifier("slides.split.start")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            // The level that makes more than one slide, the second level first (as the design shows it chosen).
            if SlideSplit.count(text, at: .h2) > 1 { choice = .h2 } else if SlideSplit.count(text, at: .h1) > 1 { choice = .h1 } else { choice = .whole }
        }
    }

    private func detail(_ option: SlideSplit) -> String {
        if option == .whole { return KeptMarkdownL10n.tr("Whole note") }
        let count = SlideSplit.count(text, at: option)
        return count == 1 ? KeptMarkdownL10n.tr("1 slide") : KeptMarkdownL10n.format("%@ slides", L10n.number(count))
    }
}

private extension SlideSplit {
    var title: String {
        switch self {
        case .h1: "At level 1 headings"
        case .h2: "At level 2 headings"
        case .whole: "One scrolling slide"
        }
    }
}
