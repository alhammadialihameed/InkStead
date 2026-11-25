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

struct InkGalleryContextBars: View {
    @State private var shows = true
    @State private var recognized = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            VStack(spacing: 0) {
                Color.clear.frame(height: 80).overlay { Text("Page 3") }
            }
            .frame(maxWidth: .infinity)
            .inkContextBar(shows ? InkContextBar(systemImage: "doc.viewfinder", message: "This looks like a scan. Recognize text?", actions: [
                InkContextAction("notNow", Text("Not now")) { shows = false },
                InkContextAction("recognize", Text("Recognize"), isMain: true) { recognized += 1 },
            ]) : nil)
            .accessibilityIdentifier("gallery.contextBar")
            Text("Recognized \(recognized)").font(.caption).accessibilityIdentifier("gallery.contextBar.recognized")
            if !shows {
                Button("Show the bar again") { shows = true }.buttonStyle(.inkSecondary).accessibilityIdentifier("gallery.contextBar.again")
            }
            InkContextBar(systemImage: "eye", message: "Read-only. Shared by Sara.")
        }
    }
}

struct InkGalleryEmptyStates: View {
    @State private var made = 0

    var body: some View {
        VStack(spacing: Tokens.Spacing.s4) {
            InkEmptyState(Text("No notebooks yet"), message: Text("Make a notebook, or bring your notes over from another app.")) {
                Button("New notebook") { made += 1 }.buttonStyle(.inkEmptyPrimary).accessibilityIdentifier("gallery.empty.new")
                Button("Import") {}.buttonStyle(.inkEmptyQuiet)
            }
            Text("Made \(made)").font(.caption).accessibilityIdentifier("gallery.empty.made")
            InkEmptyState(Text("No results"), message: Text("Try other words, or search in handwriting."))
        }
    }
}

struct InkGalleryReminders: View {
    @State private var shows = true
    @State private var log = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Color.clear.frame(height: 190)
                .inkReminderCard(shows ? InkReminderCard(
                    when: "Today 16:00", task: "Hand in the lab report", source: "Week plan, line 12", reminderWord: "Reminder",
                    doneLabel: Text("Done"), laterLabel: Text("Later"),
                    onOpen: { log = "opened" }, onDone: { log = "done"; shows = false }, onDismiss: { log = "dismissed"; shows = false }
                ) {
                    Button("In an hour") { log = "later"; shows = false }
                    Button("This evening") { log = "later"; shows = false }
                } : nil)
            Text("Reminder \(log)").font(.caption).accessibilityIdentifier("gallery.reminder.log")
            if !shows {
                Button("Ring again") { shows = true }.buttonStyle(.inkSecondary).accessibilityIdentifier("gallery.reminder.again")
            }
        }
    }
}

struct InkGallerySyncStatus: View {
    @State private var opened = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkSyncStatus(.synced, title: Text("Sync"), label: Text("Synced"), detail: Text("Up to date")) { opened += 1 }
                .accessibilityIdentifier("gallery.sync.synced")
            InkSyncStatus(.syncing, title: Text("Sync"), label: Text("Syncing"), detail: Text("12 changes")) { opened += 1 }
            InkSyncStatus(.offline, title: Text("Sync"), label: Text("Offline"), detail: Text("Changes are saved here")) { opened += 1 }
            InkSyncStatus(.attention, title: Text("Sync"), label: Text("Needs attention"), detail: Text("Sync stopped a day ago")) { opened += 1 }
                .accessibilityIdentifier("gallery.sync.attention")
            InkSyncStatus(.indexing(0.26), title: Text("Sync"), label: Text("Indexing"), detail: Text("Physics, 1,204 files")) { opened += 1 }
                .accessibilityIdentifier("gallery.sync.indexing")
            HStack {
                InkSyncStatus(.synced, title: Text("Sync"), label: Text("Synced"), compact: true) { opened += 1 }
                InkSyncStatus(.offline, title: Text("Sync"), label: Text("Offline"), compact: true) { opened += 1 }.disabled(true)
            }
            Text("Opened \(opened)").font(.caption).accessibilityIdentifier("gallery.sync.opened")
        }
    }
}

struct InkGalleryTips: View {
    @State private var shows = true
    @State private var log = "none"
    @State private var waiting = 2

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                Image(systemName: "eraser").font(.title2).frame(width: 44, height: 44)
                    .accessibilityLabel(Text("Eraser"))
                    .inkTip(shows ? InkTip(Text("Tip"), message: Text("Tap with two fingers to undo."), gotItLabel: Text("Got it"),
                                           turnOffLabel: Text("Turn off tips"), closeLabel: Text("Close"),
                                           onGotIt: { log = "got it"; shows = false }, onTurnOff: { log = "off"; shows = false },
                                           onClose: { log = "closed"; shows = false }) : nil)
                Spacer()
            }
            Color.clear.frame(height: 180)
            Text("Tip \(log)").font(.caption).accessibilityIdentifier("gallery.tip.log")
            InkTipPill(Text("\(waiting) tips")) { waiting = max(waiting - 1, 0); shows = true }
                .accessibilityIdentifier("gallery.tip.pill")
        }
    }
}

struct InkGalleryConsent: View {
    @State private var asks = false
    @State private var removeModel = true
    @State private var answer = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Button("Record while you write") { asks = true }.buttonStyle(.inkSecondary).accessibilityIdentifier("gallery.consent.open")
            Text("Answer \(answer)").font(.caption).accessibilityIdentifier("gallery.consent.answer")
        }
        .inkConsentSheet(isPresented: $asks) {
            InkConsentSheet(
                Text("Record while you write"),
                points: [
                    InkConsentPoint(0, systemImage: "mic", Text("The microphone records while this notebook is open.")),
                    InkConsentPoint(1, systemImage: "iphone", Text("The recording stays on this device.")),
                    InkConsentPoint(2, systemImage: "hand.tap", Text("Tap a word later to hear that moment.")),
                ],
                smallPrint: Text("You can turn this off in Settings, Audio."),
                tick: (Text("Also remove the model, to free space"), $removeModel),
                actionLabel: Text("Record"), notNowLabel: Text("Not now"),
                onAction: { answer = "record"; asks = false }, onNotNow: { answer = "not now"; asks = false }
            )
        }
    }
}
