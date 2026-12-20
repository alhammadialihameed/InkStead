// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The parts of the flow 8 settings groups that are more than a row: restoring
// a group's defaults, the theme cards, the pen test page, the lock screen
// preview, the keyboard shortcuts and the licenses.

// MARK: - Restore defaults

/// "Restore <group> defaults" (flow 8): puts back the defaults of the
/// settings shown in one group, and nothing else. The language, the app lock
/// itself and the library's place stay as they are.
enum SettingsRestore {
    /// The groups whose page has a restore link.
    static let groups: Set<SettingsGroup> = [
        .general, .appearance, .pen, .toolbar, .gestures, .markdown, .documents, .audio, .study, .sync, .backup, .privacy, .accessibility,
    ]

    /// The Markdown settings and their defaults, as Settings › Markdown shows them.
    static let markdownDefaults: [(String, Any)] = [
        ("markdown.renderMath", true), ("markdown.renderDiagrams", true), ("markdown.codeLineNumbers", false),
        ("markdown.codeWrap", false), ("markdown.tabWidth", 4), ("markdown.stackColumns", true),
    ]

    @MainActor
    static func restore(_ group: SettingsGroup, defaults: UserDefaults = .standard) {
        let settings = AppSettings.shared
        switch group {
        case .toolbar:
            DisplaySettings.shared.resetToolbar()
        case .markdown:
            // The blocks of a note; folders, templates and task files keep
            // where they are.
            let knowledge = KnowledgeSettings.shared
            for (key, value) in markdownDefaults {
                if let on = value as? Bool { knowledge.set(key, on) } else if let n = value as? Int { knowledge.set(key, n) }
            }
            // The editor for new and opened notes is Advanced again (#184); notes switched on
            // their own keep their choice.
            MarkdownEditorModeStore(defaults: defaults).restoreDefault()
        case .audio:
            // Recording, playback and transcription; the speech model that is
            // chosen stays chosen, and the AI keeps its provider.
            AudioSettings.shared.restoreDefaults()
            SpeechSettings.shared.restoreDefaults()
        case .sync:
            // This device's ways and alerts; sync itself stays on or off.
            LanPreference.isEnabled = true
            SyncStopAlert.isEnabled = false
        case .backup:
            // Done by the backup page, which holds the core's backup settings.
            break
        case .general:
            settings.setStartup(.lastNotebook)
            settings.setFlag(SyncedSetting.resume, true)
        case .appearance:
            settings.setTheme(.system)
            settings.setDarkPages(false)
            settings.setEyeComfort(EyeComfortValue())
            DisplaySettings.shared.setEyeComfortSunset(false)
            settings.setTextScale(TextScale.default)
            DisplaySettings.shared.setEink(false)
        case .pen:
            PenInputSettings.fingerDrawing = "automatic"
            PenInputSettings.palmSize = .medium
            UserDefaults.standard.removeObject(forKey: PenInputSettings.strokePredictionKey)
            PenPressure.set(.standard)
            let canvas = CanvasSettings.shared
            canvas.doubleTapAction = "system"
            canvas.squeezeAction = "palette"
            canvas.hoverPreview = true
        case .gestures:
            settings.setFlag(SyncedSetting.twoFingerTap, true)
            settings.setFlag(SyncedSetting.threeFingerTap, true)
            settings.setTapTimeout(.normal)
        case .documents:
            defaults.removeObject(forKey: "epub.themeChoice")
            defaults.removeObject(forKey: "epub.scroll")
            defaults.removeObject(forKey: DocumentPreferences.bookTextKey)
            defaults.removeObject(forKey: DocumentPreferences.pageTurnKey)
            defaults.removeObject(forKey: DocumentPreferences.pageStripKey)
            defaults.removeObject(forKey: DocumentPreferences.offerOCRKey)
            defaults.removeObject(forKey: DocumentPreferences.twoFingerTapKey)
        case .study:
            defaults.removeObject(forKey: "study.showScratch")
            defaults.removeObject(forKey: "study.showIntervals")
            settings.setFlag(SyncedSetting.showStreak, true)
            settings.setStudyReminder(nil)
            Task { await StudyReminder.apply(nil) }
        case .privacy:
            // One change, checked once if it weakens the lock (quick capture back on).
            let lock = AppLockController.shared
            Task { await lock.change(AppLockValue(on: lock.value.on, afterMinutes: AppLockAfter.immediately.rawValue, quickCapture: true)) }
        case .accessibility:
            DisplaySettings.shared.setContrast(.system)
            DisplaySettings.shared.setTransparency(.system)
            settings.setMotionChoice(.system)
            settings.setFlag(SyncedSetting.colorBlindMarks, false)
            settings.setFlag(SyncedSetting.readHandwriting, true)
            settings.setFlag(SyncedSetting.announceToolChanges, true)
            settings.setFlag(SyncedSetting.announceRemoteChanges, true)
            settings.setTextScale(TextScale.default)
            settings.setTapTimeout(.normal)
        default:
            break
        }
    }
}

