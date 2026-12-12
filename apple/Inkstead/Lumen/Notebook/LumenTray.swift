// SPDX-License-Identifier: GPL-3.0-or-later

import InkDesign
import Observation
import SwiftUI
import UIKit
#if canImport(InksteadCore)
import InksteadCore
#endif

// The Lumen pen tray's place (board pen.js `penRect`, `penZone`; spec UI-06), behind `LumenFlags.notebook`. The core
// decides: where a dropped tray lands (`toolbarSnap`, 48 pt) and the one synced position per device class
// (`InkLibrary.toolbarPosition`). This file only converts, lays out and remembers what the core said.

/// Strings of the Lumen notebook, in Lumen/Notebook/LumenNotebook.xcstrings (en, nl, ar), in the in-app language.
enum LumenNotebookStrings {
    static let table = "LumenNotebook"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

/// Where the pen tray sits: docked to an edge, or floating with its centre at `x`, `y` (fractions of the page area).
/// Left and right are the screen's, never mirrored in Arabic: the tray follows the writing hand (UI-06).
enum LumenTrayDock: Equatable, Hashable, Sendable {
    case top, bottom, left, right
    case floating(x: Double, y: Double)

    var isVertical: Bool { self == .left || self == .right }
    var isFloating: Bool { if case .floating = self { true } else { false } }

    /// The classic toolbar's place, for a device whose library has no Lumen position yet. Its bottom-centre tray
    /// (`.floating`) is the bottom dock.
    init(_ placement: ToolbarPlacement) {
        switch placement {
        case .top: self = .top
        case .left: self = .left
        case .right: self = .right
        case .floating: self = .bottom
        }
    }

    /// What VoiceOver says once the tray lands.
    var landedText: String {
        switch self {
        case .top: LumenNotebookStrings.tr("Pen tray docked at the top")
        case .bottom: LumenNotebookStrings.tr("Pen tray docked at the bottom")
        case .left: LumenNotebookStrings.tr("Pen tray docked on the left")
        case .right: LumenNotebookStrings.tr("Pen tray docked on the right")
        case .floating: LumenNotebookStrings.tr("Pen tray floating")
        }
    }
}

/// The device class a tray position belongs to: one for every iPad (even in a narrow window), one for every iPhone.
enum LumenTrayDeviceClass: String, Sendable {
    case tablet, phone

    static var current: LumenTrayDeviceClass { UIDevice.current.userInterfaceIdiom == .phone ? .phone : .tablet }
}

/// Where the synced tray positions are kept.
protocol LumenTrayPositionStore: AnyObject {
    func position(for deviceClass: LumenTrayDeviceClass) -> LumenTrayDock?
    func setPosition(_ dock: LumenTrayDock, for deviceClass: LumenTrayDeviceClass)
}

/// Positions held for this run only: the stub library and the tests.
final class LumenMemoryTrayStore: LumenTrayPositionStore {
    private var positions: [LumenTrayDeviceClass: LumenTrayDock] = [:]

    func position(for deviceClass: LumenTrayDeviceClass) -> LumenTrayDock? { positions[deviceClass] }
    func setPosition(_ dock: LumenTrayDock, for deviceClass: LumenTrayDeviceClass) { positions[deviceClass] = dock }
}

enum LumenTrayStores {
    /// The library's own store (synced through the core), or one for this run when the library has no core.
    static func store(for library: LibraryBackend) -> LumenTrayPositionStore {
        #if canImport(InksteadCore)
        if let core = library as? CoreLibraryBackend { return LumenCoreTrayStore(library: core.library) }
        #endif
        return fallback
    }

    private static let fallback = LumenMemoryTrayStore()
}

#if canImport(InksteadCore)
/// The position the core keeps per device class and syncs (`ui.toolbar.position.tablet`, `.phone`).
final class LumenCoreTrayStore: LumenTrayPositionStore {
    private let library: InkLibrary

    init(library: InkLibrary) {
        self.library = library
    }

    func position(for deviceClass: LumenTrayDeviceClass) -> LumenTrayDock? {
        ((try? library.toolbarPosition(deviceClass: deviceClass.core)) ?? nil).map(LumenTrayDock.init)
    }

    func setPosition(_ dock: LumenTrayDock, for deviceClass: LumenTrayDeviceClass) {
        try? library.setToolbarPosition(deviceClass: deviceClass.core, position: dock.core)
    }
}

extension LumenTrayDeviceClass {
    var core: DeviceClass { self == .phone ? .phone : .tablet }
}

extension LumenTrayDock {
    init(_ position: ToolbarPosition) {
        switch position {
        case .top: self = .top
        case .bottom: self = .bottom
        case .left: self = .left
        case .right: self = .right
        case .floating(let x, let y): self = .floating(x: x, y: y)
        }
    }

