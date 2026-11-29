// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The system accessibility audit (`performAccessibilityAudit`) as the UI tests run it
/// (AccessibilityUITests, EditorAccessibilityAuditUITests): every issue is collected instead of
/// stopping at the first, so one run shows the whole list, and what the app doesn't own or
/// design/accessibility.md allows is left out.
enum AccessibilityAudit {
    /// Everything but the text size checks, which belong to the largest size.
    static let defaultSize: XCUIAccessibilityAuditType =
        XCUIAccessibilityAuditType.all.subtracting([.dynamicType, .textClipped])

    /// The text size checks, for the largest size.
    static let textSize: XCUIAccessibilityAuditType = [.dynamicType, .textClipped]

    /// Audits what is on screen now and returns one line per issue, each starting with `[screen]`.
    /// `allowedTruncation`: titles of bars that don't grow, read from the screen before the audit; they
    /// end in "…" and VoiceOver reads them whole. `contrastMeasured`: labels whose contrast was measured by
    /// hand. `barsCapText`: text in a navigation bar may stop growing. `wholeByHand`: ids of texts the audit
    /// reads as clipped that were checked whole on screen.
    @MainActor
    static func run(
        _ app: XCUIApplication, _ screen: String, types: XCUIAccessibilityAuditType = defaultSize,
        allowedTruncation: Set<String> = [], detectingTextOutsideElements: Bool = true,
        describingElementsOffScreen: Bool = true, contrastMeasured: Set<String> = [], barsCapText: Bool = false,
        wholeByHand: Set<String> = [], recheckingUnderKeyboard: Bool = true
    ) -> [String] {
        var found: [String] = []
        // Contrast issues on text under the on-screen keyboard: checked again once the keyboard is down.
        var underKeyboard: [String] = []
        let areas = visibleAreas(app)
        let bars = barsCapText ? app.navigationBars.allElementsBoundByIndex.map(\.frame).filter { $0.height > 0 } : []
        // The keyboard's suggestion bar (iPhone: three 134 x 44 cells, iPad: 166 x 42) is the system's, unlabeled
        // while it has no suggestions (b11, Ask during the recording).
        // With a hardware keyboard the iPad shows only that bar, at the window's foot, and no keyboard (b11c iPad,
        // Arabic: three 166 x 42 cells at y 751 in an 820 pt window): the foot, while a field has the keyboard.
        let keyboard = app.keyboards.firstMatch
        let window = app.windows.firstMatch.frame
        let typing = app.descendants(matching: .any).matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch.exists
        let keyboardArea: CGRect? = keyboard.exists ? keyboard.frame.insetBy(dx: 0, dy: -60)
            : typing ? CGRect(x: window.minX, y: window.maxY - 100, width: window.width, height: 100) : nil
        do {
            try app.performAccessibilityAudit(for: types) { issue in
                // Read the element once: a second read can come back empty.
                let element = issue.element.map { (type: $0.elementType, id: $0.identifier, label: $0.label, frame: $0.frame) }
                if ignored(issue.auditType, element.map { (type: $0.type, id: $0.id, label: $0.label) }, allowedTruncation) { return true }
                if !detectingTextOutsideElements, issue.auditType == .elementDetection, element == nil { return true }
                // A sheet's navigation bar doesn't grow: its title and buttons stop growing and end in "…", and a
                // long press shows a button whole in the Large Content Viewer (design/accessibility.md, HIG: Toolbars).
                if issue.auditType == .dynamicType || issue.auditType == .textClipped, let frame = element?.frame,
                   bars.contains(where: { $0.contains(CGPoint(x: frame.midX, y: frame.midY)) }) {
                    print("[\(screen)] \(issue.auditType) skipped, in a navigation bar: '\(element?.label ?? "")' \(frame)")
                    return true
                }
                if !describingElementsOffScreen, issue.auditType == .sufficientElementDescription, element == nil { return true }
                // Texts the audit calls clipped that are whole on screen at the audit, checked by hand (b11c iPhone,
                // largest text: screenshots at audit time in b11c-fails/iPhone-largest). Each wraps with fixedSize;
                // only these ids, and only when the frame is inside the window.
                if issue.auditType == .textClipped, let element, wholeByHand.contains(element.id),
                   window.contains(element.frame) {
                    print("[\(screen)] text clipped skipped, whole on screen (checked by hand): '\(element.id)' \(element.frame)")
                    return true
                }
                if issue.auditType == .sufficientElementDescription, let element, element.id.isEmpty, element.label.isEmpty,
                   let keyboardArea, keyboardArea.intersects(element.frame) {
                    print("[\(screen)] description skipped, the keyboard's bar: \(element.frame)")
                    return true
                }
                // Contrast is measured on what is on screen: text cut off by
                // the edge of a list, or under a bar's scroll edge effect,
                // reads as low contrast. Scrolled into view it passes.
                if issue.auditType == .contrast, let label = element?.label, contrastMeasured.contains(label) {
                    print("[\(screen)] contrast skipped, measured by hand: '\(label)'")
                    return true
                }
                if issue.auditType == .contrast, let frame = element?.frame, partlyHidden(frame, in: areas) {
                    print("[\(screen)] contrast skipped, not fully in view: '\(element?.label ?? "")' \(frame)")
                    return true
                }
                // Text behind the on-screen keyboard is not on screen: its contrast is the keyboard's glass over it (b12
                // iPad, Arabic: Save this web page opens with the address focused, and the PDF choice, Remember my
                // choice and the cookies note under the keyboard read as low contrast; the tokens are 7:1 or more).
                // Checked again with the keyboard down; only what still can't be reached is left out.
                if issue.auditType == .contrast, let element, keyboard.exists, keyboard.frame.height > 0,
                   keyboard.frame.intersects(element.frame) {
                    if recheckingUnderKeyboard {
                        underKeyboard.append(element.label)
                        print("[\(screen)] contrast under the keyboard, checked again with it down: '\(element.label)'")
                    } else {
                        print("[\(screen)] contrast skipped, still under the keyboard: '\(element.label)' \(element.frame)")
                    }
                    return true
                }
                // Without an element, the long description is all there is to go on.
                let what = element.map { "\($0.type.rawValue) '\($0.id)' '\($0.label)' \($0.frame)" } ?? issue.detailedDescription
                found.append("[\(screen)] \(issue.auditType): \(issue.compactDescription) — \(what)")
                return true
            }
        } catch {
            found.append("[\(screen)] audit failed: \(error)")
        }
        if !underKeyboard.isEmpty {
            if dismissKeyboard(app) {
                // Contrast only, and only those texts: the rest was audited with the keyboard up.
                let again = run(
                    app, screen, types: .contrast, allowedTruncation: allowedTruncation,
                    detectingTextOutsideElements: detectingTextOutsideElements,
                    describingElementsOffScreen: describingElementsOffScreen, contrastMeasured: contrastMeasured,
                    barsCapText: barsCapText, wholeByHand: wholeByHand, recheckingUnderKeyboard: false
                )
                found += again.filter { line in underKeyboard.contains { line.contains("'\($0)'") } }
            } else {
                for label in underKeyboard {
                    print("[\(screen)] contrast skipped, the keyboard did not go down: '\(label)'")
                }
            }
        }
        // What the audit saw, for the issues it found: contrast and clipping are read off the screen.
        if !found.isEmpty, recheckingUnderKeyboard {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "audit \(screen)"
            shot.lifetime = .keepAlways
            XCTContext.runActivity(named: "Audit screenshot: \(screen)") { $0.add(shot) }
        }
        return found
    }