/// The link at the foot of a group: "Restore General defaults", after a
/// confirmation that says only this group's settings go back.
struct RestoreDefaultsButton: View {
    let group: SettingsGroup
    /// What the page does besides: settings it holds itself.
    var onRestored: () -> Void = {}
    @Environment(\.inkColors) private var colors
    @State private var asking = false

    var body: some View {
        InkButton(L10n.tr("Restore \(group.title) defaults"), systemImage: "arrow.counterclockwise", variant: .quiet) {
            asking = true
        }
        .accessibilityIdentifier("settings.restore.\(group.rawValue)")
        // The Dialog element: Cancel and Restore.
        .inkAlert(
            Text(verbatim: AO.tr("Restore \(group.title) defaults?")),
            isPresented: $asking,
            message: Text(verbatim: AO.tr("Only the settings in \(group.title) go back to how they came. Your notes stay as they are.")),
            actions: [
                InkAlertAction(Text(verbatim: L10n.tr("Cancel")), role: .cancel),
                InkAlertAction(Text(verbatim: AO.tr("Restore"))) {
                    withInkAnimation(Tokens.Motion.crossfade) { SettingsRestore.restore(group) }
                    onRestored()
                    let done = AO.tr("Defaults restored for \(group.title)")
                    SettingsNotice.shared.show(done)
                    UIAccessibility.post(notification: .announcement, argument: done)
                },
            ]
        )
    }
}

// MARK: - Theme cards

/// Light, Paper, Dark and Match system as small pages (flow 8, Appearance).
struct ThemeCards: View {
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    private var settings: AppSettings { AppSettings.shared }

