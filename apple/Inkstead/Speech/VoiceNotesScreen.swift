// SPDX-License-Identifier: GPL-3.0-or-later

import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Voice notes (AUD-07): conversations of voice, text and photo messages,
/// each a Markdown note in `Voice notes/`. The sidebar place on iPad and
/// the Voice tab on iPhone.
struct VoiceNotesScreen: View {
    @Environment(LibraryStore.self) private var store
    var body: some View {
        if LumenVoice.isOn {
            let access = LumenAccess(store)
            if !access.locked { VoiceNotesContent().id(access) }
        } else {
            VoiceNotesContent()
        }
    }
}

private struct VoiceNotesContent: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var model: VoiceNotesModel?
    @State private var loadedAccess: LumenAccess?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showsThread = false
    @State private var focusedMessage: String?

    var body: some View {
        Group {
            if let model, !LumenVoice.isOn || loadedAccess == LumenAccess(store) {
                let browser = VoiceConversationView(model: model, showsThread: $showsThread, focusedMessage: $focusedMessage)
                if LumenVoice.pushesThread(sizeClass) {
                    browser.navigationDestination(isPresented: $showsThread) {
                        if loadedAccess == LumenAccess(store) {
                            let title = model.currentConversation.map { $0.isInbox ? SpeechL10n.tr("Inbox") : $0.title }
                            VoiceConversationView(model: model, showsThread: $showsThread,
                                                  focusedMessage: $focusedMessage, isDestination: true)
                                .navigationTitle(Text(verbatim: title ?? LumenVoiceStrings.tr("Voice")))
                                .navigationBarTitleDisplayMode(.inline)
                                .background(colors.surfaceSunken)
                        }
                    }
                } else {
                    browser
                }
            } else {
                PlaceholderScreen(section: .voiceNotes)
            }
        }
        .background(colors.surface)
        .navigationTitle(LumenVoice.isOn ? Text(verbatim: "") : Text(LibrarySection.voiceNotes.title))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.hidesTabsPill = !LumenVoice.isOn }
        .onDisappear { store.hidesTabsPill = false }
        .task(id: LumenAccess(store)) {
            let access = LumenAccess(store)
            guard !access.locked else { model = nil; return }
            // Popping a conversation brings the same browser back, including its search and drafts.
            let previous = LumenVoice.isOn && loadedAccess == access ? model : nil
            let next = previous ?? VoiceNotesModel(backend: store.backend)
            model = next
            loadedAccess = access
            await next?.load()
            guard LumenVoice.isOn, !Task.isCancelled, access == LumenAccess(store) else { return }
            if previous == nil, let path = VoiceNoteRecorder.shared.conversation {
                await next?.select(path)
                showsThread = true
            }
            if VoiceNotesRequest.recordOnOpen { showsThread = true }
        }

    }
}

private struct VoiceConversationView: View {
    var controlContrast = LumenControlContrast()
    @Bindable var model: VoiceNotesModel

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var recordings = false
    @Binding var showsThread: Bool
    @Binding var focusedMessage: String?
    var isDestination = false
    @State private var showsNewConversation = false
    @State private var newTitle = ""
    @State private var editing: InkVoiceMessage?
    @State private var retranscribing: InkVoiceMessage?
    @Environment(\.horizontalSizeClass) private var phoneSizeClass
    @State private var moving: InkVoiceMessage?
    @State private var deleting: InkVoiceMessage?
    @State private var showsSpeechSettings = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var behindThread: Bool {
        LumenVoice.pushesThread(phoneSizeClass) && showsThread && !isDestination
    }

    private var queue: SpeechQueue { .shared }
    private var recorder: VoiceNoteRecorder { .shared }

