// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The gallery's group 6 batch C sections (Notes and reading: PDF and book reading), each with its own state.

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
