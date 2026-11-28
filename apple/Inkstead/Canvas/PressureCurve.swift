// SPDX-License-Identifier: GPL-3.0-or-later

// The pressure curve (PEN-03): Settings › Pen and handwriting › Pressure.
// A setting of this device, because every pen feels different. The core
// owns the curve (`ink::pressure`); the canvas maps each pencil sample
// through it before the core stores the stroke, so the curve changes new
// strokes only and every device sees the same line.

import Foundation
import SwiftUI
#if canImport(InksteadCore)
import InksteadCore
#endif

/// The three choices of the settings screen, as the core stores them.
enum PressureCurveChoice: String, CaseIterable, Identifiable {
    case light
    case standard = "default"
    case firm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: L10n.tr("pressure.light")
        case .standard: L10n.tr("pressure.default")
        case .firm: L10n.tr("pressure.firm")
        }
    }

    /// What it does, for VoiceOver and the row's detail.
    var detail: String {
        switch self {
        case .light: L10n.tr("A light touch already gives a full line")
        case .standard: L10n.tr("The line follows the pen as it measures")
        case .firm: L10n.tr("Press harder for a thick line")
        }
    }
}

enum PenPressure {
    static let key = "pen.pressureCurve"

    /// Points of the lookup table, from 0 to 1.
    private static let steps = 128
    private static var table: [Float] = makeTable(storedCurve)

    /// The stored curve: `light`, `default`, `firm` or `custom:x1,y1,x2,y2`.
    static var storedCurve: String {
        UserDefaults.standard.string(forKey: key) ?? "default"
    }

    /// The card that shows as chosen; a custom curve shows none.
    static var choice: PressureCurveChoice? {
        PressureCurveChoice(rawValue: name(storedCurve))
    }

    /// Stores a choice and uses it for the next sample.
    static func set(_ choice: PressureCurveChoice) {
        if choice == .standard {
            UserDefaults.standard.removeObject(forKey: key)
        } else {
            UserDefaults.standard.set(choice.rawValue, forKey: key)
        }
        table = makeTable(choice.rawValue)
    }

    /// The pressure of an Apple Pencil sample, 0 to 1: a gentle base curve
    /// (light writing still gives a visible line), then this device's
    /// pressure curve.
    static func pencil(force: CGFloat, maximum: CGFloat) -> Float {
        guard maximum > 0 else { return -1 }
        let base = Float(min(1, pow(max(0, force) / maximum, 0.7)))
        return map(base)
    }

    /// `p` (0 to 1) through the current curve.
    static func map(_ p: Float) -> Float {
        guard p.isFinite, p >= 0 else { return p }
        return interpolate(table, min(p, 1))
    }

    static func interpolate(_ table: [Float], _ p: Float) -> Float {
        let x = p * Float(table.count - 1)
        let i = min(Int(x), table.count - 2)
        let f = x - Float(i)
        return table[i] + (table[i + 1] - table[i]) * f
    }

    /// The curve's values at `steps + 1` points from 0 to 1, from the core.
    static func makeTable(_ curve: String) -> [Float] {
        #if canImport(InksteadCore)
        let xy = pressureCurveSamples(curve: curve, n: UInt32(steps + 1))
        if xy.count == 2 * (steps + 1) {
            return stride(from: 1, to: xy.count, by: 2).map { xy[$0] }
        }
        #endif
        return (0...steps).map { apply(name(curve), Float($0) / Float(steps)) }
    }

    /// The card a stored value belongs to (the core's rule: unknown is
    /// `default`, the older `soft` and `normal` are light and default).
    static func name(_ curve: String) -> String {
        #if canImport(InksteadCore)
        return pressureCurveName(curve: curve)
        #else
        switch curve.trimmingCharacters(in: .whitespaces).lowercased() {
        case "light", "soft": return "light"
        case "firm": return "firm"
        case let c where c.hasPrefix("custom:"): return "custom"
        default: return "default"
        }
        #endif
    }

    /// The stand-in for the presets when the core is not linked.
    private static func apply(_ name: String, _ p: Float) -> Float {
        switch name {
        case "light": p.squareRoot()
        case "firm": p * p
        default: p
        }
    }
}

/// Settings › Pen and handwriting › Pressure: three cards with the curve
/// drawn on each (flow 8, as in the prototype).
struct PressureCurveCards: View {
    @State private var chosen = PenPressure.choice
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Tokens.Spacing.s2)) : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s2))
        layout {
            ForEach(PressureCurveChoice.allCases) { card($0) }
        }
        // The graph reads left to right in every language.
        .environment(\.layoutDirection, .leftToRight)
        .padding(.vertical, Tokens.Spacing.s1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: L10n.tr("Pressure")))
    }

    private func card(_ c: PressureCurveChoice) -> some View {
        let selected = chosen == c
        return InkTapArea {
            PenPressure.set(c)
            chosen = c
        } label: {
            VStack(spacing: Tokens.Spacing.s2) {
                PressureCurveGraph(table: PenPressure.makeTable(c.rawValue),
                                   line: selected ? colors.accent : colors.onSurfaceMuted,
                                   axis: colors.outline) // outline-ok: the graph's axis, decoration
                    .frame(width: 64, height: 60)
                    .accessibilityHidden(true)
                Text(verbatim: c.title)
                    .font(.subheadline.weight(selected ? .semibold : .medium))
                    .foregroundStyle(selected ? colors.accent : colors.onSurface)
            }
            .padding(Tokens.Spacing.s3)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .fill(selected ? colors.accentContainer : colors.surface))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .strokeBorder(selected ? colors.accent : colors.outlineStrong, lineWidth: selected ? 2 : 1)) // DS-3: a card's edge
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(verbatim: c.detail))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("settings.pressure.\(c.rawValue)")
    }
}

/// The curve from (0, 0) at the bottom left to (1, 1) at the top right,
/// with the two axes.
struct PressureCurveGraph: View {
    let table: [Float]
    let line: Color
    let axis: Color

    var body: some View {
        Canvas { ctx, size in
            let inset: CGFloat = 6
            let w = size.width - 2 * inset, h = size.height - 2 * inset
            var axes = Path()
            axes.move(to: CGPoint(x: inset, y: inset))
            axes.addLine(to: CGPoint(x: inset, y: inset + h))
            axes.addLine(to: CGPoint(x: inset + w, y: inset + h))
            ctx.stroke(axes, with: .color(axis), lineWidth: 1.2)
            var curve = Path()
            for (i, v) in table.enumerated() {
                let p = CGPoint(x: inset + w * CGFloat(i) / CGFloat(max(1, table.count - 1)),
                                y: inset + h * (1 - CGFloat(v)))
                if i == 0 { curve.move(to: p) } else { curve.addLine(to: p) }
            }
            ctx.stroke(curve, with: .color(line), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
        }
    }
}
