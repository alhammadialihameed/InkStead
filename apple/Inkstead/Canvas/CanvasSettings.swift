// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import SwiftUI

/// The M4 pen and canvas settings, kept on this device (PEN-06, 11 to 13, 18,
/// 21 to 26; PAG-13 to 20). Pen gestures, the eraser filter, laser, zoom
/// window and calendar choices are device settings by design; the others are
/// synced in the spec and stay on the device until the synced settings
/// document carries them.
@Observable
final class CanvasSettings {
    static let shared = CanvasSettings()

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func bool(_ key: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
        }
        func string(_ key: String, _ fallback: String) -> String {
            defaults.string(forKey: key) ?? fallback
        }
        func double(_ key: String, _ fallback: Double) -> Double {
            defaults.object(forKey: key) == nil ? fallback : defaults.double(forKey: key)
        }
        // Hold to shape was a switch with a delay before (#196): off stays off.
        holdToShape = HoldToShape(rawValue: string("canvas.holdToShape", ""))
            ?? (bool("canvas.holdForShape", true) ? .short : .off)
        snapAngles = bool("canvas.snapAngles", true)
        scribbleToErase = bool("canvas.scribbleToErase", true)
        lassoRectangle = string("canvas.lassoMode", "freeform") == "rectangle"
        lassoMostly = string("canvas.selectionRule", "mostly") == "mostly"
        circleToSelect = bool("canvas.circleToSelect", true)
        fingerChip = bool("canvas.fingerChip", true)
        circleToSelectTips = Int(double("canvas.circleToSelectTips", 0))
        scaleLineWidth = bool("canvas.scaleLineWidth", true)
        smartAlignment = bool("canvas.smartAlignment", true)
        snapToGrid = bool("canvas.snapGrid", true)
        snapToObjects = bool("canvas.snapObjects", true)
        snapWhenRotating = bool("canvas.snapRotation", true)
        hoverPreview = bool("pen.gestures.hover", true)
        doubleTapAction = string("pen.gestures.doubleTap", "system")
        squeezeAction = string("pen.gestures.squeeze", "palette")
        laserTrail = string("canvas.laserMode", "trail") == "trail"
        laserColor = string("canvas.laserColor", "#D62828FF")
        laserFade = double("canvas.laserFade", 1.5)
        rulerImperial = bool("canvas.rulerImperial", Locale.current.region?.identifier == "US")
        rulerScale = double("canvas.rulerScale", 1)
        easternDigits = bool("canvas.easternDigits", false)
        tapeColor = string("canvas.tapeColor", "#FFE9A8FF")
        tapePattern = string("canvas.tapePattern", "solid")
        tapeWidthMM = double("canvas.tapeWidth", 8)
        tapeFreehand = bool("canvas.tapeFreehand", false)
        zoomMagnification = double("canvas.zoomMagnification", 3)
        zoomAutoAdvance = bool("canvas.zoomAutoAdvance", true)
        typingStartsTextBox = bool("canvas.typingStartsTextBox", true)
        penFollowsLinks = bool("canvas.penFollowsLinks", false)
        insertSpacePushes = string("canvas.insertSpaceOverflow", "next") == "next"
        reflowDirection = string("canvas.reflowDirection", "auto")
        outlineLevels = Int(double("canvas.outlineLevels", 2))
        imageOriginal = string("canvas.imageQuality", "optimized") == "original"
        stripLocation = bool("canvas.stripLocation", true)
        lockImagesOnPlace = bool("canvas.lockImages", false)
        newLayerAboveActive = bool("canvas.newLayerAbove", true)
        hiddenLayerChoice = string("canvas.hiddenLayerChoice", "ask")
        showMinimap = bool("canvas.showMinimap", true)
        inkBlockAutostart = bool("canvas.inkBlockAutostart", true)
        inkBlockBackground = string("canvas.inkBlockBackground", "blank")
        if let data = defaults.data(forKey: "eraser.filter"), let filter = try? JSONDecoder().decode(InkEraseFilter.self, from: data) {
            eraserFilter = filter
        } else {
            eraserFilter = .none
        }
        if let data = defaults.data(forKey: "canvas.lassoKinds"), let kinds = try? JSONDecoder().decode(InkSelectKinds.self, from: data) {
            lassoKinds = kinds
        } else {
            lassoKinds = .all
        }
    }

    // MARK: Shapes and lasso (PEN-13, PEN-18)

    /// How long a drawing stroke rests at its end before it becomes a shape
    /// (PEN-18, #196); the core's touch model times it.
    var holdToShape: HoldToShape { didSet { defaults.set(holdToShape.rawValue, forKey: "canvas.holdToShape") } }
    var snapAngles: Bool { didSet { defaults.set(snapAngles, forKey: "canvas.snapAngles") } }
    var scribbleToErase: Bool { didSet { defaults.set(scribbleToErase, forKey: "canvas.scribbleToErase") } }
    var lassoRectangle: Bool { didSet { defaults.set(lassoRectangle ? "rectangle" : "freeform", forKey: "canvas.lassoMode") } }
    var lassoMostly: Bool { didSet { defaults.set(lassoMostly ? "mostly" : "fully", forKey: "canvas.selectionRule") } }
    var scaleLineWidth: Bool { didSet { defaults.set(scaleLineWidth, forKey: "canvas.scaleLineWidth") } }
    var lassoKinds: InkSelectKinds {
        didSet { defaults.set(try? JSONEncoder().encode(lassoKinds), forKey: "canvas.lassoKinds") }
    }
    /// Circle to select (PEN-35, lasso T15): a loop held still around ink selects it. On by
    /// default; belongs to the device.
    var circleToSelect: Bool { didSet { defaults.set(circleToSelect, forKey: "canvas.circleToSelect") } }
    /// Held finger (flow 12 settings A1): "Show what the pen does", the chip above the finger. On by default.
    var fingerChip: Bool { didSet { defaults.set(fingerChip, forKey: "canvas.fingerChip") } }
    /// How often the circle to select tip was shown on this device; it shows three times.
    var circleToSelectTips: Int { didSet { defaults.set(circleToSelectTips, forKey: "canvas.circleToSelectTips") } }

    // MARK: Alignment (PEN-24, PAG-19)

    var smartAlignment: Bool { didSet { defaults.set(smartAlignment, forKey: "canvas.smartAlignment") } }
    var snapToGrid: Bool { didSet { defaults.set(snapToGrid, forKey: "canvas.snapGrid") } }
    var snapToObjects: Bool { didSet { defaults.set(snapToObjects, forKey: "canvas.snapObjects") } }
    var snapWhenRotating: Bool { didSet { defaults.set(snapWhenRotating, forKey: "canvas.snapRotation") } }

    // MARK: Eraser (PEN-11, PEN-12)

    var eraserFilter: InkEraseFilter {
        didSet { defaults.set(try? JSONEncoder().encode(eraserFilter), forKey: "eraser.filter") }
    }

    // MARK: Pen gestures (PEN-06), device only

    var hoverPreview: Bool { didSet { defaults.set(hoverPreview, forKey: "pen.gestures.hover") } }
    /// system, eraser, previous, palette, undo, nothing.
    var doubleTapAction: String { didSet { defaults.set(doubleTapAction, forKey: "pen.gestures.doubleTap") } }
    /// palette, eraser, previous, laser, nothing.
    var squeezeAction: String { didSet { defaults.set(squeezeAction, forKey: "pen.gestures.squeeze") } }

    // MARK: Laser (PEN-23)

    var laserTrail: Bool { didSet { defaults.set(laserTrail ? "trail" : "dot", forKey: "canvas.laserMode") } }
    var laserColor: String { didSet { defaults.set(laserColor, forKey: "canvas.laserColor") } }
    /// Seconds: 1, 1.5 or 3.
    var laserFade: Double { didSet { defaults.set(laserFade, forKey: "canvas.laserFade") } }

    // MARK: Ruler (PEN-21)

    var rulerImperial: Bool { didSet { defaults.set(rulerImperial, forKey: "canvas.rulerImperial") } }
    /// 1 means 1:1, 100 means 1:100.
    var rulerScale: Double { didSet { defaults.set(rulerScale, forKey: "canvas.rulerScale") } }
    var easternDigits: Bool { didSet { defaults.set(easternDigits, forKey: "canvas.easternDigits") } }

    // MARK: Tape (PEN-22)

    var tapeColor: String { didSet { defaults.set(tapeColor, forKey: "canvas.tapeColor") } }
    /// solid, stripes, dots, checks, washi.
    var tapePattern: String { didSet { defaults.set(tapePattern, forKey: "canvas.tapePattern") } }
    var tapeWidthMM: Double { didSet { defaults.set(tapeWidthMM, forKey: "canvas.tapeWidth") } }
    var tapeFreehand: Bool { didSet { defaults.set(tapeFreehand, forKey: "canvas.tapeFreehand") } }

    // MARK: Zoom window (PEN-26)

    var zoomMagnification: Double { didSet { defaults.set(zoomMagnification, forKey: "canvas.zoomMagnification") } }
    var zoomAutoAdvance: Bool { didSet { defaults.set(zoomAutoAdvance, forKey: "canvas.zoomAutoAdvance") } }

    // MARK: Canvas (PAG-12 to 20, PEN-20, PEN-25)

    var typingStartsTextBox: Bool { didSet { defaults.set(typingStartsTextBox, forKey: "canvas.typingStartsTextBox") } }
    /// Off: the pen follows links in read mode only.
    var penFollowsLinks: Bool { didSet { defaults.set(penFollowsLinks, forKey: "canvas.penFollowsLinks") } }
    var insertSpacePushes: Bool { didSet { defaults.set(insertSpacePushes ? "next" : "extend", forKey: "canvas.insertSpaceOverflow") } }
    /// auto, ltr or rtl.
    var reflowDirection: String { didSet { defaults.set(reflowDirection, forKey: "canvas.reflowDirection") } }
    var outlineLevels: Int { didSet { defaults.set(Double(outlineLevels), forKey: "canvas.outlineLevels") } }
    var imageOriginal: Bool { didSet { defaults.set(imageOriginal ? "original" : "optimized", forKey: "canvas.imageQuality") } }
    var stripLocation: Bool { didSet { defaults.set(stripLocation, forKey: "canvas.stripLocation") } }
    var lockImagesOnPlace: Bool { didSet { defaults.set(lockImagesOnPlace, forKey: "canvas.lockImages") } }
    var newLayerAboveActive: Bool { didSet { defaults.set(newLayerAboveActive, forKey: "canvas.newLayerAbove") } }
    /// What a stroke on a hidden layer does: ask, write or switch.
    var hiddenLayerChoice: String { didSet { defaults.set(hiddenLayerChoice, forKey: "canvas.hiddenLayerChoice") } }
    var showMinimap: Bool { didSet { defaults.set(showMinimap, forKey: "canvas.showMinimap") } }

    // MARK: Handwriting blocks (MD-18, ink side)

    var inkBlockAutostart: Bool { didSet { defaults.set(inkBlockAutostart, forKey: "canvas.inkBlockAutostart") } }
    /// blank, lined, grid or dotted.
    var inkBlockBackground: String { didSet { defaults.set(inkBlockBackground, forKey: "canvas.inkBlockBackground") } }

    /// The reflow direction for the app language, or the pinned one.
    var reflowRightToLeft: Bool? {
        switch reflowDirection {
        case "ltr": false
        case "rtl": true
        default: nil
        }
    }

    // MARK: Per notebook, on this device

    /// The planner's calendars shown on its pages (PAG-22): device only.
    func plannerCalendars(_ notebookID: String) -> [String] {
        defaults.stringArray(forKey: "planner.calendars.\(notebookID)") ?? []
    }

    func setPlannerCalendars(_ ids: [String], for notebookID: String) {
        defaults.set(ids, forKey: "planner.calendars.\(notebookID)")
    }

    func showsAppointments(_ notebookID: String) -> Bool {
        defaults.bool(forKey: "planner.appointments.\(notebookID)")
    }

    func setShowsAppointments(_ on: Bool, for notebookID: String) {
        defaults.set(on, forKey: "planner.appointments.\(notebookID)")
    }

    /// Where the ruler lay in a notebook (PEN-21: kept in app storage).
    /// Since #168 the pose is where the measuring edge starts, not the
    /// middle of the ruler; poses saved before then (`ruler.<id>`) are left
    /// behind, so the ruler opens centred again instead of half off screen.
    func rulerPose(_ notebookID: String) -> InkRulerPose? {
        guard let data = defaults.data(forKey: "ruler.edge.\(notebookID)") else { return nil }
        return try? JSONDecoder().decode(InkRulerPose.self, from: data)
    }

    func setRulerPose(_ pose: InkRulerPose?, for notebookID: String) {
        defaults.set(pose.flatMap { try? JSONEncoder().encode($0) }, forKey: "ruler.edge.\(notebookID)")
    }
}

