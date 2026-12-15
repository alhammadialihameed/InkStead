// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

// M10 in the editor: finger modifiers (PEN-31), fill within lines (PEN-32)
// and live math on the page (AUD-21).

extension NotebookEditorModel {
    var inkToolsPage: InkToolsPageBackend? { page as? InkToolsPageBackend }
    var inkToolsNotebook: InkToolsNotebookBackend? { notebook as? InkToolsNotebookBackend }
    var inkToolsLibrary: InkToolsLibraryBackend? { library as? InkToolsLibraryBackend }

    /// Whether this notebook can fill and do live math (a linked core).
    var hasInkTools: Bool { inkToolsPage != nil }

    /// Reads the synced settings and the page's live math switch.
    func loadInkToolSettings() {
        if let lib = inkToolsLibrary {
            fingerModifierSettings = lib.fingerModifiers()
            let gap = lib.fillGapMM()
            if gap != fillGapMM { fillGapMM = gap }
        }
        let mode = currentPage.flatMap { inkToolsNotebook?.liveMathMode(pageID: $0.id) } ?? .off
        if mode != liveMathMode { liveMathMode = mode }
    }

    func setFillGap(_ mm: Float) {
        let mm = min(max(mm, 0), InkTools.maxGapMM)
        fillGapMM = mm
        do { try inkToolsLibrary?.setFillGapMM(mm) } catch { report(error) }
    }

    // MARK: Fill (PEN-32)

    func canvasBeginFill(at point: CGPoint) -> FillStrokeBackend? {
        guard let page = inkToolsPage, !canvasReadOnly else { return nil }
        guard ensureWritableLayer() else { return nil }
        let size = currentPage.map { CGSize(width: $0.width, height: $0.height) } ?? .zero
        let view = viewport.isEmpty ? CGRect(origin: .zero, size: size) : viewport
        // The brush follows the highlighter width.
        let width = (styles[.highlighter]?.width ?? 12) * InkTools.mmPerPoint
        return page.beginFill(at: point, view: view, widthMM: max(width, 1), gapMM: fillGapMM)
    }

    func canvasCommitFill(_ fill: FillStrokeBackend, style: InkStyle) -> InkPageChange? {
        guard let page = inkToolsPage else { return nil }
        do {
            guard let change = try page.commitFill(fill, color: style.color, opacity: InkTools.fillOpacity) else { return nil }
            refreshUndoState()
            markEdited()
            return change
        } catch {
            report(error)
            return nil
        }
    }

    // MARK: Live math (AUD-21)

    /// The page menu's switch.
    func setLiveMathMode(_ mode: LiveMathMode) {
        guard let pageID = currentPage?.id, let notebook = inkToolsNotebook else { return }
        do {
            try notebook.setLiveMathMode(pageID: pageID, mode: mode)
            liveMathMode = notebook.liveMathMode(pageID: pageID)
            refreshLiveMath(pageChanged: true, fromSwitch: true)
        } catch {
            report(error)
        }
    }

    /// The resolved UIColor for live-math answers on the page from Math settings.
    var liveMathAnswerUIColor: UIColor {
        InkMathSettings.current.answerColor.resolvedUIColor(
            penHex: styles[tool.pen ?? lastPen]?.color,
            highContrast: UIAccessibility.isDarkerSystemColorsEnabled
        )
    }

    /// The resolved `#RRGGBBFF` hex for Keep as ink strokes from Math settings.
    var liveMathAnswerHex: String {
        InkMathSettings.current.answerColor.resolvedHex(penHex: styles[tool.pen ?? lastPen]?.color)
    }

    /// Redraws live-math answers after a Math settings change (such as answer pen color).
    func refreshLiveMathAppearance() {
        canvas?.pageView.liveMathLayer.show(liveMath, hidden: hiddenAnswers, flash: false, answerColor: liveMathAnswerUIColor)
    }

    /// The page changed or the switch moved: read the page again, without a
    /// flash or toast. After the switch, a page that can't be read says so (T1).
    func refreshLiveMath(pageChanged: Bool, fromSwitch: Bool = false) {
        if pageChanged {
            liveMathTask?.cancel()
            reviewedMathLine = nil
            hiddenAnswers = []
            liveMathCorrections = [:]
            rawLiveMath = LiveMathReading()
            liveMath = LiveMathReading()
            canvas?.closeCard()
            canvas?.pageView.liveMathLayer.show(liveMath, hidden: [], flash: false, answerColor: liveMathAnswerUIColor)
        }
        guard liveMathMode != .off else { return }
        readLiveMath(after: 0, announce: false, fromSwitch: fromSwitch)
    }

