// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Picks the paper for a new page, changes the paper of a page, or sets the
/// notebook's paper for new pages (PAG-02, PAG-03, PAG-04, PAG-07), laid out
/// as flow 2's Templates A1: the papers in a grid, the options beside them
/// (paper color, size, orientation, where, use for new pages), and the
/// summary with the buttons at the foot.
struct TemplatePickerSheet: View {
    let model: NotebookEditorModel
    let sheet: PaperSheet
    /// Flow 10, Capture A3: scan paper into new pages instead.
    var onScan: (() -> Void)?

    @State private var paper = PagePaperInfo()
    @State private var position: PagePosition = .afterCurrent
    @State private var useForNewPages = false

    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isAdding: Bool { sheet == .add }
    /// Size and orientation are chosen for new pages only; a page keeps its size.
    private var choosesSize: Bool { !isChanging }
    private var isChanging: Bool {
        if case .change = sheet { return true }
        return false
    }

    /// At the accessibility sizes the options go under the papers.
    private var stacked: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(colors.surfaceSunken).frame(height: 1)
            categories
            if stacked {
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                        grid
                        options
                    }
                    .padding(.horizontal, Tokens.Spacing.s6)
                    .padding(.vertical, Tokens.Spacing.s4)
                }
            } else {
                HStack(spacing: 0) {
                    ScrollView {
                        grid
                            .padding(.horizontal, Tokens.Spacing.s6)
                            .padding(.vertical, Tokens.Spacing.s4)
                    }
                    Rectangle().fill(colors.surfaceSunken).frame(width: 1)
                    ScrollView {
                        options
                            .padding(.horizontal, 20)
                            .padding(.vertical, Tokens.Spacing.s4)
                    }
                    .frame(width: 240)
                }
            }
            Rectangle().fill(colors.surfaceSunken).frame(height: 1)
            footer
        }
        .background(colors.surfaceRaised)
        .presentationSizing(.page)
        .onAppear {
            switch sheet {
            case .add:
                // New pages get the notebook's paper, or the page before (PAG-04).
                paper = model.newPagePaper(at: position)
            case .change(let ids):
                paper = model.paper(of: ids.first ?? "")
            case .defaults:
                paper = model.pageDefaults ?? model.newPagePaper(at: .afterCurrent)
            }
        }
    }

    private var title: LocalizedStringKey {
        switch sheet {
        case .add: "Add page"
        case .change: "Change paper"
        case .defaults: "Paper for new pages"
        }
    }

    private var header: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.surface))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("template.close")
            Text(title)
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            if isAdding, let onScan {
                Button(action: onScan) {
                    Label { Text(scan: "Scan") } icon: { Image(systemName: "doc.viewfinder") }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, 12)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.surface))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text(scan: "Scan paper into new pages after this one"))
                .accessibilityIdentifier("template.scan")
            } else {
                Color.clear.frame(width: Tokens.Size.hitTarget, height: 1)
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .frame(minHeight: 64)
    }

    /// The template categories (flow 2, Templates A1). Only Paper has
    /// templates in the core today, so it is the one chip.
    private var categories: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Text("Paper")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.surface)
                .padding(.horizontal, 14)
                .frame(minHeight: 32)
                .background(Capsule().fill(colors.onSurface))
                .accessibilityAddTraits([.isHeader, .isSelected])
                .accessibilityIdentifier("template.category.paper")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.top, Tokens.Spacing.s3)
    }

    /// The core's papers in the prototype's order: Blank, Lined, Grid, Dotted.
    private var papers: [String] {
        let order = ["blank", "lined", "grid", "dotted"]
        return model.templates.sorted { (order.firstIndex(of: $0) ?? order.count) < (order.firstIndex(of: $1) ?? order.count) }
    }

    /// "Lined, cream, A4 portrait": the paper the page will have.
    private var summary: String {
        guard case .change(let ids) = sheet else { return paper.summary }
        let current = model.paper(of: ids.first ?? "")
        var shown = paper
        shown.size = current.size
        shown.orientation = current.orientation
        return shown.summary
    }

    /// The preview's proportions: the chosen size (A4 for endless pages).
    private var previewSize: CGSize {
        let size = paper.pointSize
        return CGSize(width: 104, height: 104 * size.height / max(size.width, 1))
    }

    private var grid: some View {
        // Five papers to a row as in the prototype; at the accessibility sizes as many as fit.
        LazyVGrid(columns: stacked
                  ? [GridItem(.adaptive(minimum: 110), spacing: Tokens.Spacing.s3)]
                  : [GridItem(.adaptive(minimum: 110, maximum: 150), spacing: Tokens.Spacing.s3)],
                  spacing: 20) {
            ForEach(papers, id: \.self) { name in
                let selected = paper.template == name
                Button {
                    paper.template = name
                } label: {
                    VStack(spacing: Tokens.Spacing.s2) {
                        TemplatePreview(name: name, pageSize: paper.pointSize, paperColor: paper.color)
                            .frame(width: 104, height: min(138, previewSize.height))
                            .frame(height: 138)
                            .padding(3)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(selected ? colors.accent : Color.clear, lineWidth: 3)
                            )
                        Text(PaperTemplate.title(name))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(selected ? colors.accent : colors.onSurface)
                            .multilineTextAlignment(.center)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PaperTemplate.title(name))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("template.\(name)")
            }
        }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            group("Paper color") {
                HStack(spacing: 10) {
                    ForEach(PaperColors.presets, id: \.name) { preset in
                        swatch(preset.name, hex: preset.hex)
                    }
                }
            }
            if choosesSize {
                group("Size") {
                    FlowChips(items: PagePaperInfo.sizes, selected: paper.size, title: PaperOptionsL10n.sizeTitle, id: { "template.size.\($0)" }) {
                        paper.size = $0
                        if paper.isEndless { paper.orientation = "portrait" }
                    }
                }
                if !paper.isEndless {
                    group("Orientation") {
                        FlowChips(items: ["portrait", "landscape"], selected: paper.orientation,
                                  title: { $0 == "landscape" ? L10n.tr("Landscape") : L10n.tr("Portrait") },
                                  id: { "template.orientation.\($0)" }) { paper.orientation = $0 }
                    }
                }
            }
            if isAdding {
                group("Where") {
                    ForEach(PagePosition.allCases) { place in
                        radio(place)
                    }
                }
                Toggle(isOn: $useForNewPages) {
                    Text("Use for new pages")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurface)
                }
                .tint(colors.accent)
                .accessibilityIdentifier("template.useForNew")
            }
            Text(note)
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var note: LocalizedStringKey {
        if sheet == .defaults { return "New pages start with this paper. You can still pick another one for each page." }
        if paper.isEndless && choosesSize { return "An endless page grows while you write at its foot." }
        return "Every page can have its own paper. You can change it later from the page menu."
    }

    private func group(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func swatch(_ name: String, hex: String) -> some View {
        let selected = (PaperColors.name(paper.color) ?? "white") == name
        return Button {
            paper.color = PaperColors.normalized(name)
        } label: {
            Circle()
                .fill(Color(uiColor: PaperColors.uiColor(hex)))
                .overlay(Circle().strokeBorder(colors.outlineStrong.opacity(selected ? 0 : 0.6), lineWidth: 1))
                .frame(width: 30, height: 30)
                .padding(4)
                .overlay(Circle().strokeBorder(selected ? colors.accent : Color.clear, lineWidth: 2))
                .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: PaperColors.label(name)))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("template.color.\(name)")
    }

    private func radio(_ place: PagePosition) -> some View {
        let selected = position == place
        return Button {
            position = place
        } label: {
            HStack(spacing: Tokens.Spacing.s2) {
                ZStack {
                    Circle().strokeBorder(selected ? colors.accent : colors.outlineStrong, lineWidth: 1.5)
                    if selected { Circle().fill(colors.accent).padding(5) }
                }
                .frame(width: 20, height: 20)
                Text(verbatim: place.title)
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurface)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("template.where.\(place.rawValue)")
    }

    private var confirmTitle: LocalizedStringKey {
        switch sheet {
        case .add: "Add page"
        case .change: "Apply"
        case .defaults: "Save"
        }
    }

    private var footer: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Text(verbatim: summary)
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("template.summary")
            Button {
                dismiss()
            } label: {
                Text("Cancel")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .padding(.horizontal, 22)
                    .frame(minHeight: 52)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(colors.outline, lineWidth: 1)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                switch sheet {
                case .add: model.addPage(paper: paper, position: position, useForNewPages: useForNewPages)
                case .change(let ids):
                    // The overview changes the paper of several pages at once.
                    for id in ids { model.setPaper(template: paper.template, color: paper.color, for: id) }
                case .defaults: model.setPageDefaults(paper)
                }
                dismiss()
            } label: {
                Text(confirmTitle)
                    .font(.headline)
                    .foregroundStyle(colors.onAccent)
                    .padding(.horizontal, 26)
                    .frame(minHeight: 52)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(colors.accent))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("template.confirm")
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, 14)
    }
}