// MARK: - Settings screen

/// Settings › Pen and handwriting. Everything here is kept on this device.
struct CanvasSettingsView: View {
    var title: String = CanvasL10n.tr("Pen and canvas")
    @Bindable private var settings = CanvasSettings.shared
    @Environment(\.pushSettingsPage) private var push
    @AppStorage(PenInputSettings.fingerDrawingKey) private var fingerDrawing = "automatic"
    @AppStorage(PenInputSettings.palmSizeKey) private var palmStored = PalmSize.medium.rawValue
    @AppStorage(PenInputSettings.strokePredictionKey) private var strokePrediction = true

    /// The palm size, read also from values stored before it had its name.
    private var palm: Binding<PalmSize> {
        Binding(get: { PalmSize(stored: palmStored) ?? .medium }, set: { palmStored = $0.rawValue })
    }

    private func toggle(_ key: String, _ value: Binding<Bool>) -> some View {
        InkToggle(isOn: value) { Text(canvas: key) }
    }

    var body: some View {
        List {
            // UI-06 (flow 11): the hand, so menus open away from it.
            Section {
                WritingHandCards()
                    .settingsRow("settings.hand")
            } header: {
                SettingsSectionHeader(Text(verbatim: L10n.tr("Writing hand")), scope: .thisDevice)
            } footer: {
                Text(verbatim: WritingHandSetting.shared.summary)
                    .accessibilityIdentifier("settings.handSummary")
            }
            // PEN-03 (flow 8): the pressure curve, under the hand as in the prototype.
            Section {
                PressureCurveCards()
                    .settingsRow("settings.pressure")
            } header: {
                SettingsSectionHeader(Text(verbatim: L10n.tr("Pressure")), scope: .thisDevice)
            } footer: {
                Text(verbatim: L10n.tr("Changes new strokes only. Every device shows them as you wrote them."))
            }
            // M10 (PEN-31, flow 12 settings A1): what a held finger does per tool.
            if let tools = AppSettings.shared.inkTools {
                FingerHeldSection(tools: tools)
            }
            // Flow 8: pen and touch, then the test page.
            Section {
                HStack {
                    SettingLabel(Text(verbatim: L10n.tr("Draw with finger")),
                                 detail: Text(verbatim: L10n.tr("Fingers draw until a pen is used, then only the pen writes")), scope: .thisDevice)
                    Spacer(minLength: Tokens.Spacing.s3)
                    InkPicker(selection: $fingerDrawing) {
                        Text(verbatim: L10n.tr("Automatic")).tag("automatic")
                        Text(verbatim: L10n.tr("Always")).tag("always")
                        Text(verbatim: L10n.tr("Never")).tag("never")
                    } label: {
                        Text(verbatim: L10n.tr("Draw with finger"))
                    }
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityIdentifier("settings.finger")
                }
                .settingsRow("settings.finger")
                HStack {
                    SettingLabel(Text(verbatim: L10n.tr("Palm size")), scope: .thisDevice)
                    Spacer(minLength: Tokens.Spacing.s3)
                    InkSegmentedControl(Text(verbatim: L10n.tr("Palm size")), selection: palm,
                        segments: PalmSize.allCases.map { InkSegment($0, Text(verbatim: $0.title)) })
                    .fixedSize()
                    .accessibilityIdentifier("settings.palm")
                }
                .settingsRow("settings.palm")
                InkToggle(isOn: $strokePrediction) {
                    SettingLabel(Text(verbatim: L10n.tr("Stroke prediction")), scope: .thisDevice)
                }
                .accessibilityIdentifier("settings.strokePrediction")
                .settingsRow("settings.strokePrediction")
                // Apple Pencil and hover are an iPad's (flow 8: Apple Pencil rows on iPad only).
                if DeviceName.isPad {
                    InkPicker(selection: $settings.doubleTapAction) {
                        Text(canvas: "Follow system").tag("system")
                        Text(canvas: "Switch to eraser").tag("eraser")
                        Text(canvas: "Switch to previous tool").tag("previous")
                        Text(canvas: "Show color palette").tag("palette")
                        Text(canvas: "Undo").tag("undo")
                        Text(canvas: "Nothing").tag("nothing")
                    } label: {
                        SettingLabel(Text(canvas: "Double tap"), scope: .thisDevice)
                    }
                    .accessibilityIdentifier("settings.doubleTap")
                    .settingsRow("settings.doubleTap")
                    InkPicker(selection: $settings.squeezeAction) {
                        Text(canvas: "Context palette").tag("palette")
                        Text(canvas: "Switch to eraser").tag("eraser")
                        Text(canvas: "Switch to previous tool").tag("previous")
                        Text(canvas: "Laser pointer").tag("laser")
                        Text(canvas: "Nothing").tag("nothing")
                    } label: {
                        SettingLabel(Text(canvas: "Squeeze"), detail: Text(verbatim: "Apple Pencil Pro"), scope: .thisDevice)
                    }
                    .accessibilityIdentifier("settings.squeeze")
                    .settingsRow("settings.squeeze")
                    toggle("Hover preview", $settings.hoverPreview)
                }
            } header: {
                SettingsSectionHeader(Text(verbatim: L10n.tr("Pen and touch")))
            } footer: {
                Text(canvas: "Pen gestures are kept on this device.")
            }
            // Flow 8: Check your pen, a row that opens the test page.
            Section {
                NavigationLink(value: SettingsRoute.page(.penTest)) {
                    SettingLabel(Text(verbatim: L10n.tr("Check your pen")),
                                 detail: Text(verbatim: DeviceName.isPad
                                     ? L10n.tr("Write on a page and see pressure and tilt as you go.")
                                     : L10n.tr("Write on a page and see speed as you go.")))
                }
                .accessibilityIdentifier("settings.penTest")
                .settingsRow("settings.penTest")
            }

            Section {
                InkPicker(selection: $settings.holdToShape) {
                    ForEach(HoldToShape.allCases) { Text(verbatim: $0.title).tag($0) }
                } label: {
                    Text(canvas: "Hold to shape")
                }
                .accessibilityIdentifier("settings.holdToShape")
                toggle("Snap to angles", $settings.snapAngles)
                toggle("Scribble to erase", $settings.scribbleToErase)
                // PEN-35, lasso T15: a loop held still around ink selects it.
                toggle("Circle to select", $settings.circleToSelect)
            } header: {
                SettingsSectionHeader(Text(canvas: "Shapes"), scope: .thisDevice)
            }

            Section {
                InkPicker(selection: $settings.lassoMostly) {
                    Text(canvas: "Mostly inside the loop").tag(true)
                    Text(canvas: "Fully inside the loop").tag(false)
                } label: {
                    Text(canvas: "Selection rule")
                }
                toggle("Scale line width", $settings.scaleLineWidth)
                toggle("Snap when rotating", $settings.snapWhenRotating)
                toggle("Smart alignment", $settings.smartAlignment)
                toggle("Snap objects to the grid", $settings.snapToGrid)
                toggle("Snap to objects", $settings.snapToObjects)
            } header: {
                SettingsSectionHeader(Text(canvas: "Lasso and objects"), scope: .thisDevice)
            }

            Section {
                InkPicker(selection: $settings.rulerImperial) {
                    Text(canvas: "Centimeters").tag(false)
                    Text(canvas: "Inches").tag(true)
                } label: {
                    Text(canvas: "Ruler unit")
                }
                InkPicker(selection: $settings.rulerScale) {
                    Text(verbatim: "1:1").tag(1.0)
                    Text(verbatim: "1:10").tag(10.0)
                    Text(verbatim: "1:50").tag(50.0)
                    Text(verbatim: "1:100").tag(100.0)
                } label: {
                    Text(canvas: "Scale")
                }
                if AppSettings.shared.languageCode == "ar" {
                    toggle("Eastern Arabic digits", $settings.easternDigits)
                }
            } header: {
                SettingsSectionHeader(Text(canvas: "Ruler and measuring"), scope: .thisDevice)
            }

            Section {
                InkPicker(selection: $settings.laserTrail) {
                    Text(canvas: "Trail").tag(true)
                    Text(canvas: "Dot").tag(false)
                } label: {
                    Text(canvas: "Laser pointer")
                }
                InkPicker(selection: $settings.laserFade) {
                    Text(verbatim: "1 s").tag(1.0)
                    Text(verbatim: "1.5 s").tag(1.5)
                    Text(verbatim: "3 s").tag(3.0)
                } label: {
                    Text(canvas: "Fade after")
                }
                InkPicker(selection: $settings.zoomMagnification) {
                    ForEach([2.0, 3.0, 4.0, 5.0, 6.0], id: \.self) { value in
                        Text(verbatim: "\(Int(value))×").tag(value)
                    }
                } label: {
                    Text(canvas: "Zoom window")
                }
                toggle("Advance the zoom window", $settings.zoomAutoAdvance)
            } header: {
                SettingsSectionHeader(Text(canvas: "Presenting and writing small"), scope: .thisDevice)
            }

            Section {
                toggle("Typing starts a text box", $settings.typingStartsTextBox)
                toggle("Follow links with the pen while writing", $settings.penFollowsLinks)
                toggle("New layer above the active layer", $settings.newLayerAboveActive)
                toggle("Push to the next page when inserting space", $settings.insertSpacePushes)
                InkPicker(selection: $settings.reflowDirection) {
                    Text(canvas: "From the app language").tag("auto")
                    Text(canvas: "Left to right").tag("ltr")
                    Text(canvas: "Right to left").tag("rtl")
                } label: {
                    Text(canvas: "Reflow direction")
                }
                InkPicker(selection: $settings.outlineLevels) {
                    Text(verbatim: "1").tag(1)
                    Text(verbatim: "2").tag(2)
                    Text(canvas: "All").tag(6)
                } label: {
                    Text(canvas: "Outline levels open")
                }
                toggle("Show the minimap on whiteboards", $settings.showMinimap)
            } header: {
                SettingsSectionHeader(Text(canvas: "Canvas"), scope: .thisDevice)
            }

            Section {
                InkPicker(selection: $settings.imageOriginal) {
                    Text(canvas: "Optimized").tag(false)
                    Text(canvas: "Original").tag(true)
                } label: {
                    Text(canvas: "Image quality")
                }
                toggle("Strip location from photos", $settings.stripLocation)
                toggle("Lock images after placing", $settings.lockImagesOnPlace)
            } header: {
                SettingsSectionHeader(Text(canvas: "Images"), scope: .thisDevice)
            }

            Section {
                toggle("Start a block when the pen touches the text", $settings.inkBlockAutostart)
                InkPicker(selection: $settings.inkBlockBackground) {
                    Text(canvas: "Blank").tag("blank")
                    Text(canvas: "Lined").tag("lined")
                    Text(canvas: "Grid").tag("grid")
                    Text(canvas: "Dotted").tag("dotted")
                } label: {
                    Text(canvas: "Background")
                }
            } header: {
                SettingsSectionHeader(Text(canvas: "Handwriting blocks in notes"), scope: .thisDevice)
            }

            #if DEBUG
            Section {
                NavigationLink {
                    InkBlockDebugScreen()
                } label: {
                    Text(canvas: "Handwriting block test page")
                }
            } header: {
                Text(canvas: "For testing")
            }
            #endif
            Section {
            } footer: {
                RestoreDefaultsButton(group: .pen)
            }
        }
        .navigationTitle(Text(verbatim: title))
    }
}


