// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Where `LibraryStore.errorMessage` shows. A view that is up already
/// presenting a sheet can't show an alert, so the shell's alert would stay
/// hidden under Settings or the import sheet on iPad. Each sheet that can
/// fail registers here while it is on screen; the one that appeared last
/// (the top-most) shows the message, and the shell only when none is up.
@MainActor
@Observable
final class StoreErrorHosts {
    static let shared = StoreErrorHosts()

    /// Per library store (each window has its own), the hosts in the order they appeared.
    private var stacks: [ObjectIdentifier: [UUID]] = [:]

    func push(_ id: UUID, for store: LibraryStore) {
        let key = ObjectIdentifier(store)
        var stack = stacks[key] ?? []
        stack.removeAll { $0 == id }
        stack.append(id)
        stacks[key] = stack
    }

    func remove(_ id: UUID, for store: LibraryStore) {
        let key = ObjectIdentifier(store)
        stacks[key]?.removeAll { $0 == id }
        if stacks[key]?.isEmpty == true { stacks[key] = nil }
    }

    func isTop(_ id: UUID, for store: LibraryStore) -> Bool {
        stacks[ObjectIdentifier(store)]?.last == id
    }

    /// No sheet shows the error: the shell does.
    func isEmpty(for store: LibraryStore) -> Bool {
        stacks[ObjectIdentifier(store)]?.isEmpty ?? true
    }
}

private struct StoreErrorAlert: ViewModifier {
    let store: LibraryStore
    /// False for a screen that shows the error in its own form: it still
    /// keeps the alerts under it quiet.
    let showsAlert: Bool

    @State private var id = UUID()
    private var hosts: StoreErrorHosts { .shared }

    func body(content: Content) -> some View {
        // Read here, so the view updates when either changes.
        let shows = showsAlert && store.errorMessage != nil && hosts.isTop(id, for: store)
        content
            .onAppear { hosts.push(id, for: store) }
            .onDisappear { hosts.remove(id, for: store) }
            .inkAlert(
                Text("Something went wrong"),
                isPresented: Binding(get: { shows }, set: { if !$0 { store.errorMessage = nil } }),
                message: Text(verbatim: store.errorMessage ?? ""),
                actions: [
                    InkAlertAction(Text("Copy details")) {
                        let details = ErrorDetails.format(message: store.errorMessage ?? "")
                        ErrorDetails.copy(details)
                        store.show(L10n.tr("Details copied"))
                    },
                    InkAlertAction(Text("OK"), role: .cancel),
                ]
            )
    }
}

/// Merged banner shown when two or more errors are waiting ("View list", "Try these again") (Flow 13).
struct ManyErrorsBanner: View {
    @Bindable var queue: AppErrorQueue
    @Environment(\.inkColors) private var colors

    var body: some View {
        if queue.hasMany {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(colors.danger)
                    .accessibilityHidden(true)
                Text("\(queue.count) errors")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                Spacer(minLength: Tokens.Spacing.s2)
                InkButton(variant: .secondary) {
                    queue.showsList = true
                } label: {
                    Text("View list")
                }
                .accessibilityIdentifier("errors.viewList")
                if queue.hasRetryable {
                    InkButton(variant: .primary) {
                        queue.retryAll()
                    } label: {
                        Text("Try these again")
                    }
                    .accessibilityIdentifier("errors.tryAgain")
                }
                InkIconButton(Text("Dismiss"), systemImage: "xmark") {
                    queue.dismissAll()
                }
                .accessibilityIdentifier("errors.dismissAll")
            }
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.vertical, Tokens.Spacing.s2)
            .background(colors.dangerContainer)
            .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
            .accessibilityIdentifier("errors.manyBanner")
        }
    }
}

/// Full list of queued errors with "Copy details" and "Try these again" (Flow 13).
struct ErrorListSheet: View {
    @Bindable var queue: AppErrorQueue
    var onCopied: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            List {
                ForEach(queue.entries) { entry in
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        Text(verbatim: entry.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                        Text(verbatim: entry.message)
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                        HStack(spacing: Tokens.Spacing.s2) {
                            InkButton(variant: .quiet) {
                                _ = queue.copyDetails(for: entry)
                                onCopied()
                            } label: {
                                Text("Copy details")
                            }
                            .accessibilityIdentifier("errors.item.copy")
                            if entry.canRetry {
                                InkButton(variant: .secondary) {
                                    queue.retry(entry.id)
                                } label: {
                                    Text("Try again")
                                }
                                .accessibilityIdentifier("errors.item.retry")
                            }
                            Spacer()
                            InkIconButton(Text("Dismiss"), systemImage: "xmark") {
                                queue.dismiss(entry.id)
                            }
                        }
                    }
                    .padding(.vertical, Tokens.Spacing.s1)
                }
            }
            .navigationTitle("Errors")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SheetCloseButton { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    InkBarButton(L10n.tr("Copy details")) {
                        _ = queue.copyAllDetails()
                        onCopied()
                    }
                    .accessibilityIdentifier("errors.list.copyAll")
                    if queue.hasRetryable {
                        InkBarButton(L10n.tr("Try these again")) {
                            queue.retryAll()
                        }
                        .accessibilityIdentifier("errors.list.tryAgain")
                    }
                }
            }
        }
    }
}

extension View {
    /// Shows the store's error over this sheet while it is the top-most one
    /// (see `StoreErrorHosts`).
    func storeErrorAlert(_ store: LibraryStore, showsAlert: Bool = true) -> some View {
        modifier(StoreErrorAlert(store: store, showsAlert: showsAlert))
    }
}

/// The sheet's Close in the navigation bar: the system's close button on
/// iOS 26, the word Close before.
struct SheetCloseButton: View {
    let action: () -> Void

    var body: some View {
        if #available(iOS 26, *) {
            InkBarButton(role: .close, action: action) {
                Label("Close", systemImage: "xmark")
            }
        } else {
            InkBarButton("Close", action: action)
        }
    }
}

/// A failure shown in place, where the person is looking (flow 7: own
/// server, the six words, restore): the danger triangle, what happened in
/// a few words, and the reason under it.
struct SyncInlineError: View {
    let title: LocalizedStringKey
    let message: String

    @Environment(\.inkColors) private var colors

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                Text(verbatim: message)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(colors.danger)
        }
        .padding(Tokens.Spacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.dangerContainer))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("sync.inlineError")
    }
}