/// Pill chips in rows, the chosen one dark (flow 2, Templates A1).
struct FlowChips: View {
    let items: [String]
    let selected: String
    let title: (String) -> String
    let id: (String) -> String
    let pick: (String) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        WrapLayout(spacing: 6) { chips }
    }

    @ViewBuilder private var chips: some View {
        ForEach(items, id: \.self) { item in
            let on = item == selected
            Button {
                pick(item)
            } label: {
                Text(verbatim: title(item))
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .foregroundStyle(on ? colors.surface : colors.onSurface)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 34)
                    .background(Capsule().fill(on ? colors.onSurface : colors.surfaceRaised))
                    .overlay(Capsule().strokeBorder(on ? Color.clear : colors.outline, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier(id(item))
        }
    }
}

/// Lays its views out in rows, starting a new row when one is full.
struct WrapLayout: Layout {
    var spacing: CGFloat = 6

    private func rows(_ sizes: [CGSize], width: CGFloat) -> [[Int]] {
        var rows: [[Int]] = [[]]
        var x: CGFloat = 0
        for (i, size) in sizes.enumerated() {
            if x > 0, x + size.width > width {
                rows.append([])
                x = 0
            }
            rows[rows.count - 1].append(i)
            x += size.width + spacing
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = proposal.width ?? sizes.reduce(0) { $0 + $1.width + spacing }
        let lines = rows(sizes, width: width)
        let height = lines.reduce(0) { sum, row in sum + (row.map { sizes[$0].height }.max() ?? 0) } + spacing * CGFloat(max(0, lines.count - 1))
        let used = lines.map { row in row.reduce(0) { $0 + sizes[$1].width } + spacing * CGFloat(max(0, row.count - 1)) }.max() ?? 0
        return CGSize(width: min(width, used), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var y = bounds.minY
        for row in rows(sizes, width: bounds.width) {
            var x = bounds.minX
            let height = row.map { sizes[$0].height }.max() ?? 0
            for i in row {
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sizes[i]))
                x += sizes[i].width + spacing
            }
            y += height + spacing
        }
    }
}
