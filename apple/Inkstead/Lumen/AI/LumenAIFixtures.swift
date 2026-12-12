// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Debug builds, `-lumen.ai.fixtures`: the Ask layout with an invented question and answer, for the review pictures
/// and the UI tests. Nothing is asked: no AI service, no engine, no network and no key are involved; the text is
/// made up here and holds no one's notes. A Release build never shows it (TestSwitches).
struct LumenAIFixtureHost: ViewModifier {
    @State private var shown = TestSwitches.has("-lumen.ai.fixtures")

    func body(content: Content) -> some View {
        #if DEBUG
        content.fullScreenCover(isPresented: $shown) {
            LumenAIFixtureView { shown = false }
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

    private static let engine = AIEngineInfo(engine: "local", name: "On-device model", baseURL: "", model: "",
                                            external: false, contextTokens: 8192)

    private static let sources = [
        AIPassage(id: "f1", n: 1, path: "Fixtures/Lab plan.md", kind: .note,
                  anchor: AIAnchor(kind: .line, line: 3, link: "Lab plan"), label: "Lab plan",
                  text: "The report is due on Friday at 9:00.", tokens: 12, included: true),
        AIPassage(id: "f2", n: 2, path: "Fixtures/Pendulum.md", kind: .note,
                  anchor: AIAnchor(kind: .line, line: 7, link: "Pendulum"), label: "Pendulum",
                  text: "Measure each length three times and keep the table.", tokens: 14, included: true),
    ]

    private static let outcome = AIOutcome(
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
#endif