    var body: some View {
        // Four in a row while the names fit; from xLarge text the cards wrap
        // (two by two on a phone), so "Match system" isn't cut off.
        let minimum: CGFloat = typeSize.isAccessibilitySize ? 150 : (typeSize >= .xLarge ? 120 : 72)
        let columns = [GridItem(.adaptive(minimum: minimum), spacing: 12, alignment: .top)]
        LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            ForEach(AppTheme.allCases) { theme in
                card(theme)
            }
        }
        .padding(.vertical, 6)
    }

    private func card(_ theme: AppTheme) -> some View {
        let on = settings.theme == theme
        return InkTapArea(inList: true) {
            InkMotion.themeSwitch { settings.setTheme(theme) }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ThemePreview(theme: theme)
                    .aspectRatio(1.35, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(on ? colors.accent : colors.outline, lineWidth: on ? 2 : 1)
                    }
                HStack(spacing: 4) {
                    Text(theme.title)
                        .font(.subheadline.weight(on ? .semibold : .regular))
                        .foregroundStyle(on ? colors.accent : colors.onSurface)
                        .lineLimit(wrappingAtLargeSizes: 2)
                    Spacer(minLength: 0)
                    if on {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(colors.accent)
                            .accessibilityHidden(true)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("settings.theme.\(theme.rawValue)")
    }
}

/// A page with a few written lines in a theme's colors; Match system is half
/// light, half dark.
private struct ThemePreview: View {
    let theme: AppTheme

    var body: some View {
        switch theme {
        case .system:
            ZStack {
                page(Tokens.light)
                page(Tokens.dark)
                    .mask {
                        GeometryReader { proxy in
                            Path { path in
                                let w = proxy.size.width, h = proxy.size.height
                                path.move(to: CGPoint(x: w * 0.62, y: 0))
                                path.addLine(to: CGPoint(x: w, y: 0))
                                path.addLine(to: CGPoint(x: w, y: h))
                                path.addLine(to: CGPoint(x: w * 0.38, y: h))
                                path.closeSubpath()
                            }
                        }
                    }
            }
            .environment(\.layoutDirection, .leftToRight)
        case .light: page(Tokens.light)
        case .paper: page(Tokens.paper)
        case .dark: page(Tokens.dark)
        }
    }

    private func page(_ colors: Tokens.Color) -> some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack(alignment: .topLeading) {
                colors.surfaceRaised
                // A handwritten squiggle and a few lines.
                Path { path in
                    path.move(to: CGPoint(x: w * 0.14, y: h * 0.24))
                    path.addCurve(to: CGPoint(x: w * 0.42, y: h * 0.22),
                                  control1: CGPoint(x: w * 0.22, y: h * 0.08), control2: CGPoint(x: w * 0.3, y: h * 0.36))
                    path.addCurve(to: CGPoint(x: w * 0.62, y: h * 0.2),
                                  control1: CGPoint(x: w * 0.5, y: h * 0.1), control2: CGPoint(x: w * 0.56, y: h * 0.3))
                }
                .stroke(colors.onSurface, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                ForEach(0..<3) { i in
                    Capsule()
                        .fill(colors.surfaceRaised.mix(with: colors.onSurfaceMuted, by: 0.55))
                        .frame(width: w * (i == 2 ? 0.4 : 0.66), height: 2)
                        .offset(x: w * 0.14, y: h * (0.42 + Double(i) * 0.14))
                }
                Capsule()
                    .fill(colors.accent)
                    .frame(width: w * 0.24, height: 2)
                    .offset(x: w * 0.14, y: h * 0.84)
            }
        }
        // A page preview: its squiggle and lines don't mirror (UI-08 item 4).
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

// MARK: - Check your pen

/// The test page of flow 8: write and see the pressure, tilt and speed of
/// the pen as you go. A finger draws too, without pressure or tilt.
struct PenTestView: View {
    @Environment(\.inkColors) private var colors
    @State private var meter = PenMeter()
    @State private var clear = 0

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    HStack {
                        Text(verbatim: L10n.tr("Write here with your pen"))
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text(verbatim: meter.detected)
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityIdentifier("penTest.detected")
                    }
                    PenTestPad(meter: $meter, clear: clear, ink: UIColor(colors.onSurface), page: UIColor(colors.surfaceRaised))
                        .frame(minHeight: 280)
                        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m))
                        .overlay {
                            RoundedRectangle(cornerRadius: Tokens.Radius.m).strokeBorder(colors.outline)
                        }
                        .overlay {
                            if !meter.wrote {
                                Text(verbatim: L10n.tr("Write something, press lightly, then firmly"))
                                    .font(.footnote)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                    .allowsHitTesting(false)
                            }
                        }
                        .accessibilityLabel(Text(verbatim: L10n.tr("Write here with your pen")))
                        .accessibilityIdentifier("penTest.pad")
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Tokens.Spacing.s3) { meters }
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) { meters }
                    }
                }
                .padding(.vertical, 6)
            } footer: {
                // No Apple Pencil on an iPhone: only the speed shows there (flow 8, check-pen-phone).
                Text(verbatim: DeviceName.isPad
                    ? L10n.tr("A finger draws without pressure or tilt. Pressure and tilt need Apple Pencil.")
                    : L10n.tr("No pen on iPhone: write with a finger. Only speed shows."))
            }
            Section {
                InkButton(variant: .quietDanger, role: .destructive) {
                    clear += 1
                    meter = PenMeter()
                } label: {
                    Text(verbatim: L10n.tr("Clear"))
                }
                .accessibilityIdentifier("penTest.clear")
            }
        }
        .navigationTitle(Text(verbatim: L10n.tr("Check your pen")))
        // The system back button stays; only the back swipe is off, as a
        // stroke across the pad would otherwise swipe the page away.
        .background(BackSwipeOff().frame(width: 0, height: 0).accessibilityHidden(true))
    }

    @ViewBuilder private var meters: some View {
        gauge(L10n.tr("Pressure"), meter.pressure.map { "\(L10n.number(Int(($0 * 100).rounded()))) %" }, fraction: meter.pressure)
        gauge(L10n.tr("Tilt"), meter.tilt.map { "\(L10n.number(Int($0.rounded())))°" }, fraction: meter.tilt.map { $0 / 90 })
        gauge(L10n.tr("Speed"), meter.speed.map { "\(L10n.number(Int($0.rounded()))) pt/s" }, fraction: meter.speed.map { min($0 / 2000, 1) })
    }

    private func gauge(_ title: String, _ value: String?, fraction: Double?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(verbatim: title).font(.footnote.weight(.semibold))
                Spacer(minLength: Tokens.Spacing.s2)
                Text(verbatim: value ?? "–")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            ProgressView(value: fraction ?? 0)
                .tint(colors.accent)
        }
        .frame(minWidth: 140)
        .accessibilityElement(children: .combine)
    }
}

