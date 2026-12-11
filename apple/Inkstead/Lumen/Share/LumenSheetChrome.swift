// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The frame of a Lumen sheet with a scrolling form (export, import): its header keeps scrolled content out of sight,
// and its size shows the sheet's main action without a scroll. Design review 2 (share must-fix 1, 2 and 4; import
// must-fix 3 can reuse `lumenSolidHeader`): format cards read through the header, and the export sheets were too short.

/// The header of a sheet over a scrolling list (HIG: scroll edge effect). On iOS 26 the hard scroll edge effect under
/// the bar, so text does not show through the glass of Close and Export; on iOS 18 to 25 the bar's own solid
/// background. Glass stays on the controls; the content under them no longer reads through.
struct LumenSolidHeader: ViewModifier {
    let isOn: Bool
    /// The bar's solid background before iOS 26: the sheet's own surface (grouped for a form).
    var background: Color?

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if !isOn {
            content
        } else if #available(iOS 26, *) {
            content.scrollEdgeEffectStyle(.hard, for: .top)
        } else {
            content
                .toolbarBackground(background ?? colors.surfaceGrouped, for: .navigationBar)
                .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        }
    }
}

/// How tall a Lumen export sheet opens: a page sheet on iPad, so the options and the pinned action fit without a scroll
/// (the form sheet cut "Hidden layers" and the PDF's Pages off); on iPhone `phone`, `.large` where the main action
/// is otherwise below the fold.
struct LumenExportPresentation: ViewModifier {
    let isOn: Bool
    let phone: Set<PresentationDetent>

    func body(content: Content) -> some View {
        if isOn, UIDevice.current.userInterfaceIdiom == .pad {
            content.presentationSizing(.page)
        } else if isOn {
            content.presentationDetents(phone)
        } else {
            content
        }
    }
}

/// The Lumen action bar pinned under an export sheet's options (board share.js `exportSheet` footer): solid, with a
/// hairline over it, so the action is always in view.
struct LumenExportBar<Content: View>: View {
    @ViewBuilder let content: Content

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            content
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.surfaceRaised.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(colors.outline).frame(height: 0.5).accessibilityHidden(true)
        }
    }
}

extension View {
    /// The Lumen sheet header that keeps scrolled content out of sight (no change while `isOn` is false). For any
    /// Lumen sheet over a scrolling list or form: the export sheets now, Import's steps next (`background` its surface).
    func lumenSolidHeader(_ isOn: Bool, background: Color? = nil) -> some View {
        modifier(LumenSolidHeader(isOn: isOn, background: background))
    }

    /// The Lumen export sheet's size (no change while `isOn` is false).
    func lumenExportPresentation(_ isOn: Bool, phone: Set<PresentationDetent> = [.large]) -> some View {
        modifier(LumenExportPresentation(isOn: isOn, phone: phone))
    }
}
