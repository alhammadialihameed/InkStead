// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import UniformTypeIdentifiers
import XCTest
@testable import Inkstead

/// What was dragged is given only while the drag's window is unlocked, checked each time something is asked for
/// (UI-26). These ask the app's own item providers, with its own lock code; only the system's unlock answer and the
/// scene's state are replaced. A real drag to another app, and what stays under the finger, are for the simulator
/// steps.
@MainActor
final class UnlockedDragTests: XCTestCase {
    private let suite = "UnlockedDragTests"
    private var defaults: UserDefaults!
    private var folder: URL!
    private var scene: UIWindowScene!
    private var center: NotificationCenter!
    private var covers: [AppLockSceneCover] = []

    override func setUp() async throws {
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("drag-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.session.role == .windowApplication })
    }

    override func tearDown() async throws {
        covers.forEach { $0.update(shows: false, holds: false, locked: false) }
        covers = []
        try? FileManager.default.removeItem(at: folder)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    /// A lock that is on, and unlocked now, over the window "w-1".
    private func unlockedLock() async throws -> AppLockController {
        covers.forEach { $0.update(shows: false, holds: false, locked: false) }
        defaults.set(AppLockRules.json(AppLockValue(on: true, afterMinutes: 0)), forKey: AppLockRules.key)
        // The scene's real events go to another center: only the test says when the window leaves.
        center = NotificationCenter()
        let lock = AppLockController(defaults: defaults, center: center)
        await unlock(lock)
        lock.sceneState = { _ in .foregroundActive }
        lock.install(in: scene, window: "w-1")
        covers.append(try XCTUnwrap(lock.cover(of: scene)))
        XCTAssertFalse(lock.isLocked(in: "w-1"))
        return lock
    }

    private func unlock(_ lock: AppLockController) async {
        UserDefaults.standard.set(true, forKey: "applock.fakeAuth")
        defer { UserDefaults.standard.removeObject(forKey: "applock.fakeAuth") }
        for _ in 0..<100 where lock.isLocked {
            await lock.unlock()
            if lock.isLocked { try? await Task.sleep(for: .milliseconds(50)) }
        }
        XCTAssertFalse(lock.isLocked)
    }

    private let kinds = ["library item", "tab", "reorder", "ink and picture", "image file", "text"]

    private func makeProvider(_ kind: String, lock: AppLockController, window: String = "w-1") throws -> NSItemProvider {
        switch kind {
        case "library item":
            return InksteadWindows.itemProvider(path: "Secret.md", text: true, in: window, lock: lock)
        case "tab":
            // Where the app can't open windows, a tab gives nothing: its item for a new window is tested by itself.
            let provider = NSItemProvider()
            UnlockedDrag.addActivity(for: InksteadWindows.Request(path: "Secret.md"), to: provider,
                                     pass: DragPass(window: window, lock: lock))
            return provider
        case "reorder":
            return UnlockedDrag.text("page-1", in: window, lock: lock)
        case "ink and picture":
            return try selectedInk().selectionItemProvider(in: window, lock: lock)
        case "image file":
            let url = folder.appendingPathComponent("Secret.png")
            let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { $0.fill(CGRect(x: 0, y: 0, width: 4, height: 4)) }
            try XCTUnwrap(image.pngData()).write(to: url)
            return try XCTUnwrap(MarkdownImageDrags.dragItem(for: url, in: window, lock: lock)).itemProvider
        default:
            let suggested = UIDragItem(itemProvider: NSItemProvider(object: NSAttributedString(string: "Secret")))
            return try XCTUnwrap(UnlockedDrag.items([suggested], in: window, lock: lock).first).itemProvider
        }
    }

    /// A notebook with one selected stroke.
    private func selectedInk() throws -> NotebookEditorModel {
        let library = StubLibraryBackend()
        let model = try NotebookEditorModel(library: library, notebookID: try library.createNotebook(title: "Drag").id)
        model.selectTool(.pen(.ballpoint))
        let points = (0...30).map { i in
            InkSample(x: 100 + Float(i) * 5, y: 300, pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: UInt32(i * 8))
        }
        let stroke = try XCTUnwrap(model.canvasCommitStroke(style: model.activeStyle, points: points))
        model.canvasSelectionChanged(InkSelection(strokes: [stroke.id]), bounds: stroke.bbox)
        return model
    }

    /// Asks for every type, as an app does when something is dropped on it; the ones that gave something.
    private func given(by provider: NSItemProvider) async -> [String] {
        var given: [String] = []
        for type in provider.registeredTypeIdentifiers {
            let data: Data? = await withCheckedContinuation { answer in
                _ = provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in answer.resume(returning: data) }
            }
            if data != nil { given.append(type) }
        }
        return given
    }

    /// The control: unlocked, each kind gives every type, also when it's asked again. No name goes with it.
    func testUnlockedEachKindGivesEverything() async throws {
        let lock = try await unlockedLock()
        for kind in kinds {
            let provider = try makeProvider(kind, lock: lock)
            let types = provider.registeredTypeIdentifiers
            XCTAssertFalse(types.isEmpty, kind)
            if kind == "ink and picture" { XCTAssertEqual(types, [CanvasPasteboard.fragmentType, UTType.png.identifier]) }
            for _ in 0..<2 {
                let given = await given(by: provider)
                XCTAssertEqual(given, types, kind)
            }
            XCTAssertNil(provider.suggestedName, "\(kind): its name is given without asking")
        }
    }

    /// Dropped after the window left and its lock is due, asked twice, then locked, and then unlocked: nothing is ever
    /// given. A new drag works again.
    func testNothingIsGivenOnceTheLockIsDueAlsoAfterTheUnlock() async throws {
        for kind in kinds {
            let lock = try await unlockedLock()
            let provider = try makeProvider(kind, lock: lock)
            lock.didEnterBackground("w-1")
            XCTAssertFalse(lock.isLocked)
            XCTAssertTrue(lock.isLocked(in: "w-1"), "the control: the lock isn't due")
            for _ in 0..<2 {
                let given = await given(by: provider)
                XCTAssertEqual(given, [], "\(kind): it was given while the lock was due")
            }
            lock.didBecomeActive("w-1")
            XCTAssertTrue(lock.isLocked)
            let locked = await given(by: provider)
            XCTAssertEqual(locked, [], "\(kind): it was given while locked")
            await unlock(lock)
            let after = await given(by: provider)
            XCTAssertEqual(after, [], "\(kind): an old drag works again after the unlock")
            let again = await given(by: try makeProvider(kind, lock: lock))
            XCTAssertFalse(again.isEmpty, "\(kind): a new drag doesn't work")
        }
    }

    /// Given before the lock, and first asked again after the unlock, with nothing asked in between: the drag is over.
    func testALockInBetweenEndsTheDragWithoutARequest() async throws {
        for kind in kinds {
            let lock = try await unlockedLock()
            let provider = try makeProvider(kind, lock: lock)
            let before = await given(by: provider)
            XCTAssertFalse(before.isEmpty, kind)
            lock.didEnterBackground("w-1")
            lock.didBecomeActive("w-1")
            XCTAssertTrue(lock.isLocked)
            await unlock(lock)
            let after = await given(by: provider)
            XCTAssertEqual(after, [], "\(kind): an old drag works again after the unlock")
        }
    }

    /// The window has gone, or was never known.
    func testNothingIsGivenWithoutItsWindow() async throws {
        for kind in kinds {
            let lock = try await unlockedLock()
            let unknown = await given(by: try makeProvider(kind, lock: lock, window: "w-2"))
            XCTAssertEqual(unknown, [], "\(kind): it was given for an unknown window")
            let provider = try makeProvider(kind, lock: lock)
            center.post(name: UIScene.didDisconnectNotification, object: scene)
            let given = await given(by: provider)
            XCTAssertEqual(given, [], "\(kind): it was given after its window had gone")
        }
    }

    /// Text views and fields get the check; one that has its own keeps it.
    func testTextViewsGetTheCheckAndKeepTheirOwn() {
        let field = UITextField(), text = UITextView(), note = UITextView()
        UnlockedTextDrags.shared.install()
        NotificationCenter.default.post(name: UITextField.textDidBeginEditingNotification, object: field)
        NotificationCenter.default.post(name: UITextView.textDidBeginEditingNotification, object: text)
        XCTAssertTrue(field.textDragDelegate === UnlockedTextDrags.shared)
        XCTAssertTrue(text.textDragDelegate === UnlockedTextDrags.shared)
        let own = OwnDrags()
        note.textDragDelegate = own
        NotificationCenter.default.post(name: UITextView.textDidBeginEditingNotification, object: note)
        XCTAssertTrue(note.textDragDelegate === own)
    }

    private final class OwnDrags: NSObject, UITextDragDelegate {}
}