/// What the test page last measured; nil where the touch can't say.
struct PenMeter: Equatable {
    var pressure: Double?
    /// Degrees from upright: 0 is straight up, 90 flat on the glass.
    var tilt: Double?
    var speed: Double?
    var wrote = false
    var pencil = false

    var detected: String {
        guard wrote else { return L10n.tr("Waiting for the pen") }
        return pencil ? L10n.tr("Apple Pencil detected") : L10n.tr("Finger: no pressure or tilt")
    }

    /// The reading of one touch sample.
    static func reading(force: CGFloat, maximumForce: CGFloat, altitude: CGFloat, isPencil: Bool, speed: Double) -> PenMeter {
        guard isPencil else { return PenMeter(pressure: nil, tilt: nil, speed: speed, wrote: true, pencil: false) }
        let pressure = maximumForce > 0 ? min(max(Double(force / maximumForce), 0), 1) : nil
        let tilt = 90 - Double(altitude) * 180 / .pi
        return PenMeter(pressure: pressure, tilt: min(max(tilt, 0), 90), speed: speed, wrote: true, pencil: true)
    }
}

private struct PenTestPad: UIViewRepresentable {
    @Binding var meter: PenMeter
    let clear: Int
    let ink: UIColor
    let page: UIColor

    func makeUIView(context: Context) -> PadView {
        let view = PadView()
        view.onMeter = { meter = $0 }
        return view
    }

    func updateUIView(_ view: PadView, context: Context) {
        view.ink = ink
        view.backgroundColor = page
        if view.cleared != clear {
            view.cleared = clear
            view.clearAll()
        }
    }

    final class PadView: UIView {
        var ink: UIColor = .label { didSet { setNeedsDisplay() } }
        var cleared = 0
        var onMeter: ((PenMeter) -> Void)?
        private var segments: [(CGPoint, CGPoint, CGFloat)] = []
        private var last: (point: CGPoint, time: TimeInterval)?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isMultipleTouchEnabled = false
            contentMode = .redraw
            isAccessibilityElement = true
            accessibilityTraits = .allowsDirectInteraction
            // A recognizer that starts at the first touch, so the list around
            // the pad does not take a stroke for a scroll.
            let draw = DrawRecognizer()
            draw.pad = self
            addGestureRecognizer(draw)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        func clearAll() {
            segments.removeAll()
            setNeedsDisplay()
        }

        fileprivate func began(_ touch: UITouch) {
            last = (touch.location(in: self), touch.timestamp)
            report(touch, speed: 0)
        }

        fileprivate func moved(_ touch: UITouch, event: UIEvent) {
            for sample in event.coalescedTouches(for: touch) ?? [touch] {
                let point = sample.location(in: self)
                guard let from = last else { continue }
                let distance = hypot(point.x - from.point.x, point.y - from.point.y)
                let time = max(sample.timestamp - from.time, 0.001)
                // The line follows this device's pressure curve, as new strokes do.
                let pressure = sample.type == .pencil && sample.maximumPossibleForce > 0
                    ? CGFloat(PenPressure.pencil(force: sample.force, maximum: sample.maximumPossibleForce)) : 0.5
                segments.append((from.point, point, 1 + pressure * 5))
                last = (point, sample.timestamp)
                report(sample, speed: Double(distance) / time)
            }
            setNeedsDisplay()
        }

        fileprivate func ended() { last = nil }