/// Settings › Pen and handwriting › Finger held (PEN-31): one switch, then a
/// row per tool with its second behavior, Nothing last. Synced.
/// Pen and handwriting › Held finger: a row with its state that opens the page (flow 12, settings A1).
struct FingerHeldSection: View {
    let tools: InkToolsLibraryBackend
    @State private var enabled = false

    var body: some View {
        Section {
            NavigationLink {
                HeldFingerPage(tools: tools)
            } label: {
                LabeledContent {
                    Text(canvas: enabled ? "On" : "Off")
                } label: {
                    SettingLabel(Text(canvas: "Held finger"), scope: .followsYou)
                }
            }
            .accessibilityIdentifier("settings.heldFinger")
            .settingsRow("settings.heldFinger")
        } header: {
            SettingsSectionHeader(Text(canvas: "Held finger"), scope: .followsYou)
        } footer: {
            Text(canvas: "Off while fingers draw (Draw with finger).")
        }
        .onAppear { enabled = tools.fingerModifiers().enabled }
    }
}

/// Settings › Pen and handwriting › Held finger (flow 12, settings A1): the switch, what each tool
/// does, and whether the chip shows. The choices sync; the chip belongs to the device.
struct HeldFingerPage: View {
    let tools: InkToolsLibraryBackend
    @State private var settings = FingerModifierSettings()
    @Bindable private var canvasSettings = CanvasSettings.shared

