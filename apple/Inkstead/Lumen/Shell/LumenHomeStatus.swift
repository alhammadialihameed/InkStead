// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The Notes home status strip uses the same state and destinations as the sidebar.
struct LumenHomeStatus: View {
    let action: () -> Void
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    var body: some View {
        let info = store.syncInfo
        let health = info.health
        let tint = health.tint(colors)
        InkTapArea(inList: true, action: action) {
            HStack(spacing: 10) {
                Image(systemName: health.systemImage(transports: info.transports))
                    .accessibilityHidden(true)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        Text(verbatim: health.title).fontWeight(.semibold)
                        Text(verbatim: "· " + health.detail(deviceCount: info.deviceCount))
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: health.title).fontWeight(.semibold)
                        Text(verbatim: health.detail(deviceCount: info.deviceCount))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(.footnote)
            .foregroundStyle(tint)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(minHeight: 40)
            .background(health.background(colors), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Shows sync details and your devices"))
        .accessibilityIdentifier("notes.sync")
    }
}
