// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(ActivityKit)
import ActivityKit
#endif
import SwiftUI
import UserNotifications

// The study timer (LRN-09) and focus mode (LRN-10) on iPad and iPhone.
//
// The timer itself lives in the core, as times in the synced study
// document, so a timer started on another device shows here too. This
// side draws the small floating timer, schedules the end signal as a
// local notification, keeps a Live Activity up to date where the system
// shows them, and settles phases that ended while the app was closed.

@MainActor
@Observable
final class StudyTimer {
    static let shared = StudyTimer()

    private(set) var state = TimerStateInfo()
    private(set) var settings = TimerSettingsInfo()
    @ObservationIgnored private var library: LibraryBackend?
    @ObservationIgnored private var ticking = false
    #if canImport(ActivityKit)
    @ObservationIgnored private var activity: Activity<StudyTimerAttributes>?
    #endif

    static let notificationID = "study-timer"

    init() {
        // The app lock went on or off: the Live Activity's subject follows.
        NotificationCenter.default.addObserver(forName: AppLockNames.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateActivity() }
        }
    }

    var isVisible: Bool { state.running || !state.next.isEmpty }

    /// Study is on screen with the timer in its title bar (F1): the floating timer over the library steps aside.
    var shownInBar = 0

    func attach(_ library: LibraryBackend?) {
        guard let library, library !== self.library else { return }
        self.library = library
        refresh()
        tick()
    }

    /// Reads the timer again (another device may have changed it).
    func refresh() {
        guard let study = library?.study else { return }
        settings = study.timerSettings()
        state = (try? study.timer(nowMs: Date().studyMs)) ?? TimerStateInfo()
        updateSignals()
    }

    /// Starts `focus`, a break or the stopwatch for `subject`.
    func start(_ phase: String, subject: String) {
        guard let study = library?.study else { return }
        requestNotifications()
        do {
            state = try study.timerStart(phase: phase, subject: subject, nowMs: Date().studyMs)
            if phase == "focus", UserDefaults.standard.bool(forKey: "study.focus.withTimer") {
                FocusMode.shared.isActive = true
            }
        } catch {
            return
        }
        updateSignals()
    }

    func pause() {
        state = (try? library?.study?.timerPause(nowMs: Date().studyMs)) ?? state
        updateSignals()
    }

    func resume() {
        state = (try? library?.study?.timerResume(nowMs: Date().studyMs)) ?? state
        updateSignals()
    }

    func stop() {
        _ = try? library?.study?.timerStop(nowMs: Date().studyMs)
        refresh()
    }

    func skip() {
        state = (try? library?.study?.timerSkip(nowMs: Date().studyMs)) ?? state
        updateSignals()
    }

    /// Settles a phase that ended (called when the countdown reaches 0
    /// and when the app comes back).
    func tick() {
        guard let study = library?.study, !ticking else { return }
        ticking = true
        defer { ticking = false }
        if let (next, ended) = try? study.timerTick(nowMs: Date().studyMs) {
            state = next
            if ended != nil { updateSignals() }
        }
    }

    /// Time left now (or elapsed for the stopwatch), in seconds.
    func display(at date: Date) -> Int {
        if state.phase == "stopwatch" {
            let base = Double(state.elapsedMs) / 1000
            return Int(state.paused ? base : base + date.timeIntervalSince(lastRead))
        }
        if state.paused { return Int(state.remainingMs / 1000) }
        return max(0, Int((Double(state.endsAtMs) / 1000 - date.timeIntervalSince1970).rounded(.up)))
    }

    @ObservationIgnored private var lastRead = Date()

    // MARK: Signals

    private func requestNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// The end signal, the Live Activity and the read time follow the state.
    private func updateSignals() {
        lastRead = Date()
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        if state.running, !state.paused, state.endsAtMs > 0 {
            let interval = Double(state.endsAtMs) / 1000 - Date().timeIntervalSince1970
            if interval > 1 {
                let content = UNMutableNotificationContent()
                content.title = state.phase == "focus" ? SL.tr("Focus block done") : SL.tr("Break is over")
                content.body = state.phase == "focus" ? SL.tr("Time for a break.") : SL.tr("Ready for the next block?")
                content.sound = UserDefaults.standard.flag("study.timer.sound", default: true) ? .default : nil
                content.interruptionLevel = .timeSensitive
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
                center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger))
            }
        }
        updateActivity()
    }

    private func updateActivity() {
        #if canImport(ActivityKit)
        let hidesNames = AppLockController.shared.value.on
        // A Live Activity can't change its subject: one that shows a name ends, also one from before the app last
        // quit, and a new one without it starts below.
        for old in Activity<StudyTimerAttributes>.activities
        where Self.mustEnd(subject: old.attributes.subject, hidesNames: hidesNames) {
            if old.id == activity?.id { activity = nil }
            Task { await old.end(nil, dismissalPolicy: .immediate) }
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard state.running, state.phase != "stopwatch" else {
            if let activity {
                Task { await activity.end(nil, dismissalPolicy: .immediate) }
                self.activity = nil
            }
            return
        }
        let content = StudyTimerAttributes.ContentState(
            phase: state.phase, endsAt: Date(studyMs: state.endsAtMs),
            pausedRemaining: state.paused ? Double(state.remainingMs) / 1000 : nil,
            block: state.block, longEvery: state.longEvery
        )
        if let activity {
            Task { await activity.update(ActivityContent(state: content, staleDate: nil)) }
        } else {
            let attributes = StudyTimerAttributes(
                subject: Self.activitySubject(state.subject, hidesNames: hidesNames), focusTitle: SL.tr("Focus"),
                breakTitle: SL.tr("Break"), pausedTitle: SL.tr("Paused")
            )
            activity = try? Activity.request(attributes: attributes, content: ActivityContent(state: content, staleDate: nil))
        }
        #endif
    }

    /// The subject the Live Activity shows: none while the app lock is on (UI-26).
    static func activitySubject(_ subject: String, hidesNames: Bool) -> String {
        hidesNames ? "" : subjectName(subject)
    }

    /// Whether a Live Activity that shows `subject` must go.
    static func mustEnd(subject: String, hidesNames: Bool) -> Bool { hidesNames && !subject.isEmpty }

    /// "Biology" for `Courses/Biology.ink`.
    static func subjectName(_ subject: String) -> String {
        let name = (subject as NSString).lastPathComponent
        for ext in [".ink", ".md", ".pdf", ".epub"] where name.hasSuffix(ext) {
            return String(name.dropLast(ext.count))
        }
        return name
    }

    static func phaseTitle(_ phase: String) -> String {
        switch phase {
        case "focus": SL.tr("Focus")
        case "short-break": SL.tr("Short break")
        case "long-break": SL.tr("Long break")
        case "stopwatch": SL.tr("Stopwatch")
        default: ""
        }
    }
}

