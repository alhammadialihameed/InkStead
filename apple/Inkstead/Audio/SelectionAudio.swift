// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Flow 5 on lassoed ink and in the stroke menu: the "Said at" chip with
// Play this part, Show in transcript, Make flashcard and Clear selection
// over ink written while recording, and the stroke menu's Select strokes
// and Make flashcard.

/// Lassoed ink that was written while a recording of this notebook ran.
struct SelectionMoment: Equatable {
    var recording: InkRecording
    /// The earliest moment of the lassoed ink in the recording.
    var atMs: UInt64
}

/// The ink on the same line as a stroke, written in the same stretch of
/// the recording: what "Select strokes" picks.
enum StrokeLine {
    /// Within this much of the stroke's time.
    static let windowMs: UInt64 = 60_000

    static func ids(around id: String, items: [InkStampedItem], boxes: [String: CGRect]) -> [String] {
        guard let hit = boxes[id], let at = items.first(where: { $0.id == id })?.atMs else { return [id] }
        let band = max(hit.height, 28)
        let picked = items.filter { item in
            guard let box = boxes[item.id] else { return false }
            let near = item.atMs + windowMs >= at && item.atMs <= at + windowMs
            return near && abs(box.midY - hit.midY) <= band
        }.map(\.id)
        return picked.contains(id) ? picked : [id] + picked
    }
}

/// The chip's line, as the prototype computes it: the times of the passages
/// said while the ink was written, else when the ink was written.
enum SaidAt {
    /// The passages spoken while the lassoed ink was written: the ones the
    /// transcript panel lists for the same selection.
    static func passages(
        _ passages: [TranscriptPanel.Passage], range: (fromMs: UInt64, toMs: UInt64)?
    ) -> [TranscriptPanel.Passage] {
        guard let range else { return [] }
        return passages.filter { $0.overlaps(range) }
    }

    /// "Said at 0:12, 0:37", or "Written at 0:37".
    static func line(passageStarts: [UInt64], writtenAtMs: UInt64) -> String {
        guard !passageStarts.isEmpty else {
            return AudioL10n.format("Written at %@", AudioTime.clock(writtenAtMs))
        }
        let times = passageStarts.sorted().map { AudioTime.clock($0) }.joined(separator: AudioL10n.tr(", "))
        return AudioL10n.format("Said at %@", times)
    }

    /// Where "Play this part" starts: the first passage said then, or a
    /// lead-in before the ink was written.
    static func playFrom(passageStarts: [UInt64], writtenAtMs: UInt64, leadInMs: UInt64) -> UInt64 {
        passageStarts.min() ?? (writtenAtMs > leadInMs ? writtenAtMs - leadInMs : 0)
    }
}

extension NotebookEditorModel {
    /// The recording moment of the lassoed ink, or nil when none of it was
    /// written while one of this notebook's recordings ran.
    var selectionMoment: SelectionMoment? {
        let selection = canvasSelection
        guard !selection.isEmpty, hasAudio, !isRecordingHere else { return nil }
        let recordings = audio.recordings
        if let cached = selectionMomentCache, cached.selection == selection, cached.recordings == recordings.map(\.id) {
            return cached.moment
        }
        let ids = Set(selection.ids)
        let items = (audioPage?.stampedItems() ?? []).filter { ids.contains($0.id) }
        var moment: SelectionMoment?
        if let first = items.filter({ item in recordings.contains { $0.id == item.rec } }).min(by: { $0.atMs < $1.atMs }),
           let recording = recordings.first(where: { $0.id == first.rec }) {
            moment = SelectionMoment(recording: recording, atMs: first.atMs)
        }
        selectionMomentCache = (selection, recordings.map(\.id), moment)
        return moment
    }

    /// "Show in transcript" on the chip: the transcript of that recording.
    func showSelectionInTranscript(_ moment: SelectionMoment) {
        if playerRecording?.id != moment.recording.id { select(moment.recording) }
        audio.showsTranscript = true
    }

    // MARK: Stroke menu

    /// Make flashcard in the stroke menu needs the study cards and the canvas.
    var canMakeCardFromMenu: Bool { hasCanvas && library.study != nil && !isReadOnly }