    var body: some View {
        Group {
            if isDestination {
                thread(split: false)
            } else if LumenVoice.isOn {
                #if canImport(InksteadCore)
                if recordings {
                    LumenRecordings(model: model) { id in
                        focusedMessage = id
                        showsThread = true
                        recordings = false
                    }
                    .id(store.revision)
                    .id(model.current)
                } else {
                    browser
                }
                #else
                browser
                #endif
            } else {
                classic
            }
        }
        .onChange(of: queue.revision) { _, _ in
            if !behindThread { Task { await model.load() } }
        }
        .onChange(of: model.notice) { _, notice in
            guard !behindThread, let notice else { return }
            model.notice = nil
            store.show(notice)
        }
        .onChange(of: queue.notice) { _, notice in
            guard !behindThread, let notice else { return }
            queue.notice = nil
            store.show(notice)
        }
        .onDisappear { VoicePlayer.shared.stop() }
        .toolbar {
            #if canImport(InksteadCore)
            if LumenVoice.isOn, model.isLoaded, !isDestination {
                ToolbarItem(placement: .topBarTrailing) {
                    InkBarButton { recordings.toggle() } label: {
                        Label(recordings ? LumenVoiceStrings.tr("Conversations") : LumenVoiceStrings.tr("Recordings"),
                              systemImage: recordings ? "bubble.left.and.bubble.right" : "waveform")
                    }
                    .accessibilityIdentifier("voice.recordings")
                }
            }
            #endif
            ToolbarItem(placement: .topBarTrailing) {
                InkBarButton {
                    showsSpeechSettings = true
                } label: {
                    Label { Text(speech: "Speech settings") } icon: { Image(systemName: "waveform.badge.mic") }
                }
                .accessibilityIdentifier("voice.speechSettings")
            }
        }
        .inkAlert(
            Text(speech: "New conversation"),
            isPresented: $showsNewConversation,
            message: Text(speech: "For example per course or project."),
            actions: [
                InkAlertAction(Text(verbatim: L10n.tr("Cancel")), role: .cancel),
                InkAlertAction(Text(verbatim: SpeechL10n.tr("Create"))) { Task {
                    await model.createConversation(newTitle)
                    if LumenVoice.isOn && model.notice == nil { model.searchQuery = ""; showsThread = true }
                } },
            ],
            field: AnyView(InkTextField(Text(verbatim: SpeechL10n.tr("Name")), text: $newTitle))
        )
        .inkAlert(
            Text(speech: "Delete this message?"),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            message: Text(speech: "Its audio and transcript go to the trash."),
            actions: [
                InkAlertAction(Text(verbatim: L10n.tr("Cancel")), role: .cancel) { deleting = nil },
                // The alert clears `deleting` as it closes, before the action runs: the message is taken here.
                InkAlertAction(Text(verbatim: SpeechL10n.tr("Delete")), role: .destructive) { [target = deleting] in
                    if let target { model.delete(target) }
                    deleting = nil
                },
            ]
        )
        .sheet(item: $editing) { message in
            EditMessageSheet(
                model: model, message: message, actions: phoneSizeClass == .compact ? phoneActions(for: message) : []
            ) { model.edit(message, text: $0) }
            .inkThemed()
        }
        // Transcribe again (flow 5 `voice-retranscribe-ipad`, `voice-retranscribe`).
        .sheet(item: $retranscribing) { message in
            TranscribeAgainSheet(model: model, message: message)
                .inkThemed()
        }
        .sheet(item: $moving) { message in
            MoveToNoteSheet(model: model, message: message) { path in
                store.show(SpeechL10n.format("Moved to %@.", (path as NSString).lastPathComponent))
            }
            .inkThemed()
        }
        .sheet(isPresented: $showsSpeechSettings) {
            NavigationStack {
                SpeechSettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            InkBarButton(L10n.tr("Done")) { showsSpeechSettings = false }
                        }
                    }
            }
            .environment(store)
            .inkThemed()
        }
    }

    private var browser: some View {
        GeometryReader { proxy in
            let pushed = LumenVoice.pushesThread(phoneSizeClass)
            let split = !pushed && proxy.size.width >= 680 && !typeSize.isAccessibilitySize
            HStack(spacing: 0) {
                if pushed || split || !showsThread {
                    LumenVoiceBrowser(model: model, split: split, create: {
                        newTitle = ""
                        showsNewConversation = true
                    }, open: { path in
                        Task {
                            await model.select(path)
                            showsThread = true
                        }
                    })
                    .frame(width: split ? min(330, proxy.size.width * 0.39) : nil)
                    if split { Divider() }
                }
                if !pushed && (split || showsThread) {
                    thread(split: split)
                }
            }
            .background(colors.surfaceSunken)
        }
        .task(id: store.revision) { await model.loadRecordings() }
    }

    private var classic: some View {
        VStack(spacing: 0) {
            // The title is in the navigation bar (flow 5 `voice`): no header of its own.
            InkSearchField(
                Text(speech: "Search voice notes"),
                text: $model.searchQuery,
                cancelLabel: Text("Cancel"),
                fieldIdentifier: "voice.search"
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, horizontalPadding)
            .padding(.top, Tokens.Spacing.s2)
            .padding(.bottom, Tokens.Spacing.s1)
            chips
            Rectangle().fill(colors.outline).frame(height: 1)
            messageList
            VoiceComposer(model: model)
        }
    }

    private func thread(split: Bool) -> some View {
        VStack(spacing: 0) {
            if !isDestination {
                HStack(spacing: 8) {
                    if !split {
                        InkIconButton(LumenVoiceStrings.tr("Conversations"), systemImage: "chevron.backward") {
                            VoicePlayer.shared.stop()
                            showsThread = false
                        }
                        .disabled(recorder.isRecording)
                        .accessibilityIdentifier("voice.back")
                    }
                    if let conversation = model.currentConversation {
                        Text(verbatim: conversation.isInbox ? SpeechL10n.tr("Inbox") : conversation.title)
                            .font(.title2.bold()).lineLimit(wrappingAtLargeSizes: 2)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
            }
            if let current = model.currentConversation {
                if !split && !model.trimmedSearchQuery.isEmpty {
                    InkSearchField(Text(speech: "Search voice notes"), text: $model.searchQuery,
                                   cancelLabel: Text("Cancel"), fieldIdentifier: "voice.search", softFill: !controlContrast.needsEdge)
                        .padding(.horizontal, 16)
                }
                messageList.id(current.path)
                VoiceComposer(model: model).id(current.path)
            } else if model.isLoaded {
                Spacer()
                if !model.canCreate {
                    InkButton(EL.tr("Unlock encrypted notes")) { store.encryptionPrompt = .unlock(then: nil) }
                }
                Spacer()
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Chips

    @Environment(\.horizontalSizeClass) private var sizeClass
    /// The prototype's 32 pt on a tablet, the usual margin on a phone.
    private var horizontalPadding: CGFloat { sizeClass == .regular ? Tokens.Spacing.s8 : Tokens.Spacing.s4 }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s2) {
                ForEach(model.conversations) { conversation in
                    let selected = conversation.path == model.current
                    InkTapArea {
                        Task { await model.select(conversation.path) }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: conversation.isInbox ? "tray" : "bubble.left")
                                .font(.footnote)
                                .accessibilityHidden(true)
                            Text(verbatim: conversation.isInbox ? SpeechL10n.tr("Inbox") : conversation.title)
                                .font(.footnote.weight(.semibold))
                                .lineLimit(1)
                            Text(verbatim: "\(conversation.messages)")
                                .font(.footnote.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                        .foregroundStyle(selected ? colors.accent : colors.onSurface)
                        .padding(.leading, 10)
                        .padding(.trailing, 12)
                        .frame(minHeight: 34)
                        .background(Capsule().fill(selected ? colors.surfaceRaised : .clear))
                        .overlay(Capsule().strokeBorder(selected ? colors.accent : colors.outline, lineWidth: selected ? 1.5 : 1))
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("voice.conversation")
                }
                // New conversation is the last chip (flow 5 `voice`).
                InkTapArea {
                    newTitle = ""
                    showsNewConversation = true
                } label: {
                    Label { Text(speech: "New conversation") } icon: { Image(systemName: "plus") }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .overlay(Capsule().strokeBorder(colors.outline, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("voice.newConversation")
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 2)
        }
    }

    // MARK: Messages

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: Tokens.Spacing.s3) {
                    if model.isLoaded, model.messages.isEmpty {
                        emptyState
                    } else if model.isLoaded, model.filteredMessages.isEmpty, !model.trimmedSearchQuery.isEmpty {
                        searchEmptyState
                    }
                    ForEach(model.filteredDays, id: \.day) { day in
                        HStack(spacing: Tokens.Spacing.s3) {
                            Rectangle().fill(colors.outline).frame(height: 1)
                            Text(verbatim: VoiceNotesModel.dayTitle(day.day))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(colors.onSurfaceMuted)
                                .fixedSize()
                                .accessibilityAddTraits(.isHeader)
                            Rectangle().fill(colors.outline).frame(height: 1)
                        }
                        .padding(.vertical, Tokens.Spacing.s1)
                        ForEach(day.messages) { message in
                            VoiceMessageRow(
                                model: model, message: message, onDownloadModel: { showsSpeechSettings = true },
                                moreMenu: AnyView(menu(for: message)),
                                // R15: on a phone Message options opens one sheet with the text and the actions.
                                onOptions: phoneSizeClass == .compact ? { editing = message } : nil
                            )
                            .id(message.id)
                            .contextMenu { menu(for: message) }
                        }
                    }
                    if recorder.isRecording, recorder.conversation == model.current {
                        VoiceLiveCard(live: recorder.live, elapsedMs: recorder.elapsedMs)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .transition(.inkSlide(.bottom))
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, sizeClass == .regular && !LumenVoice.isOn ? 40 : Tokens.Spacing.s4)
                .padding(.top, 20)
                .padding(.bottom, 10)
            }
            .background(colors.surfaceSunken)
            .onChange(of: recorder.live) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.messages.count) { old, new in
                guard new > old else { return }
                withAnimation(InkMotion.movement(Tokens.Motion.scroll)) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
            .onChange(of: model.current) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
            .onAppear {
                if let focusedMessage {
                    proxy.scrollTo(focusedMessage, anchor: .center)
                    self.focusedMessage = nil
                } else {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            if LumenVoice.isOn {
                LumenEmptyMicrophone()
            } else {
                Image(systemName: "mic").font(.largeTitle).foregroundStyle(colors.accent)
            }
            Text(speech: "Say it, and it is written down")
                .font(LumenVoice.isOn ? .title3.bold() : .reading(.title3, weight: .semibold))
                .foregroundStyle(colors.onSurface)
            Text(speech: "Hold the microphone to record a voice note. It is transcribed on this device; nothing leaves it.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .frame(maxWidth: 360)
        .padding(.vertical, Tokens.Spacing.s12)
    }

    private var searchEmptyState: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            InkEmptyState(
                systemImage: "magnifyingglass",
                title: Text(speech: "No voice notes found"),
                message: Text(speech: "Try another word, date, or conversation.")
            )
            InkButton(SpeechL10n.tr("Clear search"), variant: .secondary) {
                model.searchQuery = ""
            }
            .accessibilityIdentifier("voice.search.clear")
        }
        .padding(.vertical, Tokens.Spacing.s8)
        .accessibilityIdentifier("voice.search.empty")
    }

    /// Message options (flow 5 `voice-menu`): Edit transcript, Copy text, Make task, Move to note, Transcribe again,
    /// then Delete.
    @ViewBuilder
    private func menu(for message: InkVoiceMessage) -> some View {
        // Menu items: in the message's context menu and its More menu.
        InkMenuItemButton {
            editing = message
        } label: {
            Label {
                Text(speech: message.kind == .voice ? "Edit transcript" : "Edit")
            } icon: { Image(systemName: "pencil") }
        }
        if !message.text.isEmpty {
            InkMenuItemButton {
                UIPasteboard.general.string = message.text
                store.show(SpeechL10n.tr("Text copied."))
            } label: {
                Label { Text(speech: "Copy text") } icon: { Image(systemName: "doc.on.doc") }
            }
            InkMenuItemButton {
                if model.makeTask(message) { store.show(SpeechL10n.tr("Added to todo.txt.")) }
            } label: {
                Label { Text(speech: "Make task") } icon: { Image(systemName: "checkmark.square") }
            }
        }
        InkMenuItemButton {
            moving = message
        } label: {
            Label { Text(speech: "Move to note") } icon: { Image(systemName: ReaderIcons.moveTo) }
        }
        if message.kind == .voice {
            InkMenuItemButton {
                retranscribing = message
            } label: {
                Label { Text(speech: "Transcribe again") } icon: { Image(systemName: "arrow.clockwise") }
            }
        }
        Divider()
        InkMenuItemButton(role: .destructive) {
            deleting = message
        } label: {
            Label { Text(speech: "Delete") } icon: { Image(systemName: "trash") }
        }
    }

    /// The actions under the text in the phone's sheet (R15), in Message options' order. Each closes the sheet
    /// first; a sheet or alert that follows opens once it is gone.
    private func phoneActions(for message: InkVoiceMessage) -> [VoiceSheetAction] {
        func after(_ then: @escaping () -> Void) -> () -> Void {
            {
                editing = nil
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(450))
                    then()
                }
            }
        }
        var out: [VoiceSheetAction] = []
        if !message.text.isEmpty {
            out.append(VoiceSheetAction(id: "copy", title: Text(speech: "Copy text"), systemImage: "doc.on.doc") {
                UIPasteboard.general.string = message.text
                store.show(SpeechL10n.tr("Text copied."))
            })
            out.append(VoiceSheetAction(id: "task", title: Text(speech: "Make task"), systemImage: "checkmark.square") {
                if model.makeTask(message) { store.show(SpeechL10n.tr("Added to todo.txt.")) }
            })
        }
        out.append(VoiceSheetAction(id: "move", title: Text(speech: "Move to note"), systemImage: "arrow.right.doc.on.clipboard",
                                    perform: after { moving = message }))
        if message.kind == .voice {
            out.append(VoiceSheetAction(id: "again", title: Text(speech: "Transcribe again"), systemImage: "arrow.clockwise",
                                        perform: after { retranscribing = message }))
        }
        out.append(VoiceSheetAction(id: "delete", title: Text(speech: "Delete"), systemImage: "trash", destructive: true,
                                    perform: after { deleting = message }))
        return out
    }
}

// MARK: - A message

private struct VoiceMessageRow: View {
    let model: VoiceNotesModel
    let message: InkVoiceMessage
    let onDownloadModel: () -> Void
    let moreMenu: AnyView
    var onOptions: (() -> Void)?

    @Environment(\.inkColors) private var colors

    var body: some View {
        switch message.kind {
        case .text where LumenVoice.isOn:
            HStack {
                Spacer(minLength: Tokens.Spacing.s4)
                VStack(alignment: .trailing, spacing: 6) {
                    Text(verbatim: message.text)
                        .font(.body.weight(.medium)).foregroundStyle(colors.onSurface)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: VoiceNotesModel.time(message.date))
                        .font(.caption.monospacedDigit()).foregroundStyle(colors.onSurfaceMuted)
                }
                .padding(14)
                .frame(maxWidth: 430)
                .modifier(VoiceBubbleSurface())
            }
            .accessibilityElement(children: .combine)
        case .text:
            // A typed note: the text with its time after it, on the accent's
            // light tint (flow 5, Voice).
            HStack {
                (Text(verbatim: message.text)
                    .font(.reading(.body))
                    .foregroundStyle(colors.onSurface)
                    + Text(verbatim: "  " + SpeechL10n.format("%@ · Typed", VoiceNotesModel.time(message.date)))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted))
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(colors.accentContainer))
                    .frame(maxWidth: 520, alignment: .leading)
                Spacer(minLength: Tokens.Spacing.s8)
            }
            .accessibilityElement(children: .combine)
        case .photo:
            HStack {
                Spacer(minLength: Tokens.Spacing.s12)
                VStack(alignment: .trailing, spacing: Tokens.Spacing.s1) {
                    if let url = model.fileURL(message.photoPath), let image = UIImage(contentsOfFile: url.path) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 280, maxHeight: 280)
                            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
                            .accessibilityLabel(Text(speech: "Photo"))
                    } else {
                        Label { Text(speech: "Photo not on this device yet") } icon: { Image(systemName: "photo") }
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    if !message.text.isEmpty {
                        Text(verbatim: message.text).font(.reading(.body))
                    }
                    Text(verbatim: SpeechL10n.format("%@ · Photo", VoiceNotesModel.time(message.date)))
                        .font(.caption2)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .padding(Tokens.Spacing.s2)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline))
            }
        case .voice:
            HStack {
                VoiceBubble(model: model, message: message, onDownloadModel: onDownloadModel, moreMenu: moreMenu, onOptions: onOptions)
                Spacer(minLength: Tokens.Spacing.s8)
            }
        }
    }
}

