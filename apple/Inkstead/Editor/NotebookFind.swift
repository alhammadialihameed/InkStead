// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Search inside a notebook (flow 5, the prototype's in-notebook search and
// Search A3): a bar under the title bar with the field, "2 of 7" with
// previous and next, Ink or Ink and audio, and Done; the page strip counts
// the matches on each page; the match is boxed on the page; with Ink and
// audio the times the words were said are marks on the recording's
// waveform. It runs on the core's search in this notebook (Find in notebook
// of flow 2) and finds handwriting the core has recognized, scans and
// transcripts.

struct NotebookFindState: Equatable {
    var isOpen = false
    var query = ""
    /// "Ink and audio": spoken matches as marks on the recording.
    var withAudio = true
    var hits: [InkSourceHit] = []
    /// The query `hits` are for.
    var searched = ""
    /// The match on, among the ink matches.
    var index = 0
    /// Pages whose handwriting is being read before it can be found.
    var recognizing = 0
    /// Scanned pages whose pictures are being read before they can be found.
    var readingScans = 0
}

/// The counting and ordering behind the bar, kept apart for tests.
enum NotebookFind {
    /// A match on a page: handwriting, a scan or typed text, not a name or a transcript.
    static func isInk(_ hit: InkSourceHit) -> Bool {
        hit.source != .transcript && hit.source != .title && (hit.pageID != nil || hit.page != nil)
    }

    /// Where a hit's page is in the notebook, from 0.
    static func pageIndex(_ hit: InkSourceHit, pageIDs: [String]) -> Int? {
        if let id = hit.pageID, let index = pageIDs.firstIndex(of: id) { return index }
        if let page = hit.page, pageIDs.indices.contains(page) { return page }
        return nil
    }

    /// The ink matches in reading order: by page, then down the page, then across.
    static func inkHits(_ hits: [InkSourceHit], pageIDs: [String]) -> [InkSourceHit] {
        let ink = hits.enumerated().compactMap { offset, hit -> (Int, Int, InkSourceHit)? in
            guard isInk(hit), let page = pageIndex(hit, pageIDs: pageIDs) else { return nil }
            return (page, offset, hit)
        }
        return ink.sorted { a, b in
            if a.0 != b.0 { return a.0 < b.0 }
            let ra = a.2.boxes.first?.rect, rb = b.2.boxes.first?.rect
            if let ra, let rb {
                // The same line: left to right.
                if abs(ra.midY - rb.midY) > min(ra.height, rb.height) / 2 { return ra.midY < rb.midY }
                if ra.minX != rb.minX { return ra.minX < rb.minX }
            }
            return a.1 < b.1
        }.map(\.2)
    }

    /// Matches per page id, for the page strip.
    static func counts(_ inkHits: [InkSourceHit], pageIDs: [String]) -> [String: Int] {
        var counts: [String: Int] = [:]
        for hit in inkHits {
            guard let index = pageIndex(hit, pageIDs: pageIDs) else { continue }
            counts[pageIDs[index], default: 0] += 1
        }
        return counts
    }

    /// "2 of 7", or "No matches".
    static func position(_ index: Int, of count: Int) -> String {
        guard count > 0 else { return SearchL10n.tr("No matches") }
        let at = ((index % count) + count) % count
        return SearchL10n.format("%lld of %lld", at + 1, count)
    }

    /// The times the words were said in one recording, in order.
    static func spoken(_ hits: [InkSourceHit], rec: String) -> [InkSourceHit] {
        hits.filter { $0.source == .transcript && $0.target == rec }.sorted { ($0.atMs ?? 0) < ($1.atMs ?? 0) }
    }

    /// The recording to show spoken matches on: the one in the player when it
    /// has some, otherwise the one with the most.
    static func recording(for hits: [InkSourceHit], loaded: String?, recordings: [InkRecording]) -> InkRecording? {
        let spokenIDs = hits.filter { $0.source == .transcript }.compactMap(\.target)
        guard !spokenIDs.isEmpty else { return nil }
        if let loaded, spokenIDs.contains(loaded), let found = recordings.first(where: { $0.id == loaded }) { return found }
        let counted = Dictionary(spokenIDs.map { ($0, 1) }, uniquingKeysWith: +)
        return recordings.filter { counted[$0.id] != nil }.max { (counted[$0.id] ?? 0) < (counted[$1.id] ?? 0) }
    }

    /// Where on the waveform a time sits, 0 to 1.
    static func fraction(_ ms: Int64?, durationMs: UInt64) -> Double {
        guard durationMs > 0 else { return 0 }
        return min(1, max(0, Double(max(0, ms ?? 0)) / Double(durationMs)))
    }
}

