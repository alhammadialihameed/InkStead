// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// One row of the editor's More (flow 2, `e2-more`, `e2-phone-more`).
struct MoreRow: Identifiable {
    enum Kind {
        /// Closes the menu, then runs.
        case action(() -> Void)
        /// A switch: runs at once and the menu stays open.
        case toggle(isOn: Bool, () -> Void)
    }

    /// The accessibility identifier, also the row's identity.
    let id: String
    let title: Text
    let symbol: String
    var shortcut: String?
    var destructive = false
    /// False dims the row: unavailable items are dimmed, not removed (HIG Menus).
    var enabled = true
    let kind: Kind
}

/// The editor's More (#174, flow 2): everything that isn't on the bar, in
/// groups (the page, how you work, the notebook) with Delete page last in
/// the danger color. On an iPad it grows out of the More button as a menu of
/// 44 pt rows, in two columns when the window is wide (`e2-more`); on an
/// iPhone it is a sheet of grouped cards with the title and Done pinned
/// (`e2-phone-more`).
struct EditorMoreMenu: View {
    let groups: [[MoreRow]]
    /// Two columns (a wide iPad) or one.
    var columns = 1
    var asSheet = false
    /// A line above the rows of the phone's sheet (flow 14: what AI features do, while they are off).
    var note: Text?
    let onPick: (MoreRow) -> Void
    var onDone: () -> Void = {}

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if asSheet {
            sheet
        } else {
            menu
        }
    }

    // MARK: - iPad

    private var menu: some View {
        let rows = groups.flatMap { $0 }
        // At the accessibility sizes one wider column that scrolls: about 15 tall rows outgrow the screen, and in two
        // columns the titles broke mid-word (Phase 5 AX5 audit).
        let large = typeSize.isAccessibilitySize
        return ScrollView {
            Group {
            if columns > 1, !large {
                // The rows fill the first column top to bottom, then the second,
                // which takes the extra row, so Delete page ends it (e2-more).
                let half = rows.count / 2
                HStack(alignment: .top, spacing: Tokens.Spacing.s1) {
                    column(Array(rows.prefix(half)))
                    column(Array(rows.dropFirst(half)))
                }
                .frame(width: 540)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { index, group in
                        if index > 0 {
                            Divider().overlay(colors.outline).padding(.vertical, Tokens.Spacing.s1)
                        }
                        ForEach(group) { row in rowView(row) }
                    }
                }
                .frame(width: large ? 420 : 300)
            }
            }
            .padding(Tokens.Spacing.s2)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: large ? 640 : nil)
        .fixedSize(horizontal: false, vertical: !large)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("editor.moreMenu")
    }

    private func column(_ rows: [MoreRow]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in rowView(row) }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - iPhone

    private var sheet: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Tokens.Spacing.s3) {
                    if let note {
                        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                            Image(systemName: "info.circle")
                                .foregroundStyle(colors.accent)
                                .accessibilityHidden(true)
                            note
                                .font(.subheadline)
                                .foregroundStyle(colors.onAccentContainer)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(Tokens.Spacing.s4)
                        .background(colors.accentContainer, in: RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("editor.more.aiNote")
                    }
                    ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                        VStack(spacing: 0) {
                            ForEach(Array(group.enumerated()), id: \.element.id) { index, row in
                                if index > 0 {
                                    Divider().overlay(colors.outline).padding(.leading, 52)
                                }
                                rowView(row)
                            }
                        }
                        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
                    }
                }
                .padding(Tokens.Spacing.s4)
            }
            .background(colors.surfaceSunken)
            .navigationTitle(Text("More"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Done", action: onDone)
                        .accessibilityIdentifier("editor.more.done")
                }
            }
        }
        .accessibilityIdentifier("editor.moreMenu")
    }

    // MARK: - Rows

    private func rowView(_ row: MoreRow) -> some View {
        let isOn: Bool? = if case let .toggle(on, _) = row.kind { on } else { nil }
        // A row that is off draws in its own color, never faded (#237).
        let tint = !row.enabled ? colors.onSurfaceDisabled : row.destructive ? colors.danger : colors.onSurface
        // A menu row in a sheet: the menu item with the row's pressed fill.
        return InkMenuItemButton {
            onPick(row)
        } label: {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: row.symbol)
                    .font(.body)
                    .frame(width: 24)
                    .foregroundStyle(!row.enabled ? colors.onSurfaceDisabled : row.destructive ? colors.danger : colors.onSurfaceMuted)
                row.title
                    .foregroundStyle(tint)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // The shortcut makes room for the title at the accessibility sizes (a keyboard shows it anyway).
                if let shortcut = row.shortcut, !typeSize.isAccessibilitySize {
                    Text(verbatim: shortcut)
                        .font(.callout)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                if let isOn {
                    InkToggle(isOn: .constant(isOn)) { EmptyView() }
                        .labelsHidden()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(MoreRowStyle())
        .disabled(!row.enabled)
        .accessibilityValue(isOn.map { $0 ? Text("On") : Text("Off") } ?? Text(verbatim: ""))
        .accessibilityIdentifier(row.id)
    }
}

/// A row's pressed state: the sunken surface behind it.
private struct MoreRowStyle: ButtonStyle {
    @Environment(\.inkColors) private var colors

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .fill(configuration.isPressed ? colors.surfaceSunken : .clear)
            )
    }
}
