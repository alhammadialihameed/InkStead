// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
#if canImport(InksteadCore)
import InksteadCore

struct LumenRecordingPages {
    static let limit: UInt32 = 20
    private(set) var rows: [RecordingRow] = []
    private(set) var offset: UInt64 = 0
    private(set) var more = true
    private(set) var locked: UInt32 = 0
    private(set) var unreadable: UInt32 = 0

    mutating func append(_ page: RecordingPage) {
        // Skips describe the entire scan, including sources outside this page.
        locked = page.skippedLocked
        unreadable = page.skippedUnreadable
        var seen = Set(rows.map(\.path))
        rows += page.rows.filter { seen.insert($0.path).inserted }
        offset += UInt64(Self.limit)
        more = offset < page.total
    }
}

struct LumenRecordings: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    let model: VoiceNotesModel
    let focus: (String) -> Void
    @State private var pages = LumenRecordingPages()
    @State private var request = 0
    @State private var loading = true
    @State private var failure: String?
    @State private var selection: RecordingRow?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                Text(verbatim: LumenVoiceStrings.tr("Recordings"))
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: LumenVoiceStrings.tr("Locked sources \(Int(pages.locked)) · Unreadable sources \(Int(pages.unreadable))"))
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("voice.skipped")
                    .opacity(loading && pages.offset == 0 ? 0 : 1)
                ForEach(pages.rows, id: \.path) { row in
                    InkTapArea { selection = row } label: { recording(row) }
                        .accessibilityIdentifier("voice.recording")
                }
                if let failure {
                    Text(verbatim: failure).foregroundStyle(colors.danger)
                }
                if loading || selection != nil {
                    ProgressView()
                } else if pages.more {
                    InkButton(Text(verbatim: LumenVoiceStrings.tr("Load more recordings")), variant: .secondary) {
                        request += 1
                    }
                    .accessibilityIdentifier("voice.moreRecordings")
                } else if pages.rows.isEmpty {
                    Text(verbatim: LumenVoiceStrings.tr("No recordings"))
                }
            }
            .padding(Tokens.Spacing.s4)
        }
        .background(colors.surfaceGrouped)
        .task(id: request) { await load() }
        .task(id: selection?.path) {
            if let selection { await open(selection) }
        }
    }

    private func recording(_ row: RecordingRow) -> some View {
        let date = Date(timeIntervalSince1970: Double(row.startedMs) / 1000)
        let duration = Duration.milliseconds(Int64(clamping: row.durationMs)).formatted(.time(pattern: .minuteSecond))
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(verbatim: row.title.isEmpty ? LibraryPath.stem(row.path) : row.title)
                .font(.headline).foregroundStyle(colors.onSurface)
            Text(verbatim: PlacesBidi.name(LibraryPath.stem(row.owner)))
            Text(verbatim: date.formatted(.dateTime.day().month().year().locale(AppSettings.shared.locale)) + " · " + duration)
                .monospacedDigit()
            if let waveform = row.waveform {
                LevelBars(levels: waveform.map { Float($0) / 255 }, color: colors.tint, width: 3, maxHeight: 32, minHeight: 2)
                    .transaction { $0.animation = nil }
            } else if !row.local {
                Text(verbatim: LumenVoiceStrings.tr("Not on this device"))
            } else {
                Text(verbatim: LumenVoiceStrings.tr("Waveform unavailable"))
            }
            Text(verbatim: row.hasTranscript ? LumenVoiceStrings.tr("Transcript available") : LumenVoiceStrings.tr("No transcript"))
        }
        .font(.subheadline)
        .foregroundStyle(colors.onSurfaceMuted)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Spacing.s4)
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Spacing.s4))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func load() async {
        let key = LumenReadKey(store)
        guard let backend = store.backend as? CoreLibraryBackend else {
            failure = LumenReadError.unavailable.userMessage
            loading = false
            return
        }
        loading = true
        failure = nil
        let offset = pages.offset
        let result = await Task.detached(priority: .userInitiated) {
            Result { try backend.library.recordingsOverview(offset: offset, limit: LumenRecordingPages.limit,
                                                            sampler: LumenRecordingSampler()) }
        }.value
        guard !Task.isCancelled, key == LumenReadKey(store) else { return }
        loading = false
        switch result {
        case .success(let page): pages.append(page)
        case .failure(let error): failure = error.userMessage
        }
    }

    private func open(_ row: RecordingRow) async {
        let key = LumenReadKey(store)
        let backend = model.backend
        let speech = model.library
        let result = await Task.detached(priority: .userInitiated) {
            Result { () -> (LibraryEntry, [InkVoiceMessage]) in
                let entry = try backend.item(row.owner)
                guard !entry.locked, !entry.encrypted else { throw LumenReadError.unavailable }
                if entry.kind == .notebook { return (entry, []) }
                let messages = try speech.voiceMessages(conversation: row.owner)
                guard messages.contains(where: { $0.id == row.id && $0.audioPath == row.path }) else {
                    throw LumenReadError.unavailable
                }
                return (entry, messages)
            }
        }.value
        guard !Task.isCancelled, key == LumenReadKey(store), store.backend === backend else { return }
        selection = nil
        switch result {
        case .success(let (entry, messages)):
            if entry.kind == .notebook {
                store.open(entry)
                store.lumenRecording = (LumenAccess(store), row.owner, row.id)
            } else {
                model.openRecording(in: row.owner, messages: messages)
                focus(row.id)
            }
        case .failure(let error):
            store.errorMessage = error.userMessage
        }
    }
}
#endif
