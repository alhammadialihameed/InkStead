// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The gallery's group 8 sections (Recording and assistant), each with its own live state.

private let galleryLevels: [Double] = [0.3, 0.6, 0.9, 0.5, 0.7, 0.2, 0.8, 0.4, 0.6, 1, 0.5, 0.3, 0.7, 0.9, 0.4, 0.6]

struct InkGalleryRecordingBar: View {
    @State private var paused = false
    @State private var open = false
    @State private var marks: [Double] = [0.3]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkRecordingCapsule(time: Text(verbatim: "12:48"), isPaused: paused, isOpen: open, pausedLabel: Text("Paused"),
                                spoken: Text(paused ? "Paused, 12 minutes 48 seconds" : "Recording, 12 minutes 48 seconds"),
                                hint: Text("Opens the recording controls")) { open.toggle() }
                .accessibilityIdentifier("gallery.recording.capsule")
            if open {
                InkRecordingCard(time: Text(verbatim: "12:48"), timelineLabel: Text("Timeline so far"), recorded: 0.7,
                                 marks: marks, live: Text("The period depends on"), tentative: Text("the length")) {
                    InkRecordingButton(systemImage: "flag", label: Text("Mark moment")) { marks.append(0.6) }
                        .disabled(paused)
                        .accessibilityIdentifier("gallery.recording.mark")
                    InkRecordingButton(systemImage: paused ? "play.fill" : "pause.fill", label: Text(paused ? "Resume" : "Pause")) {
                        paused.toggle()
                    }
                    .accessibilityIdentifier("gallery.recording.pause")
                    InkRecordingButton(systemImage: "stop.fill", label: Text("Stop recording"), isStop: true) { open = false }
                        .accessibilityIdentifier("gallery.recording.stop")
                }
            }
            Text("Recording \(paused ? "paused" : "on"), card \(open ? "open" : "closed"), marks \(marks.count)")
                .font(.caption).accessibilityIdentifier("gallery.recording.log")
        }
    }
}

struct InkGalleryAudioPlayer: View {
    @State private var playing = false
    @State private var share = 0.3
    @State private var speed = 1.0
    @State private var skips = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkAudioPlayer(
                title: Text(verbatim: "Lecture 4"), isPlaying: playing, levels: galleryLevels, share: share, marks: [0.25, 0.7],
                time: Text(verbatim: "14:02 / 48:10"), speed: Text(verbatim: "\(speed.formatted())×"),
                position: Text("\(Int(share * 100)) percent"), positionLabel: Text("Position"), skipSeconds: 15,
                labels: .init(play: Text("Play"), pause: Text("Pause"), back: Text("Back 15 seconds"),
                              forward: Text("Forward 15 seconds"), speed: Text("Speed")),
                onPlay: { playing.toggle() },
                onSkip: { back in
                    skips += 1
                    share = min(1, max(0, share + (back ? -0.05 : 0.05)))
                },
                onSpeed: { speed = speed >= 2 ? 1 : speed + 0.5 }
            )
            .accessibilityIdentifier("gallery.player")
            HStack(spacing: 0) {
                InkSkipButton(isBack: true, seconds: 10, label: Text("Back 10 seconds")) { skips += 1 }
                InkSkipButton(isBack: false, seconds: 20, label: Text("Forward 20 seconds")) { skips += 1 }
                InkPlayButton(isPlaying: false, playLabel: Text("Play"), pauseLabel: Text("Pause")) {}.disabled(true)
            }
            Text("Player \(playing ? "playing" : "paused"), skips \(skips), speed \(speed.formatted())")
                .font(.caption).accessibilityIdentifier("gallery.player.log")
        }
    }
}

struct InkGalleryTranscript: View {
    @State private var current = 1
    @State private var edit = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkTranscriptPassage(speaker: Text(verbatim: "Ali"), time: Text(verbatim: "4:02"), text: "Let's time ten swings.",
                                 isCurrent: current == 0, spoken: Text("Ali, 4 minutes 2 seconds. Let's time ten swings.")) { current = 0 }
                .accessibilityIdentifier("gallery.transcript.0")
            InkTranscriptPassage(speaker: Text(verbatim: "Sam"), time: Text(verbatim: "4:10"),
                                 text: "The period does not depend on the mass.", mark: 2, isCurrent: current == 1, word: (11, 15),
                                 spoken: Text("Sam, 4 minutes 10 seconds. The period does not depend on the mass." + (current == 1 ? " Playing." : ""))) {
                current = 1
            }
            .accessibilityIdentifier("gallery.transcript.1")
            .accessibilityAction(named: Text("Edit cue")) { edit += 1 }
            InkTranscribingCard(text: Text("Still transcribing, 40 % ready"), detail: Text("The rest appears as it is made."),
                                fraction: 0.4, actionLabel: Text("Stop transcribing")) {}
            Text("Playing passage \(current), edits \(edit)").font(.caption).accessibilityIdentifier("gallery.transcript.log")
        }
    }
}

