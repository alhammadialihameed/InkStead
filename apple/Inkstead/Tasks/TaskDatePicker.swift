// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The date and reminder picker of flow 9 (Main, Reminder A1): a popover at
// the task with the month, the quick days, Remind me, Repeat and Priority,
// and the line as it will be written in the file, in the code face. It
// writes only what the app reads back: the due date, the reminder
// `(@date time)` / `rem:`, the repeat rule and the priority.

/// What the picker edits, kept apart from the file until Done.
struct TaskDateDraft: Equatable {
    var fields: TaskFieldValues
    let source: TaskSource
    /// The priority level the task had, kept when its choice stays.
    let originalPriority: Int

    init(_ fields: TaskFieldValues, source: TaskSource) {
        self.fields = fields
        self.source = source
        originalPriority = fields.priority
    }

    var reminderTime: String? {
        guard let r = fields.reminder else { return nil }
        let parts = r.split(separator: " ")
        return parts.count > 1 ? String(parts[1]) : nil
    }

    /// Picks a due day; a reminder on the old due day moves with it.
    mutating func setDue(_ day: String?) {
        let old = fields.due
        fields.due = day
        guard let reminder = fields.reminder else { return }
        if let day {
            if old == nil || reminder.hasPrefix(old ?? "") {
                fields.reminder = day + (reminderTime.map { " " + $0 } ?? "")
            }
        } else {
            fields.reminder = nil
        }
    }

    /// A reminder at `time` ("09:00") on the due day, today when there is none.
    mutating func setReminder(_ time: String?) {
        guard let time else {
            fields.reminder = nil
            return
        }
        if fields.due == nil { fields.due = DayString.today }
        let day = fields.reminder.map { String($0.prefix(10)) } ?? fields.due ?? DayString.today
        fields.reminder = day + " " + time
    }

    /// Moves the reminder time by `minutes`, within the day.
    mutating func stepReminder(_ minutes: Int) {
        let time = reminderTime ?? "16:00"
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return }
        let total = min(max(0, parts[0] * 60 + parts[1] + minutes), 23 * 60 + 45)
        setReminder(String(format: "%02d:%02d", total / 60, total % 60))
    }

    mutating func setRepeat(_ rule: String?) {
        fields.recurrence = rule
        if rule != nil, fields.due == nil { fields.due = DayString.today }
    }

    mutating func setPriority(_ choice: TaskPriority) {
        fields.priority = choice.level(for: source, keeping: originalPriority)
    }

    /// Clear: no date, reminder or repeat; the priority stays.
    mutating func clear() {
        fields.due = nil
        fields.scheduled = nil
        fields.start = nil
        fields.reminder = nil
        fields.recurrence = nil
    }

    // The design's three (f9_date_picker): 9:00, 13:00, 17:30.
    static let presetTimes = ["09:00", "13:00", "17:30"]
}

struct TaskDatePicker: View {
    /// The task's words, for the title.
    let title: String
    let source: TaskSource
    /// Days that have open tasks, marked with a dot.
    var busyDays: Set<String> = []
    /// "Written to the file as" / "Written to todo.txt as".
    let fileLabel: String
    /// The line the file will have with these fields, when the app can say.
    let preview: (TaskFieldValues) -> String?
    let onDone: (TaskFieldValues) -> Void
    let onCancel: () -> Void

    @State private var draft: TaskDateDraft
    @State private var month: String
    @State private var other: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Compact on an iPhone, where the picker comes as a sheet (presentationCompactAdaptation) and fills its width.
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var compact: Bool { sizeClass == .compact }

    init(title: String, fields: TaskFieldValues, source: TaskSource, busyDays: Set<String> = [], fileLabel: String,
         preview: @escaping (TaskFieldValues) -> String?, onDone: @escaping (TaskFieldValues) -> Void, onCancel: @escaping () -> Void) {
        self.title = title
        self.source = source
        self.busyDays = busyDays
        self.fileLabel = fileLabel
        self.preview = preview
        self.onDone = onDone
        self.onCancel = onCancel
        let draft = TaskDateDraft(fields, source: source)
        _draft = State(initialValue: draft)
        _month = State(initialValue: String((fields.due ?? DayString.today).prefix(7)))
        _other = State(initialValue: draft.reminderTime.map { !TaskDateDraft.presetTimes.contains($0) } ?? false)
    }

