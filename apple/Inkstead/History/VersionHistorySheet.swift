// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Version history of a note (ORG-12): a timeline grouped by day, a
/// read-only preview with "Show changes", and "Restore this version". On
/// iPad the timeline and the preview sit side by side; in compact width the
/// preview is pushed.
struct VersionHistorySheet: View {
    let library: LibraryBackend
    let path: String
    /// Called after a restore, so the editor takes the note's text again.
    let onRestored: (NoteVersionInfo) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var versions: [NoteVersionInfo] = []
    @State private var isLoaded = false
    @State private var selection: String?
    @State private var failure: String?

    private var selected: NoteVersionInfo? { versions.first { $0.id == selection } }

    var body: some View {
        Group {
            if sizeClass == .compact {
                NavigationStack {
                    timeline
                        .navigationDestination(item: $selection) { id in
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
        .alert(
            Text("Something went wrong"),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: failure ?? "")
        }
        .task { await load() }
    }

    private var doneButton: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
                .accessibilityIdentifier("history.done")
        }
    }

    // MARK: Timeline

    private var timeline: some View {
        Group {
            if isLoaded, versions.isEmpty {
                ContentUnavailableView {
                    Label { Text(history: "No versions yet") } icon: { Image(systemName: "clock.arrow.circlepath") }
                } description: {
                    Text(history: "Versions are saved while you write and when you close the note.")
                }
            } else {
                List(selection: sizeClass == .compact ? nil : $selection) {
                    ForEach(VersionDay.group(versions)) { day in
                        Section {
                            ForEach(day.versions) { version in
                                if sizeClass == .compact {
                                    Button { selection = version.id } label: { VersionRow(version: version) }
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
            library: library, path: path, version: version, isNewest: version.id == versions.first?.id,
            onRestore: { restore(version) },
            onRename: { name in rename(version, to: name) }
        )
    }

    // MARK: Actions

    private func load() async {
        let library = library, path = path
        let result = await Task.detached(priority: .userInitiated) { () -> Result<[NoteVersionInfo], Error> in
            do {
                guard let history = library.history else { return .success([]) }
                return .success(try history.noteVersions(path))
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
            try library.history?.restoreVersion(path, version: version.id)
            onRestored(version)
            dismiss()
        } catch {
            failure = error.userMessage
        }
    }

    private func rename(_ version: NoteVersionInfo, to name: String) {
        do {
            try library.history?.nameVersion(path, version: version.id, name: name)
            Task { await load() }
        } catch {
            failure = error.userMessage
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
            Text(history: "This device")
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

/// A version's text, or its changes against the version before it.
private struct VersionPreview: View {
    let library: LibraryBackend
    let path: String
    let version: NoteVersionInfo
    let isNewest: Bool
    let onRestore: () -> Void
    let onRename: (String) -> Void

    @Environment(\.inkColors) private var colors
    @AppStorage("history.showsChanges") private var showsChanges = true
    @State private var text: String?
    @State private var changes: [VersionDiffSpan]?
    @State private var confirmsRestore = false
    @State private var naming = false
    @State private var nameText = ""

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
        .alert(Text(history: "Restore this version?"), isPresented: $confirmsRestore) {
            Button("Cancel", role: .cancel) {}
            Button { onRestore() } label: { Text(history: "Restore") }
                .accessibilityIdentifier("history.confirmRestore")
        } message: {
            Text(history: "The note's text becomes this version. The text it has now is kept as a version, and Undo takes the restore back.")
        }
        .alert(Text(history: "Name version"), isPresented: $naming) {
            TextField(text: $nameText) { Text(history: "Name") }
            Button("Cancel", role: .cancel) {}
            Button { onRename(nameText) } label: { Text(history: "Save") }
        } message: {
            Text(history: "Named versions are kept until you delete the note.")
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
                    VersionReasonText(version: version)
                    Text(verbatim: "·")
                    VersionDeviceText(version: version)
                }
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(1)
            }
            HStack(spacing: Tokens.Spacing.s2) {
                Toggle(isOn: $showsChanges) { Text(history: "Show changes").lineLimit(1) }
                    .toggleStyle(.button)
                    .fixedSize()
                    .accessibilityIdentifier("history.showChanges")
                Menu {
                    Button {
                        nameText = version.name ?? ""
                        naming = true
                    } label: {
                        Label { Text(history: "Name version") } icon: { Image(systemName: "tag") }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                }
                .accessibilityLabel(Text("More"))
                .accessibilityIdentifier("history.more")
                Spacer(minLength: Tokens.Spacing.s2)
                Button { confirmsRestore = true } label: { Text(history: "Restore this version").lineLimit(1) }
                    .buttonStyle(.borderedProminent)
                    .tint(colors.accent)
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
        if showsChanges, let changes {
            Text(attributed(changes))
                .font(.body)
                .foregroundStyle(colors.onSurface)
        } else if !showsChanges, let text {
            Text(verbatim: text)
                .font(.body)
                .foregroundStyle(colors.onSurface)
        } else {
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
        let library = library, path = path, id = version.id, wantsChanges = showsChanges
        let loaded = await Task.detached(priority: .userInitiated) { () -> ([VersionDiffSpan]?, String?) in
            guard let history = library.history else { return (nil, nil) }
            if wantsChanges {
                return ((try? history.versionChanges(path, version: id)) ?? [], nil)
            }
            return (nil, (try? history.versionText(path, version: id)) ?? "")
        }.value
        if wantsChanges { changes = loaded.0 } else { text = loaded.1 }
    }
}
