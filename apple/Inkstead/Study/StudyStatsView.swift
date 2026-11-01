// SPDX-License-Identifier: GPL-3.0-or-later

import Charts
import SwiftUI

// Progress and statistics (LRN-05 step 9, flow 6 "Stats" A1): the streak,
// reviews, retention and time a day, study days over the year, reviews a
// day split into right and Again, the next 30 days, and a note when the
// scheduler was trained on the user's own reviews.

@MainActor
@Observable
final class StudyStatsModel {
    let library: LibraryBackend
    var days = 30
    var deck = ""
    private(set) var stats = StudyStatsInfo()
    private(set) var decks: [DeckEntry] = []
    private(set) var training: StudyPresetEntry?
    /// Time with the study timer (LRN-09 step 8).
    private(set) var time = TimerStatsInfo()

    init(library: LibraryBackend) {
        self.library = library
    }

    func load() async {
        guard let study = library.study else { return }
        let (days, deck, now) = (days, deck, Date().studyMs)
        let loaded = await Task.detached { () -> (StudyStatsInfo, [DeckEntry], StudyPresetEntry?, TimerStatsInfo) in
            let stats = (try? study.studyStats(deck: deck, days: days, nowMs: now)) ?? StudyStatsInfo()
            let decks = (try? study.studyOverview(nowMs: now))?.decks ?? []
            let trained = (try? study.studyPresets())?.first { $0.errorAfter != nil && $0.trainedAtMs > 0 }
            let time = (try? study.timerStats(days: days, nowMs: now)) ?? TimerStatsInfo()
            return (stats, decks, trained, time)
        }.value
        stats = loaded.0
        decks = loaded.1
        training = loaded.2
        time = loaded.3
    }
}

struct StudyStatsView: View {
    let library: LibraryBackend
    @Environment(\.inkColors) private var colors
    @Environment(LibraryStore.self) private var store
    @State private var model: StudyStatsModel?

