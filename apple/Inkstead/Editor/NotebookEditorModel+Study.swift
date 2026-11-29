// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import Vision

// M7 in the notebook (flow 6 "Make" and "Tape"): a lasso becomes a
// flashcard (LRN-06) or an occlusion card (LRN-07), quick mode makes one
// card from every two lassos, tape on a page turns into occlusion cards,
// and pages show which of their strokes became cards.

/// A side picked with the lasso: what the core needs and a picture of it.
struct LassoSide: Equatable {
    var selection: InkSelectionInfo
    var image: UIImage?

    static func == (a: LassoSide, b: LassoSide) -> Bool { a.selection == b.selection }
}

/// The card being made in the panel.
struct CardDraft: Equatable {
    enum AnswerMode: String, CaseIterable, Identifiable {
        case select, type, write
        var id: String { rawValue }
    }

    var question: LassoSide?
    var answerMode = AnswerMode.type
    var answer: LassoSide?
    var answerText = ""
    var convertQuestion = false
    var questionText = ""
    var convertAnswer = false
    var recognizedAnswer = ""
    var deckFile = ""
    var bothWays = false
    var quick = false
    /// The next lasso is the answer (Select on page, or quick mode).
    var waitingForAnswer = false
    var saving = false

    var ready: Bool {
        guard question != nil else { return false }
        switch answerMode {
        case .select: return answer != nil
        case .type: return !answerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .write: return true
        }
    }
}

/// The occlusion card being made over a lassoed picture.
struct OcclusionDraft: Equatable {
    var side: LassoSide
    var shapes: [OcclusionShape] = []
    var hideAll = true
    var deckFile = ""
}

extension NotebookEditorModel {
    // MARK: Pictures of strokes