        private func report(_ touch: UITouch, speed: Double) {
            onMeter?(PenMeter.reading(
                force: touch.force, maximumForce: touch.maximumPossibleForce, altitude: touch.altitudeAngle,
                isPencil: touch.type == .pencil, speed: speed
            ))
        }

        override func draw(_ rect: CGRect) {
            guard let context = UIGraphicsGetCurrentContext() else { return }
            context.setLineCap(.round)
            context.setStrokeColor(ink.cgColor)
            for (from, to, width) in segments {
                context.setLineWidth(width)
                context.move(to: from)
                context.addLine(to: to)
                context.strokePath()
            }
        }
    }
}

/// Hands the pad every touch from the first one on.
private final class DrawRecognizer: UIGestureRecognizer {
    weak var pad: PenTestPad.PadView?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first else { return }
        pad?.began(touch)
        state = .began
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first else { return }
        pad?.moved(touch, event: event)
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        pad?.ended()
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        pad?.ended()
        state = .cancelled
    }
}

// MARK: - Lock screen preview

/// "Preview lock screen" (flow 8, preview-lock): the blank screen with the
/// mark that the app switcher and a locked Inkstead show, and Done.
struct LockScreenPreview: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            VStack(spacing: Tokens.Spacing.s6) {
                AppLockShield()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Text(verbatim: L10n.tr("Anyone looking at the app switcher or a locked Inkstead sees only this. No titles, no pages."))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
                    .padding(.horizontal, Tokens.Spacing.s6)
                    .padding(.bottom, Tokens.Spacing.s8)
            }
            .background(colors.surface.ignoresSafeArea())
            .navigationTitle(Text(verbatim: L10n.tr("Preview lock screen")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(action: { dismiss() }) {
                        Text("Done")
                            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("lockPreview.back")
                }
            }
        }
        .accessibilityIdentifier("lockPreview")
    }
}

// MARK: - What leaves this device

/// Settings › Privacy › What leaves this device (flow 8, set-privacy-data;
/// spec 10 PLT-13): per feature, what can leave the device and when, each
/// opening its own settings.
enum PrivacyData {
    enum Target: Equatable {
        case group(SettingsGroup)
        case page(SettingsPage)
        case crashReports
        /// Nothing leaves: no page to open.
        case info
    }

    struct Row: Identifiable {
        let id: String
        let title: String
        let detail: String
        let target: Target
    }

    static var rows: [Row] {
        [
            Row(id: "sync", title: L10n.tr("Sync"), detail: L10n.tr("Encrypted pieces, only to the way you chose"), target: .group(.sync)),
            Row(id: "ai", title: AIL10n.tr("AI"), detail: L10n.tr("With your own key: only the text you ask about"), target: .page(.ai)),
            Row(id: "crash", title: CL.tr("Crash reports"), detail: L10n.tr("Only when you send one"), target: .crashReports),
            Row(id: "speech", title: SpeechL10n.tr("Speech"), detail: L10n.tr("Never: transcripts are made on this device"), target: .info),
        ]
    }
}

struct PrivacyDataView: View {
    @Environment(\.inkColors) private var colors
    @Environment(\.selectSettingsGroup) private var select

    var body: some View {
        List {
            Section {
                ForEach(PrivacyData.rows) { row in
                    item(row)
                        .accessibilityIdentifier("privacyData.\(row.id)")
                }
            } header: {
                Text(verbatim: L10n.tr("Inkstead has no analytics and no tracking. This is everything that can leave this device, and when."))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .textCase(nil)
                    .padding(.bottom, Tokens.Spacing.s2)
            }
        }
        .navigationTitle(Text(verbatim: L10n.tr("What leaves this device")))
    }

