// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Progress and statistics (LRN-05 step 9, flow 6 "Stats" A1): the streak,
// reviews, retention and time a day, study days over the year, reviews a
// day split into right and Again, the next 30 days, and a note when the
// scheduler was trained on the user's own reviews. The range and the deck
// sit in the Study header, beside the tabs, as in the prototype.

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
    private(set) var loaded = false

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
        self.loaded = true
    }

    func set(days: Int) {
        self.days = days
        Task { await load() }
    }

    func set(deck: String) {
        self.deck = deck
        Task { await load() }
    }
}

/// "All decks" and 7 days / 30 days, at the end of the Study header.
struct StudyStatsFilters: View {
    let model: StudyStatsModel
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            InkMenuButton {
                InkMenuItemButton { model.set(deck: "") } label: { Text(s: "All decks") }
                ForEach(model.decks) { deck in
                    InkMenuItemButton(deck.deck.replacingOccurrences(of: "/", with: " / ")) { model.set(deck: deck.deck) }
                }
            } label: {
                Text(model.deck.isEmpty ? SL.tr("All decks") : model.deck.replacingOccurrences(of: "/", with: " / "))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(wrappingAtLargeSizes: 1)
                    .frame(minHeight: 34)
            }
            .accessibilityLabel(Text(SL.tr("Deck: \(model.deck.isEmpty ? SL.tr("All decks") : model.deck)")))
            .accessibilityIdentifier("stats.deck")
            HStack(spacing: 2) {
                ForEach(StudyStatsFigures.ranges, id: \.self) { days in
                    let selected = model.days == days
                    InkTapArea {
                        withInkAnimation(Tokens.Motion.select) { model.set(days: days) }
                    } label: {
                        Text(SL.tr("\(days) days"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selected ? colors.accent : colors.onSurfaceMuted)
                            .padding(.horizontal, Tokens.Spacing.s3)
                            .frame(minHeight: 34)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 9)
                                        .fill(colors.surfaceRaised)
                                        .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                    .accessibilityIdentifier("stats.range.\(days)")
                }
            }
            .padding(3)
            .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .contain)
        }
    }
}

struct StudyStatsView: View {
    let model: StudyStatsModel
    /// Add cards, on a page without reviews.
    var onAddCards: (() -> Void)?
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(LibraryStore.self) private var store

