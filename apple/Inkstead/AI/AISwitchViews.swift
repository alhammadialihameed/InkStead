// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// AUD-22 on iPad and iPhone: the "AI features" switch at the top of Settings › AI, a switch per feature
// under it, and the rules that decide where the entry points of flow 14 show (the library card, the
// More row, Ask in the lasso bar, the Views button). Off means gone: every entry point reads `AIState`.

/// Where the entry points of flow 14 show. Pure, for the tests.
enum AIEntryRules {
    /// The library's "Turn on AI features" card: on the library home, after the ready card is gone,
    /// until AI is on or the card is closed (the core keeps `showCard`).
    static func showsLibraryCard(_ state: AIState, atHome: Bool, readyCardShown: Bool, allowed: Bool = cardAllowed) -> Bool {
        allowed && atHome && !readyCardShown && state.showCard && !state.enabled && !state.managedOff
    }

    /// `-library.aiCard NO` keeps the card off this device's library (UI tests, as `-library.readyCard`).
    static var cardAllowed: Bool {
        UserDefaults.standard.flag("library.aiCard", default: true)
    }

    /// The More row "Turn on AI features" stays while AI is off, even after the library's Not now
    /// (S1); a managed device has no way to turn AI on, so no row.
    static func showsTurnOnRow(_ state: AIState) -> Bool {
        !state.enabled && !state.managedOff
    }

    /// The phone's More sheet says what AI does above its rows only while the card would show.
    static func showsMoreNote(_ state: AIState, compact: Bool) -> Bool {
        compact && showsTurnOnRow(state) && state.showCard
    }

    /// Ask in the lasso bar: its switch and an engine for questions.
    static func showsAskSelection(_ state: AIState, askEngine: AIEngineKind) -> Bool {
        state.shows(.askSelection) && askEngine != .off
    }

    /// The Views button of a notebook or note.
    static func showsViews(_ state: AIState) -> Bool {
        state.shows(.noteViews)
    }

    /// "this iPad" or "this iPhone" in the card's sentence (S1).
    static func cardSentenceKey(pad: Bool) -> String {
        pad
            ? "Turn on AI features for note views, summaries and questions. They run on this iPad."
            : "Turn on AI features for note views, summaries and questions. They run on this iPhone."
    }
}

/// Changes to the switches, with the notice every entry point listens for.
enum AISwitchActions {
    static func setEnabled(_ service: AIService, _ on: Bool) throws {
        try service.setAIEnabled(on)
        notify()
    }

    static func setFeature(_ service: AIService, _ feature: AISwitch, _ on: Bool) throws {
        try service.setFeatureSwitch(feature, on)
        notify()
    }

    /// The library card's Not now: the card never comes back; the More row stays.
    static func closeCard(_ service: AIService) {
        try? service.closeAICard()
        notify()
    }

    /// `AIWritingTools.update` posts only when Writing Tools change; the other switches post here.
    static func notify() {
        NotificationCenter.default.post(name: .aiStateChanged, object: nil)
    }
}

extension AISwitch {
    /// The switch's name in Settings › AI (AUD-22 step 1).
    var title: String {
        switch self {
        case .summaries: AIL10n.tr("Summaries")
        case .ask: AIL10n.tr("Ask about your notes")
        case .noteViews: AIL10n.tr("Note views")
        case .askSelection: AIL10n.tr("Ask about a selection")
        case .askRecording: AIL10n.tr("Ask during a recording")
        case .listen: AIL10n.tr("Listen as a conversation")
        case .generateCards: AIL10n.tr("Cards and quiz questions")
        case .writingTools: AIL10n.tr("Writing Tools in text")
        }
    }

    /// Writing Tools are a system feature of iPad and iPhone; every other switch is ours.
    static var shown: [AISwitch] { allCases }
}

/// The switches as a view's state: read on appear and each time they change.
struct AIStateReader: ViewModifier {
    let service: AIService?
    @Binding var state: AIState

    func body(content: Content) -> some View {
        content
            .onAppear(perform: reload)
            .onReceive(NotificationCenter.default.publisher(for: .aiStateChanged)) { _ in reload() }
    }

    private func reload() {
        guard let service else { return }
        let next = service.aiState
        if next != state { state = next }
    }
}

extension View {
    /// Keeps `state` up to date with the library's AI switches.
    func readsAIState(_ service: AIService?, into state: Binding<AIState>) -> some View {
        modifier(AIStateReader(service: service, state: state))
    }
}

