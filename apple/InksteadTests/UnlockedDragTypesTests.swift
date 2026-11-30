// SPDX-License-Identifier: GPL-3.0-or-later

import ObjectiveC
import UIKit
import UniformTypeIdentifiers
import XCTest
@testable import Inkstead

/// Which types of dragged text other apps may see (UI-26). `NSItemProvider` doesn't tell, so these record what the app
/// registers. They use nothing that the first version of `UnlockedDrag` didn't have, so this file alone can be added to
/// a copy of it. What iOS itself puts in a real drag of text, and what another app sees, are for the simulator steps.
@MainActor
final class UnlockedDragTypesTests: XCTestCase {
    private let ownType = "org.inkstead.test.own", unknownType = "com.example.unknown"

    override func setUp() async throws {
        try DragTypeRecorder.start()
    }

    override func tearDown() async throws {
        DragTypeRecorder.stop()
    }

    /// What the app registers for a drag of text with these types, in order.
    private func registered(_ types: [(String, NSItemProviderRepresentationVisibility)]) throws -> [DragTypeRecorder.Entry] {
        let source = NSItemProvider()
        for (type, visibility) in types {
            source.registerDataRepresentation(forTypeIdentifier: type, visibility: visibility) { done in
                done(Data("text".utf8), nil)
                return nil
            }
        }
        XCTAssertEqual(DragTypeRecorder.entries(of: source).map(\.type), types.map(\.0), "the control: nothing is recorded")
        XCTAssertEqual(DragTypeRecorder.entries(of: source).map(\.visibility), types.map(\.1), "the control")
        let item = try XCTUnwrap(UnlockedDrag.items([UIDragItem(itemProvider: source)], in: nil).first)
        let entries = DragTypeRecorder.entries(of: item.itemProvider)
        XCTAssertEqual(entries.map(\.type), types.map(\.0), "a type was lost")
        return entries
    }

    func testAPrivateTypeStaysInTheApp() throws {
        let entry = try XCTUnwrap(registered([(ownType, .ownProcess)]).first)
        XCTAssertEqual(entry.visibility, .ownProcess, "a private type is offered to another app")
    }

    /// Also one that iOS offered to others: nothing tells the two apart.
    func testAnUnknownTypeStaysInTheApp() throws {
        let entry = try XCTUnwrap(registered([(unknownType, .all)]).first)
        XCTAssertEqual(entry.visibility, .ownProcess, "an unknown type is offered to another app")
    }

    /// The same text as plain text and as a private type: each has its own rule.
    func testTwoTypesOfTheSameText() throws {
        let entries = try registered([(ownType, .ownProcess), (UTType.utf8PlainText.identifier, .all)])
        XCTAssertEqual(entries.map(\.visibility), [.ownProcess, .all], "two types of the same text")
    }

    func testStandardTextStillGoesToOtherApps() throws {
        let entries = try registered([(UTType.utf8PlainText.identifier, .all), (UTType.rtf.identifier, .all)])
        XCTAssertEqual(entries.map(\.visibility), [.all, .all], "standard text isn't offered to other apps")
    }

    /// The item for a new window has no more types than main's had, and neither has a name of its own. Asking for its
    /// data, and opening a window with it, are for the simulator steps.
    func testTheItemForANewWindowHasNoMoreTypesThanBefore() {
        let request = InksteadWindows.Request(path: "Secret.md")
        let before = NSItemProvider()
        before.registerObject(InksteadWindows.activity(for: request), visibility: .all)
        let now = NSItemProvider()
        UnlockedDrag.addActivity(for: request, to: now, pass: DragPass(window: nil))
        XCTAssertFalse(now.registeredTypeIdentifiers.isEmpty)
        XCTAssertTrue(Set(now.registeredTypeIdentifiers).isSubset(of: Set(before.registeredTypeIdentifiers)),
                      "\(now.registeredTypeIdentifiers) is more than \(before.registeredTypeIdentifiers)")
        XCTAssertNil(now.suggestedName)
        XCTAssertFalse(now.registeredTypeIdentifiers.contains { $0.contains("Secret") })
    }
}

/// Records each type registered on an item provider, with who may see it, while a test runs.
private enum DragTypeRecorder {
    /// Keeps its provider, so another one can't get the same identity.
    struct Entry: @unchecked Sendable {
        var provider: NSItemProvider
        var type: String
        var visibility: NSItemProviderRepresentationVisibility
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var recorded: [Entry] = []
    nonisolated(unsafe) private static var isOn = false

    static func start() throws {
        let own = try XCTUnwrap(class_getInstanceMethod(
            NSItemProvider.self, #selector(NSItemProvider.inkstead_record(type:visibility:loadHandler:))))
        let system = try XCTUnwrap(class_getInstanceMethod(
            NSItemProvider.self, NSSelectorFromString("registerDataRepresentationForTypeIdentifier:visibility:loadHandler:")))
        lock.withLock {
            recorded = []
            guard !isOn else { return }
            isOn = true
            method_exchangeImplementations(own, system)
        }
    }

    static func stop() {
        guard let own = class_getInstanceMethod(
                  NSItemProvider.self, #selector(NSItemProvider.inkstead_record(type:visibility:loadHandler:))),
              let system = class_getInstanceMethod(
                  NSItemProvider.self, NSSelectorFromString("registerDataRepresentationForTypeIdentifier:visibility:loadHandler:"))
        else { return }
        lock.withLock {
            guard isOn else { return }
            isOn = false
            recorded = []
            method_exchangeImplementations(own, system)
        }
    }

    static func add(_ entry: Entry) {
        lock.withLock { recorded.append(entry) }
    }

    static func entries(of provider: NSItemProvider) -> [Entry] {
        lock.withLock { recorded.filter { $0.provider === provider } }
    }
}

extension NSItemProvider {
    /// While the recorder is on, the two methods are swapped: the call below is then the system's own.
    @objc dynamic fileprivate func inkstead_record(
        type: String, visibility: NSItemProviderRepresentationVisibility,
        loadHandler: @escaping @Sendable (@escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress?
    ) {
        DragTypeRecorder.add(.init(provider: self, type: type, visibility: visibility))
        inkstead_record(type: type, visibility: visibility, loadHandler: loadHandler)
    }
}
