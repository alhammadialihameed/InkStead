// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Study › More › Deck presets (flow 6 `deck-settings`, the owner's kept rows): per preset, the daily limits, the
/// order (Reviews first, Mixed, New first), the rating buttons (Four or Two) and Revert to defaults.
struct DeckPresetsSheet: View {
    let library: LibraryBackend

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var presets: [StudyPresetEntry] = []
    @State private var chosen = ""
    @State private var draft: StudyPresetEntry?
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                if presets.count > 1 {
                    Section {
                        InkPicker(selection: $chosen, kind: .menu) {
                            ForEach(presets) { Text(verbatim: $0.name).tag($0.name) }
                        } label: {
                            Text(keptStudy: "Preset")
                        }
                        .accessibilityIdentifier("presets.preset")
                    }
                }
                if let binding = Binding($draft) {
                    Section {
                        InkStepper(Text(keptStudy: "New cards a day"), value: binding.newPerDay, in: 0...999, step: 5)
                            .accessibilityIdentifier("presets.newPerDay")
                        InkStepper(Text(keptStudy: "Maximum reviews a day"), value: binding.reviewsPerDay, in: 0...9999, step: 10)
                            .accessibilityIdentifier("presets.reviewsPerDay")
                    } header: {
                        Text(keptStudy: "Daily limits")
                    } footer: {
                        if !binding.wrappedValue.decks.isEmpty {
                            Text(verbatim: KeptStudyL10n.format("Used by %@.", ListFormatter.localizedString(byJoining: binding.wrappedValue.decks)))
                        }
                    }
                    Section {
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                            Text(keptStudy: "Order")
                            InkSegmentedControl(Text(keptStudy: "Order"), selection: binding.order, segments: [
                                InkSegment("reviews-first", Text(keptStudy: "Reviews first")),
                                InkSegment("mixed", Text(keptStudy: "Mixed")),
                                InkSegment("new-first", Text(keptStudy: "New first")),
                            ])
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("presets.order")
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                            Text(keptStudy: "Rate with")
                            InkSegmentedControl(Text(keptStudy: "Rate with"), selection: binding.buttons, segments: [
                                InkSegment(4, Text(keptStudy: "Four buttons")),
                                InkSegment(2, Text(keptStudy: "Two buttons")),
                            ])
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("presets.buttons")
                    } header: {
                        Text(keptStudy: "Order and rating")
                    } footer: {
                        if binding.wrappedValue.buttons == 2 { Text(keptStudy: "Two buttons: Wrong and Right.") }
                    }
                    Section {
                        InkButton(variant: .secondary) { draft = Self.reverted(binding.wrappedValue) } label: {
                            Text(keptStudy: "Revert to defaults")
                        }
                        .accessibilityIdentifier("presets.revert")
                    } footer: {
                        Text(keptStudy: "Limits, memory, steps, order and buttons go back to how they were at first. What training learned stays.")
                    }
                }
            }
            .navigationTitle(Text(keptStudy: "Deck presets"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton { dismiss() } label: { Text(s: "Cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(action: save) { Text(keptStudy: "Save") }
                        .disabled(draft == nil)
                        .accessibilityIdentifier("presets.save")
                }
            }
            .inkAlert(
                Text(keptStudy: "Deck presets"),
                isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
                message: Text(verbatim: failure ?? ""),
                actions: [InkAlertAction(Text(verbatim: L10n.tr("OK")), role: .cancel)]
            )
        }
        .task { load() }
        .onChange(of: chosen) { _, name in draft = presets.first { $0.name == name } }
    }

    private func load() {
        guard let study = library.study else { return }
        presets = (try? study.studyPresets()) ?? []
        chosen = presets.first?.name ?? ""
        draft = presets.first
    }

    private func save() {
        guard let draft, let study = library.study else { return }
        do {
            try study.setStudyPreset(draft)
            dismiss()
        } catch {
            failure = error.userMessage
        }
    }

    /// The core's defaults for what the preset sheet sets; the name, the decks and what training learned stay.
    static func reverted(_ preset: StudyPresetEntry) -> StudyPresetEntry {
        var reverted = preset
        reverted.retention = 0.9
        reverted.newPerDay = 20
        reverted.reviewsPerDay = 200
        reverted.learningSteps = [1, 10]
        reverted.relearningSteps = [10]
        reverted.maxInterval = 36_500
        reverted.order = "reviews-first"
        reverted.buttons = 4
        reverted.autoTrain = true
        return reverted
    }
}
