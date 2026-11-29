// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// "Correct" under "Read as" (flow 9, Main): the words a handwritten task was
// read as, each to type again. The core keeps a correction by the word's
// strokes in the page's text file, so search, Tasks and every device read
// it, and a new recognition keeps it while that ink is unchanged. The ink on
// the page stays as it was written. An empty word takes its correction off:
// the core then keeps the corrected text until the page is read again, so
// the word's strokes are read on their own first and that reading is put
// back before the correction goes.

/// Which recognized words make up a checkbox's task, as the core reads them
/// (`tasks/notebook.rs`, `label_of`): the strokes the box names as its label,
/// or the words on its line beside it, up to the next box, each within reach
/// of the one before, on the right (or on the left for right-to-left words).
enum TaskWords {
    static let maxGap: CGFloat = 120

    static func sameLine(_ box: CGRect, _ r: CGRect) -> Bool {
        let pad = max(box.height * 0.5, 4)
        return r.minY - pad <= box.midY && box.midY <= r.maxY + pad
    }

    static func isRightToLeft(_ text: String) -> Bool {
        guard let first = text.unicodeScalars.first(where: { CharacterSet.letters.contains($0) }) else { return false }
        return (0x0590...0x08FF).contains(first.value) || (0xFB1D...0xFDFF).contains(first.value)
            || (0xFE70...0xFEFF).contains(first.value)
    }

    /// The words of the task, in reading order; empty when none are known.
    static func of(box: CGRect, label: [String], otherBoxes: [CGRect], words: [RecognizedWordInfo]) -> [RecognizedWordInfo] {
        if !label.isEmpty {
            var named = words.filter { $0.strokes.contains(where: label.contains) }
            if !named.isEmpty {
                named.sort { $0.rect.minX < $1.rect.minX }
                if named.contains(where: { isRightToLeft($0.text) }) { named.reverse() }
                return named
            }
        }
        let peers = otherBoxes.filter { sameLine(box, $0) }
        for rtl in [false, true] {
            let stop = peers.map { rtl ? box.minX - $0.maxX : $0.minX - box.maxX }.filter { $0 > 0 }.min() ?? .infinity
            var row: [(gap: CGFloat, word: RecognizedWordInfo)] = words.filter { sameLine(box, $0.rect) }.compactMap { w in
                let d = rtl ? box.minX - w.rect.maxX : w.rect.minX - box.maxX
                return d > -2 && d < stop ? (d, w) : nil
            }
            row.sort { $0.gap < $1.gap }
            guard let first = row.first, first.gap <= maxGap, !rtl || row.contains(where: { isRightToLeft($0.word.text) }) else {
                continue
            }
            var kept = [first.word]
            for (a, b) in zip(row, row.dropFirst()) {
                let space = rtl ? a.word.rect.minX - b.word.rect.maxX : b.word.rect.minX - a.word.rect.maxX
                if space > maxGap { break }
                kept.append(b.word)
            }
            return kept
        }
        return []
    }

    /// The changes to store: each word whose text was changed, with the
    /// typed text trimmed (empty takes the correction off).
    static func changes(_ words: [RecognizedWordInfo], typed: [String]) -> [(strokes: [String], text: String)] {
        zip(words, typed).compactMap { word, text in
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return clean == word.text ? nil : (word.strokes, clean)
        }
    }
}

/// Opens the page of a handwritten task for its words and their corrections.
enum TaskCorrection {
    private static func page(_ task: TaskEntry, library: LibraryBackend) -> (PageBackend & CanvasPageBackend & RecognizedWordsBackend)? {
        guard task.source == .notebook, let pageID = task.pageID,
              let entry = try? library.item(task.path), entry.kind == .notebook,
              !entry.encrypted, !entry.locked, let id = entry.notebookID,
              let page = try? library.openNotebook(id: id).openPage(id: pageID) else { return nil }
        return page as? PageBackend & CanvasPageBackend & RecognizedWordsBackend
    }

    /// The words the task was read as. Slow: call off the main thread.
    static func words(of task: TaskEntry, library: LibraryBackend) -> [RecognizedWordInfo] {
        guard let objectID = task.objectID, let page = page(task, library: library),
              let objects = try? page.objects(), let box = objects.first(where: { $0.id == objectID }) else { return [] }
        let label = (box.fields["label"] as? [Any])?.compactMap { $0 as? String } ?? []
        let others = objects.filter { $0.kind == .checkbox && $0.id != objectID }.map(\.rect)
        return TaskWords.of(box: box.rect, label: label, otherBoxes: others, words: page.recognizedWords())
    }

