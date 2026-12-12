// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import VisionKit

/// The scan, full screen: the system's document camera, then Review scan,
/// the save sheet over it, or the screen that says the camera is off
/// (flow 10, Main).
struct ScanFlowView: View {
    @State var session: ScanSession
    /// Called once with what was saved, or nil when the scan was dropped.
    let onFinish: (ScanSaved?) -> Void
    /// "Import a photo or PDF instead".
    var onImport: (() -> Void)?

    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            switch session.screen {
            case .starting:
                colors.surfaceSunken.ignoresSafeArea()
            case .resume:
                VStack(spacing: 16) {
                    Image(systemName: "doc.viewfinder").font(.largeTitle).accessibilityHidden(true)
                    Text(verbatim: LumenScanStrings.tr("Continue your scan?")).font(.title2.bold())
                    Text(verbatim: LumenScanStrings.tr("Your pages are saved on this device. Continue reviewing them or discard this scan."))
                        .foregroundStyle(colors.onSurfaceMuted)
                    InkButton(LumenScanStrings.tr("Continue"), action: session.continueDraft)
                        .accessibilityIdentifier("scan.resume")
                    InkButton(Text(scan: "Discard"), variant: .quietDanger) { session.confirmsDiscard = true }
                    InkButton(Text(scan: "Cancel"), variant: .quiet) { onFinish(nil) }
                }
                .multilineTextAlignment(.center).padding(24).frame(maxWidth: 480)
            case .recoveryError(let message):
                VStack(spacing: 16) {
                    Text(verbatim: message)
                    InkButton(Text(scan: "Cancel")) { onFinish(nil) }
                }.padding(24)
            case .processing:
                ProgressView()
            case .camera:
                ZStack(alignment: .top) {
                    Group {
                        if session.usesManualCamera {
                            ManualDocumentCameraView { photos in
                                if session.lumen { session.screen = .processing }
                                Task { await session.add(photos, findEdges: true); session.screen = .review }
                            } onCancel: {
                                session.retaking = nil
                                if session.pages.isEmpty { onFinish(nil) } else { session.screen = .review }
                            }
                        } else {
                            DocumentScannerView(captureMode: session.captureMode) { scan in
                                if session.lumen { session.screen = .processing }
                                Task {
                                    await session.addCaptures(count: scan.pageCount, findEdges: false) { scan.imageOfPage(at: $0) }
                                    session.screen = .review
                                }
                            } onCancel: {
                                session.retaking = nil
                                if session.pages.isEmpty { onFinish(nil) } else { session.screen = .review }
                            }
                        }
                    }
                    .id(session.captureMode)
                    .ignoresSafeArea()
                    ScanCaptureModeBar(selection: session.captureMode) { mode in
                        session.setCaptureMode(mode)
                    }
                    .padding(.top, Tokens.Spacing.s3)
                }
            case .review:
                ScanReviewView(session: session, onClose: close)
            case .denied:
                CameraOffView(onImport: onImport.map { action in { onFinish(nil); action() } }, onClose: { onFinish(nil) })
            case .start:
                CameraOffView(asking: true, captureMode: session.captureMode, onCaptureMode: { session.setCaptureMode($0) },
                              onContinue: { Task { await session.continueToCamera() } },
                              onImport: onImport.map { action in { onFinish(nil); action() } }, onClose: { onFinish(nil) })
            case .unavailable:
                CameraOffView(unavailable: true, onImport: onImport.map { action in { onFinish(nil); action() } }, onClose: { onFinish(nil) })
            }
        }
        .task { await session.begin() }
        .sheet(isPresented: $session.showsSave) {
            ScanSaveSheet(session: session) { saved in
                session.showsSave = false
                ScanResult.prepare(saved, session: session)
                onFinish(saved)
            }
            .inkThemed()
        }
        .safeAreaInset(edge: .bottom) {
            if let warning = session.draftWarning {
                Text(verbatim: warning).font(.footnote).foregroundStyle(colors.danger).padding()
            }
        }
        .modifier(ScanDiscardQuestion(session: session) { discard() })
    }

    private func discard() {
        Task { if await session.discardDraft() { onFinish(nil) } }
    }

    private func close() {
        if session.pages.isEmpty { discard() } else { session.confirmsDiscard = true }
    }
}

