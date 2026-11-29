// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// Flow 1, Empty library A1: the quick actions, the "Get started" checklist
// and the empty shelf, in place of the one-line empty state on the library
// home. Scan is among the quick actions: every iPad that runs Inkstead has
// the document camera (flow 10); Record starts a recording in Voice notes.

/// The "Get started" steps and which are done. Step 1 is always done (the
/// library exists, so its place was chosen); step 4 is done when sync or a
/// folder of the person's own holds the library.
struct GetStarted: Equatable {
    var imported: Bool
    var wrote: Bool
    var syncOn: Bool

    static let stepCount = 4

    var doneCount: Int { 1 + (imported ? 1 : 0) + (wrote ? 1 : 0) + (syncOn ? 1 : 0) }
    var fraction: Double { Double(doneCount) / Double(Self.stepCount) }
    /// "1 of 4 done".
    var progressText: String { L10n.tr("\(doneCount) of \(Self.stepCount) done") }

    private static let importedKey = "library.getStarted.imported"
    private static let wroteKey = "library.getStarted.wrote"

    static func current(syncOn: Bool, defaults: UserDefaults = .standard) -> GetStarted {
        GetStarted(imported: defaults.bool(forKey: importedKey), wrote: defaults.bool(forKey: wroteKey), syncOn: syncOn)
    }

    static func markImported(_ defaults: UserDefaults = .standard) { defaults.set(true, forKey: importedKey) }
    static func markWrote(_ defaults: UserDefaults = .standard) { defaults.set(true, forKey: wroteKey) }
}

/// The empty library home.
struct LibraryStart: View {
    let onNotebook: () -> Void
    let onQuickNote: () -> Void
    let onRecord: () -> Void
    let onImport: () -> Void
    let onSync: () -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 900

    /// Four quick actions in a row where they fit.
    private var wide: Bool { width >= 600 && !typeSize.isAccessibilitySize }

    private var place: String {
        if LibraryStore.isInFolder { return LibraryPlace.folder?.name ?? L10n.tr("In a synced folder") }
        if store.syncInfo.clouds.contains(.iCloud) { return "iCloud Drive" }
        return UIDevice.current.userInterfaceIdiom == .pad ? L10n.tr("On this iPad") : L10n.tr("On this iPhone")
    }

    private var checklist: GetStarted {
        GetStarted.current(syncOn: store.syncInfo.isEnabled || LibraryStore.isInFolder)
    }