    private var summary: String {
        let day = draft.fields.due.map { TaskDates.due($0) } ?? KL.tr("No date")
        guard let time = draft.reminderTime, let date = DayString.reminderDate("2026-01-01 " + time) else { return day }
        return day + ", " + date.formatted(Date.FormatStyle(locale: AppSettings.shared.locale).hour().minute())
    }

    var body: some View {
        Group {
            if compact {
                // The iPhone's sheet opens at half height: the choices scroll, and the written line with Clear and
                // Done stay pinned at its bottom (r13: they were 170 pt below the screen at the medium detent). One
                // scroll view throughout, so the view isn't rebuilt while the sheet settles (r13: the first tap on
                // Today was lost while a ViewThatFits switched from the plain to the scrolling form; and the copy it
                // measured stayed in the accessibility tree with the old line, r9).
                ScrollView { content(withFooter: false) }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        footer
                            .padding(.horizontal, Tokens.Spacing.s4)
                            .padding(.vertical, Tokens.Spacing.s3)
                            .background(colors.surfaceRaised)
                            .overlay(alignment: .top) { Rectangle().fill(colors.outline).frame(height: 1) }
                    }
            } else {
                // Its own height when it fits; it scrolls at the largest text sizes.
                ViewThatFits(in: .vertical) {
                    content(withFooter: true)
                    ScrollView { content(withFooter: true) }
                }
            }
        }
        // One column (f9_date_picker): about 380 pt in the iPad's popover; on an iPhone the sheet's own width, which
        // a fixed 760 pt ran off (r6c iPhone: Done at x 493 on a 402 pt screen).
        .frame(width: compact ? nil : CGFloat(typeSize.isAccessibilitySize ? 560 : 380))
        .frame(maxWidth: compact ? CGFloat.infinity : nil)
        .background(colors.surfaceRaised)
    }

    private func content(withFooter: Bool) -> some View {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                // "Date and reminder", then the task and what is chosen (f9_date_picker).
                Text(verbatim: KL.tr("Date and reminder"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: title + " · " + summary)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    // Two lines, more at the accessibility sizes (Phase 5, AX5).
                    .lineLimit(wrappingAtLargeSizes: 2)
                // One column everywhere (f9_date_picker): the month above the choices.
                let wide = false
                let layout = wide
                    ? AnyLayout(HStackLayout(alignment: .top, spacing: Tokens.Spacing.s6))
                    : AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s4))
                layout {
                    MonthGrid(month: $month, selected: draft.fields.due, busyDays: busyDays) { day in
                        draft.setDue(day)
                    }
                    .frame(width: wide ? 236 : nil)
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        quickDays
                        remindMe
                        repeatRow
                        priorityRow
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if withFooter { footer }
            }
            .padding(Tokens.Spacing.s4)
    }

    // MARK: Parts

    private var quickDays: some View {
        let days = TaskDates.quickDays()
        let labels = [KL.tr("Today"), KL.tr("Tomorrow"), TaskDates.weekdayName(days[2]), KL.tr("Next week")]
        let subs = [TaskDates.weekdayNumber(days[0]), TaskDates.weekdayNumber(days[1]), TaskDates.monthDay(days[2]),
                    TaskDates.weekdayDate(days[3])]
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s2) {
                ForEach(0..<4, id: \.self) { i in quickButton(labels[i], subs[i], day: days[i], id: Self.quickIDs[i]) }
            }
            VStack(spacing: Tokens.Spacing.s2) {
                ForEach(0..<4, id: \.self) { i in quickButton(labels[i], subs[i], day: days[i], id: Self.quickIDs[i]) }
            }
        }
    }

    /// Today, Tomorrow, the day after and Next week, for UI tests.
    private static let quickIDs = ["tasks.picker.today", "tasks.picker.tomorrow", "tasks.picker.dayAfter", "tasks.picker.nextWeek"]

    private func quickButton(_ label: String, _ sub: String, day: String, id: String) -> some View {
        let on = draft.fields.due == day
        return InkTapArea {
            draft.setDue(day)
            month = String(day.prefix(7))
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: label).font(.subheadline.weight(.semibold)).lineLimit(wrappingAtLargeSizes: 1)
                Text(verbatim: sub).font(.caption).foregroundStyle(on ? colors.onAccentContainer : colors.onSurfaceMuted).lineLimit(wrappingAtLargeSizes: 1)
            }
            .foregroundStyle(on ? colors.onAccentContainer : colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s2)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .background(chipShape.fill(on ? colors.accentContainer : colors.surfaceRaised))
            .overlay(chipShape.strokeBorder(colors.outlineStrong, lineWidth: on ? 0 : 1))
            .contentShape(chipShape)
        }
        .accessibilityLabel(Text(verbatim: label + ", " + sub))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var chipShape: RoundedRectangle { RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous) }

    private func sectionTitle(_ key: LocalizedStringKey) -> some View {
        Text(key, tableName: KL.table)
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityAddTraits(.isHeader)
    }

    private var remindMe: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            sectionTitle("Remind me")
            let selected = other ? "other" : (draft.reminderTime ?? "none")
            FlowRow {
                timeChip(KL.tr("None"), on: selected == "none", id: "none") {
                    other = false
                    draft.setReminder(nil)
                }
                ForEach(TaskDateDraft.presetTimes, id: \.self) { time in
                    let parts = time.split(separator: ":").compactMap { Int($0) }
                    timeChip(TaskDates.clock(hour: parts[0], minute: parts[1]), on: selected == time, id: time) {
                        other = false
                        draft.setReminder(time)
                    }
                }
                timeChip(KL.tr("Other…"), on: selected == "other", id: "other", icon: "clock") {
                    other = true
                    if draft.reminderTime == nil { draft.setReminder("16:00") }
                }
            }
            if other {
                HStack(spacing: Tokens.Spacing.s2) {
                    stepButton("minus", label: "15 minutes earlier") { draft.stepReminder(-15) }
                    Text(verbatim: draft.reminderTime.flatMap { t -> String? in
                        let p = t.split(separator: ":").compactMap { Int($0) }
                        return p.count == 2 ? TaskDates.clock(hour: p[0], minute: p[1]) : nil
                    } ?? "")
                    .font(.body.monospacedDigit().weight(.semibold))
                    .frame(minWidth: 72)
                    stepButton("plus", label: "15 minutes later") { draft.stepReminder(15) }
                    Text(k: "Steps of 15 minutes").font(.caption).foregroundStyle(colors.onSurfaceMuted)
                }
            }
            if draft.fields.reminder != nil, !KnowledgeSettings.shared.remindersOnThisDevice {
                Text(k: "Reminders are off on this device.").font(.caption).foregroundStyle(colors.onSurfaceMuted)
            }
        }
    }

    private func timeChip(_ label: String, on: Bool, id: String, icon: String? = nil, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon).font(.caption) }
                Text(verbatim: label).lineLimit(wrappingAtLargeSizes: 1)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(on ? colors.onAccentContainer : colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: 36)
            .background(chipShape.fill(on ? colors.accentContainer : colors.surfaceRaised))
            .overlay(chipShape.strokeBorder(colors.outlineStrong, lineWidth: on ? 0 : 1))
            .contentShape(chipShape)
        }
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("tasks.picker.time.\(id)")
    }

    private func stepButton(_ icon: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .frame(width: 36, height: 36)
                .background(chipShape.fill(colors.surfaceRaised))
                .overlay(chipShape.strokeBorder(colors.outlineStrong))
                .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .foregroundStyle(colors.onSurface)
        .accessibilityLabel(Text(label, tableName: KL.table))
    }

    private var repeatRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            sectionTitle("Repeat")
            let current = TaskRepeat(rule: draft.fields.recurrence)
            Segmented {
                ForEach(TaskRepeat.allCases.filter { $0 != .custom }) { choice in
                    segment(choice.title, on: current == choice, color: nil) {
                        draft.setRepeat(choice.rule(for: source))
                    }
                }
                InkMenuButton {
                    ForEach(TaskRepeat.customRules(for: source), id: \.self) { rule in
                        InkMenuItemButton(Recurrence.display(rule)) { draft.setRepeat(rule) }
                    }
                } label: {
                    segmentLabel(current == .custom ? Recurrence.display(draft.fields.recurrence ?? "") : TaskRepeat.custom.title,
                                 on: current == .custom, color: nil, flag: false)
                }
                .accessibilityLabel(Text(k: "Custom"))
                .accessibilityValue(Text(verbatim: current == .custom ? Recurrence.display(draft.fields.recurrence ?? "") : ""))
            }
        }
    }

    private var priorityRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            sectionTitle("Priority")
            let current = TaskPriority(level: draft.fields.priority, source: source)
            Segmented {
                ForEach([TaskPriority.none, .high, .medium, .low]) { choice in
                    segment(choice.title, on: current == choice, color: choice == .none ? nil : PriorityFlag.color(choice, colors)) {
                        draft.setPriority(choice)
                    }
                }
            }
        }
    }

    private func segment(_ title: String, on: Bool, color: Color?, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) { segmentLabel(title, on: on, color: color, flag: color != nil) }
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func segmentLabel(_ title: String, on: Bool, color: Color?, flag: Bool) -> some View {
        HStack(spacing: 4) {
            if flag { Image(systemName: "flag.fill").font(.caption2).foregroundStyle(color ?? colors.onSurface) }
            Text(verbatim: title).lineLimit(1).minimumScaleFactor(0.8)
        }
        .font(.footnote.weight(on ? .semibold : .medium))
        .foregroundStyle(on ? (color ?? colors.accent) : colors.onSurface)
        .frame(maxWidth: .infinity, minHeight: 34)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? colors.surfaceRaised : Color.clear)
            .shadow(color: .black.opacity(on ? 0.12 : 0), radius: 1.5, y: 1))
        .contentShape(Rectangle())
    }

    private var footer: some View {
        // The written line takes its own row, Clear and Done under it at the trailing end: the iPhone's sheet and the
        // iPad's one-column popover (f9_date_picker) are both too narrow for all three side by side.
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            if let line = preview(draft.fields) { lineBox(line) }
            HStack(spacing: Tokens.Spacing.s3) {
                Spacer(minLength: 0)
                clearButton
                doneButton
            }
        }
    }

    /// The line as it will be written to the file.
    private func lineBox(_ line: String) -> some View {
        Group {
            HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: fileLabel).font(.caption2).foregroundStyle(colors.onSurfaceMuted)
                    Text(verbatim: line)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        // Said as it is now: the label follows each change of the line.
                        .accessibilityLabel(Text(verbatim: line))
                        .accessibilityIdentifier("tasks.picker.line")
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(chipShape.fill(colors.surface))
            .overlay(chipShape.strokeBorder(colors.outline))
        }
    }

    private var clearButton: some View {
        InkTapArea {
            draft.clear()
            other = false
        } label: { Text(k: "Clear") }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(colors.accent)
            .frame(minHeight: Tokens.Size.hitTarget)
            .accessibilityIdentifier("tasks.picker.clear")
    }

    private var doneButton: some View {
        InkButton(variant: .primary) { onDone(draft.fields) } label: { Text(k: "Done") }
            .accessibilityIdentifier("tasks.picker.done")
    }
}

