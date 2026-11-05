// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

/// The import sheet of flow 1: choose the app, then its export, then the
/// shelf fills up while the import runs, and the summary at the end.
struct ImportSheet: View {
    let request: ImportSheetRequest

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    private enum Step: Equatable {
        case pick
        case source(ImportApp)
    }

    @State private var step = Step.pick
    @State private var query = ""
    @State private var picking = false
    @State private var picked: [URL] = []
    @State private var pickedMeta = ""
    @State private var goingBack = false

    private var run: ImportRun? { store.importRun }

    var body: some View {
        VStack(spacing: 0) {
            if let run {
                if let summary = run.summary {
                    ImportReportView(summary: summary) { close() }
                } else {
                    header(title: Text("Importing"), canBack: false, canClose: false)
                    ImportProgressView(run: run) { dismiss() }
                }
            } else {
                switch step {
                case .pick:
                    header(title: Text("Import notes"), canBack: false, canClose: true)
                    pickStep
                        .transition(.inkSlide(goingBack ? .leading : .trailing, Tokens.Motion.crossfade))
                case .source(let app):
                    header(title: Text(verbatim: app.name), canBack: true, canClose: true)
                    sourceStep(app)
                        .transition(.inkSlide(.trailing, Tokens.Motion.crossfade))
                }
            }
        }
        .background(colors.surfaceRaised)
        .frame(minWidth: 0, idealWidth: 640, maxWidth: .infinity, minHeight: 0, idealHeight: 720, maxHeight: .infinity)
        .presentationSizing(ImportSheetSizing())
        .interactiveDismissDisabled(run != nil && run?.isFinished == false)
        .fileImporter(
            isPresented: $picking,
            allowedContentTypes: currentApp?.contentTypes ?? [],
            allowsMultipleSelection: currentApp?.allowsMultiple ?? false
        ) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            picked = urls
            pickedMeta = Self.meta(for: urls)
        }
        .onDisappear {
            // A finished run is forgotten once its report closes; one still
            // running keeps going and says so in a toast.
            if let run = store.importRun, run.isFinished { store.importRun = nil }
        }
    }

    private var currentApp: ImportApp? {
        if case .source(let app) = step { return app }
        return nil
    }

    private func close() {
        dismiss()
    }

    // MARK: Header

    private func header(title: Text, canBack: Bool, canClose: Bool) -> some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Group {
                if canBack {
                    Button {
                        goingBack = true
                        withInkAnimation(Tokens.Motion.crossfade) {
                            step = .pick
                            picked = []
                        }
                    } label: {
                        HStack(spacing: 2) {
                            Image(systemName: "chevron.backward").font(.body.weight(.semibold))
                            Text("Back")
                        }
                        .font(.callout.weight(.medium))
                        .foregroundStyle(colors.accent)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .padding(.horizontal, Tokens.Spacing.s2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("import.back")
                }
            }
            .frame(width: 100, alignment: .leading)
            title
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("import.title")
            Group {
                if canClose {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Close"))
                    .accessibilityIdentifier("import.close")
                }
            }
            .frame(width: 100, alignment: .trailing)
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: 64)
        .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
    }

    // MARK: Step 1, choose the app

    private var pickStep: some View {
        let groups = ImportApp.groups(matching: query)
        return ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                banner
                searchField
                if groups.isEmpty {
                    Text("No app with that name yet. Export your notes as PDF or Markdown and choose Other files.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .padding(.vertical, Tokens.Spacing.s3)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("import.noMatch")
                }
                ForEach(groups, id: \.group) { entry in
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        Text(verbatim: entry.group.title.uppercased(with: AppSettings.shared.locale))
                            .font(.footnote.weight(.semibold))
                            .tracking(0.4)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .padding(.top, Tokens.Spacing.s1)
                            .accessibilityAddTraits(.isHeader)
                        AppGrid(apps: entry.apps) { app in
                            goingBack = false
                            withInkAnimation(Tokens.Motion.crossfade) {
                                picked = []
                                step = .source(app)
                            }
                        }
                    }
                }
            }
            .padding(EdgeInsets(top: 20, leading: 24, bottom: 24, trailing: 24))
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var banner: some View {
        HStack(spacing: 20) {
            ZStack(alignment: .topLeading) {
                appTile("N").rotationEffect(.degrees(-8)).offset(x: 0, y: 14)
                appTile("O").offset(x: 16, y: 4)
                appTile("G", strong: true).rotationEffect(.degrees(6)).offset(x: 34, y: 18)
            }
            .frame(width: 88, height: 64, alignment: .topLeading)
            .environment(\.layoutDirection, .leftToRight)
            Image(systemName: "arrow.forward")
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.outlineStrong)
            BrandMark()
                .frame(height: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text("Bring your notes along")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(colors.onSurface)
                Text("Ink stays editable where the source allows it. Your originals are never changed.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .background(colors.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func appTile(_ letter: String, strong: Bool = false) -> some View {
        Text(verbatim: letter)
            .font(.callout.weight(.bold))
            .foregroundStyle(strong ? colors.onSurface : colors.onSurfaceMuted)
            .frame(width: 40, height: 40)
            .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(colors.outline))
    }

    private var searchField: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
            TextField(text: $query) { Text("Search apps and file types") }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel(Text("Search apps"))
                .accessibilityIdentifier("import.search")
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: Tokens.Size.hitTarget)
        .background(colors.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline))
    }

    // MARK: Step 2, choose the export

    private func sourceStep(_ app: ImportApp) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle(L10n.tr("1. Get your notes out of \(app.name)"))
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(app.steps.enumerated()), id: \.offset) { index, line in
                            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                                Text(verbatim: L10n.number(index + 1) + ".")
                                    .monospacedDigit()
                                Text(verbatim: line)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurface)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle(L10n.tr("2. Choose the export"))
                    if picked.isEmpty {
                        Button { picking = true } label: {
                            VStack(spacing: 6) {
                                Image(systemName: "folder")
                                    .font(.title3)
                                    .foregroundStyle(colors.accent)
                                Text("Choose in Files")
                                    .font(.callout.weight(.semibold))
                                    .foregroundStyle(colors.onSurface)
                                Text(verbatim: app.accepts)
                                    .font(.footnote)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(Tokens.Spacing.s4)
                            .frame(maxWidth: .infinity, minHeight: 108)
                            .background(colors.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(colors.outlineStrong, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("import.choose")
                    } else {
                        pickedRow
                    }
                }
                Button { start(app) } label: {
                    Text("Start import")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(picked.isEmpty ? colors.onSurfaceMuted : colors.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(picked.isEmpty ? colors.outline : colors.accent)
                        )
                }
                .buttonStyle(.plain)
                .disabled(picked.isEmpty)
                .accessibilityIdentifier("import.start")
            }
            .padding(EdgeInsets(top: 20, leading: 24, bottom: 24, trailing: 24))
        }
    }

    private var pickedRow: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: picked.count == 1 && picked[0].hasDirectoryPath ? "folder" : "doc")
                .font(.title3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: picked.count == 1 ? picked[0].lastPathComponent : L10n.tr("\(picked.count) files"))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                if !pickedMeta.isEmpty {
                    Text(verbatim: pickedMeta).font(.footnote)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { picking = true } label: {
                Text("Change")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 10)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("import.change")
        }
        .foregroundStyle(colors.onAccentContainer)
        .padding(.horizontal, 14)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(colors.accentContainer, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("import.picked")
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(verbatim: text.uppercased(with: AppSettings.shared.locale))
            .font(.footnote.weight(.semibold))
            .tracking(0.4)
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityAddTraits(.isHeader)
    }

    private func start(_ app: ImportApp) {
        guard !picked.isEmpty, store.backend != nil else { return }
        let run = ImportRun(app: app, parent: request.folder)
        let folder = request.folder
        store.importRun = run
        run.start(picked, store: store) { [weak store] summary in
            guard let store else { return }
            // Closed while it ran: a toast says it is done.
            if store.importSheet == nil { store.importFinishedInBackground(summary, folder: folder) }
        }
    }

    /// "214 KB" for a file, "3 files, 12 MB" for several, "Folder" for a folder.
    static func meta(for urls: [URL]) -> String {
        if urls.count == 1, urls[0].hasDirectoryPath { return L10n.tr("Folder") }
        var bytes: Int64 = 0
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            bytes += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        let size = bytes > 0 ? bytes.formatted(.byteCount(style: .file).locale(AppSettings.shared.locale)) : ""
        return size
    }
}

