// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The gallery's group 6 batch B sections (Notes and reading: bases, reading and presenting), each with its own state.

private var galleryHighlights: [InkHighlightColor] {
    [
        InkHighlightColor("yellow", name: Text("Yellow"), color: Tokens.Ink.hlYellow),
        InkHighlightColor("green", name: Text("Green"), color: Tokens.Ink.hlGreen),
        InkHighlightColor("pink", name: Text("Pink"), color: Tokens.Ink.hlPink),
        InkHighlightColor("blue", name: Text("Blue"), color: Tokens.Ink.hlBlue),
    ]
}

struct InkGalleryTableView: View {
    @State private var ascending = true
    @State private var selected = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Tokens.Spacing.s3) {
                InkTableHeader(Text("Name")) {}
                InkTableHeader(Text("Status")) {}
                InkTableHeader(Text("Due"), order: ascending ? .ascending : .descending,
                               sortedLabel: Text(ascending ? "Sorted ascending" : "Sorted descending")) { ascending.toggle() }
                    .accessibilityIdentifier("gallery.table.due")
            }
            ForEach(0..<3, id: \.self) { i in
                InkTableRow([Text(verbatim: ["Pendulum", "Springs", "Optics"][i]), Text(verbatim: ["In progress", "Done", "To do"][i]),
                             Text(verbatim: ["14 Nov", "2 Nov", "28 Nov"][i])], isSelected: selected == i) { selected = i }
                    .accessibilityIdentifier("gallery.table.row\(i)")
            }
            Text("Sorted \(ascending ? "up" : "down"), row \(selected)").font(.caption).accessibilityIdentifier("gallery.table.log")
        }
    }
}

struct InkGalleryKanban: View {
    @State private var column = "To do"
    @State private var lifted = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkKanbanHeader(systemImage: "circle", title: Text(verbatim: column), count: 1)
            InkKanbanCard(Text("Exam summary"), meta: Text("Due Friday"), isLifted: lifted,
                          moves: [InkKanbanMove(Text("Move to In progress")) { column = "In progress" },
                                  InkKanbanMove(Text("Move to Done")) { column = "Done" }]) { lifted.toggle() }
                .accessibilityIdentifier("gallery.kanban.card")
            if lifted { InkKanbanDropPlace(Text("Drop in In progress: Status becomes In progress")) }
            Text("Card in \(column), \(lifted ? "lifted" : "resting")").font(.caption).accessibilityIdentifier("gallery.kanban.log")
        }
    }
}

struct InkGalleryPresenter: View {
    @State private var slide = 4
    @State private var pen = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkPresenterBar(slide: Text(verbatim: "\(slide) / 12"), label: Text("Presenter controls")) {
                InkPresenterButton(systemImage: "chevron.backward", label: Text("Previous slide")) { slide = max(1, slide - 1) }
                InkPresenterButton(systemImage: "chevron.forward", label: Text("Next slide")) { slide = min(12, slide + 1) }
                InkPresenterButton(systemImage: "pencil.tip", label: Text("Pen"), isOn: pen) { pen.toggle() }
                    .accessibilityIdentifier("gallery.presenter.pen")
                InkPresenterButton(systemImage: "xmark", label: Text("End"), isEnd: true) {}
            }
            Text("Slide \(slide), pen \(pen ? "on" : "off")").font(.caption).accessibilityIdentifier("gallery.presenter.log")
        }
    }
}

struct InkGallerySelectionMenu: View {
    @State private var done = "none"
    @State private var more = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkSelectionMenu(label: Text("Selection actions"), colors: galleryHighlights,
                             colorLabel: { Text("\($0.name) highlight") },
                             actions: [InkSelectionAction("copy", label: Text("Copy"), systemImage: "doc.on.doc") { done = "copied" },
                                       InkSelectionAction("note", label: Text("Add note"), systemImage: "text.bubble") { done = "note" }],
                             moreLabel: Text("More"), isMoreOpen: more, onColor: { done = $0 }, onMore: { more.toggle() })
            Text("Done \(done), more \(more ? "open" : "closed")").font(.caption).accessibilityIdentifier("gallery.selection.log")
        }
    }
}

