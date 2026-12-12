// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// AI in the Lumen design (boards/apple/iPad-AI and iPhone-AI), behind its Lumen flag, off by default. Presentation
// only: what is asked and how, which engine answers, the user's permission and what leaves the device stay with the
// AI service, unchanged. Everything AI makes keeps its AI mark; with AI off no AI surface shows, as before.

/// The Lumen AI words (table "LumenAI").
enum LumenAIStrings {
    static let table = "LumenAI"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

/// The AI mark (board: the sparkle and "AI" on the AI colour's container), on everything AI makes and on the
/// engine's badge. VoiceOver reads "Made with AI".
struct LumenAIMark: View {
    /// Inside a badge: the smaller type, no container of its own.
    var compact = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "sparkles")
                .font(.caption2.weight(.semibold))
            Text(verbatim: LumenAIStrings.tr("AI"))
                .font((compact ? Font.caption2 : Font.caption).weight(.bold))
        }
        .foregroundStyle(colors.ai)
        .padding(.horizontal, compact ? 0 : Tokens.Spacing.s2)
        .padding(.vertical, compact ? 0 : 2)
        .background {
            if !compact { Capsule().fill(colors.aiContainer) }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: LumenAIStrings.tr("Made with AI")))
        .accessibilityIdentifier("ai.mark")
    }
}
