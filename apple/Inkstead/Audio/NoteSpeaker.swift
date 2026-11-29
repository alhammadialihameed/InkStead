// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation

// Listen to a note (AUD-26) with the device's own voices: the core makes the
// script (one utterance per paragraph, heading or list item, each with its
// language; maths as words), this service reads it with
// `AVSpeechSynthesizer` and writes the spoken version to an M4A file with
// `write(_:toBufferCallback:)` for "Save as recording". The player and its
// controls are AUD-05's (Phase 4).
//
// Privacy: the system voices run on the device and work offline; nothing
// is sent anywhere.

/// One piece the voice reads, as the core's `listen_script` gives it.
struct ListenUtterance: Equatable {
    var text: String
    /// `ar`, `nl`, `en`, or empty for the note's language.
    var lang: String
    /// 0 or 1: the voice in a conversation.
    var speaker: UInt8 = 0
    var heading = false
}

/// A voice of this device, for the core's `pick_voice`.
struct ListenVoice: Equatable {
    var id: String
    /// BCP 47, `nl-NL`.
    var lang: String
    /// 1 default, 2 enhanced, 3 premium.
    var quality: UInt32
}

enum NoteSpeakerError: LocalizedError {
    /// No voice is installed for the language. iOS has no public link to its voice settings (App-Prefs is private),
    /// so the message names the path, in the system's own words for iOS 26 (iPhone User Guide, "Hear iPhone speak
    /// the screen, selected text, and typing feedback": Accessibility › Read & Speak › Voices; AUD-26).
    case noVoice(String)
    case nothingToRead
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .noVoice(let lang):
            AudioL10n.format("No voice is installed for %@. Add one in Settings › Accessibility › Read & Speak › Voices.",
                             Self.languageName(lang))
        case .nothingToRead: AudioL10n.tr("There is nothing to read.")
        case .writeFailed: AudioL10n.tr("The spoken version could not be saved.")
        }
    }

    /// "Dutch" for `nl-NL`, in the app's language; the code itself when the system has no name for it.
    static func languageName(_ lang: String) -> String {
        let code = Locale(identifier: lang).language.languageCode?.identifier ?? lang
        return AppSettings.shared.locale.localizedString(forLanguageCode: code) ?? lang
    }
}

final class NoteSpeaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    /// Called after each utterance with its index, for the player's position.
    var onUtterance: ((Int) -> Void)?
    var onFinish: (() -> Void)?
    private var spoken: [AVSpeechUtterance] = []

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// The voices of this device.
    static func voices() -> [ListenVoice] {
        AVSpeechSynthesisVoice.speechVoices().map {
            ListenVoice(id: $0.identifier, lang: $0.language, quality: quality($0.quality))
        }
    }

    static func quality(_ q: AVSpeechSynthesisVoiceQuality) -> UInt32 {
        switch q {
        case .premium: 3
        case .enhanced: 2
        default: 1
        }
    }

    /// The system speed for a player speed of `speed` (0.5 to 2.0, 1 is the
    /// system default).
    static func rate(_ speed: Float) -> Float {
        let s = min(max(speed, 0.5), 2.0)
        let base = AVSpeechUtteranceDefaultSpeechRate
        let r = s >= 1
            ? base + (AVSpeechUtteranceMaximumSpeechRate - base) * (s - 1)
            : AVSpeechUtteranceMinimumSpeechRate + (base - AVSpeechUtteranceMinimumSpeechRate) * (s - 0.5) * 2
        return min(max(r, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
    }

    /// The utterances for `script`. `voice(lang, speaker)` gives the voice id
    /// (from the core's `pick_voice`); a language without one throws
    /// `noVoice`.
    static func utterances(
        _ script: [ListenUtterance], speed: Float, voice: (String, UInt8) -> String?
    ) throws -> [AVSpeechUtterance] {
        guard !script.isEmpty else { throw NoteSpeakerError.nothingToRead }
        return try script.map { piece in
            guard let id = voice(piece.lang, piece.speaker), let v = AVSpeechSynthesisVoice(identifier: id) else {
                throw NoteSpeakerError.noVoice(piece.lang)
            }
            let u = AVSpeechUtterance(string: piece.text)
            u.voice = v
            u.rate = rate(speed)
            u.postUtteranceDelay = piece.heading ? 0.6 : 0.25
            return u
        }
    }

    /// Reads `script` aloud.
    func speak(_ script: [ListenUtterance], speed: Float, voice: (String, UInt8) -> String?) throws {
        stop()
        spoken = try Self.utterances(script, speed: speed, voice: voice)
        for u in spoken {
            synthesizer.speak(u)
        }
    }

    func pause() { synthesizer.pauseSpeaking(at: .word) }
    func resume() { synthesizer.continueSpeaking() }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        spoken.removeAll()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        guard let i = spoken.firstIndex(where: { $0 === utterance }) else { return }
        onUtterance?(i)
        if i == spoken.count - 1 { onFinish?() }
    }

    // MARK: Save as recording

    private var writer: SpokenFileWriter?

    /// Writes the spoken version of `script` to `url` (an `.m4a`, AAC-LC
    /// 64 kbps mono), then calls `done` on the main queue. Hand the file to
    /// the core's `importSpokenRecording`.
    func write(
        _ script: [ListenUtterance], speed: Float, voice: (String, UInt8) -> String?, to url: URL,
        done: @escaping (Result<URL, Error>) -> Void
    ) {
        // A file that failed halfway is removed: it holds the note's spoken text, unencrypted.
        let finish: (Result<URL, Error>) -> Void = { result in
            if case .failure = result { try? FileManager.default.removeItem(at: url) }
            done(result)
        }
        do {
            let list = try Self.utterances(script, speed: speed, voice: voice)
            let writer = SpokenFileWriter(url: url, synthesizer: AVSpeechSynthesizer(), utterances: list) {
                [weak self] result in
                self?.writer = nil
                DispatchQueue.main.async { finish(result) }
            }
            self.writer = writer
            writer.next()
        } catch {
            finish(.failure(error))
        }
    }
}

