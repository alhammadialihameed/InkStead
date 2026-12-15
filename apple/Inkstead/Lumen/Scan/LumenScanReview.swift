// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The stage stays in physical photo coordinates, even with a right-to-left toolbar.
extension ScanQuad {
    func turned(_ turns: Int) -> ScanQuad {
        var result = self
        for _ in 0..<(turns % 4) {
            let rotated = result.points.map { CGPoint(x: 1 - $0.y, y: $0.x) }
            result = ScanQuad(points: [rotated[3], rotated[0], rotated[1], rotated[2]])
        }
        return result
    }
}

struct LumenScanReview: View {
    @Bindable var session: ScanSession
    let onClose: () -> Void
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    private var wide: Bool { sizeClass == .regular && !typeSize.isAccessibilitySize }
    private let tr = LumenScanStrings.tr

    var body: some View {
        NavigationStack {
            Group {
                if let page = session.current {
                    ViewThatFits(in: .vertical) {
                        review(page, scrolling: false)
                        ScrollView { review(page, scrolling: true) }
                    }
                } else {
                    InkEmptyState(
                        systemImage: "doc.viewfinder", title: Text(scan: "No pages yet"),
                        message: Text(scan: ScanCamera.isAvailable ? "Add pages with the camera, or cancel the scan." : "Cancel the scan, or undo the delete."),
                        primary: ScanCamera.isAvailable
                            ? .init(label: Text(scan: "Add pages"), identifier: "scan.empty.add", perform: session.addPages)
                            : nil
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colors.surfaceGrouped.ignoresSafeArea())
            .navigationTitle(Text(scan: "Review scan"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(action: onClose) { Image(systemName: "xmark") }
                        .accessibilityLabel(Text(scan: "Cancel scan")).accessibilityIdentifier("scan.cancel")
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(scan: "Review scan").font(.headline).accessibilityAddTraits(.isHeader)
                        if !typeSize.isAccessibilitySize, session.current != nil {
                            ViewThatFits(in: .horizontal) {
                                Text(verbatim: pageLine + " · " + tr("Drag corners to crop")).fixedSize()
                                Text(verbatim: pageLine)
                            }
                            .font(.caption).foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("scan.review.line")
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(action: session.openSave) {
                        Text(verbatim: tr("Save") + " " + L10n.number(session.pages.count))
                    }
                    .accessibilityLabel(Text(verbatim: ScanL10n.format("Save %lld pages", session.pages.count)))
                    .accessibilityIdentifier("scan.save")
                    .disabled(session.current == nil || session.isCropping)
                }
            }
        }
    }

    private var pageLine: String {
        ScanL10n.format("Page %lld of %lld", session.selected + 1, session.pages.count)
    }

    private func review(_ page: ScanPage, scrolling: Bool) -> some View {
        VStack(spacing: 12) {
            if typeSize.isAccessibilitySize { Text(verbatim: pageLine).font(.subheadline) }
            HStack(spacing: 8) {
                if wide { arrow(forward: false) }
                LumenScanStage(session: session, page: page)
                    .id(page.id)
                    .frame(minHeight: scrolling ? 280 : 176, maxHeight: scrolling ? 320 : .infinity)
                    .frame(maxWidth: wide ? 520 : .infinity)
                if wide { arrow(forward: true) }
            }
            tools.disabled(session.isCropping)
            strip
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 10)
    }

    @ViewBuilder private func arrow(forward: Bool) -> some View {
        if forward ? session.selected + 1 < session.pages.count : session.selected > 0 {
            InkIconButton(forward ? tr("Next page") : tr("Previous page"), systemImage: forward ? "chevron.forward" : "chevron.backward") {
                session.select(session.selected + (forward ? 1 : -1))
            }
            .scanControlSurface(Circle(), lumen: true)
        } else {
            Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
        }
    }

    private var tools: some View {
        VStack(spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 2) {
                    edits
                    Divider().frame(height: 26)
                    filters
                    if wide { applyAll }
                }
                .fixedSize()
                VStack(spacing: 0) {
                    editsRow
                    filters
                    if wide { applyAll }
                }
            }
            .padding(.horizontal, 6).padding(.vertical, 4)
            .scanControlSurface(RoundedRectangle(cornerRadius: 26), lumen: true)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(scan: "Page tools"))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { otherActions }.fixedSize()
                VStack(spacing: 6) { otherActions }
            }
        }
    }

    private var editsRow: some View { HStack(spacing: 2) { edits } }

    @ViewBuilder private var edits: some View {
        InkIconButton(tr("Rotate left"), systemImage: "rotate.left", action: session.rotate)
            .accessibilityIdentifier("scan.rotate")
        InkIconButton(tr("Rotate right"), systemImage: "rotate.right", action: session.rotateRight)
            .accessibilityIdentifier("scan.rotate.right")
        InkIconButton(Text(scan: "Find edges"), systemImage: "viewfinder") {
            session.startCrop()
            session.findEdges(commit: true)
        }
        .accessibilityIdentifier("scan.crop.find")
        InkIconButton(Text(scan: ScanRules.wholeKey), systemImage: "arrow.up.left.and.arrow.down.right") {
            session.wholePhoto()
            session.finishCrop()
        }
        .accessibilityIdentifier("scan.crop.whole")
        .disabled(session.current?.quad.isWhole == true)
    }

    private var filters: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
        return layout {
            ForEach(ScanFilter.allCases) { filter in
                let selected = session.current?.filter == filter
                InkTapArea { session.setFilter(filter) } label: {
                    Text(verbatim: wide || typeSize.isAccessibilitySize ? filter.title : LumenScanFilterName.short(filter))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, wide ? 16 : 6)
                        .frame(minWidth: 44, minHeight: 32)
                        .background(selected ? colors.surfaceRaised : Color.clear, in: Capsule())
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text(verbatim: filter.title))
                .accessibilityIdentifier("scan.filter.\(filter.rawValue)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 3)
        .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 22))
    }

    private var applyAll: some View {
        InkButton(wide ? ScanL10n.tr("Use for all pages") : tr("Use for all"), variant: wide ? .quiet : .secondary) {
            session.filterAll()
        }
        .disabled(Set(session.pages.map(\.filter)).count < 2)
        .accessibilityLabel(Text(scan: "Use for all pages"))
        .accessibilityIdentifier("scan.filter.all")
    }

    @ViewBuilder private var otherActions: some View {
        if !wide { applyAll }
        if ScanCamera.isAvailable {
            InkButton(variant: .secondary) { session.retake() } label: { Label(ScanL10n.tr("Retake"), systemImage: "camera") }
                .accessibilityIdentifier("scan.retake")
        }
        InkButton(variant: .secondary) { session.delete() } label: {
            Label(ScanL10n.tr("Delete"), systemImage: "trash").foregroundStyle(colors.danger)
        }
        .accessibilityIdentifier("scan.delete")
    }

    private var strip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(session.pages.enumerated()), id: \.element.id) { index, page in
                        thumb(page, index).id(page.id)
                    }
                    if ScanCamera.isAvailable { addPage }
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
            }
            .scrollBounceBehavior(.basedOnSize)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: CGFloat(session.pages.count + (ScanCamera.isAvailable ? 1 : 0)) * (wide ? 76 : 62) + 18)
            .lumenCard(radius: 22, padding: 0)
            .onChange(of: session.current?.id, initial: true) { _, id in
                if let id { proxy.scrollTo(id, anchor: .center) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(scan: "Scanned pages"))
        .accessibilityIdentifier("scan.strip")
    }

    private var addPage: some View {
        InkTapArea(action: session.addPages) {
            VStack(spacing: 4) {
                Image(systemName: "plus").font(.title2).foregroundStyle(colors.accent)
                    .frame(width: wide ? 66 : 52, height: wide ? 91 : 72)
                    .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 3))
                Text(verbatim: tr("Add")).font(.caption2.weight(.semibold))
            }
        }
        .accessibilityLabel(Text(scan: "Add pages"))
        .accessibilityIdentifier("scan.addPages")
        .contextMenu {
            ForEach(ScanCaptureMode.allCases) { mode in
                InkMenuItemButton { session.setCaptureMode(mode); session.addPages() } label: {
                    Label(mode.title, systemImage: mode.symbol)
                }
            }
        }
    }

    private func thumb(_ page: ScanPage, _ index: Int) -> some View {
        let selected = index == session.selected
        return InkTapArea { session.select(index) } label: {
            VStack(spacing: 4) {
                Group {
                    if let image = session.previews[page.id] { Image(uiImage: image).resizable().scaledToFit() }
                    else { ProgressView() }
                }
                .frame(width: wide ? 66 : 52, height: wide ? 91 : 72)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(selected ? colors.accent : colors.outline, lineWidth: selected ? 3 : 1))
                Text(verbatim: L10n.number(index + 1)).font(.caption2.weight(.semibold))
                    .foregroundStyle(selected ? colors.accent : colors.onSurfaceMuted)
            }
        }
        .draggable(page.id.uuidString)
        .dropDestination(for: String.self) { ids, _ in
            guard let from = session.pages.firstIndex(where: { $0.id.uuidString == ids.first }) else { return false }
            session.move(from: from, to: index)
            return true
        }
        .accessibilityLabel(Text(verbatim: ScanL10n.format("Page %lld", index + 1)))
        .accessibilityHint(Text(scan: "Drag to reorder"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("scan.thumb.\(index + 1)")
        .accessibilityActions {
            if index > 0 { InkMenuItemButton(tr("Move earlier")) { session.move(from: index, to: index - 1) } }
            if index + 1 < session.pages.count { InkMenuItemButton(tr("Move later")) { session.move(from: index, to: index + 1) } }
        }
    }
}