    var body: some View {
        // Flow 1 `empty`: the heading, the four quick actions, Get started and the empty shelf, stacked in one
        // column of at most 720 pt.
        VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
            heading
            quickActions
            getStarted
            shelf
        }
        .frame(maxWidth: 720, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.start")
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text("Start your library")
                .font(.reading(size: 26, weight: .semibold, relativeTo: .title))
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            Text("Write something new, or bring what you already have.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("start.heading")
    }

    // MARK: Quick actions

    /// New notebook, Quick note, Record and Import (decision 9, 2026-11-26: no Scan here; it is in New › More).

    private var quickActions: some View {
        let columns = wide
            ? Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 4)
            : [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 260 : 150), spacing: 12, alignment: .top)]
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            QuickActionCard(
                title: "New notebook", meta: "Pages for the pen", systemImage: "book.closed",
                tint: colors.accentContainer, ink: colors.onAccentContainer, identifier: "start.newNotebook",
                action: onNotebook
            )
            QuickActionCard(
                title: "Quick note", meta: "One page, right now", systemImage: "pencil",
                tint: colors.warningContainer, ink: colors.warning, identifier: "start.quickNote",
                action: onQuickNote
            )
            QuickActionCard(
                title: "Record", meta: "Audio with your notes", systemImage: "mic",
                tint: colors.dangerContainer, ink: colors.danger, identifier: "start.record",
                action: onRecord
            )
            QuickActionCard(
                title: "Import", meta: "From another app", systemImage: "square.and.arrow.down",
                tint: colors.surfaceSunken, ink: colors.onSurface, identifier: "start.import",
                action: onImport
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Create"))
    }

    // MARK: Get started

    private var getStarted: some View {
        let state = checklist
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                Text("Get started")
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text(verbatim: state.progressText)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            ProgressBar(fraction: state.fraction, height: 6)
                .padding(.vertical, 6)
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                StartStep(
                    number: 1, title: "Choose where your library lives", meta: Text(verbatim: place), isDone: true,
                    button: nil, identifier: "start.step.place"
                )
                divider
                StartStep(
                    number: 2, title: "Bring your notes from another app",
                    meta: Text("Goodnotes, Notability, OneNote and more"), isDone: state.imported,
                    button: .init(title: "Import", prominent: false, action: onImport), identifier: "start.step.import"
                )
                divider
                StartStep(
                    number: 3, title: "Write your first page", meta: Text("Pick a paper and start with the pen"), isDone: state.wrote,
                    button: .init(title: "Start", prominent: false, action: onNotebook), identifier: "start.step.write"
                )
                divider
                StartStep(
                    number: 4, title: "Use your notes on other devices", meta: Text("Your own cloud folder, or Inkstead Sync"),
                    isDone: state.syncOn,
                    button: .init(title: "Set up", prominent: false, action: onSync), identifier: "start.step.sync"
                )
            }
        }
        .padding(EdgeInsets(top: 22, leading: 22, bottom: 14, trailing: 22))
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(colors.outline))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("start.checklist")
    }

    private var divider: some View {
        Rectangle().fill(colors.surfaceSunken).frame(height: 1)
    }

    // MARK: The empty shelf

    /// The empty shelf as the design draws it: a plain empty line block under the checklist.
    private var shelf: some View {
        VStack(spacing: Tokens.Spacing.s1) {
            Text("Your shelf is empty")
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            Text("Notebooks you write or bring over show up here, newest first.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Tokens.Spacing.s2)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("start.shelf")
    }
}

/// One card of the row of quick actions: the icon on its tinted square, the
/// label and a one-line meta.
private struct QuickActionCard: View {
    let title: Text
    let meta: Text
    let systemImage: String
    let tint: Color
    let ink: Color
    let identifier: String
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    /// The icon's square grows with the text (HIG: Dynamic Type).
    @ScaledMetric(relativeTo: .callout) private var badge: CGFloat = 40

    init(title: LocalizedStringKey, meta: LocalizedStringKey, systemImage: String, tint: Color, ink: Color, identifier: String,
         action: @escaping () -> Void) {
        self.init(title: Text(title), meta: Text(meta), systemImage: systemImage, tint: tint, ink: ink, identifier: identifier, action: action)
    }

    init(title: Text, meta: Text, systemImage: String, tint: Color, ink: Color, identifier: String, action: @escaping () -> Void) {
        self.title = title
        self.meta = meta
        self.systemImage = systemImage
        self.tint = tint
        self.ink = ink
        self.identifier = identifier
        self.action = action
    }

    var body: some View {
        InkTapArea(action: action) {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: systemImage)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(ink)
                    .frame(width: badge, height: badge)
                    .background(tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    title
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                    meta
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(colors.outline))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

/// A row of the checklist: the circle (checked when done), the step and its
/// meta line, and its button while it is not done.
private struct StartStep: View {
    struct Action {
        let title: LocalizedStringKey
        let prominent: Bool
        let action: () -> Void
    }

    /// The step's number in its open circle.
    let number: Int
    let title: LocalizedStringKey
    let meta: Text
    let isDone: Bool
    let button: Action?
    let identifier: String

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The step's circle grows with the text (HIG: Dynamic Type).
    @ScaledMetric(relativeTo: .footnote) private var circle: CGFloat = 28

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s2))
            : AnyLayout(HStackLayout(spacing: 14))
        layout {
            HStack(spacing: 14) {
                Group {
                    if isDone {
                        Image(systemName: "checkmark")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(colors.onAccent)
                            .frame(width: circle, height: circle)
                            .background(Circle().fill(colors.accent))
                    } else {
                        Text(number, format: .number)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .frame(width: circle, height: circle)
                            .background(Circle().strokeBorder(colors.outlineStrong, lineWidth: 2))
                    }
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    // A done step is muted, not struck through, and its line says so: "Done · On this iPad".
                    Text(title)
                        .font(.callout)
                        .foregroundStyle(isDone ? colors.onSurfaceMuted : colors.onSurface)
                    (isDone ? Text("Done · \(meta)") : meta)
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(isDone ? Text("Done") : Text("Not done"))
            if let button, !isDone {
                InkTapArea(action: button.action) {
                    Text(button.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(button.prominent ? colors.onAccent : colors.onSurface)
                        .padding(.horizontal, Tokens.Spacing.s4)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(button.prominent ? colors.accent : colors.surfaceRaised)
                        )
                        .overlay {
                            if !button.prominent {
                                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(colors.outline)
                            }
                        }
                }
                .fixedSize()
                .accessibilityIdentifier(identifier + ".action")
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 60)
        .accessibilityIdentifier(identifier)
    }
}

/// A rounded progress bar in the accent.
struct ProgressBar: View {
    let fraction: Double
    var height: CGFloat = 8

    @Environment(\.inkColors) private var colors

    var body: some View {
        Capsule()
            .fill(colors.surfaceSunken)
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(colors.accent)
                        .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
            }
            .clipShape(Capsule())
    }
}

/// Dotted paper, as on a notebook page.
struct DottedPaper: View {
    let dot: Color
    let spacing: CGFloat

    var body: some View {
        Canvas { context, size in
            var y = spacing / 2
            while y < size.height {
                var x = spacing / 2
                while x < size.width {
                    context.fill(Path(ellipseIn: CGRect(x: x - 1.3, y: y - 1.3, width: 2.6, height: 2.6)), with: .color(dot))
                    x += spacing
                }
                y += spacing
            }
        }
    }
}

/// The ink squiggle and its yellow dot on the empty shelf.
private struct InkSquiggle: View {
    @Environment(\.inkColors) private var colors
    @State private var drawn: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / 150, proxy.size.height / 70)
            ZStack(alignment: .topLeading) {
                SquiggleShape()
                    .trim(from: 0, to: drawn)
                    .stroke(colors.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .frame(width: 150, height: 70)
                Circle()
                    .fill(Tokens.Ink.hlYellow)
                    .frame(width: 9, height: 9)
                    .offset(x: 129.5, y: 17.5)
                    .scaleEffect(drawn >= 1 ? 1 : 0.01)
            }
            .frame(width: 150, height: 70, alignment: .topLeading)
            .scaleEffect(scale, anchor: .topLeading)
        }
        // A drawing: the squiggle and its dot keep their places in Arabic too (UI-08 item 4).
        .environment(\.layoutDirection, .leftToRight)
        .onAppear {
            // Off, reduced or on e-ink, withInkAnimation sets it at once.
            withInkAnimation(Tokens.Motion.openNotebook) { drawn = 1 }
        }
    }
}

private struct SquiggleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 12, y: 48))
        path.addCurve(to: CGPoint(x: 36, y: 22), control1: CGPoint(x: 22, y: 26), control2: CGPoint(x: 30, y: 18))
        path.addCurve(to: CGPoint(x: 38, y: 48), control1: CGPoint(x: 42, y: 26), control2: CGPoint(x: 30, y: 48))
        path.addCurve(to: CGPoint(x: 60, y: 18), control1: CGPoint(x: 46, y: 48), control2: CGPoint(x: 50, y: 18))
        path.addCurve(to: CGPoint(x: 72, y: 48), control1: CGPoint(x: 70, y: 18), control2: CGPoint(x: 62, y: 48))
        path.addCurve(to: CGPoint(x: 90, y: 26), control1: CGPoint(x: 82, y: 48), control2: CGPoint(x: 82, y: 26))
        path.addCurve(to: CGPoint(x: 102, y: 48), control1: CGPoint(x: 98, y: 26), control2: CGPoint(x: 94, y: 48))
        path.addCurve(to: CGPoint(x: 118, y: 30), control1: CGPoint(x: 110, y: 48), control2: CGPoint(x: 112, y: 34))
        return path
    }
}