    var core: ToolbarPosition {
        switch self {
        case .top: .top
        case .bottom: .bottom
        case .left: .left
        case .right: .right
        case .floating(let x, let y): .floating(x: x, y: y)
        }
    }
}
#endif

/// The core's rule for a dropped tray. Nothing of it is worked out here.
enum LumenTraySnap {
    /// How close to an edge a dropped tray docks, in points (the core's 48).
    static var distance: Double {
        #if canImport(InksteadCore)
        toolbarSnapDistance()
        #else
        48
        #endif
    }

    /// Where a tray let go at `centre` (the finger, in the page area's points) lands.
    static func landing(centre: CGPoint, area: CGSize, tray: CGSize) -> LumenTrayDock {
        #if canImport(InksteadCore)
        LumenTrayDock(toolbarSnap(dropX: centre.x, dropY: centre.y, canvasWidth: area.width, canvasHeight: area.height,
                                  trayWidth: tray.width, trayHeight: tray.height, snapDistance: distance))
        #else
        // A build without the core keeps the tray at the bottom: the rule lives in the core only.
        .bottom
        #endif
    }
}

/// Where the tray's centre goes in a page area, for each dock (board pen.js `penRect`): docked trays keep `margin`
/// from their edge and sit in the middle of it; a floating one stays whole inside the margins.
enum LumenTrayLayout {
    static func margin(compact: Bool) -> CGFloat { compact ? 12 : 16 }

    static func centre(of dock: LumenTrayDock, area: CGSize, tray: CGSize, margin: CGFloat) -> CGPoint {
        let w = area.width, h = area.height
        let half = CGSize(width: tray.width / 2, height: tray.height / 2)
        switch dock {
        case .bottom: return CGPoint(x: w / 2, y: h - margin - half.height)
        case .top: return CGPoint(x: w / 2, y: margin + half.height)
        case .left: return CGPoint(x: margin + half.width, y: h / 2)
        case .right: return CGPoint(x: w - margin - half.width, y: h / 2)
        case .floating(let x, let y):
            func keep(_ at: CGFloat, _ halfSize: CGFloat, _ room: CGFloat) -> CGFloat {
                let low = margin + halfSize, high = room - margin - halfSize
                return high >= low ? min(max(at, low), high) : room / 2
            }
            return CGPoint(x: keep(x * w, half.width, w), y: keep(y * h, half.height, h))
        }
    }
}

extension LumenTrayLayout {
    /// The share of the page's height at the top and the bottom where a floating tray may start; between them is the
    /// text.
    static let edgeZone = 0.2

    /// Where the tray starts when an editor opens: where the core keeps it, but never floating over the middle of the
    /// page, where the text is (review 2, PDF must-fix 4). A floating place in the middle band starts at the bottom
    /// dock; one in the top or bottom zone stays. Only the start: the core's value isn't changed, and the tray floats
    /// there again once the person drags it.
    static func startDock(_ stored: LumenTrayDock) -> LumenTrayDock {
        guard case .floating(_, let y) = stored, y > edgeZone, y < 1 - edgeZone else { return stored }
        return .bottom
    }

    /// On a narrow desk the inspector floats. Measure the desk before applying
    /// either inset so opening the panel cannot change its own threshold.
    static func inspectorRoom(width: CGFloat, pageInsets: EdgeInsets) -> CGFloat {
        let panel = LumenNotebookInspector.width + 2 * Tokens.Spacing.s4
        let remaining = width - pageInsets.leading - pageInsets.trailing - panel
        return remaining >= width / 2 ? panel : 0
    }

    /// Allow a horizontal pan past the floating panel without moving the page at presentation.
    static func inspectorScrollRoom(floating: Bool, direction: LayoutDirection) -> UIEdgeInsets {
        guard floating else { return .zero }
        let panel = LumenNotebookInspector.width + 2 * Tokens.Spacing.s4
        return UIEdgeInsets(top: 0, left: direction == .rightToLeft ? panel : 0,
                            bottom: 0, right: direction == .leftToRight ? panel : 0)
    }

    /// The gap between a docked tray and the page beside it.
    static let pageGap: CGFloat = 8

