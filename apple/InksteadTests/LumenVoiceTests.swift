// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The Lumen look of voice: behind its own flag (off by default), presentation only. The Lumen file reaches no audio
/// engine, speech engine or background audio; the restyled views keep calling what they called before.
@MainActor
final class LumenVoiceTests: XCTestCase {
    func testLiveLevelsJumpWithReducedMotionOrEInk() {
        XCTAssertNotNil(LevelBars.animation(for: .full))
        XCTAssertNil(LevelBars.animation(for: .reduced))
        XCTAssertNil(LevelBars.animation(for: .off))
    }

    /// Only the iPhone pushes a conversation. The iPad keeps it beside the list, even when its split view hands the
    /// detail column a compact size class (r2: Voice on iPad showed the list alone, with no composer).
    func testOnlyThePhonePushesAConversation() {
        XCTAssertTrue(LumenVoice.pushesThread(.compact, idiom: .phone, lumen: true))
        XCTAssertFalse(LumenVoice.pushesThread(.compact, idiom: .pad, lumen: true))
        XCTAssertFalse(LumenVoice.pushesThread(.regular, idiom: .pad, lumen: true))
        XCTAssertFalse(LumenVoice.pushesThread(.compact, idiom: .phone, lumen: false))
    }

    private let suiteName = "LumenVoiceTests"

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    #if canImport(InksteadCore)
    func testBrowserFindsEarlierMessagesOutsideTheSelectedConversation() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try CoreLibraryBackend(path: root.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: root.appending(path: "private").path(percentEncoded: false),
                                             deviceID: "d-voice-browser")
        let inbox = try library.voiceInbox()
        let course = try library.createVoiceConversation(title: "Physics")
        _ = try library.addVoiceText(conversation: course.path, text: "Calibration")
        _ = try library.addVoiceText(conversation: course.path, text: "Thermodynamics")
        let model = try XCTUnwrap(VoiceNotesModel(backend: library))
        await model.load(browse: true)
        XCTAssertEqual(model.current, inbox)
        XCTAssertEqual(model.browserRows.last?.message?.text, "Thermodynamics")
        model.searchQuery = "calibration"
        XCTAssertEqual(model.browserRows.map(\.id), [course.path])
        XCTAssertEqual(model.browserRows.first?.message?.text, "Calibration")
        model.searchQuery = "Unknown"
        XCTAssertTrue(model.browserRows.isEmpty)
    }
    #endif

    func testTheFlagIsOffByDefaultAndItsOwn() throws {
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: false)
        XCTAssertFalse(flags.voice, "voice keeps its look until the flag is on")
        flags.set(.voice, true)
        XCTAssertTrue(flags.voice)
        XCTAssertEqual(LumenArea.voice.key, "lumen.voice")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [LumenArea.shell.key: true], allOn: false).voice)
    }

    /// The Lumen files draw; they do not record, play, transcribe or keep audio running in the background.
    func testTheLumenViewsReachNoAudioOrSpeechEngine() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Voice")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let code = try String(contentsOf: file, encoding: .utf8)
                .split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            for word in ["AVAudio", "AudioRecorder", "AudioPlayer", "RecordingController", "SpeechQueue", "whisper", "Whisper",
                         "BGTask", "beginBackgroundTask", "SFSpeech", "transcribe"] {
                XCTAssertFalse(code.contains(word), "\(file.lastPathComponent) uses \(word)")
            }
        }
    }

    func testTheLiveWaveDrawsWhileRecordingAndPaused() {
        for paused in [false, true] {
            let host = UIHostingController(rootView: LumenLiveWave(levels: (0..<34).map { Float($0) / 34 }, paused: paused).inkThemed())
            host.view.frame = CGRect(x: 0, y: 0, width: 360, height: 80)
            host.view.layoutIfNeeded()
        }
    }

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Voice/LumenVoice.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