// MARK: - Review scan (Review A1)

struct ScanReviewView: View {
    @Bindable var session: ScanSession
    let onClose: () -> Void

    /// The Lumen stage and the classic review share one session and Undo toast.
    private var lumen: Bool { session.lumen }

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Group {
            if lumen {
                LumenScanReview(session: session, onClose: onClose)
            } else {
                classic
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = session.toast {
                ToastBar(toast: LibraryToast(message: toast,
                                             actionTitle: session.undoPages == nil ? nil : ScanL10n.tr("Undo"),
                                             action: session.undoPages == nil ? nil : { session.undo() })) { session.toast = nil }
                    .padding(.bottom, lumen ? 268 : 120)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .transition(.inkSlide(.bottom))
            }
        }
        .task(id: session.toast) {
            guard session.toast != nil else { return }
            await InkMotion.toastHold()
            guard !Task.isCancelled else { return }
            withInkExit(Tokens.Motion.toast) { session.toast = nil }
        }
    }

    private var classic: some View {
        VStack(spacing: 0) {
            topBar
            Rectangle().fill(colors.outline).frame(height: 1)
            HStack(spacing: 0) {
                if sizeClass != .compact {
                    ScanPageStrip(session: session)
                        .frame(width: typeSize.isAccessibilitySize ? 160 : 120)
                    Rectangle().fill(colors.outline).frame(width: 1)
                }
                stage
            }
        }
        .background(colors.surface)
    }

    // MARK: Title bar