    /// Stores the corrections; a word left empty loses its correction and
    /// reads as recognized again. Slow: call off the main thread.
    static func save(_ task: TaskEntry, changes: [(strokes: [String], text: String)], library: LibraryBackend) throws {
        guard !changes.isEmpty else { return }
        guard let page = page(task, library: library) else { throw CocoaError(.featureUnsupported) }
        for change in changes {
            if change.text.isEmpty, let read = try? page.readStrokes(change.strokes), !read.isEmpty {
                try page.correctRecognizedWord(strokes: change.strokes, text: read)
            }
            try page.correctRecognizedWord(strokes: change.strokes, text: change.text)
        }
    }
}

/// The popover of "Correct": a field per word of the task as read.
struct TaskCorrectView: View {
    let task: TaskEntry
    let library: LibraryBackend
    let onDone: (Bool) -> Void

    @Environment(\.inkColors) private var colors
    @State private var words: [RecognizedWordInfo]?
    @State private var typed: [String] = []
    @State private var saving = false
    @State private var failure: String?
    @FocusState private var focused: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(verbatim: CG.tr("Correct"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: CG.tr("Type the right text. The ink on the page stays as you wrote it."))
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
            if let words {
                if words.isEmpty {
                    Text(verbatim: CG.tr("The words of this task are not known yet. Open the page so it can be read first."))
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("tasks.correct.none")
                } else {
                    ForEach(Array(words.indices), id: \.self) { index in
                        TextField(text: binding(index)) { // ink-native: per-word fields step focus by index (FocusState<Int?>), which InkTextField's Bool focus can't express yet
                            Text(verbatim: CG.tr("Word \(index + 1)"))
                        }
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .focused($focused, equals: index)
                        .submitLabel(index == words.count - 1 ? .done : .next)
                        .onSubmit { focused = index + 1 < words.count ? index + 1 : nil }
                        .accessibilityLabel(Text(verbatim: words.count == 1 ? CG.tr("Read as") : CG.tr("Word \(index + 1)")))
                        .accessibilityIdentifier("tasks.correct.field.\(index)")
                    }
                    if words.count > 1 || words.contains(where: { !$0.text.isEmpty }) {
                        Text(verbatim: CG.tr("Leave a word empty to take your correction off."))
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            if let failure {
                Text(verbatim: failure).font(.caption).foregroundStyle(colors.danger)
            }
            HStack {
                Spacer()
                InkButton(variant: .secondary) { onDone(false) } label: { Text(k: "Cancel") }
                InkButton(variant: .primary, action: save) { Text(verbatim: CG.tr("Save")) }
                    .disabled(saving || (words ?? []).isEmpty)
                    .accessibilityIdentifier("tasks.correct.save")
            }
        }
        .padding(Tokens.Spacing.s4)
        .frame(minWidth: 320, idealWidth: 360)
        .background(colors.surfaceRaised)
        .task(id: task.id) {
            let box = UncheckedSendable(library)
            let found = await Task.detached(priority: .userInitiated) { [task] in
                STLTestState.isOn(.correctNone) ? [] : TaskCorrection.words(of: task, library: box.value)
            }.value
            words = found
            typed = found.map(\.text)
            focused = found.isEmpty ? nil : 0
        }
    }

    private func binding(_ index: Int) -> Binding<String> {
        Binding(get: { index < typed.count ? typed[index] : "" }, set: { if index < typed.count { typed[index] = $0 } })
    }

    private func save() {
        guard let words else { return }
        let changes = TaskWords.changes(words, typed: typed)
        guard !changes.isEmpty else { return onDone(false) }
        saving = true
        let box = UncheckedSendable(library)
        Task {
            let error = await Task.detached(priority: .userInitiated) { [task] () -> String? in
                do {
                    try TaskCorrection.save(task, changes: changes, library: box.value)
                    return nil
                } catch {
                    return error.userMessage
                }
            }.value
            saving = false
            if let error {
                failure = error
            } else {
                onDone(true)
            }
        }
    }
}
