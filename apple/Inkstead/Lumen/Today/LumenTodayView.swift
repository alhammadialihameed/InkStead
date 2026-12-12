// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The Lumen Today (board places/Today, gen/places/today.js), behind `LumenFlags.today`, on iPhone and iPad.
///
/// The large title "Today" with the date as its over-line, so the page itself carries no second date (on iOS 18,
/// where the bar has no over-line, the date heads the page instead). Then the one hero card with the Lumen glow:
/// continue the item opened or edited last today, or start today's note when there is none. Then today's note and
/// quick capture, the agenda, the open tasks due today with their count, and what was opened or edited today. A
/// ticked task strikes through from the reading start, leaves after a moment and can be undone from the toast.
///
/// Only what the app already has: the same data as the old Today (LumenTodayModel). The places on a grouped canvas
/// with raised cards; on a regular width the agenda sits in a column beside the note and tasks, as on the board.
struct LumenTodayView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var model = LumenTodayModel()
    @State private var activityRevision = 0
    @State private var showsCamera = false
    /// Becomes true once the first load is done, so the lists arrive with their stagger.
    @State private var shown = false

    /// Today's date as the title's over-line: the weekday, then the day and month, with no comma between them
    /// ("Tuesday 9 December", shown in capitals by the bar), in the app's language and its day-month order.
    static func overline(_ date: Date = .now, locale: Locale = AppSettings.shared.locale) -> String {
        let weekday = date.formatted(.dateTime.weekday(.wide).locale(locale))
        let dayMonth = date.formatted(.dateTime.day().month(.wide).locale(locale))
        return "\(weekday) \(dayMonth)"
    }

    /// The live state the glow breathes for: an import running in the background. Otherwise it holds still.
    private var isLive: Bool {
        guard let run = store.importRun else { return false }
        return !run.isFinished
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                if sizeClass == .regular {
                    // iPad: the over-line and large title head the page itself, as on the board (places/Today); the
                    // split view's detail bar shows titles inline.
                    pageHeader
                } else if #unavailable(iOS 26) {
                    // No over-line in the bar before iOS 26: the date heads the page, once.
                    overlineText
                }
                hero
                    .background(alignment: .topLeading) {
                        if sizeClass != .regular { spokenOverline }
                    }
                if sizeClass == .regular {
                    HStack(alignment: .top, spacing: Tokens.Spacing.s6) {
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                            if model.hero != nil { noteCard }
                            tasksSection
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if !model.agenda.isEmpty {
                            agendaSection.frame(width: 330)
                        }
                    }
                } else {
                    if model.hero != nil { noteCard }
                    if !model.agenda.isEmpty { agendaSection }
                    tasksSection
                }
                openedSection
                if model.isEmpty {
                    InkEmptyState(systemImage: "sun.max",
                                  title: Text(verbatim: LumenTodayStrings.tr("Nothing for today yet")),
                                  message: Text(verbatim: LumenTodayStrings.tr("Notes, notebooks and files you open or edit today show up here.")))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("lumen.today.empty")
                }
            }
            .frame(maxWidth: sizeClass == .regular ? 980 : .infinity, alignment: .leading)
            .padding(.horizontal, sizeClass == .regular ? Tokens.Spacing.s6 : Tokens.Spacing.s4)
            .padding(.bottom, Tokens.Spacing.s8)
            .frame(maxWidth: .infinity)
        }
        .lumenCanvas(.grouped)
        .modifier(LumenTodayTitle(inPage: sizeClass == .regular))
        .fullScreenCover(isPresented: $showsCamera) {
            CameraPicker { data, ext in capturePhoto(data, ext: ext) }
                .ignoresSafeArea()
        }
        .onReceive(NotificationCenter.default.publisher(for: RecentActivity.changedNotification).receive(on: RunLoop.main)) { _ in
            activityRevision += 1
        }
        .task(id: "\(store.revision)|\(activityRevision)") {
            await model.load(store.backend)
            shown = true
        }
    }

    // MARK: Title

    private var overlineText: some View {
        Text(verbatim: Self.overline())
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityIdentifier("lumen.overline")
    }

    /// The date for VoiceOver on iPhone: the bar draws the over-line in its large-title area but hands only the title
    /// to VoiceOver, so the date is read here, before the hero card, as a heading. Nothing is drawn.
    private var spokenOverline: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: Self.overline()))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("lumen.overline")
            .accessibilitySortPriority(1)
    }

    /// The page's own title on iPad: over-line, then "Today" in the large title size.
    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            overlineText
            Text(verbatim: LumenTodayStrings.tr("Today"))
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
        }
        .accessibilityElement(children: .combine)
        // On the combined element: a child's identifier is gone once its children are combined.
        .accessibilityIdentifier("lumen.overline")
        .padding(.top, Tokens.Spacing.s2)
    }

    // MARK: Hero

    /// The one hero card of Today (glow.json: one per screen). Continue the last item, or start today's note.
    @ViewBuilder
    private var hero: some View {
        if let entry = model.hero {
            LumenGlowCard(isLive: isLive) {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Label {
                        Text(verbatim: LumenTodayStrings.tr("Continue where you left off"))
                    } icon: {
                        Image(systemName: entry.kind.systemImage)
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    Text(verbatim: entry.shownName)
                        .font(.title2.weight(.bold))
                        .lineLimit(wrappingAtLargeSizes: 2)
                    HStack(spacing: Tokens.Spacing.s1) {
                        Text(entry.kind.title)
                        Text(verbatim: "·")
                        EntryMeta(entry: entry)
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    InkButton(variant: .primary) {
                        store.open(entry, from: LumenTodayStrings.tr("Today"))
                    } label: {
                        Label(LumenTodayStrings.tr("Continue"), systemImage: "arrow.forward")
                    }
                    .padding(.top, Tokens.Spacing.s2)
                    .accessibilityIdentifier("lumen.today.continue")
                }
            }
            .accessibilityIdentifier("lumen.today.hero")
        } else {
            LumenGlowCard(isLive: isLive) {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Text(verbatim: LumenTodayStrings.tr("Today's note"))
                        .font(.title2.weight(.bold))
                    Text(verbatim: LumenTodayStrings.tr("Write or type the first lines of today."))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    captureButtons(primaryDaily: true)
                        .padding(.top, Tokens.Spacing.s2)
                }
            }
            .accessibilityIdentifier("lumen.today.hero")
        }
    }

    // MARK: Today's note

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(verbatim: LumenTodayStrings.tr("Today's note"))
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            captureButtons(primaryDaily: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    /// Today's note and quick capture, the same requests as the old Today (KnowledgeActions).
    private func captureButtons(primaryDaily: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s2) { captureRow(primaryDaily: primaryDaily) }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) { captureRow(primaryDaily: primaryDaily) }
        }
    }

    @ViewBuilder
    private func captureRow(primaryDaily: Bool) -> some View {
        InkButton(variant: primaryDaily ? .primary : .secondary) { KnowledgeActions.shared.request = .daily } label: {
            Label(LumenTodayStrings.tr("Open today's note"), systemImage: "calendar.day.timeline.leading")
        }
        .accessibilityIdentifier("lumen.today.daily")
        InkButton(variant: .secondary) { KnowledgeActions.shared.request = .capture(kind: "notebook", via: "app") } label: {
            Label(LumenTodayStrings.tr("Write"), systemImage: "pencil.tip")
        }
        InkButton(variant: .secondary) { KnowledgeActions.shared.request = .capture(kind: "note", via: "app") } label: {
            Label(LumenTodayStrings.tr("Type"), systemImage: "keyboard")
        }
        if CameraPicker.isAvailable {
            InkButton(variant: .secondary) { showsCamera = true } label: {
                Label(LumenTodayStrings.tr("Photo"), systemImage: "camera")
            }
        }
    }

    // MARK: Agenda

    private var agendaSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            sectionHeader(LumenTodayStrings.tr("Agenda"))
            VStack(spacing: 0) {
                ForEach(Array(model.agenda.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                        // A dated task has no time: no empty time column then.
                        if let start = item.start {
                            Text(verbatim: start)
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(colors.accent)
                                .frame(width: 52, alignment: .leading)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: item.title)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(colors.onSurface)
                            if let end = item.end {
                                Text(verbatim: end)
                                    .font(.footnote.monospacedDigit())
                                    .foregroundStyle(colors.onSurfaceMuted)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, Tokens.Spacing.s3)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .lumenStagger(index, shown: shown)
                    if index < model.agenda.count - 1 { Divider().padding(.leading, Tokens.Spacing.s4) }
                }
            }
            .lumenCard(padding: 0)
        }
    }

    // MARK: Tasks

    private var tasksSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(alignment: .firstTextBaseline) {
                sectionHeader(LumenTodayStrings.tr("Tasks for today"))
                Spacer(minLength: 0)
                // Count roll: the number of open tasks rolls as they are ticked off.
                Text(model.openCount, format: .number.locale(AppSettings.shared.locale))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(colors.onSurfaceMuted)
                    .inkRollingCount(model.openCount, lumen: true)
                    .accessibilityIdentifier("lumen.today.taskCount")
            }
            VStack(spacing: 0) {
                if model.tasks.isEmpty {
                    Text(verbatim: LumenTodayStrings.tr("Nothing due today."))
                        .font(.body)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Tokens.Spacing.s4)
                }
                ForEach(Array(model.tasks.enumerated()), id: \.element.id) { index, task in
                    LumenTodayTaskRow(task: task, isStruck: model.struck.contains(task.id),
                                      onTick: { tick(task) }, onOpen: { store.open(path: task.path) })
                        .lumenStagger(index, shown: shown)
                    if index < model.tasks.count - 1 { Divider().padding(.leading, 56) }
                }
            }
            .lumenCard(padding: 0)
        }
    }

    /// Ticks `task` off: the strike first, the file after the settle, Undo in the toast either way.
    private func tick(_ task: TaskEntry) {
        guard !model.struck.contains(task.id) else { return undo(task) }
        model.strike(task)
        store.toast = LibraryToast(message: LumenTodayStrings.tr("Task done"), actionTitle: LumenTodayStrings.tr("Undo")) {
            undo(task)
        }
        Task {
            try? await Task.sleep(for: LumenTodayModel.settle)
            guard model.struck.contains(task.id), let library = store.backend else { return }
            _ = try? NotebookTasks.setDone(task, true, library: library)
            model.markWritten(task)
            await model.load(store.backend)
        }
    }

    /// Takes a tick back: before it was written only the strike goes; after, the task is opened again in its file.
    private func undo(_ task: TaskEntry) {
        let write = model.undoNeedsWrite(task)
        model.unstrike(task)
        guard write, let library = store.backend else { return }
        _ = try? NotebookTasks.setDone(task, false, library: library)
        Task { await model.load(store.backend) }
    }

    // MARK: Opened today

    @ViewBuilder
    private var openedSection: some View {
        if !model.items.isEmpty {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                sectionHeader(LumenTodayStrings.tr("Opened or edited today"))
                VStack(spacing: 0) {
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { index, entry in
                        InkTapArea { store.open(entry, from: LumenTodayStrings.tr("Today")) } label: {
                            EntryRow(entry: entry)
                                .padding(.vertical, Tokens.Spacing.s2)
                                .padding(.horizontal, Tokens.Spacing.s4)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("today.item")
                        .lumenStagger(index, shown: shown)
                        if index < model.items.count - 1 { Divider().padding(.leading, 56) }
                    }
                }
                .lumenCard(padding: 0)
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(verbatim: title)
            .font(.title3.weight(.bold))
            .foregroundStyle(colors.onSurface)
            .accessibilityAddTraits(.isHeader)
    }

    /// Quick capture "Photo": a new notebook with the photo on its first page, as the old Today does.
    private func capturePhoto(_ data: Data, ext: String) {
        guard let library = store.backend else { return }
        do {
            let entry = try PhotoCapture.notebook(with: data, ext: ext, library: library)
            store.changed()
            store.open(entry, from: LumenTodayStrings.tr("Today"))
            QuickCaptureFiling.shared.offerMove(for: entry, in: store)
        } catch {
            store.errorMessage = error.userMessage
        }
    }
}

/// One open task of Today: the round check, the task's text (struck through from the reading start once ticked) and
/// where it comes from. The check is the whole leading target; the text opens the task's file.
struct LumenTodayTaskRow: View {
    let task: TaskEntry
    let isStruck: Bool
    let onTick: () -> Void
    let onOpen: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            InkTapArea(action: onTick) {
                Image(systemName: isStruck ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isStruck ? colors.accent : colors.onSurfaceMuted)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: task.text))
            .accessibilityValue(Text(verbatim: isStruck ? LumenTodayStrings.tr("Done") : LumenTodayStrings.tr("Open")))
            .accessibilityHint(Text(verbatim: LumenTodayStrings.tr("Ticks the task off")))
            .accessibilityIdentifier("lumen.today.check")
            InkTapArea(action: onOpen) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: task.text)
                        .font(.body.weight(.medium))
                        .foregroundStyle(isStruck ? colors.onSurfaceMuted : colors.onSurface)
                        .lumenStrike(isStruck, color: colors.onSurfaceMuted)
                        .lineLimit(wrappingAtLargeSizes: 2)
                    Text(verbatim: LibraryPath.lastComponent(task.path))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(wrappingAtLargeSizes: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("lumen.today.task")
        }
        .padding(.leading, Tokens.Spacing.s2)
        .padding(.trailing, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s1)
    }
}

/// Today's title: the bar's large title with the over-line on iPhone; on iPad the page heads itself, so the bar keeps
/// the name for the system (VoiceOver, the app switcher) without drawing it twice.
private struct LumenTodayTitle: ViewModifier {
    let inPage: Bool

    func body(content: Content) -> some View {
        if inPage {
            content
                .navigationTitle(Text(verbatim: LumenTodayStrings.tr("Today")))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
                }
        } else {
            content.lumenLargeTitle(LumenTodayStrings.tr("Today"), overline: LumenTodayView.overline())
        }
    }
}