    @ViewBuilder private func item(_ row: PrivacyData.Row) -> some View {
        let label = SettingLabel(Text(verbatim: row.title), detail: Text(verbatim: row.detail))
        switch row.target {
        case .group(let group):
            InkTapArea(inList: true) {
                select(group)
            } label: {
                HStack {
                    label
                    Spacer(minLength: Tokens.Spacing.s3)
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
        case .page(let page):
            NavigationLink(value: SettingsRoute.page(page)) { label }
        case .crashReports:
            NavigationLink {
                CrashReportsSettingsView().settingsDone()
            } label: {
                HStack {
                    label
                    Spacer(minLength: Tokens.Spacing.s3)
                    Text(verbatim: CrashCenter.shared.setting.title)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
        case .info:
            label
                .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Keyboard shortcuts

/// The keyboard shortcuts the app has, by where they work.
enum KeyboardShortcutList {
    struct Shortcut: Identifiable {
        let keys: String
        let title: String
        var id: String { keys + title }
    }

    struct Place: Identifiable {
        let title: String
        let shortcuts: [Shortcut]
        var id: String { title }
    }

    static var places: [Place] {
        [
            Place(title: L10n.tr("Library"), shortcuts: [
                Shortcut(keys: "⌘O", title: L10n.tr("Quick switcher")),
                Shortcut(keys: "⇧⌘F", title: L10n.tr("Search")),
                Shortcut(keys: "⌘,", title: L10n.tr("Settings")),
            ]),
            Place(title: L10n.tr("Notebooks"), shortcuts: [
                Shortcut(keys: "⌘Z", title: L10n.tr("Undo")),
                Shortcut(keys: "⇧⌘Z", title: L10n.tr("Redo")),
                Shortcut(keys: "⇧⌘F", title: L10n.tr("Focus mode")),
            ]),
            Place(title: L10n.tr("Markdown"), shortcuts: [
                Shortcut(keys: "⌘Z", title: L10n.tr("Undo")),
                Shortcut(keys: "⇧⌘Z", title: L10n.tr("Redo")),
                Shortcut(keys: "⌘B", title: L10n.tr("Bold")),
                Shortcut(keys: "⌘I", title: L10n.tr("Italic")),
                Shortcut(keys: "⌘K", title: L10n.tr("Link")),
                Shortcut(keys: "⌘E", title: L10n.tr("Switch view")),
                Shortcut(keys: "⌘T", title: L10n.tr("Insert a template")),
                Shortcut(keys: "⇥", title: L10n.tr("Indent")),
                Shortcut(keys: "⇧⇥", title: L10n.tr("Outdent")),
            ]),
            Place(title: L10n.tr("PDF and ePub"), shortcuts: [
                Shortcut(keys: "⌘F", title: L10n.tr("Find")),
                Shortcut(keys: "⌘D", title: L10n.tr("Bookmark this page")),
            ]),
            Place(title: L10n.tr("Study"), shortcuts: [
                Shortcut(keys: L10n.tr("Space"), title: L10n.tr("Show the answer")),
                Shortcut(keys: "1–4", title: L10n.tr("Rate the card")),
                Shortcut(keys: "U", title: L10n.tr("Undo")),
                Shortcut(keys: "E", title: L10n.tr("Edit card")),
                Shortcut(keys: "S", title: L10n.tr("Suspend card")),
            ]),
        ]
    }

    static var count: Int { places.reduce(0) { $0 + $1.shortcuts.count } }
}

struct KeyboardShortcutsView: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        List {
            ForEach(KeyboardShortcutList.places) { place in
                Section {
                    ForEach(place.shortcuts) { shortcut in
                        HStack {
                            Text(verbatim: shortcut.title)
                            Spacer()
                            Text(verbatim: shortcut.keys)
                                .font(.subheadline.monospaced().weight(.medium))
                                .foregroundStyle(colors.onSurface)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 6))
                                // Keys read the same way in every language.
                                .environment(\.layoutDirection, .leftToRight)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    SettingsSectionHeader(Text(verbatim: place.title))
                }
            }
            Section {
            } footer: {
                Text(verbatim: L10n.tr("Hold the Command key on a keyboard to see the shortcuts of the screen you are on."))
            }
        }
        .navigationTitle(Text(verbatim: L10n.tr("Keyboard shortcuts")))
    }
}

// MARK: - Licenses

/// The third-party work the app ships, as the repository records it: the
/// fonts, the emoji of the stickers, the ePub reader and, in builds with
/// PDFium, PDFium and the libraries inside it.
enum LicenseList {
    struct Entry: Identifiable, Hashable {
        let name: String
        let license: String
        /// The license text's file in the app bundle, if it ships one.
        let file: String?
        var id: String { file ?? name }
    }

    static var entries: [Entry] {
        var list = [
            Entry(name: "Literata", license: "SIL Open Font License 1.1", file: "OFL-Literata.txt"),
            Entry(name: "Markazi Text", license: "SIL Open Font License 1.1", file: "OFL-MarkaziText.txt"),
            Entry(name: "Caveat", license: "SIL Open Font License 1.1", file: "OFL-Caveat.txt"),
            Entry(name: "Twemoji", license: "CC BY 4.0", file: "TWEMOJI-LICENSE.txt"),
            Entry(name: "Readium Swift Toolkit", license: "BSD 3-Clause", file: nil),
            // The six pairing words (SYN-06), kept in the core.
            Entry(name: "EFF short word list", license: "CC BY 3.0 US", file: nil),
        ]
        list += pdfiumEntries
        return list
    }

    /// PDFium and its parts, from the license folder the PDFium build ships.
    static var pdfiumEntries: [Entry] {
        guard let folder = Bundle.main.url(forResource: "PDFium-licenses", withExtension: nil),
              let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        let names = [
            "pdfium.txt": "PDFium", "abseil.txt": "Abseil", "agg23.txt": "Anti-Grain Geometry 2.3",
            "fast_float.txt": "fast_float", "freetype.txt": "FreeType", "icu.txt": "ICU", "lcms.txt": "Little CMS",
            "libjpeg_turbo.ijg": "libjpeg-turbo (IJG)", "libjpeg_turbo.md": "libjpeg-turbo", "libopenjpeg.txt": "OpenJPEG",
            "libpng.txt": "libpng", "libtiff.txt": "LibTIFF", "llvm-libc.txt": "LLVM libc", "simdutf.txt": "simdutf",
            "zlib.txt": "zlib",
        ]
        let sorted = files.sorted { ($0 == "pdfium.txt" ? 0 : 1, $0) < ($1 == "pdfium.txt" ? 0 : 1, $1) }
        return sorted.map { file in
            let name = names[file] ?? (file as NSString).deletingPathExtension
            return Entry(name: name, license: L10n.tr("Part of PDFium"), file: "PDFium-licenses/" + file)
        }
    }

    static func text(_ entry: Entry) -> String? {
        guard let file = entry.file else { return nil }
        let url = Bundle.main.bundleURL.appendingPathComponent(file)
        return (try? String(contentsOf: url, encoding: .utf8)) ?? (try? String(contentsOf: url, encoding: .isoLatin1))
    }
}

struct LicensesView: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        List {
            Section {
                ForEach(LicenseList.entries) { entry in
                    if let text = LicenseList.text(entry) {
                        NavigationLink {
                            ScrollView {
                                Text(verbatim: text)
                                    .font(.footnote.monospaced())
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding()
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                            .navigationTitle(Text(verbatim: entry.name))
                            .settingsDone()
                        } label: {
                            row(entry)
                        }
                    } else {
                        row(entry)
                    }
                }
            } footer: {
                Text(verbatim: L10n.tr("Inkstead itself is free software under the GNU General Public License, version 3 or later."))
            }
            // The core's Rust crates, from core/Cargo.lock (tools/licenses).
            if !CoreCrates.all.isEmpty {
                Section {
                    ForEach(CoreCrates.all) { crate in
                        row(LicenseList.Entry(name: "\(crate.name) \(crate.version)", license: crate.license, file: nil))
                    }
                } header: {
                    Text(verbatim: AO.tr("Inkstead core, in Rust") + " · " + L10n.number(CoreCrates.all.count))
                } footer: {
                    Text(verbatim: AO.tr("From core/Cargo.lock. Each crate keeps its own license."))
                }
                .accessibilityIdentifier("licenses.core")
            }
        }
        .navigationTitle(Text(verbatim: L10n.tr("Licenses")))
    }

    private func row(_ entry: LicenseList.Entry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: entry.name)
            Text(verbatim: entry.license)
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Turns off the navigation controller's back swipe while its page shows,
/// and on again when it goes (Settings › Pen and handwriting › Test page).
private struct BackSwipeOff: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            setSwipe(false)
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            setSwipe(true)
        }

        private func setSwipe(_ on: Bool) {
            navigationController?.interactivePopGestureRecognizer?.isEnabled = on
            // iOS 26 also goes back on a swipe anywhere in the page.
            if #available(iOS 26, *) {
                navigationController?.interactiveContentPopGestureRecognizer?.isEnabled = on
            }
        }
    }
}
