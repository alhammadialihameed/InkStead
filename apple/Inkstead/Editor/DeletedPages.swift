// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The row at the end of the page overview that opens Deleted pages
/// (PAG-08, `e2-overview`): full width, with the number of pages in it.
struct DeletedPagesRow: View {
    let count: Int
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: "trash")
                    .foregroundStyle(colors.onSurfaceMuted)
                Text("Deleted pages")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                Spacer(minLength: 0)
                Text(verbatim: "\(count)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .padding(.horizontal, Tokens.Spacing.s3 + 2)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surface))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pages.deleted")
    }
}

/// Deleted pages (PAG-08, `e2-deleted-pages`): each page faded, with its
/// number, the days it has left and Restore, which puts it back in its old
/// place. Pages are kept 30 days.
struct DeletedPagesSheet: View {
    @Bindable var model: NotebookEditorModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    private let columns = [GridItem(.adaptive(minimum: 100, maximum: 160), spacing: Tokens.Spacing.s4)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    Text("Kept for 30 days, then removed for good.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                    if model.deletedPages.isEmpty {
                        ContentUnavailableView("No deleted pages", systemImage: "trash")
                    } else {
                        LazyVGrid(columns: columns, spacing: Tokens.Spacing.s4) {
                            ForEach(model.deletedPages) { deleted in
                                DeletedPageCell(model: model, deleted: deleted)
                            }
                        }
                    }
                }
                .padding(Tokens.Spacing.s4)
            }
            .background(colors.surface)
            .navigationTitle("Deleted pages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("pages.deleted.done")
                }
            }
        }
        .accessibilityIdentifier("pages.deletedSheet")
    }
}

private struct DeletedPageCell: View {
    let model: NotebookEditorModel
    let deleted: InkDeletedPage

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: Tokens.Spacing.s1) {
            PageThumbnail(model: model, page: deleted.page)
                .opacity(0.45)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(colors.outline, lineWidth: 1))
                .accessibilityHidden(true)
            Text("Page \(deleted.number)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurface)
            Text("\(deleted.daysLeft) days left")
                .font(.caption)
                .foregroundStyle(deleted.daysLeft <= 3 ? colors.danger : colors.onSurfaceMuted)
            Button {
                model.restorePage(deleted.id)
                if model.deletedPages.isEmpty { dismiss() }
            } label: {
                Label("Restore", systemImage: "arrow.uturn.backward")
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: Tokens.Size.hitTarget)
            }
            .buttonStyle(.inkSecondary)
            .accessibilityLabel(Text("Restore page \(deleted.number)"))
            .accessibilityIdentifier("pages.deleted.restore.\(deleted.number)")
        }
    }
}
