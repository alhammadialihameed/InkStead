// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The gallery's group 6 sections (Notes and reading), each with its own live state.

struct InkGalleryEditorBlocks: View {
    @State private var tipOpen = true
    @State private var done = false
    @State private var copied = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkCallout(.tip, title: Text("Tip"), content: Text("Measure each length three times."), open: $tipOpen, foldable: true)
                .accessibilityIdentifier("gallery.blocks.tip")
            InkCallout(.warning, title: Text("Warning"), content: Text("The string must not stretch."))
            InkQuoteBlock(Text("Every pendulum has its own rhythm."))
            InkTaskBlock(Text("Plot T² against L"), done: $done).accessibilityIdentifier("gallery.blocks.task")
            InkCodeBlock(language: "python", code: "import math\nT = 2 * math.pi * math.sqrt(L / g)", copyLabel: Text("Copy")) { copied += 1 }
            InkEmbedBlock(Text(verbatim: "Lab 3: springs"), actionLabel: Text("Edit here"), action: {}) {
                Text("k = 12 N/m").font(.subheadline)
            }
            Text("Done \(done ? "yes" : "no"), copied \(copied), tip \(tipOpen ? "open" : "folded")").font(.caption)
                .accessibilityIdentifier("gallery.blocks.log")
        }
    }
}

struct InkGalleryFormatBar: View {
    @State private var bold = false
    @State private var italic = true
    @State private var headings = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkFormatBar(Text("Format")) {
                Button { headings += 1 } label: { Label("Heading", systemImage: "textformat.size") }
                    .buttonStyle(InkFormatToolButtonStyle())
                Toggle(isOn: $bold) { Label("Bold", systemImage: "bold") }.toggleStyle(.inkFormatTool)
                    .accessibilityIdentifier("gallery.format.bold")
                Toggle(isOn: $italic) { Label("Italic", systemImage: "italic") }.toggleStyle(.inkFormatTool)
                InkFormatSeparator()
                Button {} label: { Label("Link", systemImage: "link") }.buttonStyle(InkFormatToolButtonStyle())
                Button {} label: { Label("Code block", systemImage: "chevron.left.forwardslash.chevron.right") }
                    .buttonStyle(InkFormatToolButtonStyle()).disabled(true)
            }
            Text("Bold \(bold ? "on" : "off"), headings \(headings)").font(.caption).accessibilityIdentifier("gallery.format.log")
        }
    }
}

struct InkGalleryLinkSuggestions: View {
    @State private var linked = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkLinkSuggestions([
                InkLinkSuggestion("pendulum", name: "Pendulum", folder: "Physics"),
                InkLinkSuggestion("penicillin", name: "Penicillin", folder: "Biology"),
                InkLinkSuggestion("pendulum#method", name: "Method", folder: "Pendulum", level: 1),
            ], typed: "pen", ready: 0, createLabel: Text("Create note pen"), onChoose: { linked = $0 }, onCreate: { linked = "new" })
            Text("Linked \(linked)").font(.caption).accessibilityIdentifier("gallery.links.log")
        }
    }
}

struct InkGalleryBacklinks: View {
    @State private var log = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkBacklinksHeader(Text("Backlinks, 2"), progress: (Text("Building index, 43 %"), 0.43))
            InkMentionCard(Text(verbatim: "Lab 5: damping"), snippet: "We repeat the method from Pendulum with a shorter string.",
                           link: "Pendulum", onOpen: { log = "opened" })
            InkMentionCard(Text(verbatim: "Lecture 4"), snippet: "The pendulum swings slower when the string is longer.",
                           link: "pendulum", linkLabel: Text("Link"), onOpen: { log = "lecture" }, onLink: { log = "linked" })
            Text("Backlinks \(log)").font(.caption).accessibilityIdentifier("gallery.backlinks.log")
        }
    }
}

struct InkGalleryNoteInfo: View {
    @State private var type = "date"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkPropertyRow(Text("Tags"), systemImage: "tag") { InkPropertyTags(["physics", "lab"]) }
            InkPropertyRow(Text("Due"), systemImage: "calendar") { Text("Friday 14 November") }
            InkPropertyTypeRow(Text("Text"), holds: Text("words"), isSelected: type == "text") { type = "text" }
            InkPropertyTypeRow(Text("Date"), holds: Text("a day"), isSelected: type == "date") { type = "date" }
            Text("Type \(type)").font(.caption).accessibilityIdentifier("gallery.noteInfo.log")
        }
    }
}

struct InkGalleryLocalGraph: View {
    @State private var chosen: String?

    var body: some View {
        let nodes = [
            InkGraphNode("pendulum", name: "Pendulum", kind: .note, links: 4, place: CGPoint(x: 0.5, y: 0.45)),
            InkGraphNode("lab3", name: "Lab 3: springs", kind: .note, links: 2, place: CGPoint(x: 0.2, y: 0.2)),
            InkGraphNode("page", name: "Page 12", kind: .handwriting, links: 1, place: CGPoint(x: 0.8, y: 0.25)),
            InkGraphNode("pdf", name: "Lecture 4.pdf", kind: .file, links: 1, place: CGPoint(x: 0.75, y: 0.8), available: false),
        ]
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkLocalGraph(nodes: nodes, edges: [("pendulum", "lab3"), ("pendulum", "page"), ("pendulum", "pdf")], current: "pendulum",
                          selection: $chosen) { node in Text(verbatim: "\(node.name), \(node.kind.rawValue), \(node.links) links") }
                .frame(height: 200)
            InkGraphLegend([(.note, Text("Note")), (.handwriting, Text("Handwriting")), (.file, Text("File"))])
            if let chosen, let node = nodes.first(where: { $0.id == chosen }) {
                InkGraphCard(Text(verbatim: node.name), meta: Text("\(node.links) links"), openLabel: Text("Open")) {}
                    .disabled(!node.available)
            }
            Text("Chosen \(chosen ?? "none")").font(.caption).accessibilityIdentifier("gallery.graph.log")
        }
    }
}