    /// Puts the on-screen keyboard down without Return, which would submit the field (Save this web page saves).
    /// The iPad's hide-keyboard key is the bottom row's trailing key in every layout; on an iPhone, or if that key
    /// is not found, a tap on the sheet's title.
    @MainActor
    private static func dismissKeyboard(_ app: XCUIApplication) -> Bool {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.exists else { return true }
        func down() -> Bool { keyboard.waitForNonExistence(timeout: 2) || keyboard.frame.height == 0 }
        if UIDevice.current.userInterfaceIdiom == .pad {
            let keys = keyboard.descendants(matching: .any)
                .matching(NSPredicate(format: "elementType IN %@", [XCUIElement.ElementType.key, .button].map { NSNumber(value: $0.rawValue) }))
                .allElementsBoundByIndex.filter { $0.frame.height > 0 }
            if let bottom = keys.map(\.frame.maxY).max(),
               let hide = keys.filter({ abs($0.frame.maxY - bottom) < 4 }).max(by: { $0.frame.maxX < $1.frame.maxX }) {
                hide.tap()
                if down() { return true }
            }
        }
        let bar = app.navigationBars.allElementsBoundByIndex.last { $0.frame.height > 0 }
        if let bar {
            bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            if down() { return true }
        }
        // No drag on the sheet: a drag down can close it.
        return false
    }