    var body: some View {
        Group {
            if model.loaded {
                content
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task { await model.load() }
        .onChange(of: store.studyRevision) { _, _ in Task { await model.load() } }
    }

    private var content: some View {
        let s = model.stats
        let figures = StudyStatsFigures(stats: s, today: Date(), calendar: .current)
        let empty = Self.hasNoReviews(s)
        return ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                if empty { noReviews }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 320 : 180), spacing: Tokens.Spacing.s4)], spacing: Tokens.Spacing.s4) {
                    // Before the first review every tile shows a dash (`stats-empty`).
                    tile(SL.tr("Streak"), empty ? "–" : SL.tr("\(s.streak) days"), SL.tr("Best \(s.bestStreak) days"))
                    tile(SL.tr("Reviews"), empty ? "–" : s.ratingsPeriod.formatted(.number.locale(AppSettings.shared.locale)), SL.tr("\(Self.amount(s.ratingsPerDay)) a day on average"))
                    tile(
                        SL.tr("Retention"), s.retentionPeriod.map { "\(Int($0.rounded())) %" } ?? "–",
                        SL.tr("Target \(Int(s.targetRetention.rounded())) %")
                    )
                    tile(
                        SL.tr("Time a day"), empty ? "–" : SL.tr("\(Self.amount(s.minutesPerDay)) min"),
                        SL.tr("\(figures.secondsPerCard) s per card")
                    )
                }
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                    HStack {
                        Text(s: "Study days").font(.subheadline.weight(.semibold))
                        Spacer()
                        HeatLegend()
                    }
                    YearHeatmap(figures: figures)
                }
                .studyCard()
                // Drawn empty and faded, so the page shows what will appear (`stats-empty`).
                .opacity(empty ? 0.45 : 1)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: Tokens.Spacing.s4) {
                        reviewsChart(figures).frame(minWidth: 300)
                        forecastChart(figures).frame(minWidth: 300)
                    }
                    VStack(spacing: Tokens.Spacing.s4) {
                        reviewsChart(figures)
                        forecastChart(figures)
                    }
                }
                .opacity(empty ? 0.45 : 1)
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
                if model.time.minutes > 0 {
                    studyTime(model.time)
                }
            }
            .padding(.horizontal, Tokens.Spacing.s6)
            .padding(.vertical, Tokens.Spacing.s4)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
    }

    /// No review ever, in this deck or in all of them: no streak, none in the period, no study day on the map.
    static func hasNoReviews(_ s: StudyStatsInfo) -> Bool {
        s.bestStreak == 0 && s.ratingsPeriod == 0 && !s.heatmap.contains { $0 > 0 }
    }

    /// What the page will show once cards are reviewed, and Add cards (`stats-empty`).
    private var noReviews: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Label {
                Text(statesSS: "No reviews yet")
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
            } icon: {
                Image(systemName: "chart.bar")
                    .foregroundStyle(colors.accent)
            }
            Text(statesSS: "Review a few cards and your progress shows here: the days you study, how much you remember and what comes next.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
            if let onAddCards {
                InkButton(SSS.tr("Add cards"), variant: .secondary, action: onAddCards)
                    .accessibilityIdentifier("stats.addCards")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .studyCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("stats.empty")
    }

    /// Whole numbers, with one decimal under 10 ("0.4", "3.5", "12").
    static func amount(_ v: Float) -> String {
        StudyStatsFigures.amount(v) ?? SL.tr("< 1")
    }

    private func studyTime(_ t: TimerStatsInfo) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                Text(s: "Study time").font(.subheadline.weight(.semibold))
                Spacer()
                Text(SL.tr("\(t.minutes) min in \(t.blocks) blocks")).font(.caption).foregroundStyle(colors.onSurfaceMuted)
            }
            DayBars(values: t.minutesPerDay.map { [$0] }, colors: [StudyStatisticsTokens.card(colors).mix(with: colors.accent, by: 0.7)], highlightLast: false)
                .frame(height: 90)
                .accessibilityHidden(true)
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
        .accessibilityElement(children: .combine)
    }

    private func reviewsChart(_ f: StudyStatsFigures) -> some View {
        let s = f.stats
        let values = s.rightPerDay.indices.map { [s.rightPerDay[$0], s.againPerDay.indices.contains($0) ? s.againPerDay[$0] : 0] }
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                Text(s: "Reviews a day").font(.subheadline.weight(.semibold))
                Spacer()
                legend(colors.accent, "Right")
                legend(StudyStatisticsTokens.again(colors), "Again")
            }
            DayBars(values: values, colors: [StudyStatisticsTokens.right(colors), StudyStatisticsTokens.again(colors)], highlightLast: true)
                .frame(height: 150)
            axis(StudyStatsFigures.axisDays(values.count))
        }
        .studyCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(SL.tr("Reviews a day")))
        .accessibilityValue(Text(SL.tr("\(f.right + f.again) reviews in \(values.count) days: \(f.right) right, \(f.again) Again. Today \(f.reviewsPerDay.last ?? 0).")))
        .accessibilityIdentifier("stats.reviews")
    }

    private func forecastChart(_ f: StudyStatsFigures) -> some View {
        let forecast = f.stats.forecast
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                Text(s: "Next 30 days").font(.subheadline.weight(.semibold))
                Spacer()
                Text(s: "Cards due").font(.caption).foregroundStyle(colors.onSurfaceMuted)
            }
            DayBars(values: forecast.map { [$0] }, colors: [StudyStatisticsTokens.card(colors).mix(with: colors.accent, by: 0.4)], highlightFirst: true)
                .frame(height: 150)
            axis(forecast.count > 1 ? [0, forecast.count / 2, forecast.count - 1] : [0])
        }
        .studyCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(SL.tr("Next 30 days")))
        .accessibilityValue(Text(SL.tr("\(f.dueTotal) cards due, \(f.dueToday) of them today.")))
        .accessibilityIdentifier("stats.forecast")
    }

    private func legend(_ color: Color, _ key: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
            Text(s: key)
        }
        .font(.caption)
        .foregroundStyle(colors.onSurfaceMuted)
    }

    private func axis(_ offsets: [Int]) -> some View {
        HStack {
            ForEach(Array(offsets.enumerated()), id: \.offset) { i, d in
                if i > 0 { Spacer(minLength: 0) }
                Text(dayLabel(d))
            }
        }
        .font(.caption)
        .foregroundStyle(colors.onSurfaceMuted)
        // Days run left to right in every language, like the bars above.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func dayLabel(_ offset: Int) -> String {
        if offset == 0 { return SL.tr("Today") }
        let date = Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date()
        return date.formatted(Date.FormatStyle().month(.abbreviated).day().locale(AppSettings.shared.locale))
    }
}

