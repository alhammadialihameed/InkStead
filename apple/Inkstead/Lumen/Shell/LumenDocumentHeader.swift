// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

extension View {
    /// Pass bare controls. The reader owns its title, optional context and actions.
    /// The inset reserves the measured height, including when Dynamic Type grows.
    func lumenDocumentHeader<Title: View, Actions: View>(
        @ViewBuilder _ title: () -> Title,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        let header = LumenDocumentHeader(title: title(), actions: actions())
        return safeAreaInset(edge: .top, spacing: 0) { header }
    }
}

private struct LumenDocumentHeader<Title: View, Actions: View>: View {
    let title: Title
    let actions: Actions
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let compact = sizeClass == .compact
        let height: CGFloat = compact ? 44 : 52
        LumenGlassGroup(spacing: 0) {
            HStack(spacing: compact ? 8 : 12) {
                HStack(spacing: 2) { title }
                    .padding(.leading, 4)
                    .padding(.trailing, compact ? 10 : 14)
                    .frame(minHeight: height)
                    .lumenGlass(in: Capsule())
                Spacer(minLength: 0)
                HStack(spacing: 0) { actions }
                    .padding(.horizontal, compact ? 2 : 4)
                    .frame(minHeight: height)
                    .fixedSize(horizontal: true, vertical: false)
                    .lumenGlass(in: Capsule())
            }
            .padding(.horizontal, compact ? 10 : 16)
            .padding(.vertical, 4)
        }
    }
}