struct InkGalleryMessages: View {
    @State private var opened = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkMessageBubble(text: Text("What does the period depend on?"), isMine: true,
                             spoken: Text("You: What does the period depend on?")) { EmptyView() }
            InkMessageBubble(text: Text("Only on the length and on g."), isMine: false, meta: Text("Answered on this device, 10:42"),
                             spoken: Text("Answer: Only on the length, source 1, and on g, source 2.")) {
                HStack(spacing: 0) {
                    InkSourceNumber(1, label: Text("Source 1, Lab 4, page 2")) { opened = 1 }
                        .accessibilityIdentifier("gallery.message.source1")
                    InkSourceNumber(2, label: Text("Source 2, Lecture 4, 4 minutes 10 seconds")) { opened = 2 }
                }
            }
            InkMessageBubble(text: Text("g is about 9.81 m/s² here."), isMine: false, meta: Text("Your server, 10:43"),
                             badge: Text("Leaves this device"), spoken: Text("Answer: g is about 9.81 meters per second squared. Leaves this device.")) {
                EmptyView()
            }
            Text("Opened source \(opened)").font(.caption).accessibilityIdentifier("gallery.message.log")
        }
    }
}

struct InkGalleryRecognition: View {
    @State private var picked: Int?
    @State private var done = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkRecognitionCard(title: Text("Recognized text"),
                               text: picked == nil ? "The period depends on the lenght of the string." : "The period depends on the length of the string.",
                               unsure: picked == nil ? (26, 32) : nil, hint: picked == nil ? Text("Not sure about one word.") : nil,
                               alternatives: ["length", "light", "lent"], picked: picked,
                               insertLabel: Text("Insert into note"), copyLabel: Text("Copy"),
                               onPick: { picked = $0 }, onInsert: { done = "inserted" }, onCopy: { done = "copied" })
                .accessibilityIdentifier("gallery.recognition")
            InkRecognitionCard(title: Text("Recognized text"), text: "No handwriting in the selection.", insertLabel: Text("Insert into note"),
                               copyLabel: Text("Copy"), found: false, onPick: { _ in }, onInsert: {}, onCopy: {})
            Text("Picked \(picked.map { "\($0)" } ?? "none"), \(done)").font(.caption).accessibilityIdentifier("gallery.recognition.log")
        }
    }
}

struct InkGalleryAskCard: View {
    @State private var question = ""
    @State private var answer = ""
    @State private var placed = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkAskCard(title: Text("Ask about this"), suggestions: ["Explain this step", "Check my answer", "Make a flashcard"],
                       question: $question, placeholder: Text("Ask about the selection"), sendLabel: Text("Send"),
                       reads: Text("Reads the recognized text and maths, on this device."), answer: answer,
                       source: answer.isEmpty ? nil : Text("From the selection on page 2"), primaryLabel: Text("Put on page"),
                       onSuggestion: { question = $0 }, onSend: { answer = "The step divides both sides by g." },
                       onPrimary: { placed = true }, isModal: false)
                .accessibilityIdentifier("gallery.ask")
            Text("Answer \(answer.isEmpty ? "none" : "shown"), placed \(placed ? "yes" : "no")")
                .font(.caption).accessibilityIdentifier("gallery.ask.log")
        }
    }
}

struct InkGalleryNoteViews: View {
    @State private var tab = 0
    @State private var done = false
    @State private var updated = 0

    private let tabs = ["Key points", "Action items", "Cornell", "Mind map"]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Spacing.s1) {
                    ForEach(Array(tabs.enumerated()), id: \.offset) { i, name in
                        InkViewTab(Text(verbatim: name), isSelected: tab == i, position: Text("\(i + 1) of \(tabs.count)")) { tab = i }
                            .accessibilityIdentifier("gallery.views.tab\(i)")
                    }
                }
            }
            InkViewActionItem(Text("Bring the stopwatch"), isDone: done, state: Text(done ? "done" : "not done")) { done.toggle() }
                .accessibilityIdentifier("gallery.views.item")
            InkViewStaleNotice(Text("The notes changed."), actionLabel: Text("Update")) { updated += 1 }
            HStack(spacing: 0) {
                Text("The period depends only on the length.")
                InkSourceNumber(1, label: Text("Source 1, link"), place: .view) {}
            }
            Text("Tab \(tab), item \(done ? "done" : "open"), updated \(updated)").font(.caption)
                .accessibilityIdentifier("gallery.views.log")
        }
    }
}
