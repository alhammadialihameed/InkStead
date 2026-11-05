// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Transcripts of a notebook's recordings (AUD-08, AUD-11): the queue after
// a recording stops, the lasso's stretch of a recording and "Insert as text
// box".
extension NotebookEditorModel {
    var speechLibrary: SpeechLibraryBackend? { library as? SpeechLibraryBackend }

    /// The library path of a recording's audio file.
    func audioLibraryPath(_ recording: InkRecording) -> String {
        LibraryPath.join(LibraryPath.join(notebookPath, "audio"), recording.file)
    }

    /// What "After stop" asks for (AUD-01): transcribe at once, offer it, or nothing.
    func recordingStopped(_ recording: InkRecording) {
        guard speechLibrary != nil else { return }
        let path = audioLibraryPath(recording)
        switch AudioSettings.shared.afterStop {
        case .always:
            SpeechQueue.shared.queue(audioPath: path, user: false)
        case .ask:
            toast = EditorToast(
                message: AudioL10n.format("Recording saved (%@).", AudioTime.clock(recording.durationMs)),
                actionTitle: SpeechL10n.tr("Transcribe")
            ) {
                SpeechQueue.shared.queue(audioPath: path, user: true)
            }
        case .never:
            break
        }
    }

    func toggleTranscript() {
        audio.showsTranscript.toggle()
    }

    /// "Show in transcript" in the stroke menu: plays from the stroke and
    /// opens the transcript there.
    func showMenuInTranscript() {
        playFromMenu()
        audio.showsTranscript = true
    }

    /// When the lassoed ink was written in `recording` (AUD-11 point 4).
    func lassoRange(in recording: InkRecording) -> (fromMs: UInt64, toMs: UInt64)? {
        guard !canvasSelection.isEmpty, let page = page as? SpeechPageBackend else { return nil }
        return page.transcriptRange(ids: canvasSelection.ids, rec: recording.id)
    }

    /// "Insert as text box": the words, linked to their stretch of the
    /// recording through the box's `source` (ink-format.md).
    func insertTranscriptText(_ text: String, recording: InkRecording, fromMs: UInt64, toMs: UInt64) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isReadOnly else { return }
        let at = defaultInsertPoint
        let json = InkObject.json(type: "text", rect: CGRect(x: at.x, y: at.y, width: 320, height: 0), extra: [
            "h": NSNull(), "md": trimmed, "style": Self.defaultTextStyle,
            "source": ["rec": recording.id, "fromMs": fromMs, "toMs": toMs] as [String: Any],
        ])
        if addObject(json) != nil {
            toast = EditorToast(message: SpeechL10n.tr("Inserted as a text box with a time link."))
        }
    }
}