    /// The part of each list and scroll view that no bar covers.
    @MainActor
    private static func visibleAreas(_ app: XCUIApplication) -> [CGRect] {
        let bars = app.navigationBars.allElementsBoundByIndex.map(\.frame)
        let lists = app.collectionViews.allElementsBoundByIndex + app.scrollViews.allElementsBoundByIndex
        // The sync card pinned at the sidebar's foot: the list scrolls on under it (r7 iPad: 'Trash' below the card).
        let card = app.buttons["sidebar.sync"].firstMatch
        let foot: CGRect? = card.exists && card.frame.height > 0 ? card.frame : nil
        return lists.map(\.frame).map { list -> CGRect in
            var area = list
            if let bar = bars.filter({ $0.intersects(list) }).map(\.maxY).max(), bar > list.minY {
                // The scroll edge effect reaches a little below the bar.
                let top = bar + 16
                area = CGRect(x: list.minX, y: top, width: list.width, height: max(0, list.maxY - top))
            }
            if let foot, foot.intersects(area), foot.minY > area.minY {
                area.size.height = max(0, foot.minY - area.minY)
            }
            return area
        }
    }

    /// Text in a list or scroll view but not wholly in its visible part.
    private static func partlyHidden(_ frame: CGRect, in areas: [CGRect]) -> Bool {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        // The innermost list the text sits in, if any.
        guard let list = areas.filter({ $0.insetBy(dx: 0, dy: -200).contains(center) && $0.minX <= frame.minX && $0.maxX >= frame.maxX })
            .min(by: { $0.width * $0.height < $1.width * $1.height }) else { return false }
        return !list.contains(frame)
    }

    /// System parts the app doesn't own (the status bar, the keyboard), and what
    /// design/accessibility.md allows: titles in bars that don't grow end in "…" (VoiceOver reads them
    /// whole), and the wordmark in the navigation bar stops growing at the first accessibility size.
    private static func ignored(
        _ type: XCUIAccessibilityAuditType, _ element: (type: XCUIElement.ElementType, id: String, label: String)?,
        _ allowedTruncation: Set<String>
    ) -> Bool {
        guard let element else { return false }
        if type == .textClipped, allowedTruncation.contains(element.label) { return true }
        if type == .dynamicType, element.label == "Inkstead" { return true }
        // The kind on a sample tile's cover grows, but not all the way.
        if type == .dynamicType, element.label == "Sample" { return true }
        // The editor's title bar is 60 pt: its page line and title stop growing at the largest standard size, as a
        // system bar's do (HIG: Toolbars, Large Content Viewer), and the Large Content Viewer shows them whole; the
        // audit reads that cap as partial support (r7). Only these two, by id; the test checks they stay in the bar.
        if type == .dynamicType, element.id == "editor.pageNumber" || element.id == "editor.title" { return true }
        return element.id.hasPrefix("UIStatusBar") || element.type == .key || element.type == .keyboard
    }
}