extension NotebookEditorModel {
    var findPageIDs: [String] { pages.map(\.id) }

    var findInkHits: [InkSourceHit] { NotebookFind.inkHits(find.hits, pageIDs: findPageIDs) }

    var findCurrent: InkSourceHit? {
        let ink = findInkHits
        guard !ink.isEmpty else { return nil }
        return ink[((find.index % ink.count) + ink.count) % ink.count]
    }

    /// Matches per page while the bar is open.
    var findCounts: [String: Int] {
        guard find.isOpen else { return [:] }
        return NotebookFind.counts(findInkHits, pageIDs: findPageIDs)
    }

    /// The recording and its spoken matches, with "Ink and audio".
    var findSpoken: (recording: InkRecording, hits: [InkSourceHit])? {
        guard find.isOpen, find.withAudio,
              let recording = NotebookFind.recording(for: find.hits, loaded: playerRecording?.id, recordings: audio.recordings)
        else { return nil }
        return (recording, NotebookFind.spoken(find.hits, rec: recording.id))
    }

    /// Spoken matches on the player's waveform, 0 to 1.
    func findMarks(on recording: InkRecording) -> [Double] {
        guard let spoken = findSpoken, spoken.recording.id == recording.id else { return [] }
        return spoken.hits.map { NotebookFind.fraction($0.atMs, durationMs: recording.durationMs) }
    }

    /// Whether the bar can offer "Ink and audio": the notebook has recordings.
    var findHasAudio: Bool { hasAudio && !audio.recordings.isEmpty }

    func openFind() {
        guard canFindInNotebook else { return }
        if find.isOpen { return }
        find.isOpen = true
        searchBoxes = nil
        Task { await readHandwritingForFind() }
    }

    func toggleFind() {
        find.isOpen ? closeFind() : openFind()
    }

    func closeFind() {
        find = NotebookFindState(withAudio: find.withAudio)
        refreshSearchBoxes()
    }

    /// Runs the search for what is typed; the first match opens.
    @MainActor
    func runFind() async {
        let text = find.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = text.isEmpty ? [] : await findInNotebook(text)
        guard find.isOpen, find.query.trimmingCharacters(in: .whitespacesAndNewlines) == text else { return }
        find.hits = found
        find.searched = text
        find.index = 0
        showFindMatch()
    }

    /// Previous and next: on through the ink matches, stopping at the first and the last
    /// (find-bar.json: the arrow is off there, so "6 of 6" means the end).
    func stepFind(_ delta: Int) {
        let count = findInkHits.count
        guard count > 0 else { return }
        let next = min(max(find.index + delta, 0), count - 1)
        guard next != find.index else { return }
        find.index = next
        showFindMatch()
    }

    /// Opens the page of the match that is on and scrolls it into view.
    func showFindMatch() {
        guard let hit = findCurrent else {
            refreshSearchBoxes()
            return
        }
        if let index = NotebookFind.pageIndex(hit, pageIDs: findPageIDs), index != currentIndex {
            go(to: index)
        } else {
            refreshSearchBoxes()
        }
        let rects = hit.boxes.map(\.rect)
        if hit.source == .handwriting || hit.source == .scan, let first = rects.first {
            canvas?.reveal(pageRect: rects.dropFirst().reduce(first) { $0.union($1) })
        }
    }

    /// Plays a spoken match from 2 s before the word, as search does elsewhere.
    func playFindMatch(_ hit: InkSourceHit, in recording: InkRecording) {
        let at = UInt64(max(0, (hit.atMs ?? 0) - 2000))
        play(recording, from: at)
    }

    /// Handwriting is found once the core has read it: pages written since
    /// are read now, on this device, then the search runs again.
    @MainActor
    func readHandwritingForFind() async {
        saveNow()
        let pending = notebook.pagesToRecognize()
        guard !pending.isEmpty else {
            await readScansForFind()
            return
        }
        find.recognizing = pending.count
        let notebook = notebook
        let current = page
        let currentID = currentPage?.id
        let path = notebookPath
        let backend = library as? SourceSearchBackend
        for id in pending {
            guard find.isOpen else { break }
            let box = UncheckedFindPage(page: id == currentID ? current : nil, notebook: notebook, id: id)
            _ = await Task.detached(priority: .userInitiated) {
                let page = box.page ?? (try? box.notebook.openPage(id: box.id))
                return try? page?.recognizePage()
            }.value
            find.recognizing = max(0, find.recognizing - 1)
        }
        find.recognizing = 0
        backend?.refreshSearchSources(path)
        await readScansForFind()
        if find.isOpen, !find.query.isEmpty { await runFind() }
    }