/// The app rows of one group, two side by side where there is room.
private struct AppGrid: View {
    let apps: [ImportApp]
    let onPick: (ImportApp) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 600

    var body: some View {
        let count = typeSize.isAccessibilitySize || width < 440 ? 1 : 2
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: count), spacing: 10) {
            ForEach(apps) { app in
                Button { onPick(app) } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        Text(verbatim: app.initial)
                            .font(.callout.weight(.bold))
                            .foregroundStyle(colors.onSurface)
                            .frame(width: 40, height: 40)
                            .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: app.name)
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(colors.onSurface)
                            Text(verbatim: app.what)
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(colors.outlineStrong)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                    .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colors.outline))
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("import.app.\(app.rawValue)")
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

// MARK: - Importing

/// "Bringing your notebooks over": the progress, the shelf that fills with
/// what came in, and the counts.
private struct ImportProgressView: View {
    let run: ImportRun
    let onBackground: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let slots = 7

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 18) {
                    InkLoader(size: 72)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(run.app.importer == .notebooks ? "Bringing your notebooks over" : "Bringing your notes over")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(colors.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: run.progressText)
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .contentTransition(.numericText())
                            .accessibilityIdentifier("import.progressText")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: L10n.number(run.percent) + "%")
                        .font(.system(size: 30, weight: .bold).monospacedDigit())
                        .foregroundStyle(colors.accent)
                        .contentTransition(.numericText())
                        .accessibilityHidden(true)
                }
                ProgressBar(fraction: Double(run.percent) / 100)
                    .accessibilityElement()
                    .accessibilityLabel(Text("Import progress"))
                    .accessibilityValue(Text(verbatim: L10n.number(run.percent) + "%"))
                shelf
                tiles
                HStack(spacing: 14) {
                    Text("You can close this and keep writing. We tell you when it is done.")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(action: onBackground) {
                        Text("Continue in background")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                            .padding(.horizontal, 20)
                            .frame(minHeight: 48)
                            .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline))
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .accessibilityIdentifier("import.background")
                }
            }
            .padding(EdgeInsets(top: 24, leading: 28, bottom: 26, trailing: 28))
        }
        .inkAnimation(Tokens.Motion.crossfade, value: run.done)
    }

    private var shelf: some View {
        let shown = Array(run.arrived.prefix(Self.slots))
        let more = run.arrived.count - shown.count
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(alignment: .firstTextBaseline) {
                Text("Just arrived")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                Spacer()
                if more > 0 {
                    Text(verbatim: L10n.tr("+\(more) more"))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(0..<Self.slots, id: \.self) { index in
                    if index < shown.count {
                        MiniCover(entry: shown[index])
                            .frame(width: 60, height: 80)
                            .transition(.inkPop(anchor: .bottom))
                    } else {
                        coverShape
                            .strokeBorder(colors.outline, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            .frame(width: 60, height: 80)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
            .background(colors.surface, in: UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14, style: .continuous))
            .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 4) }
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Just imported"))
            .accessibilityValue(Text(verbatim: run.arrived.map(\.shownName).joined(separator: ", ")))
            Text(verbatim: run.arrived.last.map { L10n.tr("\($0.shownName) just arrived") } ?? L10n.tr("Reading the export"))
                .font(.footnote)
                .foregroundStyle(colors.onSurface)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var tiles: some View {
        let unit: String = run.app.importer == .notebooks
            ? L10n.tr("of \(run.total) notebooks")
            : L10n.tr("of \(run.total) files")
        let columns = typeSize.isAccessibilitySize ? 1 : 3
        if run.app.importer != .folder {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: columns), alignment: .leading, spacing: 10) {
                CountTile(value: run.done, label: unit)
                if run.app.importer == .notebooks {
                    CountTile(value: run.pages, label: L10n.tr("pages as ink"))
                }
            }
        }
    }
}

