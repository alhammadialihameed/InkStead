// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The gallery's group 10 sections (System): the insides we give WidgetKit, ActivityKit and the control, drawn as the
// system would hold them. In the app they live in the widget extension.

struct InkGalleryWidgets: View {
    @Environment(\.inkColors) private var colors
    @State private var opened = "none"

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            VStack(spacing: Tokens.Spacing.s2) {
                InkWidgetTitle(Text("Quick note"), systemImage: "square.and.pencil")
                Button { opened = "write" } label: { Label("Write", systemImage: "pencil.tip") }
                    .buttonStyle(InkWidgetButtonStyle(isMain: true))
                    .accessibilityIdentifier("gallery.widget.write")
                Button { opened = "type" } label: { Label("Type", systemImage: "keyboard") }
                    .buttonStyle(InkWidgetButtonStyle(isMain: false))
            }
            .padding(Tokens.Spacing.s3)
            .frame(width: 158, height: 158)
            .background(shape.fill(InkWidget.fill(colors)))
            VStack(alignment: .leading, spacing: 6) {
                InkWidgetTitle(Text("Today"), systemImage: "calendar")
                InkWidgetLine("Hand in lab report", overdue: Text("Overdue"))
                InkWidgetLine("Revise cell biology flashcards")
                InkWidgetLine("Group meeting", isEvent: true, time: "14:00")
                Spacer(minLength: 0)
            }
            .padding(Tokens.Spacing.s3)
            .frame(width: 158, height: 158)
            .background(shape.fill(InkWidget.fill(colors)))
        }
        .overlay(alignment: .bottomLeading) {
            Text("Opened \(opened)").font(.caption).accessibilityIdentifier("gallery.widget.log").offset(y: 20)
        }
        .padding(.bottom, Tokens.Spacing.s6)
    }
}

struct InkGalleryActivity: View {
    @Environment(\.inkColors) private var colors
    @State private var paused = false
    @State private var ended = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            if !ended {
                InkActivityView(kind: paused ? .paused : .focus, title: Text(paused ? "Paused" : "Focus"),
                                line: Text("Biology, Block 2 of 4"), progress: 0.4) {
                    Text(verbatim: "18:42")
                } buttons: {
                    Button(paused ? "Resume" : "Pause") { paused.toggle() }
                        .buttonStyle(InkActivityButtonStyle())
                        .accessibilityIdentifier("gallery.activity.pause")
                    Button("Leave focus") { ended = true }
                        .buttonStyle(InkActivityButtonStyle())
                }
                .background(shape.fill(InkActivity.fill(colors)))
            }
            InkActivityView(kind: .recording, title: Text("Recording"), line: Text("Physics lab")) {
                Text(verbatim: "4:12")
            } buttons: {
                Button("Stop") {}.buttonStyle(InkActivityButtonStyle())
            }
            .background(shape.fill(InkActivity.fill(colors)))
            Text("Timer \(ended ? "ended" : paused ? "paused" : "running")").font(.caption).accessibilityIdentifier("gallery.activity.log")
        }
    }
}

struct InkGalleryControl: View {
    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            InkControlTile(title: Text("Quick note"), subtitle: Text(verbatim: "Inkstead"))
                .accessibilityIdentifier("gallery.control")
            InkControlTile(title: Text("Quick note"), subtitle: Text(verbatim: "Inkstead"), isActive: true)
        }
    }
}