    var body: some View {
        Form {
            Section {
                InkToggle(isOn: Binding(get: { settings.enabled }, set: { settings.enabled = $0; save() })) {
                    SettingLabel(Text(canvas: "Held finger"),
                                 detail: Text(canvas: "While the pen writes, rest one finger still on the page and the pen does something else until you lift the finger."),
                                 scope: .followsYou)
                }
                .accessibilityIdentifier("settings.fingerModifiers")
                .settingsRow("settings.fingerModifiers")
            }
            if settings.enabled {
                Section {
                    ForEach(FingerToolGroup.allCases, id: \.self) { group in
                        NavigationLink {
                            HeldFingerChoices(group: group, choice: Binding(get: { settings[group] }, set: { settings[group] = $0; save() }))
                        } label: {
                            LabeledContent {
                                Text(verbatim: settings[group].settingsTitle(in: group))
                            } label: {
                                Label { Text(canvas: group.title) } icon: { Image(systemName: group.symbol) }
                            }
                        }
                        .accessibilityIdentifier("settings.fingerHeld.\(group.rawValue)")
                    }
                } header: {
                    Text(canvas: "Per tool")
                } footer: {
                    Text(canvas: "Only while the pen writes or is about to; a finger on its own never changes a stroke. To straighten a finger stroke, use Hold to shape in Pen and handwriting. Your choices sync.")
                }
                Section {
                    InkToggle(isOn: $canvasSettings.fingerChip) {
                        SettingLabel(Text(canvas: "Show what the pen does"),
                                     detail: Text(canvas: "A chip above the finger names it"), scope: .thisDevice)
                    }
                    .accessibilityIdentifier("settings.fingerChip")
                } header: {
                    Text(canvas: "When the finger is held")
                }
            }
        }
        .navigationTitle(Text(canvas: "Held finger"))
        .onAppear { settings = tools.fingerModifiers() }
    }