    private var topBar: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            InkTapArea(action: onClose) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(scan: "Cancel scan"))
            .accessibilityIdentifier("scan.cancel")
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: ScanRules.reviewLine(pages: session.pages.count))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(wrappingAtLargeSizes: 1)
                    .accessibilityIdentifier("scan.review.line")
                Text(scan: "Review scan")
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Tokens.Spacing.s2)
            if ScanCamera.isAvailable {
                InkMenuButton {
                    ForEach(ScanCaptureMode.allCases) { mode in
                        InkMenuItemButton {
                            session.setCaptureMode(mode)
                        } label: {
                            if session.captureMode == mode {
                                Label(mode.title, systemImage: "checkmark")
                            } else {
                                Text(verbatim: mode.title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: session.captureMode.symbol).accessibilityHidden(true)
                        Text(verbatim: session.captureMode.title)
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .modifier(ScanBarButtonSurface(lumen: lumen))
                    .frame(minHeight: Tokens.Size.hitTarget)
                }
                .accessibilityLabel(Text(verbatim: ScanL10n.tr("Capture") + ", " + session.captureMode.title))
                .accessibilityIdentifier("scan.review.captureMode")
                InkTapArea(action: session.addPages) {
                    Label { Text(scan: "Add pages") } icon: { Image(systemName: "plus") }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .modifier(ScanBarButtonSurface(lumen: lumen))
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("scan.addPages")
            }
            // Off with no pages or while cropping: drawn in the disabled colors, never faded.
            let canSave = !(session.pages.isEmpty || session.isCropping)
            InkTapArea(action: session.openSave) {
                Text(verbatim: ScanL10n.format("Save %lld pages", session.pages.count))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(canSave ? colors.onAccent : colors.onSurfaceDisabled)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 36)
                    .background(RoundedRectangle(cornerRadius: lumen ? 100 : 10, style: .continuous).fill(canSave ? colors.accent : colors.surfaceSunken))
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .disabled(!canSave)
            .accessibilityIdentifier("scan.save")
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: 60)
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    // MARK: Stage

    private var stage: some View {
        ZStack(alignment: .bottom) {
            Color(white: 0.16).ignoresSafeArea(edges: .bottom) // ink-content: the dark stage behind the scanned page, in every theme
            if let page = session.current {
                VStack(spacing: Tokens.Spacing.s3) {
                    pill(page)
                    Group {
                        if let draft = session.cropDraft, let photo = page.source.image(maxSide: 1600) {
                            ScanCropStage(photo: photo, quad: draft, turns: 0) { corner, point in
                                session.moveCorner(corner, to: point)
                            }
                        } else if let preview = session.previews[page.id] {
                            Image(uiImage: preview)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
                                .accessibilityLabel(Text(verbatim: ScanL10n.format("Page %lld of %lld", session.selected + 1, session.pages.count)))
                                .accessibilityIdentifier("scan.page")
                        } else {
                            ProgressView().tint(.white)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, Tokens.Spacing.s6)
                }
                .padding(.top, Tokens.Spacing.s4)
                .padding(.bottom, 104)
            } else {
                // The last page deleted (B2): the review stays, with Undo in the toast and a way to go on.
                InkEmptyState(
                    systemImage: "doc.viewfinder",
                    title: Text(scan: "No pages yet"),
                    message: Text(scan: ScanCamera.isAvailable ? "Add pages with the camera, or cancel the scan." : "Cancel the scan, or undo the delete."),
                    primary: ScanCamera.isAvailable
                        ? .init(label: Text(scan: "Add pages"), identifier: "scan.empty.add", perform: session.addPages)
                        : nil
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(colors.surface)
            }
            if session.current != nil {
                ScanToolBar(session: session)
                    .padding(.bottom, Tokens.Spacing.s4)
                    .padding(.horizontal, Tokens.Spacing.s4)
            }
        }
    }

    /// "Page 2 of 4 · Edges found on their own" over the page.
    private func pill(_ page: ScanPage) -> some View {
        let state: String
        if session.isCropping {
            state = ScanL10n.tr("Drag a corner to fix the crop")
        } else {
            switch page.crop {
            case .found: state = ScanL10n.tr("Edges found on their own")
            case .hand: state = ScanL10n.tr("Crop set by hand")
            case .whole: state = ScanL10n.tr(ScanRules.wholeKey)
            }
        }
        return HStack(spacing: 6) {
            Image(systemName: "crop").font(.caption.weight(.semibold)).accessibilityHidden(true)
            Text(verbatim: ScanL10n.format("Page %lld of %lld", session.selected + 1, session.pages.count) + " · " + state)
                .font(.footnote.weight(.semibold))
                .lineLimit(wrappingAtLargeSizes: 2)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(minHeight: 30)
        .background(Capsule().fill(.black.opacity(0.55)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("scan.pill")
    }
}

// MARK: - The page strip

/// The pages on the leading side, in order; drag one to move it, or use
/// Move up and Move down.
struct ScanPageStrip: View {
    @Bindable var session: ScanSession

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: Tokens.Spacing.s3) {
                    ForEach(Array(session.pages.enumerated()), id: \.element.id) { index, page in
                        thumb(page, index: index)
                    }
                }
                .padding(.vertical, Tokens.Spacing.s3)
                .padding(.horizontal, 10)
            }
            Text(scan: "Drag to reorder")
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .padding(Tokens.Spacing.s2)
                .accessibilityHidden(true)
        }
        .background(colors.surface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(scan: "Scanned pages"))
        .accessibilityIdentifier("scan.strip")
    }

    private func thumb(_ page: ScanPage, index: Int) -> some View {
        let on = index == session.selected
        return InkTapArea {
            session.select(index)
        } label: {
            VStack(spacing: 4) {
                Group {
                    if let preview = session.previews[page.id] {
                        Image(uiImage: preview).resizable().aspectRatio(contentMode: .fit)
                    } else {
                        Rectangle().fill(colors.surfaceSunken).aspectRatio(0.72, contentMode: .fit)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 112)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(on ? colors.accent : colors.outline, lineWidth: on ? 2.5 : 1))
                Text(verbatim: L10n.number(index + 1))
                    .font(.caption.weight(on ? .semibold : .regular))
                    .foregroundStyle(on ? colors.accent : colors.onSurfaceMuted)
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? colors.surfaceRaised : .clear))
            .contentShape(Rectangle())
        }
        .draggable(page.id.uuidString) {
            session.previews[page.id].map { Image(uiImage: $0).resizable().aspectRatio(contentMode: .fit).frame(width: 80) }
        }
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first, let from = session.pages.firstIndex(where: { $0.id.uuidString == id }) else { return false }
            withInkAnimation(Tokens.Motion.select) { session.move(from: from, to: index) }
            return true
        }
        .accessibilityLabel(Text(verbatim: ScanL10n.format("Page %lld", index + 1)))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityAction(named: Text(scan: "Move up")) { session.move(from: index, to: index - 1) }
        .accessibilityAction(named: Text(scan: "Move down")) { session.move(from: index, to: index + 1) }
        .accessibilityIdentifier("scan.thumb.\(index + 1)")
        .overlay(alignment: .topTrailing) {
            // Main's Move up and Move down on the page that is on.
            if on, session.pages.count > 1 {
                VStack(spacing: 4) {
                    moveButton("chevron.up", key: "Move up", id: "scan.thumb.up", enabled: index > 0) {
                        session.move(from: index, to: index - 1)
                    }
                    moveButton("chevron.down", key: "Move down", id: "scan.thumb.down", enabled: index < session.pages.count - 1) {
                        session.move(from: index, to: index + 1)
                    }
                }
                .padding(2)
            }
        }
    }

    private func moveButton(_ symbol: String, key: String, id: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        InkTapArea {
            withInkAnimation(Tokens.Motion.select, action)
        } label: {
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(enabled ? colors.onSurface : colors.onSurfaceDisabled)
                .frame(width: 28, height: 28)
                .background(Circle().fill(colors.surfaceRaised))
                .overlay(Circle().strokeBorder(colors.outline))
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityLabel(Text(scan: key))
        .accessibilityIdentifier(id)
    }
}

// MARK: - The bottom bar

/// Crop, Rotate | Original, Greyscale, Black and white | Retake, Delete;
/// while cropping: Find edges, Whole photo, Cancel, Done.
struct ScanToolBar: View {
    @Bindable var session: ScanSession

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// Lumen on a compact width: the filters and "Use for all pages" in one Filter menu, so the bar fits with Crop,
    /// Rotate, Retake and Delete (review 3: "Use for all pages" was cut off at the edge).
    private var filterMenu: Bool { LumenFlags.shared.scan && sizeClass == .compact }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s2) { items }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Spacing.s2) { items }
            }
        }
        .padding(6)
        // Lumen: 26 pt corners. Solid, not glass: glass over the dark stage took the labels' contrast in light mode.
        .scanControlSurface(RoundedRectangle(cornerRadius: LumenFlags.shared.scan ? 26 : 18, style: .continuous),
                            lumen: false, shadow: true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 760)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(scan: "Page tools"))
    }

    @ViewBuilder
    private var items: some View {
        if session.isCropping {
            tool("Find edges", "viewfinder", id: "scan.crop.find", action: { session.findEdges() })
            tool(ScanRules.wholeKey, "arrow.up.left.and.arrow.down.right", id: "scan.crop.whole", action: session.wholePhoto)
            separator
            tool("Cancel", "xmark", id: "scan.crop.cancel", action: session.cancelCrop)
            tool("Done", "checkmark", id: "scan.crop.done", tint: colors.accent,
                 enabled: session.cropDraft?.isConvex ?? false, action: session.finishCrop)
        } else {
            tool("Crop", "crop", id: "scan.crop", action: session.startCrop)
            tool("Rotate", "rotate.left", id: "scan.rotate", action: session.rotate)
            separator
            // Off while every page has this filter already: it would change nothing (no fade, the disabled color).
            let allSame = Set(session.pages.map(\.filter)).count <= 1
            if filterMenu {
                filtersMenu(allSame: allSame)
            } else {
                filters
                InkTapArea(action: session.filterAll) {
                    Text(scan: "Use for all pages")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(allSame ? colors.onSurfaceDisabled : colors.accent)
                        .padding(.horizontal, 8)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .disabled(allSame)
                .accessibilityIdentifier("scan.filter.all")
            }
            separator
            if ScanCamera.isAvailable {
                tool("Retake", "camera", id: "scan.retake", action: session.retake)
            }
            tool("Delete", "trash", id: "scan.delete", tint: colors.danger, action: session.delete)
        }
    }

    private var separator: some View {
        Rectangle().fill(colors.outline).frame(width: 1, height: 28)
    }

    /// Lumen, compact width: Filter as a tool with the page's filter under it; its menu has the three filters (the
    /// page's checked) and Use for all pages.
    private func filtersMenu(allSame: Bool) -> some View {
        let current = session.current?.filter ?? .original
        return InkMenuButton {
            ForEach(ScanFilter.allCases) { filter in
                InkMenuItemButton { session.setFilter(filter) } label: {
                    if filter == current {
                        Label { Text(verbatim: filter.title) } icon: { Image(systemName: "checkmark") }
                    } else {
                        Text(verbatim: filter.title)
                    }
                }
                .accessibilityAddTraits(filter == current ? .isSelected : [])
                .accessibilityIdentifier("scan.filter.\(filter.rawValue)")
            }
            Divider()
            InkMenuItemButton(action: session.filterAll) { Text(scan: "Use for all pages") }
                .disabled(allSame)
                .accessibilityIdentifier("scan.filter.all")
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "camera.filters").font(.body.weight(.medium))
                Text(verbatim: LumenScanFilterName.short(current)).font(.caption2.weight(.semibold)).lineLimit(wrappingAtLargeSizes: 1)
            }
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, 8)
            .frame(minWidth: 52, minHeight: Tokens.Size.hitTarget + 6)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(scan: "Filter"))
        .accessibilityValue(Text(verbatim: current.title))
        .accessibilityIdentifier("scan.filter.menu")
    }

    /// Original, Greyscale, Black and white on a sunken track, the one on raised.
    private var filters: some View {
        HStack(spacing: 2) {
            ForEach(ScanFilter.allCases) { filter in
                let on = session.current?.filter == filter
                InkTapArea { session.setFilter(filter) } label: {
                    Text(verbatim: LumenFlags.shared.scan ? LumenScanFilterName.short(filter) : filter.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(on ? colors.accent : colors.onSurface)
                        .lineLimit(wrappingAtLargeSizes: 1)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 32)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(colors.surfaceRaised)
                                    .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(verbatim: filter.title))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("scan.filter.\(filter.rawValue)")
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.surfaceSunken))
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(scan: "Filter"))
    }

    /// - Parameter enabled: off, the tool is drawn in the disabled color, never faded.
    private func tool(_ key: String, _ symbol: String, id: String, tint: Color? = nil, enabled: Bool = true,
                      action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.body.weight(.medium))
                Text(scan: key).font(.caption2.weight(.semibold)).lineLimit(wrappingAtLargeSizes: 1)
            }
            .foregroundStyle(enabled ? tint ?? colors.onSurface : colors.onSurfaceDisabled)
            .padding(.horizontal, 8)
            .frame(minWidth: 52, minHeight: Tokens.Size.hitTarget + 6)
            .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityIdentifier(id)
    }
}