/// Writes utterances one after another into one AAC file.
private final class SpokenFileWriter {
    private let url: URL
    private let synthesizer: AVSpeechSynthesizer
    private var utterances: [AVSpeechUtterance]
    private let done: (Result<URL, Error>) -> Void
    private var file: AVAudioFile?
    private var converter: AVAudioConverter?
    private var failed = false

    init(url: URL, synthesizer: AVSpeechSynthesizer, utterances: [AVSpeechUtterance], done: @escaping (Result<URL, Error>) -> Void) {
        self.url = url
        self.synthesizer = synthesizer
        self.utterances = utterances
        self.done = done
    }

    func next() {
        guard !failed else { return }
        guard !utterances.isEmpty else {
            file = nil
            done(.success(url))
            return
        }
        let u = utterances.removeFirst()
        synthesizer.write(u) { [weak self] buffer in
            guard let self else { return }
            guard let pcm = buffer as? AVAudioPCMBuffer, pcm.frameLength > 0 else {
                // An empty buffer ends the utterance.
                self.next()
                return
            }
            self.append(pcm)
        }
    }

    private func append(_ pcm: AVAudioPCMBuffer) {
        do {
            if file == nil {
                let settings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: pcm.format.sampleRate,
                    AVNumberOfChannelsKey: 1,
                    AVEncoderBitRateKey: 64_000,
                ]
                file = try AVAudioFile(
                    forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            }
            guard let file else { throw NoteSpeakerError.writeFailed }
            if pcm.format == file.processingFormat {
                try file.write(from: pcm)
                return
            }
            // Another voice may speak in another format.
            if converter?.inputFormat != pcm.format {
                converter = AVAudioConverter(from: pcm.format, to: file.processingFormat)
            }
            guard let converter,
                  let out = AVAudioPCMBuffer(
                    pcmFormat: file.processingFormat,
                    frameCapacity: AVAudioFrameCount(
                        Double(pcm.frameLength) * file.processingFormat.sampleRate / pcm.format.sampleRate) + 1024)
            else { throw NoteSpeakerError.writeFailed }
            var fed = false
            var error: NSError?
            converter.convert(to: out, error: &error) { _, status in
                if fed {
                    status.pointee = .noDataNow
                    return nil
                }
                fed = true
                status.pointee = .haveData
                return pcm
            }
            if let error { throw error }
            try file.write(from: out)
        } catch {
            failed = true
            synthesizer.stopSpeaking(at: .immediate)
            file = nil  // closes it, so the caller can remove it
            done(.failure(error))
        }
    }
}
