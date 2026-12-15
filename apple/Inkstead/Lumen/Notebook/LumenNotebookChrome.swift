// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct LumenNotebookTitle: View {
    let model: NotebookEditorModel
    let compact: Bool
    var pagePillVisible = false
    @Environment(\.inkColors) private var colors
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let index = (model.visiblePageIndex ?? model.currentIndex) + 1
        let page = LumenNotebookStrings.tr("Page \(index) of \(model.pages.count)")
        let parent = LibraryPath.parent(model.notebookPath)
        let subtitle = pagePillVisible ? (parent.isEmpty ? "" : LibraryPath.lastComponent(parent)) :
            (compact && model.strokeReplay == nil ? page : model.contextLine)
        // A phone's title sits on the page, and every notebook page is light paper in either theme
        // (NotebookPageLook): the paper's text there, or the dark theme's light grey stood on white. Wider, the title
        // is inside the bar's glass group and keeps the theme's text.
        let paper = compact ? NotebookPageLook.text(contrast: contrast, eink: eink) : colors
        VStack(alignment: compact ? .center : .leading, spacing: 1) {
            Text(model.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(paper.onSurface)
                .accessibilityIdentifier("editor.title")
            if !subtitle.isEmpty {
                Text(verbatim: subtitle)
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(paper.onSurfaceMuted)
                    .accessibilityIdentifier(pagePillVisible ? "editor.folder" : "editor.pageNumber")
            }
        }
        .lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityShowsLargeContentViewer { Text(verbatim: "\(model.title)\n\(model.contextLine)") }
    }
}

struct LumenWritingHint: View {
    let model: NotebookEditorModel
    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "pencil").accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: model.fingerDraws ? LumenNotebookStrings.tr("One finger draws, two scroll") :
                            LumenNotebookStrings.tr("Pen draws, finger scrolls"))
                        .font(.subheadline.weight(.semibold))
                    if AppSettings.shared.twoFingerTap && AppSettings.shared.threeFingerTap {
                        Text(verbatim: LumenNotebookStrings.tr("Two fingers tap to undo, three to redo."))
                    }
                    Text(verbatim: LumenNotebookStrings.tr("Tap the active pen again for its settings."))
                }
                .font(.footnote.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { controls }
                VStack(alignment: .leading) { controls }
            }
        }
        .foregroundStyle(colors.surface)
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .frame(maxWidth: 320)
        .background(colors.onSurface, in: RoundedRectangle(cornerRadius: 22))
        .overlay(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 2).fill(colors.onSurface).frame(width: 14, height: 14)
                .rotationEffect(.degrees(45)).offset(y: 6).allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(eink ? 0 : 0.16), radius: 12, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tip.pen")
    }

    @ViewBuilder private var controls: some View {
        InkToggle(isOn: Binding(get: { model.fingerDraws }, set: { value in
            if value != model.fingerDraws { model.toggleFingerDrawing() }
            Tips.shared.dismiss(.penSettings)
        })) { Text(canvas: "Draw with finger").font(.footnote) }
        .accessibilityIdentifier("editor.fingerDrawing")
        InkTapArea { Tips.shared.dismiss(.penSettings) } label: {
            Text("Got it").font(.footnote.weight(.semibold))
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityIdentifier("tip.dismiss")
    }
}

struct LumenPageNavigation: View {
    let model: NotebookEditorModel
    let onTap: () -> Void
    @Environment(\.inkColors) private var colors

    var body: some View {
        let index = model.visiblePageIndex ?? model.currentIndex
        let count = max(1, model.pages.count)
        HStack(spacing: 0) {
            step(index - 1, symbol: "chevron.up", label: Text("Previous page"))
                .disabled(index == 0)
            InkTapArea(action: onTap) {
                Text(verbatim: "\(index + 1) / \(count)")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .frame(minWidth: 60, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(LumenNotebookStrings.tr("Page \(index + 1) of \(count)"))
            .accessibilityIdentifier("editor.pagePill")
            step(index + 1, symbol: "chevron.down", label: Text("Next page"))
                .disabled(index + 1 >= count)
        }
        .foregroundStyle(colors.onSurface)
        .padding(4)
        .modifier(LumenWritingSurface(shape: Capsule()))
    }

    private func step(_ index: Int, symbol: String, label: Text) -> some View {
        InkTapArea { model.go(to: index) } label: {
            Image(systemName: symbol).font(.caption.bold()).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}