    /// The room a docked tray keeps at its edge, so it never lies on the page's text (review 2, notebook must-fix 2):
    /// its margin, its thickness and a gap, at the screen's edge (left is left in Arabic too). A floating or folded
    /// tray keeps none: only a floating tray may overlap the page. A layout offset only; the kept position stays.
    static func reserved(by dock: LumenTrayDock, tray: CGSize, margin: CGFloat, folded: Bool) -> (top: CGFloat, left: CGFloat, bottom: CGFloat, right: CGFloat) {
        guard !folded, tray.width > 0, tray.height > 0 else { return (0, 0, 0, 0) }
        // The dock changes one layout before the new measurement arrives. Reserving the
        // old length as thickness would briefly collapse the page to a narrow strip.
        let across = min(tray.width, tray.height) + margin + pageGap
        switch dock {
        case .top: return (across, 0, 0, 0)
        case .bottom: return (0, 0, across, 0)
        case .left: return (0, across, 0, 0)
        case .right: return (0, 0, 0, across)
        case .floating: return (0, 0, 0, 0)
        }
    }

    /// `reserved` as the page's insets in `direction`: the screen's left is the trailing edge in Arabic.
    static func pageInsets(_ dock: LumenTrayDock, tray: CGSize, margin: CGFloat, folded: Bool,
                           direction: LayoutDirection) -> EdgeInsets {
        let room = reserved(by: dock, tray: tray, margin: margin, folded: folded)
        let rightToLeft = direction == .rightToLeft
        return EdgeInsets(top: room.top, leading: rightToLeft ? room.right : room.left,
                          bottom: room.bottom, trailing: rightToLeft ? room.left : room.right)
    }

    /// When the inspector floats over the trailing edge, reserve the opposite
    /// margin for the rail. The stored dock still controls dragging and closing.
    static func visibleInsets(_ insets: EdgeInsets, floatingInspector: Bool) -> EdgeInsets {
        guard floatingInspector, insets.trailing > 0 else { return insets }
        return EdgeInsets(top: insets.top, leading: insets.trailing, bottom: insets.bottom, trailing: 0)
    }

    static func visibleDock(_ dock: LumenTrayDock, floatingInspector: Bool, direction: LayoutDirection) -> LumenTrayDock {
        guard floatingInspector, dock.isVertical else { return dock }
        return direction == .rightToLeft ? .right : .left
    }

    /// A long row cannot clear the panel by moving sideways alone. Let its tools
    /// scroll in the space beside the panel, leaving the grip outside the scroll view.
    static func rowLimit(desk: CGRect, inspector: CGRect?, margin: CGFloat) -> CGFloat? {
        guard let inspector, desk.intersects(inspector) else { return nil }
        let room = max(inspector.minX - desk.minX, desk.maxX - inspector.maxX)
        return max(0, room - 2 * margin)
    }

    /// How far the tray moves sideways to stay clear of the inspector at `covered` (page area points, the screen's
    /// way round), so it stays whole beside the panel (board pen.js `penRect`). Only how it is drawn: the kept
    /// position doesn't change. A tray that doesn't reach under the panel stays; one too wide for the room left keeps
    /// to the far margin.
    static func clearing(_ covered: CGRect?, centre: CGPoint, tray: CGSize, area: CGSize, margin: CGFloat) -> CGFloat {
        guard let covered, !covered.isEmpty, tray.width > 0, tray.height > 0 else { return 0 }
        let frame = CGRect(x: centre.x - tray.width / 2, y: centre.y - tray.height / 2, width: tray.width, height: tray.height)
        guard frame.intersects(covered) else { return 0 }
        if covered.midX >= area.width / 2 {
            // The panel on the right: the tray ends a margin before it, but starts no closer than a margin to the left.
            return max(covered.minX - margin - frame.maxX, margin - frame.minX)
        } else {
            return min(covered.maxX + margin - frame.minX, area.width - margin - frame.maxX)
        }
    }
}

/// One editor's pen tray: where it is, whether it is folded, and a drag in progress. The position comes from the
/// library's store for this device class and goes back there once the tray lands.
@MainActor
@Observable
final class LumenTrayState {
    private(set) var dock: LumenTrayDock
    /// Folded into its active tool (a tap on the grip); a tap on that brings the tray back.
    var folded = false
    var fullPenBox = false
    var recent: [String] = []
    var highlights: [String] = []
    var fan: LumenFanLayout?
    var hover: ToolbarTool?
    /// How far the grip has moved the tray, while it is dragged.
    private(set) var drag: CGSize = .zero
    private(set) var isDragging = false
    /// The dock the tray would land in if let go now; nil while it would float.
    private(set) var hotDock: LumenTrayDock?
    /// The tray's measured size, for the snap and for the bars above a bottom tray.
    var traySize: CGSize = .zero

    /// A new measurement of the tray, in whole points. A size that changes by less than a point is the same size:
    /// the position depends on it, and a fraction that flips between two layouts would lay out without end.
    func measured(_ size: CGSize) {
        let whole = CGSize(width: size.width.rounded(), height: size.height.rounded())
        if whole != traySize { traySize = whole }
    }

