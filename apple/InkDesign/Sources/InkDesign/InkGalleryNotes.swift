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

struct InkGalleryTableView: View {
    @State private var selected = "pendulum"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkBaseHeader(Text("Lab reports"), openLabel: Text("Open"), onOpen: {})
            ForEach([("pendulum", "Pendulum", "In progress · 14 Nov"), ("springs", "Springs", "Done · 2 Nov")], id: \.0) { row in
                Button { selected = row.0 } label: {
                    HStack { Text(verbatim: row.1); Spacer(); Text(verbatim: row.2).font(.footnote) }
                        .padding(.horizontal, Tokens.Spacing.s2).frame(minHeight: Tokens.Size.hitTarget)
                        .background(InkBaseRowBackground(isSelected: selected == row.0))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected == row.0 ? .isSelected : [])
                .accessibilityIdentifier("gallery.table.\(row.0)")
            }
            InkBaseTasksBar(Text("3 of 5 tasks done"), done: 3, total: 5)
            InkBaseCard(Text(verbatim: "Pendulum"), lines: Text("T = 2π√(L/g), measured three times."), properties: [Text("In progress"), Text("14 Nov")]) {}
        }
    }
}

struct InkGalleryKanban: View {
    @State private var status = "todo"
    @State private var made = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                    InkKanbanColumn(Text("To do"), systemImage: "circle", count: Text(verbatim: status == "todo" ? "1" : "0"),
                                    newLabel: Text("New"), onNew: { made += 1 }) {
                        if status == "todo" {
                            InkKanbanCard(Text("Exam summary"), meta: Text("physics · Fri"), moves: [(Text("Move to In progress"), { status = "doing" })]) {}
                        }
                    }
                    InkKanbanColumn(Text("In progress"), systemImage: "circle.lefthalf.filled", count: Text(verbatim: status == "doing" ? "1" : "0"),
                                    dropNote: status == "todo" ? Text("Status becomes In progress") : nil, newLabel: Text("New"), onNew: {}) {
                        if status == "doing" {
                            InkKanbanCard(Text("Exam summary"), meta: Text("physics · Fri"), lifted: true, moves: [(Text("Move to To do"), { status = "todo" })]) {}
                        }
                    }
                }
            }
            InkKanbanDots(count: 2, current: status == "todo" ? 0 : 1)
            Text("Status \(status), new \(made)").font(.caption).accessibilityIdentifier("gallery.kanban.log")
        }
    }
}

struct InkGalleryPresenter: View {
    @State private var slide = 4
    @State private var pen = false
    @State private var laser = false
    @State private var ended = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkPresenterBar(Text("Presenter controls"), number: Text("\(slide) of 12"), pen: $pen, laser: $laser,
                            labels: .init(previous: Text("Previous slide"), next: Text("Next slide"), pen: Text("Pen"), laser: Text("Laser"),
                                          export: Text("Export as PDF"), end: Text("End")),
                            canGoBack: slide > 1, canGoOn: slide < 12,
                            onPrevious: { slide -= 1 }, onNext: { slide += 1 }, onExport: {}, onEnd: { ended = true })
            Text("Slide \(slide), pen \(pen ? "on" : "off"), ended \(ended ? "yes" : "no")").font(.caption).accessibilityIdentifier("gallery.presenter.log")
        }
    }
}

private let galleryHighlights = [
    InkHighlightColor("Yellow", color: Tokens.Ink.hlYellow), InkHighlightColor("Green", color: Tokens.Ink.hlGreen),
    InkHighlightColor("Pink", color: Tokens.Ink.hlPink), InkHighlightColor("Blue", color: Tokens.Ink.hlBlue),
    InkHighlightColor("Orange", color: Tokens.Ink.inkOrange),
]

struct InkGallerySelectionMenu: View {
    @State private var log = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkSelectionMenu(Text("Selection actions"), colors: galleryHighlights, colorWord: { Text("\($0) highlight") },
                             actions: [
                                 InkSelectionAction("copy", label: Text("Copy"), systemImage: "doc.on.doc") { log = "copy" },
                                 InkSelectionAction("note", label: Text("Add note"), systemImage: "note.text") { log = "note" },
                                 InkSelectionAction("lookup", label: Text("Look up"), systemImage: "character.book.closed") { log = "look up" },
                                 InkSelectionAction("clip", label: Text("Clip to note"), systemImage: "paperclip") { log = "clip" },
                                 InkSelectionAction("card", label: Text("Flashcard"), systemImage: "rectangle.on.rectangle") { log = "card" },
                             ], moreLabel: Text("More"), onColor: { log = $0 }) {
                Button("Underline") { log = "underline" }
                Button("Search the book") { log = "search" }
            }
            Text("Selection \(log)").font(.caption).accessibilityIdentifier("gallery.selection.log")
        }
    }
}

struct InkGalleryHighlightColors: View {
    @State private var chosen = "Yellow"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(galleryHighlights.enumerated()), id: \.element.id) { index, color in
                InkHighlightColorRow(color, isSelected: chosen == color.name, position: Text("\(index + 1) of \(galleryHighlights.count)")) {
                    chosen = color.name
                }
            }
            InkHighlightColorRow(galleryHighlights[0], style: .line, isSelected: false, position: Text("1 of 1")) {}.disabled(true)
                .accessibilityIdentifier("gallery.highlight.line")
        }
    }
}
