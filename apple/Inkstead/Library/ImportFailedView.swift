// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Flow 1 `import-error`: the whole import couldn't start or read anything (a damaged .zip, a file that is not a
/// backup, a password nobody knows). What happened in one line, what to try in three, and the way on: How to export,
/// or Choose another file. Shown by the import report in place of "0 items are here".
struct ImportFailedView: View {
    let summary: ImportSummary
    let onHowTo: () -> Void
    let onChooseAnother: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var badge: CGFloat = 68

    /// "“Biology backup.zip” is locked, damaged, …", or the reason the account gave.
    private var reason: String {
        if let reason = summary.failedReason {
            return reason + " " + SLB.tr("Nothing came over.")
        }
        if summary.failedNames.count == 1, let name = summary.failedNames.first {
            return SLB.tr("“\(name)” is locked, damaged, or not a backup Inkstead can read. Nothing came over.")
        }
        let names = summary.failedNames.formatted(.list(type: .and))
        return SLB.tr("These files are locked, damaged, or not backups Inkstead can read: \(names). Nothing came over.")
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: Tokens.Spacing.s4) {
                    top
                    tries
                }
                .padding(EdgeInsets(top: 30, leading: 24, bottom: 18, trailing: 24))
            }
            actions
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("import.failed")
    }

    private var top: some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(colors.danger)
                .frame(width: badge, height: badge)
                .background(Circle().fill(colors.dangerContainer))
                .accessibilityHidden(true)
            Text(statesLib: "This file can't be imported")
                .font(.title2.weight(.bold))
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("import.failed.title")
            Text(verbatim: reason)
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    /// What to try, in the danger container (icon and words, not color alone).
    private var tries: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Image(systemName: "lightbulb")
                .font(.body.weight(.medium))
                .foregroundStyle(colors.onSurface)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text(statesLib: "What you can try")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Self.tryKeys.indices, id: \.self) { index in
                    Text(statesLib: Self.tryKeys[index])
                        .font(.footnote)
                        .foregroundStyle(colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(colors.dangerContainer, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("import.failed.tries")
    }

    private static var tryKeys: [LocalizedStringKey] {
        [
            "Export again from the app, and wait until the download has finished.",
            "Export without a password, or as PDF, and import that.",
            "Check that the file opens in the app it came from.",
        ]
    }

    private var actions: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Tokens.Spacing.s3))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
        return layout {
            InkButton(Text(statesLib: "How to export"), variant: .quiet, action: onHowTo)
                .accessibilityIdentifier("import.failed.howTo")
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            InkButton(Text(statesLib: "Choose another file"), action: onChooseAnother)
                .accessibilityIdentifier("import.failed.chooseAnother")
        }
        .padding(EdgeInsets(top: 4, leading: 24, bottom: 22, trailing: 24))
        .background(colors.surfaceRaised)
    }
}