    @ObservationIgnored private let store: LumenTrayPositionStore
    @ObservationIgnored private let deviceClass: LumenTrayDeviceClass

    init(store: LumenTrayPositionStore, deviceClass: LumenTrayDeviceClass = .current,
         classic: ToolbarPlacement = DisplaySettings.shared.toolbar.placement) {
        self.store = store
        self.deviceClass = deviceClass
        // Without a Lumen position yet, the tray starts where the classic toolbar was on this device; never floating
        // over the middle of the page.
        dock = LumenTrayLayout.startDock(store.position(for: deviceClass) ?? LumenTrayDock(classic))
    }

    /// The grip moved by `translation`, the finger now at `finger` in the page area: where the tray would land if
    /// let go there, from the core.
    func dragged(by translation: CGSize, finger: CGPoint, area: CGSize) {
        isDragging = true
        drag = translation
        let landing = LumenTraySnap.landing(centre: finger, area: area, tray: traySize)
        hotDock = landing.isFloating ? nil : landing
    }

    /// The grip was let go at `finger`: the core says where the tray lands (docked within 48 pt of an edge, else
    /// floating with its centre there), and that place is kept for this device class.
    @discardableResult
    func drop(finger: CGPoint, area: CGSize) -> LumenTrayDock {
        let landing = LumenTraySnap.landing(centre: finger, area: area, tray: traySize)
        place(landing)
        return landing
    }

    /// Puts the tray in `next` (a drop, or a VoiceOver action) and keeps it.
    func place(_ next: LumenTrayDock) {
        dock = next
        drag = .zero
        isDragging = false
        hotDock = nil
        folded = false
        store.setPosition(next, for: deviceClass)
    }

    /// The tray's centre now: its dock's place, plus the drag.
    func centre(area: CGSize, margin: CGFloat) -> CGPoint {
        let base = LumenTrayLayout.centre(of: dock, area: area, tray: traySize, margin: margin)
        return CGPoint(x: base.x + drag.width, y: base.y + drag.height)
    }
}

// MARK: - Settings › Toolbar

/// The five places Settings offers for the tray; a floating tray from there starts in the middle of the page.
enum LumenTrayChoice: String, CaseIterable, Identifiable, Hashable {
    case top, bottom, left, right, floating

    var id: String { rawValue }

    init(_ dock: LumenTrayDock) {
        switch dock {
        case .top: self = .top
        case .bottom: self = .bottom
        case .left: self = .left
        case .right: self = .right
        case .floating: self = .floating
        }
    }

    /// The dock this choice saves; `current` keeps a floating tray where it already floats.
    func dock(keeping current: LumenTrayDock) -> LumenTrayDock {
        switch self {
        case .top: .top
        case .bottom: .bottom
        case .left: .left
        case .right: .right
        case .floating: current.isFloating ? current : .floating(x: 0.5, y: 0.5)
        }
    }

    var title: String {
        switch self {
        case .top: DL.tr("Top")
        case .bottom: LumenNotebookStrings.tr("Bottom")
        case .left: DL.tr("Left")
        case .right: DL.tr("Right")
        case .floating: DL.tr("Floating")
        }
    }
}

/// Settings › Toolbar › Position in Lumen: where the pen tray sits, one place for every iPad and one for every iPhone,
/// synced through the core. The same place a drag of the tray's grip sets.
struct LumenTrayPositionSection: View {
    @Environment(LibraryStore.self) private var library: LibraryStore?
    @State private var dock: LumenTrayDock = .bottom
    @State private var store: LumenTrayPositionStore?

    var body: some View {
        Section {
            InkSegmentedControl(Text(verbatim: DL.tr("Toolbar position")), selection: Binding(
                get: { LumenTrayChoice(dock) },
                set: { choice in
                    let next = choice.dock(keeping: dock)
                    dock = next
                    store?.setPosition(next, for: .current)
                }
            ), segments: LumenTrayChoice.allCases.map { InkSegment($0, Text(verbatim: $0.title)) })
            .accessibilityIdentifier("toolbar.position")
        } header: {
            SettingsSectionHeader(Text(display: "Position"), scope: .followsYou)
        } footer: {
            Text(verbatim: LumenNotebookStrings.tr("Or drag the tray by its handle. Left and right stay on the same side of the screen in every language."))
        }
        .task {
            guard let backend = library?.backend else { return }
            let trayStore = LumenTrayStores.store(for: backend)
            store = trayStore
            dock = trayStore.position(for: .current) ?? LumenTrayDock(DisplaySettings.shared.toolbar.placement)
        }
    }
}
