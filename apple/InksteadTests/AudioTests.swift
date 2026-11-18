// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import XCTest
@testable import Inkstead

/// Recording and playback (M5, AUD-01 to AUD-06): the ADTS writer, the
/// encoder, times, speeds, underlines and the core's audio calls.
final class AudioTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-audio-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
        super.tearDown()
    }

    // MARK: ADTS and encoding

    func testADTSHeaderForAACLCAt48kMono() {
        // 7 + 300 bytes = 307 = 0b1_0011_0011.
        let header = ADTSWriter.header(payload: 300, sampleRate: 48_000, channels: 1)
        XCTAssertEqual(header, [0xFF, 0xF1, 0x4C, 0x40, 0x26, 0x7F, 0xFC])
        // The frame length comes back out of bytes 3 to 5.
        let length = (Int(header[3] & 0x3) << 11) | (Int(header[4]) << 3) | (Int(header[5]) >> 5)
        XCTAssertEqual(length, 307)
    }

    /// One second of a tone becomes an ADTS file the system reads back with
    /// about one second of audio, and the chunk moves on when it is full.
    func testEncoderWritesReadableADTSAndRotatesChunks() throws {
        let first = folder.appendingPathComponent("r_test.000.aac.part").path
        let second = folder.appendingPathComponent("r_test.001.aac.part").path
        let writer = try ADTSWriter(path: first)
        let format = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false))
        let encoder = try AACEncoder(input: format, bitrate: 64_000, writer: writer, chunkMs: 600)
        var rotations = 0
        encoder.nextChunk = {
            rotations += 1
            return rotations == 1 ? second : nil
        }
        var phase: Float = 0
        for _ in 0..<(48_000 / 2048 + 1) {
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2048))
            buffer.frameLength = 2048
            for i in 0..<2048 {
                buffer.floatChannelData![0][i] = 0.4 * sin(phase)
                phase += 2 * .pi * 440 / 48_000
            }
            encoder.append(buffer)
        }
        encoder.finish()

        XCTAssertGreaterThanOrEqual(rotations, 1)
        var seconds = 0.0
        for path in [first, second] {
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            XCTAssertEqual(Array(data.prefix(2)), [0xFF, 0xF1], "every chunk starts with an ADTS header")
            let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
            XCTAssertEqual(file.fileFormat.sampleRate, 48_000)
            XCTAssertEqual(file.fileFormat.channelCount, 1)
            seconds += Double(file.length) / file.fileFormat.sampleRate
        }
        XCTAssertEqual(seconds, 1.0, accuracy: 0.15)
    }

    // MARK: Times and settings

    func testClockLabels() {
        let en = Locale(identifier: "en_US")
        XCTAssertEqual(AudioTime.clock(0, locale: en), "0:00")
        XCTAssertEqual(AudioTime.clock(9_999, locale: en), "0:09")
        XCTAssertEqual(AudioTime.clock(754_120, locale: en), "12:34")
        XCTAssertEqual(AudioTime.clock(3_723_000, locale: en), "1:02:03")
    }

    func testSpeedStepsCycleThroughEveryPlatformStep() {
        XCTAssertEqual(AudioSettings.speeds, [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 3])
        var speed: Float = 1
        var seen: [Float] = []
        for _ in AudioSettings.speeds {
            speed = AudioSettings.nextSpeed(after: speed)
            seen.append(speed)
        }
        XCTAssertEqual(Set(seen), Set(AudioSettings.speeds))
        XCTAssertEqual(speed, 1)
        XCTAssertEqual(AudioSettings.nextSpeed(after: 3), 0.5)
    }

    func testSettingsDefaultsFollowTheSpec() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "audio-tests-\(UUID().uuidString)"))
        let settings = AudioSettings(defaults: defaults)
        XCTAssertEqual(settings.quality, .standard)
        XCTAssertEqual(settings.quality.bitrate, 64_000)
        XCTAssertEqual(settings.afterStop, .ask)
        XCTAssertTrue(settings.showsNotice)
        XCTAssertEqual(settings.resumeAfterCall, .ask)
        XCTAssertTrue(settings.longRecordings)
        XCTAssertEqual(settings.askAfterHours, 4)
        XCTAssertEqual(settings.leadInMs, 2_000)
        XCTAssertEqual(settings.skipMs, 15_000)
        XCTAssertTrue(settings.keepPlaying)
        settings.leadInSeconds = 5
        XCTAssertEqual(AudioSettings(defaults: defaults).leadInSeconds, 5)
    }

    /// #256: the old Resume after a call switch and Speech quality carry over to the flow 8 settings.
    func testOlderAudioSettingsCarryOver() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "audio-tests-\(UUID().uuidString)"))
        defaults.set(false, forKey: "audio.autoResume")
        defaults.set("speech", forKey: "audio.quality")
        var settings = AudioSettings(defaults: defaults)
        XCTAssertEqual(settings.resumeAfterCall, .never)
        XCTAssertEqual(settings.quality, .standard)
        settings.resumeAfterCall = .always
        settings.longRecordings = false
        settings = AudioSettings(defaults: defaults)
        XCTAssertEqual(settings.resumeAfterCall, .always)
        XCTAssertFalse(settings.longRecordings)
        settings.restoreDefaults()
        XCTAssertEqual(settings.resumeAfterCall, .ask)
        XCTAssertTrue(settings.longRecordings)
        XCTAssertEqual(AudioSettings.qualityChoices, [.standard, .high])
        XCTAssertEqual(AudioSettings.skipChoices, [10, 15, 30])
    }

    func testDefaultTitleNamesTheDateAndTime() throws {
        var components = DateComponents()
        components.year = 2026
        components.month = 10
        components.day = 25
        components.hour = 9
        components.minute = 14
        let date = try XCTUnwrap(Calendar.current.date(from: components))
        // AUD-01: "Recording Oct 25, 2026, 09:14"; the word comes from the app's language.
        let title = AudioSettings.defaultTitle(at: date, locale: Locale(identifier: "en_US"))
        XCTAssertTrue(title.hasSuffix(" Oct 25, 2026, 09:14"), title)
        let dutch = AudioSettings.defaultTitle(at: date, locale: Locale(identifier: "nl_NL"))
        XCTAssertTrue(dutch.hasSuffix(" 25 okt 2026, 09:14"), dutch)
        XCTAssertFalse(AudioSettings.defaultTitle(at: date, locale: Locale(identifier: "ar")).contains("\u{2068}"))
    }

    // MARK: Underlines

    func testUnderlinesJoinStrokesOnOneLine() {
        let line = [
            CGRect(x: 10, y: 100, width: 30, height: 20),
            CGRect(x: 45, y: 102, width: 30, height: 18),
            CGRect(x: 80, y: 98, width: 20, height: 24),
        ]
        let below = CGRect(x: 10, y: 160, width: 60, height: 20)
        let far = CGRect(x: 400, y: 100, width: 30, height: 20)
        let lines = InkPageView.underlines(line + [below, far])
        XCTAssertEqual(lines.count, 3)
        let first = lines.first { $0.minX == 10 && $0.minY < 110 }
        XCTAssertEqual(first?.maxX, 100)
    }

    // MARK: The core

    /// Records a second of audio with a stroke, as the editor does, then
    /// checks the recording, the tap, replay, time links and the trash.
    func testRecordTapReplayAndDelete() throws {
        let path = folder.appendingPathComponent("Library", isDirectory: true).path(percentEncoded: false)
        let library = try CoreBridge.openLibrary(path: path)
        let audio = try XCTUnwrap(library as? AudioLibraryBackend)
        let item = try library.createNotebook(title: "Biology")
        let notebook = try library.openNotebook(id: item.id)
        let book = try XCTUnwrap(notebook as? AudioNotebookBackend)
        let pageID = try XCTUnwrap(notebook.pages().first?.id)
        let page = try notebook.openPage(id: pageID)

        let start = try audio.startRecording(notebookID: item.id, title: "Lecture", bitrate: 64_000, pageID: pageID)
        defer { try? audio.cancelRecording() }
        XCTAssertEqual(audio.recordingStatus()?.id, start.id)
        XCTAssertGreaterThan(start.chunkMs, 0)

        let format = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false))
        let encoder = try AACEncoder(input: format, bitrate: 64_000, writer: ADTSWriter(path: start.chunkPath), chunkMs: start.chunkMs)
        for _ in 0..<24 {
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2048))
            buffer.frameLength = 2048
            for i in 0..<2048 { buffer.floatChannelData![0][i] = Float.random(in: -0.2...0.2) }
            encoder.append(buffer)
        }
        let points = (0..<10).map { i in
            InkSample(x: 50 + Float(i) * 5, y: 100, pressure: 0.5, altitude: 1, azimuth: 0.8, tMs: UInt32(i * 10))
        }
        let stroke = try page.addStroke(style: InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.5), points: points)
        let mark = try audio.markRecording(label: "")
        try audio.labelRecordingMark(atMs: mark, label: "Exam material")
        encoder.finish()

        let recording = try audio.stopRecording()
        XCTAssertNil(audio.recordingStatus())
        XCTAssertEqual(recording.title, "Lecture")
        XCTAssertEqual(book.recordings().map(\.id), [recording.id])
        XCTAssertTrue(FileManager.default.fileExists(atPath: try book.audioPath(rec: recording.id)))
        XCTAssertEqual(recording.events.first(where: \.isPage)?.detail, pageID)

        guard !library.isStub else { return }
        XCTAssertEqual(Double(recording.durationMs), 1_045, accuracy: 120)
        XCTAssertEqual(recording.markers.first?.detail, "Exam material")
        let pageAudio = try XCTUnwrap(page as? AudioPageBackend)
        XCTAssertEqual(pageAudio.stampedItems().map(\.id), [stroke.id])
        let hit = try XCTUnwrap(pageAudio.audioHit(x: 60, y: 104, leadMs: 2_000))
        XCTAssertEqual(hit.id, stroke.id)
        XCTAssertEqual(hit.rec, recording.id)
        XCTAssertNil(pageAudio.audioHit(x: 400, y: 600, leadMs: 2_000))

        var settings = book.audioReplay()
        XCTAssertEqual(settings.mode, .follow)
        settings.mode = .buildUp
        try book.setAudioReplay(settings)
        XCTAssertEqual(book.audioReplay().mode, .buildUp)
        let before = pageAudio.audioReplay(rec: recording.id, atMs: 0, settings: book.audioReplay())
        XCTAssertEqual(before.first { $0.id == stroke.id }?.visible, hit.atMs == 0)
        let after = pageAudio.audioReplay(rec: recording.id, atMs: recording.durationMs, settings: book.audioReplay())
        XCTAssertEqual(after.first { $0.id == stroke.id }?.visible, true)

        let link = try audio.audioTimeLink(notebookPath: "Biology.ink", rec: recording.id, ext: "m4a", atMs: 754_120)
        XCTAssertEqual(link, "[[Biology.ink/audio/\(recording.id).m4a#t=754|12:34]]")
        let parsed = try XCTUnwrap(audio.parseAudioTimeLink(link))
        XCTAssertEqual(parsed.rec, recording.id)
        XCTAssertEqual(parsed.atMs, 754_000)
        XCTAssertNil(audio.parseAudioTimeLink("[[Some note]]"))
        let moments = try book.recordingMoments(rec: recording.id)
        XCTAssertEqual(audio.followPage(moments, atMs: 0), pageID)

        try audio.setPlaybackPosition(rec: recording.id, atMs: 500)
        XCTAssertEqual(try audio.playbackPosition(rec: recording.id), 500)

        let renamed = try book.renameRecording(recording.id, title: "Cell division")
        XCTAssertEqual(renamed.title, "Cell division")
        XCTAssertEqual(audio.audioUsage().first?.recordings, 1)

        let trashed = try audio.deleteRecording(notebookID: item.id, rec: recording.id, removeTimestamps: true)
        XCTAssertTrue(book.recordings().isEmpty)
        XCTAssertTrue(pageAudio.stampedItems().isEmpty)
        _ = try library.restoreTrash(id: trashed.id)
        XCTAssertEqual(book.recordings().count, 1)
    }

    /// An M4A made by the system goes in as it is; a WAV is converted first.
    func testImportKeepsM4AAndConvertsWAV() async throws {
        let path = folder.appendingPathComponent("Library", isDirectory: true).path(percentEncoded: false)
        let library = try CoreBridge.openLibrary(path: path)
        let audio = try XCTUnwrap(library as? AudioLibraryBackend)
        let item = try library.createNotebook(title: "Imports")
        let book = try XCTUnwrap(library.openNotebook(id: item.id) as? AudioNotebookBackend)

        let wav = folder.appendingPathComponent("talk.wav")
        try writeTone(to: wav, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
        ])
        let m4a = folder.appendingPathComponent("tone.m4a")
        try writeTone(to: m4a, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64_000,
        ])

        let kept = try await AudioImport.run(m4a, notebookID: item.id, library: audio)
        XCTAssertEqual(kept.title, "tone")
        XCTAssertTrue(kept.isImport)
        let converted = try await AudioImport.run(wav, notebookID: item.id, library: audio)
        XCTAssertEqual(converted.title, "talk")
        XCTAssertEqual(converted.fileExtension, "m4a")
        XCTAssertEqual(book.recordings().count, 2)
        if !library.isStub {
            XCTAssertEqual(converted.originalName, "talk.wav")
            XCTAssertEqual(Double(converted.durationMs), 1_000, accuracy: 150)
        }
    }

    private func writeTone(to url: URL, settings: [String: Any]) throws {
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let format = file.processingFormat
        let frames = AVAudioFrameCount(format.sampleRate)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        buffer.frameLength = frames
        for i in 0..<Int(frames) {
            buffer.floatChannelData![0][i] = 0.3 * sin(Float(i) * 2 * .pi * 330 / Float(format.sampleRate))
        }
        try file.write(from: buffer)
    }
}