private struct VoiceBubble: View {
    let model: VoiceNotesModel
    let message: InkVoiceMessage
    let onDownloadModel: () -> Void
    let moreMenu: AnyView
    var onOptions: (() -> Void)?

    @Environment(\.inkColors) private var colors

    private var player: VoicePlayer { .shared }
    private var url: URL? { model.fileURL(message.audioPath) }
    private var isCurrent: Bool { player.messageID == message.id }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: 10) {
                let playing = isCurrent && player.isPlaying
                InkTapArea {
                    guard let url else { return }
                    model.reloadTranscript(message)
                    player.toggle(message.id, url: url)
                } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(url == nil ? colors.onSurfaceMuted : (playing || LumenVoice.isOn ? colors.onAccentFill : colors.accent))
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(playing || (LumenVoice.isOn && url != nil) ? colors.accentFill : colors.accentContainer))
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Circle())
                }
                .padding(-3)
                .disabled(url == nil)
                .accessibilityLabel(Text(speech: playing ? "Pause" : "Play"))
                .accessibilityIdentifier("voice.play")
                bars
                Text(verbatim: duration)
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize()
                Group {
                    if let onOptions {
                        InkTapArea(action: onOptions) { optionsIcon }
                    } else {
                        InkMenuButton { moreMenu } label: { optionsIcon }
                    }
                }
                .accessibilityLabel(Text(speech: "Message options"))
                .accessibilityIdentifier("voice.more")
            }
            transcript
                .padding(.leading, 4)
            Text(verbatim: meta)
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.leading, 4)
        }
        .padding(.leading, 12)
        .padding(.trailing, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: 520, alignment: .leading)
        .modifier(VoiceBubbleSurface())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: SpeechL10n.format("Voice note, %@", AudioTime.clock(message.durationMs))))
    }

    private var bars: some View {
        let values = url.flatMap { Waveform.shared.bars(for: message.id, path: $0.path) } ?? []
        let progress = isCurrent && message.durationMs > 0 ? Double(player.positionMs) / Double(message.durationMs) : 0
        return GeometryReader { geo in
            HStack(alignment: .center, spacing: 2) {
                if values.isEmpty || values.allSatisfy({ $0 == 0.15 }) {
                    ProgressView(value: progress)
                } else {
                ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                    Capsule()
                        .fill(Double(index) / Double(values.count) < progress ? colors.accent : colors.onSurfaceMuted)
                        .frame(width: 3, height: max(4, CGFloat(value) * geo.size.height))
                        .frame(maxWidth: .infinity)
                }
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { point in
                guard let url, message.durationMs > 0, geo.size.width > 0 else { return }
                let fraction = min(1, max(0, point.x / geo.size.width))
                player.seek(message.id, url: url, to: UInt64(fraction * Double(message.durationMs)))
            }
        }
        // A media timeline: it runs left to right in every language (UI-08; Ali, A2, 27 Nov).
        .environment(\.layoutDirection, .leftToRight)
        .frame(height: 26)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var transcript: some View {
        switch message.transcript {
        case .queued, .running, .paused:
            HStack(spacing: Tokens.Spacing.s2) {
                PulsingDot(color: colors.accent, size: 8, pulses: true)
                Text(speech: UIDevice.current.userInterfaceIdiom == .pad ? "Transcribing on this iPad…" : "Transcribing on this iPhone…")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        case .waitingModel:
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text(speech: "Transcription is waiting for a speech model")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                InkButton(SpeechL10n.tr("Download a model"), variant: .quiet, action: onDownloadModel)
                    .font(.footnote.weight(.semibold))
            }
        case .noSpeech:
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text(speech: "No speech found")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                InkButton(SpeechL10n.tr("Try again"), variant: .quiet) { model.transcribeAgain(message) }
                    .font(.footnote.weight(.semibold))
            }
        case .failed:
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text(verbatim: SpeechL10n.failed(message.message))
                    .font(.footnote)
                    .foregroundStyle(colors.danger)
                InkButton(SpeechL10n.tr("Try again"), variant: .quiet) { model.transcribeAgain(message) }
                    .font(.footnote.weight(.semibold))
            }
        case .done, .notStarted:
            if let audio = message.audioPath, let words = model.transcripts[audio], !words.cues.isEmpty {
                TranscriptWords(transcript: words, positionMs: isCurrent ? player.positionMs : nil, font: .reading(.body), dimsAhead: isCurrent) { ms in
                    if let url { player.seek(message.id, url: url, to: ms) }
                }
            } else if !message.text.isEmpty {
                Text(verbatim: message.text)
                    .font(.reading(.body))
                    .foregroundStyle(colors.onSurface)
                    .textSelection(.enabled)
            }
        }
    }

    /// "0:12", or "0:05 / 0:12" while it plays.
    private var duration: String {
        guard isCurrent, player.positionMs > 0 else { return AudioTime.clock(message.durationMs) }
        return "\(AudioTime.clock(player.positionMs)) / \(AudioTime.clock(message.durationMs))"
    }

    private var meta: String { VoiceMeta.line(message) }

    private var optionsIcon: some View {
        Image(systemName: "ellipsis")
            .font(.subheadline)
            .foregroundStyle(colors.onSurfaceMuted)
            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
    }
}