// MARK: - Crop

/// The photo with the page's four corners to drag (Review A1, Crop). The
/// corners straighten the page when saved. Find edges and Whole photo in
/// the bar set them without dragging.
struct ScanCropStage: View {
    let photo: UIImage
    let quad: ScanQuad
    let turns: Int
    var onCommit: (() -> Void)? = nil
    let onMove: (Int, CGPoint) -> Void

    @Environment(\.inkColors) private var colors

    private static let cornerNames = ["Top left corner", "Top right corner", "Bottom right corner", "Bottom left corner"]

    var body: some View {
        GeometryReader { proxy in
            let fit = ScanCropGeometry.fit(photo.size, in: proxy.size)
            let points = quad.points.map { ScanCropGeometry.toView($0, in: fit) }
            ZStack(alignment: .topLeading) {
                Image(uiImage: photo)
                    .resizable()
                    .frame(width: fit.width, height: fit.height)
                    .offset(x: fit.minX, y: fit.minY)
                    .accessibilityHidden(true)
                // Outside the page dimmed, the page outlined.
                Path { path in
                    path.addRect(fit)
                    path.addLines(points)
                    path.closeSubpath()
                }
                .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true)) // ink-content: the dim over the photo outside the page while cropping
                .accessibilityHidden(true)
                Path { path in
                    path.addLines(points)
                    path.closeSubpath()
                }
                .stroke(colors.accent, lineWidth: 2)
                .accessibilityHidden(true)
                ForEach(0..<4, id: \.self) { corner in
                    Circle()
                        .fill(Color.white) // ink-content: the crop handles, white over the photo in every theme
                        .overlay(Circle().strokeBorder(colors.accent, lineWidth: 3))
                        .frame(width: onCommit == nil ? 28 : 26, height: onCommit == nil ? 28 : 26)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                        .position(points[corner])
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("crop")).onChanged { value in
                            onMove(corner, ScanCropGeometry.toPhoto(value.location, in: fit))
                        }.onEnded { _ in onCommit?() })
                        .accessibilityElement()
                        .accessibilityLabel(Text(scan: Self.cornerNames[corner]))
                        .accessibilityHint(Text(scan: ScanCamera.isAvailable ? "Or use Find edges or As scanned" : "Or use Find edges or Whole photo"))
                        .accessibilityAdjustableAction { direction in
                            // Up and down move the corner outwards and inwards a little.
                            let step: CGFloat = direction == .increment ? 0.02 : -0.02
                            let p = quad.points[corner]
                            let outX: CGFloat = corner == 0 || corner == 3 ? -1 : 1
                            let outY: CGFloat = corner < 2 ? -1 : 1
                            onMove(corner, CGPoint(x: p.x + outX * step, y: p.y + outY * step))
                            onCommit?()
                        }
                        .accessibilityIdentifier("scan.corner.\(corner)")
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .coordinateSpace(name: "crop")
        }
        // The photo and its corners are physical: the crop never mirrors (UI-08 item 4).
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Where the photo sits in the stage, and points between the two.
enum ScanCropGeometry {
    static func fit(_ photo: CGSize, in area: CGSize) -> CGRect {
        guard photo.width > 0, photo.height > 0, area.width > 0, area.height > 0 else { return .zero }
        let scale = min(area.width / photo.width, area.height / photo.height)
        let size = CGSize(width: photo.width * scale, height: photo.height * scale)
        return CGRect(x: (area.width - size.width) / 2, y: (area.height - size.height) / 2, width: size.width, height: size.height)
    }