private struct LumenScanStage: View {
    @Bindable var session: ScanSession
    let page: ScanPage
    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?
    @State private var failed = false
    @State private var rendered: RenderKey?
    @State private var draft: ScanQuad?

    private struct RenderKey: Equatable {
        let turns: Int
        let filter: ScanFilter
        let pixels: CGFloat
    }

    var body: some View {
        GeometryReader { proxy in
            let size = ScanRules.pageSize(quad: .whole, photo: page.source.size, turns: page.turns)
            let fit = ScanCropGeometry.fit(size, in: proxy.size)
            let key = RenderKey(turns: page.turns, filter: page.filter, pixels: ceil(max(fit.width, fit.height) * scale))
            Group {
                if let image {
                    ScanCropStage(photo: image, quad: draft ?? page.quad.turned(page.turns), turns: page.turns,
                                  onCommit: commit) { corner, point in
                        let moved = (draft ?? page.quad.turned(page.turns)).moving(corner, to: point)
                        if moved.isConvex { draft = moved }
                    }
                    .allowsHitTesting(rendered == key)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(rendered == key ? "scan.page." + page.filter.rawValue : "scan.rendering")
                } else if failed {
                    Text(verbatim: LumenScanStrings.tr("Could not show this page."))
                } else {
                    ProgressView()
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .onChange(of: key) { draft = nil }
            .task(id: key) {
                guard key.pixels > 0 else { return }
                let next = await ScanPreviewRenderer.shared.render(page, maxSide: key.pixels, stage: true)
                guard !Task.isCancelled else { return }
                failed = next == nil
                image = next
                rendered = key
            }
        }
        .padding(24)
    }

    private func commit() {
        guard let draft else { return }
        session.cropDraft = draft.turned(4 - page.turns)
        session.finishCrop()
        self.draft = nil
    }
}