// MARK: - Words

/// A transcript's words that follow playback: the word spoken now is
/// highlighted, words under 0.5 confidence get a dotted underline, and a tap
/// on a word plays from it (AUD-07 point 5, AUD-08).
struct TranscriptWords: View {
    let transcript: InkTranscript
    let positionMs: UInt64?
    var font: Font = .body
    /// Not spoken yet: the words are muted (flow 5, Transcript).
    var muted = false
    /// The word spoken now on the accent, as the transcript panel and voice
    /// notes show it; otherwise on the accent container.
    var strongHighlight = true
    /// Words after the one spoken now are muted (voice notes).
    var dimsAhead = false
    let onSeek: (UInt64) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        let now = positionMs.flatMap { transcript.position(at: $0) }
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            ForEach(paragraphs, id: \.self) { range in
                WordFlow(spacing: 4, lineSpacing: 2) {
                    ForEach(range, id: \.self) { c in
                        ForEach(Array(transcript.cues[c].words.enumerated()), id: \.offset) { w, word in
                            let current = now?.cue == c && now?.word == w
                            let future = dimsAhead && now.map { c > $0.cue || (c == $0.cue && w > $0.word) } == true
                            Text(verbatim: word.text)
                                .font(font)
                                .foregroundStyle(
                                    current ? (strongHighlight ? colors.onAccent : colors.onAccentContainer)
                                        : (muted || future ? colors.onSurfaceMuted : colors.onSurface)
                                )
                                .underline(word.lowConfidence && !current, pattern: .dot, color: colors.warning)
                                .padding(.horizontal, current ? 3 : 1)
                                .background(
                                    RoundedRectangle(cornerRadius: 5)
                                        .fill(current ? (strongHighlight ? colors.accent : colors.accentContainer) : .clear)
                                )
                                .onTapGesture { onSeek(word.atMs) }
                        }
                    }
                }
                .environment(\.layoutDirection, Self.direction(of: transcript.cues[range.lowerBound].text))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: transcript.text))
    }

    /// Cue index ranges, one per paragraph.
    private var paragraphs: [Range<Int>] {
        var out: [Range<Int>] = []
        var start = 0
        for (i, cue) in transcript.cues.enumerated() where i > 0 && cue.newParagraph {
            out.append(start..<i)
            start = i
        }
        if start < transcript.cues.count { out.append(start..<transcript.cues.count) }
        return out
    }

    /// Each paragraph takes the direction of its first strong character (AUD-07).
    static func direction(of text: String) -> LayoutDirection {
        for scalar in text.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .otherLetter, .modifierLetter:
                let v = scalar.value
                let rtl = (0x0590...0x08FF).contains(v) || (0xFB1D...0xFDFF).contains(v) || (0xFE70...0xFEFF).contains(v)
                return rtl ? .rightToLeft : .leftToRight
            default:
                continue
            }
        }
        return .leftToRight
    }
}

