// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

enum LumenPDFWell {
    static func color(_ colors: Tokens.Color) -> Color {
        colors.surfaceGrouped.mix(with: Tokens.Ink.inkBlack, by: 0.08)
    }
}

/// Ticks preview a jump. Commit once on release so scrubbing does not
/// fill the reader's back history with intermediate pages.
struct LumenPDFPager<Previous: View, Next: View>: View {
    let model: PDFReaderModel
    let goToPage: () -> Void
    @ViewBuilder let previous: () -> Previous
    @ViewBuilder let next: () -> Next
    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var direction
    @GestureState private var preview: Int?

    var body: some View {
        let page = preview ?? model.currentPage
        HStack(spacing: 6) {
            previous()
            if model.pageCount > 1 {
                ticks(page)
            }
            InkTapArea(action: goToPage) {
                Text(verbatim: "\u{2066}" + model.pageLabel(page) + " / " + L10n.number(model.pageCount) + "\u{2069}")
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(colors.onSurface)
                    .frame(minWidth: 72, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("Page \(page + 1) of \(model.pageCount)"))
            .accessibilityHint(Text("Go to page"))
            .accessibilityIdentifier("pdf.pagePill")
            next()
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 52)
        .lumenGlass(in: Capsule())
    }

    private func ticks(_ page: Int) -> some View {
        let last = max(1, model.pageCount - 1)
        let active = Int((Double(page) * 18 / Double(last)).rounded())
        return GeometryReader { proxy in
            HStack(spacing: 0) {
                ForEach(0..<19, id: \.self) { index in
                    Capsule()
                        .fill(index == active ? colors.accent : colors.outlineStrong)
                        .frame(width: 4, height: index == active ? 22 : 14)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($preview) { value, state, _ in
                    state = target(value.location.x, width: proxy.size.width, last: last)
                }
                .onEnded { value in
                    let target = target(value.location.x, width: proxy.size.width, last: last)
                    if target != model.currentPage { model.jump(toPage: target) }
                })
        }
        .frame(minWidth: 76, maxWidth: 133, minHeight: 44, maxHeight: 44)
        .accessibilityElement()
        .accessibilityLabel(Text("Page scrubber"))
        .accessibilityValue(Text(verbatim: model.pageLabel(page)))
        .accessibilityAdjustableAction { change in
            switch change {
            case .increment: model.go(toPage: min(page + 1, last))
            case .decrement: model.go(toPage: max(page - 1, 0))
            @unknown default: break
            }
        }
        .accessibilityIdentifier("pdf.scrubber")
    }

    private func target(_ x: CGFloat, width: CGFloat, last: Int) -> Int {
        let fraction = min(1, max(0, x / max(1, width)))
        return Int(((direction == .rightToLeft ? 1 - fraction : fraction) * CGFloat(last)).rounded())
    }
}
