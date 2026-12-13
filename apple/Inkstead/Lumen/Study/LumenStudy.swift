// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Study place in the Lumen design (board places/study, boards/apple/iPad-Study and iPhone-Study), behind its
// Lumen flag, off by default. Presentation only: the decks, the queue, the schedule (FSRS) and every rating are the
// StudyModel's and the core's, unchanged. These views draw the overview's numbers and call the screen's own actions.

/// The Lumen Study place's own words (table "LumenStudy").
enum LumenStudyStrings {
    static let table = "LumenStudy"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

/// Today's card (board `hero`): what waits and how long it takes, Start studying and Practice, and
/// beside it the daily goal's ring and the streak. A card of content, so solid, never glass.
struct LumenStudyHero<Actions: View>: View {
    let wide: Bool
    let deck: String?
    let waiting: Int
    let minutes: Int
    let new: Int
    let learning: Int
    let due: Int
    let nextLine: String?
    let goalDone: Int
    let goal: Int
    let streak: Int
    let bestStreak: Int
    let showsStreak: Bool
    @ViewBuilder let actions: Actions

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 24) {
                workload
                if wide {
                    if goal > 0 { LumenGoalRing(done: goalDone, goal: goal) }
                    if showsStreak { streakFacts }
                }
            }
            .padding(.horizontal, wide ? 26 : 20)
            .padding(.vertical, wide ? 22 : 20)
            .background { LumenGlow() }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .lumenCard(radius: 28, padding: 0)
            if !wide && (goal > 0 || showsStreak) {
                let facts = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                    : AnyLayout(HStackLayout(spacing: 12))
                facts {
                    if showsStreak { streakFacts.frame(maxWidth: .infinity, alignment: .leading).lumenCard() }
                    if goal > 0 { LumenGoalRing(done: goalDone, goal: goal).frame(maxWidth: .infinity, alignment: .leading).lumenCard() }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.hero")
    }

    private var workload: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: [KL.tr("Today"), deck].compactMap { $0 }.joined(separator: " · "))
                .textCase(.uppercase).tracking(0.6).font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
            Group {
                if waiting > 0 {
                    Text(SL.tr("\(waiting) cards are waiting, about \(minutes) minutes."))
                } else {
                    Text(s: "All done for today.")
                }
            }
            .font(wide ? .title.bold() : .title2.bold())
            .foregroundStyle(colors.onSurface)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            Text(verbatim: waiting > 0
                 ? LumenStudyStrings.tr("\(new) new · \(learning) learning · \(due) to review")
                 : (nextLine ?? ""))
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s3) { actions }
                HStack(spacing: Tokens.Spacing.s2) { actions }.labelStyle(.titleOnly)
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) { actions }
            }
            .padding(.top, Tokens.Spacing.s2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var streakFacts: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(verbatim: LumenStudyStrings.tr("\(streak) days"))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(colors.onSurface)
            } icon: {
                Image(systemName: "flame").foregroundStyle(colors.warning)
            }
            Text(verbatim: LumenStudyStrings.tr("Streak · best \(bestStreak)"))
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The daily goal as a ring with the count inside (board `goalRing`); the ring fills in the success color.
struct LumenGoalRing: View {
    let done: Int
    let goal: Int

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .title3) private var side: CGFloat = 56

    var body: some View {
        let share = goal > 0 ? min(1, Double(done) / Double(goal)) : 0
        HStack(spacing: Tokens.Spacing.s3) {
            ZStack {
                Circle().stroke(colors.surfaceSunken, lineWidth: 8)
                Circle().trim(from: 0, to: share)
                    .stroke(colors.success, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text(done, format: .number.locale(AppSettings.shared.locale))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(colors.onSurface)
                    Text(verbatim: LumenStudyStrings.tr("of \(goal)"))
                        .font(.caption2)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .frame(width: side, height: side)
            VStack(alignment: .leading, spacing: 2) {
                Text(s: "Daily goal").font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                Text(SL.tr("\(done) of \(goal) cards done")).font(.footnote.weight(.semibold)).foregroundStyle(colors.onSurface)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(s: "Daily goal"))
        .accessibilityValue(Text(SL.tr("\(done) of \(goal) cards done")))
        .accessibilityIdentifier("study.goal")
    }
}

/// One of the ways to make cards or study (board `tools`): a hue tile, the name and what it does. A tap runs the
/// screen's own action.
struct LumenStudyTool: View {
    let systemImage: String
    let hue: LumenTileHue
    let title: Text
    let detail: Text
    let id: String
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                LumenSettingsTile(systemImage, hue: hue)
                title
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                detail
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(12)
            .lumenCard(radius: 22, padding: 0)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(id)
    }
}

/// The next 7 days (board `forecast`): the cards due each day as bars, today in the accent, the count over each bar.
struct LumenStudyForecast: View {
    /// Cards due on each day from today.
    let counts: [Int]

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .caption) private var barHeight: CGFloat = 64

    private var days: [Int] { Array(counts.prefix(7)) }

    var body: some View {
        let top = max(days.max() ?? 0, 1)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(verbatim: LumenStudyStrings.tr("Next 7 days"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .bottom, spacing: Tokens.Spacing.s2) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, count in
                    VStack(spacing: 4) {
                        Text(count, format: .number.locale(AppSettings.shared.locale))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(colors.onSurfaceMuted)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(index == 0 ? colors.accent : colors.surfaceSunken)
                            .frame(height: max(6, barHeight * CGFloat(count) / CGFloat(top)))
                        Text(verbatim: Self.weekday(index))
                            .font(.caption2)
                            .foregroundStyle(index == 0 ? colors.onSurface : colors.onSurfaceMuted)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: Self.weekday(index)))
                    .accessibilityValue(Text(verbatim: LumenStudyStrings.tr("\(count) cards")))
                }
            }
            .frame(height: barHeight + 40, alignment: .bottom)
        }
        .padding(Tokens.Spacing.s4)
        .lumenCard(radius: 22, padding: 0)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.forecast")
    }

    /// The short weekday of today plus `offset`, in the app's language.
    static func weekday(_ offset: Int) -> String {
        let date = Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date()
        return date.formatted(Date.FormatStyle().weekday(.abbreviated).locale(AppSettings.shared.locale))
    }
}