/// Lays out words in lines, like text.
struct WordFlow: Layout {
    var spacing: CGFloat = 4
    var lineSpacing: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                y += line + lineSpacing
                x = 0
                line = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            line = max(line, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += line + lineSpacing
                x = bounds.minX
                line = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

// MARK: - Live transcript

/// The note being spoken, at the end of the conversation: what is heard so
/// far, lighter where it may still change (flow 5, Voice).
private struct VoiceLiveCard: View {
    let live: InkLiveTranscript?
    var elapsedMs: UInt64 = 0

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: Tokens.Spacing.s2) {
                PulsingDot(color: colors.accent, size: 8, pulses: true)
                Text(verbatim: SpeechL10n.format("Live transcript · %@", AudioTime.clock(elapsedMs)))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(colors.accent)
            }
            text
                .font(.reading(.body))
                .frame(maxWidth: .infinity, alignment: .leading)
            if live?.paused == true {
                Text(speech: "Live transcript paused to save battery")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .frame(maxWidth: 520, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(colors.accent, lineWidth: 1.5))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(speech: "Live transcript"))
        .accessibilityValue(Text(verbatim: [live?.stable ?? "", live?.tentative ?? ""].joined(separator: " ")))
        .accessibilityIdentifier("voice.live")
    }

    private var text: Text {
        guard let live, !(live.stable.isEmpty && live.tentative.isEmpty) else {
            return Text(speech: "Listening…").foregroundStyle(colors.onSurfaceMuted)
        }
        let tentative = Text(verbatim: (live.stable.isEmpty ? "" : " ") + live.tentative).foregroundStyle(colors.onSurfaceMuted)
        return Text("\(Text(verbatim: live.stable).foregroundStyle(colors.onSurface))\(tentative)")
    }
}