/// A number over its label, on the sunken surface.
private struct CountTile: View {
    let value: Int
    let label: String
    var large = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value, format: .number.locale(AppSettings.shared.locale))
                .font(.system(size: large ? 26 : 24, weight: .bold).monospacedDigit())
                .foregroundStyle(colors.onSurface)
                .contentTransition(.numericText())
            Text(verbatim: label)
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Tokens.Spacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.surface, in: RoundedRectangle(cornerRadius: large ? 14 : 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A small cover for the shelf: a notebook's color, a paper card otherwise.
private struct MiniCover: View {
    let entry: LibraryEntry

    @Environment(\.inkColors) private var colors

    var body: some View {
        if entry.kind == .notebook {
            coverShape
                .fill(CoverColor.color(for: entry.notebookID ?? entry.path))
                .overlay(alignment: .leading) {
                    Rectangle().fill(.black.opacity(0.14)).frame(width: 7)
                }
                .clipShape(coverShape)
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(colors.page)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(colors.outline))
                .overlay(
                    Image(systemName: entry.kind.systemImage)
                        .foregroundStyle(colors.onSurfaceMuted)
                )
        }
    }
}

// MARK: - Report

/// The summary at the end of an import (Report A2).
struct ImportReportView: View {
    let summary: ImportSummary
    let onClose: () -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var savedReport: SharedFiles?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    top
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                        let columns = typeSize.isAccessibilitySize ? 1 : 3
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: columns), alignment: .leading, spacing: 10) {
                            ForEach(summary.tiles) { tile in
                                CountTile(value: tile.value, label: tile.label, large: true)
                            }
                        }
                        issues
                    }
                    .padding(EdgeInsets(top: 18, leading: 24, bottom: 18, trailing: 24))
                }
            }
            actions
        }
        .background(colors.surfaceRaised)
        .sheet(item: $savedReport) { shared in
            ShareSheet(items: shared.urls).ignoresSafeArea()
        }
    }

    private var top: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(colors.onAccent)
                .frame(width: 68, height: 68)
                .background(Circle().fill(colors.accent))
                .accessibilityHidden(true)
            Text(verbatim: summary.headline)
                .font(.title.weight(.bold))
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("report.title")
            Text(verbatim: summary.subtitle)
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(EdgeInsets(top: 30, leading: 28, bottom: 22, trailing: 28))
        .frame(maxWidth: .infinity)
        .background { DottedPaper(dot: colors.outline, spacing: 22) }
        .overlay(alignment: .bottom) { Rectangle().fill(colors.surfaceSunken).frame(height: 1) }
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .background(Circle().fill(colors.surfaceRaised))
                    .overlay(Circle().strokeBorder(colors.surfaceSunken))
            }
            .buttonStyle(.plain)
            .padding(14)
            .accessibilityLabel(Text("Close"))
            .accessibilityIdentifier("report.close")
        }
    }

    @ViewBuilder
    private var issues: some View {
        if summary.issues.isEmpty {
            Label("Everything came over. Nothing needs a look.", systemImage: "checkmark.circle")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
        } else {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Text(verbatim: summary.issuesTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(Array(summary.issues.enumerated()), id: \.element.id) { index, issue in
                        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                            Image(systemName: issue.icon)
                                .font(.body.weight(.medium))
                                .foregroundStyle(colors.warning)
                                .frame(width: 36, height: 36)
                                .background(colors.warningContainer, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                issue.title
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(colors.onSurface)
                                issue.detail
                                    .font(.footnote)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, Tokens.Spacing.s3)
                        .overlay(alignment: .top) {
                            if index > 0 { Rectangle().fill(colors.warningContainer).frame(height: 1) }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("report.finding.\(issue.id)")
                    }
                }
                .background(colors.warningContainer.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colors.warningContainer))
            }
        }
    }

    private var actions: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Tokens.Spacing.s3))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
        return layout {
            Button(action: saveReport) {
                Text("Save full report")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("report.save")
            Button {
                store.folderRequest = summary.folder
                onClose()
            } label: {
                Text("Show in library")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(colors.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(colors.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("report.show")
        }
        .padding(EdgeInsets(top: 4, leading: 24, bottom: 22, trailing: 24))
        .background(colors.surfaceRaised)
    }

    /// The report as a text file, every issue with its entries.
    private func saveReport() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(L10n.tr("Import report") + " " + summary.folderName + ".txt")
        do {
            try Data(summary.reportText.utf8).write(to: url)
            savedReport = SharedFiles(urls: [url])
        } catch {
            store.errorMessage = error.localizedDescription
        }
    }
}

extension View {
    /// The import sheet of flow 1, over the shell.
    func importSheet(_ store: LibraryStore) -> some View {
        modifier(ImportSheetModifier(store: store))
    }
}

private struct ImportSheetModifier: ViewModifier {
    @Bindable var store: LibraryStore

    func body(content: Content) -> some View {
        content.sheet(item: $store.importSheet) { request in
            ImportSheet(request: request)
                .environment(store)
                .inkThemed()
        }
    }
}

/// The sheet's size in the design: 640 by 720 points where there is room
/// (a page sheet on iPad), the usual sheet on iPhone.
struct ImportSheetSizing: PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        ProposedViewSize(width: 640, height: 720)
    }
}