    /// "Select strokes": the line of ink under the finger, written in the
    /// same stretch of the recording, becomes the lasso selection, as the
    /// prototype selects the line.
    func selectStrokesFromMenu() {
        guard let menu = audio.menu, let canvas else { return }
        audio.menu = nil
        if tool != .lasso { selectTool(.lasso) }
        let items = (audioPage?.stampedItems() ?? []).filter { $0.rec == menu.hit.rec }
        var boxes: [String: CGRect] = [:]
        for item in items {
            if let stroke = canvas.pageView.stroke(item.id) {
                boxes[item.id] = stroke.bbox
            } else if let object = canvas.pageView.object(item.id) {
                boxes[item.id] = canvas.pageView.itemBounds(of: object)
            }
        }
        let ids = StrokeLine.ids(around: menu.hit.id, items: items, boxes: boxes)
        let objects = ids.filter { canvas.pageView.object($0) != nil }
        canvas.pageView.select(InkSelection(strokes: ids.filter { !objects.contains($0) }, objects: objects))
    }

    /// "Make flashcard": a card from the ink under the finger.
    func makeCardFromMenu() {
        selectStrokesFromMenu()
        startFlashcard()
    }
}

/// Over lassoed ink written while recording (the prototype's lasso bar):
/// "Said at 0:12, 0:37" or "Written at 0:37" on the accent container, then
/// Play this part, Show in transcript, Make flashcard and Clear selection.
struct SelectionAudioBar: View {
    let model: NotebookEditorModel
    let moment: SelectionMoment

    @State private var starts: [UInt64] = []

    @Environment(\.inkColors) private var colors

    private var line: String { SaidAt.line(passageStarts: starts, writtenAtMs: moment.atMs) }

    var body: some View {
        HStack(spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: "waveform")
                    .font(.footnote.weight(.semibold))
                    .accessibilityHidden(true)
                Text(verbatim: line)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                    .accessibilityIdentifier("selection.saidAt")
            }
            .foregroundStyle(colors.onAccentContainer)
            .padding(.horizontal, 10)
            .frame(minHeight: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(colors.accentContainer))
            .padding(.trailing, 4)
            icon("play.fill", label: AudioL10n.tr("Play this part"), id: "selection.playPart") {
                let from = SaidAt.playFrom(passageStarts: starts, writtenAtMs: moment.atMs, leadInMs: AudioSettings.shared.leadInMs)
                if !model.audio.panelOpen { model.openAudioPanel() }
                model.play(moment.recording, from: from)
            }
            if model.speechLibrary != nil {
                icon("text.quote", label: SpeechL10n.tr("Show in transcript"), id: "selection.transcript", isOn: model.audio.showsTranscript) {
                    model.showSelectionInTranscript(moment)
                }
            }
            if model.canMakeCardFromMenu {
                icon("rectangle.on.rectangle", label: SL.tr("Make flashcard"), id: "selection.audioCard") {
                    model.startFlashcard()
                }
            }
            icon("xmark", label: AudioL10n.tr("Clear selection"), id: "selection.clearAudio") {
                model.clearSelection()
            }
        }
        .padding(5)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colors.outline))
        .shadow(color: .black.opacity(0.12), radius: 14, y: 10)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("selection.audio")
        .task(id: "\(moment.recording.id)|\(model.canvasSelection.ids.joined(separator: ","))") { await loadPassages() }
    }

    /// The transcript's passages said while the ink was written; none
    /// without a transcript.
    private func loadPassages() async {
        guard let library = model.speechLibrary else {
            starts = []
            return
        }
        let path = model.audioLibraryPath(moment.recording)
        let range = model.lassoRange(in: moment.recording)
        let pause = SpeechSettings.shared.pauseMs
        let transcript = await Task.detached(priority: .userInitiated) {
            (try? library.transcript(audioPath: path, pauseMs: pause)) ?? nil
        }.value
        guard let transcript, !transcript.cues.isEmpty else {
            starts = []
            return
        }
        starts = SaidAt.passages(TranscriptPanel.paragraphs(transcript), range: range).map(\.startMs)
    }

    private func icon(_ symbol: String, label: String, id: String, isOn: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(isOn ? colors.onAccentContainer : colors.onSurface)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(isOn ? colors.accentContainer : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier(id)
    }
}
