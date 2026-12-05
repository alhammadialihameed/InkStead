// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// All that a quick note written while locked needs from the library. The editor gets only its model, never the
/// library.
@MainActor
struct LockedNoteFiles {
    var open: (String) throws -> NoteBackend
    /// What the file holds now, to see changes made outside; nil when it isn't there or can't be read. Also for an
    /// encrypted note, its sealed bytes as they are on disk.
    var data: (String) -> Data?
    /// Makes a new, empty quick note.
    var make: () throws -> LibraryEntry

    init(open: @escaping (String) throws -> NoteBackend, data: @escaping (String) -> Data?,
         make: @escaping () throws -> LibraryEntry) {
        self.open = open
        self.data = data
        self.make = make
    }

    init(library: LibraryBackend) {
        self.init(
            open: { try library.openNote($0) },
            fileURL: { library.fileURL(for: $0) },
            make: {
                guard let knowledge = library.knowledge else { throw LockedNoteProblem() }
                return try knowledge.quickCapture(kind: "note", via: "app")
            }
        )
    }

    /// How the app finds what a note's file holds: the bytes on disk, also for an encrypted note. The tests use this
    /// with their own disk.
    init(open: @escaping (String) throws -> NoteBackend, fileURL: @escaping (String) -> URL?,
         make: @escaping () throws -> LibraryEntry, read: @escaping (URL) -> Data? = { try? Data(contentsOf: $0) }) {
        self.init(open: open, data: { path in LockedNoteFiles.currentData(url: fileURL(path), read: read) }, make: make)
    }
}

extension LockedNoteFiles {
    /// What a note's file holds now, read from disk, also for an encrypted note: its sealed bytes. Opening the note
    /// again can't show a change made elsewhere, because the core gives back the note that's already open. The sealed
    /// bytes change with every save, so any change elsewhere shows; after this note's own save they're read again.
    /// Nil when it isn't there or can't be read, which counts as changed.
    static func currentData(url: URL?, read: (URL) -> Data? = { try? Data(contentsOf: $0) }) -> Data? {
        guard let url else { return nil }
        return read(url)
    }
}

/// The note can't be shown or saved safely.
struct LockedNoteProblem: Error {}

/// The text of one new quick note written while locked (UI-26). It saves only to that note. When the note has gone,
/// changed somewhere else (its file, or an edit from another device waiting in it), or another note has its name, the
/// text goes to a new note instead.
@MainActor
@Observable
final class LockedNoteModel {
    private(set) var text: String
    /// The last save failed. The text is still here.
    private(set) var failed = false
    /// The text went to a new note.
    private(set) var movedToNewNote = false
    /// Done was tapped and couldn't save; more typing, or a save that works, starts again.
    @ObservationIgnored var doneFailed = false

    @ObservationIgnored private let files: LockedNoteFiles
    @ObservationIgnored private let center: NotificationCenter
    @ObservationIgnored private var note: NoteBackend
    /// What the core's note should hold, and what its file held after the last save.
    @ObservationIgnored private var applied: String
    @ObservationIgnored private var fileData: Data
    @ObservationIgnored private var savedText: String
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored nonisolated(unsafe) private var observers: [NSObjectProtocol] = []

    /// Throws unless `entry` is a typed note that is still new: a note that already has text never shows here.
    /// `center` is where the app's own events come from; the tests pass their own.
    init(entry: LibraryEntry, files: LockedNoteFiles, center: NotificationCenter = .default) throws {
        let opened = try Self.openNew(entry, files: files)
        self.files = files
        self.center = center
        note = opened.note
        applied = opened.text
        savedText = opened.text
        text = opened.text
        fileData = opened.data
        for name in [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification,
                     UIApplication.willTerminateNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { _ = self?.save() }
            })
        }
    }

    deinit {
        for observer in observers { center.removeObserver(observer) }
    }

    private static func openNew(
        _ entry: LibraryEntry, files: LockedNoteFiles
    ) throws -> (note: NoteBackend, text: String, data: Data) {
        guard entry.kind == .note else { throw LockedNoteProblem() }
        let note = try files.open(entry.path)
        let text = note.text()
        guard note.path == entry.path, isNew(text), !note.hasRemoteEdits(),
              let data = files.data(entry.path) else { throw LockedNoteProblem() }
        return (note, text, data)
    }

    /// A new note holds nothing, or only its title.
    static func isNew(_ text: String) -> Bool {
        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return lines.isEmpty || (lines.count == 1 && lines[0].hasPrefix("# "))
    }

    func edited(_ newText: String) {
        guard newText != text else { return }
        text = newText
        doneFailed = false
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    /// Saves what was typed. False when it couldn't; the text stays here.
    @discardableResult
    func save() -> Bool {
        saveTask?.cancel()
        guard text != savedText else {
            failed = false
            doneFailed = false
            return true
        }
        do {
            if try !write() {
                // Once only, so a note that keeps changing doesn't make one new note after another.
                guard !movedToNewNote else { throw LockedNoteProblem() }
                let opened = try Self.openNew(try files.make(), files: files)
                note = opened.note
                applied = opened.text
                fileData = opened.data
                movedToNewNote = true
                guard try write() else { throw LockedNoteProblem() }
            }
            savedText = text
            failed = false
            doneFailed = false
            return true
        } catch {
            failed = true
            return false
        }
    }

    /// Writes the text to the note; false, with nothing written, when it isn't the same unchanged note any more.
    private func write() throws -> Bool {
        guard isSameNote, isFileUnchanged else { return false }
        if let change = TextDiff.replacement(from: applied as NSString, to: text as NSString) {
            try note.replace(start: change.range.location, length: change.range.length, with: change.text)
            applied = text
        }
        // Again with the new text: before, another new note could have held the same text.
        guard isSameNote, isFileUnchanged else { return false }
        try note.save()
        fileData = files.data(note.path) ?? Data(applied.utf8)
        return true
    }

    /// The note's path still opens this note. An open note keeps its path after it was deleted, also when another
    /// note takes its name; opened again, the path then gives that other note, or nothing.
    private var isSameNote: Bool {
        note.text() == applied && (try? files.open(note.path))?.text() == applied
    }

    /// Nothing else wrote the file, and no edit from another device waits in the open note. A save that failed at
    /// the end may have written the file already. A waiting edit isn't taken here: it stays for the note's editor.
    private var isFileUnchanged: Bool {
        guard !note.hasRemoteEdits(), let now = files.data(note.path) else { return false }
        return now == fileData || now == Data(applied.utf8)
    }
}