    static func toView(_ point: CGPoint, in fit: CGRect) -> CGPoint {
        CGPoint(x: fit.minX + point.x * fit.width, y: fit.minY + point.y * fit.height)
    }

    static func toPhoto(_ point: CGPoint, in fit: CGRect) -> CGPoint {
        guard fit.width > 0, fit.height > 0 else { return .zero }
        return CGPoint(x: (point.x - fit.minX) / fit.width, y: (point.y - fit.minY) / fit.height)
    }
}

// MARK: - Camera access off (Result A4)

struct CameraOffView: View {
    /// No camera scanner on this device, rather than access turned off.
    var unavailable = false
    /// Start a scan: what the camera is for, before iOS asks (S1).
    var asking = false
    var captureMode: ScanCaptureMode? = nil
    var onCaptureMode: ((ScanCaptureMode) -> Void)? = nil
    var onContinue: () -> Void = {}
    let onImport: (() -> Void)?
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            colors.scrim.ignoresSafeArea()
            ScrollView {
                VStack(spacing: Tokens.Spacing.s4) {
                    Image(systemName: asking ? "camera" : unavailable ? "camera.metering.unknown" : "video.slash")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundStyle(colors.accent)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(colors.accentContainer))
                        .accessibilityHidden(true)
                    Text(scan: asking ? "Scan pages with the camera" : unavailable ? "No camera scanner here" : "Camera access is off")
                        .font(.title3.bold())
                        .foregroundStyle(colors.onSurface)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text(scan: asking ? "Inkstead asks for the camera next. It is on only while you scan."
                         : unavailable
                         ? "This device has no document camera. Import a photo or PDF of the pages instead."
                         : "To scan pages, Inkstead needs the camera. Turn it on in Settings › Inkstead › Camera, then come back.")
                        .font(.body)
                        .foregroundStyle(colors.onSurface)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if asking {
                        // The three points (scan_start); VisionKit finds and flattens the page itself.
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                            point("doc.viewfinder", "The page is found and flattened on its own")
                            point("magnifyingglass", phone ? "Text is recognized on this iPhone, so search finds it"
                                                           : "Text is recognized on this iPad, so search finds it")
                            point("lock", phone ? "Pages stay on this iPhone until you sync them" : "Pages stay on this iPad until you sync them")
                        }
                        if let captureMode, let onCaptureMode {
                            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                                Text(scan: "Capture")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(colors.onSurface)
                                ScanCaptureModePicker(selection: captureMode, onSelect: onCaptureMode)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else if !unavailable {
                        // "this iPhone" / "this iPad", as Apple's design says it.
                        Text(scan: phone
                             ? "The camera is only on while you scan. Pages stay on this iPhone until you sync them."
                             : "The camera is only on while you scan. Pages stay on this iPad until you sync them.")
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(spacing: Tokens.Spacing.s2) {
                        if asking {
                            wide("Continue", filled: true, id: "scan.start.continue", action: onContinue)
                        } else if !unavailable {
                            wide("Open Settings", filled: true, id: "scan.denied.settings") { ScanCamera.openSettings() }
                        }
                        if let onImport {
                            wide("Import a photo or PDF instead", filled: unavailable, id: "scan.denied.import", action: onImport)
                        }
                        wide("Not now", filled: false, plain: true, id: "scan.denied.notNow", action: onClose)
                    }
                    .padding(.top, Tokens.Spacing.s2)
                }
                .padding(Tokens.Spacing.s6)
                .frame(maxWidth: 440)
                // Lumen: the raised card in 28 pt corners with its edge and shadow (content, never glass).
                .modifier(ScanCardSurface(lumen: LumenFlags.shared.scan))
                .padding(Tokens.Spacing.s6)
                .frame(maxWidth: .infinity, minHeight: UIScreen.main.bounds.height * 0.8)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(asking ? "scan.start" : "scan.denied")
    }

    private var phone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    private func point(_ symbol: String, _ key: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
            Image(systemName: symbol)
                .foregroundStyle(colors.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(scan: key)
                .font(.subheadline)
                .foregroundStyle(colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func wide(_ key: String, filled: Bool, plain: Bool = false, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Text(scan: key)
                .font(.body.weight(.semibold))
                .foregroundStyle(filled ? colors.onAccent : plain ? colors.onSurfaceMuted : colors.onSurface)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget + 4)
                .scanWideButton(lumen: LumenFlags.shared.scan, filled: filled, plain: plain)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
    }
}

// MARK: - After saving (Result A1)

enum ScanResult {
    /// What the saved item says when it opens, and whether its text is
    /// recognized at once.
    @MainActor
    static func prepare(_ saved: ScanSaved, session: ScanSession) {
        let recognize = session.recognize ? session.recognitionLanguages : nil
        switch saved {
        case .pdf(let entry):
            ScanOpenRequests.pending[entry.path] = ScanOpenRequest(
                toast: ScanL10n.format("Saved to %@ as %@", ScanRules.folderName(entry.parent), entry.fileName), recognize: recognize)
        case .attachment(let pdf, let note):
            ScanOpenRequests.pending[pdf.path] = ScanOpenRequest(
                toast: ScanL10n.format("Attached to %@ as %@", note.name, pdf.fileName), recognize: recognize)
        case .notebook, .pages:
            break
        }
    }

    /// "Recognizing text on 3 pages…", where there is no progress bar.
    static func readingToast(pages: Int) -> String {
        ScanL10n.format("Recognizing text on %lld pages…", pages)
    }

    /// "Text recognized on 3 scanned pages. Search finds it now."
    static func readToast(pages: Int) -> String {
        ScanL10n.format("Text recognized on %lld scanned pages. Search finds it now.", pages)
    }

    /// A toast with the reading of the scan after it, while it runs.
    static func withReading(_ message: String, job: ScanPictureOCR.Job?) -> String {
        guard let job, job.done < job.total else { return message }
        return message + ". " + readingToast(pages: job.total - job.done)
    }

    /// The toast for a scan that became notebook pages.
    static func notebookToast(_ saved: ScanSaved, pages: Int, title: String?) -> String? {
        switch saved {
        case .notebook(let entry, _): ScanL10n.format("Notebook %@ created in %@", entry.name, ScanRules.folderName(entry.parent))
        case .pages: ScanL10n.format("%lld pages added to %@", pages, title ?? "")
        case .pdf, .attachment: nil
        }
    }
}

/// Discard the scan (C7, Ali): on an iPhone an action sheet from the bottom with Discard first; on an iPad (and the
/// open Duo) a dialog. The words are the same.
private struct ScanDiscardQuestion: ViewModifier {
    @Bindable var session: ScanSession
    let discard: () -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var title: Text { Text(verbatim: ScanL10n.format("Discard %lld scanned pages?", session.pages.count)) }

    /// The two choices, Discard first: on the iPhone's action sheet it stands on top, in the dialog the system puts
    /// Keep scanning (the cancel role) where it belongs.
    @ViewBuilder private var choices: some View {
        InkMenuItemButton(role: .destructive, action: discard) { Text(scan: "Discard") }
        InkMenuItemButton(role: .cancel) {} label: { Text(scan: "Keep scanning") }
    }

    func body(content: Content) -> some View {
        if sizeClass == .compact {
            content.confirmationDialog(title, isPresented: $session.confirmsDiscard, titleVisibility: .visible) {
                choices
            } message: {
                if session.lumen { Text(verbatim: LumenScanStrings.tr("These pages will be removed from this device.")) }
                else { Text(scan: "They are not saved anywhere yet.") }
            }
        } else {
            content.alert(title, isPresented: $session.confirmsDiscard) {
                choices
            } message: {
                if session.lumen { Text(verbatim: LumenScanStrings.tr("These pages will be removed from this device.")) }
                else { Text(scan: "They are not saved anywhere yet.") }
            }
        }
    }
}

/// Floating Automatic / Manual capture mode switcher shown over the camera screen.
struct ScanCaptureModeBar: View {
    let selection: ScanCaptureMode
    let onSelect: (ScanCaptureMode) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            ForEach(ScanCaptureMode.allCases) { mode in
                let isSelected = selection == mode
                InkTapArea {
                    withInkAnimation(Tokens.Motion.select) { onSelect(mode) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.symbol)
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text(verbatim: mode.title)
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(isSelected ? colors.onAccent : colors.onSurface)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .background(Capsule().fill(isSelected ? colors.accent : Color.clear))
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("scan.capture.\(mode.rawValue)")
            }
        }
        .padding(4)
        // Solid over the camera in both looks: glass over a moving picture can't keep the labels readable.
        .scanControlSurface(Capsule(), lumen: false)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(scan: "Capture"))
        .accessibilityIdentifier("scan.capture.mode")
    }
}

/// Inline Automatic / Manual capture mode selector used on the Start a scan screen.
struct ScanCaptureModePicker: View {
    let selection: ScanCaptureMode
    let onSelect: (ScanCaptureMode) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            ForEach(ScanCaptureMode.allCases) { mode in
                let isSelected = selection == mode
                InkTapArea {
                    withInkAnimation(Tokens.Motion.select) { onSelect(mode) }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: mode.symbol)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isSelected ? colors.accent : colors.onSurfaceMuted)
                                .accessibilityHidden(true)
                            Text(verbatim: mode.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(colors.onSurface)
                        }
                        Text(verbatim: mode.detail)
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .inkSelected(isSelected, in: RoundedRectangle(cornerRadius: 12, style: .continuous), unselectedFill: colors.surface)
                    .overlay {
                        if !isSelected {
                            RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline, lineWidth: 1)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("scan.start.capture.\(mode.rawValue)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(scan: "Capture"))
        .accessibilityIdentifier("scan.start.capture")
    }
}

/// Review scan's bar buttons (Capture, Add pages): a glass capsule in Lumen, the raised 10 pt box otherwise.
private struct ScanBarButtonSurface: ViewModifier {
    let lumen: Bool

    func body(content: Content) -> some View {
        if lumen {
            content.scanControlSurface(Capsule(), lumen: true)
        } else {
            content.scanControlSurface(RoundedRectangle(cornerRadius: 10, style: .continuous), lumen: false)
        }
    }
}

/// The start and camera-off card: the Lumen card in 28 pt corners, or the raised box as before.
private struct ScanCardSurface: ViewModifier {
    let lumen: Bool

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if lumen {
            content.lumenCard(radius: 28, padding: 0)
        } else {
            content.background(RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous).fill(colors.surfaceRaised))
        }
    }
}
