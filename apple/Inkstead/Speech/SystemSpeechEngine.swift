// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import Foundation
import Speech

/// Apple's own speech recognizer as an engine for the core's queue: the
/// "On-device recognizer (Apple)" choice of the model setting (Q-AUD-6).
/// It runs on the device only (`requiresOnDeviceRecognition`), so no audio
/// leaves it; languages without an on-device model fail with a clear message
/// instead of falling back to Apple's servers.
final class SystemSpeechEngine: InkSpeechEngine, @unchecked Sendable {
    let engineID = "system"

    /// Callbacks arrive here, never on the main queue the caller may wait on.
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "org.inkstead.speech.system"
        queue.maxConcurrentOperationCount = 1
        return queue
    }()

    enum EngineError: LocalizedError {
        case notAllowed
        case unavailable(String)
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .notAllowed:
                SpeechL10n.tr("Speech recognition is off for Inkstead. You can turn it on in Settings.")
            case .unavailable(let language):
                SpeechL10n.format("The on-device recognizer does not know %@. Pick a Whisper model in Settings.", language)
            case .failed(let message):
                message
            }
        }
    }

    static var isAuthorized: Bool { SFSpeechRecognizer.authorizationStatus() == .authorized }

    /// Asks once; true when recognition may run.
    static func authorize() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return true
        case .denied, .restricted: return false
        default:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
            }
        }
    }

    /// Whether this device can recognize `code` without the network.
    static func supportsOnDevice(_ code: String) -> Bool {
        guard let recognizer = SFSpeechRecognizer(locale: locale(for: code)) else { return false }
        return recognizer.supportsOnDeviceRecognition
    }

    private static func locale(for code: String?) -> Locale {
        guard let code, !code.isEmpty, code != "auto" else { return AppSettings.shared.locale }
        return Locale(identifier: code)
    }

    func transcribe(samples: [Float], request: InkSpeechRequest) throws -> [InkSpeechSegment] {
        guard Self.isAuthorized else { throw EngineError.notAllowed }
        let locale = Self.locale(for: request.lang)
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition else {
            throw EngineError.unavailable(SpeechSettings.languageName(locale.language.languageCode?.identifier ?? ""))
        }
        recognizer.queue = queue
        guard !samples.isEmpty,
              let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return [] }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }

        let speech = SFSpeechAudioBufferRecognitionRequest()
        speech.requiresOnDeviceRecognition = true
        speech.shouldReportPartialResults = false
        speech.addsPunctuation = true
        speech.taskHint = .dictation
        if !request.prompt.isEmpty {
            // The note's vocabulary (AUD-08 "Use vocabulary from the note").
            speech.contextualStrings = request.prompt.split(whereSeparator: { $0 == "," || $0.isNewline })
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .prefix(100)
                .map { String($0) }
        }
        speech.append(buffer)
        speech.endAudio()

        let done = DispatchSemaphore(value: 0)
        let outcome = Atomic<Result<SFSpeechRecognitionResult?, Error>?>(nil)
        let task = recognizer.recognitionTask(with: speech) { result, error in
            if let result, result.isFinal {
                if outcome.value == nil { outcome.value = .success(result) }
                done.signal()
            } else if let error {
                if outcome.value == nil {
                    // "No speech detected" is an empty piece, not a failure.
                    let code = (error as NSError).code
                    outcome.value = code == 1110 ? .success(nil) : .failure(error)
                }
                done.signal()
            }
        }
        // A piece is at most 30 seconds; on-device recognition takes a few.
        if done.wait(timeout: .now() + 120) == .timedOut {
            task.cancel()
            throw EngineError.failed(SpeechL10n.tr("The on-device recognizer did not answer."))
        }
        switch outcome.value {
        case .success(let result?):
            return Self.segments(result, lang: locale.language.languageCode?.identifier ?? "")
        case .success(nil), nil:
            return []
        case .failure(let error):
            throw EngineError.failed(error.localizedDescription)
        }
    }

    /// One segment per sentence, a piece per word.
    static func segments(_ result: SFSpeechRecognitionResult, lang: String) -> [InkSpeechSegment] {
        var out: [InkSpeechSegment] = []
        var current: [InkSpeechPiece] = []
        func close() {
            guard let first = current.first, let last = current.last else { return }
            out.append(InkSpeechSegment(fromMs: first.fromMs, toMs: last.toMs, lang: lang, pieces: current))
            current = []
        }
        for part in result.bestTranscription.segments {
            let from = UInt64(max(0, part.timestamp) * 1000)
            let to = from + UInt64(max(0, part.duration) * 1000)
            // Confidence is 0 when the recognizer does not say.
            let p = part.confidence > 0 ? part.confidence : 0.9
            current.append(InkSpeechPiece(text: " " + part.substring, fromMs: from, toMs: to, p: p))
            if let end = part.substring.last, ".?!".contains(end) { close() }
        }
        close()
        return out
    }
}
