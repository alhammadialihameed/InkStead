// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// The Calendar (design/elements/calendar.json, group 1 Controls). Apple step: UIKit for the month, a UICalendarView with
// single-date selection and dots as decorations, tinted with the accent; the week strip and a year of study days are
// our own SwiftUI views from the element tokens. VoiceOver: "Friday, 20 November, has a note, selected, button"; the
// year: "Study days, 2026: 214 days with reviews". HIG: Date pickers.

/// The month grid: pick a day; days with something carry a dot. Months page with the arrows and a swipe.
public struct InkMonthCalendar: View {
    @Binding private var selection: DateComponents?
    private let marked: Set<DateComponents>

    /// - Parameter marked: the days with a note, a task or an entry (year, month and day).
    public init(selection: Binding<DateComponents?>, marked: Set<DateComponents> = []) {
        _selection = selection
        self.marked = marked
    }

    public var body: some View {
        InkMonthCalendarView(selection: $selection, marked: marked)
    }
}

#if os(iOS)
struct InkMonthCalendarView: UIViewRepresentable {
    @Binding var selection: DateComponents?
    let marked: Set<DateComponents>

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.layoutDirection) private var layoutDirection

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UICalendarView {
        let view = UICalendarView()
        let single = UICalendarSelectionSingleDate(delegate: context.coordinator)
        view.selectionBehavior = single
        view.delegate = context.coordinator
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: UICalendarView, context: Context) {
        let coordinator = context.coordinator
        coordinator.set = { selection = $0 }
        let changedMarks = coordinator.marked != marked
        coordinator.marked = marked
        coordinator.dot = UIColor(CalendarTokens.dot(colors))
        view.calendar = calendar
        view.locale = locale
        view.tintColor = UIColor(CalendarTokens.chosenFill(colors))
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = isEnabled
        view.semanticContentAttribute = layoutDirection == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
        if let single = view.selectionBehavior as? UICalendarSelectionSingleDate, single.selectedDate != selection {
            single.setSelected(selection, animated: false)
        }
        if changedMarks {
            view.reloadDecorations(forDateComponents: Array(marked), animated: false)
        }
    }

    /// The month's height for the width it is offered, asked of UIKit each time: with a fixed intrinsic height the
    /// day numbers were cut off at large text sizes (iPad audit).
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UICalendarView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let fitting = uiView.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel
        )
        return CGSize(width: width, height: fitting.height)
    }

    @MainActor
    final class Coordinator: NSObject, UICalendarSelectionSingleDateDelegate, UICalendarViewDelegate {
        var set: (DateComponents?) -> Void = { _ in }
        var marked: Set<DateComponents> = []
        var dot: UIColor = .secondaryLabel

        func dateSelection(_ selection: UICalendarSelectionSingleDate, didSelectDate dateComponents: DateComponents?) {
            set(dateComponents.map { DateComponents(year: $0.year, month: $0.month, day: $0.day) })
        }

        func calendarView(_ calendarView: UICalendarView, decorationFor dateComponents: DateComponents) -> UICalendarView.Decoration? {
            let day = DateComponents(year: dateComponents.year, month: dateComponents.month, day: dateComponents.day)
            return marked.contains(day) ? .default(color: dot, size: .small) : nil
        }
    }
}
#else
/// On the Mac (the package's own tests) the graphical date picker stands in.
struct InkMonthCalendarView: View {
    @Binding var selection: DateComponents?
    let marked: Set<DateComponents>

    @Environment(\.calendar) private var calendar

    var body: some View {
        DatePicker("", selection: Binding(
            get: { selection.flatMap { calendar.date(from: $0) } ?? Date() },
            set: { selection = calendar.dateComponents([.year, .month, .day], from: $0) }
        ), displayedComponents: .date)
        .datePickerStyle(.graphical)
        .labelsHidden()
    }
}
#endif

/// The seven days of a week in one row: today filled, dots on days with items; a tap opens that day.
public struct InkWeekStrip: View {
    private let days: [Date]
    private let today: Date
    private let marked: Set<DateComponents>
    private let onOpen: (Date) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.calendar) private var calendar
    @Environment(\.inkEInk) private var eink

    /// - Parameter days: the seven days, in the calendar's order (the locale's first weekday first).
    public init(days: [Date], today: Date, marked: Set<DateComponents> = [], onOpen: @escaping (Date) -> Void) {
        self.days = days
        self.today = today
        self.marked = marked
        self.onOpen = onOpen
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                Button {
                    onOpen(day)
                } label: {
                    InkCalendarDay(
                        weekday: Text(day, format: .dateTime.weekday(.narrow)),
                        number: Text(day, format: .dateTime.day()),
                        isToday: calendar.isDate(day, inSameDayAs: today),
                        isFilled: calendar.isDate(day, inSameDayAs: today),
                        hasDot: marked.contains(calendar.dateComponents([.year, .month, .day], from: day))
                    )
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).day().month(.wide)))
                .accessibilityAddTraits(calendar.isDate(day, inSameDayAs: today) ? .isSelected : [])
            }
        }
    }
}

/// One day: its weekday letter and number, today's ring or the filled circle, and the dot.
struct InkCalendarDay: View {
    let weekday: Text?
    let number: Text
    var isToday = false
    var isFilled = false
    var hasDot = false

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let side = eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget
        VStack(spacing: 2) {
            if let weekday {
                weekday.font(.caption2.weight(.semibold)).foregroundStyle(CalendarTokens.weekday(colors))
            }
            ZStack {
                if isFilled {
                    Circle().fill(CalendarTokens.chosenFill(colors))
                } else if isToday {
                    Circle().strokeBorder(CalendarTokens.todayRing(colors), lineWidth: 1.5)
                }
                number
                    .font(.body.weight(isToday || isFilled ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isFilled ? CalendarTokens.chosenLabel(colors) : isToday ? CalendarTokens.todayLabel(colors) : CalendarTokens.day(colors))
            }
            .frame(width: side - 6, height: side - 6)
            Circle()
                .fill(isFilled ? CalendarTokens.dotChosen(colors) : CalendarTokens.dot(colors))
                .frame(width: 5, height: 5)
                .opacity(hasDot ? 1 : 0)
                .accessibilityHidden(true)
        }
        .frame(minWidth: side, minHeight: side)
        .contentShape(Rectangle())
    }
}

/// A year of study days: every day a square, filled on days with reviews.
public struct InkStudyYear: View {
    private let year: Int
    private let studied: Set<DateComponents>
    private let summary: Text

    @Environment(\.inkColors) private var colors
    @Environment(\.calendar) private var calendar

    /// - Parameter summary: what VoiceOver reads for the whole year ("Study days, 2026: 214 days with reviews").
    public init(year: Int, studied: Set<DateComponents>, summary: Text) {
        self.year = year
        self.studied = studied
        self.summary = summary
    }

    public var body: some View {
        let days = Self.days(of: year, calendar)
        // About 53 weeks wide: it scrolls sideways where the screen is narrower than the year.
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(rows: Array(repeating: GridItem(.fixed(10), spacing: 3), count: 7), spacing: 3) {
                ForEach(days, id: \.self) { day in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(studied.contains(day) ? CalendarTokens.study(colors) : CalendarTokens.empty(colors))
                        .frame(width: 10, height: 10)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    static func days(of year: Int, _ calendar: Calendar) -> [DateComponents] {
        guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
              let range = calendar.range(of: .day, in: .year, for: start) else { return [] }
        return range.compactMap { offset in
            calendar.date(byAdding: .day, value: offset - 1, to: start).map { calendar.dateComponents([.year, .month, .day], from: $0) }
        }
    }
}