/// A row that wraps its chips onto the next line when they don't fit.
private struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { y += line + spacing; x = 0; line = 0 }
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { y += line + spacing; x = bounds.minX; line = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

/// The sunken track of a segmented choice.
private struct Segmented<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: 2) { content }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.surfaceSunken))
    }
}

/// The month of the picker: Monday or Sunday first as the language has it,
/// past days dimmed, today ringed, days with open tasks dotted.
private struct MonthGrid: View {
    @Binding var month: String
    let selected: String?
    let busyDays: Set<String>
    let onPick: (String) -> Void

    @Environment(\.inkColors) private var colors

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = AppSettings.shared.locale
        return c
    }

    private var monthDate: Date { DayString.date(month + "-01") ?? Date() }

    private var cells: [String?] {
        let c = calendar
        let first = monthDate
        let lead = (c.component(.weekday, from: first) - c.firstWeekday + 7) % 7
        let count = c.range(of: .day, in: .month, for: first)?.count ?? 30
        return Array(repeating: nil, count: lead) + (1...count).map { month + String(format: "-%02d", $0) }
    }

    var body: some View {
        let today = DayString.today
        VStack(spacing: Tokens.Spacing.s2) {
            HStack {
                Text(verbatim: monthDate.formatted(Date.FormatStyle(locale: AppSettings.shared.locale).month(.wide).year()))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                Spacer()
                InkTapArea { step(-1) } label: { Image(systemName: "chevron.backward").frame(width: 32, height: 32) }
                    .disabled(month <= String(today.prefix(7)))
                    .accessibilityLabel(Text(k: "Previous month"))
                InkTapArea { step(1) } label: { Image(systemName: "chevron.forward").frame(width: 32, height: 32) }
                    .accessibilityLabel(Text(k: "Next month"))
            }
            .foregroundStyle(colors.onSurface)
            let symbols = calendar.veryShortStandaloneWeekdaySymbols
            let shift = calendar.firstWeekday - 1
            let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(0..<7, id: \.self) { i in
                    Text(verbatim: symbols[(i + shift) % 7])
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .accessibilityHidden(true)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day { dayCell(day, today: today) } else { Color.clear.frame(height: 32) }
                }
            }
        }
    }

    private func dayCell(_ day: String, today: String) -> some View {
        let on = day == selected
        let past = day < today
        let number = Int(day.suffix(2)) ?? 0
        return InkTapArea { onPick(day) } label: {
            Text(number, format: .number)
                .font(.footnote.weight(on || day == today ? .semibold : .regular))
                .foregroundStyle(on ? colors.onAccent : past ? colors.onSurfaceMuted : colors.onSurface)
                .frame(width: 32, height: 32)
                .background(Circle().fill(on ? colors.accent : Color.clear))
                .overlay { if day == today && !on { Circle().strokeBorder(colors.accent, lineWidth: 1.5) } }
                .overlay(alignment: .bottom) {
                    if busyDays.contains(day) {
                        Circle().fill(on ? colors.onAccent : colors.accent).frame(width: 4, height: 4).offset(y: -3)
                    }
                }
                .frame(maxWidth: .infinity)
        }
        .disabled(past)
        .accessibilityLabel(Text(verbatim: TaskDates.weekdayDate(day)))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func step(_ delta: Int) {
        guard let moved = calendar.date(byAdding: .month, value: delta, to: monthDate) else { return }
        month = DayString.month(moved)
    }
}

/// The flag colors of flow 9: High red, Medium amber, Low blue.
enum PriorityFlag {
    static func color(_ priority: TaskPriority, _ colors: Tokens.Color) -> Color {
        switch priority {
        case .high: colors.danger
        case .medium: colors.warning
        // The ink blue is too dark on the dark themes; its light blue reads there.
        case .low: colors.surface == Tokens.dark.surface || colors.surface == Tokens.hcDark.surface
            ? Tokens.Ink.inkLightBlue : Tokens.Ink.inkBlue
        case .none: colors.onSurfaceMuted
        }
    }
}