    var body: some View {
        Group {
            if let model {
                content(model)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task {
            if model == nil { model = StudyStatsModel(library: library) }
            await model?.load()
        }
        .onChange(of: store.studyRevision) { _, _ in Task { await model?.load() } }
    }

    private func content(_ model: StudyStatsModel) -> some View {
        let s = model.stats
        return ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                HStack {
                    Picker(selection: Binding(get: { model.days }, set: { model.days = $0; Task { await model.load() } })) {
                        Text(s: "7 days").tag(7)
                        Text(s: "30 days").tag(30)
                        Text(s: "Year").tag(365)
                    } label: { EmptyView() }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 280)
                    Spacer()
                    Menu {
                        Button { model.deck = ""; Task { await model.load() } } label: { Text(s: "All decks") }
                        ForEach(model.decks) { deck in
                            Button(deck.deck.replacingOccurrences(of: "/", with: " / ")) {
                                model.deck = deck.deck
                                Task { await model.load() }
                            }
                        }
                    } label: {
                        Label(model.deck.isEmpty ? SL.tr("All decks") : model.deck, systemImage: "line.3.horizontal.decrease")
                    }
                    .buttonStyle(.bordered)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: Tokens.Spacing.s4)], spacing: Tokens.Spacing.s4) {
                    tile(SL.tr("Streak"), SL.tr("\(s.streak) days"), SL.tr("Best \(s.bestStreak) days"))
                    tile(SL.tr("Reviews"), s.ratingsPeriod.formatted(), SL.tr("\(Self.amount(s.ratingsPerDay)) a day on average"))
                    tile(
                        SL.tr("Retention"), s.retentionPeriod.map { "\(Int($0.rounded())) %" } ?? "–",
                        SL.tr("Target \(Int(s.targetRetention.rounded())) %")
                    )
                    tile(
                        SL.tr("Time a day"), SL.tr("\(Self.amount(s.minutesPerDay)) min"),
                        SL.tr("\(String(format: "%.1f", Double(s.msPerCard) / 1000)) s per card")
                    )
                }
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                    HStack {
                        Text(s: "Study days").font(.headline)
                        Spacer()
                        HeatLegend()
                    }
                    Heatmap(counts: s.heatmap, rows: 7)
                        .frame(height: 7 * 15)
                }
                .studyCard()
                HStack(alignment: .top, spacing: Tokens.Spacing.s4) {
                    reviewsChart(s)
                    forecastChart(s)
                }
                if model.time.minutes > 0 {
                    studyTime(model.time)
                }
                if let trained = model.training, let before = trained.errorBefore, let after = trained.errorAfter, after < before {
                    Label {
                        Text(SL.tr("Inkstead trained the scheduler on your reviews. Prediction error went from \(String(format: "%.1f", before)) % to \(String(format: "%.1f", after)) %."))
                    } icon: {
                        Image(systemName: "wand.and.stars")
                    }
                    .font(.subheadline)
                    .padding(Tokens.Spacing.s4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(colors.accentContainer, in: RoundedRectangle(cornerRadius: Tokens.Radius.l))
                }
            }
            .padding(Tokens.Spacing.s6)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
    }

    /// Whole numbers, with one decimal under 10 ("0.4", "3.5", "12").
    static func amount(_ v: Float) -> String {
        if v > 0 && v < 0.1 { return SL.tr("< 1") }
        return v >= 10 || v == 0 ? "\(Int(v.rounded()))" : String(format: "%.1f", v)
    }

    private func studyTime(_ t: TimerStatsInfo) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                Text(s: "Study time").font(.headline)
                Spacer()
                Text(SL.tr("\(t.minutes) min in \(t.blocks) blocks")).font(.caption).foregroundStyle(colors.onSurfaceMuted)
            }
            Chart(Array(t.minutesPerDay.enumerated()), id: \.offset) { item in
                BarMark(x: .value("Day", item.offset), y: .value("Minutes", item.element))
                    .foregroundStyle(colors.accent.opacity(0.7))
            }
            .chartXAxis(.hidden)
            .frame(height: 100)
            ForEach(Array(t.subjects.prefix(5).enumerated()), id: \.offset) { _, subject in
                HStack {
                    Text(subject.0.isEmpty ? SL.tr("No subject") : StudyTimer.subjectName(subject.0))
                    Spacer()
                    Text(SL.tr("\(subject.1) min")).monospacedDigit().foregroundStyle(colors.onSurfaceMuted)
                }
                .font(.subheadline)
            }
        }
        .studyCard()
    }

    private func tile(_ title: String, _ value: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(colors.onSurface)
            Text(value).font(.title.bold()).foregroundStyle(colors.onSurface)
            Text(note).font(.caption).foregroundStyle(colors.onSurfaceMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .studyCard()
    }

    private struct DayValue: Identifiable {
        let day: Int
        let value: Int
        let kind: String
        var id: String { "\(day)-\(kind)" }
    }

    private func reviewsChart(_ s: StudyStatsInfo) -> some View {
        let n = s.rightPerDay.count
        var values: [DayValue] = []
        for i in 0..<n {
            values.append(DayValue(day: i - n + 1, value: s.rightPerDay[i], kind: SL.tr("Right")))
            values.append(DayValue(day: i - n + 1, value: i < s.againPerDay.count ? s.againPerDay[i] : 0, kind: SL.tr("Again")))
        }
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(s: "Reviews a day").font(.headline)
            Chart(values) { v in
                BarMark(x: .value("Day", v.day), y: .value("Reviews", v.value))
                    .foregroundStyle(by: .value("Kind", v.kind))
            }
            .chartForegroundStyleScale([SL.tr("Right"): colors.accent, SL.tr("Again"): colors.accent.opacity(0.35)])
            .chartXAxis {
                AxisMarks(values: [-(n - 1), -(n / 2), 0]) { value in
                    AxisValueLabel {
                        if let d = value.as(Int.self) { Text(dayLabel(d)) }
                    }
                }
            }
            .frame(height: 180)
        }
        .studyCard()
    }

    private func forecastChart(_ s: StudyStatsInfo) -> some View {
        let values = s.forecast.enumerated().map { DayValue(day: $0.offset, value: $0.element, kind: "due") }
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                Text(s: "Next 30 days").font(.headline)
                Spacer()
                Text(s: "Cards due").font(.caption).foregroundStyle(colors.onSurfaceMuted)
            }
            Chart(values) { v in
                BarMark(x: .value("Day", v.day), y: .value("Cards", v.value))
                    .foregroundStyle(v.day == 0 ? Color(hex: 0xF2D46B) : colors.accent.opacity(0.45))
            }
            .chartXAxis {
                AxisMarks(values: [0, 14, 29]) { value in
                    AxisValueLabel {
                        if let d = value.as(Int.self) { Text(dayLabel(d)) }
                    }
                }
            }
            .frame(height: 180)
        }
        .studyCard()
    }

    private func dayLabel(_ offset: Int) -> String {
        if offset == 0 { return SL.tr("Today") }
        let date = Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date()
        return date.formatted(Date.FormatStyle().month(.abbreviated).day().locale(AppSettings.shared.locale))
    }
}
