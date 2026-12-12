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
        case .today: "calendar.circle.fill"
        case .upcoming: "calendar.badge.clock"
        case .flagged: "flag.fill"
        case .all: "checklist"
        case .done: "checkmark.circle.fill"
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

    var body: some View {
        let today = DayString.today
        let views = KnowledgeSettings.shared.savedTaskViews
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                Text(k: "Tasks").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: typeSize.isAccessibilitySize ? 1 : 2)) {
                    ForEach(LumenTaskList.allCases, id: \.self) { list in
                        let count = model.tasks.filter { list.contains($0, today: today) }.count
                        InkTapArea { choose(list, nil) } label: {
                            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                                HStack {
                                    Image(systemName: list.symbol)
                                        .foregroundStyle(list == .flagged ? colors.danger : colors.accent)
                                        .accessibilityHidden(true)
                                    Spacer(minLength: 0)
                                    Text(verbatim: L10n.number(count)).font(.title2.bold().monospacedDigit())
                                }
                                Text(verbatim: list.title).font(.subheadline.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Tokens.Spacing.s3)
                            .background(selected == list ? colors.accentContainer : colors.surfaceRaised,
                                        in: RoundedRectangle(cornerRadius: 18))
                        }
                        .accessibilityAddTraits(selected == list ? .isSelected : [])
                        .accessibilityIdentifier("tasks.list.\(list.rawValue)")
                    }
                }
                heading(LumenTasksStrings.tr("Saved views"))
                if views.isEmpty {
                    Text(verbatim: LumenTasksStrings.tr("No saved views")).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                } else {
                    VStack(spacing: 0) {
                        ForEach(views) { view in
                            let count = model.count(TaskFilters(view: view).matches)
                            row(view.name, icon: view.icon, count: count) { choose(.all, view) }
                        }
                    }
                    .lumenCard(radius: 18, padding: nil)
                }
                heading(LumenTasksStrings.tr("Task files"))
                VStack(spacing: 0) {
                    row(LumenTaskFile.todo.path, icon: "checklist") { open(.todo) }
                    row(LumenTaskFile.calendar.path, icon: "calendar") { open(.calendar) }
                }
                .lumenCard(radius: 18, padding: nil)
            }
            .foregroundStyle(colors.onSurface)
            .padding(Tokens.Spacing.s4)
        }
    }

    private func heading(_ title: String) -> some View {
        Text(verbatim: title).font(.headline).padding(.top, Tokens.Spacing.s2).accessibilityAddTraits(.isHeader)
    }

    private func row(_ title: String, icon: String, count: Int? = nil, action: @escaping () -> Void) -> some View {
        InkTapArea { action() } label: {
            HStack {
                Image(systemName: icon).foregroundStyle(colors.accent).accessibilityHidden(true)
                Text(verbatim: title)
                Spacer(minLength: 0)
                if let count { Text(verbatim: L10n.number(count)) }
                Image(systemName: "chevron.forward").font(.footnote).accessibilityHidden(true)
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
    }
}
