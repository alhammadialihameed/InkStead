// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(InksteadCore)
import SwiftUI
import XCTest
import InksteadCore
@testable import Inkstead

@MainActor
final class LumenImportPresentationTests: XCTestCase {
    private struct Presenter: View {
        let store: LibraryStore
        let width: CGFloat

        var body: some View {
            let wide = LumenImport.usesColumns(width: width, pad: true, accessibilitySize: false)
            ZStack {
                Color.clear
                if wide, let request = store.importSheet {
                    ImportSheet(request: request, inDetail: true)
                }
            }
            .frame(width: width)
            .importSheet(store, inDetail: wide)
            .environment(store)
            .inkThemed()
        }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw PresentationError.timeout
    }

    private enum PresentationError: Error { case timeout }

    func testMovingThePDFChoiceToASheetImportsOnlyOnce() async throws {
        try await checkChoice(lock: false)
    }

    func testLockingAfterMovingThePDFChoiceStopsTheImport() async throws {
        try await checkChoice(lock: true)
    }

    private func checkChoice(lock: Bool) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try CoreLibraryBackend(path: root.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: root.appending(path: "private").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        let source = root.appending(path: "Optics.pdf")
        try StubPDF.blankDocument().write(to: source)
        let store = LibraryStore(backend: library)
        store.encryption = EncryptionInfo(isSetUp: true, isUnlocked: true)
        let previous = LumenFlags.shared.importer
        LumenFlags.shared.set(.importer, true)
        defer { LumenFlags.shared.set(.importer, previous) }
        store.openImport(into: "")
        let run = ImportRun(app: .other, parent: "")
        store.importRun = run
        let host = UIHostingController(rootView: Presenter(store: store, width: 900))
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.isHidden = false
        defer {
            run.leavePDFImport()
            window.isHidden = true
            window.rootViewController = nil
        }
        var completions = 0
        run.start([source], store: store, lumenPDF: true) { _ in completions += 1 }
        try await waitUntil { run.pdfRequest != nil && host.view.window != nil }
        host.view.layoutIfNeeded()
        XCTAssertNil(host.presentedViewController)
        host.rootView = Presenter(store: store, width: 390)
        try await waitUntil { host.presentedViewController?.viewIfLoaded?.window != nil }
        XCTAssertTrue(store.importRun === run)
        XCTAssertEqual(run.pdfRequest?.name, "Optics.pdf")
        if lock {
            store.encryption.isUnlocked = false
            try await waitUntil { store.importRun == nil }
            XCTAssertTrue(run.isStopping)
            XCTAssertNil(run.pdfRequest)
            XCTAssertEqual(completions, 0)
            XCTAssertTrue(try library.library.listImportRuns(offset: 0, limit: 2).isEmpty)
        } else {
            run.resolvePDF(.notebook)
            try await waitUntil { run.isFinished }
            XCTAssertEqual(completions, 1)
            XCTAssertEqual(run.summary?.count, 1)
            XCTAssertEqual(try library.library.listImportRuns(offset: 0, limit: 2).count, 1)
        }
    }
}
#endif
