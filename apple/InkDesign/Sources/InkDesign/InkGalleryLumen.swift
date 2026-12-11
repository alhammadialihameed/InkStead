// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The gallery's Lumen kit section: glass group, glow, canvases and cards, toast stack and selection pill, each live.

struct InkGalleryLumen: View {
    @State private var live = true
    @State private var filter = "All"
    @State private var undone = 0
    @State private var deleted = 0
    @State private var toasts = LumenToastQueue()

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            glass
            glow
            surfaces
            pills
            toastStack
        }
    }

    private var glass: some View {
        LumenGlassGroup {
            HStack(spacing: Tokens.Spacing.s2) {
                ForEach(["pencil.tip", "highlighter", "eraser"], id: \.self) { symbol in
                    Image(systemName: symbol)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .lumenGlass(in: Circle())
                        .accessibilityLabel(Text(verbatim: symbol))
                }
            }
        }
        .accessibilityIdentifier("gallery.lumen.glass")
    }

    private var glow: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            LumenGlowCard(isLive: live) {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                    Text("Today").font(.title2.bold())
                    Text(live ? "Syncing 3 notebooks" : "Up to date").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("gallery.lumen.glow")
            Toggle("Live", isOn: $live).accessibilityIdentifier("gallery.lumen.live")
        }
    }

    private var surfaces: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Text("Plain canvas").font(.footnote).frame(maxWidth: .infinity, minHeight: 80).lumenCanvas(.plain)
            VStack {
                Text("Card").font(.footnote).frame(maxWidth: .infinity).lumenCard()
            }
            .padding(Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, minHeight: 80)
            .lumenCanvas(.grouped)
        }
        .accessibilityIdentifier("gallery.lumen.surfaces")
    }

    private var pills: some View {
        LumenPillRow(["All", "Notebooks", "PDFs", "Notes"], selection: $filter) { Text(LocalizedStringKey($0)) }
            .accessibilityIdentifier("gallery.lumen.pills")
    }

    private var toastStack: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Button("Delete a page") {
                deleted += 1
                toasts.show("Deleted page \(deleted).", actionLabel: Text("Undo")) { undone += 1 }
            }
            .buttonStyle(.inkSecondary)
            .accessibilityIdentifier("gallery.lumen.toast.show")
            Text("Undone \(undone)").font(.caption).accessibilityIdentifier("gallery.lumen.toast.undone")
        }
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
        .lumenToastStack(toasts)
    }
}
