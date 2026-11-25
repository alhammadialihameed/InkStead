// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The gallery's group 3 sections (Feedback), each with its own live state.

struct InkGalleryBadges: View {
    var body: some View {
        InkFlowLayout(spacing: Tokens.Spacing.s2) {
            InkBadge(Text(verbatim: "12"), kind: .count).accessibilityIdentifier("gallery.badge.count")
            InkBadge(Text("Pinned"), systemImage: "pin").accessibilityIdentifier("gallery.badge.neutral")
            InkBadge(Text("New"), kind: .new).accessibilityIdentifier("gallery.badge.new")
            InkBadge(Text("Leaves this device"), kind: .warning, systemImage: "arrow.up.forward").accessibilityIdentifier("gallery.badge.warning")
            InkBadge(Text(verbatim: "999+"), kind: .count)
        }
    }
}

struct InkGalleryBanners: View {
    @State private var showsError = true
    @State private var restored = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            if showsError {
                InkBanner(.danger, title: "Couldn’t open Lab 4.pdf", message: "The file is damaged. Restore yesterday’s version or import it again.",
                          kindWord: "Error", actionLabel: Text("Restore"), action: { restored += 1 }, closeLabel: Text("Close"),
                          onClose: { showsError = false })
                    .accessibilityIdentifier("gallery.banner.danger")
            } else {
                Button("Show the error again") { showsError = true }
                    .buttonStyle(.inkSecondary)
                    .accessibilityIdentifier("gallery.banner.again")
            }
            Text("Restored \(restored)").font(.caption).accessibilityIdentifier("gallery.banner.restored")
            InkBanner(.warning, title: "Sync has stopped", message: "The server can’t be reached. Your notes stay on this device.")
            InkBanner(.success, title: "Import finished", message: "40 notebooks from Goodnotes.")
            InkBanner(.quiet, title: "Physics lab is open on your iPad", actionLabel: Text("Continue here"), action: {})
        }
    }
}

struct InkGalleryToasts: View {
    @State private var shows = false
    @State private var undone = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Button("Move 3 items to the trash") { shows = true }
                .buttonStyle(.inkSecondary)
                .accessibilityIdentifier("gallery.toast.show")
            Text("Undone \(undone)").font(.caption).accessibilityIdentifier("gallery.toast.undone")
            InkToast("Copied to the clipboard.").accessibilityIdentifier("gallery.toast.still")
        }
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
        .inkToast(isPresented: $shows, message: "Moved 3 items to the trash.", actionLabel: Text("Undo")) { undone += 1 }
    }
}

struct InkGalleryProgress: View {
    @State private var done = 12
    @State private var cancelled = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkProgress(Text("Importing from Goodnotes"), value: Double(done) / 40,
                        detail: Text("\(done) of 40 notebooks"),
                        actionLabel: Text("Cancel"), action: { cancelled = true })
                .disabled(cancelled)
                .accessibilityIdentifier("gallery.progress")
            HStack {
                Button("Next notebook") { done = min(done + 4, 40) }
                    .buttonStyle(.inkSecondary)
                    .accessibilityIdentifier("gallery.progress.next")
                Text(cancelled ? "Cancelled" : "Running").font(.caption).accessibilityIdentifier("gallery.progress.state")
            }
            InkProgress(Text("Exporting Physics"), value: 1, detail: Text("Done"))
        }
    }
}

struct InkGalleryStats: View {
    @State private var streak = 12

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s2) {
                InkStatTile(Text("Streak"), number: Text("\(streak) days")).accessibilityIdentifier("gallery.stat.streak")
                InkStatTile(Text("Due today"), number: Text(verbatim: "34"), isWarning: true).accessibilityIdentifier("gallery.stat.due")
            }
            HStack(spacing: Tokens.Spacing.s2) {
                InkStatTile(Text("Cards"), number: Text(verbatim: "1,204"), inSheet: true)
                InkStatTile(Text("Retention"), number: Text(verbatim: "91%"), inSheet: true)
            }
            Button("Study one more day") { streak += 1 }
                .buttonStyle(.inkSecondary)
                .accessibilityIdentifier("gallery.stat.more")
        }
    }
}

struct InkGallerySteps: View {
    @State private var current = 1

    var body: some View {
        let texts = ["Open Inkstead on the other device", "Point this camera at the code", "Check the words match on both screens"]
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkSteps(texts.enumerated().map { index, text in
                (Text(text), index < current ? .done : index == current ? .current : .todo)
            }, currentLabel: Text("Current step"), doneLabel: Text("Done"))
                .accessibilityIdentifier("gallery.steps")
            Button("Next step") { current = min(current + 1, texts.count) }
                .buttonStyle(.inkSecondary)
                .accessibilityIdentifier("gallery.steps.next")
        }
    }
}
