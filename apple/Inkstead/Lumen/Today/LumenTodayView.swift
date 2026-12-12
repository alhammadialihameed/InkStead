// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The Lumen Today (board places/Today, gen/places/today.js), behind `LumenFlags.today`, on iPhone and iPad.
///
struct LumenTodayView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var model = LumenTodayModel()
    @State private var currentDay = DayString.today
    @State private var session: StudySessionRequest?
    @Environment(\.dynamicTypeSize) private var typeSize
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
            VStack(alignment: .leading, spacing: 16) {
                if model.access == LumenAccess(store), model.access?.locked == false {
                    if typeSize.isAccessibilitySize && sizeClass == .regular {
                        pageHeader
                        LumenTodayWeek(model: model)
                    } else if sizeClass == .regular {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .bottom, spacing: 16) {
                                pageHeader.fixedSize(horizontal: true, vertical: false)
                                Spacer(minLength: 0)
                                LumenTodayWeek(model: model).fixedSize(horizontal: true, vertical: false)
                            }
                            VStack(alignment: .leading, spacing: 12) {
                                pageHeader
                                LumenTodayWeek(model: model)
                            }
                        }
                    } else {
                        if #unavailable(iOS 26) { overlineText }
                        LumenTodayWeek(model: model)
                            .background(alignment: .topLeading) {
                                if #available(iOS 26, *) { spokenOverline }
                            }
                    }
                    if model.showsEmptyDay {
                        VStack(spacing: 12) {
                            LumenEmptyPage()
                            Text(verbatim: DayWords.tr("Nothing planned.")).font(.title2.bold())
                            Text(verbatim: DayWords.tr("No tasks or calendar entries for this day."))
                                .font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
                            ViewThatFits(in: .horizontal) {
                                HStack { LumenTodayAgenda(model: model, actionOnly: true); openDaily(false) }
                                VStack { LumenTodayAgenda(model: model, actionOnly: true); openDaily(false) }
                            }
                        }
                        .multilineTextAlignment(.center)
                        .padding(.top, 40)
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("lumen.today.empty")
                    } else {
                        if model.isToday && (model.hero != nil || model.snapshot.modified == nil) { hero }
                        if sizeClass == .regular && !typeSize.isAccessibilitySize {
                            HStack(alignment: .top, spacing: Tokens.Spacing.s6) {
                                VStack(alignment: .leading, spacing: 16) {
                                    dailyAndStudy
                                    tasksSection
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                LumenTodayAgenda(model: model).frame(maxWidth: 330)
                            }
                        } else {
                            dailyAndStudy
                            tasksSection
                            LumenTodayAgenda(model: model)
                        }
                        openedSection
                    }
                }
            }
            .frame(maxWidth: sizeClass == .regular ? 980 : .infinity, alignment: .leading)
            .padding(.horizontal, sizeClass == .regular ? Tokens.Spacing.s6 : Tokens.Spacing.s4)
            .padding(.bottom, Tokens.Spacing.s8)
            .frame(maxWidth: .infinity)
        }
        .lumenCanvas(.grouped)
        .modifier(LumenTodayTitle(inPage: sizeClass == .regular, date: model.selected))
        .fullScreenCover(item: $session, onDismiss: { activityRevision += 1 }) { request in
            if let backend = store.backend {
                ReviewSessionView(library: backend, request: request, onOpen: { path, line in
                    session = nil
                    store.open(path: path, line: line)
                }, onOpenPage: { path, page in
                    session = nil
                    store.open(path: path, pageID: page)
                })
                .inkThemed()
            }
        }
        .fullScreenCover(isPresented: $showsCamera) {
            CameraPicker { data, ext in capturePhoto(data, ext: ext) }
                .ignoresSafeArea()
        }
        .onReceive(NotificationCenter.default.publisher(for: RecentActivity.changedNotification).receive(on: RunLoop.main)) { _ in
            activityRevision += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            if model.day == currentDay { model.selected = .now }
            currentDay = DayString.today
            activityRevision += 1
        }
        .onChange(of: store.handoff) { activityRevision += 1 }
        .onChange(of: store.studyRevision) { activityRevision += 1 }
        .onChange(of: KnowledgeSettings.shared.revision) { activityRevision += 1 }
        .task(id: LumenReadKey(store, day: model.day, activity: activityRevision)) {
            await model.load(store.backend, handoff: store.handoff, access: LumenAccess(store))
            shown = true
        }
    }

    @ViewBuilder
    private var dailyAndStudy: some View {
        if !model.isToday || model.hero != nil || model.snapshot.modified != nil { noteCard }
        studyCard
    }

    // MARK: Title

    private var overlineText: some View {
        Text(verbatim: Self.overline(model.selected))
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
            .accessibilityLabel(Text(verbatim: Self.overline(model.selected)))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("lumen.overline")
            .accessibilitySortPriority(1)
    }

    /// The page's own title on iPad: over-line, then "Today" in the large title size.
    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            overlineText
            Text(verbatim: TaskDates.display(model.day))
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
                HStack(alignment: .center, spacing: 16) {
                    heroDetails(entry)
                    if sizeClass == .regular && !typeSize.isAccessibilitySize, let page = heroPage {
                        Spacer(minLength: 0)
                        VStack(spacing: 2) {
                            Text(verbatim: L10n.number(page)).font(.largeTitle.bold().monospacedDigit())
                            Text(verbatim: pageLabel(page)).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                        .padding(.trailing, 12)
                    }
                }
            }
            .accessibilityIdentifier("lumen.today.hero")
        } else {
            dailyHero
        }
    }

    private var heroPage: Int? { model.snapshot.page ?? model.snapshot.position?.page }

    private func pageLabel(_ page: Int) -> String {
        if let total = model.snapshot.position?.total {
            return LumenLibraryStrings.tr("Page \(L10n.number(page)) of \(L10n.number(total))")
        }
        return DayWords.tr("Page \(page)")
    }

    private func heroDetails(_ entry: LibraryEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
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
            if let handoff = store.handoff, model.snapshot.remote?.path == handoff.path {
                if !handoff.deviceName.isEmpty {
                    Label(PlacesBidi.name(handoff.deviceName), systemImage: "arrow.triangle.2.circlepath")
                        .font(.subheadline)
                }
            }
            if let page = heroPage, sizeClass != .regular || typeSize.isAccessibilitySize {
                Text(verbatim: pageLabel(page)).font(.headline.monospacedDigit())
            }
            if let fraction = model.snapshot.position?.fraction, model.snapshot.page == nil {
                ProgressView(value: fraction).frame(maxWidth: 240)
            }
            let metadata = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 4))
            metadata {
                Text(entry.kind.title).fixedSize(horizontal: false, vertical: true)
                if !typeSize.isAccessibilitySize { Text(verbatim: "·") }
                EntryMeta(entry: entry)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            InkButton(variant: .primary) {
                if let handoff = store.handoff, handoff.path == model.snapshot.remote?.path {
                    store.continueHandoff()
                } else {
                    store.open(entry, from: LumenTodayStrings.tr("Today"))
                }
            } label: {
                Label(LumenTodayStrings.tr("Continue"), systemImage: "arrow.forward")
            }
            .padding(.top, Tokens.Spacing.s2)
            .accessibilityIdentifier("lumen.today.continue")
        }
    }

    private var dailyHero: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(verbatim: LumenTodayStrings.tr("Today's note"))
                .font(.title2.weight(.bold))
            dailySummary
            captureButtons(primaryDaily: true)
                .padding(.top, Tokens.Spacing.s2)
        }
        .padding(Tokens.Spacing.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { LumenGlow(isLive: isLive) }
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous))
        .lumenCard(radius: Tokens.Radius.xl, padding: 0)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lumen.today.hero")
    }

    // MARK: Today's note

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Circle().fill(Tokens.Ink.inkGreen).frame(width: 9, height: 9).accessibilityHidden(true)
                Text(verbatim: model.isToday ? LumenTodayStrings.tr("Today's note") : DayWords.tr("Daily note"))
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let date = model.snapshot.modified {
                    Text(verbatim: date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(AppSettings.shared.locale)))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(colors.onSurfaceMuted)
                        .accessibilityLabel(Text(verbatim: date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(AppSettings.shared.locale))))
                }
            }
            dailySummary
            captureButtons(primaryDaily: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    private func captureButtons(primaryDaily: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s2) {
                captures
                Spacer(minLength: 0)
                openDaily(primaryDaily)
            }
            VStack(alignment: .leading) {
                ViewThatFits(in: .horizontal) {
                    HStack { captures }
                    VStack(alignment: .leading) { captures }
                }
                openDaily(primaryDaily)
            }
        }
    }

    @ViewBuilder private var dailySummary: some View {
        if model.access == LumenAccess(store) {
            if let day = model.snapshot.daily {
                switch day.note {
                case .available(_, let excerpt) where !excerpt.isEmpty:
                    Text(verbatim: excerpt)
                        .font(.reading(.subheadline, weight: .regular))
                        .lineSpacing(4)
                        .lineLimit(wrappingAtLargeSizes: sizeClass == .regular ? 4 : 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background {
                            Canvas { context, size in
                                for y in stride(from: CGFloat(21), through: size.height, by: 23) {
                                    context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.5)),
                                                 with: .color(colors.accentContainer))
                                }
                            }.accessibilityHidden(true)
                        }
                        .accessibilityIdentifier("knowledge.excerpt")
                case .locked:
                    Label(LumenKnowledgeStrings.tr("Daily note locked"), systemImage: "lock")
                default:
                    EmptyView()
                }
            } else if let failure = model.snapshot.dailyError {
                Text(verbatim: failure).font(.footnote)
            }
        }
    }

    @ViewBuilder private func openDaily(_ primary: Bool) -> some View {
        if model.access == LumenAccess(store), let day = model.snapshot.daily {
            if case .available(let path, _) = day.note {
                InkButton(L10n.tr("Open"), variant: .quiet) {
                    if model.access == LumenAccess(store) { store.open(path: path) }
                }
                .accessibilityLabel(Text(verbatim: DayWords.tr("Open daily note")))
                .accessibilityIdentifier("lumen.today.daily")
            } else {
                LumenDailyAction(date: model.day, note: day.note, primary: primary, identifier: "lumen.today.daily")
                    .id(model.day)
            }
        }
    }

    @ViewBuilder
    private var captures: some View {
        if model.isToday {
            capture("pencil.tip", LumenTodayStrings.tr("Write")) {
                KnowledgeActions.shared.request = .capture(kind: "notebook", via: "app")
            }
            capture("keyboard", LumenTodayStrings.tr("Type")) {
                KnowledgeActions.shared.request = .capture(kind: "note", via: "app")
            }
            if CameraPicker.isAvailable {
                capture("camera", LumenTodayStrings.tr("Photo")) { showsCamera = true }
            }
        }
    }

    private func capture(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(symbol == "pencil.tip" ? colors.surface : colors.onSurface)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(symbol == "pencil.tip" ? colors.onSurface : colors.surfaceSunken, in: Capsule())
            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: title))
    }

    @ViewBuilder
    private var studyCard: some View {
        if let study = model.snapshot.study, model.isToday {
            ViewThatFits(in: .horizontal) {
                HStack { workload(study).layoutPriority(1); Spacer(minLength: 0); startStudy.fixedSize() }
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) { workload(study); startStudy }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lumenCard()
        }
    }

    static func openStudy(in store: LibraryStore) {
        store.sectionRequest = .study
    }

    private func workload(_ study: StudyOverviewInfo) -> some View {
        let decks = study.decks.filter { $0.depth == 0 && $0.waiting > 0 }.count
        let details = [
            DayWords.tr("About \(L10n.number(model.snapshot.minutes)) min"),
            DayWords.tr("\(L10n.number(decks)) decks"),
            AppSettings.shared.showStreak && study.streak > 0 ? LumenStudyStrings.tr("\(study.streak) days") : nil
        ].compactMap { $0 }.joined(separator: " · ")
        return InkTapArea { Self.openStudy(in: store) } label: {
            HStack(spacing: 12) {
                Image(systemName: "rectangle.stack")
                    .font(.title3.weight(.medium))
                    .frame(width: 44, height: 44)
                    .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: DayWords.tr("\(L10n.number(study.waiting)) cards due")).font(.headline)
                    Text(verbatim: details).font(.caption).foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(colors.onSurface)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("today.study.overview")
    }

    private var startStudy: some View {
        InkButton(DayWords.tr("Start")) {
            session = StudySessionRequest(deck: "", title: SL.tr("All decks"))
        }
        .accessibilityLabel(Text(s: "Start studying"))
        .accessibilityIdentifier("today.study.start")
    }

    // MARK: Tasks

    private var tasksSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(alignment: .firstTextBaseline) {
                sectionHeader(model.isToday ? LumenTodayStrings.tr("Tasks for today") : DayWords.tr("Tasks"))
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
                    Text(verbatim: model.isToday ? LumenTodayStrings.tr("Nothing due today.") : DayWords.tr("Nothing due."))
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
        guard let library = store.backend else { return }
        model.strike(task)
        store.toast = LibraryToast(message: LumenTodayStrings.tr("Task done"), actionTitle: LumenTodayStrings.tr("Undo")) {
            if store.backend === library { undo(task) }
        }
        Task {
            try? await Task.sleep(for: LumenTodayModel.settle)
            guard model.struck.contains(task.id), store.backend === library else { return }
            _ = try? NotebookTasks.setDone(task, true, library: library)
            model.markWritten(task)
            activityRevision += 1
        }
    }

    /// Takes a tick back: before it was written only the strike goes; after, the task is opened again in its file.
    private func undo(_ task: TaskEntry) {
        let write = model.undoNeedsWrite(task)
        model.unstrike(task)
        guard write, let library = store.backend else { return }
        _ = try? NotebookTasks.setDone(task, false, library: library)
        activityRevision += 1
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
                        .font(.subheadline.weight(.medium))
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
    let date: Date

    func body(content: Content) -> some View {
        if inPage {
            content
                .navigationTitle(Text(verbatim: TaskDates.display(DayString.make(date))))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
                }
        } else {
            content.lumenLargeTitle(TaskDates.display(DayString.make(date)), overline: LumenTodayView.overline(date))
        }
    }
}