    /// After an edit: read the page about a second after the pen lifts. With live math off, look once for a sum
    /// waiting for its answer, for the one-time tip.
    func scheduleLiveMath() {
        reviewedMathLine = nil
        guard hasInkTools else { return }
        guard liveMathMode != .off else {
            checkForLiveMathTip()
            return
        }
        readLiveMath(after: 0.7, announce: true)
    }

    /// The one-time tip (the owner, 27 Nov): the first time a sum ending in "=" is written while live math is off,
    /// a quiet toast offers to turn it on. Reads the page's text a second after the pen rests, at most every five
    /// seconds, only until the tip has shown and never with tips off.
    private func checkForLiveMathTip() {
        guard LiveMathTip.isDue(tipsOn: Tips.shared.isEnabled), !isReadOnly, let page else { return }
        let now = Date()
        guard now.timeIntervalSince(liveMathTipCheckedAt) > 5 else { return }
        liveMathTask?.cancel()
        let box = UncheckedSendable(page)
        liveMathTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self else { return }
            self.liveMathTipCheckedAt = Date()
            let text = await Task.detached(priority: .utility) { try? box.value.recognizePage() }.value
            guard !Task.isCancelled, self.page === box.value, self.liveMathMode == .off,
                  LiveMathTip.isDue(tipsOn: Tips.shared.isEnabled), let text, LiveMathTip.asksForAnswer(text) else { return }
            LiveMathTip.markShown()
            self.toast = EditorToast(message: MathL10n.tr("Turn on live math? Answers appear after = as you write."),
                                     actionTitle: MathL10n.tr("Turn on"),
                                     perform: { [weak self] in self?.setLiveMathMode(.page) })
        }
    }

    private func readLiveMath(after delay: Double, announce: Bool, fromSwitch: Bool = false) {
        liveMathTask?.cancel()
        guard let page, let tools = inkToolsPage else { return }
        let box = UncheckedSendable((page, tools))
        let settings = InkMathSettings.current
        let review = LumenFlags.shared.math && !isReadOnly
        let mode = liveMathMode
        liveMathTask = Task { @MainActor [weak self] in
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard !Task.isCancelled else { return }
            // The answers come from the recognized lines (.text.json).
            let (reading, couldRead, text) = await Task.detached(priority: .userInitiated) { () -> (LiveMathReading?, Bool, String?) in
                var couldRead = true
                var text: String?
                do { text = try box.value.0.recognizePage() } catch { couldRead = false }
                var reading = try? box.value.1.liveMath(settings: settings)
                if review, let text, text.contains("=") || text.contains("＝"),
                   let source = box.value.0 as? RecognizedWordsBackend, let lines = reading?.lines {
                    let markers = LiveMathReview.markers(source.recognizedWords(), excluding: lines)
                    reading?.lines.append(contentsOf: markers)
                }
                return (reading, couldRead, text)
            }.value
            guard let self, !Task.isCancelled, self.page === box.value.0 else { return }
            if fromSwitch, let notice = LiveMathNotice.afterSwitch(to: mode, couldRead: couldRead) {
                self.toast = EditorToast(message: notice)
                UIAccessibility.post(notification: .announcement, argument: notice)
            } else if !fromSwitch, couldRead, let reading,
                      LiveMathNotice.couldntRead(text: text, reading: reading),
                      let pageID = self.currentPage?.id, !self.liveMathUnreadSaid.contains(pageID) {
                // The reader ran but made no sum of writing that ends in "=": said once per page while it is open, the
                // same words as the other platforms (live-math-answer.json, Couldn't read). No reader at all has its
                // own message, at the switch.
                self.liveMathUnreadSaid.insert(pageID)
                let notice = MathL10n.tr("Couldn't read the sum. Write it a bit larger.")
                self.toast = EditorToast(message: notice)
                UIAccessibility.post(notification: .announcement, argument: notice)
            }
            guard let reading else { return }
            self.showLiveMath(reading, announce: announce)
        }
    }

    private func showLiveMath(_ reading: LiveMathReading, announce: Bool) {
        rawLiveMath = reading
        let effective = LiveMathCorrection.apply(liveMathCorrections, to: reading, settings: InkMathSettings.current)
        let flash = announce && !effective.changed.isEmpty
        liveMath = effective
        canvas?.pageView.liveMathLayer.show(effective, hidden: hiddenAnswers, flash: flash, answerColor: liveMathAnswerUIColor)
        if announce, !flash {
            // A new answer is read out when it appears (HIG Accessibility).
            let spoken = LiveMathNotice.newAnswers(in: effective, hidden: hiddenAnswers)
            if !spoken.isEmpty { UIAccessibility.post(notification: .announcement, argument: spoken.joined(separator: ", ")) }
        }
        guard flash, let name = effective.changed.first else { return }
        let count = effective.updated.count
        let message = count > 0
            ? MathL10n.format("%1$@ changed · %2$@", name, MathL10n.format("%lld answers updated", count))
            : MathL10n.format("%@ changed", name)
        toast = EditorToast(message: message, actionTitle: MathL10n.tr("Undo"), perform: { [weak self] in self?.undo() })
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    /// Applies a user correction for a misread symbol (e.g. "Value of t") and updates live-math answers immediately.
    func correctLiveMathValue(symbol: String, to newValue: String, reopeningLine lineNumber: Int? = nil) {
        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        liveMathCorrections[symbol] = trimmed
        let source = rawLiveMath.lines.isEmpty ? liveMath : rawLiveMath
        let updated = LiveMathCorrection.apply(liveMathCorrections, to: source, settings: InkMathSettings.current)
        liveMath = updated
        canvas?.pageView.liveMathLayer.show(updated, hidden: hiddenAnswers, flash: true, answerColor: liveMathAnswerUIColor)
        if let lineNumber,
           let target = canvas?.pageView.liveMathLayer.answerRects.first(where: { $0.line.line == lineNumber }) {
            canvasLiveMathTapped(target.line, rect: target.rect)
        }
    }

    /// A tap on an answer, "?" or "Loop": the card under it.
    func canvasLiveMathTapped(_ line: LiveMathLine, rect: CGRect) {
        guard let canvas else { return }
        canvas.pageView.liveMathLayer.ring(rect)
        var card = LiveMathCard(
            line: line, lines: liveMath.lines,
            keep: { [weak self] in self?.keepAnswer(line, rect: rect) },
            copy: { [weak self] in
                UIPasteboard.general.string = line.answer
                self?.closeLiveMathCard()
                self?.mathToast(MathL10n.tr("Answer copied"))
            },
            hide: { [weak self] in
                self?.hiddenAnswers.insert(line.line)
                self?.closeLiveMathCard()
                self?.mathToast(MathL10n.tr("Answer hidden. It shows again when you come back to this page."), undo: {
                    self?.hiddenAnswers.remove(line.line)
                    self?.closeLiveMathCard()
                })
            },
            done: { [weak self] in self?.closeLiveMathCard() },
            typeInstead: { [weak self] in
                self?.closeLiveMathCard()
                self?.canvasSheet = .math(.typed)
            },
            editableValues: LiveMathCorrection.editableValues(for: line, in: liveMath.lines, corrections: liveMathCorrections),
            correctValue: { [weak self] symbol, value in
                self?.correctLiveMathValue(symbol: symbol, to: value, reopeningLine: line.line)
            }
        )
        if LumenFlags.shared.math, !isReadOnly, line.name == nil, line.uses.isEmpty,
           line.status == "syntax" || line.showsAnswer {
            card.review = { [weak self] in
                guard let self, !self.isReadOnly, self.liveMath.lines.contains(line) else { return }
                self.closeLiveMathCard()
                self.reviewedMathLine = line
            }
        }
        if LumenFlags.shared.math, !isReadOnly, !line.isError, !line.bbox.isEmpty {
            if !UserDefaults.standard.bool(forKey: "lumen.math.hintDismissed") {
                UserDefaults.standard.set(true, forKey: "lumen.math.hintDismissed")
            }
            // Ask the core for the ink only when a person opens the answer card.
            // A live correction remains separate from the typed formula route.
            if let picked = try? board?.selectRect(line.bbox, mostly: true, kinds: .all), !picked.strokes.isEmpty {
                card.readFormula = { [weak self] in
                    self?.closeLiveMathCard()
                    self?.canvasSheet = .math(.strokes(picked.strokes))
                }
            }
        }
        // Answers on this page, in reading order: the card steps through them (card A1, "1 / 8").
        let answers = canvas.pageView.liveMathLayer.answerRects.filter { !$0.line.isError }
        if !line.isError, answers.count > 1, let index = answers.firstIndex(where: { $0.line.line == line.line }) {
            card.position = (index, answers.count)
            card.step = { [weak self] delta in
                let next = index + delta
                guard answers.indices.contains(next) else { return }
                self?.canvasLiveMathTapped(answers[next].line, rect: answers[next].rect)
            }
        }
        if LumenFlags.shared.math {
            let room = canvas.bounds.height - canvas.safeAreaInsets.top - canvas.safeAreaInsets.bottom - 152
            canvas.showCard(LumenMathCard(card: card, availableHeight: room), under: rect)
        } else {
            canvas.showCard(card, under: rect)
        }
    }

    /// A live math toast, read out; with `undo` it has an Undo.
    private func mathToast(_ message: String, undo: (() -> Void)? = nil) {
        toast = EditorToast(message: message, actionTitle: undo == nil ? nil : MathL10n.tr("Undo"), perform: undo)
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    func closeLiveMathCard() {
        canvas?.closeCard()
        canvas?.pageView.liveMathLayer.ring(nil)
        canvas?.pageView.liveMathLayer.show(liveMath, hidden: hiddenAnswers, flash: false, answerColor: liveMathAnswerUIColor)
    }

    /// Keep as ink: the answer becomes normal strokes in the answer color,
    /// one undo step.
    func keepAnswer(_ line: LiveMathLine, rect: CGRect) {
        defer { closeLiveMathCard() }
        guard let board, ensureWritableLayer() else { return }
        let width: Float = 0.9
        let strokes = LiveMathInk.strokes(line.answer, at: .zero, height: rect.height, step: CGFloat(width))
        // Uses the configured answer pen color so kept ink matches the live-math answer it replaces.
        guard let fragment = Self.fragment(strokes, color: liveMathAnswerHex, width: width) else { return }
        do {
            let change = try board.paste(fragment, x: Float(rect.minX), y: Float(rect.minY))
            hiddenAnswers.insert(line.line)
            canvas?.apply(change)
            noteEdited(change)
            mathToast(MathL10n.tr("Kept as ink. It won't update any more."), undo: { [weak self] in
                self?.hiddenAnswers.remove(line.line)
                self?.undo()
            })
        } catch {
            report(error)
        }
    }

    /// A clipboard fragment (`.inkj`) of ballpoint strokes, origin at the top left.
    static func fragment(_ strokes: [[InkSample]], color: String, width: Float) -> String? {
        let points = strokes.flatMap { $0 }
        guard !points.isEmpty else { return nil }
        let maxX = points.map(\.x).max() ?? 0, maxY = points.map(\.y).max() ?? 0
        var list: [[String: Any]] = []
        for (i, stroke) in strokes.enumerated() where !stroke.isEmpty {
            var pts: [Int] = []
            var last = (0, 0)
            for p in stroke {
                let x = Int((p.x * 100).rounded()), y = Int((p.y * 100).rounded())
                pts += [x - last.0, y - last.1]
                last = (x, y)
            }
            list.append([
                "id": "s-k\(i)", "layer": "l-main", "z": "a\(i)", "tool": "ballpoint",
                "color": color, "width": Double(width), "layout": ["x", "y"], "encoding": "delta", "pts": pts,
            ])
        }
        let file: [String: Any] = [
            "format": "inkj", "version": 1,
            "page": ["id": "p-keep", "width": Double(maxX) + 1, "height": Double(maxY) + 1, "unit": "pt"],
            "strokes": list, "objects": [] as [Any],
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: file) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

/// What live math says on its own (AUD-21): no reader after the switch (T1),
/// and new answers for VoiceOver.
enum LiveMathNotice {
    /// The message after the page menu's switch moved to `mode`: none, unless
    /// live math is on and the handwriting couldn't be read.
    static func afterSwitch(to mode: LiveMathMode, couldRead: Bool) -> String? {
        guard mode != .off, !couldRead else { return nil }
        return MathL10n.tr("Live math needs handwriting recognition, which isn't available on this device.")
    }

    /// The reader ran, the page's text has a sum waiting for its answer, and live math made no line of it.
    static func couldntRead(text: String?, reading: LiveMathReading) -> Bool {
        guard reading.on, reading.lines.isEmpty, let text else { return false }
        return LiveMathTip.asksForAnswer(text)
    }

    /// "Answer 42" for each shown answer that changed in this reading.
    static func newAnswers(in reading: LiveMathReading, hidden: Set<Int>) -> [String] {
        reading.lines
            .filter { reading.updated.contains($0.line) && ($0.showsAnswer || $0.isError) && !hidden.contains($0.line) }
            .map { MathL10n.format("Answer %@", $0.shown) }
    }
}

/// The one-time "Turn on live math?" tip (live-math-answer.json, Off tip).
enum LiveMathTip {
    static let shownKey = "livemath.offTip.shown"

    /// Whether the tip may still show: once per device, and not with tips off.
    static func isDue(tipsOn: Bool, defaults: UserDefaults = .standard) -> Bool {
        tipsOn && !defaults.bool(forKey: shownKey)
    }

    static func markShown(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: shownKey)
    }

    /// A line of the page's text that is a sum waiting for its answer: a number, an operator and a final "=".
    static func asksForAnswer(_ text: String) -> Bool {
        text.split(whereSeparator: \.isNewline).contains { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasSuffix("="), line.count > 2 else { return false }
            let body = line.dropLast()
            guard !body.contains("="), body.contains(where: \.isNumber) else { return false }
            return body.contains { "+-−×x*/÷·".contains($0) }
        }
    }
}