    private func save() {
        try? tools.setFingerModifiers(settings)
    }
}

/// One tool's choices, each with a line on what it does (flow 12, settings A1).
private struct HeldFingerChoices: View {
    let group: FingerToolGroup
    @Binding var choice: FingerBehavior

    @Environment(\.inkColors) private var colors

    var body: some View {
        Form {
            Section {
                ForEach(group.choices, id: \.self) { behavior in
                    InkTapArea(inList: true) {
                        choice = behavior
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: behavior.settingsTitle(in: group))
                                if let detail = behavior.detail(in: group) {
                                    Text(verbatim: detail).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                                }
                            }
                            Spacer(minLength: Tokens.Spacing.s3)
                            if choice == behavior {
                                Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(choice == behavior ? .isSelected : [])
                    .accessibilityIdentifier("settings.fingerHeld.\(group.rawValue).\(behavior.rawValue)")
                }
            } footer: {
                Text(canvas: group == .eraser
                     ? "When the eraser is set to Whole stroke, this choice reads Precise. The chip above your finger shows the choice while you hold."
                     : "The chip above your finger shows the choice while you hold.")
            }
        }
        .navigationTitle(Text(canvas: group.title))
    }
}

extension FingerBehavior {
    /// The name in Settings: as the chip says it, but "Fill within lines" for the fill.
    func settingsTitle(in group: FingerToolGroup) -> String {
        self == .fill ? CanvasL10n.tr("Fill within lines") : title(eraser: .precise)
    }

