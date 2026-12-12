// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

enum LumenTaskList: String, CaseIterable {
    case today, upcoming, flagged, all, done

    var title: String {
        switch self {
        case .today: KL.tr("Today")
        case .upcoming: LumenTasksStrings.tr("Upcoming")
        case .flagged: LumenTasksStrings.tr("Flagged")
        case .all: LumenTasksStrings.tr("All")
        case .done: KL.tr("Done")
        }
    }

    var symbol: String {
        switch self {
        case .today: "calendar"
        case .upcoming: "calendar.badge.clock"
        case .flagged: "flag.fill"
        case .all: "checklist"
        case .done: "checkmark.circle"
        }
    }

    var hue: LumenTileHue {
        switch self {
        case .today: .blue
        case .upcoming: .yellow
        case .flagged: .red
        case .all: .slate
        case .done: .gray
        }
    }

    @MainActor
    func contains(_ task: TaskEntry, today: String, includeDone: Bool = false) -> Bool {
        if self == .done { return task.done }
        guard !task.done || includeDone else { return false }
        switch self {
        case .today: return TasksModel.day(task).map { $0 <= today } ?? false
        case .upcoming: return TasksModel.day(task).map { $0 > today } ?? false
        case .flagged: return TaskPriority(task) != .none
        case .all: return true
        case .done: return task.done
        }
    }
}

enum LumenTaskFile: String, Identifiable {
    case todo, calendar
    var id: String { rawValue }
    @MainActor var path: String { self == .todo ? KnowledgeSettings.shared.todoPath : KnowledgeSettings.shared.calendarPath }
}

struct LumenTaskLists: View {
    let model: TasksModel
    let selected: LumenTaskList?
    let choose: (LumenTaskList, SavedTaskView?) -> Void
    let open: (LumenTaskFile) -> Void
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.inkEInk) private var eink
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let today = DayString.today
        let views = KnowledgeSettings.shared.savedTaskViews
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                VStack(alignment: .leading, spacing: 3) {
                    let summary = Text(verbatim: KL.tr("\(model.openAll.count) open, from \(model.sourceCount) notes and files"))
                        .font(.footnote.weight(.medium)).foregroundStyle(colors.onSurfaceMuted)
                    if sizeClass == .compact { summary.textCase(.uppercase) }
                    Text(k: "Tasks").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    if sizeClass != .compact { summary }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 10) {
                    ForEach(LumenTaskList.allCases, id: \.self) { list in
                        let count = model.tasks.filter { list.contains($0, today: today) }.count
                        InkTapArea { choose(list, nil) } label: {
                            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                                HStack {
                                    let plain = eink || contrast == .increased
                                    Image(systemName: list.symbol)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(plain ? colors.onAccent : Tokens.Ink.inkWhite)
                                        .frame(width: 32, height: 32)
                                        .background(plain ? colors.accent : list.hue.fill, in: Circle())
                                        .accessibilityHidden(true)
                                    Spacer(minLength: 0)
                                    Text(verbatim: L10n.number(count)).font(.title2.bold().monospacedDigit())
                                }
                                Text(verbatim: list.title).font(.subheadline.weight(.semibold)).foregroundStyle(colors.onSurfaceMuted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Tokens.Spacing.s3)
                            .inkSelected(selected == list, in: RoundedRectangle(cornerRadius: 18),
                                         unselectedFill: colors.surfaceRaised, selectedFill: colors.surfaceRaised, edgeWidth: 2)
                        }
                        .accessibilityAddTraits(selected == list ? .isSelected : [])
                        .accessibilityIdentifier("tasks.list.\(list.rawValue)")
                    }
                }
                heading(LumenTasksStrings.tr("Saved views"))
                if views.isEmpty {
                    Text(verbatim: LumenTasksStrings.tr("No saved views")).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(views) { view in
                            let count = model.count(TaskFilters(view: view).matches)
                            row(view.name, icon: view.icon, hue: .teal, count: count) { choose(.all, view) }
                                .inkSelected(model.chosenView?.id == view.id, in: RoundedRectangle(cornerRadius: 16), edgeWidth: 2)
                                .accessibilityAddTraits(model.chosenView?.id == view.id ? .isSelected : [])
                            if view.id != views.last?.id { Divider().padding(.leading, 54) }
                        }
                    }
                    .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 18))
                }
                heading(LumenTasksStrings.tr("Task files"))
                VStack(spacing: 0) {
                    row(LumenTaskFile.todo.path, icon: "doc.text", hue: .slate) { open(.todo) }
                    Divider().padding(.leading, 54)
                    row(LumenTaskFile.calendar.path, icon: "calendar", hue: .orange) { open(.calendar) }
                }
                .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 18))
            }
            .foregroundStyle(colors.onSurface)
            .padding(Tokens.Spacing.s4)
        }
    }

    private func heading(_ title: String) -> some View {
        Text(verbatim: title).font(.footnote.weight(.semibold)).foregroundStyle(colors.onSurfaceMuted)
            .padding(.leading, 6).padding(.top, 8).accessibilityAddTraits(.isHeader)
    }

    private func row(_ title: String, icon: String, hue: LumenTileHue, count: Int? = nil, action: @escaping () -> Void) -> some View {
        InkTapArea { action() } label: {
            HStack(spacing: 12) {
                LumenSettingsTile(icon, hue: hue)
                Text(verbatim: title)
                Spacer(minLength: 0)
                if let count { Text(verbatim: L10n.number(count)).foregroundStyle(colors.onSurfaceMuted) }
                Image(systemName: "chevron.forward").foregroundStyle(colors.onSurfaceMuted).font(.footnote).accessibilityHidden(true)
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
    }
}