    /// Scans on this notebook's pages are found once their pictures are
    /// read: the ones not read yet (saved with Recognize text off, or
    /// synced) are read now, then the search runs again.
    @MainActor
    func readScansForFind() async {
        let path = notebookPath
        // Right after a save they are read already, and found when that ends.
        guard !path.isEmpty, library is ScanTextBackend, !ScanPictureOCR.shared.isReading(path) else { return }
        let libraryBox = UncheckedSendable(library)
        let notebookBox = UncheckedSendable(notebook)
        let waiting = await Task.detached(priority: .userInitiated) { () -> [String] in
            let unread = NotebookPictureReader.unread(notebookPath: path, library: libraryBox.value)
            guard !unread.isEmpty else { return [] }
            return NotebookPictureRules.toRead(unread, on: NotebookPictureReader.pictures(in: notebookBox.value))
        }.value
        guard !waiting.isEmpty, find.isOpen else { return }
        find.readingScans = waiting.count
        let languages = ScanLanguages.stored.tags
        for src in waiting {
            guard find.isOpen else { break }
            _ = await Task.detached(priority: .userInitiated) {
                try? NotebookPictureReader.read(src: src, notebookPath: path, library: libraryBox.value, languages: languages)
            }.value
            HandwritingQueue.shared.pictureRead(NotebookPictureRules.itemPath(notebook: path, src: src))
            find.readingScans = max(0, find.readingScans - 1)
        }
        find.readingScans = 0
        (libraryBox.value as? SourceSearchBackend)?.refreshSearchSources(path)
        if find.isOpen, !find.query.isEmpty { await runFind() }
    }
}

private struct UncheckedFindPage: @unchecked Sendable {
    let page: PageBackend?
    let notebook: NotebookBackend
    let id: String
}

// MARK: - The bar

/// Under the title bar while searching the notebook (Search A3).
struct NotebookFindBar: View {
    @Bindable var model: NotebookEditorModel
    let isCompact: Bool