    /// The selected strokes drawn on the page color, with a small margin.
    static func snapshot(_ strokes: [InkStroke], pageColor: UIColor = .white) -> UIImage? {
        guard let first = strokes.first else { return nil }
        let box = strokes.dropFirst().reduce(first.bbox) { $0.union($1.bbox) }.insetBy(dx: -6, dy: -6)
        guard box.width > 1, box.height > 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        return UIGraphicsImageRenderer(size: box.size, format: format).image { ctx in
            pageColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: box.size))
            ctx.cgContext.translateBy(x: -box.minX, y: -box.minY)
            let context = CanvasRenderContext()
            for stroke in strokes {
                CanvasRenderer.drawStroke(stroke, in: ctx.cgContext, context: context)
            }
        }
    }

    /// Reads handwriting in a picture with Vision (AUD-12 on iPad).
    static func readText(_ image: UIImage) async -> String {
        guard let cg = image.cgImage else { return "" }
        return await Task.detached {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = VisionLanguages.preferred
            try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }.value
    }

    /// The current lasso as a side of a card, or nil when it holds no ink.
    func lassoSide() -> LassoSide? {
        let strokes = selectedStrokes
        guard let page = currentPage, !strokes.isEmpty else { return nil }
        let box = strokes.dropFirst().reduce(strokes[0].bbox) { $0.union($1.bbox) }
        return LassoSide(
            selection: InkSelectionInfo(notebook: notebookID, page: page.id, strokes: strokes.map(\.id), bbox: box, png: nil),
            image: Self.snapshot(strokes)
        )
    }

    // MARK: Flashcards from a lasso (LRN-06)

    /// "Make flashcard": the lasso is the question; the panel opens.
    func startFlashcard() {
        guard let side = lassoSide() else {
            toast = EditorToast(message: SL.tr("Nothing selected"))
            return
        }
        var draft = cardDraft ?? CardDraft()
        if draft.deckFile.isEmpty {
            draft.deckFile = (try? library.study?.defaultDeckFile(notebook: notebookID)) ?? ""
        }
        draft.question = side
        draft.answer = nil
        draft.waitingForAnswer = draft.quick || draft.answerMode == .select
        if draft.waitingForAnswer { draft.answerMode = .select }
        cardDraft = draft
        clearSelection()
    }

    /// A lasso made while the panel is open: the answer, or in quick mode
    /// the next question.
    func lassoForCard() {
        guard var draft = cardDraft, let side = lassoSide() else { return }
        if draft.question == nil {
            draft.question = side
            draft.waitingForAnswer = true
            draft.answerMode = .select
        } else if draft.waitingForAnswer {
            draft.answer = side
            draft.waitingForAnswer = false
        } else {
            return
        }
        cardDraft = draft
        clearSelection()
        if draft.quick, draft.answer != nil {
            Task { await saveFlashcard(written: []) }
        }
    }

    /// On the main thread: what it changes is drawn (the count and "Made here").
    @MainActor
    func saveFlashcard(written: [WrittenStroke]) async {
        guard var draft = cardDraft, let question = draft.question, let study = library.study else { return }
        draft.saving = true
        cardDraft = draft
        if draft.convertQuestion && draft.questionText.isEmpty, let image = question.image {
            draft.questionText = await Self.readText(image)
        }
        let questionSide = InkCardSide.selection(question.selection, text: draft.convertQuestion ? draft.questionText : nil)
        let answerSide: InkCardSide
        switch draft.answerMode {
        case .select:
            guard let answer = draft.answer else { return }
            if draft.convertAnswer && draft.recognizedAnswer.isEmpty, let image = answer.image {
                draft.recognizedAnswer = await Self.readText(image)
            }
            answerSide = .selection(answer.selection, text: draft.convertAnswer ? draft.recognizedAnswer : nil)
        case .type:
            answerSide = .text(draft.answerText)
        case .write:
            answerSide = .written(written)
        }
        let card = NewInkCardInfo(
            question: questionSide, answer: answerSide, deckFile: draft.deckFile, bothWays: draft.bothWays,
            includeBackground: StudyPreferences.includeBackground
        )
        do {
            _ = try await Task.detached { try study.makeInkCard(card) }.value
            quickCards += 1
            refreshPageCards()
            if draft.quick {
                madeHere = QuickSteps.add(madeHere, MadeHereCard(question: question.image, answer: draft.answer?.image))
                // The next lasso is a question again.
                cardDraft = CardDraft(answerMode: .select, deckFile: draft.deckFile, bothWays: draft.bothWays, quick: true)
            } else {
                closeCardKeyboard()
                cardDraft = nil
                toast = EditorToast(message: SL.tr("Flashcard saved"))
            }
        } catch {
            draft.saving = false
            cardDraft = draft
            errorMessage = error.userMessage
        }
    }

    func endCards() {
        closeCardKeyboard()
        if quickCards > 0, cardDraft?.quick == true {
            toast = EditorToast(message: SL.tr("\(quickCards) cards made"))
        }
        cardDraft = nil
        quickCards = 0
        madeHere = []
    }

    /// Puts the keyboard away as the card panel closes. Its answer field had the focus and the keyboard stayed up over
    /// the lower page on the iPad, so the next lasso tap or tape stroke there landed on the keyboard, not the page.
    private func closeCardKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    // MARK: Occlusion cards (LRN-07)

    /// "Occlusion card": the lasso becomes the picture; its tape, if any,
    /// the first shapes.
    func startOcclusion() {
        let tape = selectedStrokes.filter { $0.style.tool == .tape }
        let ink = selectedStrokes.filter { $0.style.tool != .tape }
        guard let page = currentPage, let first = (ink.first ?? tape.first) else {
            toast = EditorToast(message: SL.tr("Nothing selected"))
            return
        }
        let all = ink + tape
        let box = all.dropFirst().reduce(first.bbox) { $0.union($1.bbox) }
        let side = LassoSide(
            selection: InkSelectionInfo(notebook: notebookID, page: page.id, strokes: ink.map(\.id), bbox: box, png: nil),
            image: Self.snapshot(ink.isEmpty ? all : ink)
        )
        // The core draws the picture around the ink only (with a margin of
        // 4 pt); the shapes are relative to that picture.
        let inkBox = (ink.isEmpty ? all : ink).dropFirst().reduce((ink.first ?? first).bbox) { $0.union($1.bbox) }.insetBy(dx: -4, dy: -4)
        let shapes = tape.enumerated().map { i, s in
            OcclusionShape(
                id: i + 1, shape: "rect",
                rect: CGRect(
                    x: (s.bbox.minX - inkBox.minX) / inkBox.width, y: (s.bbox.minY - inkBox.minY) / inkBox.height,
                    width: s.bbox.width / inkBox.width, height: s.bbox.height / inkBox.height
                ),
                d: "", label: nil
            )
        }
        occlusionDraft = OcclusionDraft(
            side: side, shapes: shapes,
            deckFile: (try? library.study?.defaultDeckFile(notebook: notebookID)) ?? ""
        )
        clearSelection()
    }

    /// On the main actor: after the cards are made it changes observable state and the page.
    @MainActor
    func saveOcclusion() async {
        guard let draft = occlusionDraft, let study = library.study, !draft.shapes.isEmpty else { return }
        let mode = draft.hideAll ? "hide-all-guess-one" : "hide-one-guess-one"
        let notebook = notebookID
        do {
            _ = try await Task.detached {
                try study.makeOcclusionCard(
                    image: .selection(draft.side.selection), masks: draft.shapes, mode: mode,
                    deckFile: draft.deckFile, notebook: notebook
                )
            }.value
            occlusionDraft = nil
            refreshPageCards()
            toast = EditorToast(message: SL.tr("\(draft.shapes.count) occlusion cards saved"))
        } catch {
            errorMessage = error.userMessage
        }
    }

    /// "Make occlusion cards from tape" for the whole page.
    func occlusionFromTape() {
        guard let page = currentPage, let study = library.study else { return }
        let count = tapeStrips
        do {
            let made = try study.occlusionFromTape(notebook: notebookID, page: page.id, deckFile: "", png: nil)
            tapeMade = made
            refreshPageCards()
            if showsTapeCard {
                // The tape card says what was made (Tape A2), and keeps Study them now.
                withInkAnimation(Tokens.Motion.select) { tapeCardsMade = count }
            }
            // Undo takes the cards out of their deck again (F6).
            toast = EditorToast(message: SL.tr("\(count) occlusion cards saved"), actionTitle: SL.tr("Undo")) { [weak self] in
                self?.undoTapeCards(made)
            }
        } catch {
            errorMessage = error.userMessage
        }
    }

    /// Undo on "4 occlusion cards saved": the block the tape made leaves its deck file.
    func undoTapeCards(_ made: MadeCardInfo) {
        do {
            _ = try library.study?.removeCard(deckFile: made.deckFile, block: made.block)
            if tapeMade == made {
                tapeMade = nil
                withInkAnimation(Tokens.Motion.select) { tapeCardsMade = nil }
            }
            refreshPageCards()
        } catch {
            errorMessage = error.userMessage
        }
    }

    /// "Tape" in the title bar: the card beside the page.
    func toggleTapeCard() {
        withInkAnimation(Tokens.Motion.panel) {
            showsTapeCard.toggle()
            tapeCardsMade = nil
        }
        if showsTapeCard {
            canvas?.pageView.onTapeChanged = { [weak self] open in self?.peeledTape = open }
            peeledTape = canvas?.pageView.openTapeCount ?? 0
        }
    }

    /// "Study them now" (Tape A3): a session of just the cards the tape made.
    func studyTapeCards() {
        guard let made = tapeMade else { return }
        let deck = OnlyMade.deckName(made.deckFile)
        let name = deck.isEmpty ? title : deck
        tapeSession = StudySessionRequest(deck: "", title: AO.tr("\(name), tape cards"), only: made)
        withInkAnimation(Tokens.Motion.panel) {
            showsTapeCard = false
            tapeCardsMade = nil
        }
    }

    /// "Peel all", or put the strips back once they are all off.
    func peelAllTape() {
        let open = peeledTape < tapeStrips
        canvas?.pageView.setAllTape(open: open)
    }

    // MARK: Lasso picks cards (Make A1)

    /// The lasso tool, with each lasso opening the card panel.
    func toggleLassoCards() {
        if lassoPicksCards {
            lassoPicksCards = false
            return
        }
        selectTool(.lasso)
        lassoPicksCards = true
        toast = EditorToast(message: SL.tr("Lasso a question, then its answer"))
    }

    /// A lasso while "Lasso picks cards" is on and no card is open.
    func lassoPickedCard() {
        guard lassoPicksCards, cardDraft == nil, !canvasSelection.strokes.isEmpty else { return }
        startFlashcard()
    }

    // MARK: Cards on this page

    /// The tape strips of the page now open, for "Tape" in the title bar.
    func countTape() {
        let count = (canvas?.pageView.allStrokes ?? []).filter { $0.style.tool == .tape }.count
        if count != tapeStrips { tapeStrips = count }
        if count == 0, showsTapeCard { showsTapeCard = false }
    }

    /// The card icons and the tape count of the page now open. Called on the main thread; the task
    /// that puts the icons on the page after reading them is on the main actor too (in Swift 5 mode a
    /// plain `Task` in a nonisolated method runs on the global executor, and the page view is UIKit).
    func refreshPageCards() {
        hookKeptCanvas()
        guard let study = library.study, let page = currentPage else { return }
        let notebook = notebookID
        let pageID = page.id
        tapeStrips = (canvas?.pageView.allStrokes ?? []).filter { $0.style.tool == .tape }.count
        peeledTape = canvas?.pageView.openTapeCount ?? 0
        if tapeStrips == 0 { showsTapeCard = false }
        Task { @MainActor [weak self] in
            let marks = await Task.detached { (try? study.pageCardMarks(notebook: notebook, page: pageID)) ?? [] }.value
            guard let self, self.currentPage?.id == pageID else { return }
            self.pageCardMarks = marks
            if StudyPreferences.showCardIcons {
                self.canvas?.pageView.setCardMarks(marks.map(\.bbox))
            } else {
                self.canvas?.pageView.setCardMarks([])
            }
        }
    }
}

/// A notebook to open with "Lasso picks cards" on, from Study's "Make cards".
@MainActor
enum CardLasso {
    static var pending: String?
}

/// Settings of LRN-06 kept on this device.
enum StudyPreferences {
    static var includeBackground: Bool { UserDefaults.standard.bool(forKey: "study.includeBackground") }
    static var showCardIcons: Bool { UserDefaults.standard.flag("study.showCardIcons", default: true) }
}

/// The app's language first, then English, for Vision.
enum VisionLanguages {
    static var preferred: [String] {
        var langs = [AppSettings.shared.locale.identifier(.bcp47)]
        if !langs.contains(where: { $0.hasPrefix("en") }) { langs.append("en-US") }
        return langs
    }
}