/// Settings › AI, first section (AUD-22): "AI features", then a switch per feature while it is on.
/// A managed device hides the switch and says why.
struct AIFeaturesSection: View {
    let service: AIService
    @Binding var state: AIState
    /// AUD-22 step 4: set when turning off should offer to remove the models; the screen asks.
    @Binding var asksRemoveModels: Bool
    let onError: (String) -> Void

    var body: some View {
        Section {
            if state.managedOff {
                Text(ai: "Your organization turned off AI features on this device.")
                    .foregroundStyle(.inkMuted)
                    .accessibilityIdentifier("ai.settings.managed")
            } else {
                InkToggle(isOn: Binding(get: { state.enabled }, set: setEnabled)) {
                    Text(ai: "AI features")
                }
                .accessibilityIdentifier("ai.settings.enabled")
                if state.enabled {
                    ForEach(AISwitch.shown) { feature in
                        InkToggle(isOn: Binding(get: { state.features[feature] ?? true }, set: { setFeature(feature, $0) })) {
                            Text(verbatim: feature.title)
                        }
                        .accessibilityIdentifier("ai.settings.feature.\(feature.rawValue)")
                    }
                }
            }
        } footer: {
            if !state.managedOff {
                if state.enabled, state.waitingForModel {
                    Text(ai: "Waiting for a model")
                } else if !state.enabled {
                    Text(ai: "Off, every AI feature is hidden. Handwriting, text in pictures, transcription and maths are still recognized.")
                }
            }
        }
    }

    /// "2.1 GB": what the downloaded models take.
    static func modelSize(_ service: AIService) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: service.downloadedModelsBytes), countStyle: .file)
    }

    /// The question after turning AI off with models on this device.
    static func removeModelsAlert(_ service: AIService, onError: @escaping (String) -> Void) -> (title: Text, message: Text, actions: [InkAlertAction]) {
        (Text(ai: "Also remove the downloaded models?"),
         Text(verbatim: AIL10n.format("They take %@ on this device. You can download them again later.", modelSize(service))),
         [
             InkAlertAction(Text(ai: "Keep models"), role: .cancel),
             InkAlertAction(Text(ai: "Remove models"), role: .destructive) {
                 do {
                     _ = try service.removeDownloadedModels()
                 } catch {
                     onError(AIWork.message(error))
                 }
             },
         ])
    }

    private func setEnabled(_ on: Bool) {
        do {
            try AISwitchActions.setEnabled(service, on)
            state = service.aiState
            // AUD-22 step 4: turning off offers to free the models' space.
            if !on, service.downloadedModelsBytes > 0 { asksRemoveModels = true }
        } catch {
            onError(AIWork.message(error))
        }
    }

    private func setFeature(_ feature: AISwitch, _ on: Bool) {
        do {
            try AISwitchActions.setFeature(service, feature, on)
            state = service.aiState
        } catch {
            onError(AIWork.message(error))
        }
    }
}

/// The library's quiet card (flow 14, `f14_library_turn_on_ai_features`; S1): what AI does and where it
/// runs, Turn on, and Not now (the close button), which hides it for good.
///
/// At the accessibility text sizes it is the short form, "Turn on AI features" with Turn on and the close button:
/// the whole sentence was 897 pt tall at the largest size on an iPhone and hid the library under it. The text
/// still grows (not capped, as the HIG prefers); the card's height is capped instead, and scrolls inside past that.
struct LibraryAICard: View {
    let onTurnOn: () -> Void
    let onNotNow: () -> Void

    /// The tallest the card gets at the accessibility sizes.
    static let accessibilityMaxHeight: CGFloat = 240

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                ScrollView(.vertical) {
                    banner(short: true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: contentHeight > 0 ? min(contentHeight, Self.accessibilityMaxHeight) : nil)
            } else {
                banner(short: false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.aiCard")
    }

    private func banner(short: Bool) -> some View {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        let title = short
            ? LocalizedStringResource("Turn on AI features", table: "AI")
            : LocalizedStringResource(String.LocalizationValue(AIEntryRules.cardSentenceKey(pad: pad)))
        return InkBanner(.quiet, title: title, actionLabel: Text("Turn on"), action: onTurnOn,
                         closeLabel: Text("Not now"), onClose: onNotNow)
    }
}
