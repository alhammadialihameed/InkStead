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

struct InkGalleryTray: View {
    @State private var pen = InkPen.ballpoint
    @State private var lasso = false
    @State private var ink = "black"
    @State private var log = "none"

    private let inks: [(String, String, Color)] = [("black", "Black", Tokens.Ink.inkBlack), ("blue", "Blue", Tokens.Ink.inkBlue), ("red", "Red", Tokens.Ink.inkRed)]

    var body: some View {
        let color = inks.first { $0.0 == ink }?.2 ?? Tokens.Ink.inkBlack
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkToolTray(Text("Tools")) {
                ForEach([(InkPen.ballpoint, "Ballpoint pen"), (.fountain, "Fountain pen"), (.pencil, "Pencil"), (.highlighter, "Highlighter"), (.eraser, "Eraser")], id: \.0) { item in
                    InkTrayPen(item.0, ink: item.0 == .highlighter ? Tokens.Ink.hlYellow : color,
                               label: Text(verbatim: item.0 == .eraser ? item.1 : "\(item.1), \(ink)"), isSelected: !lasso && pen == item.0) {
                        if !lasso && pen == item.0 { log = "pen box" } else { pen = item.0; lasso = false }
                    }
                }
                InkTrayPlate(Text("Lasso"), systemImage: "lasso", isSelected: lasso) { lasso = true }
                InkTrayDivider()
                ForEach(inks, id: \.0) { item in
                    InkSwatch(item.2, name: Text(verbatim: item.1), isSelected: ink == item.0) {
                        ink = item.0
                        // The owner's choice: a color with the eraser or lasso takes the ballpoint.
                        if lasso || pen == .eraser { pen = .ballpoint; lasso = false }
                    }
                }
                InkTrayIcon(Text("More colors"), systemImage: "paintpalette") { log = "colors" }
                InkTrayIcon(Text("More tools"), systemImage: "ellipsis") { log = "more" }
            }
            Text("Tray \(pen.rawValue)\(lasso ? " lasso" : ""), \(ink), \(log)").font(.caption).accessibilityIdentifier("gallery.tray.log")
        }
    }
}

struct InkGalleryPenBox: View {
    @State private var chosen = "blue"
    @State private var log = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkPenBox(groups: [
                InkPenGroup("ink", name: "Ink", presets: [
                    InkPenPreset("blue", name: "Blue", kind: "Fountain · 0.7", pen: .fountain, ink: Tokens.Ink.inkBlue, width: 0.7),
                    InkPenPreset("notes", name: "Notes", kind: "Ballpoint · 0.5", pen: .ballpoint, ink: Tokens.Ink.inkBlack, width: 0.5),
                ]),
                InkPenGroup("mark", name: "Mark", presets: [
                    InkPenPreset("yellow", name: "Yellow", kind: "Highlighter · 5", pen: .highlighter, ink: Tokens.Ink.hlYellow, width: 5),
                ]),
            ], selection: chosen, addLabel: Text("Save this pen"), canAdd: true, moveLeft: Text("Move left"), moveRight: Text("Move right"),
               onChoose: { chosen = $0 }, onAdd: { log = "saved in \($0)" }, onMove: { log = "moved \($0) \($1)" })
            Text("Pen \(chosen), \(log)").font(.caption).accessibilityIdentifier("gallery.penBox.log")
        }
    }
}

struct InkGalleryColorPicker: View {
    @State private var color = InkRGBA(red: 0x1F / 255, green: 0x5F / 255, blue: 0xBF / 255)
    @State private var eyedropper = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkColorPicker(color: $color, eyedropper: $eyedropper, title: Text("Color"),
                           palette: [
                               InkNamedColor("Black", InkRGBA(red: 0x1A / 255, green: 0x1A / 255, blue: 0x1A / 255)),
                               InkNamedColor("Blue", InkRGBA(red: 0x1F / 255, green: 0x5F / 255, blue: 0xBF / 255)),
                               InkNamedColor("Red", InkRGBA(red: 0xD6 / 255, green: 0x28 / 255, blue: 0x28 / 255)),
                               InkNamedColor("Yellow", InkRGBA(red: 1, green: 0xE1 / 255, blue: 0x4D / 255), isHighlighter: true),
                           ],
                           recent: [InkNamedColor("Green", InkRGBA(red: 0x2A / 255, green: 0x9D / 255, blue: 0x4B / 255))],
                           labels: .init(tabs: [Text("Palette"), Text("Spectrum"), Text("Sliders")], eyedropper: Text("Eyedropper"),
                                         opacity: Text("Opacity"), recent: Text("Recent"), red: Text("Red"), green: Text("Green"),
                                         blue: Text("Blue"), spectrum: Text("Spectrum")))
            Text("Color \(color.hex), eyedropper \(eyedropper ? "on" : "off")").font(.caption).accessibilityIdentifier("gallery.colorPicker.log")
        }
    }
}

struct InkGalleryToolOptions: View {
    @State private var mode = "whole"
    @State private var ink = true
    @State private var highlighter = true
    @State private var cleared = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkToolOptionsPanel(Text("Eraser")) {
                InkOptionsChoice(selection: $mode, choices: [("whole", Text("Whole stroke")), ("part", Text("Part"))])
                InkOptionsCheckRow(Text("Pen ink"), systemImage: "pencil.tip", isOn: $ink)
                    .accessibilityIdentifier("gallery.options.ink")
                InkOptionsCheckRow(Text("Highlighter"), systemImage: "highlighter", isOn: $highlighter)
                InkOptionsDangerButton(Text("Clear page")) { cleared += 1 }
            }
            Text("Eraser \(mode), ink \(ink ? "on" : "off"), cleared \(cleared)").font(.caption).accessibilityIdentifier("gallery.options.log")
        }
    }
}

