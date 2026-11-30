// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers
import XCTest
@testable import Inkstead

/// Every share button opens its sheet through ShareAnchor (UI-26): with a lock between the tap and the sheet it waits,
/// and a secret is dropped. These use a real window, anchor and share sheet, and the app's own lock code. Only the
/// system's unlock answer and the scene's state are replaced. What each button on its own screen does is for the
/// simulator steps.
@MainActor
final class UnlockedShareTests: XCTestCase {
    private let suite = "UnlockedShareTests"
    private var defaults: UserDefaults!
    private var windows: [UIWindow] = []
    private var covers: [AppLockSceneCover] = []
    private var folder: URL!

    override func setUp() async throws {
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("share-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        for window in windows {
            window.rootViewController?.dismiss(animated: false)
            window.isHidden = true
        }
        windows = []
        covers.forEach { $0.update(shows: false, holds: false, locked: false) }
        covers = []
        try? FileManager.default.removeItem(at: folder)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    /// How often a file was made, from any thread.
    private final class Made: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        var count: Int { lock.withLock { value } }
        func add() { lock.withLock { value += 1 } }
    }

    private final class Lost {
        var count = 0
    }

    private let link = "inkstead://join?secret=CANARY-LINK"

    /// One of each kind.
    private func contents(_ made: Made) throws -> [(name: String, content: ShareContent)] {
        let file = folder.appendingPathComponent("Note.md"), code = folder.appendingPathComponent("Code.pdf")
        let copy = folder.appendingPathComponent("Copy.pdf")
        try Data("note".utf8).write(to: file)
        try Data("code".utf8).write(to: code)
        return [
            ("text", .text("selected text")),
            ("file", .file(file)),
            ("made", .made(name: "Copy.pdf", type: .pdf) {
                made.add()
                try Data("copy".utf8).write(to: copy)
                return copy
            }),
            ("secret link", .secretText(link)),
            ("secret file", .secretFile(code)),
        ]
    }

