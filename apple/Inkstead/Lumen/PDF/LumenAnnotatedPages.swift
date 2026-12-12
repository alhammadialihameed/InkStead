// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The strip and the Pages sidebar share the same query. Never open page editors to test for ink.
struct LumenAnnotatedPages<Content: View>: View {
    let model: PDFReaderModel
    let active: Bool
    @ViewBuilder let content: (Set<Int>) -> Content
    @Environment(LibraryStore.self) private var store: LibraryStore?
    @State private var result: (Request, Result<Set<Int>, Error>)?

    private struct Request: Equatable {
        let reader: ObjectIdentifier
        let revision: Int
        let access: LumenAccess?
    }

    private var request: Request? {
        guard active, AppLockController.shared.allowsSensitiveUI,
              store == nil || store?.backend === model.library else { return nil }
        return Request(reader: ObjectIdentifier(model), revision: model.annotationRevision, access: store.map { LumenAccess($0) })
    }

    var body: some View {
        let key = request
        ZStack {
            if !active {
                content([])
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
            let box = UncheckedSendable(model.backend)
            let response = await Task.detached(priority: .userInitiated) { () -> Result<Set<Int>, Error> in
                #if canImport(InksteadCore)
                if let backend = box.value as? CoreDocumentBackend {
                    return Result { Set(try backend.document.annotatedPages().map(Int.init)) }
                }
                #endif
                return .failure(CocoaError(.featureUnsupported))
            }.value
            guard !Task.isCancelled, !model.isClosing, key == request else { return }
            result = (key, response)
        }
    }
}
