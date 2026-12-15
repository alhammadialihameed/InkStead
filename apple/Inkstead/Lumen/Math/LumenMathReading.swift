// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// A correction still describes the selected ink. A separately typed expression has no stroke IDs.
struct MathReadingDraft {
    private(set) var typing = false
    private var reading = ""
    private var typed = ""

    mutating func switchInput(from value: String) -> String {
        if typing { typed = value } else { reading = value }
        typing.toggle()
        return typing ? typed : reading
    }

    func insertion(for source: MathSource) -> MathSource {
        if case .strokes = source, typing { return .typed }
        return source
    }

    static func choices(_ candidates: [InkMathCandidate], current: String) -> [String] {
        var seen = Set<String>()
        return ([current] + candidates.map(\.latex)).filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}

struct LumenMathReadings: View {
    let choices: [String]
    let current: String
    let display: (String) -> String
    let choose: (String) -> Void
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if choices.count > 1 {
                Text(math: "Other readings")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            ForEach(choices, id: \.self) { value in
                let selected = value == current
                InkTapArea { choose(value) } label: {
                    HStack(spacing: 8) {
                        Text(verbatim: LumenMathText.isolated(display(value)))
                            .font(.system(.body, design: .serif))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
                    }
                    .foregroundStyle(selected ? colors.accent : colors.onSurface)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(minHeight: 44)
                    .inkSelected(selected, in: RoundedRectangle(cornerRadius: 12), unselectedFill: colors.surfaceSunken)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityHint(MathL10n.tr("Use this reading"))
                .accessibilityIdentifier(selected ? "math.reading.current" : "math.reading.alternative")
            }
        }
        .padding(.vertical, 4)
    }
}

/// Keep each operation beside the reading when it fits. The same buttons stack at larger sizes.
struct LumenMathOperations: View {
    let abilities: InkMathAbilities
    let evaluate: () -> Void
    let solve: () -> Void
    let graph: () -> Void
    @Environment(\.inkColors) private var colors

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { buttons }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8) { buttons }
        }
    }

    @ViewBuilder private var buttons: some View {
        operation(MathL10n.tr("Evaluate"), symbol: "equal", id: "math.evaluate", action: evaluate)
        if abilities.solve, let symbol = abilities.unknowns.first {
            operation(MathL10n.format("Solve for %@", symbol), symbol: "x.squareroot", id: "math.solve", action: solve)
        }
        if abilities.graph {
            operation(MathL10n.tr("Graph"), symbol: "chart.xyaxis.line", id: "math.graph", action: graph)
        }
    }

    private func operation(_ title: String, symbol: String, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.accent)
                .padding(.horizontal, 12)
                .frame(minWidth: 44, minHeight: 44)
                .background(Capsule().fill(colors.surfaceSunken))
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
    }
}

/// The answer card is hosted over the canvas. Keep its actions reachable with large type and in landscape.
struct LumenMathCard: View {
    let card: LiveMathCard
    let availableHeight: CGFloat

    var body: some View {
        ViewThatFits(in: .vertical) {
            card.fixedSize(horizontal: false, vertical: true)
            ScrollView { card }
                .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxHeight: max(120, availableHeight))
    }
}

struct LiveMathReviewSheet: View {
    let line: LiveMathLine
    @State private var expression: String
    @State private var answer: String?
    @Environment(\.dismiss) private var dismiss

    init(line: LiveMathLine) {
        self.line = line
        _expression = State(initialValue: line.text)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(verbatim: LumenMathText.isolated(line.text))
                    Text(verbatim: LumenMathStrings.tr("Check the order and operators. Enter the full expression without the equals sign."))
                    InkTextField(Text(math: "Formula"), text: $expression, leftToRight: true)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .accessibilityIdentifier("livemath.review.field")
                        .onChange(of: expression) { answer = nil }
                } header: {
                    Text(math: "Read as")
                }
                Section {
                    InkButton(variant: .primary) {
                        let result = LiveMathReview.evaluate(expression)?.text
                        answer = result ?? MathL10n.tr("This line can't be read yet")
                        UIAccessibility.post(notification: .announcement, argument: answer)
                    } label: {
                        Text(math: "Evaluate").frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("livemath.review.evaluate")
                    if let answer {
                        Text(verbatim: LumenMathText.isolated(answer))
                            .accessibilityIdentifier("livemath.review.result")
                    }
                    InkButton(variant: .secondary, action: { dismiss() }) {
                        Text(math: answer == nil ? "Cancel" : "Done").frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("livemath.review.dismiss")
                }
            }
            .navigationTitle(LumenMathStrings.tr("Review expression"))
        }
    }
}
