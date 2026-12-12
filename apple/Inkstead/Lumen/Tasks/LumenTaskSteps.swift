// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(InksteadCore)
import InksteadCore
import SwiftUI

struct LumenTaskSteps: View {
    let task: TaskEntry
    let model: TasksModel
    @Environment(LibraryStore.self) private var store

    static func editMessage(_ error: Error) -> String {
        guard let core = error as? InksteadError, case .InvalidArgument(let detail) = core else {
            return error.userMessage
        }
        // The FFI detail includes the error kind on current core builds.
        let prefix = "invalid argument: "
        let reason = detail.hasPrefix(prefix) ? String(detail.dropFirst(prefix.count)) : detail
        switch reason {
        case "step text cannot include task fields", "expected a single line of step text":
            return LumenTasksStrings.tr("Use a single line without task fields.")
        case "cannot append a visible step here":
            return LumenTasksStrings.tr("Open the note to add a step here.")
        default:
            return error.userMessage
        }
    }

    var body: some View {
        let access = LumenAccess(store)
        if !access.locked, store.backend === model.library, let backend = model.library as? CoreLibraryBackend {
            StepEditor(task: task, library: backend.library)
                .id(task.id)
                .id(task.path)
                .id(access)
        }
    }
}

private struct StepEditor: View {
    let task: TaskEntry
    let library: InkLibrary
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var snapshot: TaskSteps?
    @State private var draft = ""
    @State private var renaming: String?
    @State private var removing: TaskStep?
    @State private var failure: String?
    @State private var working = false
    @State private var pending: StepEdit?
    @State private var request = 0
    @State private var observedRevision: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(verbatim: LumenTasksStrings.tr("Steps"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let failure {
                Text(verbatim: failure).font(.footnote).foregroundStyle(colors.danger)
            }
            if let snapshot {
                ForEach(snapshot.steps, id: \.id) { step in
                    row(step)
                }
                InkTextField(Text(verbatim: LumenTasksStrings.tr("Step name")), text: $draft)
                    .accessibilityIdentifier("tasks.step.name")
                let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                InkButton(Text(verbatim: renaming == nil ? LumenTasksStrings.tr("Add step") : LumenTasksStrings.tr("Save step")),
                          variant: .secondary) {
                    submit(renaming.map { .rename(id: $0, text: text) } ?? .add(text: text))
                }
                .disabled(text.isEmpty)
                .accessibilityIdentifier("tasks.step.save")
                if renaming != nil {
                    InkButton(Text(k: "Cancel"), variant: .quiet) { resetDraft() }
                }
            } else if failure != nil {
                InkButton(Text(verbatim: LumenTasksStrings.tr("Reload steps")), variant: .secondary) { request += 1 }
            }
            if working { ProgressView() }
        }
        .disabled(working)
        .task(id: request) { await refresh() }
        .onChange(of: store.revision) { _, revision in
            guard !working, observedRevision != revision else { return }
            // A draft belongs to the revision the user saw. Let core reject a stale save.
            if draft.isEmpty, renaming == nil, removing == nil { request += 1 }
        }
        .inkAlert(
            Text(verbatim: LumenTasksStrings.tr("Remove step?")),
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            message: Text(verbatim: LumenTasksStrings.tr("Only this step is removed. Any nested lines stay in the note.")),
            actions: [
                InkAlertAction(Text(k: "Cancel"), role: .cancel),
                InkAlertAction(Text(verbatim: LumenTasksStrings.tr("Remove step")), role: .destructive) { [removing] in
                    if let removing { submit(.remove(id: removing.id)) }
                },
            ]
        )
    }

    private func row(_ step: TaskStep) -> some View {
        HStack(spacing: Tokens.Spacing.s2) {
            InkTapArea { submit(.setDone(id: step.id, done: !step.done)) } label: {
                HStack {
                    LumenTaskCheckbox(done: step.done)
                    Text(verbatim: step.text)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .strikethrough(step.done)
                }
                .frame(minHeight: Tokens.Size.hitTarget)
            }
            .accessibilityLabel(Text(verbatim: step.text))
            .accessibilityValue(Text(k: step.done ? "Done" : "Not done"))
            .accessibilityIdentifier("tasks.step.toggle")
            Spacer(minLength: 0)
            InkMenuButton {
                InkMenuItemButton(Text(verbatim: LumenTasksStrings.tr("Rename step")), systemImage: "pencil") {
                    draft = step.text
                    renaming = step.id
                }
                InkMenuItemButton(Text(verbatim: LumenTasksStrings.tr("Remove step")), systemImage: "trash", role: .destructive) {
                    removing = step
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            }
            .accessibilityLabel(Text(verbatim: LumenTasksStrings.tr("Edit step \\(step.text)")))
            .accessibilityIdentifier("tasks.step.edit")
        }
    }

    private func resetDraft() {
        draft = ""
        renaming = nil
    }

    private func submit(_ edit: StepEdit) {
        guard !working else { return }
        working = true
        pending = edit
        request += 1
    }

    private func refresh() async {
        let access = LumenAccess(store)
        let path = task.path, id = task.id, library = self.library
        let edit = pending, revision = snapshot?.revision
        pending = nil
        working = true
        let (error, read) = await Task.detached(priority: .userInitiated) {
            var editError: Error?
            if let edit, let revision {
                do {
                    try library.editTaskStep(path: path, taskId: id, revision: revision, edit: edit)
                } catch {
                    editError = error
                }
            }
            // Renaming a child can change its id. Never patch or replay a stale snapshot.
            return (editError, Result { try library.taskSteps(path: path, taskId: id) })
        }.value
        guard !Task.isCancelled, access == LumenAccess(store) else { return }
        working = false
        failure = error.map { LumenTaskSteps.editMessage($0) }
        switch read {
        case .success(let value): snapshot = value
        case .failure(let problem):
            snapshot = nil
            failure = problem.userMessage
        }
        if error?.userMessage.contains("note changed") == true || failure?.contains("note changed") == true {
            failure = LumenTasksStrings.tr("The note changed. Check the latest steps before editing again.")
            resetDraft()
        } else if error == nil, let edit {
            switch edit {
            case .add, .rename: resetDraft()
            case .remove, .setDone: break
            }
        }
        if edit != nil { store.changed() }
        observedRevision = store.revision
    }
}
#endif
