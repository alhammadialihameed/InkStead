// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct LumenAIHome<Settings: View>: View {
    let actions: [AIHomeAction]
    let engine: AIEngineConfig
    let loading: Bool
    let enabled: Bool
    let needsModel: Bool
    let configure: () -> Void
    let open: (AIHomeAction) -> Void
    @ViewBuilder let settings: () -> Settings
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.inkColors) private var colors
    private let tr = LumenAIStrings.tr
    private var wide: Bool { sizeClass == .regular }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                hero
                if !actions.isEmpty {
                    let columns = typeSize.isAccessibilitySize ? 1 : (wide ? 3 : 2)
                    Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                        ForEach(Array(stride(from: 0, to: actions.count, by: columns)), id: \.self) { start in
                            GridRow {
                                ForEach(0..<columns, id: \.self) { offset in
                                    if start + offset < actions.count {
                                        tile(actions[start + offset])
                                    } else {
                                        Color.clear.gridCellUnsizedAxes(.vertical).accessibilityHidden(true)
                                    }
                                }
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 7) {
                    LumenAISectionTitle(text: Text(verbatim: tr("Privacy"))).padding(.leading, 14)
                    settings().lumenCard(radius: 22, padding: 0)
                    Text(verbatim: tr("AI answers can be wrong. Each answer shows the notes it used, so you can check."))
                        .font(.footnote).foregroundStyle(colors.onSurfaceMuted).padding(.horizontal, 18)
                }
                .padding(.top, 10)
            }
            .padding(.horizontal, wide ? 24 : 16)
            .padding(.bottom, 28)
        }
        .background(colors.surfaceGrouped)
    }

    private var hero: some View {
        let ask = actions.contains(.ask)
        let summary = actions.contains(.summary)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(verbatim: tr("AI in Inkstead")).font(.caption.weight(.semibold)).textCase(.uppercase)
                    .foregroundStyle(colors.onSurfaceMuted)
                LumenAIMark()
            }
            Text(verbatim: summary && !ask ? tr("Summarize a note") : enabled ? tr("Ask about your notes") : tr("AI in Inkstead"))
                .font(wide ? .title2.bold() : .title3.bold()).accessibilityAddTraits(.isHeader)
            if loading {
                ProgressView()
            } else if ask || summary {
                AIEngineBadge(engine: nil, config: engine)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { shortcuts }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 8) { shortcuts }
                }
                .padding(.top, 6)
            } else if needsModel {
                Text(verbatim: tr("Choose a model to ask questions or summarize notes."))
                    .font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
                InkButton(tr("Choose a model"), action: configure)
                    .accessibilityIdentifier("ai.home.configure")
            } else {
                Text(verbatim: enabled ? tr("No notes are available for this action.")
                     : tr("Ask and Summarize are off. You can change this in AI settings."))
                    .font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .padding(.horizontal, wide ? 24 : 18).padding(.vertical, wide ? 20 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { LumenAIAurora() }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .lumenCard(radius: 24, padding: 0)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ai.home.hero")
    }

    @ViewBuilder private var shortcuts: some View {
        if actions.contains(.ask) {
            InkButton(variant: .primary) { open(.ask) } label: { Label(tr("Ask"), systemImage: "sparkles") }
                .accessibilityIdentifier("ai.home.quickAsk")
        }
        if actions.contains(.summary) {
            InkButton(variant: actions.contains(.ask) ? .secondary : .primary) { open(.summary) } label: {
                Label(tr("Summarize a note"), systemImage: "text.alignleft")
            }
            .accessibilityIdentifier("ai.home.quickSummary")
        }
    }

    private func tile(_ action: AIHomeAction) -> some View {
        InkTapArea { open(action) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: action.symbol)
                    .font(.body.weight(.medium)).foregroundStyle(colors.ai)
                    .frame(width: 40, height: 40).background(colors.aiContainer, in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityHidden(true)
                Text(verbatim: action == .ask ? tr("Ask about your notes") : action.title)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(colors.onSurface)
                Text(verbatim: action.detail).font(.caption).foregroundStyle(colors.onSurfaceMuted)
            }
            .multilineTextAlignment(.leading)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: wide ? 128 : 120, maxHeight: .infinity, alignment: .topLeading)
            .lumenCard(radius: 22, padding: 0)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("ai.home.\(action.id)")
    }
}

private extension AIHomeAction {
    var detail: String {
        switch self {
        case .ask: LumenAIStrings.tr("Answers from your notes, with sources")
        case .summary: LumenAIStrings.tr("Key points from a note")
        case .views: LumenAIStrings.tr("See a note in different ways")
        case .cards: LumenAIStrings.tr("Questions for Study from a note")
        case .listen: LumenAIStrings.tr("Hear a note read aloud")
        case .recording: LumenAIStrings.tr("Ask about the current recording")
        }
    }
}

private struct LumenAIAurora: View {
    @Environment(\.inkColors) private var colors
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @Environment(\.inkEInk) private var eink

    var body: some View {
        if !reduce && LumenGlow.isShown(increasedContrast: contrast == .increased, differentiateWithoutColor: differentiate, eink: eink) {
            GeometryReader { proxy in
                let w = proxy.size.width, h = proxy.size.height
                let dark = scheme == .dark
                light(colors.tint, strength: dark ? 0.50 : 0.34)
                    .frame(width: w * 0.72, height: h * 2.4).position(x: w * 0.22, y: h * 0.3)
                light(colors.ai, strength: dark ? 0.46 : 0.30)
                    .frame(width: w * 0.62, height: h * 2.1).position(x: w * 0.85, y: h * 0.45)
                LinearGradient(colors: [.clear, colors.tint, colors.ai, .clear], startPoint: .leading, endPoint: .trailing)
                    .opacity(dark ? 0.24 : 0.16).blur(radius: 15)
                    .frame(width: w, height: h * 0.46).position(x: w * 0.5, y: h * 0.61)
                Image(systemName: "sparkle").font(.body).foregroundStyle(colors.ai)
                    .position(x: w * 0.93, y: h * 0.52)
                Image(systemName: "sparkle").font(.caption2).foregroundStyle(colors.tint)
                    .position(x: w * 0.86, y: h * 0.16)
            }
            .accessibilityHidden(true).allowsHitTesting(false)
        }
    }

    private func light(_ color: Color, strength: Double) -> some View {
        EllipticalGradient(stops: [.init(color: color.opacity(strength), location: 0),
                                   .init(color: color.opacity(strength * 0.3), location: 0.6),
                                   .init(color: color.opacity(0), location: 1)])
    }
}
