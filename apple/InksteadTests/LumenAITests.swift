// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// AI in Lumen (`LumenFlags.ai`): off by default, on with `-lumen.all`, and presentation only: the Lumen files reach
/// no AI service, model, engine, prompt, consent, network, key or Keychain API; the fixtures hold invented text only.
@MainActor
final class LumenAITests: XCTestCase {
    func testHomeRequiresBothSwitchesAndHonorsManagedOff() {
        let on = AIState(enabled: true)
        XCTAssertTrue(LumenShellPlaces.showsAIHome(lumen: true, state: on))
        XCTAssertFalse(LumenShellPlaces.showsAIHome(lumen: false, state: on))
        XCTAssertFalse(LumenShellPlaces.showsAIHome(lumen: true, state: AIState()))
        XCTAssertFalse(LumenShellPlaces.showsAIHome(lumen: true, state: AIState(enabled: true, managedOff: true)))
    }

    func testHomePrivacyCoversCompanionsAndFolderBoundariesEvenWhenUnlocked() {
        var info = EncryptionInfo()
        info.isUnlocked = true
        info.encryptedFolders = ["Sealed"]
        info.lockedNotebooks = ["Journal.ink"]
        let privacy = AIHomePrivacy(rules: AIExcludeRules(folders: ["Work/Private"]), encryption: info,
                                    tagged: ["Lab.ink.md", "Personal.md"])
        for path in ["Lab.ink", "Lab.ink.md", "Personal.md", "work/private/A.md", "Sealed/A.md", "Journal.ink", ""] {
            XCTAssertFalse(privacy.allows(path), path)
        }
        XCTAssertTrue(privacy.allows("Work/Private readings/A.md"))
        XCTAssertTrue(privacy.allows("Lab notes.ink"))
    }

    func testPrivateNoticeDoesNotDiscloseHowManySourcesWereExcluded() {
        let one = AINoticeText.text(.excluded(1), summary: false, hidePrivateCount: true)
        let many = AINoticeText.text(.excluded(19), summary: false, hidePrivateCount: true)
        XCTAssertFalse(one.isEmpty)
        XCTAssertEqual(one, many)
    }

    func testLogHidesTheEntirePromptWhenAnySourceIsNowPrivate() {
        let privacy = AIHomePrivacy(rules: AIExcludeRules(folders: ["Work"]), encryption: .off, tagged: [])
        var row = AILogEntry(time: "", timeMs: 0, connection: "Test", url: "", feature: "ask",
                             sources: ["Open.md", "Work/Hidden.md"], status: "200", content: "private passage")
        let safe = privacy.redacting(row)
        XCTAssertNil(safe.content)
        XCTAssertTrue(safe.sources.isEmpty)
        XCTAssertEqual(safe.status, row.status)
        row.sources = ["Open.md"]
        XCTAssertEqual(privacy.redacting(row).content, row.content)
    }

    func testHomeOmitsUnavailableActions() {
        var state = AIState(enabled: true)
        func actions(notes: Bool = true, live: Bool = true, engine: Bool = true) -> [AIHomeAction] {
            AIHomeAction.available(state: state, notes: notes, recording: live, ask: engine,
                                   summary: engine, cards: engine, views: true)
        }
        XCTAssertEqual(actions(), [.ask, .summary, .views, .cards, .listen, .recording])
        XCTAssertEqual(actions(notes: false, live: false), [.ask])
        XCTAssertEqual(actions(engine: false), [.views, .listen])
        state.features[.noteViews] = false
        XCTAssertEqual(actions(live: false), [.ask, .summary, .cards, .listen])
        state.enabled = false
        XCTAssertTrue(actions().isEmpty)
    }