struct InkGalleryHighlightColors: View {
    @State private var color = "yellow"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkHighlightColors(label: Text("Color"), colors: galleryHighlights, selected: color) { color = $0 }
            Text("Color \(color)").font(.caption).accessibilityIdentifier("gallery.highlight.log")
        }
    }
}

struct InkGalleryExtraMargin: View {
    @State private var share = 0.4

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(.white).frame(width: 80, height: 120).accessibilityHidden(true)
            InkMarginPaper().frame(width: 80 * share * 2.5, height: 120)
            InkMarginHandle(label: Text("Extra margin"), value: Text("\(Int((share * 100).rounded())) percent of the page")) { wider in
                share = InkMarginWidth.step(share, up: wider)
            }
            .accessibilityIdentifier("gallery.margin")
        }
    }
}

struct InkGalleryExcerpt: View {
    @State private var opened = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkExcerpt(clipping: Image(systemName: "text.alignleft"), source: Text("Mechanics, page 112"),
                       spoken: Text("Excerpt, image: For small angles the period does not depend on the amplitude. From Mechanics, page 112")) {
                opened += 1
            }
            .frame(width: 220)
            .accessibilityIdentifier("gallery.excerpt")
            InkExcerpt(clipping: Image(systemName: "text.alignleft"), source: Text("Mechanics, page 112, source not found"), isMissing: true,
                       spoken: Text("Mechanics, page 112, source not found")) {}
                .frame(width: 220)
            Text("Opened \(opened)").font(.caption).accessibilityIdentifier("gallery.excerpt.log")
        }
    }
}

struct InkGalleryFormFields: View {
    @State private var name = "Sam de Vries"
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            TextField("Name", text: $name).focused($focused).padding(4).frame(width: 200)
                .overlay(InkFormFieldFrame(isFocused: focused))
            Color.clear.frame(width: 200, height: 28).overlay(InkFormFieldFrame(isSignature: true))
        }
    }
}

struct InkGalleryReaderSettings: View {
    @State private var page = 1
    @State private var face = 0

    private let pages: [(String, Color, Color)] = [("White", .white, Tokens.Ink.inkBlack), ("Sepia", Color(red: 0.96, green: 0.92, blue: 0.84), Tokens.Ink.inkBlack),
                                                   ("Night", Tokens.Ink.inkBlack, .white)]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                ForEach(Array(pages.enumerated()), id: \.offset) { i, p in
                    InkPageColorOption(page: p.1, ink: p.2, label: Text("\(Text(verbatim: p.0)), page color"), isChosen: page == i) { page = i }
                }
            }
            HStack {
                InkReaderOption(Text(verbatim: "Literata"), isChosen: face == 0) { face = 0 }
                InkReaderOption(Text("System"), isChosen: face == 1) { face = 1 }
                InkReaderOption(Text("Two columns"), isChosen: false) {}.disabled(true)
            }
            Text("Page \(page), face \(face)").font(.caption).accessibilityIdentifier("gallery.reader.log")
        }
    }
}

struct InkGalleryLookUp: View {
    @State private var done = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkLookUpCard(word: Text(verbatim: "angular frequency"), meta: Text("Noun, physics"),
                          text: Text("How fast something turns, in radians per second."),
                          actions: [InkLookUpAction("book", label: Text("Search this book"), detail: Text("6 results")) { done = "book" },
                                    InkLookUpAction("web", label: Text("Search the web"), detail: Text("You're offline"), isAvailable: false) {}],
                          closeLabel: Text("Close")) { done = "closed" }
            Text("Look up \(done)").font(.caption).accessibilityIdentifier("gallery.lookup.log")
        }
    }
}
