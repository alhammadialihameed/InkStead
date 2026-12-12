// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Debug builds, `-lumen.ai.fixtures`: the Ask layout with an invented question and answer, for the review pictures
/// and the UI tests; `-lumen.ai.fixtures.summary`, `.send` and `.views`: the summary, the sheet that asks before
/// sending, and a note's view. Nothing is asked: no AI service, no engine, no network and no key are involved; the
/// text is made up here and holds no one's notes. A Release build never shows it (TestSwitches).
struct LumenAIFixtureHost: ViewModifier {
    enum Screen { case ask, summary, send, views }

    @State private var screen: Screen? = TestSwitches.has("-lumen.ai.fixtures.summary") ? .summary
        : TestSwitches.has("-lumen.ai.fixtures.send") ? .send
        : TestSwitches.has("-lumen.ai.fixtures.views") ? .views
        : TestSwitches.has("-lumen.ai.fixtures") ? .ask : nil

    func body(content: Content) -> some View {
        #if DEBUG
        content.fullScreenCover(isPresented: Binding(get: { screen != nil }, set: { if !$0 { screen = nil } })) {
            Group {
                switch screen {
                case .summary: LumenAISummaryFixture { screen = nil }
                case .send: LumenAISendFixture { screen = nil }
                case .views: LumenAIViewFixture { screen = nil }
                case .ask, nil: LumenAIFixtureView { screen = nil }
                }
            }
            .inkThemed()
        }
        #else
        content
        #endif
    }
}

#if DEBUG
/// The Ask sheet's parts (the engine's badge, a question, the answer with its source numbers and cards) with
/// invented text.
struct LumenAIFixtureView: View {
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors

    static let engine = AIEngineInfo(engine: "local", name: "On-device model", baseURL: "", model: "",
                                            external: false, contextTokens: 8192)

    private static let sources = [
        AIPassage(id: "f1", n: 1, path: "Fixtures/Lab plan.md", kind: .note,
                  anchor: AIAnchor(kind: .line, line: 3, link: "Lab plan"), label: "Lab plan",
                  text: "The report is due on Friday at 9:00.", tokens: 12, included: true),
        AIPassage(id: "f2", n: 2, path: "Fixtures/Pendulum.md", kind: .note,
                  anchor: AIAnchor(kind: .line, line: 7, link: "Pendulum"), label: "Pendulum",
                  text: "Measure each length three times and keep the table.", tokens: 14, included: true),
    ]

    static let outcome = AIOutcome(
        text: "The lab report is due on Friday at 9:00 [1]. Bring the table of measured lengths [2].",
        parts: [
            AIPart(text: "The lab report is due on Friday at 9:00.", style: .paragraph, refs: [1]),
            AIPart(text: "Bring the table of measured lengths.", style: .bullet, refs: [2]),
        ],
        sources: sources, engine: engine
    )

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                    AIEngineBadge(engine: Self.engine, config: AIEngineConfig(engine: .local, name: "On-device model"))
                    AIAskEntryView(question: "When is the lab report due?", external: false, failure: nil,
                                   outcome: Self.outcome, running: false, streamed: "", onOpen: { _ in })
                    AIAskEntryView(question: "What did the guest lecturer say about chaos?", external: false, failure: nil,
                                   outcome: AIOutcome(text: "", parts: [], sources: [], notFound: true, engine: Self.engine),
                                   running: false, streamed: "", onOpen: { _ in })
                }
                .padding(Tokens.Spacing.s4)
            }
            .background(colors.surface)
            .navigationTitle(Text(ai: "Ask"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(action: onClose) { Text(ai: "Close") }
                }
            }
        }
        .accessibilityIdentifier("ai.fixtures")
    }
}

/// The summary sheet's parts with an invented summary: the engine's badge, the format, the summary on its card with
/// the AI mark, and the buttons under it.
struct LumenAISummaryFixture: View {
    let onClose: () -> Void

    @State private var format = AISummaryFormat.keyPoints
    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    AIEngineBadge(engine: LumenAIFixtureView.engine, config: AIEngineConfig(engine: .local, name: "On-device model"))
                    InkSegmentedControl(Text(ai: "Format"), selection: $format,
                        segments: AISummaryFormat.allCases.map { InkSegment($0, Text(verbatim: $0.title)) })
                    LumenAIMadeCard { AIAnswerView(outcome: LumenAIFixtureView.outcome, onOpen: { _ in }) }
                }
                .padding(Tokens.Spacing.s6)
            }
            .background(colors.surfaceGrouped)
            .navigationTitle(Text(ai: "Summary"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(action: onClose) { Text(ai: "Close") }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: Tokens.Spacing.s2) {
                    InkButton(variant: .secondary) {} label: { Text(ai: "Copy") }
                    Spacer()
                    InkButton(variant: .secondary) {} label: { Text(ai: "Insert as new note") }
                    InkButton(variant: .primary) {} label: { Text(ai: "Insert") }
                }
                .padding(.horizontal, Tokens.Spacing.s6)
                .padding(.vertical, Tokens.Spacing.s3)
                .background(colors.surfaceGrouped)
            }
        }
        .accessibilityIdentifier("ai.fixtures")
    }
}