/// A quick note over the lock screen: its text and Done, and nothing else of the library. Provisional, until the owner
/// has seen it.
struct LockedNoteView: View {
    let model: LockedNoteModel
    let onDone: () -> Void

    @Environment(\.inkColors) private var colors

    private var message: String? {
        if model.failed { return EL.tr("This note couldn't be saved. Your text is still here. Try again.") }
        if model.movedToNewNote { return EL.tr("The note changed somewhere else, so your text is in a new note.") }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(spacing: Tokens.Spacing.s3) {
                Text(verbatim: EL.tr("Quick note"))
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                InkButton(variant: .quiet, action: onDone) { Text(verbatim: EL.tr("Done")) }
                    .accessibilityIdentifier("lockedNote.done")
            }
            if let message {
                Text(verbatim: message)
                    .font(.footnote)
                    .foregroundStyle(model.failed ? colors.danger : colors.onSurface)
                    .accessibilityIdentifier("lockedNote.message")
            }
            LockedNoteText(model: model, color: UIColor(colors.onSurface))
        }
        .padding(Tokens.Spacing.s4)
        .frame(maxWidth: 768, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .background(colors.surface.ignoresSafeArea())
        .onChange(of: message) { _, message in
            if let message { UIAccessibility.post(notification: .announcement, argument: message) }
        }
    }
}

private struct LockedNoteText: UIViewRepresentable {
    let model: LockedNoteModel
    let color: UIColor

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> LockedNoteTextView {
        let view = LockedNoteTextView(frame: .zero, textContainer: nil)
        view.limitToTyping()
        view.delegate = context.coordinator
        view.textDropDelegate = context.coordinator
        view.backgroundColor = .clear
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.alwaysBounceVertical = true
        view.accessibilityIdentifier = "lockedNote.text"
        view.accessibilityLabel = EL.tr("Quick note")
        view.text = model.text
        return view
    }

    func updateUIView(_ view: LockedNoteTextView, context: Context) {
        context.coordinator.model = model
        view.textColor = color
        // Another window shows the same note.
        if view.text != model.text { view.text = model.text }
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UITextDropDelegate {
        var model: LockedNoteModel

        init(model: LockedNoteModel) { self.model = model }

        func textViewDidChange(_ textView: UITextView) {
            model.edited(textView.text ?? "")
        }

        /// Nothing is dropped into it.
        func textDroppableView(_ textDroppableView: UIView & UITextDroppable,
                               proposalForDrop drop: UITextDropRequest) -> UITextDropProposal {
            UITextDropProposal(operation: .cancel)
        }
    }
}

/// A text view for typing only. Nothing in it opens another screen or takes the text out of the note: no copy, Look Up,
/// Translate, Share, Writing Tools, search, AutoFill or dragging.
final class LockedNoteTextView: UITextView {
    /// The only actions there are. Any other, also one a later iOS adds, is refused.
    static let allowedActions: Set<Selector> = [
        #selector(UIResponderStandardEditActions.paste(_:)),
        #selector(UIResponderStandardEditActions.select(_:)),
        #selector(UIResponderStandardEditActions.selectAll(_:)),
        #selector(UIResponderStandardEditActions.delete(_:)),
        Selector(("undo:")), Selector(("redo:")),
    ]

    func limitToTyping() {
        writingToolsBehavior = .none
        dataDetectorTypes = []
        allowsEditingTextAttributes = false
        isFindInteractionEnabled = false
        textDragInteraction?.isEnabled = false
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        Self.allowedActions.contains(action) && super.canPerformAction(action, withSender: sender)
    }

    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        for menu in [UIMenu.Identifier.lookup, .share, .learn, .replace, .find, .format, .autoFill] {
            builder.remove(menu: menu)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let window else { return }
        // The lock's window may not be key yet when the note shows.
        if !window.isKeyWindow { window.makeKey() }
        becomeFirstResponder()
        selectedRange = NSRange(location: (text as NSString).length, length: 0)
    }
}
