// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The core's PDF index deliberately excludes companion notebook pages.
struct LumenPageMarks: Sendable {
    var pdf: Set<Int> = []
    var inserted: Set<String> = []

    static func read(_ backend: DocumentBackend, inserted ids: [String]) async throws -> Self {
        let box = UncheckedSendable(backend)
        let work = Task.detached(priority: .userInitiated) {
            var marks = Self()
            #if canImport(InksteadCore)
            if let core = box.value as? CoreDocumentBackend {
                marks.pdf = Set(try core.document.annotatedPages().map(Int.init))
            }
            #endif
            for id in ids {
                try Task.checkCancellation()
                let page = try box.value.openInsertedPage(id)
                // Use the spatial index without transferring a page of points to Swift.
                if let canvas = page as? CanvasPageBackend {
                    if try !canvas.contentBounds().isEmpty { marks.inserted.insert(id) }
                } else if try !page.strokes().isEmpty {
                    marks.inserted.insert(id)
                }
            }
            return marks
        }
        return try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
    }
}

/// The strip and the Pages sidebar use the same reading-order filter.
struct LumenAnnotatedPages<Content: View>: View {
    let model: PDFReaderModel
    let active: Bool
    @ViewBuilder let content: (LumenPageMarks) -> Content
    @Environment(LibraryStore.self) private var store: LibraryStore?
    @State private var result: (Request, Result<LumenPageMarks, Error>)?

    private struct Request: Equatable {
        let reader: ObjectIdentifier
        let revision: Int
        let inserted: [String]
        let access: LumenAccess?
    }

    private var request: Request? {
        guard active, AppLockController.shared.allowsSensitiveUI,
              store == nil || store?.backend === model.library else { return nil }
        return Request(reader: ObjectIdentifier(model), revision: model.annotationRevision,
                       inserted: model.readingOrder.compactMap(\.inkPage), access: store.map { LumenAccess($0) })
    }

    var body: some View {
        let key = request
        ZStack {
            if !active {
                content(LumenPageMarks())
            } else if let key, let result, result.0 == key {
                switch result.1 {
                case .success(let pages):
                    content(pages)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("pdf.annotated.results")
                case .failure(let error):
                    Text(verbatim: error.userMessage).padding()
                }
            } else {
                ProgressView().accessibilityLabel(Text(verbatim: LumenPDFStrings.tr("Annotated")))
            }
        }
        .task(id: key) {
            result = nil
            guard let key else { return }
            let response: Result<LumenPageMarks, Error>
            do {
                response = .success(try await LumenPageMarks.read(model.backend, inserted: key.inserted))
            } catch {
                response = .failure(error)
            }
            guard !Task.isCancelled, !model.isClosing, key == request else { return }
            result = (key, response)
        }
    }
}