    /// A screen with a share button's anchor in a real window, and a lock that is on, unlocked now, over its scene.
    private func screen() async throws -> (anchor: ShareAnchor, host: UIViewController, lock: AppLockController) {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.session.role == .windowApplication })
        defaults.set(AppLockRules.json(AppLockValue(on: true, afterMinutes: 0)), forKey: AppLockRules.key)
        // The scene's real events go to another center: only the test says when the window leaves.
        let lock = AppLockController(defaults: defaults, center: NotificationCenter())
        await unlock(lock)
        let anchor = ShareAnchor()
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: Text(verbatim: "Share").shareAnchor(anchor))
        window.rootViewController = host
        window.makeKeyAndVisible()
        windows.append(window)
        lock.sceneState = { _ in .foregroundActive }
        lock.install(in: scene, window: "w-1")
        covers.append(try XCTUnwrap(lock.cover(of: scene)))
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertFalse(lock.isLocked(in: "w-1"))
        return (anchor, host, lock)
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

    /// Every share sheet that is open over `host`.
    private func sheets(over host: UIViewController) -> [UIActivityViewController] {
        Array(sequence(first: host, next: { $0.presentedViewController })).compactMap { $0 as? UIActivityViewController }
    }

    private func waitForSheet(over host: UIViewController) async {
        for _ in 0..<60 where sheets(over: host).isEmpty { try? await Task.sleep(for: .milliseconds(50)) }
    }

    private func close(_ host: UIViewController) async {
        host.dismiss(animated: false)
        for _ in 0..<60 where host.presentedViewController != nil { try? await Task.sleep(for: .milliseconds(50)) }
    }

    /// The control: unlocked, each kind opens one share sheet, also with a second tap. Nothing is made before it's asked
    /// for, and nothing is kept.
    func testUnlockedEachKindOpensOnce() async throws {
        let made = Made(), lost = Lost()
        let (anchor, host, lock) = try await screen()
        for (name, content) in try contents(made) {
            anchor.share(content, lock: lock, defaults: defaults, lost: { lost.count += 1 })
            anchor.share(content, lock: lock, defaults: defaults, lost: { lost.count += 1 })
            await waitForSheet(over: host)
            XCTAssertEqual(sheets(over: host).count, 1, "\(name): not exactly one share sheet")
            XCTAssertEqual(made.count, 0, "\(name): a file was made that nothing asked for")
            XCTAssertNil(defaults.stringArray(forKey: WaitingExports.key), name)
            await close(host)
        }
        XCTAssertEqual(lost.count, 0)
    }

    /// The lock becomes due, and then comes on, after the tap, while something on the screen still opens (as a menu that
    /// closes). Nothing opens over it. Afterwards a share that may wait opens once; a secret is dropped and told.
    func testALockAfterTheTapHoldsEachKindAndDropsSecrets() async throws {
        for index in 0..<5 {
            let made = Made(), lost = Lost()
            let (anchor, host, lock) = try await screen()
            let (name, content) = try contents(made)[index]
            let other = UIViewController()
            other.modalPresentationStyle = .overFullScreen
            host.present(other, animated: true)
            XCTAssertTrue(other.isBeingPresented, "the control: nothing to wait for between the tap and the sheet")
            anchor.share(content, lock: lock, defaults: defaults, lost: { lost.count += 1 })
            XCTAssertEqual(sheets(over: host).count, 0, "the control: it opened before the lock could come on")
            lock.didEnterBackground("w-1")
            XCTAssertFalse(lock.isLocked)
            XCTAssertTrue(lock.isLocked(in: "w-1"), "the control: the lock isn't due")
            try await Task.sleep(for: .seconds(1.5))
            XCTAssertEqual(sheets(over: host).count, 0, "\(name): a share sheet opened after the lock came on")
            lock.didBecomeActive("w-1")
            XCTAssertTrue(lock.isLocked)
            // A second tap that still reaches the button.
            if !content.isSecret { anchor.share(content, lock: lock, defaults: defaults, lost: { lost.count += 1 }) }
            try await Task.sleep(for: .milliseconds(500))
            XCTAssertEqual(sheets(over: host).count, 0, "\(name): a share sheet opened after the lock came on")
            XCTAssertEqual(lost.count, content.isSecret ? 1 : 0, name)
            XCTAssertEqual(defaults.stringArray(forKey: WaitingExports.key)?.count, content.isSecret ? nil : 1, name)
            XCTAssertFalse("\(defaults.persistentDomain(forName: suite) ?? [:])".contains("CANARY"), "a secret was saved")
            XCTAssertEqual(made.count, 0, "\(name): a file was made while locked")

            await unlock(lock)
            if content.isSecret {
                try await Task.sleep(for: .seconds(1))
                XCTAssertEqual(sheets(over: host).count, 0, "\(name): a secret waited")
            } else {
                await waitForSheet(over: host)
                XCTAssertEqual(sheets(over: host).count, 1, "\(name): not exactly one share sheet after the unlock")
            }
            XCTAssertEqual(lost.count, content.isSecret ? 1 : 0, name)
            XCTAssertNil(defaults.stringArray(forKey: WaitingExports.key), name)
            await close(host)
            windows.forEach { $0.isHidden = true }
            covers.forEach { $0.update(shows: false, holds: false, locked: false) }
        }
    }

    /// Tapped while locked: a secret is dropped at once, also one whose lock is only due.
    func testASecretIsDroppedWhileLockedOrDue() async throws {
        let lost = Lost()
        let (anchor, host, lock) = try await screen()
        lock.didEnterBackground("w-1")
        XCTAssertFalse(lock.isLocked)
        anchor.share(.secretText(link), lock: lock, defaults: defaults, lost: { lost.count += 1 })
        XCTAssertEqual(lost.count, 1)
        lock.didBecomeActive("w-1")
        anchor.share(.secretText(link), lock: lock, defaults: defaults, lost: { lost.count += 1 })
        XCTAssertEqual(lost.count, 2)
        XCTAssertNil(defaults.stringArray(forKey: WaitingExports.key))
        await unlock(lock)
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(sheets(over: host).count, 0, "a secret waited")
    }

    /// Without a window whose lock is known, when the button has gone, or its file has: nothing opens, and it's told.
    func testWithoutAWindowAButtonOrAFileNothingOpens() async throws {
        let lost = Lost()
        let (anchor, host, lock) = try await screen()
        // Another lock doesn't know this window.
        let other = AppLockController(defaults: defaults, center: NotificationCenter())
        await unlock(other)
        anchor.share(.text("text"), lock: other, defaults: defaults, lost: { lost.count += 1 })
        XCTAssertEqual(lost.count, 1)
        ShareAnchor().share(.text("text"), lock: lock, defaults: defaults, lost: { lost.count += 1 })
        XCTAssertEqual(lost.count, 2)
        let gone = folder.appendingPathComponent("Gone.md")
        for content in [ShareContent.file(gone), .secretFile(gone)] {
            anchor.share(content, lock: lock, defaults: defaults, lost: { lost.count += 1 })
        }
        XCTAssertEqual(lost.count, 4)
        XCTAssertEqual(sheets(over: host).count, 0)

        // Its screen goes away while it waits.
        lock.didEnterBackground("w-1")
        lock.didBecomeActive("w-1")
        anchor.share(.text("text"), lock: lock, defaults: defaults, lost: { lost.count += 1 })
        windows.first?.rootViewController = UIViewController()
        await unlock(lock)
        for _ in 0..<40 where lost.count < 5 { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(lost.count, 5)
        XCTAssertNil(defaults.stringArray(forKey: WaitingExports.key))
        XCTAssertEqual(sheets(over: host).count, 0)
    }

    /// A file that is made when it's needed is made once for the one that asks, with the right name and content.
    func testAFileIsMadeOnlyWhenItIsAskedFor() async throws {
        let made = Made()
        let copy = folder.appendingPathComponent("Copy.pdf")
        let provider = ShareContent.provider(name: "Copy.pdf", type: .pdf) {
            made.add()
            try Data("copy".utf8).write(to: copy)
            return copy
        }
        XCTAssertEqual(provider.suggestedName, "Copy")
        XCTAssertEqual(provider.registeredTypeIdentifiers, [UTType.pdf.identifier])
        XCTAssertEqual(made.count, 0)
        let data: Data? = await withCheckedContinuation { done in
            _ = provider.loadFileRepresentation(forTypeIdentifier: UTType.pdf.identifier) { url, _ in
                done.resume(returning: url.flatMap { try? Data(contentsOf: $0) })
            }
        }
        XCTAssertEqual(data, Data("copy".utf8))
        XCTAssertEqual(made.count, 1)
    }
}
