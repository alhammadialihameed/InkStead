// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit

// Sticky notes (PAG-26, docs/spec/tools/sticky-notes.md): Insert › Sticky note, a tap opens a folded
// note and a tap elsewhere folds it back, a double tap or a pen tap on an open note types in it, and
// Ungroup turns it into loose text and ink. The core keeps the note's box, its text and its ink.

/// The note settings of this device: the last color used, and whether new notes start folded
/// (PAG-26 Settings; synced settings follow with the Settings screen).
enum StickySettings {
    private static let colorKey = "sticky.lastColor"
    private static let foldedKey = "sticky.startFolded"

    static var lastColor: String {
        get {
            let saved = UserDefaults.standard.string(forKey: colorKey) ?? ""
            return StickyNote.colors.contains(saved) ? saved : StickyNote.colors[0]
        }
        set { UserDefaults.standard.set(newValue, forKey: colorKey) }
    }

    static var startFolded: Bool {
        get { UserDefaults.standard.bool(forKey: foldedKey) }
        set { UserDefaults.standard.set(newValue, forKey: foldedKey) }
    }
}

extension NotebookEditorModel {
    /// Insert › Sticky note: a 60 mm note in the last color used, where the person tapped or in the
    /// middle of the view.
    @discardableResult
    func insertStickyNote(at point: CGPoint? = nil) -> InkObject? {
        let side = StickyNote.side
        let at = point.map { CGPoint(x: $0.x - side / 2, y: $0.y - side / 2) }
            ?? CGPoint(x: defaultInsertPoint.x - side / 2 + 60, y: defaultInsertPoint.y)
        let json = InkObject.json(type: "sticky", rect: CGRect(origin: at, size: CGSize(width: side, height: side)), extra: [
            "color": StickySettings.lastColor, "folded": StickySettings.startFolded, "children": [Any](),
        ])
        return addObject(json, select: false)
    }

    /// Opens or folds a note; opening by a tap remembers to fold it back on the next tap elsewhere.
    func setStickyFolded(_ object: InkObject, folded: Bool, byTap: Bool = false) {
        guard object.isSticky, !object.locked, !isReadOnly else { return }
        stickyOpenedByTap = !folded && byTap ? object.id : nil
        updateObject(object.id, ["folded": folded])
    }

    /// A paper color for the selected notes; the next new note takes it too.
    func setStickyColor(_ ids: [String], color: String) {
        guard StickyNote.colors.contains(color) else { return }
        StickySettings.lastColor = color
        for id in ids { updateObject(id, ["color": color]) }
    }

    /// Ungroup (the lasso bar): the note's text and pictures become loose objects, its ink loose ink.
    func ungroupSticky(_ id: String) {
        guard let board else { return }
        clearSelection()
        do {
            applyCanvasChange(try board.ungroupSticky(id))
        } catch {
            report(error)
        }
    }

    /// A tap on the page (any tool, not drawing): opens a folded note under it, and folds back the
    /// note a tap opened when the tap is elsewhere. Returns whether the tap did something.
    func stickyTap(objects: [InkObject]) -> Bool {
        let note = objects.last { $0.isSticky }
        if let opened = stickyOpenedByTap, note?.id != opened {
            stickyOpenedByTap = nil
            if let current = canvas?.pageView.object(opened), StickyNote(current)?.folded == false {
                updateObject(opened, ["folded": true])
            }
        }
        guard let note, let info = StickyNote(note), info.folded else { return false }
        setStickyFolded(note, folded: false, byTap: true)
        return true
    }

    /// A double tap on an open note types in it, instead of zooming.
    func canvasDoubleTap(at point: CGPoint) -> Bool {
        guard hasCanvas, !isReadOnly, let canvas else { return false }
        let hit = canvasHit(at: point, radius: 2)
        let note = hit.objects.compactMap { canvas.pageView.object($0) }
            .last { $0.isSticky && StickyNote($0)?.folded == false }
        guard let note else { return false }
        beginStickyEditing(note)
        return true
    }

    /// Typing in an open note (a double tap, or a pen tap as in a text box).
    func beginStickyEditing(_ object: InkObject) {
        guard object.isSticky, StickyNote(object)?.folded == false, !isReadOnly else { return }
        guard !object.locked else {
            toast = EditorToast(message: CanvasL10n.tr("This sticky note is locked"))
            return
        }
        beginEditing(object, cell: nil)
    }
}