    @FocusState private var focused: Bool
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    private var count: Int { model.findInkHits.count }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            bar
            noMatch
        }
        // A bar of controls: it grows up to the third accessibility size.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.vertical, 8)
        .frame(minHeight: 56)
        .background(colors.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(search: "Find in this notebook"))
        .accessibilityIdentifier("find.bar")
        .task(id: model.find.query) {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            await model.runFind()
        }
        .onAppear { focused = model.find.query.isEmpty }
    }

    /// e2-find-none: what was looked for, and what to try.
    @ViewBuilder
    private var noMatch: some View {
        if count == 0, !model.find.searched.isEmpty, model.find.recognizing == 0, model.find.readingScans == 0 {
            Text(verbatim: SearchL10n.format("Nothing in this notebook matches “%@”. Check the spelling.", model.find.searched))
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("find.none")
        }
    }

    private var bar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s2) {
                field.frame(minWidth: typeSize.isAccessibilitySize ? 320 : 200, maxWidth: typeSize.isAccessibilitySize ? 480 : 320)
                position
                steps
                if model.findHasAudio, !isCompact { sourceSwitch }
                Spacer(minLength: 0)
                done
            }
            // Narrow, or the largest text: the switch goes under the field.
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                HStack(spacing: Tokens.Spacing.s2) {
                    field
                    done
                }
                HStack(spacing: Tokens.Spacing.s2) {
                    position
                    steps
                    Spacer(minLength: 0)
                    if model.findHasAudio { sourceSwitch }
                }
            }
        }
    }

    private var field: some View {
        InkSearchField(Text(search: "Find"), text: $model.find.query, cancelLabel: Text("Cancel"),
                       focus: $focused, fieldIdentifier: "find.field") {
            model.stepFind(1)
        }
        .textInputAutocapitalization(.never)
    }

    @ViewBuilder
    private var position: some View {
        if model.find.recognizing > 0 || model.find.readingScans > 0 {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(search: model.find.recognizing > 0 ? "Reading handwriting…" : "Reading scanned pages…")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
        } else if !model.find.searched.isEmpty {
            Text(verbatim: NotebookFind.position(model.find.index, of: count))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(count > 0 ? colors.onSurface : colors.onSurfaceMuted)
                .lineLimit(1)
                .fixedSize()
                .accessibilityIdentifier("find.position")
        }
    }

    private var steps: some View {
        HStack(spacing: 0) {
            stepButton("chevron.up", label: "Previous match", id: "find.previous", on: count > 0 && model.find.index > 0) {
                model.stepFind(-1)
            }
            stepButton("chevron.down", label: "Next match", id: "find.next", on: count > 0 && model.find.index < count - 1) {
                model.stepFind(1)
            }
        }
    }

    /// An arrow, off at the first or last match (find-bar.json); 44 pt.
    private func stepButton(_ symbol: String, label: String, id: String, on: Bool, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(on ? colors.onSurface : colors.onSurfaceDisabled)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .disabled(!on)
        .accessibilityLabel(Text(search: label))
        .accessibilityIdentifier(id)
    }

    /// Ink, or Ink and audio, on a sunken track with the chosen one raised.
    private var sourceSwitch: some View {
        HStack(spacing: 2) {
            switchItem("Ink", on: !model.find.withAudio, id: "find.ink") { model.find.withAudio = false }
            switchItem("Ink and audio", on: model.find.withAudio, id: "find.inkAndAudio") { model.find.withAudio = true }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.surfaceSunken))
        .fixedSize()
    }

    private func switchItem(_ key: String, on: Bool, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea {
            withInkAnimation(Tokens.Motion.select, action)
        } label: {
            Text(search: key)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(on ? colors.accent : colors.onSurface)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(minHeight: 30)
                .background {
                    if on {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(colors.surfaceRaised)
                            .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var done: some View {
        InkTapArea {
            withInkAnimation(Tokens.Motion.bar) { model.closeFind() }
        } label: {
            Text(search: "Done")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(colors.outlineStrong))
                .contentShape(Rectangle())
        }
        .fixedSize()
        .keyboardShortcut(.cancelAction)
        .accessibilityIdentifier("find.done")
    }
}

// MARK: - Spoken matches

/// Where the player sits while it is hidden: "Said 5 times" and the
/// recording's waveform with a mark at each time; a mark plays from there.
struct SpokenMatchesStrip: View {
    let model: NotebookEditorModel
    let recording: InkRecording
    let hits: [InkSourceHit]

    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.accent)
                .frame(width: 36, height: 36)
                .background(Circle().fill(colors.accentContainer))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: SearchL10n.format("Said %lld times", hits.count))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                Text(search: "Tap a mark to hear it")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .lineLimit(1)
            .fixedSize()
            .accessibilityElement(children: .combine)
            marks
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .frame(height: 52)
        .frame(maxWidth: 680)
        .background(Capsule().fill(colors.surfaceRaised))
        .overlay(Capsule().strokeBorder(colors.outline)) // outline-ok: the find bar's container; its field and buttons have their own
        .shadow(color: .black.opacity(0.10), radius: 12, y: 8)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("find.spoken")
    }

    private var marks: some View {
        GeometryReader { geo in
            let bars = (try? model.audioNotebook?.audioPath(rec: recording.id)).flatMap { Waveform.shared.bars(for: recording.id, path: $0) }
                ?? Array(repeating: 0.25, count: Waveform.barCount)
            ZStack(alignment: .leading) {
                HStack(alignment: .center, spacing: 2) {
                    ForEach(Array(bars.enumerated()), id: \.offset) { _, value in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(colors.outline)
                            .frame(height: max(4, 20 * CGFloat(value)))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: geo.size.height)
                .accessibilityHidden(true)
                ForEach(Array(hits.enumerated()), id: \.offset) { index, hit in
                    InkTapArea {
                        model.playFindMatch(hit, in: recording)
                    } label: {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Tokens.Ink.hlYellow)
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color(hex: 0xB07A00).opacity(0.6), lineWidth: 1)) // ink-content: the dark edge of a highlighter-yellow mark, as on the page
                            .frame(width: 6, height: geo.size.height + 8)
                            .frame(width: 22, height: geo.size.height + 12)
                            .contentShape(Rectangle())
                    }
                    .offset(x: geo.size.width * NotebookFind.fraction(hit.atMs, durationMs: recording.durationMs) - 11)
                    .accessibilityLabel(Text(verbatim: SearchL10n.format(
                        "Said at %@, %lld of %lld", AudioTime.clock(UInt64(max(0, hit.atMs ?? 0))), index + 1, hits.count
                    )))
                    .accessibilityHint(Text(speech: "Plays from here"))
                    .accessibilityIdentifier("find.spoken.mark")
                }
            }
        }
        .frame(height: 26)
        .frame(minWidth: 80)
        // The recording runs right to left in right-to-left layouts, as the player's does.
        .environment(\.layoutDirection, .leftToRight)
        .scaleEffect(x: direction == .rightToLeft ? -1 : 1, y: 1)
    }
}