// MARK: - Composer

/// What the library asked Voice notes to do when it opens (flow 1: Record
/// starts a recording in a new voice note).
@MainActor
enum VoiceNotesRequest {
    static var recordOnOpen = false
}

private struct VoiceComposer: View {
    let model: VoiceNotesModel

    @Environment(\.inkColors) private var colors
    @Environment(\.openURL) private var openURL
    private var text: String {
        get { model.drafts[model.current] ?? "" }
        nonmutating set { model.drafts[model.current] = newValue }
    }
    @State private var photo: PhotosPickerItem?
    @State private var drag: CGSize = .zero
    @State private var pressStarted: Date?
    @State private var showsPermissionAlert = false
    @State private var showsCamera = false
    @FocusState private var typing: Bool

    private var recorder: VoiceNoteRecorder { .shared }
    private var settings: SpeechSettings { .shared }

    private var isRecordingHere: Bool { recorder.isRecording && recorder.conversation == model.current }

    /// One row (flow 5, Voice): the text field and the microphone, with "Hold
    /// to talk · tap to lock" over it; while recording the time and level
    /// take the field's place, with Cancel and, once locked, Send.
    var body: some View {
        HStack(spacing: isRecordingHere ? Tokens.Spacing.s4 : 14) {
            if isRecordingHere {
                recordingBar
            } else {
                inputRow
            }
            micButton
                .overlay(alignment: .top) {
                    if !isRecordingHere {
                        Text(speech: settings.recordMode == .hold ? "Hold to talk · tap to lock" : "Tap to talk · tap again to send")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .fixedSize()
                            .offset(y: -22)
                            .frame(width: 64, alignment: .trailing)
                    }
                }
                .overlay(alignment: .bottom) {
                    if isRecordingHere, !recorder.isLocked {
                        lockPill.offset(y: -96)
                    }
                }
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.top, isRecordingHere ? 12 : 22)
        .padding(.bottom, isRecordingHere ? 12 : 18)
        .frame(minHeight: isRecordingHere ? 96 : nil)
        .background(isRecordingHere ? colors.surfaceRaised : colors.surfaceSunken)
        .overlay(alignment: .top) {
            if isRecordingHere { Rectangle().fill(colors.outline).frame(height: 1) }
        }
        .inkAnimation(Tokens.Motion.crossfade, value: isRecordingHere)
        // Flow 1: the library's Record starts a hands-free recording in the inbox.
        .task(id: model.isLoaded) {
            guard model.isLoaded, VoiceNotesRequest.recordOnOpen else { return }
            VoiceNotesRequest.recordOnOpen = false
            guard !recorder.isRecording else { return }
            await model.selectInbox()
            await start(locked: true)
        }
        .inkAlert(
            Text(audio: "Microphone access is off"),
            isPresented: $showsPermissionAlert,
            message: Text(speech: "Inkstead needs the microphone to record voice notes. You can turn it on in Settings."),
            actions: [
                InkAlertAction(Text(verbatim: L10n.tr("Cancel")), role: .cancel),
                InkAlertAction(Text(verbatim: AudioL10n.tr("Open Settings"))) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                },
            ]
        )
        .onChange(of: photo) { _, item in
            guard let item else { return }
            photo = nil
            let target = model.current
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self), target == model.current else { return }
                let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                model.addPhoto(data, ext: ext == "jpeg" ? "jpg" : ext)
            }
        }
        .fullScreenCover(isPresented: $showsCamera) {
            VoiceCameraPicker { data in
                showsCamera = false
                if let data { model.addPhoto(data, ext: "jpg") }
            }
            .ignoresSafeArea()
        }
    }

    private var inputRow: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            TextField(SpeechL10n.tr("Type a note, Enter to add"), text: Binding(get: { text }, set: { text = $0 }), axis: .vertical) // ink-native: the voice notes composer grows to four lines and Return adds the note; InkComposer has no voice row yet
                .lineLimit(1...4)
                .focused($typing)
                .submitLabel(.send)
                .onSubmit(send)
                // In a field that grows, the on-screen Return adds a line break and
                // never submits; it adds the note here, as the hint says.
                .onChange(of: text) { _, new in
                    if new.hasSuffix("\n") {
                        text = String(new.dropLast())
                        send()
                    }
                }
                .padding(.vertical, 12)
                .accessibilityIdentifier("voice.text")
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                InkTapArea(action: send) {
                    Image(systemName: "arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onAccent)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(colors.accent))
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel(Text(speech: "Add note"))
            }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                InkTapArea { showsCamera = true } label: {
                    Image(systemName: "camera")
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(speech: "Take a photo"))
            }
            PhotosPicker(selection: $photo, matching: .images) {
                Image(systemName: "photo")
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(speech: "Add a photo"))
        }
        .foregroundStyle(colors.onSurface)
        .padding(.leading, Tokens.Spacing.s4)
        .padding(.trailing, Tokens.Spacing.s2)
        .frame(minHeight: 48)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(colors.outline))
    }

    private func send() {
        model.addText(text)
        text = ""
    }

    private var recordingBar: some View {
        HStack(spacing: Tokens.Spacing.s4) {
            PulsingDot(color: colors.danger, size: 12, pulses: true)
            Text(verbatim: AudioTime.clock(recorder.elapsedMs))
                .font(.headline)
                .monospacedDigit()
                .foregroundStyle(colors.onSurface)
                .frame(minWidth: 44, alignment: .leading)
            HStack(alignment: .center, spacing: 3) {
                ForEach(Array(recorder.levels.enumerated()), id: \.offset) { _, level in
                    Capsule()
                        .fill(colors.accent).opacity(0.45)
                        .frame(width: 3, height: max(6, CGFloat(level) * 34))
                }
            }
            .frame(height: 34)
            .clipped()
            // The newest level at the right in every language, as media timelines run (UI-08).
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
            Spacer(minLength: 0)
            InkTapArea {
                recorder.cancel()
                model.notice = SpeechL10n.tr("Recording discarded.")
            } label: {
                Label {
                    Text(speech: recorder.isLocked ? "Cancel" : "Release here to cancel")
                } icon: {
                    Image(systemName: "xmark")
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(cancelArmed ? colors.danger : colors.onSurfaceMuted)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("voice.cancel")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(speech: "Recording a voice note"))
    }

    /// Over the microphone while it is held: slide up, or tap, to lock.
    private var lockPill: some View {
        InkTapArea {
            recorder.isLocked = true
            model.notice = SpeechL10n.tr("Locked. Talk hands-free, then tap send.")
        } label: {
            VStack(spacing: 6) {
                Image(systemName: "lock")
                Image(systemName: "chevron.up").font(.caption.weight(.semibold))
                Text(speech: "Lock").font(.caption2.weight(.medium))
            }
            .foregroundStyle(drag.height < -40 ? colors.accent : colors.onSurfaceMuted)
            .padding(.top, 10)
            .frame(width: 58, height: 108, alignment: .top)
            .background(Capsule().fill(colors.surfaceRaised))
            .overlay(Capsule().strokeBorder(colors.outline))
            .shadow(color: .black.opacity(0.12), radius: 13, y: 10)
        }
        .transition(.inkSlide(.bottom))
        .accessibilityLabel(Text(speech: "Slide up to lock"))
        .accessibilityIdentifier("voice.lock")
    }

    private var cancelArmed: Bool { !recorder.isLocked && drag.width < -60 }

    private var micButton: some View {
        let recording = isRecordingHere
        let holding = recording && !recorder.isLocked
        return ZStack {
            if holding {
                Circle()
                    .fill(colors.accent).opacity(0.25)
                    .frame(width: 84, height: 84)
                    .accessibilityHidden(true)
            }
            Circle()
                .fill(colors.accent)
                .frame(width: holding ? 72 : 64, height: holding ? 72 : 64)
                .shadow(color: recording ? .clear : colors.accentContainer, radius: 10, y: 8)
            Image(systemName: recording && recorder.isLocked ? "arrow.up" : "mic.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(colors.onAccent)
        }
        .frame(width: 84, height: 84)
        .padding(-10)
        .offset(x: holding ? min(0, drag.width) : 0)
        .inkAnimation(Tokens.Motion.crossfade, value: recording)
        .gesture(pressGesture)
        .accessibilityElement()
        .accessibilityLabel(Text(speech: recording ? (recorder.isLocked ? "Send" : "Release to send") : "Hold to record, tap to lock"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { accessibilityTap() }
        .accessibilityIdentifier("voice.mic")
    }

    /// Hold to talk, release to send; slide left to cancel, up to lock. A
    /// short tap starts a locked recording (AUD-07 points 2 and 3).
    private var pressGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if pressStarted == nil {
                    pressStarted = Date()
                    typing = false
                    if recorder.isRecording {
                        return
                    }
                    Task { await start(locked: settings.recordMode == .tap) }
                }
                guard recorder.isRecording, !recorder.isLocked else { return }
                drag = value.translation
                if value.translation.height < -70 {
                    recorder.isLocked = true
                    drag = .zero
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
            .onEnded { _ in
                let held = pressStarted.map { Date().timeIntervalSince($0) } ?? 0
                let cancels = cancelArmed
                pressStarted = nil
                drag = .zero
                guard recorder.isRecording else { return }
                if cancels {
                    recorder.cancel()
                    model.notice = SpeechL10n.tr("Recording discarded.")
                    return
                }
                if recorder.isLocked {
                    // A tap on the button of a locked recording sends it,
                    // unless this press is the one that started it.
                    if held < 0.3, recorder.elapsedMs > 400 { Task { await finish() } }
                    return
                }
                if held < 0.3 {
                    recorder.isLocked = true
                    model.notice = SpeechL10n.tr("Locked. Talk hands-free, then tap send.")
                } else {
                    Task { await finish() }
                }
            }
    }

    private func accessibilityTap() {
        if recorder.isRecording {
            Task { await finish() }
        } else {
            Task { await start(locked: true) }
        }
    }

    @MainActor
    private func start(locked: Bool) async {
        switch await recorder.start(library: model.library, conversation: model.current, locked: locked) {
        case nil:
            // The finger came up before the microphone was ready: a tap,
            // which starts a locked recording.
            if pressStarted == nil { recorder.isLocked = true }
        case .denied: showsPermissionAlert = true
        case .busy: model.notice = SpeechL10n.tr("A notebook is recording. Stop it first.")
        case .failed(let message): model.notice = message
        }
    }

    @MainActor
    private func finish() async {
        guard let result = await recorder.finish() else { return }
        switch result {
        case .success(let message?): model.appendSent(message)
        case .success(nil): model.notice = SpeechL10n.tr("Too short. Hold the button while you talk.")
        case .failure(let error): model.notice = error.userMessage
        }
    }
}

/// The camera, for a photo message.
private struct VoiceCameraPicker: UIViewControllerRepresentable {
    let onDone: (Data?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onDone: (Data?) -> Void

        init(onDone: @escaping (Data?) -> Void) { self.onDone = onDone }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onDone((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.85))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onDone(nil)
        }
    }
}

// MARK: - Sheets

private struct MoveToNoteSheet: View {
    let model: VoiceNotesModel
    let message: InkVoiceMessage
    let onMoved: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var notes: [LibraryEntry] = []
    @State private var title = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    InkTextField(Text(verbatim: SpeechL10n.tr("Name of the new note")), text: $title)
                    InkTapArea(inList: true) { move(to: nil) } label: {
                        Text(verbatim: SpeechL10n.tr("Move to a new note")).foregroundStyle(colors.accent)
                    }
                } header: {
                    Text(speech: "New note")
                }
                if !notes.isEmpty {
                    Section {
                        ForEach(notes) { note in
                            InkTapArea(inList: true) { move(to: note.path) } label: {
                                Label { Text(verbatim: note.name) } icon: { Image(systemName: "doc.text") }
                            }
                        }
                    } header: {
                        Text(speech: "Recent notes")
                    } footer: {
                        Text(speech: "The audio and its transcript are added to the end of the note.")
                    }
                }
            }
            .navigationTitle(Text(speech: "Move to note"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(L10n.tr("Cancel")) { dismiss() }
                }
            }
        }
        .onAppear {
            notes = model.recentNotes()
            title = message.heading
        }
        .presentationDetents([.medium, .large])
    }

    private func move(to path: String?) {
        if let moved = model.move(message, to: path, newTitle: title) { onMoved(moved) }
        dismiss()
    }
}

/// A voice note's bubble. Lumen: the board's bubble (22 corners, the one by the sender's tail 6) on the card surface
/// with its soft shadow; otherwise the raised card with its edge.
private struct VoiceBubbleSurface: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if LumenVoice.isOn {
            let shape = UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 22, bottomTrailingRadius: 6,
                                               topTrailingRadius: 22, style: .continuous)
            content
                .background(shape.fill(colors.surfaceRaised))
                .lumenCardShadow(in: shape)
        } else {
            content
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(colors.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(colors.outline))
                .shadow(color: .black.opacity(0.04), radius: 1, y: 1)
        }
    }
}
