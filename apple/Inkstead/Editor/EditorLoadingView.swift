// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Flow 2 `e2-loading`: a big notebook takes a moment. The loader and "Opening “Physics lab”…" come only after
/// 400 ms (motion.md, Loader), so a quick open never flashes; reduced motion shows the loader still (InkLoader).
struct EditorLoadingView: View {
    let title: String

    @Environment(\.inkColors) private var colors
    @State private var shows = false

    var body: some View {
        VStack(spacing: Tokens.Spacing.s4) {
            if shows {
                InkLoader(size: 56)
                    .accessibilityHidden(true)
                Text(verbatim: SLB.tr("Opening “\(title)”…"))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .accessibilityIdentifier("editor.loading")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surface)
        .accessibilityElement(children: .contain)
        .task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            shows = true
        }
    }
}
