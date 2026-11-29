// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Version history of a note, a notebook or a PDF (ORG-12): a timeline
/// grouped by day, a read-only preview with "Show changes", and "Restore
/// this version". A notebook's timeline holds the versions of all its
/// pages, a document's those of its annotations and ink. On iPad the
/// timeline and the preview sit side by side; in compact width the preview
/// is pushed.
struct VersionHistorySheet: View {
    let source: VersionSource
    /// Called after a restore, so the editor reads the note, page or
    /// annotations again.
    let onRestored: (NoteVersionInfo) -> Void

    init(source: VersionSource, onRestored: @escaping (NoteVersionInfo) -> Void) {
        self.source = source
        self.onRestored = onRestored
    }

    /// The versions of a note.
    init(library: LibraryBackend, path: String, onRestored: @escaping (NoteVersionInfo) -> Void) {
        self.init(source: NoteVersionSource(library: library, path: path) ?? NoVersions(), onRestored: onRestored)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var versions: [NoteVersionInfo] = []
    @State private var isLoaded = false
    @State private var selection: String?
    /// The compact stack's own path. It shared `selection` before, which `load()` sets to the newest
    /// version for the side-by-side layout; on an iPad form sheet the size class can read regular
    /// while loading and compact after, so the stack started with a value it never pushed and a
    /// tapped row opened nothing (E hand check, 28 Nov).
    @State private var path: [String] = []
    @State private var failure: String?

    private var selected: NoteVersionInfo? { versions.first { $0.id == selection } }

    var body: some View {
        Group {
            if sizeClass == .compact {
                NavigationStack(path: $path) {
                    timeline
                        .navigationDestination(for: String.self) { id in
                            if let version = versions.first(where: { $0.id == id }) {
                                preview(version)
                            }
                        }
                        .toolbar { doneButton }
                }
            } else {
                NavigationStack {
                    HStack(spacing: 0) {
                        timeline
                            .frame(width: 320)
                        Divider()
                        if let selected {
                            preview(selected)
                                .id(selected.id)
                        } else {
                            placeholder
                        }
                    }
                    .toolbar { doneButton }
                    .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
        .inkAlert(
            Text("Something went wrong"),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
            message: Text(verbatim: failure ?? ""),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
        .task { await load() }
    }

    private var doneButton: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            InkBarButton("Done") { dismiss() }
                .accessibilityIdentifier("history.done")
        }
    }

    // MARK: Timeline

    private var timeline: some View {
        Group {
            if !isLoaded {
                // version-history-loading: the versions, also those from other devices, are still being read.
                VStack(spacing: Tokens.Spacing.s3) {
                    ProgressView()
                        .accessibilityHidden(true)
                    Text(statesTools: "Loading versions…")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("history.loading")
            } else if versions.isEmpty {
                ContentUnavailableView {
                    Label { Text(history: "No versions yet") } icon: { Image(systemName: "clock.arrow.circlepath") }
                } description: {
                    switch source.kind {
                    case .note: Text(history: "Versions are saved while you write and when you close the note.")
                    case .notebook: Text(history: "Versions of each page are saved while you write and when you close the notebook.")
                    case .document: Text(history: "Versions are saved while you annotate and when you close the document.")
                    }
                }
                .accessibilityIdentifier("history.empty")
            } else {
                List(selection: sizeClass == .compact ? nil : $selection) {
                    ForEach(VersionDay.group(versions)) { day in
                        Section {
                            ForEach(day.versions) { version in
                                if sizeClass == .compact {
                                    InkTapArea(inList: true) { path = [version.id] } label: { VersionRow(version: version) }
                                        .listRowBackground(colors.surface)
                                } else {
                                    VersionRow(version: version)
                                        .tag(version.id)
                                        .listRowBackground(selection == version.id ? colors.accentContainer : colors.surface)
                                }
                            }
                        } header: {
                            DayHeader(day: day.day)
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .accessibilityIdentifier("history.timeline")
            }
        }
        .background(colors.surface)
        .navigationTitle(Text(history: "Version history"))
    }

    private var placeholder: some View {
        Text(history: "Choose a version to see it.")
            .foregroundStyle(colors.onSurfaceMuted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colors.surface)
    }

    private func preview(_ version: NoteVersionInfo) -> some View {
        VersionPreview(
            source: source, version: version,
            isNewest: version.id == versions.first(where: { $0.part == version.part })?.id,
            onRestore: { restore(version) },
            onRename: { name in rename(version, to: name) }
        )
    }

    // MARK: Actions

    private func load() async {
        let source = source
        let result = await Task.detached(priority: .userInitiated) { () async -> Result<[NoteVersionInfo], Error> in
            if STLTestState.isOn(.historySlow) { try? await Task.sleep(for: .seconds(3)) }
            do {
                return .success(try source.versions())
            } catch {
                return .failure(error)
            }
        }.value
        switch result {
        case .success(let list):
            versions = list
            if sizeClass != .compact, selection == nil || !list.contains(where: { $0.id == selection }) {
                selection = list.first?.id
            }
        case .failure(let error):
            failure = error.userMessage
        }
        isLoaded = true
    }

    private func restore(_ version: NoteVersionInfo) {
        do {
            try source.restore(version)
            onRestored(version)
            dismiss()
        } catch {
            failure = error.userMessage
        }
    }

    private func rename(_ version: NoteVersionInfo, to name: String) {
        do {
            try source.name(version, as: name)
            Task { await load() }
        } catch {
            failure = error.userMessage
        }
    }
}

/// A note without version history (a backend without it).
private final class NoVersions: VersionSource {
    var kind: VersionSourceKind { .note }
    func versions() throws -> [NoteVersionInfo] { [] }
    func content(of version: NoteVersionInfo, changes: Bool) throws -> VersionContent { .text("") }
    func restore(_ version: NoteVersionInfo) throws {}
    func name(_ version: NoteVersionInfo, as name: String) throws {}
}

/// "Page 3" or "Annotations", for versions of a notebook or document.
struct VersionPartText: View {
    let part: VersionPart

    var body: some View {
        switch part {
        case .note: EmptyView()
        case .page(_, let number?): Text(history: "Page \(number + 1)")
        case .page: Text(history: "Page")
        case .annotations: Text(history: "Annotations")
        }
    }
}

/// "Today", "Yesterday" or the date.
private struct DayHeader: View {
    let day: Date

    @Environment(\.inkColors) private var colors

    var body: some View {
        Group {
            if Calendar.current.isDateInToday(day) {
                Text(history: "Today")
            } else if Calendar.current.isDateInYesterday(day) {
                Text(history: "Yesterday")
            } else if Calendar.current.isDate(day, equalTo: .now, toGranularity: .year) {
                Text(day, format: .dateTime.weekday(.wide).day().month(.wide))
            } else {
                Text(day, format: .dateTime.day().month(.wide).year())
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(colors.onSurfaceMuted)
    }
}

/// Why a version was saved, in words.
struct VersionReasonText: View {
    let version: NoteVersionInfo

    var body: some View {
        switch version.reason {
        case .first: Text(history: "First version")
        case .edited: Text(history: "Edited")
        case .beforeChange: Text(history: "Before a large change")
        case .external: Text(history: "Changed outside Inkstead")
        case .restored:
            if let from = version.restoredFrom {
                Text(history: "Restored from \(Text(from, format: .dateTime.day().month(.abbreviated).hour().minute()))")
            } else {
                Text(history: "Restored")
            }
        }
    }
}

/// The device that saved a version.
struct VersionDeviceText: View {
    let version: NoteVersionInfo

    var body: some View {
        if version.thisDevice {
            // The device by its kind, as the design names it.
            Text(history: UIDevice.current.userInterfaceIdiom == .phone ? "This iPhone" : "This iPad")
        } else if version.deviceName.isEmpty {
            Text(history: "Another device")
        } else {
            Text(verbatim: version.deviceName)
        }
    }
}

private struct VersionRow: View {
    let version: NoteVersionInfo

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Tokens.Spacing.s2) {
                Text(version.time, format: .dateTime.hour().minute())
                    .font(.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle(colors.onSurface)
                if let name = version.name {
                    Text(verbatim: name)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(colors.onAccentContainer)
                        .padding(.horizontal, Tokens.Spacing.s2)
                        .padding(.vertical, 2)
                        .background(colors.accentContainer, in: Capsule())
                        .lineLimit(1)
                }
            }
            HStack(spacing: Tokens.Spacing.s1) {
                if version.part != .note {
                    VersionPartText(part: version.part)
                        .foregroundStyle(colors.onSurface)
                    Text(verbatim: "·")
                }
                VersionReasonText(version: version)
                Text(verbatim: "·")
                VersionDeviceText(version: version)
            }
            .font(.caption)
            .foregroundStyle(colors.onSurfaceMuted)
            .lineLimit(1)
        }
        .frame(minHeight: Tokens.Size.hitTarget, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("history.version")
    }
}

/// A version's text or page, or its changes against the version before it.
private struct VersionPreview: View {
    let source: VersionSource
    let version: NoteVersionInfo
    let isNewest: Bool
    let onRestore: () -> Void
    let onRename: (String) -> Void

    @Environment(\.inkColors) private var colors
    // Off at first (version-history): the plain version, Show changes turns the marks on.
    @AppStorage("history.showsChanges") private var showsChanges = false
    @State private var plain: VersionContent?
    @State private var changes: VersionContent?
    @State private var confirmsRestore = false
    @State private var naming = false
    @State private var nameText = ""
    /// Flow 13, Make a copy: the new note, for the alert that says where it is.
    @State private var copied: LibraryEntry?
    @State private var copyFailure: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Tokens.Spacing.s6)
                    .textSelection(.enabled)
            }
            .accessibilityIdentifier("history.preview")
        }
        .background(colors.surface)
        .task(id: showsChanges) { await load() }
        .inkAlert(
            Text(exportKept: "Copy made"),
            isPresented: Binding(get: { copied != nil }, set: { if !$0 { copied = nil } }),
            message: Text(verbatim: XKL.tr("“\(copied?.name ?? "")” is in the same folder as the original.")),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
        .inkAlert(
            Text("Something went wrong"),
            isPresented: Binding(get: { copyFailure != nil }, set: { if !$0 { copyFailure = nil } }),
            message: Text(verbatim: copyFailure ?? ""),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
        .inkAlert(
            Text(history: "Restore this version?"),
            isPresented: $confirmsRestore,
            message: restoreMessage,
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel),
                InkAlertAction(Text(history: "Restore")) { onRestore() },
            ]
        )
        .inkAlert(
            Text(history: "Name version"),
            isPresented: $naming,
            message: version.part == .note
                ? Text(history: "Named versions are kept until you delete the note.")
                : Text(history: "Named versions are kept until you delete it."),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel),
                InkAlertAction(Text(history: "Save")) { onRename(nameText) },
            ],
            field: AnyView(InkTextField(Text(history: "Name"), text: $nameText).accessibilityIdentifier("history.nameField"))
        )
    }

    private var restoreMessage: Text {
        switch version.part {
        case .note:
            Text(history: "The note's text becomes this version. The text it has now is kept as a version, and Undo takes the restore back.")
        case .page:
            Text(history: "The page becomes this version. What it has now is kept as a version, and Undo takes the restore back.")
        case .annotations:
            Text(history: "The highlights, notes and bookmarks become this version. What they are now is kept as a version.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(version.time, format: .dateTime.weekday(.wide).day().month(.wide).hour().minute())
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                HStack(spacing: Tokens.Spacing.s1) {
                    if version.part != .note {
                        VersionPartText(part: version.part)
                        Text(verbatim: "·")
                    }
                    VersionReasonText(version: version)
                    Text(verbatim: "·")
                    VersionDeviceText(version: version)
                }
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(1)
            }
            HStack(spacing: Tokens.Spacing.s2) {
                InkChip(Text(history: "Show changes"), isOn: $showsChanges)
                    .fixedSize()
                    .accessibilityIdentifier("history.showChanges")
                InkMenuButton {
                    InkMenuItemButton(Text(history: "Name version…"), systemImage: "tag") {
                        nameText = version.name ?? ""
                        naming = true
                    }
                    // Flow 13: this version as a new item next to the original (notes; see VersionCopying).
                    if let copier = source as? VersionCopying {
                        InkMenuItemButton(Text(exportKept: "Make a copy"), systemImage: "plus.square.on.square") {
                            do {
                                copied = try copier.makeCopy(of: version)
                            } catch {
                                copyFailure = error.userMessage
                            }
                        }
                        .accessibilityIdentifier("history.makeCopy")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                }
                .accessibilityLabel(Text("More"))
                .accessibilityIdentifier("history.more")
                Spacer(minLength: Tokens.Spacing.s2)
                InkButton { confirmsRestore = true } label: { Text(history: "Restore this version").lineLimit(1) }
                    .fixedSize()
                    .disabled(isNewest && version.reason != .beforeChange)
                    .accessibilityIdentifier("history.restore")
            }
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s3)
    }

    @ViewBuilder
    private var content: some View {
        switch showsChanges ? changes : plain {
        case .changes(let spans):
            Text(attributed(spans))
                .font(.body)
                .foregroundStyle(colors.onSurface)
        case .text(let text):
            Text(verbatim: text)
                .font(.body)
                .foregroundStyle(colors.onSurface)
        case .image(let png):
            if let image = UIImage(data: png) {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(maxWidth: image.size.width)
                    .overlay(Rectangle().stroke(colors.outline, lineWidth: 1)) // outline-ok: the page picture's frame
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(Text(history: "The page as it was"))
                    .accessibilityIdentifier("history.page")
            }
        case nil:
            ProgressView()
                .frame(maxWidth: .infinity)
        }
    }

    private func attributed(_ spans: [VersionDiffSpan]) -> AttributedString {
        var out = AttributedString()
        for span in spans {
            var part = AttributedString(span.text)
            switch span.kind {
            case .same:
                break
            case .added:
                part.backgroundColor = colors.successContainer
                part.accessibilityTextCustom = [HL.tr("Added")]
            case .removed:
                part.backgroundColor = colors.dangerContainer
                part.strikethroughStyle = .single
                part.foregroundColor = colors.onSurfaceMuted
                part.accessibilityTextCustom = [HL.tr("Removed")]
            }
            out += part
        }
        return out
    }

    private func load() async {
        let source = source, version = version, wantsChanges = showsChanges
        let loaded = await Task.detached(priority: .userInitiated) { () -> VersionContent in
            (try? source.content(of: version, changes: wantsChanges)) ?? (wantsChanges ? .changes([]) : .text(""))
        }.value
        if wantsChanges { changes = loaded } else { plain = loaded }
    }
}