/// Focus mode (LRN-10): only the note is left. Shared by the editors and
/// the review; the app's own notifications wait, except the timer's.
@MainActor
@Observable
final class FocusMode {
    static let shared = FocusMode()

    var isActive = false {
        didSet {
            UIApplication.shared.isIdleTimerDisabled = isActive
        }
    }
}

/// The small floating timer (flow 6 "Review" A4), dragged to any corner.
struct StudyTimerOverlay: ViewModifier {
    /// Over the library: hidden while Study shows the timer in its title bar.
    var yieldsToBar = false
    @Environment(\.inkColors) private var colors
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("study.timer.corner") private var corner = 3
    @State private var timer = StudyTimer.shared

    func body(content: Content) -> some View {
        content
            .overlay(alignment: alignment) {
                if timer.isVisible && !(yieldsToBar && timer.shownInBar > 0) {
                    pill
                        .padding(Tokens.Spacing.s4)
                        // Under the title bars, which have their buttons at the top.
                        .padding(.top, corner < 2 ? 56 : 0)
                        .padding(.bottom, corner >= 2 ? 72 : 0)
                        .gesture(DragGesture(minimumDistance: 20).onEnded { value in
                            let right = value.predictedEndLocation.x > value.startLocation.x
                            let down = value.predictedEndLocation.y > value.startLocation.y
                            let dx = abs(value.translation.width), dy = abs(value.translation.height)
                            var c = corner
                            if dx > 40 { c = (c & 2) | (right ? 1 : 0) }
                            if dy > 40 { c = (c & 1) | (down ? 2 : 0) }
                            corner = c
                        })
                        .transition(.inkPop())
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { timer.tick() }
            }
    }

    /// 0 top leading, 1 top trailing, 2 bottom leading, 3 bottom trailing
    /// (the default: clear of the title bars and the tool tray).
    private var alignment: Alignment {
        switch corner {
        case 0: .topLeading
        case 2: .bottomLeading
        case 3: .bottomTrailing
        default: .topTrailing
        }
    }

    private var pill: some View {
        let s = timer.state
        return TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = timer.display(at: context.date)
            HStack(spacing: Tokens.Spacing.s3) {
                if s.running {
                    ZStack {
                        Circle().stroke(colors.outlineStrong, lineWidth: 3)
                        Circle().trim(from: 0, to: progress(seconds))
                            .stroke(s.phase == "focus" ? colors.accent : StudyColors.of(colors).good, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 26, height: 26)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                            .font(.headline.monospacedDigit())
                        Text(subtitle(s)).font(.caption2).foregroundStyle(colors.onSurfaceMuted).lineLimit(wrappingAtLargeSizes: 1)
                    }
                    InkIconButton(Text(s.paused ? SL.tr("Resume") : SL.tr("Pause")), systemImage: s.paused ? "play.fill" : "pause.fill") {
                        s.paused ? timer.resume() : timer.pause()
                    }
                    .accessibilityIdentifier("timer.pause")
                } else {
                    Image(systemName: "timer")
                    Text(SL.tr("\(StudyTimer.phaseTitle(s.next)) next"))
                        .font(.subheadline)
                    InkButton(Text(s: "Start")) { timer.start(s.next, subject: s.subject) }
                }
            }
            .onChange(of: seconds) { _, value in
                if value == 0 && s.running && !s.paused && s.phase != "stopwatch" { timer.tick() }
            }
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(colors.surfaceRaised, in: Capsule())
        .overlay(Capsule().stroke(colors.outlineStrong))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .contextMenu {
            if s.running {
                InkMenuItemButton { timer.skip() } label: { SLabel("Skip to the next phase", systemImage: "forward.end") }
            }
            InkMenuItemButton(role: .destructive) { timer.stop() } label: { SLabel("Stop timer", systemImage: "stop") }
            InkMenuItemButton { FocusMode.shared.isActive.toggle() } label: {
                SLabel(FocusMode.shared.isActive ? "Leave focus" : "Focus", systemImage: "scope")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("timer.pill")
    }

    private func progress(_ seconds: Int) -> CGFloat {
        let s = timer.state
        guard s.durationMs > 0 else { return 1 }
        return CGFloat(seconds) / CGFloat(Double(s.durationMs) / 1000)
    }

    private func subtitle(_ s: TimerStateInfo) -> String {
        if s.phase == "focus" {
            let subject = StudyTimer.subjectName(s.subject)
            let block = SL.tr("Block \(s.block) of \(s.longEvery)")
            return subject.isEmpty ? block : "\(block) · \(subject)"
        }
        return StudyTimer.phaseTitle(s.phase)
    }
}

extension View {
    /// The floating study timer over this screen.
    func studyTimerOverlay(yieldsToBar: Bool = false) -> some View {
        modifier(StudyTimerOverlay(yieldsToBar: yieldsToBar))
    }
}

/// The small control to leave focus mode, in a corner (LRN-10 step 6).
struct LeaveFocusButton: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea {
            withInkAnimation(Tokens.Motion.bar) { FocusMode.shared.isActive = false }
        } label: {
            Label { Text(s: "Leave focus") } icon: { Image(systemName: "scope") }
                .font(.caption.weight(.medium))
                .padding(.horizontal, Tokens.Spacing.s3)
                .padding(.vertical, Tokens.Spacing.s2)
                .background(colors.surfaceRaised, in: Capsule())
        }
        .foregroundStyle(colors.onSurfaceMuted)
        .accessibilityIdentifier("focus.leave")
        .accessibilityAction(named: Text(s: "Show toolbar")) { FocusMode.shared.isActive = false }
    }
}