/// A deck in the Lumen list (board `deckRow`): its tile, the name, what waits and how many cards, and a chevron. A tap
/// studies it, as the tile on the shelf does.
struct LumenDeckRow: View {
    let deck: DeckEntry
    let index: Int

    @Environment(\.inkColors) private var colors

    private static let hues: [LumenTileHue] = [.orange, .blue, .green, .purple, .teal, .pink, .cobalt, .brown]

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            LumenSettingsTile("rectangle.on.rectangle", hue: Self.hues[index % Self.hues.count])
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: deck.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)
                if deck.waiting == 0 {
                    HStack(spacing: Tokens.Spacing.s2) {
                        DeckCounts(deck: deck)
                        Text(verbatim: "· " + LumenStudyStrings.tr("\(deck.total) cards"))
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .lineLimit(1)
                    }
                } else {
                    Text(verbatim: Self.counts(deck))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                LumenDeckRetention(deck: deck.deck)
            }
            Spacer(minLength: Tokens.Spacing.s2)
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
        }
        .padding(.vertical, Tokens.Spacing.s2)
        .frame(minHeight: Tokens.Size.hitTarget + 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// What waits in words, the zeros left out, then the deck's size: "4 new · 5 cards" (review 3: the bare digits
    /// and dashes did not say what they counted).
    static func counts(_ deck: DeckEntry) -> String {
        var parts: [String] = []
        if deck.new > 0 { parts.append(LumenStudyStrings.tr("\(deck.new) new")) }
        if deck.learning > 0 { parts.append(LumenStudyStrings.tr("\(deck.learning) learning")) }
        if deck.due > 0 { parts.append(LumenStudyStrings.tr("\(deck.due) to review")) }
        parts.append(LumenStudyStrings.tr("\(deck.total) cards"))
        return parts.joined(separator: " · ")
    }
}
