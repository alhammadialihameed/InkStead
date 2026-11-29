// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// Flow 13, Errors: View list, Try these again. An export that failed for some items says "N items failed" with
// "View list"; the list gives each item's reason, Copy details and Try these again, which runs the failed items
// again and keeps only those that fail once more. Exports only: an import has its own report (flow 1).

/// The items of one export that failed, each with a way to run it again.
@MainActor
@Observable
final class FailedBatch {
    struct Item: Identifiable {
        let id = UUID()
        let name: String
        var reason: String
        /// Runs the item again: nil when it worked this time, otherwise why it failed again.
        let retry: @MainActor () async -> String?
    }

    let id = UUID()
    private(set) var items: [Item]
    private(set) var isRetrying = false

    init(items: [Item]) {
        self.items = items
    }

    /// "1 item failed", "3 items failed".
    var summary: String {
        items.count == 1 ? XKL.tr("1 item failed") : XKL.tr("\(items.count) items failed")
    }

    /// What Copy details puts on the clipboard (with the app's version and the time, ErrorDetails).
    var details: String {
        ([summary] + items.map { "\($0.name): \($0.reason)" }).joined(separator: "\n")
    }

    /// Try these again: each failed item once more, in turn; the ones that now work leave the list.
    func retryAll() async {
        guard !isRetrying else { return }
        isRetrying = true
        var left: [Item] = []
        for var item in items {
            if let reason = await item.retry() {
                item.reason = reason
                left.append(item)
            }
        }
        items = left
        isRetrying = false
        Announcer.say(left.isEmpty ? XKL.tr("All items worked this time") : summary)
    }
}

/// The latest failed export of the app, and the toast and list that show it.
@MainActor
enum FailedExports {
    /// The batch the last "N items failed" toast was about.
    private(set) static var latest: FailedBatch?

    /// The toast "N items failed" with "View list", on the library's toast (shown over the library and the
    /// notes' editors).
    static func report(_ batch: FailedBatch, store: LibraryStore) {
        guard !batch.items.isEmpty else { return }
        latest = batch
        withInkAnimation(Tokens.Motion.toast) {
            store.toast = LibraryToast(message: batch.summary, actionTitle: XKL.tr("View list")) {
                present(batch)
            }
        }
    }

    /// The list, over whatever shows now: the toast can come up over the library, a note or a sheet.
    static func present(_ batch: FailedBatch) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
            var top = scene.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        host.rootView = AnyView(FailedBatchSheet(batch: batch) { [weak host] in host?.dismiss(animated: true) }.inkThemed())
        host.view.accessibilityIdentifier = "failedBatch.sheet"
        top.present(host, animated: true)
    }
}

/// View list: every failed item with its reason, Copy details and Try these again.
struct FailedBatchSheet: View {
    let batch: FailedBatch
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            List {
                if batch.items.isEmpty {
                    InkEmptyState(systemImage: "checkmark.circle", title: Text(exportKept: "All items worked this time"))
                        .accessibilityIdentifier("failedBatch.done")
                } else {
                    Section {
                        ForEach(batch.items) { item in
                            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                                Text(verbatim: item.name)
                                    .font(.body)
                                    .foregroundStyle(colors.onSurface)
                                Text(verbatim: item.reason)
                                    .font(.footnote)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.vertical, Tokens.Spacing.s1)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("failedBatch.item")
                        }
                    }
                    Section {
                        InkButton(variant: .quiet) {
                            Task {
                                await batch.retryAll()
                                // All worked: the list goes, so what they made (a share sheet) can show.
                                if batch.items.isEmpty { onClose() }
                            }
                        } label: {
                            if batch.isRetrying {
                                Text(exportKept: "Trying again…")
                            } else {
                                Text(exportKept: "Try these again")
                            }
                        }
                        .disabled(batch.isRetrying)
                        .accessibilityIdentifier("failedBatch.retry")
                        InkButton(variant: .quiet) {
                            ErrorDetails.copy(batch.details)
                            Announcer.say(XKL.tr("Details copied"))
                        } label: {
                            Text(exportKept: "Copy details")
                        }
                        .accessibilityIdentifier("failedBatch.copyDetails")
                    }
                }
            }
            .navigationTitle(batch.items.isEmpty ? XKL.tr("Export") : batch.summary)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Done", action: onClose)
                        .accessibilityIdentifier("failedBatch.close")
                }
            }
        }
    }
}
