// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Live math: Correct the reading (flow 12, f12-correct). A number written on the page (`t = 17.9`) was read wrong:
// the answer card that uses it offers "Correct t", a field takes the right value and Save stores it as a correction
// of the recognized word (the same correction as "Correct" under "Read as" in flow 9). Live math reads the page's
// recognized words with their corrections applied, so the next reading recalculates every answer that uses the name.
// The ink on the page stays as it was written.

/// One stored change of a recognized word, with its text before, for Undo.
struct LiveMathValueEdit: Sendable, Equatable {
    var strokes: [String]
    var text: String
    var old: String
}

enum LiveMathCorrection {
    static let equals: Set<Character> = ["=", "＝"]

    /// A typed or read number: digits (also Arabic-Indic), one decimal point or comma, an optional minus.
    static func isNumber(_ text: String) -> Bool {
        var plain = ""
        for c in text where !c.isWhitespace {
            if let digit = c.wholeNumberValue, c.isNumber {
                plain += String(digit)
            } else if c == "." || c == "," || c == "٫" {
                plain += "."
            } else if c == "-" || c == "−" {
                plain += "-"
            } else {
                return false
            }
        }
        return !plain.isEmpty && Double(plain) != nil
    }

    /// The number a definition line was read as ("17.9" of `t = 17.9`); nil when the line is not a name and a number.
    static func value(of line: LiveMathLine) -> String? {
        guard line.status == "ok", line.name != nil, let eq = line.text.firstIndex(where: equals.contains) else { return nil }
        let rhs = line.text[line.text.index(after: eq)...].trimmingCharacters(in: .whitespaces)
        return isNumber(rhs) ? rhs : nil
    }

    /// The lines that define the names `line` uses with a number alone, in the order of its Uses row.
    static func correctable(for line: LiveMathLine, in lines: [LiveMathLine]) -> [LiveMathLine] {
        line.uses.compactMap { name in
            let defining = lines.filter { $0.name == name && value(of: $0) != nil }
            return defining.first(where: \.active) ?? defining.first
        }
    }

    /// The names of the answers that use `name`, for "Every answer that uses t updates: T, g."
    static func users(of name: String, in lines: [LiveMathLine]) -> [String] {
        var out: [String] = []
        for l in lines where l.uses.contains(name) {
            if let n = l.name, !out.contains(n) { out.append(n) }
        }
        return out
    }

    /// The word to correct so the definition at `line` (page points) reads `value`: the word after the `=`, or the
    /// `=` word itself when the value was read into it (`t=17.9`). Nil when the value spans several words or the
    /// line's words are not known.
    static func edit(words: [RecognizedWordInfo], line: CGRect, value: String) -> LiveMathValueEdit? {
        let area = line.insetBy(dx: -2, dy: -2)
        let row = words.filter { area.contains(CGPoint(x: $0.rect.midX, y: $0.rect.midY)) }
            .sorted { $0.rect.minX < $1.rect.minX }
        guard let eq = row.firstIndex(where: { $0.text.contains(where: equals.contains) }),
              let cut = row[eq].text.firstIndex(where: equals.contains) else { return nil }
        let word = row[eq]
        let after = word.text[word.text.index(after: cut)...].trimmingCharacters(in: .whitespaces)
        let rest = row[(eq + 1)...]
        if !after.isEmpty {
            guard rest.isEmpty else { return nil }
            return LiveMathValueEdit(strokes: word.strokes, text: String(word.text[...cut]) + value, old: word.text)
        }
        guard rest.count == 1, let target = rest.first else { return nil }
        return LiveMathValueEdit(strokes: target.strokes, text: value, old: target.text)
    }
}

/// The card's Correct the reading (f12-correct): how the number was read, a field for its value, Cancel and Save.
struct LiveMathCorrectView: View {
    let definition: LiveMathLine
    let users: [String]
    var cancel: () -> Void
    var save: (String) -> Void

    @Environment(\.inkColors) private var colors
    @State private var value: String
    @FocusState private var focused: Bool

    init(definition: LiveMathLine, users: [String], cancel: @escaping () -> Void, save: @escaping (String) -> Void) {
        self.definition = definition
        self.users = users
        self.cancel = cancel
        self.save = save
        _value = State(initialValue: LiveMathCorrection.value(of: definition) ?? "")
    }

    private var name: String { definition.name ?? "" }
    private var trimmed: String { value.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { LiveMathCorrection.isNumber(trimmed) && trimmed != LiveMathCorrection.value(of: definition) }

    private var footnote: String {
        users.isEmpty
            ? LML.tr("Every answer that uses \(name) updates.")
            : LML.tr("Every answer that uses \(name) updates: \(ListFormatter.localizedString(byJoining: users)).")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(liveMath: "Correct the reading")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 4) {
                Text(liveMath: "Read as").font(.caption.weight(.semibold)).foregroundStyle(colors.onSurfaceMuted)
                Text(verbatim: definition.text).font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(colors.onSurface)
                    .environment(\.layoutDirection, .leftToRight)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("livemath.correct.readAs")
            InkTextField(Text(verbatim: LML.tr("Value of \(name)")), text: $value, leftToRight: true, focus: $focused)
                .keyboardType(.numbersAndPunctuation)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { if canSave { save(trimmed) } }
                .accessibilityIdentifier("livemath.correct.field")
            Text(verbatim: footnote)
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                InkButton(variant: .secondary, action: cancel) { Text(liveMath: "Cancel").frame(maxWidth: .infinity) }
                    .accessibilityIdentifier("livemath.correct.cancel")
                InkButton(variant: .primary, action: { save(trimmed) }) { Text(liveMath: "Save").frame(maxWidth: .infinity) }
                    .disabled(!canSave)
                    .accessibilityIdentifier("livemath.correct.save")
            }
            .controlSize(.large)
        }
        // The answer card's look (card A1): it opens on the number's own line, as the design's popover.
        .padding(16)
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(colors.lasso, lineWidth: 1))
        .shadow(color: .black.opacity(0.14), radius: 12, y: 6) // ink-native: the card's lift shadow, as the answer card
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(liveMath: "Correct the reading"))
        .accessibilityIdentifier("livemath.correctCard")
        .onAppear { focused = true }
    }
}