    func testTheAIFlagIsOffByDefaultAndOnWithAll() {
        let suite = UserDefaults(suiteName: "LumenAITests")!
        suite.removePersistentDomain(forName: "LumenAITests")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: []).ai)
        XCTAssertTrue(LumenFlags(defaults: suite, savedValues: [:], allOn: true, launched: []).ai)
        XCTAssertEqual(LumenArea.ai.key, "lumen.ai")
        XCTAssertEqual(LumenFlags.argument(for: .ai), "-lumen.ai")
    }

    func testExampleQuestionsAreDistinctAndLocalized() {
        let lists = ["en", "nl", "ar"].map { AIAskSheet.examples(language: $0) }
        XCTAssertEqual(Set(lists.flatMap { $0 }).count, 9)
        for questions in lists {
            XCTAssertEqual(questions.count, 3)
            XCTAssertTrue(questions.allSatisfy { !$0.isEmpty })
        }
    }

    func testTheLumenFilesOnlyDraw() throws {
        let apple = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for file in ["Inkstead/Lumen/AI/LumenAI.swift", "Inkstead/Lumen/AI/LumenAIFixtures.swift"] {
            let text = try String(contentsOf: apple.appendingPathComponent(file), encoding: .utf8)
            for call in ["AIService", "service.", "libraryAI", "AIAskModel", "AISummaryModel", "AIKeyStore", "Keychain",
                         "URLSession", "URLRequest", "http", "prompt", "approve(", "consent", "download", "apiKey",
                         "LocalModel", "AIModels"] {
                XCTAssertFalse(text.contains(call), "\(file) reaches \(call)")
            }
        }
    }

    /// The fixture screen is a Debug-only switch: Release builds never read it.
    func testTheFixturesAreBehindADebugSwitch() throws {
        let apple = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: apple.appendingPathComponent("Inkstead/Lumen/AI/LumenAIFixtures.swift"), encoding: .utf8)
        XCTAssertTrue(text.contains("TestSwitches.has(\"-lumen.ai.fixtures\")"))
        XCTAssertTrue(text.contains("#if DEBUG"))
    }

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/AI/LumenAI.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}

/// Render the production sheet with an isolated, in-memory service. No prompt is sent.
@MainActor
final class LumenAskSheetShotsTests: XCTestCase {
    func testCaptureEmptyAndPopulatedAsk() async throws {
        let flags = LumenFlags.shared
        let saved = flags.saved.contains(.ai)
        flags.set(.ai, true)
        defer { flags.set(.ai, saved) }
        // The test host can inherit the language and theme of the preceding UI test.
        let settings = AppSettings.shared
        let environment = ProcessInfo.processInfo.environment
        let language = AppLanguage(rawValue: environment["SCREENSHOT_LANGUAGE"] ?? "")
        let theme = AppTheme(rawValue: environment["SCREENSHOT_THEME"] ?? "")
        let previousLanguage = settings.language
        let previousTheme = settings.theme
        if let language { settings.setLanguage(language) }
        if let theme { settings.setTheme(theme) }
        defer {
            if language != nil { settings.setLanguage(previousLanguage) }
            if theme != nil { settings.setTheme(previousTheme) }
        }
        let arabic = settings.languageCode == "ar"
        let service = StubAIService(library: StubLibraryBackend.shared)
        try service.setEngineConfig(.ask, AIEngineConfig(engine: .local, name: arabic ? "نموذج على الجهاز" : "On-device model"))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        if let theme { window.overrideUserInterfaceStyle = theme == .dark ? .dark : .light }
        let previous = scene.windows.first(where: \.isKeyWindow)
        defer {
            window.isHidden = true
            previous?.makeKey()
        }
        // An isolated test library. Opening the dashboard never sends a request.
        let library = StubLibraryBackend()
        _ = try library.createNote(in: "", title: "Lab")
        let homeService = StubAIService(library: library)
        try homeService.setEngineConfig(nil, AIEngineConfig(engine: .ownServer, name: "Lab",
                                                          baseURL: "https://example.invalid", model: "test"))
        let home = AIHome(service: homeService, library: library).environment(LibraryStore(backend: library)).inkThemed()
        window.rootViewController = UIHostingController(rootView: home)
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(500))
        capture(window, name: "ai-home")
        for populated in [false, true] {
            let entry = AIAskModel.Entry(question: arabic ? "ما المطلوب يوم الجمعة؟" : "What is due on Friday?",
                                         streamed: arabic ? "تقرير المختبر." : "The lab report.", running: true)
            let model = AIAskModel(service: service, notePath: "Lab.md", folderPath: "", scope: .note,
                                   entries: populated ? [entry] : [])
            let host = UIHostingController(rootView: AIAskSheet(model: model, onOpen: { _ in }).inkThemed())
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(500))
            let name = populated ? "ask-populated" : "ask-empty"
            capture(window, name: name)
            let field = try XCTUnwrap(input(in: host.view))
            XCTAssertTrue(field.becomeFirstResponder())
            try await Task.sleep(for: .milliseconds(500))
            capture(window, name: name + "-editing")
            window.endEditing(true)
        }
    }

    private func input(in view: UIView) -> UIView? {
        if view is UITextField || view is UITextView { return view }
        for child in view.subviews {
            if let field = input(in: child) { return field }
        }
        return nil
    }

    private func capture(_ window: UIWindow, name: String) {
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let shot = XCTAttachment(image: image)
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