/// The sheet that asks before anything leaves the device, as it is, on an invented plan: an engine of one's own
/// and three made-up passages, one left out.
struct LumenAISendFixture: View {
    let onClose: () -> Void

    @State private var plan = LumenAIFixturePlan()

    var body: some View {
        AIConsentSheet(plan: plan, localAvailable: false, onSend: onClose, onLocal: onClose, onCancel: onClose)
            .accessibilityIdentifier("ai.fixtures")
    }
}

/// An invented plan for the fixture: nothing is gathered and nothing is sent.
final class LumenAIFixturePlan: AIPlanBackend {
    let engine = AIEngineInfo(engine: "openai", name: "Your server", baseURL: "studio.example/v1", model: "",
                              external: true, contextTokens: 8192)
    var needsConsent: Bool { true }
    private(set) var passages = [
        AIPassage(id: "f1", n: 1, path: "Fixtures/Lab plan.md", kind: .note,
                  anchor: AIAnchor(kind: .line, line: 3, link: "Lab plan"), label: "Lab plan",
                  text: "The report is due on Friday at 9:00.", tokens: 12, included: true),
        AIPassage(id: "f2", n: 2, path: "Fixtures/Pendulum.md", kind: .note,
                  anchor: AIAnchor(kind: .line, line: 7, link: "Pendulum"), label: "Pendulum",
                  text: "Measure each length three times and keep the table.", tokens: 14, included: true),
        AIPassage(id: "f3", n: 3, path: "Fixtures/Reading list.md", kind: .note,
                  anchor: AIAnchor(kind: .line, line: 1, link: "Reading list"), label: "Reading list",
                  text: "Chapter 3 before the next lab.", tokens: 9, included: false),
    ]
    var notices: [AINotice] { [] }
    var excluded: [AIExcludedItem] { [AIExcludedItem(path: "Fixtures/Diary.md", tag: "private", folder: nil)] }
    var preview: String { passages.filter(\.included).map(\.text).joined(separator: "\n\n") }
    var tokensToSend: UInt32 { passages.filter(\.included).reduce(0) { $0 + $1.tokens } }

    func setIncluded(_ id: String, _ included: Bool) {
        if let index = passages.firstIndex(where: { $0.id == id }) { passages[index].included = included }
    }
}

/// A note's view with invented lines: the tabs' place, the view on its card with the AI mark and where it was made,
/// the lines with their source numbers.
struct LumenAIViewFixture: View {
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors

    private static let lines: [(String, [Int])] = [
        ("The period depends on the length, not the mass.", [1]),
        ("Measure each length three times and keep the table.", [1, 2]),
        ("The report is due on Friday at 9:00.", [2]),
    ]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Tokens.Spacing.s1) {
                    InkViewTab(Text(verbatim: NoteViewText.title(view: "key-points", name: "Key points")), isSelected: true,
                               position: Text(verbatim: AIL10n.format("%lld of %lld", 1, 2))) {}
                    InkViewTab(Text(verbatim: NoteViewText.title(view: "action-items", name: "Action items")), isSelected: false,
                               position: Text(verbatim: AIL10n.format("%lld of %lld", 2, 2))) {}
                }
                .padding(.horizontal, Tokens.Spacing.s3)
                .padding(.vertical, Tokens.Spacing.s1)
                Divider().overlay(colors.outline)
                ScrollView {
                    LumenAIMadeCard(caption: AIL10n.format("Made on this device · %@ · %@", AIL10n.tr("Local model"), "2026-12-12")) {
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                            ForEach(Array(Self.lines.enumerated()), id: \.offset) { _, line in
                                HStack(alignment: .firstTextBaseline, spacing: 2) {
                                    Text(verbatim: line.0)
                                        .foregroundStyle(colors.onSurface)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    ForEach(line.1, id: \.self) { n in
                                        InkSourceNumber(n, label: Text(verbatim: AIL10n.format("Source %lld", n)), place: .view) {}
                                    }
                                }
                            }
                        }
                    }
                    .padding(Tokens.Spacing.s4)
                }
            }
            .background(colors.surfaceGrouped)
            .navigationTitle(Text(ai: "Views"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(action: onClose) { Text(ai: "Close") }
                }
            }
        }
        .accessibilityIdentifier("ai.fixtures")
    }
}
#endif