struct InkGalleryLasso: View {
    @State private var rotation = 0.0
    @State private var size = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            ZStack(alignment: .topLeading) {
                Color.clear
                InkLassoPath([CGPoint(x: 20, y: 40), CGPoint(x: 60, y: 20), CGPoint(x: 110, y: 50), CGPoint(x: 80, y: 90), CGPoint(x: 30, y: 80)])
                InkLassoSelection(rect: CGRect(x: 160, y: 50, width: 120 * size, height: 70 * size), count: Text("14 strokes"),
                                  activeHandle: .bottomTrailing, rotation: rotation, resizeLabel: Text("Resize"), rotateLabel: Text("Rotate"),
                                  onResize: { size = max(0.5, size + ($0 ? 0.1 : -0.1)) }, onRotate: { rotation = $0 })
            }
            .frame(height: 170)
            Text("Rotation \(Int(rotation))").font(.caption).accessibilityIdentifier("gallery.lasso.log")
        }
    }
}

struct InkGalleryCanvasHelpers: View {
    var body: some View {
        InkCanvasPreview { cg, ink in
            InkCanvasDraw.lasso(cg, ink: ink, rect: CGRect(x: 20, y: 40, width: 120, height: 60), words: "3 strokes", active: false)
            InkCanvasDraw.guideLine(cg, ink: ink, from: CGPoint(x: 170, y: 40), to: CGPoint(x: 330, y: 40), words: "Horizontal")
            InkCanvasDraw.fingerChip(cg, ink: ink, words: "Finger draws", at: CGPoint(x: 250, y: 90))
            InkCanvasDraw.ruler(cg, ink: ink, at: CGPoint(x: 20, y: 150), length: 300, degrees: 0, mm: 14.2, words: "")
            InkCanvasDraw.textBox(cg, ink: ink, rect: CGRect(x: 20, y: 230, width: 120, height: 40), editing: true,
                                  cursor: CGRect(x: 60, y: 238, width: 2, height: 24))
            InkCanvasDraw.table(cg, ink: ink, chosen: CGRect(x: 170, y: 230, width: 80, height: 40), addRowAt: CGPoint(x: 210, y: 284))
            InkCanvasDraw.linkChip(cg, ink: ink, words: "Page 12", at: CGPoint(x: 300, y: 250), pressed: false)
            InkCanvasDraw.minimap(cg, ink: ink, card: CGRect(x: 20, y: 300, width: 100, height: 70),
                                  content: [CGPoint(x: 40, y: 320), CGPoint(x: 60, y: 340), CGPoint(x: 90, y: 330)],
                                  view: CGRect(x: 50, y: 315, width: 40, height: 30))
            InkCanvasDraw.connector(cg, ink: ink, points: [CGPoint(x: 150, y: 320), CGPoint(x: 230, y: 360)], active: 1,
                                    words: "causes", labelAt: CGPoint(x: 190, y: 330))
            InkCanvasDraw.tape(cg, ink: ink, rect: CGRect(x: 260, y: 300, width: 90, height: 24), number: "1", peeled: false)
            InkCanvasDraw.tape(cg, ink: ink, rect: CGRect(x: 260, y: 340, width: 90, height: 24), number: "", peeled: true)
            InkCanvasDraw.presenceCursor(cg, ink: ink, color: Tokens.Ink.inkPurple, name: "Sara", at: CGPoint(x: 30, y: 390),
                                         wordsOnColor: Tokens.Ink.inkWhite)
            InkCanvasDraw.stickyHandle(cg, ink: ink, at: CGPoint(x: 140, y: 400), chosen: true)
            InkCanvasDraw.videoBar(cg, ink: ink, rect: CGRect(x: 170, y: 390, width: 180, height: 60), time: "0:42", share: 0.4)
            InkCanvasDraw.mathAnswer(cg, ink: ink, answer: "= 1.79 s", at: CGPoint(x: 20, y: 460), size: 22, focused: true)
            InkCanvasDraw.graphGrid(cg, ink: ink, plot: CGRect(x: 170, y: 470, width: 160, height: 80), step: 20,
                                    handleAt: CGPoint(x: 250, y: 510))
            InkCanvasDraw.laser(cg, ink: ink, color: Tokens.Ink.inkRed, points: [CGPoint(x: 20, y: 540), CGPoint(x: 80, y: 520), CGPoint(x: 140, y: 550)])
        }
        .frame(height: 570)
        .accessibilityElement()
        .accessibilityLabel(Text("Canvas helpers"))
        .accessibilityIdentifier("gallery.canvasHelpers")
    }
}

struct InkGalleryControls: View {
    @State private var on = true
    @State private var sort = 1
    @State private var day = Date(timeIntervalSince1970: 1_795_600_000)
    @State private var log = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack {
                InkButton("Save") { log = "save" }.accessibilityIdentifier("gallery.controls.save")
                InkIconButton("More", systemImage: "ellipsis") { log = "more" }
                InkMenuButton("Sort", systemImage: "arrow.up.arrow.down") {
                    InkMenuItemButton("Name") { log = "name" }
                    InkMenuItemButton("Date") { log = "date" }
                }
            }
            InkToggle("Show streak", isOn: $on).accessibilityIdentifier("gallery.controls.toggle")
            InkPicker("Layout", selection: $sort, kind: .segmented) { Text("Grid").tag(1); Text("List").tag(2) }
            InkDatePicker("Remind at", selection: $day, kind: .time)
            InkTapArea { log = "row" } label: { InkListRow(Text(verbatim: "Physics"), systemImage: "folder") }
            Text("Controls \(log)").font(.caption).accessibilityIdentifier("gallery.controls.log")
        }
    }
}
