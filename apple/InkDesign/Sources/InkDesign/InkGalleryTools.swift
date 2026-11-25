// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The gallery's group 5 sections (Canvas tools), each with its own live state.

struct InkGallerySwatches: View {
    @State private var pen = "black"
    @State private var marker = "yellow"

    private let pens: [(String, String, Color)] = [
        ("black", "Black", Tokens.Ink.inkBlack), ("blue", "Blue", Tokens.Ink.inkBlue), ("red", "Red", Tokens.Ink.inkRed),
        ("white", "White", Tokens.Ink.inkWhite),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: 0) {
                ForEach(Array(pens.enumerated()), id: \.element.0) { index, item in
                    InkSwatch(item.2, name: Text(verbatim: item.1), isSelected: pen == item.0,
                              position: Text("\(index + 1) of \(pens.count)"), hint: Text("Pen color")) { pen = item.0 }
                }
                InkSwatch(Tokens.Ink.inkPurple, name: Text("Purple"), isSelected: false) {}.disabled(true)
            }
            HStack(spacing: 0) {
                InkSwatch(Tokens.Ink.hlYellow, name: Text("Yellow"), shape: .highlighter, isSelected: marker == "yellow") { marker = "yellow" }
                InkSwatch(Tokens.Ink.hlGreen, name: Text("Green"), shape: .highlighter, isSelected: marker == "green") { marker = "green" }
            }
            Text("Pen \(pen), marker \(marker)").font(.caption).accessibilityIdentifier("gallery.swatch.log")
        }
    }
}

struct InkGalleryWidths: View {
    @State private var pen = InkWidthSteps.defaultWidth(.ballpoint)
    @State private var width = 0.7
    @State private var more = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkWidthPicker(width: $pen, widths: InkWidthSteps.steps(.ballpoint), spoken: { String(format: "%.1f millimeters", $0) },
                           moreLabel: Text("More widths")) { more += 1 }
                .frame(width: 180)
                .accessibilityIdentifier("gallery.widthPicker")
            InkWidthSlider(Text("Width"), width: $width, pen: .fountain, ink: Tokens.Ink.inkBlue, spoken: { String(format: "%.1f millimeters", $0) })
                .accessibilityIdentifier("gallery.widthSlider")
            Text("Pen \(pen, format: .number.precision(.fractionLength(1))), more \(more), slider \(width, format: .number.precision(.fractionLength(1)))")
                .font(.caption).accessibilityIdentifier("gallery.width.log")
        }
    }
}

struct InkGalleryToolButtons: View {
    @State private var tool = "pen"
    @State private var finger = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s1) {
                Button { tool = "pen" } label: { Label("Pen", systemImage: "pencil.tip") }
                    .buttonStyle(.inkTool(ink: Tokens.Ink.inkBlue, isSelected: tool == "pen"))
                    .accessibilityIdentifier("gallery.tool.pen")
                Button { tool = "highlighter" } label: { Label("Highlighter", systemImage: "highlighter") }
                    .buttonStyle(.inkTool(ink: Tokens.Ink.hlYellow, isSelected: tool == "highlighter"))
                    .accessibilityIdentifier("gallery.tool.highlighter")
                Button { tool = "eraser" } label: { Label("Eraser", systemImage: "eraser") }
                    .buttonStyle(.inkTool(isSelected: tool == "eraser"))
                Button {} label: { Label("Lasso", systemImage: "lasso") }
                    .buttonStyle(.inkTool(isSelected: false)).disabled(true)
                Spacer()
                Toggle(isOn: $finger) { Label("Draw with finger", systemImage: "hand.draw") }
                    .toggleStyle(.inkToolToggle)
                    .accessibilityIdentifier("gallery.tool.finger")
            }
            Text("Tool \(tool), finger \(finger ? "on" : "off")").font(.caption).accessibilityIdentifier("gallery.tool.log")
        }
    }
}

struct InkGalleryQuickPalette: View {
    @State private var open = false
    @State private var picked = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Button("Squeeze") { open = true }.buttonStyle(.inkSecondary).accessibilityIdentifier("gallery.palette.open")
            Text("Picked \(picked)").font(.caption).accessibilityIdentifier("gallery.palette.log")
            Color.clear.frame(height: 220)
                .overlay {
                    if open {
                        InkQuickPalette([
                            InkPaletteItem("blue", label: Text("Blue fountain pen"), systemImage: "pencil.tip", ink: Tokens.Ink.inkBlue, isCurrent: true),
                            InkPaletteItem("red", label: Text("Red ballpoint"), systemImage: "pencil.tip", ink: Tokens.Ink.inkRed),
                            InkPaletteItem("yellow", label: Text("Yellow highlighter"), systemImage: "highlighter", ink: Tokens.Ink.hlYellow),
                            InkPaletteItem("eraser", label: Text("Eraser"), systemImage: "eraser"),
                            InkPaletteItem("lasso", label: Text("Lasso"), systemImage: "lasso"),
                            InkPaletteItem("undo", label: Text("Undo"), systemImage: "arrow.uturn.backward", isEnabled: false),
                        ], tip: CGPoint(x: 30, y: 110), label: Text("Quick palette"), onPick: { picked = $0; open = false },
                           onClose: { open = false })
                    }
                }
        }
    }
}