/// Bars, one a day, each a stack of parts from the bottom; today (the last
/// or the first bar) in the highlighter's yellow, as the prototype marks it.
struct DayBars: View {
    let values: [[Int]]
    let colors: [Color]
    var highlightLast = false
    var highlightFirst = false
    @Environment(\.inkColors) private var ink

    var body: some View {
        GeometryReader { geo in
            let top = max(values.map { $0.reduce(0, +) }.max() ?? 0, 1)
            let n = max(values.count, 1)
            let gap: CGFloat = n > 14 ? 3 : 6
            let width = max(2, (geo.size.width - gap * CGFloat(n - 1)) / CGFloat(n))
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, parts in
                    let today = (highlightLast && i == values.count - 1) || (highlightFirst && i == 0)
                    VStack(spacing: 0) {
                        ForEach(Array(parts.enumerated().reversed()), id: \.offset) { p, v in
                            Rectangle()
                                .fill(today ? (p == 0 ? Tokens.Ink.hlYellow : StudyStatisticsTokens.card(ink).mix(with: Tokens.Ink.hlYellow, by: 0.5)) : colors[min(p, colors.count - 1)])
                                .frame(height: geo.size.height * CGFloat(v) / CGFloat(top))
                        }
                    }
                    .frame(width: width)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2))
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .overlay(alignment: .bottom) {
                        // An empty day still shows where it is.
                        if parts.reduce(0, +) == 0 {
                            Rectangle().fill(ink.surfaceSunken).frame(width: width, height: 2)
                        }
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The year of study days: a square a day in columns of a week, Monday on
/// top, today outlined, every second month named underneath.
struct YearHeatmap: View {
    let figures: StudyStatsFigures
    @Environment(\.inkColors) private var colors

    var body: some View {
        let counts = figures.stats.heatmap
        let columns = max(figures.columns, 1)
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let gap: CGFloat = 3
                let side = min((geo.size.width - gap * CGFloat(columns - 1)) / CGFloat(columns), 14)
                Canvas { ctx, _ in
                    let top = counts.max() ?? 0
                    for (i, n) in counts.enumerated() {
                        let (col, row) = figures.cell(i)
                        let r = CGRect(x: CGFloat(col) * (side + gap), y: CGFloat(row) * (side + gap), width: side, height: side)
                        ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(Heatmap.color(level: StudyStatsFigures.level(n, top: top), colors: colors)))
                        if i == counts.count - 1 {
                            ctx.stroke(Path(roundedRect: r.insetBy(dx: -1.5, dy: -1.5), cornerRadius: 3), with: .color(colors.onSurface), lineWidth: 1.5)
                        }
                    }
                }
                .overlay(alignment: .topLeading) {
                    ForEach(Array(figures.monthLabels().enumerated()), id: \.offset) { _, label in
                        Text(label.month.formatted(Date.FormatStyle().month(.abbreviated).locale(AppSettings.shared.locale)))
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .fixedSize()
                            .offset(x: CGFloat(label.column) * (side + gap), y: 7 * (side + gap) + 4)
                    }
                }
            }
            .frame(height: 7 * 17 + 18)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel(Text(s: "Study days"))
        .accessibilityValue(Text(SL.tr("Studied on \(figures.studiedDays) of \(counts.count) days")))
        .accessibilityIdentifier("stats.heatmap")
    }
}
