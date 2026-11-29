// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The iPhone Duo (docs/design-system/folds.md). Closed, its cover is an iPhone and gets the tab bar. Open or half
/// open, its inner screen is as wide as a small iPad and gets the iPad shell: the sidebar fills the half before the
/// hinge and the content starts after it, so nothing sits on the hinge.
///
/// UIKit tells the hinge's state and angle (`UIHinge`, iOS 27.1), not where it is. The Duo's hinge runs down the
/// middle of the inner screen, and an iPhone app fills the screen, so the fold is at half the window's width.
enum FoldLayout {
    /// Narrower than this on an iPhone is the phone shell. The Duo's cover is 466 pt wide, its inner screen 951 pt;
    /// an iPhone runs in portrait only, so no other iPhone window gets this wide.
    static let tabletShellMinWidth: CGFloat = 700

    /// The size class iPadOS gives a window this wide: compact for Slide Over (320), a third of Split View and half
    /// of an 11-inch iPad (590 and less); regular from half of a 13-inch iPad (678) up.
    static func iPadSizeClass(width: CGFloat) -> UserInterfaceSizeClass {
        width < 640 ? .compact : .regular
    }

    /// Whether this window gets the iPad shell (sidebar and content) rather than the tab bar. On an iPad the
    /// window's horizontal size class decides (HIG: Layout, Multitasking): a compact window, in Slide Over, a third
    /// of Split View or a small Stage Manager window, gets the tab bar, as on an iPhone. On an iPhone, which is
    /// compact even open, the width decides: the open Duo gets the sidebar.
    static func usesTabletShell(idiom: UIUserInterfaceIdiom, windowWidth: CGFloat,
                                sizeClass: UserInterfaceSizeClass? = .regular) -> Bool {
        switch idiom {
        case .pad, .mac: sizeClass != .compact
        case .phone: windowWidth >= tabletShellMinWidth
        default: sizeClass != .compact
        }
    }

    /// The fold's distance from the window's leading edge, or nil when the window has no fold: on the open Duo the
    /// middle of the window, on an iPad and on an iPhone none.
    static func foldOffset(idiom: UIUserInterfaceIdiom, windowWidth: CGFloat) -> CGFloat? {
        guard idiom == .phone, windowWidth >= tabletShellMinWidth else { return nil }
        return (windowWidth / 2).rounded()
    }
}

extension EnvironmentValues {
    /// The fold's distance from the window's leading edge on the open Duo; nil without a fold. The iPad shell sizes
    /// its sidebar to it, and floating bars move into the content half with `clearOfFold()`.
    @Entry var foldOffset: CGFloat? = nil
}

extension View {
    /// A bar centered over the whole window (a toast, a banner, the mini player) moves into the content half, after
    /// the fold, so it is not cut by the hinge. Without a fold it stays where it is.
    func clearOfFold() -> some View {
        modifier(ClearOfFold())
    }
}

private struct ClearOfFold: ViewModifier {
    @Environment(\.foldOffset) private var foldOffset

    func body(content: Content) -> some View {
        // Leading padding: in Arabic the sidebar is on the right, the fold the same distance from that edge.
        content.padding(.leading, foldOffset ?? 0)
    }
}

// MARK: Bars on the open Duo (docs/design-system/folds.md, steps 2 and 3)

extension FoldLayout {
    /// How far a bar's leading group may reach before the fold, from its own leading edge (`frame`, in window
    /// coordinates), less `gap`; nil without a fold or when the group starts after it. The fold is in the middle
    /// of the window, so the window is twice as wide as the fold is far from either edge.
    static func roomBeforeFold(fold: CGFloat?, frame: CGRect, rightToLeft: Bool, gap: CGFloat) -> CGFloat? {
        guard let fold else { return nil }
        let start = rightToLeft ? fold * 2 - frame.maxX : frame.minX
        guard start < fold else { return nil }
        return max(0, fold - start - gap)
    }

    /// The width a bar may have in one half of the window, with `margin` on each side; nil without a fold.
    static func halfWidth(fold: CGFloat?, margin: CGFloat) -> CGFloat? {
        fold.map { max(0, $0 - margin * 2) }
    }
}

extension View {
    /// The leading group of a bar that runs across the window (Back and the title): on the open Duo it ends before
    /// the fold and the trailing buttons start after it, so the title doesn't run over the hinge.
    func beforeFold() -> some View {
        modifier(BeforeFold())
    }

    /// A bar or card that would sit across the middle of the window (the phone tray, the find bar, a toast): on the
    /// open Duo it takes the width of one half and sits in that half, the trailing one unless `alignment` says
    /// otherwise. For a view whose container spans the window, as the editors do.
    func inFoldHalf(_ alignment: HorizontalAlignment = .trailing) -> some View {
        modifier(InFoldHalf(alignment: alignment))
    }
}

private struct BeforeFold: ViewModifier {
    @Environment(\.foldOffset) private var foldOffset
    @Environment(\.layoutDirection) private var direction
    /// The group's frame in the window; its leading edge doesn't move when its width changes.
    @State private var frame: CGRect = .zero

    func body(content: Content) -> some View {
        let room = frame == .zero ? nil : FoldLayout.roomBeforeFold(
            fold: foldOffset, frame: frame, rightToLeft: direction == .rightToLeft, gap: Tokens.Spacing.s2)
        content
            .frame(maxWidth: room, alignment: .leading)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
    }
}

private struct InFoldHalf: ViewModifier {
    let alignment: HorizontalAlignment
    @Environment(\.foldOffset) private var foldOffset

    func body(content: Content) -> some View {
        if let width = FoldLayout.halfWidth(fold: foldOffset, margin: Tokens.Spacing.s3) {
            content
                .frame(maxWidth: width)
                .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        } else {
            content
        }
    }
}