    /// What the choice does, under its name (flow 12, settings A1); the lasso's need none.
    func detail(in group: FingerToolGroup) -> String? {
        switch self {
        case .fill: CanvasL10n.tr("Paint inside the lines you touch")
        case .straightLine: CanvasL10n.tr("A straight stroke, in 15° steps")
        case .otherEraser: CanvasL10n.tr("While your eraser erases part of a stroke")
        case .keepProportions: CanvasL10n.tr("Circles stay round, squares square")
        case .fromCenter: CanvasL10n.tr("The shape grows out of where you start")
        case .addToSelection, .removeFromSelection: nil
        case .nothing:
            switch group {
            case .highlighter: CanvasL10n.tr("The highlighter draws as usual")
            case .pen: CanvasL10n.tr("The pen draws as usual")
            case .eraser: CanvasL10n.tr("The eraser erases as usual")
            case .lasso, .shapes: nil
            }
        }
    }
}

extension FingerToolGroup {
    var title: String {
        switch self {
        case .highlighter: "Highlighter"
        case .pen: "Pen, pencil, calligraphy"
        case .eraser: "Eraser"
        case .lasso: "Lasso"
        case .shapes: "Shapes"
        }
    }

    var symbol: String {
        switch self {
        case .highlighter: "highlighter"
        case .pen: "pencil.tip"
        case .eraser: "eraser"
        case .lasso: "lasso"
        case .shapes: "square.on.circle"
        }
    }
}
