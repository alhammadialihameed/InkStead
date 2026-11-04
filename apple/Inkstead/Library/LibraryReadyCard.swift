// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// "Your library is ready" (flow 11): under the library's notebooks after
/// the first run made a new library on this device. It says where the
/// library lives and offers the sample notebook or a new one; the line
/// under it removes the sample. It stays until its close button hides it.
struct LibraryReadyCard: View {
    /// The sample notebook while it is still in the library.
    let sample: LibraryEntry?
    let onOpenSample: (LibraryEntry) -> Void
    let onNewNotebook: () -> Void
    let onDeleteSample: (LibraryEntry) -> Void
    let onHide: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Room for the buttons beside the words, as in the design.
    @State private var hasRoom = true

    private var wide: Bool { hasRoom && !typeSize.isAccessibilitySize }

    private var place: String {
        UIDevice.current.userInterfaceIdiom == .pad
            ? L10n.tr("It lives in Files › On My iPad › Inkstead.")
            : L10n.tr("It lives in Files › On My iPhone › Inkstead.")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(alignment: .top, spacing: Tokens.Spacing.s4) {
                if wide {
                    HStack(spacing: 18) {
                        mark
                        words
                        buttons
                    }
                } else {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                        HStack(spacing: 18) {
                            mark
                            words
                        }
                        // Under each other at the accessibility sizes, so the
                        // card never grows wider than the library.
                        buttonStack { buttons }
                    }
                }
                Button(action: onHide) {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, -Tokens.Spacing.s2)
                .padding(.trailing, -Tokens.Spacing.s2)
                .accessibilityLabel(Text("Hide"))
                .accessibilityIdentifier("library.ready.hide")
            }
            .padding(EdgeInsets(top: 20, leading: 22, bottom: 20, trailing: 16))
            .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(colors.outline.opacity(0.7)))

            if let sample {
                deleteLine(sample)
                    .font(.footnote)
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= 640 } action: { hasRoom = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.ready")
    }

    private var buttonStack: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s3))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
    }

    /// "Don’t need the sample? Delete it": on one line, or the button under
    /// the question at the accessibility sizes.
    private func deleteLine(_ sample: LibraryEntry) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s2))
        return layout {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "info.circle")
                    .foregroundStyle(colors.onSurfaceMuted)
                Text("Don’t need the sample?")
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Button {
                onDeleteSample(sample)
            } label: {
                Text("Delete it")
                    .fontWeight(.semibold)
                    .foregroundStyle(colors.accent)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("library.ready.deleteSample")
        }
    }

    private var mark: some View {
        BrandMark()
            .frame(height: 40)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Your library is ready")
                .font(.reading(size: 18, weight: .semibold, relativeTo: .headline))
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: place + " " + (sample != nil
                ? L10n.tr("Start with the sample notebook, or make your own.")
                : L10n.tr("Make your first notebook.")))
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var buttons: some View {
        if let sample {
            Button {
                onOpenSample(sample)
            } label: {
                Text("Open the sample")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .padding(.horizontal, 18)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline))
            }
            .buttonStyle(.plain)
            .fixedSize()
            .accessibilityIdentifier("library.ready.openSample")
        }
        Button(action: onNewNotebook) {
            Label("New notebook", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onAccent)
                .padding(.horizontal, 18)
                .frame(minHeight: Tokens.Size.hitTarget)
                .background(colors.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityIdentifier("library.ready.newNotebook")
    }
}
