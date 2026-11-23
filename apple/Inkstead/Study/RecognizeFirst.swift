// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// LRN-16 edge case: handwriting that isn't recognized yet is recognized first, with progress,
// before cards are made from a notebook. The pages come from the core (`pagesToRecognize`) and
// are read as the background queue reads them, on the device.

enum RecognizeFirst {
    /// Recognizes the notebook's pages whose text is missing or out of date. `progress(done,
    /// total)` is called on the main actor before each page and at the end. Returns how many were
    /// read; pages that fail are skipped (cards then come from the rest).
    @MainActor
    static func run(
        notebookID: String, in library: LibraryBackend, progress: @escaping (Int, Int) -> Void
    ) async -> Int {
        let box = UncheckedSendable(library)
        let opened = await Task.detached(priority: .userInitiated) { () -> (UncheckedSendable<NotebookBackend>, [String])? in
            guard let notebook = try? box.value.openNotebook(id: notebookID) else { return nil }
            return (UncheckedSendable(notebook), notebook.pagesToRecognize())
        }.value
        guard let (notebook, pending) = opened else {
            progress(0, 0)
            return 0
        }
        var read = 0
        for (i, id) in pending.enumerated() {
            progress(i, pending.count)
            let ok = await Task.detached(priority: .userInitiated) {
                (try? notebook.value.openPage(id: id).recognizePage()) != nil
            }.value
            if ok { read += 1 }
        }
        progress(pending.count, pending.count)
        return read
    }
}
